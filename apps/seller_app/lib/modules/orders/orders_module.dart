/// Paso 9: pedido dentro de la visita.
///
/// - El modelo, la validación y la revisión de horas ("los sabidos") están
///   en `inout_core` (`SalesOrder`, `validateOrder`, `auditOrder`).
/// - Dónde se guarda mientras la visita está abierta y cómo se envía (cola
///   única, cada 5 minutos) lo maneja el módulo `visits`
///   (`VisitsService.saveOrder`, `finish`).
/// - Este módulo solo tiene la pantalla ([OrderPage]).
library;

export 'order_page.dart';
