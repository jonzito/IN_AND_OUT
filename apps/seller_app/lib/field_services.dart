import 'package:inout_core/inout_core.dart';

import 'modules/photos/image_picker_capture.dart';
import 'modules/photos/photos_module.dart';
import 'modules/places/firestore_places_repository.dart';
import 'modules/places/geolocator_location_probe.dart';
import 'modules/places/places_module.dart';
import 'modules/sync/file_outbox_inbox.dart';
import 'modules/tasks/firestore_tasks_repository.dart';
import 'modules/tasks/tasks_module.dart';
import 'modules/visits/queue_visits_service.dart';
import 'modules/visits/visit_local_store.dart';
import 'modules/visits/visits_module.dart';

/// Servicios del trabajo en campo (Pasos 7 y 8): locales, ubicación,
/// visitas, cámara y actividades. En pruebas se reemplazan por falsos.
class FieldServices {
  const FieldServices({
    required this.places,
    required this.location,
    required this.visits,
    required this.camera,
    required this.tasks,
  });

  /// Versión real para el vendedor [user].
  factory FieldServices.real(AppUser user) {
    final queue = LazyDocQueue();
    final tasks = FirestoreTasksRepository(sellerId: user.id, queue: queue);
    return FieldServices(
      places: FirestorePlacesRepository(sellerId: user.id, queue: queue),
      location: GeolocatorLocationProbe(),
      visits: QueueVisitsService(
        sellerId: user.id,
        store: SqliteVisitLocalStore(),
        queue: queue,
        taskRepo: tasks,
      ),
      camera: ImagePickerCapture(),
      tasks: tasks,
    );
  }

  final PlacesRepository places;
  final LocationProbe location;
  final VisitsService visits;
  final PhotoCapture camera;
  final TasksRepository tasks;
}

typedef FieldServicesFactory = FieldServices Function(AppUser user);
