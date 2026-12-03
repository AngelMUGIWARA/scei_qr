# HU-AD-11: Exportar reportes

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Administrador |
| **Plataforma** | Móvil |
| **Prioridad** | Baja |
| **Origen** | Propuesta |
| **Iteración sugerida** | Iteración 5 |
| **Dependencias** | `HU-AD-08`, `HU-AD-09` |

---

### Narrativa (Card)
**Como** administrador,  
**quiero** exportar el historial de uso y las incidencias,  
**para** compartirlos o analizarlos fuera del sistema.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Se puede exportar a PDF o CSV la información filtrada en pantalla.
- [x] El archivo exportado incluye los filtros aplicados y la fecha de generación.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Función de exportación a PDF/CSV de los datos filtrados en pantalla.
- [x] Incluir los filtros aplicados y la fecha de generación en el archivo exportado.

> **Implementación:** en **Historial de uso** y en **Supervisar incidencias** el ícono de descarga de la barra pregunta **PDF** o **CSV** y exporta todos los registros que cumplen los filtros y el orden de la tabla, no solo la página visible (hasta 5000; si son más, pide acotar los filtros). El menú del administrador tiene **Exportar reportes**, que lleva a cualquiera de las dos tablas. El archivo se genera en el servidor (`GET /usos/historial/exportar` y `GET /incidencias/supervision/exportar`) y se entrega con la hoja de compartir del sistema. Incluye título, fecha y hora de generación en la hora local del teléfono (por ejemplo, "hora local UTC-06:00"), quién lo generó, los filtros en palabras ("Sin filtros" si no hay), el orden y el total. El CSV va en UTF-8 con BOM para que Excel respete los acentos, escapa lo que parece fórmula y, en incidencias, agrega descripción y solución. Los nombres son `historial-uso-AAAA-MM-DD-HHMM` e `incidencias-AAAA-MM-DD-HHMM`.
