# HU-AL-03: Registrar el uso de un equipo

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Alumno |
| **Plataforma** | Móvil |
| **Prioridad** | Alta |
| **Origen** | Documento |
| **Iteración sugerida** | Iteración 2 |
| **Dependencias** | `HU-AL-01`, `HU-AL-02`, `HU-AD-06` |

---

### Narrativa (Card)
**Como** alumno,  
**quiero** que al escanear el QR se registre automáticamente el equipo que utilizo junto con mis datos de usuario,  
**para** dejar constancia de su uso sin llenar formularios.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [ ] Después del escaneo se pide confirmar antes de guardar el registro.
- [ ] El registro guarda equipo, alumno, fecha y hora de inicio.
- [ ] No se permite un segundo registro activo para el mismo alumno ni para un equipo que ya está en uso.
- [ ] Se muestra una confirmación visual cuando el registro se guardó correctamente.
- [ ] Si no hay conexión, se informa al alumno y se le permite reintentar sin volver a escanear.

---

### Tareas de Ingeniería (Engineering Tasks)
- [ ] Implementar pantalla de confirmación tras el escaneo.
- [ ] Crear endpoint para registrar el uso (equipo, alumno, fecha/hora de inicio).
- [ ] Validar que no exista un registro activo duplicado para el alumno o el equipo.
- [ ] Manejar el registro sin conexión y su reintento de envío.
- [ ] Pruebas de integración del flujo escaneo → registro.

> **Nota (refactor de HU-AD-06):** el registro exige el token del QR escaneado, y la API ya no lo devuelve en ninguna consulta, así que el uso solo se puede registrar escaneando la etiqueta de la computadora.

> **Nota (refactor de HU-AL-04):** si el equipo ya está en uso por otro alumno, quien escanea no puede finalizar ese uso porque no es suyo. Se le indica: *"El equipo "LAB-PC-001" ya está en uso por otro alumno. Pide a administración que lo finalice o espera a que se libere."* El equipo se libera cuando el dueño finaliza su uso, cuando administración lo finaliza desde el Historial de uso (HU-AD-08) o, como máximo, a las 4 horas con el cierre automático (HU-AL-04).
