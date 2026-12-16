/// Nombres de colecciones de Firestore y rutas de Cloud Storage.
/// Un solo lugar para que la app, el panel y las reglas no se desalineen.
abstract final class Collections {
  static const users = 'users';
  static const shifts = 'shifts';
  static const trackBatches = 'trackBatches';
  static const places = 'places';
  static const visits = 'visits';
  static const tasks = 'tasks';
  static const photos = 'photos';

  /// Paso 7: foto de la fachada de cada local (id = id del local).
  static const placePhotos = 'placePhotos';
  static const orders = 'orders';

  /// Paso 10: ruta planificada por el administrador
  /// (id = `<vendedor>_<AAAA-MM-DD>`).
  static const plannedRoutes = 'plannedRoutes';

  /// Paso 10b: rutas guardadas con nombre y programación.
  static const routeTemplates = 'routeTemplates';

  /// Paso 10b: última posición de cada vendedor (id = uid; se sobrescribe
  /// en cada envío). El mapa "Ahora" del panel lee solo esto.
  static const lastPositions = 'lastPositions';
  static const forms = 'forms';
}

enum PhotoKind { before, after }

abstract final class StoragePaths {
  /// `photos/<vendedor>/<AAAA-MM-DD>/<visita>_<before|after>.jpg`
  static String photo({
    required String sellerId,
    required DateTime day,
    required String visitId,
    required PhotoKind kind,
  }) {
    final d =
        '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    return 'photos/$sellerId/$d/${visitId}_${kind.name}.jpg';
  }
}
