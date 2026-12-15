import 'dart:convert';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:inout_core/inout_core.dart';

/// Guarda en el celular la jornada abierta, para que el servicio de GPS la
/// retome si Android lo reinicia (o el celular se reinicia).
abstract final class ActiveShiftStore {
  static const _key = 'activeShift';

  static Future<void> save(Shift shift) => FlutterForegroundTask.saveData(
    key: _key,
    value: jsonEncode({'id': shift.id, ...shift.toMap()}),
  );

  static Future<Shift?> load() async {
    final raw = await FlutterForegroundTask.getData<String>(key: _key);
    if (raw == null) return null;
    final m = (jsonDecode(raw) as Map).cast<String, Object?>();
    return Shift.fromMap(m['id'] as String, m);
  }

  static Future<void> clear() => FlutterForegroundTask.removeData(key: _key);
}
