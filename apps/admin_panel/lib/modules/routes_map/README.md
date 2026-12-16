# Módulo `routes_map`

Paso 10: ruta recorrida por un vendedor en un día sobre OpenStreetMap
(puntos GPS crudos unidos; huecos sin señal punteados), sus visitas con el
tiempo en cada local y la ruta planificada con números (verde = visitado,
gris = no) y el cumplimiento ("3 de 5 locales, 1 fuera de orden").

- Lee los paquetes `trackBatches` del vendedor en el día con el índice
  compuesto `(sellerId, from)` de `firebase/firestore.indexes.json`.
- El fondo del mapa es intercambiable: `MapTiles` en
  `common/map_tiles.dart` (una línea en `admin_services.dart`).
- Requisitos del manual: R05, R13
