/// Valores de configuración del manual. Se cambian aquí, no en cada módulo.
abstract final class AppConfig {
  /// R01: lectura de GPS cada minuto.
  static const gpsInterval = Duration(seconds: 60);

  /// R01: si se movió menos que esto, se guarda solo un pulso.
  static const minMovementMeters = 15.0;

  /// R02: puntos con más error que esto no se usan para dibujar la ruta.
  static const maxAccuracyMeters = 30.0;

  /// R11: radio para mostrar locales cercanos y marcar llegada.
  static const nearbyRadiusMeters = 30.0;

  /// Distancia para marcar la salida de un local (evita falsas salidas).
  static const exitRadiusMeters = 50.0;

  /// Lecturas seguidas necesarias para confirmar llegada o salida.
  static const confirmReadings = 2;

  /// R04: cada cuánto se envía el paquete de ruta.
  static const syncInterval = Duration(minutes: 15);

  /// R04: tiempo máximo aceptado para que los datos lleguen al panel.
  static const maxDeliveryDelay = Duration(hours: 3);

  /// Fotos: tamaño objetivo tras comprimir y máximo aceptado por Storage.
  static const photoTargetBytes = 300 * 1024;
  static const photoMaxBytes = 1024 * 1024;
}
