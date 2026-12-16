import '../config.dart';

/// Cómo terminó una jornada.
enum ShiftEndReason {
  /// El vendedor tocó "Terminar jornada".
  manual,

  /// Pasó la hora de salida + horas extra y la app la cerró sola.
  auto;

  static ShiftEndReason? fromId(String? id) =>
      values.where((r) => r.name == id).firstOrNull;
}

/// Jornada de trabajo (colección `shifts`). El id es
/// `<vendedor>_<milisegundos de inicio>`, así reenviarla no crea duplicados.
class Shift {
  const Shift({
    required this.id,
    required this.sellerId,
    required this.startedAt,
    required this.autoCloseAt,
    this.endedAt,
    this.endReason,
    this.startBattery,
    this.endBattery,
    this.meters,
  });

  factory Shift.start({
    required String sellerId,
    required DateTime now,
    int? battery,
    int endHour = AppConfig.defaultShiftEndHour,
    int endMinute = AppConfig.defaultShiftEndMinute,
    Duration overtime = AppConfig.maxOvertime,
  }) => Shift(
    id: '${sellerId}_${now.millisecondsSinceEpoch}',
    sellerId: sellerId,
    startedAt: now,
    autoCloseAt: shiftAutoCloseAt(
      start: now,
      endHour: endHour,
      endMinute: endMinute,
      overtime: overtime,
    ),
    startBattery: battery,
  );

  final String id;
  final String sellerId;
  final DateTime startedAt;

  /// Momento en que la app cierra la jornada sola si sigue abierta.
  final DateTime autoCloseAt;
  final DateTime? endedAt;
  final ShiftEndReason? endReason;

  /// R16: nivel de batería (0-100) al iniciar y al terminar.
  final int? startBattery;
  final int? endBattery;

  /// Paso 10b: metros recorridos en la jornada (los calcula el celular al
  /// cerrarla con la misma regla del mapa). Null si no hubo puntos.
  final int? meters;

  bool get isActive => endedAt == null;

  Shift end({
    required DateTime now,
    required ShiftEndReason reason,
    int? battery,
    double? meters,
  }) => Shift(
    id: id,
    sellerId: sellerId,
    startedAt: startedAt,
    autoCloseAt: autoCloseAt,
    endedAt: now,
    endReason: reason,
    startBattery: startBattery,
    endBattery: battery,
    meters: meters?.round(),
  );

  /// Lo que se guarda en Firestore. Siempre lleva `sellerId` (lo exigen las
  /// reglas) y las fechas en texto ISO UTC (se ordenan bien como texto).
  Map<String, Object?> toMap() => {
    'sellerId': sellerId,
    'startedAt': startedAt.toUtc().toIso8601String(),
    'autoCloseAt': autoCloseAt.toUtc().toIso8601String(),
    'status': isActive ? 'active' : 'ended',
    if (endedAt != null) 'endedAt': endedAt!.toUtc().toIso8601String(),
    if (endReason != null) 'endReason': endReason!.name,
    if (startBattery != null) 'startBattery': startBattery,
    if (endBattery != null) 'endBattery': endBattery,
    'meters': ?meters,
  };

  factory Shift.fromMap(String id, Map<String, Object?> map) => Shift(
    id: id,
    sellerId: map['sellerId'] as String,
    startedAt: DateTime.parse(map['startedAt'] as String),
    autoCloseAt: DateTime.parse(map['autoCloseAt'] as String),
    endedAt: map['endedAt'] == null
        ? null
        : DateTime.parse(map['endedAt'] as String),
    endReason: ShiftEndReason.fromId(map['endReason'] as String?),
    startBattery: (map['startBattery'] as num?)?.toInt(),
    endBattery: (map['endBattery'] as num?)?.toInt(),
    meters: (map['meters'] as num?)?.toInt(),
  );
}

/// Hora límite de la jornada: hora de salida del día en que empezó + horas
/// extra. Si empezó después de la hora de salida, cuenta desde el inicio
/// (así nunca se cierra apenas empieza).
DateTime shiftAutoCloseAt({
  required DateTime start,
  required int endHour,
  required int endMinute,
  required Duration overtime,
}) {
  final local = start.toLocal();
  var scheduledEnd = DateTime(
    local.year,
    local.month,
    local.day,
    endHour,
    endMinute,
  );
  if (scheduledEnd.isBefore(local)) scheduledEnd = local;
  return scheduledEnd.add(overtime);
}
