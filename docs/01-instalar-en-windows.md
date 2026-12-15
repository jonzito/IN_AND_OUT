# Instalar todo en Windows (vía ligera, sin Android Studio)

Esto se hace una sola vez en cada computadora. Todo va dentro de `C:\src`
(sin espacios ni tildes en la ruta) y **no necesita permisos de administrador**.
Si algo falla, copia el mensaje de error en el hilo.

Carpetas que quedan al final:

| Carpeta | Qué es |
|---|---|
| `C:\src\flutter` | Flutter y Dart |
| `C:\src\jdk-17` | Java 17 (solo para compilar Android; no toca el Java del sistema) |
| `C:\src\android-sdk` | SDK de Android (instalado con la Android CLI) |
| `C:\src\node` | Node.js portable (lo usa la herramienta de Firebase) |
| `C:\src\IN_AND_OUT` | El proyecto (única carpeta de trabajo) |

## 1. Git y VS Code

1. Git para Windows: https://git-scm.com/download/win (opciones por defecto).
2. En VS Code instala las extensiones **Flutter** y **Dart** (Ctrl+Shift+X).

## 2. Flutter

1. Descarga el SDK de Flutter (zip) desde https://docs.flutter.dev/install y
   descomprímelo en `C:\src\flutter`.
2. Agrega `C:\src\flutter\bin` al PATH del usuario (ver sección 7).

## 3. Java 17 portable

1. Descarga el **JDK 17 (zip)** para Windows x64 y descomprímelo en `C:\src\jdk-17`.
2. Dile a Flutter que use ese Java:

   ```
   flutter config --jdk-dir C:\src\jdk-17
   ```

## 4. SDK de Android sin Android Studio

1. Descarga la **Android CLI** (command-line tools) desde
   https://developer.android.com/studio (sección "Command line tools only").
2. Instala las piezas con la CLI nueva (el `sdkmanager` antiguo ya está obsoleto):

   ```
   android --sdk=C:\src\android-sdk sdk install <pieza>
   ```

   Las piezas que hacen falta las indica `flutter doctor` (platform-tools,
   plataforma y build-tools). Si al compilar Gradle pide otra (por ejemplo
   `ndk/28.2.13676358`), se instala igual: `... sdk install ndk/<versión>`.
3. Conecta Flutter con el SDK y acepta las licencias:

   ```
   flutter config --android-sdk C:\src\android-sdk
   flutter doctor --android-licenses
   ```

4. Revisa: `flutter doctor` debe salir ✓ en **Flutter** y **Android toolchain**.

## 5. Celular de pruebas (Samsung)

1. **Ajustes > Acerca del teléfono > Información de software** y toca
   **Número de compilación** 7 veces.
2. **Ajustes > Opciones de desarrollador**: activa **Depuración USB**.
3. Conecta con un **cable de datos** y acepta "¿Permitir depuración USB?".
4. Comprueba con `flutter devices` que aparece (ej. `SM A325M`). Si solo salen
   Windows/Chrome/Edge: revisa el permiso en el celular o cambia de cable
   (algunos son solo de carga).
5. Sin cable (Android 11+): **Depuración inalámbrica > Vincular con código**, y
   luego `C:\src\android-sdk\platform-tools\adb pair IP:PUERTO` y
   `adb connect IP:PUERTO`. PC y celular en la misma red Wi-Fi.

## 6. Herramientas de Firebase (Paso 3)

1. **Node.js portable**: en https://nodejs.org/en/download elige **LTS**,
   Windows x64, **Standalone Binary (.zip)**. Descomprime en `C:\src\node`.
2. Permitir scripts de PowerShell para tu usuario (una vez):

   ```
   Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
   ```

   Si la empresa lo bloquea, usa `npm.cmd` y `firebase.cmd` en vez de `npm` y `firebase`.
3. Firebase CLI y FlutterFire:

   ```
   npm config set prefix C:\src\node
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   firebase login
   ```

   No uses el binario "firebase-tools-instant-win.exe": en PowerShell falla.

## 7. PATH del usuario

Un solo comando agrega las carpetas sin borrar lo que ya hay. Ajusta la lista y
luego **cierra y abre VS Code**:

```
[Environment]::SetEnvironmentVariable("Path", [Environment]::GetEnvironmentVariable("Path","User") + ";C:\src\flutter\bin;C:\src\node;$env:LOCALAPPDATA\Pub\Cache\bin", "User")
```

## 8. Bajar el proyecto y correrlo

```
cd C:\src
git clone https://github.com/jonzito/IN_AND_OUT.git
cd IN_AND_OUT
flutter pub get
cd apps\seller_app
flutterfire configure --project=in-and-out-6a8bf --platforms=android --android-package-name=com.inandout.seller_app --yes
flutter run
```

`flutterfire configure` crea `lib\firebase_options.dart` y
`android\app\google-services.json`. **No se suben a GitHub** (están en
`.gitignore`). Para que funcione "Entrar con Google" hay que registrar la huella
SHA-1 de cada PC en Firebase (Configuración > Tus apps > Android):

```
C:\src\jdk-17\bin\keytool -list -v -keystore "$HOME\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android
```

La primera compilación tarda varios minutos; las siguientes son rápidas. Con
`flutter run` abierto, presiona **r** para ver cambios al instante y **q** para salir.

## 9. (Opcional) APK para instalar sin cable

```
flutter build apk --release
```

Queda en `apps\seller_app\build\app\outputs\flutter-apk\app-release.apk`.
