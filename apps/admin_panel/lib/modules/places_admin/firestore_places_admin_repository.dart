import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'places_admin_repository.dart';

/// Locales del panel en Firestore.
class FirestorePlacesAdminRepository implements PlacesAdminRepository {
  FirestorePlacesAdminRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Tope para el plan gratis (50 000 lecturas al día). Alcanza de sobra
  /// para las pruebas; con más locales se agregará paginación o filtro por
  /// zona.
  static const maxPlaces = 1000;

  @override
  Stream<List<Place>> watchPlaces() => _db
      .collection(Collections.places)
      .orderBy('createdAt', descending: true)
      .limit(maxPlaces)
      .snapshots()
      .map(
        (snap) => [
          for (final d in snap.docs)
            if (_parse(d.id, d.data()) case final p? when !p.deleted) p,
        ],
      );

  static Place? _parse(String id, Map<String, Object?> data) {
    try {
      return Place.fromMap(id, data);
    } catch (_) {
      return null; // un documento mal formado no rompe la lista
    }
  }

  // Las fotos pesan (~150 KB): se guardan en memoria para no volver a
  // descargarlas (ni gastar lecturas) cada vez que se dibuja la lista.
  final _photos = <String, Future<FacadePhoto?>>{};

  @override
  Future<FacadePhoto?> facadePhoto(String placeId) =>
      _photos[placeId] ??= _loadPhoto(placeId).then((p) {
        if (p == null) _photos.remove(placeId);
        return p;
      });

  Future<FacadePhoto?> _loadPhoto(String placeId) async {
    final snap = await _db
        .collection(Collections.placePhotos)
        .doc(placeId)
        .get();
    final m = snap.data();
    final b64 = m?['jpg'];
    if (m == null || b64 is! String) return null;
    return FacadePhoto(
      jpeg: base64Decode(b64),
      capturedAt: DateTime.tryParse(m['capturedAt'] as String? ?? ''),
      sellerId: m['sellerId'] as String?,
      flags: [for (final f in (m['flags'] as List?) ?? const []) f.toString()],
      retake: m['retake'] == true,
    );
  }

  @override
  Future<void> removePhoto(Place place, {required String adminId}) async {
    final batch = _db.batch()
      ..delete(_db.collection(Collections.placePhotos).doc(place.id))
      ..set(
        _db.collection(Collections.places).doc(place.id),
        Place.photoRemovedUpdate(adminId: adminId, at: DateTime.now()),
        SetOptions(merge: true),
      );
    await batch.commit();
    _photos.remove(place.id);
  }

  @override
  Future<void> deletePlace(Place place, {required String adminId}) async {
    final tasks = await _db
        .collection(Collections.tasks)
        .where('placeId', isEqualTo: place.id)
        .get();
    final batch = _db.batch()
      ..set(
        _db.collection(Collections.places).doc(place.id),
        Place.deletedUpdate(adminId: adminId, at: DateTime.now()),
        SetOptions(merge: true),
      )
      ..delete(_db.collection(Collections.placePhotos).doc(place.id));
    for (final t in tasks.docs) {
      batch.delete(t.reference);
    }
    await batch.commit();
    _photos.remove(place.id);
  }
}
