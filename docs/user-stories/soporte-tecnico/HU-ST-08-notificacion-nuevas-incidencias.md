# HU-ST-08: Recibir notificación de nuevas incidencias

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Técnico de soporte |
| **Plataforma** | Móvil |
| **Prioridad** | Media |
| **Origen** | Propuesta |
| **Iteración sugerida** | Iteración 5 |
| **Dependencias** | `HU-AL-06` |

---

### Narrativa (Card)
**Como** técnico de soporte,  
**quiero** recibir una notificación cuando un alumno reporte una nueva incidencia,  
**para** atenderla con rapidez aunque no tenga la aplicación abierta.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Se envía una notificación al soporte técnico cuando se crea una incidencia nueva.
- [x] La notificación indica equipo y laboratorio.
- [x] Al tocarla se abre el detalle de la incidencia.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Disparar notificación push al crearse una incidencia nueva.
- [x] Incluir equipo y laboratorio en el contenido de la notificación.
- [x] Manejar la navegación al detalle desde la notificación.

> **Implementación:** al crearse una incidencia (no en los reintentos del mismo reporte), se avisa a todos los técnicos de soporte activos con teléfono registrado. La notificación dice "Nueva incidencia INC-AAAA-NNNN" y, debajo, el código del equipo, el laboratorio, el tipo y el título. Al tocarla se abre el detalle de la incidencia, solo con la cuenta a la que va dirigida. Ver la nota de HU-AL-09 para el registro del teléfono y el aviso con la app abierta. Si el técnico que atendía una incidencia es dado de baja (HU-AD-03), la incidencia vuelve a Pendiente y se avisa igual a los técnicos activos con "Incidencia INC-AAAA-NNNN disponible de nuevo".

---

> **Nota:** El documento indica que el soporte "podrá recibirla"; esta historia detalla esa recepción.
