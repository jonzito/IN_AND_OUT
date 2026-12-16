import 'package:inout_core/inout_core.dart';

/// Paso 9: pedidos recibidos (colección `orders`), solo lectura.
abstract interface class OrdersAdminRepository {
  /// Pedidos guardados en el día [day] (hora local del navegador), del más
  /// nuevo al más viejo. Se actualiza solo cuando llegan pedidos nuevos.
  Stream<List<AdminOrder>> watchDay(DateTime day);
}

/// Pedido con los datos que solo ve el panel.
class AdminOrder {
  const AdminOrder({
    required this.order,
    this.flags = const [],
    this.sentAt,
    this.receivedAt,
  });

  factory AdminOrder.fromMap(
    String id,
    Map<String, Object?> m, {
    DateTime? receivedAt,
  }) => AdminOrder(
    order: SalesOrder.fromMap(id, m),
    flags: [
      for (final f in (m['flags'] as List? ?? const []))
        ?OrderFlag.fromId('$f'),
    ],
    sentAt: DateTime.tryParse(m['sentAt'] as String? ?? ''),
    receivedAt: receivedAt,
  );

  final SalesOrder order;
  final List<OrderFlag> flags;

  /// Hora del celular al enviar.
  final DateTime? sentAt;

  /// Hora del servidor al recibir.
  final DateTime? receivedAt;

  /// La hora del celular no coincide con la del servidor (hora cambiada).
  bool get clockSkew {
    final s = sentAt, r = receivedAt;
    return s != null && r != null && hasClockSkew(s, r);
  }

  /// Textos de todas las marcas, para mostrar en el panel.
  List<String> get flagLabels => [
    for (final f in flags) f.label,
    if (clockSkew) 'Hora del celular cambiada al enviar',
  ];
}

/// Inicio y fin (exclusivo) del día local [day], en UTC y en el mismo
/// formato que guarda el celular (para comparar como texto).
(String, String) dayRangeIso(DateTime day) {
  final start = DateTime(day.year, day.month, day.day);
  final end = DateTime(day.year, day.month, day.day + 1);
  return (start.toUtc().toIso8601String(), end.toUtc().toIso8601String());
}
