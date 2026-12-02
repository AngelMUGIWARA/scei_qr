# HU-ST-09: Escanear el QR del equipo en sitio

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Técnico de soporte |
| **Plataforma** | Móvil |
| **Prioridad** | Baja |
| **Origen** | Propuesta |
| **Iteración sugerida** | Iteración 5 |
| **Dependencias** | `HU-ST-04` |

---

### Narrativa (Card)
**Como** técnico de soporte,  
**quiero** escanear el código QR de la computadora cuando llego al laboratorio,  
**para** confirmar que atiendo el equipo correcto y ver sus incidencias abiertas.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Al escanear un QR válido se muestran los datos del equipo y sus incidencias abiertas.
- [x] Si el equipo tiene una incidencia pendiente, se ofrece tomarla directamente.
- [x] Un QR inválido muestra un mensaje claro y permite reintentar.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Reutilizar el componente de escaneo QR de la app de alumno.
- [x] Endpoint para consultar equipo e incidencias abiertas a partir del QR.
- [x] Agregar la acción rápida "tomar incidencia" desde el resultado del escaneo.

> **Implementación:** botón **Escanear QR** en la pantalla de soporte. El escáner del alumno valida el código y, al confirmar el equipo, `GET /incidencias/qr/{token}` devuelve el equipo y sus abiertas en una sola consulta. Las pendientes se toman ahí mismo con confirmación; al tocar una se abre su detalle para resolverla.
