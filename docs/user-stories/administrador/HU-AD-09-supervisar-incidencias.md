# HU-AD-09: Consultar y supervisar las incidencias

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Administrador |
| **Plataforma** | Móvil |
| **Prioridad** | Alta |
| **Origen** | Documento |
| **Iteración sugerida** | Iteración 4 |
| **Dependencias** | `HU-AL-06`, `HU-ST-05` |

---

### Narrativa (Card)
**Como** administrador,  
**quiero** ver todas las incidencias del sistema y su avance,  
**para** supervisar la atención del soporte técnico e identificar retrasos.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Se muestra una tabla con folio, equipo, laboratorio, alumno, técnico asignado, estado y fechas.
- [x] Se puede filtrar por estado, laboratorio, técnico y rango de fechas.
- [x] El detalle muestra descripción, historial de estados y solución aplicada.
- [x] Se distinguen visualmente las incidencias pendientes por más tiempo.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Endpoint de consulta de incidencias con filtros (estado, laboratorio, técnico, fecha).
- [x] Tabla con detalle expandible (descripción, historial, solución).
- [x] Resaltar visualmente las incidencias con mayor tiempo pendiente.

> **Implementación:** la tabla está en la app móvil, en el panel del administrador (**Supervisar incidencias**), y se desplaza a los lados. Usa `GET /incidencias/supervision` (solo administrador) con páginas de 20 incidencias. Por defecto muestra primero las pendientes y luego las que están en atención, de la más antigua a la más reciente, y al final las resueltas. Se ordena tocando el encabezado de cualquier columna; otro toque invierte el orden. Se filtra por estado, laboratorio, técnico (incluidos los dados de baja, o "Sin asignar"), días de reporte y "Solo atrasadas". La columna **Antigüedad** cuenta desde el reporte: con 24 h o más la fila se marca en naranja como "Atrasada", y con 72 h o más en rojo como "Crítica". En las resueltas muestra cuánto tardaron. Al tocar una fila se abre el detalle con la descripción, el historial de estados y la solución, sin acciones de soporte.
