# Módulo `photos`

Cámara, galería y compresión de las fotos de visita. La foto de fachada al
registrar un local sigue siendo solo con la cámara.

- Requisitos del manual: R08
- Se implementó en: Paso 7 (se adelantó del Paso 9)
- Contrato: `photos_module.dart` (`PhotoCapture`, `CapturedPhoto`).
- `image_picker_capture.dart`: cámara real; recupera la foto si Android cerró
  la app mientras la cámara estaba abierta.
- `device_gallery.dart`: varias fotos ya tomadas a la vez (`PhotoGallery`).
  Abre el selector de archivos de Android desde `MainActivity.kt`, no el
  selector de fotos, porque ese quita la ubicación.
- `photo_metadata.dart`: lee la hora de la toma, la ubicación y la huella del
  archivo (JPG y HEIC).
- `photo_compressor.dart`: gira, achica a 1280 px y baja la calidad hasta
  unos 150 KB (valores en `AppConfig`). Lee la hora interna de la foto (EXIF)
  antes de quitarla.

Plan gratis (Spark, sin Storage): cada foto viaja por la cola única como un
documento propio de la colección `photos` (campo `jpg` en base64). Para pasar
a Storage o al servidor de la empresa solo cambia el módulo `visits`
(`QueueVisitsService._sendPhoto`).
