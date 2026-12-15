# Módulo `route_map`

Pantalla "Mi ruta de hoy": dibuja la ruta de la jornada sobre un mapa de
OpenStreetMap (paquete `flutter_map`). Gratis y sin tarjeta.

- La ruta es una línea que une los puntos GPS crudos en orden de hora. No usa
  ninguna API de rutas (Directions) ni consume cuotas de Firebase.
- Solo se dibujan puntos útiles: sin pulsos, sin "sin señal", sin ubicación
  falsa y con error de 30 m o menos. Los saltos imposibles del GPS (más de
  150 km/h) se descartan. Si pasan más de 10 min sin datos, ese tramo se
  dibuja punteado. Todo se cambia en `inout_core` (`AppConfig`, `DayRoute`).
- Los puntos salen del propio celular: el servicio "Jornada activa" guarda
  una copia en `inout_route.db` (SQLite, aparte de la cola de envío). Por eso
  el mapa funciona sin señal y se actualiza solo cada minuto. Se guardan
  3 días (`AppConfig.routeKeepDays`).
- Las imágenes del mapa se guardan en el celular (caché de `flutter_map`):
  la segunda vez gastan menos datos.
- Cambiar de proveedor de mapas: `AppConfig.mapTileUrl` y
  `AppConfig.mapAttribution`. OpenStreetMap pide no abusar de su servidor:
  para 40 vendedores todo el día conviene pasar a un proveedor con plan
  gratuito o a un servidor de mapas propio (se decide antes del piloto).
- Archivos: `route_map_module.dart` (contrato), `sqlite_route_store.dart`
  (guardado en el celular), `route_map_page.dart` (pantalla).
- Paso 6. Entrega 1 (APK).
