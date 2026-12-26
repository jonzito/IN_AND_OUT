import 'dart:async';
import 'dart:typed_data';

import 'package:admin_panel/modules/admin_services.dart';
import 'package:admin_panel/modules/auth/admin_auth.dart';
import 'package:admin_panel/modules/common/file_dialogs.dart';
import 'package:admin_panel/modules/events/events.dart';
import 'package:admin_panel/modules/forms_builder/forms_admin_repository.dart';
import 'package:admin_panel/modules/live_map/live_repository.dart';
import 'package:admin_panel/modules/orders_admin/orders_admin_repository.dart';
import 'package:admin_panel/modules/places_admin/places_admin_repository.dart';
import 'package:admin_panel/modules/planned_routes/planned_routes_repository.dart';
import 'package:admin_panel/modules/products_admin/products_admin_repository.dart';
import 'package:admin_panel/modules/routes_map/routes_repository.dart';
import 'package:admin_panel/modules/stats/stats.dart';
import 'package:admin_panel/modules/tasks_admin/tasks_admin_repository.dart';
import 'package:admin_panel/modules/users/users_repository.dart';
import 'package:admin_panel/modules/visits_report/visits_report_repository.dart';
import 'package:inout_core/inout_core.dart';

const admin = AppUser(
  id: 'a1',
  name: 'Admin Prueba',
  email: 'a@x.com',
  role: UserRole.admin,
);
const seller = AppUser(
  id: 'v1',
  name: 'Vendedor Uno',
  email: 'v1@x.com',
  role: UserRole.seller,
);

class FakeAuth implements AdminAuth {
  FakeAuth([AdminAuthState initial = const AdminSignedOut()])
    : _state = initial;

  AdminAuthState _state;
  final _ctrl = StreamController<AdminAuthState>.broadcast();

  /// Perfil que "tiene" la cuenta que entra con correo.
  AppUser? profile = admin;

  @override
  Stream<AdminAuthState> watch() async* {
    yield _state;
    yield* _ctrl.stream;
  }

  void _emit(AdminAuthState s) {
    _state = s;
    _ctrl.add(s);
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (password != 'ok') {
      throw const AdminAuthFailure('Correo o contraseña incorrectos.');
    }
    final why = adminRejection(profile);
    _emit(why == null ? AdminSignedIn(profile!) : AdminRejected(why));
  }

  @override
  Future<void> signInWithGoogle() async {}

  @override
  Future<void> signOut() async => _emit(const AdminSignedOut());
}

Place place(String id, String name, {bool hasPhoto = true}) =>
    Place.fromMap(id, {
      'name': name,
      'ruc': '0912345678001',
      'lat': -2.17,
      'lng': -79.92,
      'createdBy': 'v1',
      'createdAt': '2026-12-15T15:00:00.000Z',
      'hasPhoto': hasPhoto,
    });

class FakePlaces implements PlacesAdminRepository {
  FakePlaces(List<Place> initial) : places = [...initial];

  final List<Place> places;
  final _ctrl = StreamController<List<Place>>.broadcast();
  final removedPhotos = <String>[];
  final deleted = <String>[];

  void _push() => _ctrl.add([
    for (final p in places)
      if (!p.deleted) p,
  ]);

  @override
  Stream<List<Place>> watchPlaces() async* {
    yield [...places];
    yield* _ctrl.stream;
  }

  @override
  Future<FacadePhoto?> facadePhoto(String placeId) async =>
      FacadePhoto(jpeg: _png, flags: const ['farFromPlace']);

  @override
  Future<void> removePhoto(Place p, {required String adminId}) async {
    removedPhotos.add(p.id);
    final i = places.indexWhere((x) => x.id == p.id);
    places[i] = Place.fromMap(p.id, {
      ...p.toMap(),
      ...Place.photoRemovedUpdate(adminId: adminId, at: DateTime(2026)),
    });
    _push();
  }

  @override
  Future<void> deletePlace(Place p, {required String adminId}) async {
    deleted.add(p.id);
    places.removeWhere((x) => x.id == p.id);
    _push();
  }
}

class FakeTasks implements TasksAdminRepository {
  final tasks = <AdminTask>[];
  final _ctrl = StreamController<List<AdminTask>>.broadcast();
  final created = <Map<String, Object?>>[];

  @override
  Stream<List<AdminTask>> watchTasks() async* {
    yield [...tasks];
    yield* _ctrl.stream;
  }

  @override
  Future<void> create({
    required String title,
    required String assignedTo,
    required String adminId,
    String? placeId,
    bool everyVisit = false,
    bool required = true,
  }) async {
    final doc = VisitTask.newDoc(
      title: title,
      assignedTo: assignedTo,
      createdBy: adminId,
      at: DateTime(2026),
      placeId: placeId,
      everyVisit: everyVisit,
      required: required,
    );
    created.add(doc);
    tasks.add(AdminTask.fromMap('n${created.length}', doc));
    _ctrl.add([...tasks]);
  }

