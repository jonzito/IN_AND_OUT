import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'forms_module.dart';

/// Formularios en Firestore (colección `forms`) con copia en el celular.
/// Cada descarga lee solo los activos: pocas lecturas del plan gratis.
class FirestoreFormsRepository implements FormsRepository {
  FirestoreFormsRepository({
    required this.sellerId,
    required this.loadValue,
    required this.saveValue,
    FirebaseFirestore? db,
  }) : _dbOverride = db;

  final String sellerId;

  /// Guardado local (clave/valor).
  final Future<String?> Function(String key) loadValue;
  final Future<void> Function(String key, String? value) saveValue;
  final FirebaseFirestore? _dbOverride;

  static const _key = 'forms';

  @override
  Future<void> download() async {
    final snap = await (_dbOverride ?? FirebaseFirestore.instance)
        .collection(Collections.forms)
        .where('active', isEqualTo: true)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 15));
    final forms = <Map<String, Object?>>[];
    for (final d in snap.docs) {
      try {
        final form = CustomForm.fromMap(d.id, d.data());
        if (form.sellerIds.isEmpty || form.sellerIds.contains(sellerId)) {
          forms.add({'id': form.id, ...form.toMap()});
        }
      } catch (_) {
        // Un formulario mal escrito no rompe los demás.
      }
    }
    await saveValue(_key, jsonEncode(forms));
  }

  @override
  Future<List<CustomForm>> cached() async {
    final raw = await loadValue(_key);
    if (raw == null) return const [];
    return [
      for (final m in jsonDecode(raw) as List)
        CustomForm.fromMap(
          (m as Map)['id'] as String,
          m.cast<String, Object?>(),
        ),
    ]..sort((a, b) => a.title.compareTo(b.title));
  }
}
