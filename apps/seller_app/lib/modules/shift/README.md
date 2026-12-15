# Módulo `shift`

Iniciar y terminar la jornada. Antes de iniciar revisa: GPS encendido, ubicación precisa,
ubicación "Todo el tiempo", notificaciones y batería "Sin restricciones" (botón "Arreglar"
para cada uno). Registra la batería al iniciar y al terminar.

- Cierre automático: hora de salida (`AppConfig.defaultShiftEndHour`) + horas extra
  (`AppConfig.maxOvertime`, hoy 2 h). Queda marcado `endReason: auto`.
- Al terminar se envía todo de inmediato. Si no hay señal, queda en la cola y se ve
  "Quedan N datos" con el botón "Enviar ahora".
- No se puede cerrar sesión con la jornada abierta.
- Archivos: `shift_module.dart` (contrato), `foreground_shift_service.dart` (Android),
  `shift_panel.dart` (pantalla), `active_shift_store.dart` (jornada abierta guardada).
- Firestore: `shifts/{vendedor_msInicio}` con `sellerId, startedAt, autoCloseAt, status,
  endedAt, endReason, startBattery, endBattery, receivedAt`.
- Requisitos del manual: R01, R16. Paso 4.
