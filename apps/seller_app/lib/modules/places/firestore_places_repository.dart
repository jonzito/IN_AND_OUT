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
    final data = place.toMap();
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
    // Panel admin: los eliminados se quitan después de juntar ambas listas,
    // así la copia local de este celular no los vuelve a mostrar.
    return nearby(
      position,
      byId.values.where((p) => !p.deleted),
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

  /// Nombre del archivo guardado. Si la foto se volvió a tomar, lleva la
  /// hora de la foto nueva: así la vieja no se sigue mostrando.
  static String _photoFile(String placeId, String? photoAt) {
    final t = photoAt == null ? null : DateTime.tryParse(photoAt);
    return t == null ? placeId : '${placeId}_${t.millisecondsSinceEpoch}';
  }

  Future<void> _savePhoto(
    String placeId,
    Uint8List jpeg, {
    String? photoAt,
  }) async {
    final dir = await _photoDir();
    final name = _photoFile(placeId, photoAt);
    final tmp = File('${dir.path}/$name.tmp');
    await tmp.writeAsBytes(jpeg, flush: true);
    await tmp.rename('${dir.path}/$name.jpg');
  }

  /// Borra las copias guardadas de la fachada de [placeId].
  Future<void> _forgetPhotos(String placeId) async {
    final dir = await _photoDir();
    await for (final f in dir.list()) {
      final name = f.uri.pathSegments.last;
      if (name == '$placeId.jpg' || name.startsWith('${placeId}_')) {
        await f.delete();
      }
    }
  }

  @override
  Future<Uint8List?> facadeById(String id) async {
    // Las paradas no incluyen la versión de la fachada ni su estado.
    try {
      final doc = await _db
          .collection(Collections.places)
          .doc(id)
          .get()
          .timeout(const Duration(seconds: 8));
      final data = doc.data();
      if (data != null) {
        final place = Place.fromMap(id, data);
        return place.deleted ? null : await facadePhoto(place);
      }
    } catch (_) {
      // Local recién registrado o sin conexión.
    }
    final rows = await (await _mine).query(
      'my_places',
      columns: ['data'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final place = Place.fromMap(
      id,
      (jsonDecode(rows.first['data'] as String) as Map).cast<String, Object?>(),
    );
    return place.deleted ? null : await facadePhoto(place);
  }

  final _photoLoads = <String, Future<Uint8List?>>{};

  @override
  Future<Uint8List?> facadePhoto(Place place) {
    if (!place.hasPhoto) {
      // El administrador la borró: fuera la copia guardada.
      _photoLoads.removeWhere((k, _) => k.startsWith(place.id));
      return _forgetPhotos(place.id).then((_) => null, onError: (_) => null);
    }
    final key = _photoFile(place.id, place.photoAt);
    return _photoLoads[key] ??= _loadPhoto(place).then((b) {
      // Si falló (sin señal), se reintenta la próxima vez.
      if (b == null) _photoLoads.remove(key);
      return b;
    });
  }

  Future<Uint8List?> _loadPhoto(Place place) async {
    try {
      final name = _photoFile(place.id, place.photoAt);
      final f = File('${(await _photoDir()).path}/$name.jpg');
      if (await f.exists()) return await f.readAsBytes();
      final snap = await _db
          .collection(Collections.placePhotos)
          .doc(place.id)
          .get()
          .timeout(const Duration(seconds: 15));
      final b64 = snap.data()?['jpg'];
      if (b64 is! String) return null;
      final jpeg = base64Decode(b64);
      await _forgetPhotos(place.id);
      await _savePhoto(place.id, jpeg, photoAt: place.photoAt);
      return jpeg;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Place> retakeFacade({
    required Place place,
    required CapturedPhoto photo,
    GeoFix? photoFix,
  }) async {
    final updated = place.withNewPhoto(photo.capturedAt);
    try {
      await _forgetPhotos(place.id);
      await _savePhoto(place.id, photo.jpeg, photoAt: updated.photoAt);
    } catch (_) {}
    // Si el local es de este celular, su copia local también cambia.
    final db = await _mine;
    final rows = await db.query(
      'my_places',
      where: 'id = ?',
      whereArgs: [place.id],
    );
    if (rows.isNotEmpty) {
      await db.update(
        'my_places',
        {'data': jsonEncode(updated.toMap())},
        where: 'id = ?',
        whereArgs: [place.id],
      );
    }
    // Primero la foto, luego el aviso en el local (las reglas revisan
    // que la foto ya exista).
    await queue.put(
      collection: Collections.placePhotos,
      docId: place.id,
      merge: false,
      data: placePhotoDoc(
        place: place,
        photo: photo,
        fix: photoFix,
        sellerId: sellerId,
        retake: true,
      ),
    );
    await queue.put(
      collection: Collections.places,
      docId: place.id,
      data: Place.photoRetakenUpdate(photo.capturedAt),
    );
    return updated;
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
///
/// [sellerId] = quien la toma (si se vuelve a tomar puede ser otro vendedor
/// distinto del que registró el local); [retake] marca que se volvió a tomar.
Map<String, Object?> placePhotoDoc({
  required Place place,
  required CapturedPhoto photo,
  GeoFix? fix,
  String? sellerId,
  bool retake = false,
}) => {
  'sellerId': sellerId ?? place.createdBy,
  'placeId': place.id,
  'kind': 'place',
  if (retake) 'retake': true,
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
      retake: retake,
    ))
      f.name,
  ],
  'jpg': base64Encode(photo.jpeg),
};
