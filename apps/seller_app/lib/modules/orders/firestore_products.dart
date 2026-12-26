import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

/// Lee la lista de productos: un solo documento, una lectura.
Future<List<Product>?> fetchCompanyProducts() async {
  final snap = await FirebaseFirestore.instance
      .collection(Collections.catalog)
      .doc(Collections.catalogDoc)
      .get(const GetOptions(source: Source.server))
      .timeout(const Duration(seconds: 20));
  final items = snap.data()?['items'];
  if (items is! List) return null;
  return [
    for (final m in items) Product.fromMap((m as Map).cast<String, Object?>()),
  ];
}
