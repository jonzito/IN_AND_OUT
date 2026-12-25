import '../geo.dart';
import 'place.dart';

/// Cómo terminó una visita.
enum VisitEndReason {
  /// El vendedor tocó "Terminar visita".
  manual,

  /// El vendedor terminó la jornada con la visita abierta.
  shiftEnded,

  /// La app encontró la visita abierta de una jornada que ya no existe
  /// (por ejemplo, la jornada se cerró sola por la hora).
  abandoned,

  /// Paso 8: el GPS detectó que llegó a OTRO local con esta visita abierta
  /// (se fue sin terminarla).
  leftPlace,

  /// Paso 8: la app abrió la visita sola al llegar, el vendedor no tocó
  /// nada y se fue en pocos minutos (solo pasaba por ahí). Queda como
  /// registro de paso, sin marcas.
  passedBy;

  static VisitEndReason? fromId(String? id) =>
      values.where((r) => r.name == id).firstOrNull;
}

/// Visita a un local (colección `visits`): entrada, fotos y formulario.
///
/// El id es `<vendedor>_<milisegundos de entrada>`. Se envía dos veces por
/// la cola: al entrar (estado `open`) y al terminar (`closed`). Si no hubo
/// señal entre medio, la cola junta ambas en un solo envío.
class Visit {
  const Visit({
    required this.id,
    required this.sellerId,
    required this.shiftId,
    required this.placeId,
    required this.placeName,
    required this.placePosition,
    required this.checkInAt,
    this.checkInFix,
    this.checkOutAt,
    this.endReason,
    this.comment,
    this.auto = false,
    this.arrivedAt,
    this.leftAt,
  });

  factory Visit.checkIn({
    required String sellerId,
    required String shiftId,
    required Place place,
    required GeoFix? fix,
    DateTime? now,
    bool auto = false,
    DateTime? arrivedAt,
  }) {
    final t = now ?? DateTime.now();
    return Visit(
      id: '${sellerId}_${t.millisecondsSinceEpoch}',
      sellerId: sellerId,
      shiftId: shiftId,
      placeId: place.id,
      placeName: place.name,
      placePosition: place.position,
      checkInAt: t,
      checkInFix: fix,
      auto: auto,
      arrivedAt: arrivedAt,
    );
  }

  final String id;
  final String sellerId;
  final String shiftId;
  final String placeId;
  final String placeName;
  final LatLng placePosition;

  /// Hora del celular al tocar "Entrar".
  final DateTime checkInAt;

  /// Ubicación al entrar (null si el GPS no respondió).
  final GeoFix? checkInFix;

  /// Hora del celular al enviar el formulario ("Terminar visita").
  final DateTime? checkOutAt;
  final VisitEndReason? endReason;
  final String? comment;

  /// Paso 8: la abrió la app sola al detectar la llegada (no el vendedor).
  final bool auto;

  /// Paso 8: llegada detectada por el GPS (hora de la primera lectura a
  /// menos de 30 m). Null si el GPS no la detectó (entró a mano lejos, o
  /// sin señal).
  final DateTime? arrivedAt;

  /// Paso 8: última salida detectada por el GPS (más de 50 m). Si vuelve
  /// al local se borra.
  final DateTime? leftAt;

  bool get isOpen => checkOutAt == null;

  /// Distancia al local al entrar (null sin GPS).
  double? get checkInDistance => checkInFix == null
      ? null
      : distanceMeters(checkInFix!.position, placePosition);

  /// El GPS confirmó la llegada y a la hora [t] todavía no había salido.
  bool gpsConfirmsPresenceAt(DateTime t) {
    final arrived = arrivedAt;
    if (arrived == null) return false;
    final end = leftAt ?? checkOutAt;
    return !t.isBefore(arrived) && (end == null || !t.isAfter(end));
  }

  Visit close({
    required DateTime now,
    required VisitEndReason reason,
    String? comment,
  }) {
    final c = comment?.trim();
    return Visit(
      id: id,
      sellerId: sellerId,
      shiftId: shiftId,
      placeId: placeId,
      placeName: placeName,
      placePosition: placePosition,
      checkInAt: checkInAt,
      checkInFix: checkInFix,
      checkOutAt: now,
      endReason: reason,
      comment: c == null || c.isEmpty ? null : c,
      auto: auto,
      arrivedAt: arrivedAt,
      leftAt: leftAt,
    );
  }

