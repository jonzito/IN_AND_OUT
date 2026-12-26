# forms

Formularios que el administrador arma en el panel y el vendedor llena dentro
de la visita.

- `FormsRepository`: baja los formularios activos y los guarda en el celular;
  la visita funciona sin internet con esa copia.
- `FormPage`: la pantalla para llenarlo. Guarda sola cada cambio.
- Lo respondido vive en la visita abierta (módulo `visits`) y viaja con ella
  al terminarla: `formAnswers` (respuestas) y `formPhotos` (fotos).
- Si el administrador cambia un formulario mientras el vendedor lo llena, esa
  visita sigue con la versión con la que empezó.
