import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'planned_route_module.dart';

/// Lee `plannedRoutes/{vendedor}_{AAAA-MM-DD}`: un solo documento (una
/// lectura del plan gratis). Firestore guarda copia en el celular, así sin
/// señal se sigue viendo la ruta.
class FirestorePlannedRouteSource implements PlannedRouteSource {
  FirestorePlannedRouteSource({
    required this.sellerId,
    required this.loadValue,
    required this.saveValue,
    FirebaseFirestore? db,
    DateTime Function()? clock,
  }) : _dbOverride = db,
       _clock = clock ?? DateTime.now;

  final String sellerId;

  /// Guardado local (clave/valor) para los locales ya visitados.
  final Future<String?> Function(String key) loadValue;
  final Future<void> Function(String key, String? value) saveValue;
  final FirebaseFirestore? _dbOverride;
  final DateTime Function() _clock;

  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  String get _key => 'plannedVisited_${PlannedRoute.dayKey(_clock())}';

  @override
  Future<PlannedRoute?> today() async {
    final ref = _db
        .collection(Collections.plannedRoutes)
        .doc(PlannedRoute.idFor(sellerId, _clock()));
    DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      snap = await ref.get().timeout(const Duration(seconds: 10));
    } catch (_) {
      snap = await ref.get(const GetOptions(source: Source.cache));
    }
    final m = snap.data();
    if (m == null) return null;
    try {
      return PlannedRoute.fromMap(m);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Set<String>> visitedToday() async {
    final raw = await loadValue(_key);
    if (raw == null) return {};
    return {for (final x in jsonDecode(raw) as List) '$x'};
  }

  @override
  Future<void> markVisited(String placeId) async {
    final ids = await visitedToday();
    if (!ids.add(placeId)) return;
    await saveValue(_key, jsonEncode(ids.toList()));
  }
}
