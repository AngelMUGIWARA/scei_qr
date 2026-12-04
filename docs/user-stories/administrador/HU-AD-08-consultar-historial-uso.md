# HU-AD-08: Consultar el historial de uso de los equipos

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Administrador |
| **Plataforma** | Móvil |
| **Prioridad** | Alta |
| **Origen** | Documento |
| **Iteración sugerida** | Iteración 4 |
| **Dependencias** | `HU-AL-03` |

---

### Narrativa (Card)
**Como** administrador,  
**quiero** consultar los registros de uso de las computadoras,  
**para** supervisar quién utiliza los equipos, cuándo y por cuánto tiempo.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Se muestra una tabla con equipo, laboratorio, alumno, fecha, hora de inicio, hora de fin y duración.
- [x] Se puede filtrar por rango de fechas, laboratorio, equipo y alumno.
- [x] La tabla tiene paginación y ordenamiento por columnas.
- [x] Los datos coinciden con los registros creados desde la aplicación móvil.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Endpoint de consulta de registros de uso con filtros (fecha, laboratorio, equipo, alumno).
- [x] Tabla con paginación y ordenamiento en el panel web.

> **Implementación:** la tabla está en la app móvil, en el panel del administrador (**Consultar historial de uso**), y se desplaza a los lados. Usa `GET /usos/historial` con páginas de 20 registros. Se ordena tocando el encabezado de una columna; otro toque invierte el orden. Los usos en curso se muestran como "En curso", sin duración. Desde ahí el administrador puede **Finalizar** un uso que el alumno olvidó, y debajo de la hora de fin se indica si lo cerró administración o se cerró automáticamente (HU-AL-04). El filtro de alumno busca por nombre, usuario o matrícula, y el de equipo muestra solo los del laboratorio elegido, incluidos los dados de baja. Las fechas se filtran por día local de inicio.
- [x] Pruebas de consistencia con los datos generados desde la app móvil.
