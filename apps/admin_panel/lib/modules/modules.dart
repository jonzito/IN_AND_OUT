/// Módulos del panel y en qué estado están.
const adminModules = <(String, String)>[
  ('auth', 'Login del administrador; solo entra el rol admin. (Hecho)'),
  (
    'places_admin',
    'Locales con su foto de fachada: borrar la foto para que el vendedor la '
        'vuelva a tomar, o eliminar el local. (Hecho)',
  ),
  ('tasks_admin', 'Crear, ver y eliminar actividades por local. (Hecho)'),
  (
    'orders_admin',
    'Paso 9: pedidos recibidos por día y vendedor, con marcas de "sabidos" '
        'y copia para Excel. (Hecho)',
  ),
  (
    'users',
    'Paso 10: crear vendedores y administradores, cambiar nombre o rol, '
        'desactivar y enviar el correo para cambiar la contraseña. (Hecho)',
  ),
  (
    'visits_report',
    'Paso 10: visitas por día con llegada/salida, tiempo en el local, '
        'fotos de antes y después, actividades, pedido y marcas de '
        '"sabidos". (Hecho)',
  ),
  (
    'routes_map',
    'Paso 10: ruta recorrida por vendedor y día en el mapa, tiempos por '
        'local y cumplimiento de la ruta planificada. (Hecho)',
  ),
  (
    'planned_routes',
    'Paso 10: el administrador arma la ruta del día (locales en orden); '
        'el vendedor la ve en "Ruta de hoy". Paso 10b: rutas guardadas con '
        'nombre, programadas por día y en rotación, y "Ordenar '
        'automáticamente". (Hecho)',
  ),
  (
    'stats',
    'Paso 10: estadísticas por vendedor y por local (hoy, ayer, 7 y 30 '
        'días) con copia para Excel. (Hecho)',
  ),
  (
    'live_map',
    'Paso 10b: "Ahora": última posición de cada vendedor, quién tiene la '
        'jornada abierta, hace cuánto se le vio y su batería. (Hecho)',
  ),
  (
    'events',
    'Panel de eventos: jornadas, entradas, salidas, fotos, actividades, '
        'pedidos y locales nuevos, agrupados como se quiera. (Hecho)',
  ),
  (
    'forms_builder',
    'Formularios a medida: preguntas que se arrastran, por local y por '
        'vendedor. (Hecho)',
  ),
  (
    'products_admin',
    'Lista de productos desde Excel, con filtros y qué ve el vendedor. '
        '(Hecho)',
  ),
  (
    'progress',
    'Avance: qué hicieron y qué falta cada día, con descarga a Excel. '
        '(Hecho)',
  ),
];
