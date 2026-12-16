import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:seller_app/modules/tracking/tracking_task.dart';

import 'fakes.dart';

void main() {
  test('km de la jornada: suma la ruta guardada en el celular', () async {
    final store = FakeRouteStore();
    final t0 = DateTime(2026, 12, 16, 9);
    // ~111 m por cada 0.001° de latitud, un punto por minuto.
    for (var i = 0; i <= 10; i++) {
      await store.add(
        's1',
        TrackPoint(
          time: t0.add(Duration(minutes: i)),
          lat: -2.17 + i * 0.001,
          lng: -79.92,
          accuracyMeters: 5,
        ),
      );
    }
    final m = await shiftMeters(store, 's1');
    expect(m, closeTo(1106, 15));
    expect(await shiftMeters(store, 'otra'), isNull);
    expect(await shiftMeters(null, 's1'), isNull);
  });
}
