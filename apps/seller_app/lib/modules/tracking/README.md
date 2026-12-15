# Módulo `tracking`

GPS en segundo plano cada minuto dentro de un servicio en primer plano con el aviso fijo
"Jornada activa" (sigue aunque se cierre la app o se apague la pantalla).

- Máxima precisión: en cada lectura escucha el GPS hasta 20 s y se queda con la posición
  de menor error; corta antes si llega una de 8 m o menos (`AppConfig`).
- Cada punto guarda su precisión (`acc`, en metros) y la batería (`bat`).
- Si no se movió (menos de 15 m o menos que el error del GPS), guarda solo un pulso.
- Sin señal GPS: guarda un punto `nofix` para que el panel lo vea.
- Ubicación falsa (apps de "fake GPS"): el punto se marca `mock`.
- Archivos: `tracking_module.dart` (contrato), `geolocator_gps_source.dart` (GPS real),
  `tracking_task.dart` (trabajo de cada minuto).
- Requisitos del manual: R01, R02, R16. Paso 4.
