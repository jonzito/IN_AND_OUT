# Módulo `places`

Registro de locales (nombre, RUC, ubicación automática) y búsqueda de locales
cercanos.

- Requisitos del manual: R07, R11
- Se implementó en: Paso 7
- Contrato: `places_module.dart` (`PlacesRepository`, `LocationProbe`).
- `firestore_places_repository.dart`: busca en Firestore solo la zona
  (geohash de 6 letras + vecinas) y suma los locales propios aún sin enviar
  (copia en `inout_places.db`). Los locales nuevos viajan por la cola única.
- `places_page.dart`: lista de locales cercanos con buscador, botón "Entrar"
  y formulario "Nuevo local" con foto OBLIGATORIA de la fachada (decisión de
  Jon). La foto va a `placePhotos/<id del local>` con sus marcas
  (`auditPlacePhoto`).

Valores en `AppConfig`: `placesSearchRadiusMeters` (500 m),
`nearbyRadiusMeters` (30 m para entrar), `placeMaxAccuracyMeters` (30 m).
