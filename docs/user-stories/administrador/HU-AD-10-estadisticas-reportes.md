# HU-AD-10: Consultar estadísticas y reportes del sistema

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Administrador |
| **Plataforma** | Móvil |
| **Prioridad** | Media |
| **Origen** | Documento |
| **Iteración sugerida** | Iteración 4 |
| **Dependencias** | `HU-AD-08`, `HU-AD-09` |

---

### Narrativa (Card)
**Como** administrador,  
**quiero** ver estadísticas y reportes generales del sistema,  
**para** tener una visión global del uso de los equipos y de la atención de incidencias.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] El panel muestra el total de incidencias por estado y por laboratorio.
- [x] Se muestra el tiempo promedio de resolución de incidencias.
- [x] Se identifican los equipos con más incidencias y los más utilizados.
- [x] Todas las estadísticas se pueden filtrar por periodo.
- [x] Los datos provienen de la información generada en la aplicación móvil.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Endpoints de agregados: incidencias por estado/laboratorio y tiempo promedio de resolución.
- [x] Cálculo de los equipos con más incidencias y más uso.
- [x] Dashboard con filtros por periodo.

> **Implementación:** el panel está en la app móvil, en el menú del administrador (**Consultar estadísticas**), y usa `GET /reportes/dashboard`. El periodo se elige con **Hoy**, **7 días**, **30 días** (por defecto), **Este mes** o **Personalizado**; todos son días locales completos que terminan hoy, salvo el personalizado. Las incidencias cuentan por fecha de reporte y los usos por su inicio. Las tarjetas muestran incidencias, abiertas, resueltas, tiempo promedio de resolución (de las reportadas en el periodo ya resueltas), usos y tiempo de uso (solo de los usos terminados). Debajo hay barras por estado y por laboratorio (cada una dividida por estado), y los 5 equipos con más incidencias y los 5 más usados, incluidos los dados de baja.
