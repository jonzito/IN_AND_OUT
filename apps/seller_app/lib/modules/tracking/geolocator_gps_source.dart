import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:inout_core/inout_core.dart';

import 'tracking_module.dart';

/// GPS real con la máxima precisión que da el celular.
///
/// En vez de pedir una sola posición (que suele venir con más error), abre
/// el GPS unos segundos, recibe una lectura por segundo y se queda con la de
/// menor error. Si llega una muy buena antes, corta para ahorrar batería.
class GeolocatorGpsSource implements GpsSource {
  GeolocatorGpsSource({
    this.window = AppConfig.gpsSampleWindow,
    this.goodAccuracy = AppConfig.gpsGoodAccuracyMeters,
  });

  final Duration window;
  final double goodAccuracy;

  @override
  Future<GpsFix?> sample() async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    final fixes = <GpsFix>[];
    final done = Completer<void>();
    late final StreamSubscription<Position> sub;
    sub =
        Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.best,
            distanceFilter: 0,
            intervalDuration: const Duration(seconds: 1),
          ),
        ).listen(
          (p) {
            final fix = GpsFix(
              time: p.timestamp,
              lat: p.latitude,
              lng: p.longitude,
              accuracyMeters: p.accuracy,
              isMocked: p.isMocked,
            );
            fixes.add(fix);
            if (fix.accuracyMeters <= goodAccuracy && !done.isCompleted) {
              done.complete();
            }
          },
          onError: (_) {
            if (!done.isCompleted) done.complete();
          },
        );
    await done.future.timeout(window, onTimeout: () {});
    await sub.cancel();
    return bestFix(fixes);
  }
}
