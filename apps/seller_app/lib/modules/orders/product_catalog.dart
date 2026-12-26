import 'package:inout_core/inout_core.dart';

/// Paso 9: contrato del catálogo de productos.
///
/// La pantalla del pedido solo conoce este contrato, no de dónde salen los
/// productos. Para cambiar la fuente (por ejemplo, una consulta GET/POST al
/// servidor de la empresa) se crea otra clase que lo cumpla y se cambia una
/// línea en `field_services.dart`. Los pedidos, la cola, las reglas y el
/// panel no se tocan.
///
/// Recomendación para una fuente remota: descargar la lista al iniciar la
/// jornada y guardarla en el celular, para que funcione sin señal (igual que
/// las actividades).
abstract interface class ProductCatalog {
  /// Producto con ese código, o null si no se conoce.
  Future<Product?> byCode(String code);

  /// Sugerencias mientras el vendedor escribe (por código o nombre).
  Future<List<Product>> search(String text, {int limit = 8});

  /// Trae la lista más nueva, si la fuente es remota. Lanza un error si no
  /// hay señal (se sigue con la copia guardada).
  Future<void> refresh();

  /// true: el vendedor puede escribir un producto que no está en la lista.
  /// false: solo se aceptan códigos del catálogo (fuente oficial).
  bool get allowsFreeText;

  /// Avisa los productos de un pedido guardado. El catálogo local los
  /// recuerda; uno remoto puede ignorarlo.
  Future<void> remember(List<OrderLine> lines);
}
