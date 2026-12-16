import '../config.dart';
import 'visit.dart';

/// Paso 9: una línea del pedido (código del ítem, producto y cantidad).
class OrderLine {
  const OrderLine({
    required this.code,
    required this.product,
    required this.quantity,
  });

  /// Limpia lo que escribió el vendedor: código en mayúsculas sin espacios
  /// a los lados; producto sin espacios repetidos.
  factory OrderLine.clean({
    required String code,
    required String product,
    required int quantity,
  }) => OrderLine(
    code: code.trim().toUpperCase(),
    product: product.trim().replaceAll(RegExp(r'\s+'), ' '),
    quantity: quantity,
  );

  final String code;
  final String product;
  final int quantity;

  /// Error de la línea para mostrar al vendedor, o null si está bien.
  String? get error {
    if (code.isEmpty) return 'Falta el código';
    if (code.length > AppConfig.orderCodeMaxLength) {
      return 'Código muy largo (máx. ${AppConfig.orderCodeMaxLength})';
    }
    if (product.isEmpty) return 'Falta el producto';
    if (product.length > AppConfig.orderProductMaxLength) {
      return 'Producto muy largo (máx. ${AppConfig.orderProductMaxLength})';
    }
    if (quantity < 1) return 'La cantidad debe ser 1 o más';
    if (quantity > AppConfig.orderMaxQuantity) {
      return 'Cantidad muy alta (máx. ${AppConfig.orderMaxQuantity})';
    }
    return null;
  }

  Map<String, Object?> toMap() => {
    'code': code,
    'product': product,
    'qty': quantity,
  };

  factory OrderLine.fromMap(Map<String, Object?> m) => OrderLine(
    code: m['code'] as String? ?? '',
    product: m['product'] as String? ?? '',
    quantity: (m['qty'] as num?)?.toInt() ?? 0,
  );

  @override
  bool operator ==(Object other) =>
      other is OrderLine &&
      other.code == code &&
      other.product == product &&
      other.quantity == quantity;

  @override
  int get hashCode => Object.hash(code, product, quantity);
}

/// Paso 9: pedido tomado dentro de una visita (colección `orders`).
///
/// Un pedido por visita: el id del pedido es el id de la visita. Mientras la
/// visita está abierta el pedido vive en el celular y se puede corregir; al
/// terminar la visita entra a la cola única y ya no se cambia.
///
/// Horas para validar a "los sabidos" (igual que las fotos):
/// - [createdAt]: hora del celular la primera vez que guardó el pedido.
/// - [savedAt]: hora del celular la última vez que lo corrigió.
/// - `sentAt` / `receivedAt`: hora del celular al enviar y del servidor al
///   recibir (las pone el módulo `sync`).
class SalesOrder {
  const SalesOrder({
    required this.visitId,
    required this.sellerId,
    required this.shiftId,
    required this.placeId,
    required this.placeName,
    required this.lines,
    required this.createdAt,
    required this.savedAt,
    this.comment,
  });

  /// Primer guardado del pedido en [visit].
  factory SalesOrder.create({
    required Visit visit,
    required List<OrderLine> lines,
    String? comment,
    required DateTime now,
  }) => SalesOrder(
    visitId: visit.id,
    sellerId: visit.sellerId,
    shiftId: visit.shiftId,
    placeId: visit.placeId,
    placeName: visit.placeName,
    lines: List.unmodifiable(lines),
    createdAt: now,
    savedAt: now,
    comment: _cleanComment(comment),
  );

  final String visitId;
  final String sellerId;
  final String shiftId;
  final String placeId;
  final String placeName;
  final List<OrderLine> lines;
  final DateTime createdAt;
  final DateTime savedAt;
  final String? comment;

  /// Id del documento = id de la visita (un pedido por visita).
  String get id => visitId;

  /// Total de unidades pedidas.
  int get units => lines.fold(0, (sum, l) => sum + l.quantity);

  /// El vendedor corrige el pedido (se conserva la primera hora).
  SalesOrder edit({
    required List<OrderLine> lines,
    String? comment,
    required DateTime now,
  }) => SalesOrder(
    visitId: visitId,
    sellerId: sellerId,
    shiftId: shiftId,
    placeId: placeId,
    placeName: placeName,
    lines: List.unmodifiable(lines),
    createdAt: createdAt,
    savedAt: now,
    comment: _cleanComment(comment),
  );

