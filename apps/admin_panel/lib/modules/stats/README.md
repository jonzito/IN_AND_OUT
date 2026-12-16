# Módulo `stats`

Paso 10: estadísticas de hoy, ayer, 7 o 30 días.

- Por vendedor: jornadas, horas trabajadas, visitas, marcadas, tiempo en
  locales, promedio por visita, pedidos, unidades y % de la ruta
  planificada.
- Por local: visitas, marcadas, promedio, vendedores y última visita.
- "Copiar para Excel" (tiempos en minutos para poder sumarlos).

El cálculo (`computeStats`) es Dart puro con pruebas; los datos llegan por
el contrato `StatsSource` (hoy Firestore, mañana el servidor de la empresa).
Cada documento leído cuenta para las 50 000 lecturas diarias del plan
gratis: por eso 30 días pide confirmación.

Paso 10b: columna **Km** (la suma de los metros que el celular anota al
cerrar cada jornada, en línea recta entre puntos GPS buenos). El % de ruta
también cuenta las rutas guardadas programadas.
