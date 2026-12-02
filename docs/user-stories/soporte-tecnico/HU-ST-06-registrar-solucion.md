# HU-ST-06: Registrar la solución aplicada

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Técnico de soporte |
| **Plataforma** | Móvil |
| **Prioridad** | Alta |
| **Origen** | Documento |
| **Iteración sugerida** | Iteración 3 |
| **Dependencias** | `HU-ST-05` |

---

### Narrativa (Card)
**Como** técnico de soporte,  
**quiero** registrar la solución que apliqué a una incidencia,  
**para** dejar constancia del trabajo realizado y poder consultarlo después.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Para marcar una incidencia como "Resuelta" es obligatorio escribir la solución aplicada.
- [x] Se guarda la fecha y hora de resolución junto con la solución.
- [ ] La solución es visible para el alumno que reportó y para el administrador. *(Parcial: el alumno y soporte la ven en la app; la API ya se la entrega al administrador, cuya pantalla llega con `HU-AD-09`.)*
- [x] No se puede editar la solución una vez cerrada la incidencia, salvo que se registre como una nueva nota.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Hacer obligatorio el campo de solución al marcar la incidencia como "Resuelta".
- [x] Guardar la fecha y hora de resolución.
- [ ] Mostrar la solución en el detalle visible para alumno y administrador. *(Parcial: falta la pantalla del administrador, `HU-AD-09`.)*
- [x] Definir el mecanismo para agregar notas adicionales tras el cierre.

> **Avance (rama de HU-ST-05):** resolver exige la solución y guarda su fecha.
>
> **Notas después del cierre (rama de HU-ST-06):** la solución no se edita. Cualquier técnico de soporte agrega notas a una incidencia resuelta (`POST /incidencias/{id}/notas`, de 1 a 1000 caracteres, con autor, fecha y hora). Las notas no se editan ni se borran, y reintentar el envío no las duplica. El alumno que reportó, soporte y el administrador las ven en el detalle; la pantalla del administrador llega con `HU-AD-09`.
