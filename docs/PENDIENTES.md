# Pendientes del proyecto

Lista única de lo que quedó por hacer, para no perder nada. Se actualiza en
cada paso: cuando algo se hace, se marca ✅ con el paso en que se hizo.

Estados: ⬜ pendiente · 🔄 en curso · ✅ hecho · 💬 falta que Jon decida

## Pruebas que faltan (Jon)

- ⬜ **Caminata única en el A32** con todo junto (Pasos 7 a 10b): ruta de
  hoy, visita con fotos y pedido, fuera de orden, terminar jornada y revisar
  el panel.
- ⬜ **Paso 5**: prueba sin internet (apagar datos, caminar, volver a
  encender y ver que llega todo).
- ⬜ Probar el panel publicado en `in-and-out-6a8bf.web.app`.

## Paso 10b (listo para probar)

- ✅ Puntos más visibles en los mapas del panel (pines grandes con color y
  número) y lista de locales "pegados" (a 25 m) al tocar un punto.
- ✅ Rutas guardadas con nombre por vendedor, varias versiones, editables,
  programadas por día de la semana y en rotación (cada 1 a 4 semanas).
- ✅ Botón "Ordenar automáticamente" (camino más corto en línea recta).
- ✅ Km recorridos por jornada en Estadísticas (solo jornadas cerradas con
  la app nueva; las anteriores salen en blanco).
- ✅ Mapa "Ahora": última posición de todos los vendedores (con hasta
  5 min de atraso por el envío en paquetes).

## Antes del piloto (Paso 11)

- 💬 **Proveedor del mapa**: OpenStreetMap no permite uso intensivo. Elegir
  entre servidor de mapas propio en el servidor de la empresa (gratis),
  proveedor con plan gratis, o Google Maps (pide tarjeta). Se cambia en una
  línea (`AppConfig.mapTileUrl` / `MapTiles`).
- 💬 **Fotos**: hoy van dentro de Firestore (~150 KB, plan gratis). Con 40
  vendedores conviene pasarlas a Cloud Storage (plan Blaze) o al servidor de
  la empresa. El módulo `photos` ya es intercambiable.
- 💬 Confirmar el supuesto: "plazo de 3 horas" = máximo para que los datos
  lleguen al panel.
- ⬜ Revisar las cuotas del plan gratis con datos reales del piloto
  (lecturas del panel, sobre todo Estadísticas de 30 días).
- ⬜ Crear los usuarios de los vendedores del piloto desde el panel
  (Usuarios > Nuevo usuario).

## Panel (ideas anotadas)

- ⬜ Hora de salida por vendedor (hoy es 18:00 para todos en `config.dart`).
- ⬜ Marcar una visita como "revisada" por el administrador.
- ⬜ Restaurar un local eliminado.
- ⬜ Editar una actividad (hoy se borra y se crea otra).
- ⬜ Paginación o filtro por zona cuando haya más de 1000 locales.
- ⬜ Ver el celular registrado de cada vendedor (seguridad).
- ⬜ Avisar al vendedor cuando el administrador le cambia la ruta del día.
- ⬜ Rutas guardadas: aviso si dos rutas caen el mismo día (hoy solo se
  avisa al guardar; gana la de nombre primero en orden alfabético).
- ⬜ Ruta por calles reales (no en línea recta): servicio de rutas propio
  (OSRM en el servidor de la empresa) o API externa. Después del piloto.
- ⬜ **Correcciones visuales y colores**: al final, todas juntas (decisión
  de Jon, 16/12).
- ⬜ Panel para el administrador en el celular (por ahora solo web).

## Pedidos y catálogo

- ✅ Lista de productos desde Excel (pestaña Productos del panel) y búsqueda
  por código o nombre en pedidos y formularios. La lista no va en GitHub.
- ⬜ Catálogo de productos desde el sistema de la empresa (el contrato
  `ProductCatalog` ya está listo; se cambia una línea).
- ⬜ Precios y totales en dinero; cantidades con decimales (kilos).
- ⬜ Exportar o enviar pedidos al sistema de la empresa.

## Fase 2

- ✅ Formularios a medida: se arman en el panel (pestaña Formularios) y el
  vendedor los llena dentro de la visita, también sin internet.
- ⬜ Formularios: preguntas que dependen de otra respuesta.
- ⬜ Descargar las fotos de los formularios agrupadas por local o vendedor.
- ⬜ Perfil "supervisor de zona" (R15).
- ⬜ Mensajes del panel al vendedor.

## Al final (Paso 12)

- ⬜ Publicar el panel en el dominio propio de la empresa.
- ⬜ Mover datos o servicios al servidor propio si se decide (Firebase queda
  detrás de contratos intercambiables en cada módulo).
