# forms_builder

El administrador arma sus propios formularios y el vendedor los llena dentro
de la visita.

- Tipos de pregunta: texto, número, sí o no, una opción, varias opciones,
  fecha, foto y productos (busca en la lista de `products_admin`).
- Cada formulario puede salir en todos los locales o en algunos, y a todos
  los vendedores o a algunos.
- Cambiar el texto de una pregunta conserva su columna en el Excel. Cambiar
  su tipo la convierte en otra pregunta: las respuestas viejas quedan en su
  propia columna.
- Apagar o eliminar un formulario no borra sus respuestas.
- Las respuestas se ven en Visitas y en Avance (módulo `progress`).
