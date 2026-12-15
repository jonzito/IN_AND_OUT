# Módulo `sync`

Cola ÚNICA en el celular (SQLite) para todo lo que se genera: puntos de ruta, jornada y,
en los próximos pasos, visitas, formularios, pedidos y fotos. Se envía todo junto cada
5 minutos (`AppConfig.syncInterval`; probado con 3, 5 o 15). Si no hay señal, reintenta
cada minuto. Solo borra un dato cuando el servidor confirma.

- Puntos: se agrupan en paquetes `trackBatches` (máx. 500 por paquete). Un paquete
  armado no cambia: si se reenvía, se escribe lo mismo (sin duplicados).
- Documentos sueltos (jornada, fotos, formularios): cada uno es su propio registro.
- Si el servidor rechaza un dato, se aparta (no se borra) y el resto sigue.
- Archivos: `sync_module.dart` (contrato y lógica), `sqlite_outbox_store.dart` (celular),
  `firestore_sender.dart` (servidor). Para el servidor propio basta otro `OutboxSender`.
- La lógica pura (paquetes, orden, tandas) está en `packages/inout_core/lib/src/outbox.dart`.
- Requisitos del manual: R03, R04. Paso 4.
