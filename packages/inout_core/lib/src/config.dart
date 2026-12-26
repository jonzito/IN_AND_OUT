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

  /// R11: radio para marcar llegada a un local ("estás aquí").
  static const nearbyRadiusMeters = 30.0;

  /// Distancia para marcar la salida de un local (evita falsas salidas).
  static const exitRadiusMeters = 50.0;

  /// Lecturas seguidas necesarias para confirmar llegada o salida.
  static const confirmReadings = 2;

  // ---------------------------------------------------------------------
  // Paso 8: llegada y salida automáticas.
  // ---------------------------------------------------------------------

  /// Al llegar a un local (30 m, 2 lecturas) la app abre la visita sola.
  /// Paso 8b (decisión de Jon): NO. Suena un aviso con los locales cercanos
  /// que tienen actividades y el vendedor elige a cuál entrar. La llegada y
  /// la salida del GPS se siguen anotando en la visita que él abra.
  static const autoCheckIn = false;

  /// Paso 8b: al pasar a esta distancia de locales con actividades suena
  /// UN aviso ("Tienes 3 locales cerca con actividades"). Cada local avisa
  /// una sola vez por jornada.
  static const nearbyAlertRadiusMeters = 50.0;

  /// Paso 8b: radio de la lista "Locales cerca" de la pantalla principal y
  /// distancia que hay que moverse para que se vuelva a pedir.
  static const homePlacesRadiusMeters = 300.0;
  static const homePlacesRefreshMeters = 100.0;

  /// El servicio de la jornada guarda en el celular los locales a esta
  /// distancia para detectar llegadas sin señal.
  static const presencePlacesRadiusMeters = 1000.0;

  /// Esa lista se vuelve a pedir a Firestore al alejarse esto del punto
  /// donde se pidió, o cada [presencePlacesRefresh] (para gastar pocas
  /// lecturas del plan gratis).
  static const presencePlacesRefreshMeters = 400.0;
  static const presencePlacesRefresh = Duration(minutes: 30);

  /// Visita que la app abrió sola, en la que el vendedor no hizo nada y de
  /// la que salió antes de este tiempo: solo pasaba por ahí. Se cierra sin
  /// aviso ni marcas ("passedBy").
  static const passedByMaxStay = Duration(minutes: 5);

  /// Mapa de la ruta: locales a esta distancia del último punto.
  static const mapPlacesRadiusMeters = 800.0;

  /// Mapa de la ruta: se vuelven a pedir los locales al moverse esto.
  static const mapPlacesRefreshMeters = 300.0;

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

  /// Tope de tamaño por envío. Firestore acepta 10 MB, pero con señal
  /// débil un envío pequeño llega mejor (unas 10 fotos por tanda).
  static const maxBytesPerCommit = 2 * 1024 * 1024;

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

  /// Fotos (plan gratis Spark, sin Storage): cada foto se guarda como un
  /// documento propio en Firestore. Se comprime hasta este tamaño objetivo.
  static const photoTargetBytes = 150 * 1024;

  /// Tope duro por foto ya comprimida (un documento admite 1 MB y la foto
  /// viaja en texto base64, que ocupa un tercio más).
  static const photoMaxBytes = 500 * 1024;

  /// Lado mayor de la foto en píxeles tras reducirla.
  static const photoMaxSide = 1280;

  /// Paso 7: fotos mínimas y máximas por tipo (antes / después) en una visita.
  static const photosMinPerKind = 1;

  /// El vendedor puede subir las que quiera; el tope solo evita un accidente
  /// (seleccionar toda la galería) que llene el plan gratis.
  static const photosMaxPerKind = 20;

  /// Fotos de galería: tiempo después de terminar una visita en que todavía
  /// se le pueden agregar fotos.
  static const latePhotosWindow = Duration(hours: 48);

  /// Fotos de galería sin ubicación: se usa el punto de la ruta más cercano
  /// en hora, si está a menos de esto.
  static const photoRouteMaxGap = Duration(minutes: 10);

  /// Paso 7: radio para buscar locales cercanos en la lista.
  static const placesSearchRadiusMeters = 500.0;

  /// Paso 7: si la ubicación tiene más error que esto, no se deja registrar
  /// un local nuevo (quedaría mal ubicado). Se pide esperar o salir al aire libre.
  static const placeMaxAccuracyMeters = 30.0;

  // ---------------------------------------------------------------------
  // Paso 7: validación de horas de las fotos ("los sabidos").
  // Nada se bloquea: se marca la foto o la visita para que el administrador
  // la revise. Todos los valores se pueden ajustar aquí.
  // ---------------------------------------------------------------------

  /// Margen de reloj aceptado alrededor de la visita (entrada / salida).
  static const photoClockTolerance = Duration(minutes: 2);

  /// Máxima diferencia entre la foto y el formulario: las de "antes" contra
  /// la hora de entrada y las de "después" contra el envío del formulario.
  static const photoFormMaxGap = Duration(minutes: 15);

  /// Mínimo entre la primera foto de antes y la última de después: si se
  /// toman todas seguidas, no hubo trabajo entre medio.
  static const minBeforeAfterGap = Duration(minutes: 1);

  /// Visita más corta que esto se marca como sospechosa.
  static const minVisitDuration = Duration(minutes: 2);

  /// Foto de la fachada al registrar un local: debe tomarse como mucho
  /// este tiempo antes de guardar el formulario.
  static const placePhotoMaxGap = Duration(minutes: 10);

  /// Foto tomada más lejos que esto del local se marca.
  static const photoMaxDistanceMeters = 100.0;

  /// La hora interna de la foto (EXIF) no debe diferir de la hora en que la
  /// app la recibió de la cámara más que esto.
  static const exifMaxGap = Duration(minutes: 2);

  /// Si la hora del celular difiere de la del servidor más que esto al
  /// enviar, el celular tiene la hora cambiada (lo revisa el panel).
  static const maxClockSkew = Duration(minutes: 5);

  // ---------------------------------------------------------------------
  // Paso 9: pedido dentro de la visita.
  // ---------------------------------------------------------------------

  /// Máximo de líneas por pedido (cada línea: código, producto, cantidad).
  static const orderMaxLines = 50;

  /// Cantidad máxima por línea (solo números enteros).
  static const orderMaxQuantity = 99999;

  static const orderCodeMaxLength = 30;
  static const orderProductMaxLength = 120;
  static const orderCommentMaxLength = 500;

  /// Si el GPS vio que el vendedor salió del local y el pedido se guardó
  /// más de este tiempo después, el pedido se marca para revisión.
  static const orderAfterLeftMaxGap = Duration(minutes: 10);

  /// Ítems (código -> producto) que el celular recuerda para llenar solo
  /// el producto al escribir un código ya usado.
  static const orderRememberItems = 300;

  /// Paso 10: máximo de locales en una ruta planificada por el
  /// administrador (un día de trabajo).
  static const plannedRouteMaxStops = 40;

  // ---------------------------------------------------------------------
  // Formularios armados en el panel.
  // ---------------------------------------------------------------------

  static const formTitleMaxLength = 80;
  static const formMaxQuestions = 40;
  static const formLabelMaxLength = 200;
  static const formMaxOptions = 30;

  /// Respuesta de texto y comentario del formulario.
  static const formTextMaxLength = 1000;

  /// Fotos por pregunta y productos por pregunta.
  static const formMaxPhotos = 5;
  static const formMaxProducts = 50;

  /// Tope de la lista de productos: viaja en un solo documento de Firestore
  /// (1 lectura por celular), que admite hasta 1 MB.
  static const catalogMaxItems = 5000;
}
