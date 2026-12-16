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

  /// Paso 10b: primero la ruta guardada para hoy; si no hay, las rutas
  /// guardadas con nombre del vendedor y la que esté programada para hoy.
  @override
  Future<PlannedRoute?> today() async {
    final now = _clock();
    final ref = _db
        .collection(Collections.plannedRoutes)
        .doc(PlannedRoute.idFor(sellerId, now));
    final dayRoute = _parseDay(await _get(ref.get, ref.get));
    if (dayRoute != null) return dayRoute;
    final q = _db
        .collection(Collections.routeTemplates)
        .where('sellerId', isEqualTo: sellerId);
    final snap = await _get(q.get, q.get);
    final templates = [
      for (final d in snap.docs)
        ?_try(() => RouteTemplate.fromMap(d.id, d.data())),
    ];
    return resolveDayRoute(
      dayRoute: null,
      templates: templates,
      sellerId: sellerId,
      day: now,
    );
  }

  /// Con señal pregunta al servidor; sin señal (o si tarda) usa la copia
  /// que Firestore guarda en el celular.
  static Future<T> _get<T>(
    Future<T> Function([GetOptions?]) server,
    Future<T> Function([GetOptions?]) cache,
  ) async {
    try {
      return await server().timeout(const Duration(seconds: 10));
    } catch (_) {
      return cache(const GetOptions(source: Source.cache));
    }
  }

  static PlannedRoute? _parseDay(DocumentSnapshot<Map<String, dynamic>> s) {
    final m = s.data();
    return m == null ? null : _try(() => PlannedRoute.fromMap(m));
  }

  static T? _try<T>(T Function() f) {
    try {
      return f();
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
