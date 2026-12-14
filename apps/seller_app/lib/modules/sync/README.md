# Módulo `sync`

Cola local en SQLite, envío por paquetes cada 15 minutos, reintentos. Solo borra un dato cuando el servidor confirma.

- Requisitos del manual: R03, R04
- Se implementa en: Paso 5
- Regla: este módulo solo se comunica con otros a través del contrato en `sync_module.dart`.
