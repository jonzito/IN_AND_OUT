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
| 6 | Ruta del día en un mapa de OpenStreetMap dentro de la app (gratis, sin tarjeta). **Entrega 1 (APK)** | Caminata de 30 minutos | Listo para probar |
| 7 | Registro de locales (nombre, RUC) y locales cercanos | Crear 3 locales cercanos | Siguiente |
| 8 | Llegada/salida, actividades y aviso al salir con pendientes | Alejarse y volver | |
| 9 | Fotos antes/después y pedido (pruebas: comprimidas en Firestore; producción: Storage con Blaze o servidor propio). **Entrega 2 (APK)** | Visita completa | |
| 10 | Panel web del administrador en Firebase Hosting. **Entrega 3** | Ver rutas y tiempos | |
| 11 | Piloto con 3 a 5 vendedores. **Entrega 4** | Una semana real | |
| 12 | Publicar el panel en el dominio propio | Abrir el panel en tu dominio | |
