import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'visits_module.dart';

/// Dónde se guarda la visita abierta y sus fotos mientras no se termina.
abstract interface class VisitLocalStore {
  Future<Visit?> openVisit();
  Future<void> saveOpen(Visit visit);
  Future<List<StoredPhoto>> photos(String visitId);
  Future<void> addPhoto(StoredPhoto photo, Uint8List jpeg);
  Future<Uint8List?> readJpeg(String localId);

  /// Guarda solo la imagen (fotos de formularios: sus datos van con la
  /// respuesta). También se borra con [removePhoto] o [clear].
  Future<void> writeJpeg(String localId, Uint8List jpeg);
  Future<void> removePhoto(String localId);

  /// Borra la visita y todas sus fotos (ya están en la cola).
  Future<void> clear();

  Future<void> setValue(String key, String? value);
  Future<String?> value(String key);
}

/// Versión real: SQLite (`inout_visits.db`) + archivos JPG en el celular.
///
/// Paso 8: la usan la pantalla y el servicio de la jornada (que abre la
/// visita sola al llegar): modo WAL y espera corta si está ocupada.
class SqliteVisitLocalStore implements VisitLocalStore {
  Future<(Database, Directory)>? _opened;

  Future<(Database, Directory)> get _ready => _opened ??= _open();

  static Future<(Database, Directory)> _open() async {
    final db = await openDatabase(
      '${await getDatabasesPath()}/inout_visits.db',
      version: 1,
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA journal_mode=WAL');
        await db.rawQuery('PRAGMA busy_timeout=3000');
      },
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE open_visit (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
        );
        await db.execute('''
          CREATE TABLE photos (
            local_id TEXT PRIMARY KEY,
            visit_id TEXT NOT NULL,
            data TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE TABLE kv (k TEXT PRIMARY KEY, v TEXT NOT NULL)',
        );
      },
    );
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/visit_photos');
    await dir.create(recursive: true);
    return (db, dir);
  }

  @override
  Future<Visit?> openVisit() async {
    final (db, _) = await _ready;
    final rows = await db.query('open_visit', limit: 1);
    if (rows.isEmpty) return null;
    return Visit.fromLocalMap(
      rows.first['id'] as String,
      (jsonDecode(rows.first['data'] as String) as Map).cast<String, Object?>(),
    );
  }

  @override
  Future<void> saveOpen(Visit visit) async {
    final (db, _) = await _ready;
    await db.transaction((tx) async {
      await tx.delete('open_visit');
      await tx.insert('open_visit', {
        'id': visit.id,
        'data': jsonEncode(visit.toLocalMap()),
      });
    });
  }

  @override
  Future<List<StoredPhoto>> photos(String visitId) async {
    final (db, _) = await _ready;
    final rows = await db.query(
      'photos',
      where: 'visit_id = ?',
      whereArgs: [visitId],
      orderBy: 'local_id',
    );
    return [
      for (final r in rows)
        StoredPhoto(
          localId: r['local_id'] as String,
          meta: VisitPhoto.fromMap(
            r['local_id'] as String,
            (jsonDecode(r['data'] as String) as Map).cast<String, Object?>(),
          ),
        ),
    ];
  }

  @override
  Future<void> addPhoto(StoredPhoto photo, Uint8List jpeg) async {
    final (db, dir) = await _ready;
    // Primero el archivo y después el registro: nunca queda un registro
    // apuntando a una foto que no existe.
    await File('${dir.path}/${photo.localId}.jpg')
        .writeAsBytes(jpeg, flush: true);
    await db.insert('photos', {
      'local_id': photo.localId,
      'visit_id': photo.meta.visitId,
      'data': jsonEncode(photo.meta.toMap()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> writeJpeg(String localId, Uint8List jpeg) async {
    final (_, dir) = await _ready;
    await File('${dir.path}/$localId.jpg').writeAsBytes(jpeg, flush: true);
  }

  @override
  Future<Uint8List?> readJpeg(String localId) async {
    final (_, dir) = await _ready;
    final f = File('${dir.path}/$localId.jpg');
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> removePhoto(String localId) async {
    final (db, dir) = await _ready;
    await db.delete('photos', where: 'local_id = ?', whereArgs: [localId]);
    final f = File('${dir.path}/$localId.jpg');
    if (await f.exists()) await f.delete();
  }

  @override
  Future<void> clear() async {
    final (db, dir) = await _ready;
    await db.transaction((tx) async {
      await tx.delete('open_visit');
      await tx.delete('photos');
    });
    await for (final e in dir.list()) {
      if (e is File) await e.delete();
    }
  }

  @override
  Future<void> setValue(String key, String? value) async {
    final (db, _) = await _ready;
    if (value == null) {
      await db.delete('kv', where: 'k = ?', whereArgs: [key]);
    } else {
      await db.insert('kv', {
        'k': key,
        'v': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<String?> value(String key) async {
    final (db, _) = await _ready;
    final rows = await db.query('kv', where: 'k = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['v'] as String;
  }
}
