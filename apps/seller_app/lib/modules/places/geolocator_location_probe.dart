import 'package:geolocator/geolocator.dart';
import 'package:inout_core/inout_core.dart';

import 'places_module.dart';

/// Ubicación real con el GPS del celular, máxima precisión.
class GeolocatorLocationProbe implements LocationProbe {
  static const _settings = LocationSettings(
    accuracy: LocationAccuracy.best,
    distanceFilter: 3,
  );

  @override
  Stream<GeoFix> watch() =>
      Geolocator.getPositionStream(locationSettings: _settings).map(_toFix);

  @override
  Future<GeoFix?> current({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: timeout,
        ),
      );
      return _toFix(p);
    } catch (_) {
      // Sin respuesta a tiempo: se usa la última conocida si es reciente.
      final last = await Geolocator.getLastKnownPosition();
      if (last == null ||
          DateTime.now().difference(last.timestamp) >
              const Duration(minutes: 2)) {
        return null;
      }
      return _toFix(last);
    }
  }

  GeoFix _toFix(Position p) => GeoFix(
    position: LatLng(p.latitude, p.longitude),
    accuracyMeters: p.accuracy,
    time: p.timestamp.toLocal(),
    isMocked: p.isMocked,
  );
}
