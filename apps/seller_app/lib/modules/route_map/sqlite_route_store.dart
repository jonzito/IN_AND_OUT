import 'dart:convert';

import 'package:inout_core/inout_core.dart';
import 'package:sqflite/sqflite.dart';

import 'route_map_module.dart';

/// Ruta guardada en SQLite dentro del celular, en un archivo propio
/// (`inout_route.db`), separado de la cola de envío.
///
/// La escribe el servicio "Jornada activa" y la lee la pantalla del mapa al
/// mismo tiempo: por eso se usa el modo WAL (lectores y escritor no se
/// bloquean) y una espera corta si el archivo está ocupado.
class SqliteRouteStore implements RouteStore {
  SqliteRouteStore._(this._db);

  final Database _db;

  static Future<SqliteRouteStore> open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      '$dir/inout_route.db',
      version: 1,
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA journal_mode=WAL');
        await db.rawQuery('PRAGMA busy_timeout=3000');
      },
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE route_points (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            shift_id TEXT NOT NULL,
            t INTEGER NOT NULL,
            payload TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX route_points_shift ON route_points(shift_id, t)',
        );
      },
    );
    return SqliteRouteStore._(db);
  }

  @override
  Future<void> add(String shiftId, TrackPoint point) async {
    if (point.position == null) return;
    await _db.insert('route_points', {
      'shift_id': shiftId,
      't': point.time.millisecondsSinceEpoch,
      'payload': jsonEncode(point.toMap()),
    });
  }

  @override
  Future<List<TrackPoint>> points(String shiftId) async {
    final rows = await _db.query(
      'route_points',
      columns: ['payload'],
      where: 'shift_id = ?',
      whereArgs: [shiftId],
      orderBy: 't',
    );
    return [
      for (final r in rows)
        TrackPoint.fromMap(
          (jsonDecode(r['payload']! as String) as Map).cast<String, Object?>(),
        ),
    ];
  }

  @override
  Future<String?> latestShiftId() async {
    final rows = await _db.query(
      'route_points',
      columns: ['shift_id'],
      orderBy: 't DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['shift_id'] as String?;
  }

  @override
  Future<void> deleteBefore(DateTime time) => _db.delete(
    'route_points',
    where: 't < ?',
    whereArgs: [time.millisecondsSinceEpoch],
  );
}
