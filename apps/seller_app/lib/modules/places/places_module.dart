import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

import '../photos/photos_module.dart';

/// Contrato de locales (R07, R11).
abstract interface class PlacesRepository {
  /// Registra un local en la posición [fix] con la foto de su fachada
  /// (obligatoria; [photoFix] = ubicación al tomarla). Queda disponible al
  /// instante en este celular y se envía con la cola cada 5 minutos.
  Future<Place> register({
    required String name,
    required String ruc,
    required GeoFix fix,
    required CapturedPhoto photo,
    GeoFix? photoFix,
    String? address,
  });

  /// Locales a menos de [radiusMeters], del más cercano al más lejano.
  Future<List<Nearby<Place>>> nearbyPlaces(
    LatLng position, {
    double radiusMeters = AppConfig.placesSearchRadiusMeters,
  });

  /// Paso 8b: foto de la fachada (la que se tomó al registrar el local),
  /// para las tarjetas de "Locales cerca". Null si no hay, si el
  /// administrador la borró ([Place.hasPhoto] false) o si no hay señal.
  Future<Uint8List?> facadePhoto(Place place);

  Future<Uint8List?> facadeById(String id);

  /// Panel admin: el administrador borró la foto de la fachada y el
  /// vendedor la vuelve a tomar. Se envía con la cola (cada 5 minutos).
  Future<Place> retakeFacade({
    required Place place,
    required CapturedPhoto photo,
    GeoFix? photoFix,
  });
}

/// Ubicación puntual para las pantallas (aparte del GPS de la jornada).
abstract interface class LocationProbe {
  /// Posiciones mientras la pantalla está abierta.
  Stream<GeoFix> watch();

  /// Una sola lectura (null si el GPS no responde a tiempo).
  Future<GeoFix?> current({Duration timeout = const Duration(seconds: 12)});
}
