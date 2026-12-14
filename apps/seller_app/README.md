# App del vendedor (Android)

Flutter, Android. Celular de prueba: Samsung A17.

- `lib/modules/<módulo>/`: un módulo por carpeta, cada uno con su `README.md`
  y su contrato (`<módulo>_module.dart`).
- `lib/app.dart`: arranque de la app.

Correr en el celular conectado por USB: `flutter run`
Generar el APK para instalar: `flutter build apk --release`
(queda en `build/app/outputs/flutter-apk/app-release.apk`).
