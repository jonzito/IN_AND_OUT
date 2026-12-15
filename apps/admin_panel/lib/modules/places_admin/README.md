# Módulo `places_admin`

Locales registrados por los vendedores con su foto de fachada.

- **Borrar foto**: borra `placePhotos/{id}` y pone `hasPhoto: false` en el
  local. La app del vendedor muestra "Falta la foto de la fachada: tomar
  foto" y, al tomarla, vuelve `hasPhoto: true`.
- **Eliminar local**: marca `deleted: true` (no se borra el documento, así las
  visitas viejas conservan el nombre), borra su foto y sus actividades. Ya
  no sale en la app ni en el panel.

- Hecho en: Paso 9a
