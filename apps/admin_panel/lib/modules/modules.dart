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
    'Hoy: nombres de los vendedores. Más adelante: crear y desactivar '
        'usuarios y ver el celular registrado.',
  ),
  (
    'visits_report',
    'Más adelante: visitas con llegada/salida, fotos de antes y después, '
        'formularios y marcas de "sabidos".',
  ),
  ('routes_map', 'Más adelante: ruta del día por vendedor y fecha en el mapa.'),
  ('stats', 'Más adelante: estadísticas por vendedor y por local.'),
  ('forms_builder', 'Crear formularios nuevos (fase 2).'),
];
