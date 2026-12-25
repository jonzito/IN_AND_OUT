# Panel del administrador (Flutter web)

Paso 9a (panel mínimo): login solo para administradores, locales con su foto
de fachada, asignar actividades, eliminar locales y borrar la foto de la
fachada para que el vendedor la vuelva a tomar.

## Correr en tu PC
```powershell
cd C:\src\IN_AND_OUT\apps\admin_panel
flutter run -d chrome     # o -d edge
```

## Publicar en Firebase Hosting (gratis)
```powershell
cd C:\src\IN_AND_OUT\apps\admin_panel
flutter build web --release
cd C:\src\IN_AND_OUT
firebase deploy --only hosting --project in-and-out-6a8bf
```

## Módulos (`lib/modules/`)
- `auth`: login (correo o Google) y revisión del rol `admin` en `users/{uid}`.
- `places_admin`: locales, foto de fachada, borrar foto, eliminar local.
- `tasks_admin`: crear, ver y eliminar actividades (colección `tasks`).
- `users`: nombres de los vendedores (crear usuarios: más adelante).
- `events`: panel de eventos de todos los vendedores, agrupable.
- `visits_report`, `routes_map`, `forms_builder`: más adelante.

Cada módulo tiene un contrato (clase abstracta) y una versión con Firestore,
para poder pasar al servidor de la empresa sin cambiar las pantallas.
