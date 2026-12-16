# Pasos del proyecto

Cada paso se trabaja en su propio hilo. Al terminar uno se avisa "terminamos este
paso" y se pasa al siguiente. Cada entrega se prueba caminando con el celular.

| Paso | Qué se hace | Qué pruebas tú | Estado |
|---|---|---|---|
| 1 | Repositorio en GitHub y base modular | Ver el código en GitHub | Hecho |
| 2 | Instalar Flutter en Windows (vía ligera, sin Android Studio) y abrir la app base en el celular | La app abre en tu celular | Hecho |
| 3 | Proyecto Firebase en plan gratuito Spark (sin tarjeta), login con correo y Google, perfiles vendedor/admin, reglas publicadas | Entrar con usuario vendedor y admin | Hecho |
| 4 | Jornada (con cierre automático: hora de salida + 2 h extra), GPS cada minuto en segundo plano con máxima precisión, pulsos y batería; cola única en el celular (SQLite) que envía TODO junto cada 5 min y reintenta sin señal | Iniciar jornada, cerrar la app y caminar 15 min | Hecho |
| 5 | Prueba de campo sin internet y ajuste de batería (la cola ya se hizo en el Paso 4) | Apagar datos, caminar, volver a encender | Pendiente (Jon, en campo) |
| 6 | Ruta del día en un mapa de OpenStreetMap dentro de la app (gratis, sin tarjeta). **Entrega 1 (APK)** | Caminata de 30 minutos | Hecho |
| 7 | Locales (nombre, RUC, ubicación) y búsqueda de cercanos; entrar al local, fotos antes/después (solo cámara, comprimidas a ~150 KB, en Firestore por la cola única) y revisión de horas de foto vs. formulario para marcar "sabidos". **Entrega 2 (APK)** | Crear 3 locales y hacer una visita completa | Hecho |
| 8 | Llegada y salida por GPS (30 m / 50 m, 2 lecturas) anotadas en la visita y aviso al salir si quedan fotos o actividades; actividades precargadas por local (por ahora a mano en la consola); locales cercanos en el mapa. **8b (flujo de Jon)**: la visita NO se abre sola; suena un aviso con los locales cercanos que tienen actividades y la pantalla principal muestra "Locales cerca" (foto de fachada, nombre, n.º de actividades; en gris los que no tienen, pero se puede entrar igual) | Pasar junto a locales con y sin actividades, entrar a uno, alejarse y volver | Hecho (8, 8b y 8c: lista de locales pegados en el mapa) |
| 9a | **Panel admin mínimo (adelantado del Paso 10, pedido de Jon)**: panel web con login solo para administradores; ver los locales con su foto de fachada; asignar actividades (a un vendedor o a todos, una vez o en cada visita, obligatoria u opcional); eliminar locales; borrar la foto de fachada para que el vendedor la vuelva a tomar (la app le avisa "Falta la foto de la fachada"). Corre en local y en Firebase Hosting gratis | Entrar al panel, asignar una actividad y verla en el celular; borrar una foto y volver a tomarla | Hecho |
| 9 | Pedido dentro de la visita: botón "Tomar pedido", varias líneas de código, producto y cantidad (+/−), comentario; el código ya usado llena solo el producto. Se guarda en el celular, se puede corregir hasta terminar la visita y viaja en la cola única (cada 5 min). Revisión de horas para "sabidos" (guardado fuera de la visita o después de salir del local, hora del celular cambiada). Panel web: pestaña **Pedidos** por día y vendedor, solo marcados y "Copiar para Excel" | Visita con pedido de 2 líneas y verlo en el panel | Hecho |
| 10 | Resto del panel web: **Visitas** (llegada/salida, tiempo en el local, fotos de antes y después, actividades, pedido y marcas de "sabidos"), **Mapa de rutas** (recorrido del día, tiempos por local y cumplimiento de la ruta planificada), **Planificar** (el administrador arma la ruta del día de cada vendedor; el celular la muestra en "Ruta de hoy" y en su mapa), **Estadísticas** (hoy, ayer, 7 y 30 días, copia para Excel) y **Usuarios** (crear, editar, desactivar, correo para cambiar contraseña). **Entrega 3** | Ver rutas, tiempos y visitas marcadas; crear un vendedor; planificar una ruta | Listo para probar |
| 10b | Pedidos de Jon tras el 10: **rutas guardadas** con nombre por vendedor (varias versiones, editables, programadas por día de la semana y rotación cada 1-4 semanas; la ruta de un día concreto manda sobre la guardada), **Ordenar automáticamente** (línea recta), **km por jornada** en Estadísticas, puntos del mapa del panel más visibles con lista de los pegados, y mapa **Ahora** (última posición de cada vendedor). Lista de pendientes en `docs/PENDIENTES.md` | Crear una ruta guardada para mañana y verla en Planificar y en el celular; ver km tras cerrar una jornada; ver el mapa Ahora con la jornada abierta | Listo para probar |
| 11 | Piloto con 3 a 5 vendedores. **Entrega 4** | Una semana real | |
| 12 | Publicar el panel en el dominio propio | Abrir el panel en tu dominio | |

## Ideas anotadas para más adelante

- **Pedidos (después del Paso 9)**: catálogo de productos desde otra fuente
  (panel o un enlace del servidor de la empresa, GET/POST). Ya está listo el
  contrato `ProductCatalog` en el módulo `orders`: basta otra clase que lo
  cumpla y cambiar una línea en `field_services.dart` (hoy el celular
  recuerda los productos que el vendedor ya usó); precios y totales en dinero; cantidades con
  decimales (kilos); exportar a CSV/Excel directo o enviar al sistema de la
  empresa desde el servidor propio.
- **Panel admin en el celular**: por ahora el panel es solo web (Chrome);
  una versión móvil para el administrador queda como idea.

- Panel (después del 10): restaurar un local eliminado; editar una
  actividad (hoy se borra y se crea otra); paginación o filtro por zona
  cuando haya más de 1000 locales; hora de salida por vendedor; marcar una
  visita como "revisada"; ver el celular registrado de cada vendedor;
  avisar al vendedor cuando cambia su ruta del día.
