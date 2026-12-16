# in and out

App para controlar a los vendedores en ruta: ubicación cada minuto (también sin
internet), registro de locales, fotos antes/después del stand, pedidos y
actividades. El administrador lo ve todo en un panel web.

El detalle de qué hace la app está en el manual (requisitos R01 a R16).

## Tecnología

| Pieza | Herramienta |
|---|---|
| Lenguaje | **Dart**, con **Flutter** (una sola base para Android y web) |
| App del vendedor | Flutter Android (`apps/seller_app`) |
| Panel del administrador | Flutter web en Firebase Hosting (`apps/admin_panel`) |
| Login, datos, fotos | Firebase: Authentication, Cloud Firestore, Cloud Storage |
| Mapa | OpenStreetMap con `flutter_map` (gratis, sin tarjeta; proveedor intercambiable) |

## Estructura (modular)

```
IN_AND_OUT/
├─ apps/
│  ├─ seller_app/          App Android del vendedor
│  │  └─ lib/modules/      auth, shift, tracking, sync, route_map, places, visits, tasks,
│  │                       photos, orders, planned_route
│  └─ admin_panel/         Panel web del administrador
│     └─ lib/modules/      auth, places_admin, tasks_admin, orders_admin, visits_report,
│                          routes_map, planned_routes, stats, users, forms_builder
├─ packages/
│  └─ inout_core/          Código compartido: roles, modelos, distancias, RUC,
│                          regla de llegada/salida (con pruebas)
├─ firebase/               Reglas de seguridad de Firestore y Storage (borrador)
├─ docs/                   Guías paso a paso
├─ firebase.json           Configuración de Firebase (Hosting, reglas, emuladores)
└─ pubspec.yaml            Une las tres partes: un solo `flutter pub get`
```

Cada módulo vive en su carpeta, tiene un `README.md` con qué hace y qué
requisitos cubre, y un contrato (`<módulo>_module.dart`). Los módulos solo se
hablan a través de ese contrato, así uno se puede cambiar sin romper los otros.

## Cómo avanzamos

Un paso por hilo de trabajo. La lista completa está en [docs/PASOS.md](docs/PASOS.md).

## Primeros comandos

Si todavía no tienes Flutter instalado, sigue
[docs/01-instalar-en-windows.md](docs/01-instalar-en-windows.md).

```
git clone https://github.com/jonzito/IN_AND_OUT.git
cd IN_AND_OUT
flutter pub get

# Pruebas
cd packages/inout_core && dart test && cd ../..

# App del vendedor en el celular conectado por USB
cd apps/seller_app
flutter run
```

## Seguridad (desde el día 1)

- Ninguna clave va al repositorio: `google-services.json`, `firebase_options.dart`,
  `.env` y los archivos de firma de Android están en `.gitignore`.
- Reglas de Firebase cerradas por defecto: el vendedor solo ve lo suyo, el
  administrador ve todo, y nadie puede cambiarse el rol a sí mismo.
- Fotos privadas, solo JPEG de hasta 1 MB.
- Puntos de ubicación falsa marcados (`isMocked`) y descartados de la ruta.
- Cada cambio pasa por revisión automática (GitHub Actions): formato, análisis
  y pruebas.
- Repositorio privado. Para mover el proyecto a la cuenta de la empresa:
  GitHub > Settings del repositorio > Transfer ownership. No se pierde el historial.
