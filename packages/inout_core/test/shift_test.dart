import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

void main() {
  test('cierre automático: hora de salida + horas extra', () {
    final close = shiftAutoCloseAt(
      start: DateTime(2026, 12, 15, 8, 30),
      endHour: 18,
      endMinute: 0,
      overtime: const Duration(hours: 2),
    );
    expect(close, DateTime(2026, 12, 15, 20));
  });

  test('si empieza después de la salida, cuenta desde el inicio', () {
    final close = shiftAutoCloseAt(
      start: DateTime(2026, 12, 15, 19),
      endHour: 18,
      endMinute: 0,
      overtime: const Duration(hours: 2),
    );
    expect(close, DateTime(2026, 12, 15, 21));
  });

  test('jornada ida y vuelta por mapa, con cierre automático', () {
    final s = Shift.start(
      sellerId: 'v1',
      now: DateTime.utc(2026, 12, 15, 13),
      battery: 90,
    );
    expect(s.id, startsWith('v1_'));
    expect(s.toMap()['status'], 'active');
    final ended = s.end(
      now: DateTime.utc(2026, 12, 16, 1),
      reason: ShiftEndReason.auto,
      battery: 40,
    );
    final back = Shift.fromMap(ended.id, ended.toMap());
    expect(back.isActive, isFalse);
    expect(back.endReason, ShiftEndReason.auto);
    expect(back.startBattery, 90);
    expect(back.endBattery, 40);
    expect(ended.toMap()['sellerId'], 'v1');
  });
}
