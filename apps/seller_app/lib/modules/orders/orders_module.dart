/// Contrato de pedidos.
abstract interface class OrdersRepository {
  Future<void> save({
    required String visitId,
    required List<({String code, String product, int quantity})> lines,
    String? comment,
  });
}
