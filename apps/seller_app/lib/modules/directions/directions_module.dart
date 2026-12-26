import 'package:inout_core/inout_core.dart';

/// Abre una app de mapas con el camino hasta un punto.
///
/// Contrato intercambiable: hoy es Google Maps; mañana puede ser otra app
/// sin tocar las pantallas.
abstract interface class DirectionsLauncher {
  /// Devuelve false si el celular no pudo abrir los mapas.
  Future<bool> open(LatLng destination);
}

/// Enlace público de Google Maps (gratis, sin clave ni tarjeta):
/// https://developers.google.com/maps/documentation/urls/get-started
///
/// Sin `origin` sale desde donde está el celular, y sin `travelmode` Google
/// Maps usa el medio que el vendedor prefiera (auto, moto, bus o a pie).
Uri googleMapsDirectionsUri(LatLng destination) =>
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination':
          '${destination.lat.toStringAsFixed(6)},'
          '${destination.lng.toStringAsFixed(6)}',
    });
