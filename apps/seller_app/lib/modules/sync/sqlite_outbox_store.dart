import 'package:inout_core/inout_core.dart';
import 'package:sqflite/sqflite.dart';

import 'sync_module.dart';

/// Cola guardada en SQLite dentro del celular. Sobrevive a reinicios,
/// a que se cierre la app y a horas sin señal. Se borra al desinstalar.
class SqliteOutboxStore implements OutboxStore {
  SqliteOutboxStore._(this._db);

  final Database _db;

  static Future<SqliteOutboxStore> open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      '$dir/inout_outbox.db',
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE outbox (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            kind TEXT NOT NULL,
            grp TEXT NOT NULL,
            payload TEXT NOT NULL,
            batch_id TEXT,
            rejected INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX outbox_batch ON outbox(batch_id)');
      },
    );
    return SqliteOutboxStore._(db);
  }

  @override
  Future<void> insert({
    required OutboxKind kind,
    required String group,
    required String payload,
  }) => _db.insert('outbox', {
    'kind': kind.name,
    'grp': group,
    'payload': payload,
    'created_at': DateTime.now().millisecondsSinceEpoch,
  });

  @override
  Future<List<OutboxRow>> unassignedPoints() async => _rows(
    await _db.query(
      'outbox',
      where: 'kind = ? AND batch_id IS NULL AND rejected = 0',
      whereArgs: [OutboxKind.point.name],
      orderBy: 'id',
    ),
  );

  @override
  Future<void> assignBatches(Map<String, List<int>> batches) async {
    if (batches.isEmpty) return;
    await _db.transaction((tx) async {
      for (final MapEntry(key: batchId, value: ids) in batches.entries) {
        await tx.update(
          'outbox',
          {'batch_id': batchId},
          where: 'id IN (${List.filled(ids.length, '?').join(',')})',
          whereArgs: ids,
        );
      }
    });
  }

  @override
  Future<List<OutboxRow>> readyRows() async => _rows(
    await _db.query(
      'outbox',
      where: '(kind = ? OR batch_id IS NOT NULL) AND rejected = 0',
      whereArgs: [OutboxKind.doc.name],
      orderBy: 'id',
    ),
  );

  @override
  Future<void> delete(List<int> ids) async {
    // SQLite admite hasta 999 parámetros por consulta: se borra por partes.
    for (var i = 0; i < ids.length; i += 500) {
      final part = ids.sublist(i, i + 500 > ids.length ? ids.length : i + 500);
      await _db.delete(
        'outbox',
        where: 'id IN (${List.filled(part.length, '?').join(',')})',
        whereArgs: part,
      );
    }
  }

  @override
  Future<void> markRejected(List<int> ids) async {
    for (var i = 0; i < ids.length; i += 500) {
      final part = ids.sublist(i, i + 500 > ids.length ? ids.length : i + 500);
      await _db.update(
        'outbox',
        {'rejected': 1},
        where: 'id IN (${List.filled(part.length, '?').join(',')})',
        whereArgs: part,
      );
    }
  }

  @override
  Future<int> count() async =>
      Sqflite.firstIntValue(
        await _db.rawQuery('SELECT COUNT(*) FROM outbox WHERE rejected = 0'),
      ) ??
      0;

  List<OutboxRow> _rows(List<Map<String, Object?>> maps) => [
    for (final m in maps)
      OutboxRow(
        id: m['id'] as int,
        kind: OutboxKind.fromId(m['kind'] as String),
        group: m['grp'] as String,
        payload: m['payload'] as String,
        batchId: m['batch_id'] as String?,
      ),
  ];
}
