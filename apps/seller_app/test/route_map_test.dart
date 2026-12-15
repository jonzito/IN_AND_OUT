import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seller_app/modules/route_map/route_map_page.dart';

import 'fakes.dart';

const _seller = AppUser(
  id: 'v1',
  name: 'Vendedor',
  email: 'v@x.com',
  role: UserRole.seller,
);

final _t0 = DateTime(2026, 12, 15, 8);

TrackPoint _p(int minute, double lat) => TrackPoint(
  time: _t0.add(Duration(minutes: minute)),
  lat: lat,
  lng: -77.0,
  accuracyMeters: 5,
);

Future<void> _pump(WidgetTester tester, FakeRouteStore store) async {
  final shift = FakeShiftService(_seller);
  await tester.pumpWidget(
    MaterialApp(
      home: RouteMapPage(
        openStore: () async => store,
        shiftService: shift,
        showTiles: false,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('dibuja la ruta de la última jornada con sus datos', (
    tester,
  ) async {
    final store = FakeRouteStore();
    for (final (i, lat) in [-12.000, -12.001, -12.002].indexed) {
      await store.add('s1', _p(i * 5, lat));
    }
    // Un pulso (quieto) no se dibuja.
    await store.add(
      's1',
      TrackPoint.pulse(_t0.add(const Duration(minutes: 11))),
    );
    await _pump(tester, store);

    expect(find.text('0.22 km'), findsOne);
    expect(find.text('3 puntos'), findsOne);
    expect(find.text('08:00 a 08:10'), findsOne);
    expect(find.byType(FlutterMap), findsOne);
    final layer = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
    expect(layer.polylines.single.points.length, 3);
  });

  testWidgets('sin puntos explica qué hacer', (tester) async {
    await _pump(tester, FakeRouteStore());
    expect(find.textContaining('Aún no hay puntos'), findsOne);
    expect(find.byType(FlutterMap), findsNothing);
  });
}
