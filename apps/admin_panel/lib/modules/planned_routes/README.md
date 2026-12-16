# Módulo `planned_routes`

Paso 10: el administrador arma la ruta del día de cada vendedor: busca
locales (o los toca en el mapa), los ordena arrastrando y agrega una
indicación. Se puede copiar la ruta de otro día. Un documento por vendedor
y día: `plannedRoutes/<vendedor>_<AAAA-MM-DD>` (máx. 40 locales).

El celular la muestra en "Ruta de hoy" y en su mapa; el mapa de rutas del
panel muestra cuánto cumplió.

- Contrato: `PlannedRoutesRepository`.
