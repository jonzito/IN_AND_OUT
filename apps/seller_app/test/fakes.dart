import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';
import 'package:seller_app/field_services.dart';
import 'package:seller_app/modules/directions/directions_module.dart';
import 'package:seller_app/modules/forms/forms_module.dart';
import 'package:seller_app/modules/orders/orders_module.dart';
import 'package:seller_app/modules/photos/photos_module.dart';
import 'package:seller_app/modules/places/places_module.dart';
import 'package:seller_app/modules/planned_route/planned_route_module.dart';
import 'package:seller_app/modules/route_map/route_map_module.dart';
import 'package:seller_app/modules/shift/shift_module.dart';
import 'package:seller_app/modules/sync/sync_module.dart';
import 'package:seller_app/modules/tasks/tasks_module.dart';
import 'package:seller_app/modules/visits/queue_visits_service.dart';
import 'package:seller_app/modules/visits/visit_local_store.dart';
import 'package:seller_app/modules/visits/visits_module.dart';

/// Jornada falsa: sin GPS ni Android, para probar las pantallas.
class FakeShiftService implements ShiftService {
  FakeShiftService(this.user);

  final AppUser user;
  final _states = StreamController<ShiftStatus>.broadcast();
  List<ShiftRequirement> missing = [];
  Shift? shift;
  int pending = 0;
  int pendingAfterEnd = 0;

  @override
  Future<List<ShiftRequirement>> missingRequirements() async => missing;

  @override
  Future<void> fix(ShiftRequirement r) async => missing.remove(r);

  @override
  Future<ShiftStatus> load() async =>
      ShiftStatus(shift: shift, pending: pending);

  @override
  Stream<ShiftStatus> watch() => _states.stream;

  @override
  Future<void> start() async {
    shift = Shift.start(sellerId: user.id, now: DateTime(2026, 12, 15, 8));
  }

  @override
  Future<int> end() async {
    shift = null;
    pending = pendingAfterEnd;
    return pendingAfterEnd;
  }

  @override
  Future<int> sendPendingNow() async => pending = 0;

  @override
  void dispose() => _states.close();
}

/// Ruta falsa en memoria (sin SQLite) para probar el mapa.
class FakeRouteStore implements RouteStore {
  final Map<String, List<TrackPoint>> byShift = {};

  @override
  Future<void> add(String shiftId, TrackPoint point) async =>
      (byShift[shiftId] ??= []).add(point);

  @override
  Future<List<TrackPoint>> points(String shiftId) async =>
      List.of(byShift[shiftId] ?? const []);

  @override
  Future<String?> latestShiftId() async =>
      byShift.isEmpty ? null : byShift.keys.last;

  @override
  Future<void> deleteBefore(DateTime time) async {}
}

/// Buzón de la cola en memoria.
class MemoryDocQueue implements DocQueue {
  final docs = <({String collection, String id, Map<String, Object?> data})>[];

  @override
  Future<void> put({
    required String collection,
    required String docId,
    required Map<String, Object?> data,
    bool merge = true,
  }) async => docs.add((collection: collection, id: docId, data: data));
}

/// Visita y fotos en memoria (la real usa SQLite y archivos).
class MemoryVisitStore implements VisitLocalStore {
  Visit? open;
  final photosById = <String, (StoredPhoto, Uint8List)>{};
  final kv = <String, String>{};

  @override
  Future<Visit?> openVisit() async => open;

  @override
  Future<void> saveOpen(Visit visit) async => open = visit;

  @override
  Future<List<StoredPhoto>> photos(String visitId) async => [
    for (final (p, _) in photosById.values)
      if (p.meta.visitId == visitId) p,
  ];

  @override
  Future<void> addPhoto(StoredPhoto photo, Uint8List jpeg) async =>
      photosById[photo.localId] = (photo, jpeg);

  final jpegs = <String, Uint8List>{};

  @override
  Future<void> writeJpeg(String localId, Uint8List jpeg) async =>
      jpegs[localId] = jpeg;

  @override
  Future<Uint8List?> readJpeg(String localId) async =>
      photosById[localId]?.$2 ?? jpegs[localId];

  @override
  Future<void> removePhoto(String localId) async {
    photosById.remove(localId);
    jpegs.remove(localId);
  }

  @override
  Future<void> clear() async {
    open = null;
    photosById.clear();
    jpegs.clear();
  }

  @override
  Future<void> setValue(String key, String? value) async =>
      value == null ? kv.remove(key) : kv[key] = value;

  @override
  Future<String?> value(String key) async => kv[key];
}

