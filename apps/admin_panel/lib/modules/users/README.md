# Módulo `users`

Paso 10: usuarios del sistema (colección `users` + cuentas de Firebase
Authentication).

- **Nuevo usuario**: nombre, correo, rol (vendedor o administrador) y una
  contraseña inicial al azar. El panel muestra los datos para entregarlos.
  Si el correo es de Gmail, la persona también puede entrar con el botón de
  Google (Firebase lo une a la misma cuenta).
- **Editar**: nombre y rol.
- **Desactivar / activar**: no se borra a nadie (sus visitas, rutas y
  pedidos se conservan). Desactivado = no entra a la app ni al panel y las
  reglas le niegan todo.
- **Cambiar contraseña**: le llega un correo de Firebase con un enlace.
- El administrador no puede desactivarse ni quitarse su rol (lo revisan el
  panel y las reglas).

La cuenta se crea con una segunda conexión a Firebase que se cierra al
instante, así la sesión del administrador no se toca y no hace falta
Cloud Functions (plan con tarjeta).

- Contrato: `UsersRepository` (`users_repository.dart`).
- Requisitos del manual: R06
