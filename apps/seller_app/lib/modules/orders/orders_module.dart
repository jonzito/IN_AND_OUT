/// Paso 9: pedido dentro de la visita.
///
/// - El modelo, la validación y la revisión de horas ("los sabidos") están
///   en `inout_core` (`SalesOrder`, `validateOrder`, `auditOrder`).
/// - Dónde se guarda mientras la visita está abierta y cómo se envía (cola
///   única, cada 5 minutos) lo maneja el módulo `visits`
///   (`VisitsService.saveOrder`, `finish`).
/// - Este módulo tiene la pantalla ([OrderPage]) y el catálogo de
///   productos ([ProductCatalog]), que es intercambiable: hoy
///   [RememberedProductsCatalog] (lo que el vendedor ya usó); mañana puede
///   ser una consulta al servidor de la empresa sin tocar lo demás.
library;

export 'order_page.dart';
export 'product_catalog.dart';
export 'remembered_products_catalog.dart';
