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

  /// Formularios que arma el administrador, sus respuestas
  /// (id = `<visita>_<formulario>`) y sus fotos.
  static const forms = 'forms';
  static const formAnswers = 'formAnswers';
  static const formPhotos = 'formPhotos';

  /// Lista de productos en un solo documento ([catalogDoc]): `catalog` es lo
  /// que ve el vendedor (código y nombre) y `catalogAdmin` la lista completa,
  /// solo para el administrador.
  static const catalog = 'catalog';
  static const catalogAdmin = 'catalogAdmin';
  static const catalogDoc = 'products';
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
