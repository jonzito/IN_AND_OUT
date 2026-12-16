import 'package:flutter_map/flutter_map.dart';
import 'package:inout_core/inout_core.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:material_ui/material_ui.dart';

/// Proveedor de las imágenes del mapa. Es intercambiable: hoy
/// OpenStreetMap (gratis, sin tarjeta); para el piloto se puede cambiar
/// por un servidor propio o un proveedor con plan gratis cambiando
/// [AppConfig.mapTileUrl] o pasando otro [MapTiles] en `AdminServices`.
class MapTiles {
  const MapTiles({required this.urlTemplate, required this.attribution});

  static const openStreetMap = MapTiles(
    urlTemplate: AppConfig.mapTileUrl,
    attribution: AppConfig.mapAttribution,
  );

  final String urlTemplate;
  final String attribution;

  /// Capas de fondo del mapa (imágenes + crédito obligatorio).
  List<Widget> layers() => [
    TileLayer(
      urlTemplate: urlTemplate,
      userAgentPackageName: 'com.inandout.admin_panel',
    ),
    SimpleAttributionLayer.singleLink(text: attribution),
  ];
}

ll.LatLng toLl(LatLng p) => ll.LatLng(p.lat, p.lng);

/// Marcador redondo con un número o un ícono.
class MapPin extends StatelessWidget {
  const MapPin({
    super.key,
    required this.color,
    this.label,
    this.icon,
    this.tooltip,
    this.onTap,
  });

  final Color color;
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    Widget pin = Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
      ),
      alignment: Alignment.center,
      child: label != null
          ? Text(
              label!,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            )
          : Icon(icon ?? Icons.place, color: Colors.white, size: 16),
    );
    if (onTap != null) {
      pin = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(onTap: onTap, child: pin),
      );
    }
    return tooltip == null ? pin : Tooltip(message: tooltip!, child: pin);
  }
}
