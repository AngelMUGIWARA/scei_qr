# HU-AL-09: Recibir notificación de cambio de estado

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Alumno |
| **Plataforma** | Móvil |
| **Prioridad** | Baja |
| **Origen** | Propuesta |
| **Iteración sugerida** | Iteración 5 |
| **Dependencias** | `HU-AL-07`, `HU-ST-05` |

---

### Narrativa (Card)
**Como** alumno,  
**quiero** recibir una notificación cuando cambie el estado de mi reporte,  
**para** enterarme sin tener que abrir la aplicación para revisarlo.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Se envía una notificación cuando la incidencia pasa a "En atención" y cuando pasa a "Resuelta".
- [x] Al tocar la notificación se abre el detalle del reporte correspondiente.
- [x] El alumno solo recibe notificaciones de sus propios reportes.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Configurar el servicio de notificaciones push (FCM/APNs).
- [x] Disparar notificación al cambiar el estado a "En atención" y a "Resuelta".
- [x] Manejar la navegación al detalle del reporte desde la notificación.
- [x] Filtrar las notificaciones para que solo lleguen al alumno propietario del reporte.

> **Implementación:** notificaciones push con Firebase Cloud Messaging, solo en Android. Al iniciar sesión, la app pide permiso una sola vez y registra el teléfono (`POST /notificaciones/token`); al cerrar sesión lo quita. Cada cuenta recibe en el último teléfono donde inició sesión. El aviso se envía solo cuando el reporte cambia de verdad a "En atención" (al tomarlo) o a "Resuelta", únicamente al alumno que lo reportó, con el folio, el equipo y laboratorio, y quién lo atiende o el inicio de la solución. Al tocarlo se abre el detalle del reporte; si la sesión es de otra cuenta, no se abre. Con la app abierta se muestra un aviso con **Ver**. Sin la configuración de Firebase el sistema funciona igual, sin notificaciones.
