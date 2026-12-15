import 'package:inout_core/inout_core.dart';

/// Contrato del módulo de jornada. Las pantallas solo conocen esto; la
/// versión real (servicio en primer plano + GPS) está en
/// `foreground_shift_service.dart` y en las pruebas se usa una falsa.
abstract interface class ShiftService {
  /// Revisa permisos, GPS y batería; devuelve lo que falta para iniciar.
  Future<List<ShiftRequirement>> missingRequirements();

  /// Abre el permiso o ajuste que corresponde para resolver [r].
  Future<void> fix(ShiftRequirement r);

  /// Estado actual (y si quedó una jornada abierta, la retoma).
  Future<ShiftStatus> load();

  /// Cambios de estado mientras la pantalla está abierta (cada minuto).
  Stream<ShiftStatus> watch();

  Future<void> start();

  /// Termina la jornada y envía todo de inmediato. Devuelve cuántos datos
  /// quedaron sin enviar (0 si todo llegó al servidor).
  Future<int> end();

  /// Intenta enviar ya lo pendiente (por ejemplo, al volver la señal).
  Future<int> sendPendingNow();

  void dispose();
}

/// Lo que se necesita en el celular para que el rastreo funcione todo el día.
enum ShiftRequirement {
  gpsOn('GPS', 'Activar la ubicación (GPS) del celular'),
  locationPermission('Ubicación', 'Permitir ubicación precisa a la app'),
  locationAlways('Ubicación siempre', 'Elegir "Permitir todo el tiempo"'),
  notifications('Notificaciones', 'Permitir notificaciones'),
  batteryUnrestricted('Batería', 'Permitir batería "Sin restricciones"');

  const ShiftRequirement(this.short, this.label);

  /// Nombre corto para la lista de pendientes.
  final String short;

  /// Qué hacer, en el botón.
  final String label;
}

/// Foto del estado de la jornada para mostrar en pantalla.
class ShiftStatus {
  const ShiftStatus({
    this.shift,
    this.lastPoint,
    this.pending = 0,
    this.lastSyncOk,
    this.lastError,
  });

  /// Jornada abierta, o null si no hay.
  final Shift? shift;

  /// Última lectura del GPS (punto, pulso o sin señal).
  final TrackPoint? lastPoint;

  /// Datos guardados en el celular aún sin enviar.
  final int pending;

  /// Último envío que el servidor confirmó.
  final DateTime? lastSyncOk;

  /// Motivo del último envío fallido (null si el último salió bien).
  final String? lastError;

  bool get isActive => shift != null;

  Map<String, Object?> toMap() => {
    if (shift != null) 'shiftId': shift!.id,
    if (shift != null) 'shift': shift!.toMap(),
    if (lastPoint != null) 'lastPoint': lastPoint!.toMap(),
    'pending': pending,
    if (lastSyncOk != null) 'lastSyncOk': lastSyncOk!.toUtc().toIso8601String(),
    if (lastError != null) 'lastError': lastError,
  };

  factory ShiftStatus.fromMap(Map<String, Object?> m) => ShiftStatus(
    shift: m['shift'] == null
        ? null
        : Shift.fromMap(
            m['shiftId'] as String,
            (m['shift'] as Map).cast<String, Object?>(),
          ),
    lastPoint: m['lastPoint'] == null
        ? null
        : TrackPoint.fromMap((m['lastPoint'] as Map).cast<String, Object?>()),
    pending: (m['pending'] as num?)?.toInt() ?? 0,
    lastSyncOk: m['lastSyncOk'] == null
        ? null
        : DateTime.parse(m['lastSyncOk'] as String),
    lastError: m['lastError'] as String?,
  );
}
