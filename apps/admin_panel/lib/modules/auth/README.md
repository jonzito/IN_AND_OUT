# Módulo `auth`

Login del administrador (correo y contraseña, o Google). Solo entra quien
tiene `role: admin` y `active: true` en `users/{uid}`; a los demás se les
cierra la sesión al instante. Las reglas de Firestore vuelven a revisar el
rol en el servidor.

- Requisitos del manual: R06
- Hecho en: Paso 9a
