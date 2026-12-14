# Instalar todo en Windows (Paso 2)

Esto se hace una sola vez en tu computadora. Toma unos 45 minutos, casi todo es
esperar descargas. Si algo falla, copia el mensaje de error en el hilo.

Guías oficiales por si las necesitas:
[Instalar Flutter con VS Code](https://docs.flutter.dev/install/with-vs-code) ·
[Configurar Android](https://docs.flutter.dev/platform-integration/android/setup)

## 1. Git

1. Descarga Git para Windows: https://git-scm.com/download/win
2. Instálalo con todas las opciones por defecto (Next, Next, Install).

## 2. Visual Studio Code y su extensión de Flutter

Ya tienes VS Code. Ábrelo y:

1. Ve a Extensiones (Ctrl+Shift+X), busca **Flutter** e instálala (instala también Dart).
2. Presiona Ctrl+Shift+P, escribe **Flutter: New Project** y Enter.
3. Te dirá que no encuentra el SDK: elige **Download SDK** y como carpeta
   `C:\src` (crea la carpeta si no existe). **No** lo pongas en
   `C:\Program Files` ni en una carpeta con espacios o tildes.
4. Cuando pregunte si agregar Flutter al PATH, di **Add SDK to PATH**.
5. Cierra y vuelve a abrir VS Code. Cancela la creación del proyecto de ejemplo.

## 3. Android Studio (para el SDK de Android)

1. Descarga Android Studio: https://developer.android.com/studio e instálalo con
   las opciones por defecto.
2. Ábrelo una vez y deja que termine el asistente inicial (descarga el SDK).
3. En la pantalla de inicio: **More Actions > SDK Manager > SDK Tools**, marca
   **Android SDK Command-line Tools (latest)** y presiona Apply.
4. Abre una terminal nueva (PowerShell) y acepta las licencias:

   ```
   flutter doctor --android-licenses
   ```

   Responde `y` a todo.

## 4. Revisar que todo esté bien

```
flutter doctor
```

Debe salir ✓ en **Flutter** y en **Android toolchain**. Lo de Visual Studio
(con "Studio", el de Windows) y Chrome puede salir con ✗: no lo necesitamos para
el celular.

## 5. Preparar el Samsung A17

1. **Ajustes > Acerca del teléfono > Información de software**.
2. Toca **Número de compilación** 7 veces hasta que diga que el modo
   desarrollador está activo.
3. Vuelve a **Ajustes > Opciones de desarrollador** y activa **Depuración USB**.
4. Conecta el celular por cable USB y acepta el mensaje "¿Permitir depuración USB?".
5. Si Windows no lo reconoce, instala el controlador USB de Samsung:
   https://developer.samsung.com/android-usb-driver

Comprueba que Flutter lo ve:

```
flutter devices
```

## 6. Bajar el proyecto y abrirlo en el celular

```
cd C:\src
git clone https://github.com/jonzito/IN_AND_OUT.git
cd IN_AND_OUT
flutter pub get
cd apps\seller_app
flutter run
```

La primera vez tarda varios minutos. Al final se abre en el celular la
pantalla **"in and out · Vendedor"** con la lista de módulos. Con eso el Paso 2
está listo.

## 7. (Opcional) Generar el APK para instalarlo sin cable

```
flutter build apk --release
```

El archivo queda en `apps\seller_app\build\app\outputs\flutter-apk\app-release.apk`.
Lo pasas al celular (WhatsApp, Drive, cable) y lo abres para instalarlo.
