/// Valores de configuración del manual. Se cambian aquí, no en cada módulo.
abstract final class AppConfig {
  /// R01: lectura de GPS cada minuto.
  static const gpsInterval = Duration(seconds: 60);

  /// R01: si se movió menos que esto (o menos que el error del GPS en ese
  /// momento, lo que sea mayor), se guarda solo un pulso "sigo aquí".
  static const minMovementMeters = 15.0;

  /// Máxima precisión: en cada lectura el GPS se escucha hasta este tiempo y
  /// se queda con la mejor posición (la de menor error).
  static const gpsSampleWindow = Duration(seconds: 20);

  /// Si una posición llega con este error o menos, no se espera más.
  static const gpsGoodAccuracyMeters = 8.0;

  /// R02: puntos con más error que esto no se usan para dibujar la ruta.
  static const maxAccuracyMeters = 30.0;

  /// Paso 6 (mapa): un punto que exigiría ir más rápido que esto desde el
  /// anterior se toma como salto del GPS y no se dibuja.
  static const maxRouteSpeedKmh = 150.0;

  /// Paso 6 (mapa): si entre dos puntos pasa más que esto, la ruta se corta
  /// y el hueco se dibuja punteado (no se sabe por dónde fue).
  static const routeGapSplit = Duration(minutes: 10);

  /// Paso 6 (mapa): días que el celular guarda su propia ruta para el mapa.
  static const routeKeepDays = 3;

  /// Paso 6 (mapa): servidor de mapas. Hoy OpenStreetMap (gratis, sin
  /// tarjeta). Para producción con muchos vendedores se puede cambiar por
  /// otro proveedor o un servidor propio sin tocar el resto de la app.
  static const mapTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const mapAttribution = '© colaboradores de OpenStreetMap';
  static const mapAttributionUrl = 'https://www.openstreetmap.org/copyright';

  /// R11: radio para mostrar locales cercanos y marcar llegada.
  static const nearbyRadiusMeters = 30.0;

  /// Distancia para marcar la salida de un local (evita falsas salidas).
  static const exitRadiusMeters = 50.0;

  /// Lecturas seguidas necesarias para confirmar llegada o salida.
  static const confirmReadings = 2;

  /// R04: cada cuánto se envía TODO lo pendiente (ruta, jornada, visitas,
  /// formularios, fotos) en una sola tanda. Decisión de Jon: 5 minutos.
  /// Valores probados: 3, 5 o 15 minutos.
  static const syncInterval = Duration(minutes: 5);

  /// Si un envío falla (sin señal), se reintenta con esta frecuencia hasta
  /// que vuelva la conexión.
  static const syncRetryInterval = Duration(minutes: 1);

  /// Tope de puntos por paquete de ruta (un documento de Firestore admite
  /// hasta 1 MB; 500 puntos son unos 50 KB).
  static const maxPointsPerBatch = 500;

  /// Tope de operaciones por envío a Firestore (el límite real es 500).
  static const maxWritesPerCommit = 400;

  /// Jornada: hora de salida por defecto (hasta que el panel la defina por
  /// vendedor). Formato 24 h.
  static const defaultShiftEndHour = 18;
  static const defaultShiftEndMinute = 0;

  /// Jornada: horas extra permitidas después de la hora de salida. Pasado
  /// ese margen la app cierra la jornada sola ("cierre automático").
  /// Poner Duration.zero para cerrar justo a la hora de salida.
  static const maxOvertime = Duration(hours: 2);

  /// R04: tiempo máximo aceptado para que los datos lleguen al panel.
  static const maxDeliveryDelay = Duration(hours: 3);

  /// Fotos: tamaño objetivo tras comprimir y máximo aceptado por Storage.
  static const photoTargetBytes = 300 * 1024;
  static const photoMaxBytes = 1024 * 1024;
}
