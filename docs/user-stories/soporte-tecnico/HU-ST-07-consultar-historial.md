# HU-ST-07: Consultar el historial de incidencias atendidas

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Técnico de soporte |
| **Plataforma** | Móvil |
| **Prioridad** | Media |
| **Origen** | Documento |
| **Iteración sugerida** | Iteración 4 |
| **Dependencias** | `HU-ST-06` |

---

### Narrativa (Card)
**Como** técnico de soporte,  
**quiero** consultar las incidencias que he atendido anteriormente,  
**para** tener referencia de problemas y soluciones similares.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Se muestra la lista de incidencias resueltas por el técnico, con fecha, equipo y solución.
- [x] Se puede filtrar por fecha y laboratorio, y buscar por folio o equipo.
- [x] Al seleccionar una incidencia se muestra su detalle completo.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Endpoint de historial de incidencias resueltas por técnico.
- [x] Filtros por fecha y laboratorio, y búsqueda por folio o equipo.
- [x] Reutilizar el componente de detalle de incidencia para esta vista.

> **Implementación:** pestaña **Historial** en la bandeja de soporte. Usa `GET /incidencias?asignadas=mias&estado=RESUELTA&fechaDe=resolucion`: las fechas filtran por día de resolución y la lista va de la resolución más reciente a la más antigua. `q` busca por folio (`INC-2026-0005`, `0005` o `5`) o por código o nombre del equipo. **Mis incidencias** ahora muestra solo las abiertas; las resueltas pasan al historial.
