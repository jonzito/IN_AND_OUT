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
    'places',
    'Registro de locales (nombre, RUC, ubicación automática) y búsqueda de locales cercanos',
    'Paso 7',
  ),
  ModuleInfo(
    'visits',
    'Detecta llegada y salida de cada local y avisa si quedan actividades pendientes',
    'Paso 8',
  ),
  ModuleInfo(
    'tasks',
    'Actividades asignadas por el administrador: se descargan antes de salir y se marcan como terminadas',
    'Paso 8',
  ),
  ModuleInfo(
    'photos',
    'Cámara, compresión a unos 300 KB y subida de fotos antes/después',
    'Paso 9',
  ),
  ModuleInfo(
    'orders',
    'Formulario de pedido: código, producto, cantidad y comentario, con varias líneas',
    'Paso 9',
  ),
];
