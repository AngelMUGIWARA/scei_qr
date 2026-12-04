# HU-AL-04: Finalizar el uso de un equipo

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Alumno |
| **Plataforma** | Móvil |
| **Prioridad** | Media |
| **Origen** | Propuesta |
| **Iteración sugerida** | Iteración 2 |
| **Dependencias** | `HU-AL-03` |

---

### Narrativa (Card)
**Como** alumno,  
**quiero** indicar cuándo termino de usar una computadora,  
**para** que quede registrado el tiempo de uso y el equipo aparezca como disponible.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Mientras exista un registro activo se muestra el botón "Finalizar uso".
- [x] Al finalizar se guarda la fecha y hora de fin y se calcula la duración.
- [x] Una vez finalizado, el equipo puede ser registrado por otro alumno.
- [x] Se muestra un resumen del uso (equipo, hora de inicio, hora de fin y duración).

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Implementar el botón "Finalizar uso" condicionado a un registro activo.
- [x] Endpoint para actualizar el registro con hora de fin y cálculo de duración.
- [x] Liberar el equipo para nuevos registros al finalizar el uso.
- [x] Mostrar un resumen del uso al finalizar.
- [x] Definir con el equipo si se implementa un cierre automático por tiempo máximo.

---

> **Nota:** El equipo debe definir si el sistema cerrará automáticamente los registros que el alumno olvide finalizar (por ejemplo, tras un tiempo máximo).
>
> **Decisión (refactor de usos olvidados):** sí. Un uso activo por más de 4 horas (`USO_MAX_HORAS` en el servidor) se cierra solo, con hora de fin = inicio + 4 h, para que el olvido no infle la duración. El alumno recibe "Tu uso de LAB-PC-001 se cerró automáticamente". Un uso vencido nunca bloquea: se cierra antes de registrar otro, aunque la revisión periódica (cada 5 minutos) no haya pasado. Además:
> - El administrador puede finalizar un uso en curso desde **Historial de uso**, con confirmación; la hora de fin es la de ese momento y se avisa al alumno.
> - Dar de baja un equipo o a un alumno cierra su uso activo.
> - Cada uso guarda quién lo cerró. "Mis registros" muestra "Cerrado automáticamente" o "Finalizado por administración", y el historial del administrador dice quién lo finalizó.
> - Si el alumno toca "Finalizar uso" cuando ya se había cerrado, ve el motivo y la tarjeta se actualiza; con la app abierta, el aviso también la actualiza.
> - Si dos personas finalizan a la vez, solo una lo registra.
> - La migración 0011 cerró los usos que ya llevaban más de 4 horas abiertos.
