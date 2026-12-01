# HU-AL-08: Adjuntar una foto al reporte

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Alumno |
| **Plataforma** | Móvil |
| **Prioridad** | Baja |
| **Origen** | Propuesta |
| **Iteración sugerida** | Iteración 5 |
| **Dependencias** | `HU-AL-06` |

---

### Narrativa (Card)
**Como** alumno,  
**quiero** adjuntar una fotografía al reportar una incidencia,  
**para** que el técnico entienda mejor el problema antes de llegar al equipo.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] El formulario de reporte permite adjuntar una imagen de forma opcional.
- [x] Se puede tomar la foto con la cámara o elegirla de la galería.
- [x] Se valida el tamaño y formato de la imagen antes de enviarla.
- [ ] El soporte técnico y el administrador pueden ver la imagen en el detalle de la incidencia.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Integrar selector de cámara/galería en el formulario de reporte.
- [x] Validar tamaño y formato de la imagen antes de subirla.
- [x] Definir almacenamiento (endpoint/bucket) para adjuntos de incidencia.
- [ ] Mostrar la imagen adjunta en el detalle para alumno, soporte y administrador.

---

> **Nota:** Mejora opcional fuera del alcance base del documento del proyecto.
>
> **Pendiente:** la imagen se muestra al alumno en la confirmación y en el detalle de su reporte (HU-AL-07), y a soporte en el detalle de la incidencia (HU-ST-03). El endpoint ya la permite al administrador; falta mostrarla cuando exista su pantalla de detalle (HU-AD-09) con el widget `FotoIncidencia`.
