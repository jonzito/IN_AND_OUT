import 'package:inout_core/inout_core.dart';

/// Contrato de la fuente de GPS. El servicio de jornada le pide una lectura
/// por minuto ([AppConfig.gpsInterval]).
abstract interface class GpsSource {
  /// Escucha el GPS hasta [AppConfig.gpsSampleWindow] y devuelve la lectura
  /// más precisa, o null si no hubo señal.
  Future<GpsFix?> sample();
}
