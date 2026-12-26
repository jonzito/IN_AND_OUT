import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'products_admin_repository.dart';

class FirestoreProductsAdminRepository implements ProductsAdminRepository {
  FirestoreProductsAdminRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _doc(String collection) =>
      _db.collection(collection).doc(Collections.catalogDoc);

  @override
  Stream<ProductList> watch() =>
      _doc(Collections.catalogAdmin).snapshots().map((snap) {
        final m = snap.data();
        if (m == null) return const ProductList();
        return ProductList(
          items: [
            for (final p in m['items'] as List? ?? const [])
              CatalogItem.fromMap((p as Map).cast<String, Object?>()),
          ],
          updatedAt: DateTime.tryParse(m['updatedAt'] as String? ?? ''),
        );
      });

  @override
  Future<void> save(List<CatalogItem> items, {required String adminId}) {
    final at = DateTime.now().toUtc().toIso8601String();
    final visible = [
      for (final p in items)
        if (!p.hidden) p.product.toMap(),
    ];
    // Los dos juntos: nunca queda una lista distinta de la otra.
    return (_db.batch()
          ..set(_doc(Collections.catalogAdmin), {
            'items': [for (final p in items) p.toMap()],
            'count': items.length,
            'updatedAt': at,
            'updatedBy': adminId,
          })
          ..set(_doc(Collections.catalog), {
            'items': visible,
            'count': visible.length,
            'updatedAt': at,
          }))
        .commit();
  }
}
