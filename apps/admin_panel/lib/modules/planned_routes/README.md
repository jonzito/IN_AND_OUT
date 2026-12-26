# Módulo `planned_routes`

Paso 10: el administrador arma la ruta del día de cada vendedor: busca
locales (o los toca en el mapa), los ordena arrastrando y agrega una
indicación. Se puede copiar la ruta de otro día. Un documento por vendedor
y día: `plannedRoutes/<vendedor>_<AAAA-MM-DD>` (máx. 40 locales).

El celular la muestra en "Ruta de hoy" y en su mapa; el mapa de rutas del
panel muestra cuánto cumplió.

- Contrato: `PlannedRoutesRepository`.

Paso 10b:

- **Rutas guardadas** (`routeTemplates/<vendedor>_<número>`): ruta con
  nombre ("Lunes Norte"), varias por vendedor, con días de la semana y
  rotación cada 1-4 semanas desde una semana dada. Se editan, duplican,
  apagan o borran. Cálculo en `inout_core` (`RouteTemplate`,
  `resolveDayRoute`): la ruta de un día concreto manda; si no hay, vale la
  guardada que toca ese día.
- **Ordenar automáticamente**: `shortestOrder` (vecino más cercano + 2-opt,
  en línea recta; el primer local queda fijo).
- Mapa: pines grandes; azul = libre, morado = ya está en otra ruta, naranja
  con número = en esta ruta (borde morado = también en otra). Al tocar un punto con locales pegados (25 m) sale la lista.

No repetir locales:

- Al armar una ruta (de un día o guardada), los locales que ya están en otra
  salen en **morado con ✓**, con el vendedor y el día al pasar el mouse, en la
  búsqueda y en la lista. No se bloquea: se puede repetir a propósito.
- Ruta de un día: se revisa ese día, esa semana (por defecto) o tres semanas.
  Vale la ruta real de cada día (la propia o la guardada programada).
- Ruta guardada: se revisan las otras guardadas activas y programadas, y las
  rutas de un día de las próximas 4 semanas.
- Los vendedores desactivados no cuentan. Cálculo en `inout_core`
  (`plannedUsesBetween`, `plannedUsesForTemplate`).
