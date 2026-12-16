# Módulo `live_map`

Paso 10b: **Ahora**. Mapa con la última posición de cada vendedor (con sus
iniciales) y la lista de quién tiene la jornada abierta, a qué hora se le
vio por última vez y su batería.

- Verde: hace menos de 15 min · naranja: menos de 1 hora · rojo: más.
- El celular envía cada 5 min, así que la posición puede tener unos
  minutos de atraso (no es seguimiento segundo a segundo, para cuidar la
  batería y el plan gratis).
- Lee la ficha `lastPositions/<vendedor>` (1 documento por vendedor; el
  celular la sobrescribe en cada envío, ver `lastPositionWrite` en
  `inout_core`) y las jornadas abiertas: unas 80 lecturas al abrir con 40
  vendedores, luego 1 por envío. Oculta a quien no dio señal en 12 horas.
- Contrato: `LiveRepository`.
