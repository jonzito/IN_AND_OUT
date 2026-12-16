import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'admin_services.dart';
import 'orders_admin/orders_admin_page.dart';
import 'places_admin/places_admin_page.dart';
import 'tasks_admin/tasks_admin_page.dart';
import 'tasks_admin/tasks_admin_repository.dart';

/// Datos que comparten las pantallas del panel (se leen una sola vez y se
/// actualizan solos).
class AdminData {
  const AdminData({
    required this.admin,
    required this.places,
    required this.tasks,
    required this.users,
  });

  final AppUser admin;
  final List<Place> places;
  final List<AdminTask> tasks;
  final List<AppUser> users;

  /// Vendedores activos (a quienes se les puede asignar actividades).
  List<AppUser> get sellers => [
    for (final u in users)
      if (u.active && u.role == UserRole.seller) u,
  ];

  String userName(String? id) {
    if (id == null) return '';
    if (id == VisitTask.everyone) return 'Todos los vendedores';
    for (final u in users) {
      if (u.id == id) return u.name.isEmpty ? u.email : u.name;
    }
    return 'Usuario desconocido';
  }

  Place? place(String? id) {
    for (final p in places) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Actividades sin hacer de un local.
  int pendingFor(String placeId) =>
      tasks.where((t) => !t.task.done && t.task.placeId == placeId).length;
}

class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key, required this.services, required this.admin});

  final AdminServices services;
  final AppUser admin;

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  int _tab = 0;
  List<Place>? _places;
  List<AdminTask>? _tasks;
  List<AppUser>? _users;
  String? _error;
  final _subs = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    void onError(Object e) {
      if (mounted) setState(() => _error = 'No se pudieron leer los datos: $e');
    }

    final s = widget.services;
    _subs
      ..add(
        s.places.watchPlaces().listen(
          (v) => setState(() => _places = v),
          onError: onError,
        ),
      )
      ..add(
        s.tasks.watchTasks().listen(
          (v) => setState(() => _tasks = v),
          onError: onError,
        ),
      )
      ..add(
        s.users.watchUsers().listen(
          (v) => setState(() => _users = v),
          onError: onError,
        ),
      );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final places = _places, tasks = _tasks, users = _users;
    final data = places == null || tasks == null || users == null
        ? null
        : AdminData(
            admin: widget.admin,
            places: places,
            tasks: tasks,
            users: users,
          );
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final body = _error != null
        ? Center(child: Text(_error!))
        : data == null
        ? const Center(child: CircularProgressIndicator())
        : switch (_tab) {
            0 => PlacesAdminPage(services: widget.services, data: data),
            1 => TasksAdminPage(services: widget.services, data: data),
            _ => OrdersAdminPage(services: widget.services, data: data),
          };
    const destinations = [
      (Icons.storefront_outlined, Icons.storefront, 'Locales'),
      (Icons.checklist_outlined, Icons.checklist, 'Actividades'),
      (Icons.receipt_long_outlined, Icons.receipt_long, 'Pedidos'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('in and out · Panel'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Text(
                widget.admin.name.isEmpty
                    ? widget.admin.email
                    : widget.admin.name,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Salir',
            icon: const Icon(Icons.logout),
            onPressed: () => unawaited(widget.services.auth.signOut()),
          ),
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tab,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final (icon, selected, label) in destinations)
                      NavigationRailDestination(
                        icon: Icon(icon),
                        selectedIcon: Icon(selected),
                        label: Text(label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                for (final (icon, selected, label) in destinations)
                  NavigationDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(selected),
                    label: label,
                  ),
              ],
            ),
    );
  }
}