/// Locales en memoria.
Uint8List get testFacade => base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class FakePlaces implements PlacesRepository {
  final places = <Place>[];
  final photos = <CapturedPhoto>[];

  @override
  Future<Place> register({
    required String name,
    required String ruc,
    required GeoFix fix,
    required CapturedPhoto photo,
    GeoFix? photoFix,
    String? address,
  }) async {
    photos.add(photo);
    final p = Place.create(
      sellerId: 'v1',
      name: name,
      ruc: ruc,
      fix: fix,
      address: address,
    );
    places.add(p);
    return p;
  }

  @override
  Future<List<Nearby<Place>>> nearbyPlaces(
    LatLng position, {
    double radiusMeters = AppConfig.placesSearchRadiusMeters,
  }) async =>
      nearby(position, places, (p) => p.position, radiusMeters: radiusMeters);

  @override
  Future<Uint8List?> facadeById(String id) async => facades[id];

  final facades = <String, Uint8List>{};

  @override
  Future<Uint8List?> facadePhoto(Place place) async =>
      place.hasPhoto ? facades[place.id] : null;

  /// Fotos de fachada que se volvieron a tomar (panel admin).
  final retaken = <String>[];

  @override
  Future<Place> retakeFacade({
    required Place place,
    required CapturedPhoto photo,
    GeoFix? photoFix,
  }) async {
    retaken.add(place.id);
    facades[place.id] = photo.jpeg;
    final updated = place.withNewPhoto(photo.capturedAt);
    final i = places.indexWhere((p) => p.id == place.id);
    if (i >= 0) places[i] = updated;
    return updated;
  }
}

/// GPS fijo en [here].
class FakeLocation implements LocationProbe {
  FakeLocation(this.here, {this.accuracy = 5});

  LatLng here;
  double accuracy;

  GeoFix get fix =>
      GeoFix(position: here, accuracyMeters: accuracy, time: DateTime.now());

  @override
  Future<GeoFix?> current({
    Duration timeout = const Duration(seconds: 12),
  }) async => fix;

  @override
  Stream<GeoFix> watch() => const Stream.empty();
}

/// Cámara falsa: entrega una "foto" de unos bytes.
class FakeCamera implements PhotoCapture {
  int taken = 0;

  @override
  Future<CapturedPhoto?> take() async {
    taken++;
    return CapturedPhoto(
      jpeg: Uint8List.fromList(List.filled(100, taken)),
      capturedAt: DateTime.now(),
      width: 10,
      height: 10,
    );
  }

  @override
  Future<CapturedPhoto?> recoverLost() async => null;
}

/// Galería falsa: cada selección entrega las fotos de [next].
class FakeGallery implements PhotoGallery {
  List<CapturedPhoto> next = [];

  @override
  Future<List<String>> pick() async => [
    for (var i = 0; i < next.length; i++) '$i',
  ];

  @override
  Future<CapturedPhoto> load(String path) async => next[int.parse(path)];
}

/// Paso 8: actividades en memoria.
class FakeTasks implements TasksRepository {
  FakeTasks([List<VisitTask>? tasks]) : tasks = tasks ?? [];

  final List<VisitTask> tasks;
  final doneIds = <String>[];
  int downloads = 0;

  @override
  Future<int> download() async {
    downloads++;
    return tasks.length;
  }

  @override
  Future<List<VisitTask>> cached() async => [
    for (final t in tasks)
      if (!doneIds.contains(t.id)) t,
  ];

  @override
  Future<void> markDone(
    VisitTask task, {
    required String visitId,
    required DateTime at,
  }) async {
    if (!task.everyVisit) doneIds.add(task.id);
  }
}

/// Formularios en memoria.
class FakeForms implements FormsRepository {
  FakeForms([this.forms = const []]);

  List<CustomForm> forms;
  int downloads = 0;

  @override
  Future<void> download() async => downloads++;

  @override
  Future<List<CustomForm>> cached() async => forms;
}

/// Servicios de campo falsos para el vendedor [user].
FieldServices fakeField(
  AppUser user, {
  FakePlaces? places,
  FakeLocation? location,
  FakeGallery? gallery,
  MemoryVisitStore? store,
  MemoryDocQueue? queue,
  FakeTasks? tasks,
  FakeForms? forms,
  ProductCatalog? products,
  PlannedRouteSource? plannedRoute,
  DirectionsLauncher? directions,
}) {
  final t = tasks ?? FakeTasks();
  final f = forms ?? FakeForms();
  return FieldServices(
    places: places ?? FakePlaces(),
    location: location ?? FakeLocation(const LatLng(-2.17, -79.92)),
    visits: QueueVisitsService(
      sellerId: user.id,
      store: store ?? MemoryVisitStore(),
      queue: queue ?? MemoryDocQueue(),
      taskRepo: t,
      formsRepo: f,
    ),
    camera: FakeCamera(),
    gallery: gallery ?? FakeGallery(),
    tasks: t,
    products: products ?? memoryCatalog(),
    forms: f,
    plannedRoute: plannedRoute,
    directions: directions ?? FakeDirections(),
  );
}

/// Paso 10: ruta planificada en memoria.
class FakePlannedSource implements PlannedRouteSource {
  FakePlannedSource([this.route]);

  PlannedRoute? route;
  final visited = <String>{};

  @override
  Future<PlannedRoute?> today() async => route;

  @override
  Future<Set<String>> visitedToday() async => {...visited};

  @override
  Future<void> markVisited(String placeId) async => visited.add(placeId);
}

/// Mapas falsos: anotan el destino en vez de abrir Google Maps.
class FakeDirections implements DirectionsLauncher {
  FakeDirections({this.opens = true});

  final bool opens;
  final destinations = <LatLng>[];

  @override
  Future<bool> open(LatLng destination) async {
    destinations.add(destination);
    return opens;
  }
}

/// Paso 9: catálogo local en memoria.
RememberedProductsCatalog memoryCatalog([Map<String, String>? kv]) {
  final m = kv ?? <String, String>{};
  return RememberedProductsCatalog(
    load: () async => m['items'],
    save: (json) async => m['items'] = json,
  );
}
