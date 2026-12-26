import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'admin_services.dart';
import 'events/events_page.dart';
import 'forms_builder/forms_admin_page.dart';
import 'live_map/live_map_page.dart';
import 'orders_admin/orders_admin_page.dart';
import 'places_admin/places_admin_page.dart';
import 'planned_routes/planned_routes_page.dart';
import 'products_admin/products_admin_page.dart';
import 'progress/progress_page.dart';
import 'routes_map/routes_map_page.dart';
import 'stats/stats_page.dart';
import 'tasks_admin/tasks_admin_page.dart';
import 'tasks_admin/tasks_admin_repository.dart';
import 'users/users_admin_page.dart';
import 'visits_report/visits_report_page.dart';

/// Datos que comparten las pantallas del panel (se leen una sola vez y se
/// actualizan solos).
class AdminData {
  const AdminData({
    required this.admin,
    required this.places,
    required this.tasks,
    required this.users,
    this.templates = const [],
  });

  final AppUser admin;
  final List<Place> places;
  final List<AdminTask> tasks;
  final List<AppUser> users;

  /// Paso 10b: rutas guardadas con nombre (todas).
  final List<RouteTemplate> templates;

  /// Ruta que vale para [sellerId] en [day] (la del día o la programada).
  PlannedRoute? routeFor(String sellerId, DateTime day, PlannedRoute? own) =>
      resolveDayRoute(
        dayRoute: own,
        templates: templates,
        sellerId: sellerId,
        day: day,
      );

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

/// Módulos del menú, en orden.
const adminDestinations = [
  (Icons.storefront_outlined, Icons.storefront, 'Locales'),
  (Icons.checklist_outlined, Icons.checklist, 'Actividades'),
  (Icons.assignment_outlined, Icons.assignment, 'Formularios'),
  (Icons.inventory_2_outlined, Icons.inventory_2, 'Productos'),
  (Icons.receipt_long_outlined, Icons.receipt_long, 'Pedidos'),
  (Icons.fact_check_outlined, Icons.fact_check, 'Visitas'),
  (Icons.rule_outlined, Icons.rule, 'Avance'),
  (Icons.map_outlined, Icons.map, 'Mapa de rutas'),
  (Icons.alt_route_outlined, Icons.alt_route, 'Planificar'),
  (Icons.insights_outlined, Icons.insights, 'Estadísticas'),
  (Icons.my_location_outlined, Icons.my_location, 'Ahora'),
  (Icons.history_outlined, Icons.history, 'Eventos'),
  (Icons.group_outlined, Icons.group, 'Usuarios'),
];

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
  List<RouteTemplate> _templates = const [];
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
      )
      // Si fallan (reglas aún sin publicar) el panel sigue sin ellas.
      ..add(
        s.plannedRoutes.watchTemplates().listen(
          (v) => setState(() => _templates = v),
          onError: (_) {},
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
            templates: _templates,
          );
    final extended = MediaQuery.sizeOf(context).width >= 980;
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final services = widget.services;
    final body = _error != null
        ? Center(child: Text(_error!))
        : data == null
        ? const Center(child: CircularProgressIndicator())
        : switch (adminDestinations[_tab].$3) {
            'Locales' => PlacesAdminPage(services: services, data: data),
            'Actividades' => TasksAdminPage(services: services, data: data),
            'Formularios' => FormsAdminPage(services: services, data: data),
            'Productos' => ProductsAdminPage(services: services, data: data),
            'Pedidos' => OrdersAdminPage(services: services, data: data),
            'Visitas' => VisitsReportPage(services: services, data: data),
            'Avance' => ProgressPage(services: services, data: data),
            'Mapa de rutas' => RoutesMapPage(services: services, data: data),
            'Planificar' => PlannedRoutesPage(services: services, data: data),
            'Estadísticas' => StatsPage(services: services, data: data),
            'Ahora' => LiveMapPage(services: services, data: data),
            'Eventos' => EventsPage(services: services, data: data),
            _ => UsersAdminPage(services: services, data: data),
          };
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: extended ? 76 : 56,
        title: Image.asset(
          'assets/operfel.png',
          height: extended ? 62 : 46,
          semanticLabel: 'Operfel · IN AND OUT · Panel',
        ),
        actions: [
          if (wide)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 240),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Center(
                  child: Text(
                    widget.admin.name.isEmpty
                        ? widget.admin.email
                        : widget.admin.name,
                    style: Theme.of(context).textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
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
                // Son muchos módulos: si la ventana es baja, el menú se desplaza.
                LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: IntrinsicHeight(
                        child: NavigationRail(
                          minWidth: 100,
                          selectedIndex: _tab,
                          onDestinationSelected: (i) =>
                              setState(() => _tab = i),
                          extended: extended,
                          minExtendedWidth: 206,
                          labelType: extended
                              ? NavigationRailLabelType.none
                              : NavigationRailLabelType.all,
                          destinations: [
                            for (final (icon, selected, label)
                                in adminDestinations)
                              NavigationRailDestination(
                                icon: Icon(icon),
                                selectedIcon: Icon(selected),
                                label: Text(
                                  label,
                                  style: TextStyle(
                                    fontWeight:
                                        adminDestinations[_tab].$3 == label
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      // En pantallas angostas los módulos van en un menú lateral.
      drawer: wide
          ? null
          : NavigationDrawer(
              selectedIndex: _tab,
              onDestinationSelected: (i) {
                setState(() => _tab = i);
                Navigator.pop(context);
              },
              children: [
                const SizedBox(height: 12),
                for (final (icon, selected, label) in adminDestinations)
                  NavigationDrawerDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(selected),
                    label: Text(
                      label,
                      style: TextStyle(
                        fontWeight: adminDestinations[_tab].$3 == label
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