  @override
  Future<void> delete(String taskId) async {
    tasks.removeWhere((t) => t.task.id == taskId);
    _ctrl.add([...tasks]);
  }
}

class FakeUsers implements UsersRepository {
  FakeUsers([List<AppUser>? initial])
    : users = [
        ...(initial ?? const [admin, seller]),
      ];

  final List<AppUser> users;
  final _ctrl = StreamController<List<AppUser>>.broadcast();
  final resets = <String>[];

  @override
  Stream<List<AppUser>> watchUsers() async* {
    yield [...users];
    yield* _ctrl.stream;
  }

  @override
  Future<String> create({
    required String name,
    required String email,
    required String password,
    required UserRole role,
    required String adminId,
  }) async {
    if (users.any((u) => u.email == email.trim())) {
      throw const UserAdminFailure('Ese correo ya tiene cuenta.');
    }
    final id = 'n${users.length}';
    users.add(AppUser(id: id, name: name.trim(), email: email, role: role));
    _ctrl.add([...users]);
    return id;
  }

  @override
  Future<void> update(
    AppUser user, {
    required String adminId,
    String? name,
    UserRole? role,
    bool? active,
  }) async {
    final i = users.indexWhere((u) => u.id == user.id);
    users[i] = AppUser(
      id: user.id,
      name: name ?? user.name,
      email: user.email,
      role: role ?? user.role,
      active: active ?? user.active,
    );
    _ctrl.add([...users]);
  }

  @override
  Future<void> sendPasswordReset(String email) async => resets.add(email);
}

/// Paso 10: visitas por día (clave = día local a medianoche).
class FakeVisits implements VisitsReportRepository {
  final byDay = <DateTime, List<AdminVisit>>{};
  final photosByVisit = <String, List<AdminPhoto>>{};

  @override
  Stream<List<AdminVisit>> watchDay(DateTime day) =>
      Stream.value(byDay[day] ?? const []);

  @override
  Future<List<AdminVisit>> range(DateTime from, DateTime to) async => [
    for (final e in byDay.entries)
      if (!e.key.isBefore(from) && e.key.isBefore(to)) ...e.value,
  ];

  @override
  Future<List<AdminPhoto>> photos(String visitId) async =>
      photosByVisit[visitId] ?? const [];
}

class FakeRoutes implements RoutesRepository {
  final bySeller = <String, List<TrackPoint>>{};
  final asked = <(String, DateTime)>[];

  @override
  Future<List<TrackPoint>> dayPoints(String sellerId, DateTime day) async {
    asked.add((sellerId, day));
    return bySeller[sellerId] ?? const [];
  }
}

class FakePlanned implements PlannedRoutesRepository {
  final routes = <String, PlannedRoute>{};
  final saved = <PlannedRoute>[];
  final _ctrl = StreamController<void>.broadcast();

  @override
  Stream<PlannedRoute?> watch(String sellerId, DateTime day) async* {
    final id = PlannedRoute.idFor(sellerId, day);
    yield routes[id];
    await for (final _ in _ctrl.stream) {
      yield routes[id];
    }
  }

  @override
  Future<List<PlannedRoute>> range(DateTime from, DateTime to) async =>
      routes.values.toList();

  @override
  Future<void> save(PlannedRoute route, {required String adminId}) async {
    saved.add(route);
    routes[route.id] = route;
    _ctrl.add(null);
  }

  @override
  Future<void> delete(String sellerId, DateTime day) async {
    routes.remove(PlannedRoute.idFor(sellerId, day));
    _ctrl.add(null);
  }

  final templates = <String, RouteTemplate>{};
  final _tctrl = StreamController<List<RouteTemplate>>.broadcast();

  List<RouteTemplate> get _sorted =>
      templates.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  @override
  Stream<List<RouteTemplate>> watchTemplates() async* {
    yield _sorted;
    yield* _tctrl.stream;
  }

  @override
  Future<void> saveTemplate(RouteTemplate t, {required String adminId}) async {
    templates[t.id] = t;
    _tctrl.add(_sorted);
  }

  @override
  Future<void> deleteTemplate(String id) async {
    templates.remove(id);
    _tctrl.add(_sorted);
  }
}

class FakeStats implements StatsSource {
  FakeStats([this.input = const StatsInput()]);

  StatsInput input;
  final asked = <(DateTime, DateTime)>[];

  @override
  Future<StatsInput> load(DateTime from, DateTime to) async {
    asked.add((from, to));
    return input;
  }
}

