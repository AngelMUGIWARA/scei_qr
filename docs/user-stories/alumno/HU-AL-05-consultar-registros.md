# HU-AL-05: Consultar mis registros de uso

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Alumno |
| **Plataforma** | Móvil |
| **Prioridad** | Media |
| **Origen** | Documento |
| **Iteración sugerida** | Iteración 2 |
| **Dependencias** | `HU-AL-03` |

---

### Narrativa (Card)
**Como** alumno,  
**quiero** consultar el historial de las computadoras que he utilizado,  
**para** saber cuándo y en qué equipos he trabajado.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Se muestra una lista ordenada del registro más reciente al más antiguo.
- [x] Cada registro incluye equipo, laboratorio, fecha, hora de inicio y hora de fin.
- [x] Solo se muestran los registros del alumno que inició sesión.
- [x] Cuando no hay registros se muestra un mensaje informativo.
- [x] La lista carga de forma progresiva cuando hay muchos registros.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Endpoint de listado paginado de registros de uso por alumno.
- [x] Implementar la pantalla de historial con carga progresiva.
- [x] Manejar el estado vacío (sin registros).
- [x] Pruebas de integración de la consulta filtrada por usuario.