  /// Errores del pedido para mostrar al vendedor (vacío = se puede guardar).
  List<String> get errors => validateOrder(lines, comment: comment);

  /// Lo que se envía al servidor.
  Map<String, Object?> toMap({List<String> flags = const []}) => {
    'sellerId': sellerId,
    'visitId': visitId,
    'shiftId': shiftId,
    'placeId': placeId,
    'placeName': placeName,
    'lines': [for (final l in lines) l.toMap()],
    'lineCount': lines.length,
    'units': units,
    if (comment != null) 'comment': comment,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'savedAt': savedAt.toUtc().toIso8601String(),
    'flags': flags,
    'flagCount': flags.length,
  };

  factory SalesOrder.fromMap(String id, Map<String, Object?> m) => SalesOrder(
    visitId: m['visitId'] as String? ?? id,
    sellerId: m['sellerId'] as String,
    shiftId: m['shiftId'] as String? ?? '',
    placeId: m['placeId'] as String? ?? '',
    placeName: m['placeName'] as String? ?? '',
    lines: [
      for (final l in (m['lines'] as List? ?? const []))
        OrderLine.fromMap((l as Map).cast<String, Object?>()),
    ],
    createdAt: DateTime.parse(m['createdAt'] as String),
    savedAt: DateTime.parse(m['savedAt'] as String),
    comment: m['comment'] as String?,
  );

  static String? _cleanComment(String? c) {
    final t = c?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}

/// Revisa un pedido antes de guardarlo. Devuelve los errores en texto para
/// el vendedor ("Línea 2: falta el código").
List<String> validateOrder(List<OrderLine> lines, {String? comment}) {
  final errors = <String>[];
  if (lines.isEmpty) errors.add('Agrega al menos una línea');
  if (lines.length > AppConfig.orderMaxLines) {
    errors.add('Máximo ${AppConfig.orderMaxLines} líneas por pedido');
  }
  for (var i = 0; i < lines.length; i++) {
    final e = lines[i].error;
    if (e != null) errors.add('Línea ${i + 1}: ${e.toLowerCase()}');
  }
  if ((comment?.trim().length ?? 0) > AppConfig.orderCommentMaxLength) {
    errors.add(
      'Comentario muy largo (máx. ${AppConfig.orderCommentMaxLength})',
    );
  }
  return errors;
}

/// Marcas del pedido. No bloquean nada: avisan al administrador.
enum OrderFlag {
  outsideVisit('Pedido guardado fuera del horario de la visita'),
  savedAfterLeaving('Pedido guardado después de salir del local');

  const OrderFlag(this.label);
  final String label;

  static OrderFlag? fromId(String id) =>
      values.where((f) => f.name == id).firstOrNull;
}

/// Revisa las horas del pedido contra la visita CERRADA:
/// - Se debe guardar entre la entrada y el fin de la visita (con el margen
///   de reloj de [AppConfig.photoClockTolerance]).
/// - Si el GPS vio que salió del local, no debe guardarlo mucho después
///   ([AppConfig.orderAfterLeftMaxGap]).
List<OrderFlag> auditOrder(Visit visit, SalesOrder order) {
  assert(!visit.isOpen, 'Solo se revisan visitas cerradas');
  final flags = <OrderFlag>[];
  final tol = AppConfig.photoClockTolerance;
  final start = visit.checkInAt.subtract(tol);
  final end = (visit.checkOutAt ?? order.savedAt).add(tol);
  bool outside(DateTime t) => t.isBefore(start) || t.isAfter(end);
  if (outside(order.createdAt) || outside(order.savedAt)) {
    flags.add(OrderFlag.outsideVisit);
  }
  final left = visit.leftAt;
  if (left != null &&
      order.savedAt.difference(left) > AppConfig.orderAfterLeftMaxGap) {
    flags.add(OrderFlag.savedAfterLeaving);
  }
  return flags;
}

/// Ítems usados antes por el vendedor (código -> producto), para que al
/// escribir un código conocido se llene solo el producto. Se guarda en el
/// celular; los más recientes quedan al final y se conservan [max].
Map<String, String> rememberItems(
  Map<String, String> known,
  Iterable<OrderLine> lines, {
  int max = AppConfig.orderRememberItems,
}) {
  final out = {...known};
  for (final l in lines) {
    if (l.code.isEmpty || l.product.isEmpty) continue;
    out
      ..remove(l.code)
      ..[l.code] = l.product;
  }
  while (out.length > max) {
    out.remove(out.keys.first);
  }
  return out;
}
