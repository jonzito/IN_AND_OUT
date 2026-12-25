# Módulo `events`

Panel de eventos: todos los movimientos de los vendedores en una sola lista.

- Tipos: inicio y fin de jornada, local registrado, entrada y salida del
  local, "solo pasó", fotos, actividades y pedidos.
- Se agrupa por vendedor, local, tipo, día u hora, y dentro de cada grupo
  otra vez (por ejemplo vendedor y dentro local).
- Filtros por fechas, vendedor, local, tipo, marcados y texto. "Copiar para
  Excel" copia lo que se está viendo.
- Al tocar un evento de visita se abre la visita con sus fotos; al tocar un
  pedido, sus líneas.

No agrega nada al celular: los eventos se arman en el navegador
(`buildEvents`, Dart puro con pruebas) con las jornadas, visitas y pedidos
que ya se suben. No lee los paquetes de GPS ni las fotos. Por eso las fotos
salen como un solo evento por visita, con la hora en que se terminó la
visita; la hora de cada foto se ve al abrirla.

El período se elige por el inicio de la jornada o la visita: si una jornada
empezó ayer y terminó hoy, sus dos eventos salen en "Ayer".

Los datos llegan por el contrato `EventsSource` (hoy Firestore, mañana el
servidor de la empresa). La pantalla muestra cuántas lecturas de la cuota
diaria usó, y 30 días pide confirmación.
