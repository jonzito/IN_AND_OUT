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
| 8 | Llegada y salida por GPS (30 m / 50 m, 2 lecturas) anotadas en la visita y aviso al salir si quedan fotos o actividades; actividades precargadas por local (por ahora a mano en la consola); locales cercanos en el mapa. **8b (flujo de Jon)**: la visita NO se abre sola; suena un aviso con los locales cercanos que tienen actividades y la pantalla principal muestra "Locales cerca" (foto de fachada, nombre, n.º de actividades; en gris los que no tienen, pero se puede entrar igual) | Pasar junto a locales con y sin actividades, entrar a uno, alejarse y volver | Listo para probar |
| 9a | **Panel admin mínimo (adelantado del Paso 10, pedido de Jon)**: panel web con login solo para administradores; ver los locales con su foto de fachada; asignar actividades (a un vendedor o a todos, una vez o en cada visita, obligatoria u opcional); eliminar locales; borrar la foto de fachada para que el vendedor la vuelva a tomar (la app le avisa "Falta la foto de la fachada"). Corre en local y en Firebase Hosting gratis | Entrar al panel, asignar una actividad y verla en el celular; borrar una foto y volver a tomarla | Listo para probar |
| 9 | Pedido (código, producto, cantidad, comentario; varias líneas) dentro de la visita | Visita con pedido | |
| 10 | Resto del panel web: ver todo lo que suben los vendedores (visitas, fotos de antes y después, formularios, visitas marcadas como "sabidos"), rutas recorridas en el mapa, tiempos por local y estadísticas; crear y desactivar usuarios. **Entrega 3** | Ver rutas, tiempos y visitas marcadas | |
| 11 | Piloto con 3 a 5 vendedores. **Entrega 4** | Una semana real | |
| 12 | Publicar el panel en el dominio propio | Abrir el panel en tu dominio | |

## Ideas anotadas para más adelante

- **Rutas planificadas por el administrador** (pedido de Jon, Paso 8): el
  administrador arma la ruta del día de cada vendedor (lista de locales en
  orden) y el vendedor la ve en su mapa junto a la ruta real. Va en el panel
  web (Paso 10) o en un paso propio después del piloto; la app ya tiene el
  mapa con locales y las actividades por local, que son la base.
- Panel (después del 9a): ver lo subido, rutas recorridas, estadísticas,
  usuarios; restaurar un local eliminado; editar una actividad (hoy se
  borra y se crea otra); paginación o filtro por zona cuando haya más de
  1000 locales.
