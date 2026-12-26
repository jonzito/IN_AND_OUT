import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import '../orders_admin/orders_admin_repository.dart' show dayRangeIso;
import 'visits_report_repository.dart';

class FirestoreVisitsReportRepository implements VisitsReportRepository {
  FirestoreVisitsReportRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Topes para cuidar las lecturas del plan gratis (50 000 al día).
  static const maxPerDay = 800;
  static const maxPerRange = 4000;

  // Filtro y orden por un solo campo (`checkInAt`): no necesita índice.
  Query<Map<String, dynamic>> _between(String from, String to) => _db
      .collection(Collections.visits)
      .where('checkInAt', isGreaterThanOrEqualTo: from)
      .where('checkInAt', isLessThan: to)
      .orderBy('checkInAt', descending: true);

  static List<AdminVisit> _parse(QuerySnapshot<Map<String, dynamic>> snap) {
    final out = <AdminVisit>[];
    for (final d in snap.docs) {
      final m = d.data();
      try {
        out.add(
          AdminVisit.fromMap(
            d.id,
            m,
            receivedAt: (m['receivedAt'] as Timestamp?)?.toDate(),
          ),
        );
      } catch (_) {
        // documento incompleto: se omite
      }
    }
    return out;
  }

  @override
  Stream<List<AdminVisit>> watchDay(DateTime day) {
    final (from, to) = dayRangeIso(day);
    return _between(from, to).limit(maxPerDay).snapshots().map((snap) {
      final visits = _parse(snap);
      for (final v in visits) {
        // Agregó fotos después de que se abrieron aquí: se vuelven a leer.
        if (_cachedLate[v.id] case final n? when n != v.latePhotos) {
          _cache.remove(v.id);
        }
        _cachedLate[v.id] = v.latePhotos;
      }
      return visits;
    });
  }

  @override
  Future<List<AdminVisit>> range(DateTime from, DateTime to) async {
    final snap = await _between(
      from.toUtc().toIso8601String(),
      to.toUtc().toIso8601String(),
    ).limit(maxPerRange).get();
    return _parse(snap);
  }

  // Las fotos pesan (~150 KB): se guardan en memoria al abrirlas.
  final _cachedLate = <String, int>{};
  final _cache = <String, Future<List<AdminPhoto>>>{};

  @override
  Future<List<AdminPhoto>> photos(String visitId) =>
      _cache[visitId] ??= _loadPhotos(visitId).catchError((Object e) {
        _cache.remove(visitId);
        throw e;
      });

  Future<List<AdminPhoto>> _loadPhotos(String visitId) async {
    final snap = await _db
        .collection(Collections.photos)
        .where('visitId', isEqualTo: visitId)
        .get();
    final out = <AdminPhoto>[];
    for (final d in snap.docs) {
      final m = d.data();
      try {
        final b64 = m['jpg'];
        out.add(
          AdminPhoto(
            photo: VisitPhoto.fromMap(d.id, m),
            flags: [
              for (final f in (m['flags'] as List? ?? const []))
                ?PhotoFlag.values.where((p) => p.name == '$f').firstOrNull,
            ],
            jpeg: b64 is String ? base64Decode(b64) : null,
          ),
        );
      } catch (_) {
        // foto incompleta: se omite
      }
    }
    out.sort((a, b) => a.photo.capturedAt.compareTo(b.photo.capturedAt));
    return out;
  }
}