  /// Paso 8: anota la llegada o la salida detectada por el GPS.
  /// [clearLeft] = volvió al local.
  Visit withPresence({
    DateTime? arrivedAt,
    DateTime? leftAt,
    bool clearLeft = false,
  }) => Visit(
    id: id,
    sellerId: sellerId,
    shiftId: shiftId,
    placeId: placeId,
    placeName: placeName,
    placePosition: placePosition,
    checkInAt: checkInAt,
    checkInFix: checkInFix,
    checkOutAt: checkOutAt,
    endReason: endReason,
    comment: comment,
    auto: auto,
    arrivedAt: arrivedAt ?? this.arrivedAt,
    leftAt: clearLeft ? null : (leftAt ?? this.leftAt),
  );

  /// Lo que se envía al entrar.
  Map<String, Object?> toCheckInMap() => {
    'sellerId': sellerId,
    'shiftId': shiftId,
    'placeId': placeId,
    'placeName': placeName,
    'placeLat': placePosition.lat,
    'placeLng': placePosition.lng,
    'status': 'open',
    'checkInAt': checkInAt.toUtc().toIso8601String(),
    if (checkInFix != null) ...checkInFix!.toMap('in'),
    if (checkInDistance != null) 'inDistance': checkInDistance!.round(),
    if (auto) 'auto': true,
    if (arrivedAt != null) 'arrivedAt': arrivedAt!.toUtc().toIso8601String(),
  };

  /// Lo que se agrega al terminar (solo campos de cierre: las reglas no
  /// dejan cambiar los datos de entrada).
  Map<String, Object?> toCheckOutMap({
    required Map<String, int> photoCounts,
    required List<String> flags,
    List<String> tasksDone = const [],
    List<String> tasksPending = const [],
  }) => {
    'sellerId': sellerId,
    'status': 'closed',
    'checkOutAt': checkOutAt!.toUtc().toIso8601String(),
    'endReason': endReason!.name,
    if (comment != null) 'comment': comment,
    'photos': photoCounts,
    'flags': flags,
    'flagCount': flags.length,
    // Paso 8: llegada (si entró a mano y luego el GPS la confirmó), salida
    // y actividades.
    if (arrivedAt != null) 'arrivedAt': arrivedAt!.toUtc().toIso8601String(),
    if (leftAt != null) 'leftAt': leftAt!.toUtc().toIso8601String(),
    'tasksDone': tasksDone,
    'tasksPending': tasksPending,
  };

  /// Para guardar la visita abierta en el celular (se retoma si se cierra
  /// la app).
  Map<String, Object?> toLocalMap() => {
    ...toCheckInMap(),
    if (checkOutAt != null) 'checkOutAt': checkOutAt!.toUtc().toIso8601String(),
    if (endReason != null) 'endReason': endReason!.name,
    if (comment != null) 'comment': comment,
    if (leftAt != null) 'leftAt': leftAt!.toUtc().toIso8601String(),
  };

  factory Visit.fromLocalMap(String id, Map<String, Object?> m) {
    final checkIn = DateTime.parse(m['checkInAt'] as String);
    return Visit(
      id: id,
      sellerId: m['sellerId'] as String,
      shiftId: m['shiftId'] as String,
      placeId: m['placeId'] as String,
      placeName: m['placeName'] as String,
      placePosition: LatLng(
        (m['placeLat'] as num).toDouble(),
        (m['placeLng'] as num).toDouble(),
      ),
      checkInAt: checkIn,
      checkInFix: GeoFix.fromMap(m, checkIn, 'in'),
      checkOutAt: m['checkOutAt'] == null
          ? null
          : DateTime.parse(m['checkOutAt'] as String),
      endReason: VisitEndReason.fromId(m['endReason'] as String?),
      comment: m['comment'] as String?,
      auto: m['auto'] == true,
      arrivedAt: _date(m['arrivedAt']),
      leftAt: _date(m['leftAt']),
    );
  }

  static DateTime? _date(Object? v) => v is String ? DateTime.parse(v) : null;
}
