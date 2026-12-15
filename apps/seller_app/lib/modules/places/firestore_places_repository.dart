import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../photos/photos_module.dart';
import '../sync/sync_module.dart';
import 'places_module.dart';

/// Locales en Firestore + copia en el celular de los que registró este
/// vendedor (así los ve al instante aunque aún no se hayan enviado).
///
/// Para leer pocos documentos (plan gratis), se pide a Firestore solo la
/// zona: la celda geohash de 6 letras y sus 8 vecinas (unos 3.6 x 1.8 km).
class FirestorePlacesRepository implements PlacesRepository {
  FirestorePlacesRepository({
    required this.sellerId,
    required this.queue,
    FirebaseFirestore? db,
  }) : _dbOverride = db;

  final String sellerId;
  final DocQueue queue;
  final FirebaseFirestore? _dbOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;
  Future<Database>? _local;

  Future<Database> get _mine => _local ??= _openLocal();

  static Future<Database> _openLocal() async => openDatabase(
    '${await getDatabasesPath()}/inout_places.db',
    version: 1,
    onCreate: (db, _) => db.execute('''
      CREATE TABLE my_places (
        id TEXT PRIMARY KEY,
        gh6 TEXT NOT NULL,
        data TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    '''),
  );

  @override
  Future<Place> register({
    required String name,
    required String ruc,
    required GeoFix fix,
    required CapturedPhoto photo,
    GeoFix? photoFix,
    String? address,
  }) async {
    final place = Place.create(
      sellerId: sellerId,
      name: name,
      ruc: ruc,
      fix: fix,
      address: address,
    );
    final data = {...place.toMap(), 'hasPhoto': true};
    // Paso 8b: copia de la fachada para las tarjetas (sin gastar lecturas).
    try {
      await _savePhoto(place.id, photo.jpeg);
    } catch (_) {}
    // Primero la copia local (para verlo ya), luego la cola de envío.
    await (await _mine).insert('my_places', {
      'id': place.id,
      'gh6': place.gh6,
      'data': jsonEncode(data),
      'created_at': place.createdAt.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    // La foto primero: cuando el local llega al panel, su foto ya llegó.
    await queue.put(
      collection: Collections.placePhotos,
      docId: place.id,
      merge: false,
      data: placePhotoDoc(place: place, photo: photo, fix: photoFix),
    );
    await queue.put(
      collection: Collections.places,
      docId: place.id,
      data: data,
      merge: false,
    );
    return place;
  }

  @override
  Future<List<Nearby<Place>>> nearbyPlaces(
    LatLng position, {
    double radiusMeters = AppConfig.placesSearchRadiusMeters,
  }) async {
    final cells = Geohash.cellAndNeighbors(position);
    final byId = <String, Place>{};
    for (final p in await _fromServer(cells)) {
      byId[p.id] = p;
    }
    for (final p in await _fromLocal(cells)) {
      byId.putIfAbsent(p.id, () => p);
    }
    return nearby(
      position,
      byId.values,
      (p) => p.position,
      radiusMeters: radiusMeters,
    );
  }

  /// Carpeta con las fachadas ya vistas (no se vuelven a descargar).
  Future<Directory> _photoDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/place_photos');
    await dir.create(recursive: true);
    return dir;
  }

  Future<void> _savePhoto(String placeId, Uint8List jpeg) async {
    final dir = await _photoDir();
    final tmp = File('${dir.path}/$placeId.tmp');
    await tmp.writeAsBytes(jpeg, flush: true);
    await tmp.rename('${dir.path}/$placeId.jpg');
  }

  final _photoLoads = <String, Future<Uint8List?>>{};

  @override
  Future<Uint8List?> facadePhoto(String placeId) =>
      _photoLoads[placeId] ??= _loadPhoto(placeId).then((b) {
        // Si falló (sin señal), se reintenta la próxima vez.
        if (b == null) _photoLoads.remove(placeId);
        return b;
      });

  Future<Uint8List?> _loadPhoto(String placeId) async {
    try {
      final f = File('${(await _photoDir()).path}/$placeId.jpg');
      if (await f.exists()) return await f.readAsBytes();
      final snap = await _db
          .collection(Collections.placePhotos)
          .doc(placeId)
          .get()
          .timeout(const Duration(seconds: 15));
      final b64 = snap.data()?['jpg'];
      if (b64 is! String) return null;
      final jpeg = base64Decode(b64);
      await _savePhoto(placeId, jpeg);
      return jpeg;
    } catch (_) {
      return null;
    }
  }

  Future<List<Place>> _fromServer(List<String> cells) async {
    final query = _db
        .collection(Collections.places)
        .where('gh6', whereIn: cells);
    QuerySnapshot<Map<String, dynamic>> snap;
    try {
      // Con señal: datos al día. Sin señal o lenta: lo guardado en el celular.
      snap = await query.get().timeout(const Duration(seconds: 10));
    } catch (_) {
      try {
        snap = await query.get(const GetOptions(source: Source.cache));
      } catch (_) {
        return const [];
      }
    }
    final out = <Place>[];
    for (final d in snap.docs) {
      try {
        out.add(Place.fromMap(d.id, d.data()));
      } catch (_) {
        // Un documento mal formado no debe romper la lista.
      }
    }
    return out;
  }

  Future<List<Place>> _fromLocal(List<String> cells) async {
    final db = await _mine;
    // Los ya enviados hace más de una semana se leen de Firestore.
    await db.delete(
      'my_places',
      where: 'created_at < ?',
      whereArgs: [
        DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch,
      ],
    );
    final rows = await db.query(
      'my_places',
      where: 'gh6 IN (${List.filled(cells.length, '?').join(',')})',
      whereArgs: cells,
    );
    return [
      for (final r in rows)
        Place.fromMap(
          r['id'] as String,
          (jsonDecode(r['data'] as String) as Map).cast<String, Object?>(),
        ),
    ];
  }
}

/// Documento de la foto de fachada (colección `placePhotos`, id = local).
Map<String, Object?> placePhotoDoc({
  required Place place,
  required CapturedPhoto photo,
  GeoFix? fix,
}) => {
  'sellerId': place.createdBy,
  'placeId': place.id,
  'kind': 'place',
  'capturedAt': photo.capturedAt.toUtc().toIso8601String(),
  if (photo.exifAt != null) 'exifAt': photo.exifAt!.toUtc().toIso8601String(),
  if (fix != null) ...fix.toMap(),
  'w': photo.width,
  'h': photo.height,
  'bytes': photo.jpeg.length,
  'flags': [
    for (final f in auditPlacePhoto(
      place: place,
      capturedAt: photo.capturedAt,
      exifAt: photo.exifAt,
      fix: fix,
    ))
      f.name,
  ],
  'jpg': base64Encode(photo.jpeg),
};
