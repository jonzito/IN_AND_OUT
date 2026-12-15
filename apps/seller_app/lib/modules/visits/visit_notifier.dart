import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Paso 8: avisos al vendedor (llegada y salida de un local). Funcionan
/// con la app cerrada porque los lanza el servicio de la jornada.
abstract interface class VisitNotifier {
  Future<void> arrived(String title, String body);
  Future<void> left(String title, String body);

  /// Paso 8b: locales cercanos con actividades.
  Future<void> nearby(String title, String body);
}

/// Avisos reales de Android (suenan y vibran, aparte de la notificación
/// fija "Jornada activa").
class LocalVisitNotifier implements VisitNotifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  static const _arrivedId = 801;
  static const _leftId = 802;
  static const _nearbyId = 803;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'inout_visits',
      'Llegada y salida de locales',
      channelDescription:
          'Avisa si hay locales con actividades cerca y si al salir de '
          'uno quedan pendientes.',
      importance: Importance.high,
      priority: Priority.high,
      // Tocar el aviso abre la app.
      autoCancel: true,
    ),
  );

  Future<void> _init() => _ready ??= _plugin
      .initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      )
      .then((_) {});

  Future<void> _show(int id, String title, String body) async {
    try {
      await _init();
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details,
      );
    } catch (_) {
      // Sin permiso de notificaciones: la visita igual queda registrada.
    }
  }

  @override
  Future<void> arrived(String title, String body) =>
      _show(_arrivedId, title, body);

  @override
  Future<void> left(String title, String body) => _show(_leftId, title, body);

  @override
  Future<void> nearby(String title, String body) =>
      _show(_nearbyId, title, body);
}
