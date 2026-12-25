# Módulo `directions`

Botón **"Cómo llegar"** de cada local de "Ruta de hoy": abre Google Maps en
ese punto, con el camino desde donde está el vendedor.

- Es un enlace público de Google Maps (Maps URLs): gratis, sin tarjeta, sin
  clave y sin cuotas. No usa la API de rutas.
- Google Maps muestra el camino y el tiempo; el vendedor elige auto, moto,
  bus o a pie y toca "Iniciar".
- Si el celular no tiene la app de Google Maps, se abre en el navegador.
- El GPS de la jornada sigue funcionando mientras Google Maps está abierto.
- Contrato: `DirectionsLauncher` (`directions_module.dart`). Para usar otra
  app de mapas basta otra clase que lo cumpla y cambiarla en
  `field_services.dart`.
