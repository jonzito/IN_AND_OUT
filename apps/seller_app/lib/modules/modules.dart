/// Lista de módulos de la app, para mostrarlos en la pantalla de inicio
/// mientras se construyen.
class ModuleInfo {
  const ModuleInfo(this.id, this.description, this.step);
  final String id;
  final String description;
  final String step;
}

const sellerModules = <ModuleInfo>[
  ModuleInfo('auth', 'Login, rol y sesión del vendedor', 'Paso 3'),
  ModuleInfo(
    'shift',
    'Iniciar y terminar la jornada; cierre automático tras la hora de salida + horas extra',
    'Paso 4',
  ),
  ModuleInfo(
    'tracking',
    'GPS en segundo plano cada minuto (servicio en primer plano con notificación "Jornada activa"), máxima precisión y pulsos',
    'Paso 4',
  ),
  ModuleInfo(
    'sync',
    'Cola única en SQLite para todo (GPS, jornada, formularios, fotos): envío junto cada 5 minutos y reintentos',
    'Paso 4',
  ),
  ModuleInfo(
    'route_map',
    'Mapa de OpenStreetMap con la ruta del día (puntos GPS crudos unidos) y los locales cercanos, sin API de rutas ni cuotas',
    'Paso 6-8',
  ),
  ModuleInfo(
    'places',
    'Registro de locales (nombre, RUC, ubicación automática) y búsqueda de locales cercanos',
    'Paso 7',
  ),
  ModuleInfo(
    'visits',
    'Entrar al local, fotos de antes/después y formulario con revisión de horas (Paso 7); llegada y salida automáticas y aviso de pendientes (Paso 8)',
    'Paso 7-8',
  ),
  ModuleInfo(
    'tasks',
    'Actividades precargadas por el administrador: se descargan al abrir la app y al iniciar la jornada, se marcan en la visita y avisan al salir si faltan',
    'Paso 8',
  ),
  ModuleInfo(
    'photos',
    'Solo cámara (sin galería), compresión a unos 150 KB y hora interna de la foto',
    'Paso 7',
  ),
  ModuleInfo(
    'orders',
    'Pedido dentro de la visita: varias líneas (código, producto, cantidad) y comentario; viaja en la cola única al terminar la visita',
    'Paso 9',
  ),
  ModuleInfo(
    'forms',
    'Formularios armados en el panel: se llenan en la visita, también sin internet, con productos de la lista de la empresa',
    'Paso 10',
  ),
  ModuleInfo(
    'planned_route',
    'Ruta de hoy armada por el administrador en el panel: locales en orden, visto al entrar y números en el mapa',
    'Paso 10',
  ),
  ModuleInfo(
    'directions',
    'Cómo llegar a cada local de la ruta: abre Google Maps (enlace gratis, sin tarjeta)',
    'Paso 10',
  ),
];
