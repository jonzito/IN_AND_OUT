import 'package:flutter/services.dart';
import 'package:inout_core/inout_core.dart';
import 'package:url_launcher/url_launcher.dart';

import 'directions_module.dart';

/// Abre Google Maps (o el navegador, si la app no está instalada).
class GoogleMapsDirections implements DirectionsLauncher {
  const GoogleMapsDirections();

  @override
  Future<bool> open(LatLng destination) async {
    try {
      return await launchUrl(
        googleMapsDirectionsUri(destination),
        mode: LaunchMode.externalApplication,
      );
    } on PlatformException {
      return false;
    }
  }
}
