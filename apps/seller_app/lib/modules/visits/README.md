# Módulo `visits`

Entrar a un local, fotos de antes/después y terminar la visita (formulario).
La llegada y salida automática por GPS (`VisitDetector`) y el aviso de
actividades pendientes se conectan en el Paso 8.

- Requisitos del manual: R08, R12, R13
- Se implementó en: Paso 7 (entrada manual y fotos)
- Contrato: `visits_module.dart`.
- `queue_visits_service.dart`: mientras la visita está abierta todo queda en
  el celular (`inout_visits.db` + JPG). Al terminar se revisan las horas
  (`auditVisit` de inout_core) y la visita y cada foto pasan a la cola única.
- `visit_aware_shift_service.dart`: al terminar la jornada cierra la visita
  abierta para que viaje en el envío final.
- `visit_page.dart`: pantalla de la visita.

## Validación de horas ("los sabidos")

Cada foto guarda: hora de toma (`capturedAt`), hora interna de la cámara
(`exifAt`), hora del celular al enviar (`sentAt`) y hora del servidor al
recibir (`receivedAt`). Nada se bloquea: las fotos y la visita llevan una
lista `flags` con lo que no cuadra (ver `PhotoFlag` y `VisitFlag`). Los
márgenes están en `AppConfig` (sección "Paso 7").

## Fotos de galería

En muchos locales no dejan tomar fotos con calma: el vendedor las toma con la
cámara del celular y las sube después, durante la visita o hasta 48 horas
después de terminarla (`AppConfig.latePhotosWindow`, pantalla
`late_photos_page.dart`).

- **Hora**: solo entra si se tomó entre la entrada y la salida del local, con
  2 minutos de margen (`PhotoWindow`). La salida es la del GPS; si no la hubo,
  la hora en que terminó la visita.
- **Ubicación**: la que trae la foto; si no trae, el punto de la ruta a esa
  hora (`positionAt`). Si queda lejos del local entra marcada.
- **Sin hora** (WhatsApp, capturas): entra marcada `noTime` para revisarla.
- **Repetidas**: se comparan por la huella del archivo con las de esa visita y
  las de las últimas 48 horas.
- Los datos internos de una foto se pueden alterar: es un buen control, no una
  garantía.

Las fotos agregadas a una visita terminada solo cambian en ella
`latePhotos`, `latePhotosFlagged` y `latePhotosAt` (reglas:
`latePhotosOnly`).
