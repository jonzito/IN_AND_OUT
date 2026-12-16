import 'dart:async';
import 'dart:typed_data';

import 'package:admin_panel/modules/admin_services.dart';
import 'package:admin_panel/modules/auth/admin_auth.dart';
import 'package:admin_panel/modules/orders_admin/orders_admin_repository.dart';
import 'package:admin_panel/modules/places_admin/places_admin_repository.dart';
import 'package:admin_panel/modules/tasks_admin/tasks_admin_repository.dart';
import 'package:admin_panel/modules/users/users_repository.dart';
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
  @override
  Stream<List<AppUser>> watchUsers() => Stream.value(const [admin, seller]);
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
}) => AdminServices(
  auth: auth ?? FakeAuth(const AdminSignedIn(admin)),
  places: places ?? FakePlaces(const []),
  tasks: tasks ?? FakeTasks(),
  users: FakeUsers(),
  orders: orders ?? FakeOrders(),
);

// PNG de 1x1 para las fotos falsas.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, //
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0, //
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00, //
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82, //
]);
