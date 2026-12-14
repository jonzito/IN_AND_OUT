import 'package:inout_core/inout_core.dart';

/// Contrato de locales.
abstract interface class PlacesRepository {
  Future<Place> register({
    required String name,
    required String ruc,
    required LatLng position,
  });

  /// Locales a menos del radio configurado, del más cercano al más lejano.
  Future<List<Nearby<Place>>> nearbyPlaces(LatLng position);
}
