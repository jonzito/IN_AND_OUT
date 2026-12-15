import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';
import 'package:sqflite/sqflite.dart';

import '../sync/sync_module.dart';
import 'tasks_module.dart';

/// Actividades en Firestore (colección `tasks`) con copia en el celular
/// (`inout_tasks.db`). La usan la pantalla y el servicio de la jornada a la
/// vez: modo WAL y espera corta si el archivo está ocupado.
class FirestoreTasksRepository implements TasksRepository {
  FirestoreTasksRepository({
    required this.sellerId,
    required this.queue,
    FirebaseFirestore? db,
  }) : _dbOverride = db;

  final String sellerId;
  final DocQueue queue;
  final FirebaseFirestore? _dbOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;
  Future<Database>? _local;

  Future<Database> get _cache => _local ??= _open();

  static Future<Database> _open() async => openDatabase(
    '${await getDatabasesPath()}/inout_tasks.db',
    version: 1,
    onConfigure: (db) async {
      await db.rawQuery('PRAGMA journal_mode=WAL');
      await db.rawQuery('PRAGMA busy_timeout=3000');
    },
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE tasks (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
      );
      // Hechas en este celular: no se vuelven a mostrar aunque el servidor
      // aún no reciba el cambio (sin señal).
      await db.execute(
        'CREATE TABLE done_here (id TEXT PRIMARY KEY, at INTEGER NOT NULL)',
      );
    },
  );

  @override
  Future<int> download() async {
    // Dos consultas sencillas (las reglas solo dejan leer las propias y
    // las de "all"). Solo las pendientes: pocas lecturas del plan gratis.
    Future<QuerySnapshot<Map<String, dynamic>>> q(String assignedTo) => _db
        .collection(Collections.tasks)
        .where('assignedTo', isEqualTo: assignedTo)
        .where('status', isEqualTo: 'pending')
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 15));
    final snaps = await Future.wait([q(sellerId), q(VisitTask.everyone)]);
    final tasks = <VisitTask>[];
    for (final s in snaps) {
      for (final d in s.docs) {
        try {
          tasks.add(VisitTask.fromMap(d.id, d.data()));
        } catch (_) {
          // Un documento mal escrito en la consola no rompe la lista.
        }
      }
    }
    final db = await _cache;
    await db.transaction((tx) async {
      await tx.delete('tasks');
      for (final t in tasks) {
        await tx.insert('tasks', {'id': t.id, 'data': jsonEncode(t.toMap())});
      }
      await tx.delete(
        'done_here',
        where: 'at < ?',
        whereArgs: [
          DateTime.now()
              .subtract(const Duration(days: 7))
              .millisecondsSinceEpoch,
        ],
      );
    });
    return tasks.length;
  }

  @override
  Future<List<VisitTask>> cached() async {
    final db = await _cache;
    final done = {
      for (final r in await db.query('done_here', columns: ['id']))
        r['id'] as String,
    };
    return [
      for (final r in await db.query('tasks', orderBy: 'id'))
        if (!done.contains(r['id']))
          VisitTask.fromMap(
            r['id'] as String,
            (jsonDecode(r['data'] as String) as Map).cast<String, Object?>(),
          ),
    ];
  }

  @override
  Future<void> markDone(
    VisitTask task, {
    required String visitId,
    required DateTime at,
  }) async {
    // Las que se repiten en cada visita se guardan solo en la visita.
    if (task.everyVisit) return;
    final db = await _cache;
    await db.insert('done_here', {
      'id': task.id,
      'at': at.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    // Las de "todos" no se cierran desde un celular (las cerraría para
    // todos): solo las del propio vendedor.
    if (task.assignedTo != sellerId) return;
    await queue.put(
      collection: Collections.tasks,
      docId: task.id,
      data: VisitTask.doneUpdate(at: at, visitId: visitId),
    );
  }
}
