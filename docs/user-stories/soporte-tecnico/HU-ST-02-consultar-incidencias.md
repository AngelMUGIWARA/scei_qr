# HU-ST-02: Consultar las incidencias reportadas

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Técnico de soporte |
| **Plataforma** | Móvil |
| **Prioridad** | Alta |
| **Origen** | Documento |
| **Iteración sugerida** | Iteración 3 |
| **Dependencias** | `HU-ST-01`, `HU-AL-06` |

---

### Narrativa (Card)
**Como** técnico de soporte,  
**quiero** ver la lista de incidencias reportadas por los alumnos,  
**para** conocer qué problemas hay pendientes de atender.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Se muestra una lista con folio, equipo, laboratorio, tipo de problema, fecha y estado.
- [x] Las incidencias pendientes aparecen primero, ordenadas de la más antigua a la más reciente.
- [x] Se puede filtrar por estado, laboratorio y fecha.
- [x] La lista se puede actualizar manualmente para ver incidencias nuevas.
- [x] Cuando no hay incidencias se muestra un mensaje informativo.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Endpoint de listado de incidencias con filtros por estado, laboratorio y fecha.
- [x] Implementar el ordenamiento por antigüedad/estado en la UI.
- [x] Agregar refresco manual de la lista.
- [x] Manejar el estado vacío (sin incidencias).