/// Paso 9: pedidos por día (clave = día local a medianoche).
class FakeOrders implements OrdersAdminRepository {
  final byDay = <DateTime, List<AdminOrder>>{};
  final asked = <DateTime>[];

  @override
  Stream<List<AdminOrder>> watchDay(DateTime day) {
    asked.add(day);
    return Stream.value(byDay[day] ?? const []);
  }
}

AdminServices fakeServices({
  FakeAuth? auth,
  FakePlaces? places,
  FakeTasks? tasks,
  FakeOrders? orders,
  FakeUsers? users,
  FakeVisits? visits,
  FakeRoutes? routes,
  FakePlanned? planned,
  FakeStats? stats,
  FakeLive? live,
  FakeEvents? events,
  FakeProducts? products,
  FakeForms? forms,
  FakeAnswers? answers,
  FakeFiles? files,
}) {
  final v = visits ?? FakeVisits();
  return AdminServices(
    auth: auth ?? FakeAuth(const AdminSignedIn(admin)),
    places: places ?? FakePlaces(const []),
    tasks: tasks ?? FakeTasks(),
    users: users ?? FakeUsers(),
    orders: orders ?? FakeOrders(),
    visits: v,
    routes: routes ?? FakeRoutes(),
    plannedRoutes: planned ?? FakePlanned(),
    stats: stats ?? FakeStats(),
    live: live ?? FakeLive(),
    events: events ?? FakeEvents(),
    products: products ?? FakeProducts(),
    forms: forms ?? FakeForms(),
    formAnswers: answers ?? FakeAnswers(),
    files: files ?? FakeFiles(),
    // Sin mapa de fondo en las pruebas (no se descarga nada).
  );
}

class FakeProducts implements ProductsAdminRepository {
  FakeProducts([this.items = const []]);

  List<CatalogItem> items;
  final _ctrl = StreamController<ProductList>.broadcast();

  @override
  Stream<ProductList> watch() async* {
    yield ProductList(items: items);
    yield* _ctrl.stream;
  }

  @override
  Future<void> save(List<CatalogItem> next, {required String adminId}) async {
    items = next;
    _ctrl.add(ProductList(items: items));
  }
}

class FakeForms implements FormsAdminRepository {
  FakeForms([List<CustomForm> initial = const []]) : forms = [...initial];

  final List<CustomForm> forms;
  final _ctrl = StreamController<List<CustomForm>>.broadcast();

  @override
  Stream<List<CustomForm>> watchForms() async* {
    yield [...forms];
    yield* _ctrl.stream;
  }

  @override
  Future<void> save(CustomForm form, {required String adminId}) async {
    final i = forms.indexWhere((f) => f.id == form.id);
    i < 0 ? forms.add(form) : forms[i] = form;
    _ctrl.add([...forms]);
  }

  @override
  Future<void> delete(String formId) async {
    forms.removeWhere((f) => f.id == formId);
    _ctrl.add([...forms]);
  }
}

class FakeAnswers implements FormAnswersRepository {
  FakeAnswers([this.answers = const []]);

  List<FormAnswer> answers;

  @override
  Future<List<FormAnswer>> range(DateTime from, DateTime to) async => [
    for (final a in answers)
      if (!a.visitAt.isBefore(from) && a.visitAt.isBefore(to)) a,
  ];

  @override
  Future<List<FormAnswer>> ofVisit(String visitId) async => [
    for (final a in answers)
      if (a.visitId == visitId) a,
  ];

  @override
  Future<Map<String, Uint8List>> photos(String visitId) async => {
    for (final a in answers)
      for (final q in a.answers)
        for (final p in q.photos) p.id: _png,
  };
}

class FakeFiles implements FileDialogs {
  Uint8List? toOpen;
  final saved = <String, Uint8List>{};

  @override
  Future<Uint8List?> openXlsx() async => toOpen;

  @override
  Future<void> saveXlsx(String name, Uint8List bytes) async =>
      saved[name] = bytes;
}

class FakeEvents implements EventsSource {
  FakeEvents([this.input = const EventsInput()]);

  EventsInput input;
  final asked = <(DateTime, DateTime)>[];

  @override
  Stream<EventsInput> watch(DateTime from, DateTime to) {
    asked.add((from, to));
    return Stream.value(input);
  }
}

class FakeLive implements LiveRepository {
  FakeLive([this.snapshot = const LiveSnapshot()]);

  LiveSnapshot snapshot;

  @override
  Stream<LiveSnapshot> watch({Duration window = const Duration(hours: 12)}) =>
      Stream.value(snapshot);
}

/// PNG de 1x1 para las fotos falsas.
Uint8List get onePixelPng => _png;

// PNG de 1x1 para las fotos falsas.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, //
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0, //
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00, //
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82, //
]);
