# HU-AD-03: Administrar personal de soporte técnico

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Administrador |
| **Plataforma** | Móvil |
| **Prioridad** | Media |
| **Origen** | Documento |
| **Iteración sugerida** | Iteración 4 |
| **Dependencias** | `HU-AD-02` |

---

### Narrativa (Card)
**Como** administrador,  
**quiero** consultar, editar y desactivar cuentas de técnicos de soporte,  
**para** mantener actualizado el personal sin perder el historial de atención.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Se muestra una lista de técnicos con búsqueda por nombre.
- [x] Se pueden editar los datos de contacto y restablecer la contraseña.
- [x] Al desactivar una cuenta, el técnico ya no puede iniciar sesión pero se conservan sus incidencias atendidas.
- [x] Una cuenta desactivada se puede reactivar.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Listado de técnicos con búsqueda por nombre.
- [x] Edición de datos de contacto y reseteo de contraseña.
- [x] Endpoint de activar/desactivar cuenta (baja lógica).
- [x] Conservar el historial de incidencias atendidas al desactivar una cuenta.

> **Implementación:** **Administrar técnicos** lista las cuentas de soporte con búsqueda por nombre y filtro por estado. Se editan nombre y correo, y se restablece la contraseña. El interruptor de cada técnico lo desactiva (baja lógica: ya no inicia sesión y su token deja de servir de inmediato) o lo reactiva, siempre con confirmación. Las incidencias que resolvió conservan quién las atendió.
>
> **Refactor (incidencias abiertas):** al desactivar a un técnico, o quitarle el rol de soporte, sus incidencias **En atención** vuelven a **Pendiente** sin técnico en la misma operación, para que otro las tome; antes se quedaban atoradas porque solo él podía resolverlas. El historial guarda el cambio con el administrador como autor y el motivo ("El técnico Juan Pérez fue dado de baja"), visible para el alumno, soporte y el administrador. Los técnicos activos reciben "Incidencia INC-AAAA-NNNN disponible de nuevo". Antes de confirmar, el diálogo dice cuántas tiene en atención y, al terminar, cuántas volvieron a Pendiente. Reactivarlo no le devuelve nada. La migración 0010 también liberó las que ya estaban atoradas con técnicos inactivos o sin técnico.
