# Módulo `planned_route`

Paso 10: ruta del día que arma el administrador en el panel web
(colección `plannedRoutes`, id `<vendedor>_<AAAA-MM-DD>`).

- La pantalla principal muestra **"Ruta de hoy: N de M locales"** con los
  locales en orden, un visto en los que ya entró y el botón "Entrar".
- El mapa ("Ver mi ruta de hoy") dibuja los locales numerados y una línea
  punteada en el orden pedido.
- Se lee UN documento al abrir la app (una lectura del plan gratis); sin
  señal se usa la copia que guarda Firestore en el celular.
- Contrato: `PlannedRouteSource` (`planned_route_module.dart`). Para leer la
  ruta de otro sistema basta otra clase que lo cumpla y cambiar una línea
  en `field_services.dart`.
