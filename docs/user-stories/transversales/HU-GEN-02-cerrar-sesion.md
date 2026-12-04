# HU-GEN-02: Cerrar sesión

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Usuario del sistema |
| **Plataforma** | Móvil|
| **Prioridad** | Media |
| **Origen** | Propuesta |
| **Iteración sugerida** | Iteración 4 |
| **Dependencias** | Ninguna |

---

### Narrativa (Card)
**Como** usuario del sistema,  
**quiero** cerrar mi sesión desde la aplicación,  
**para** evitar que otra persona use mi cuenta en un dispositivo compartido.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Existe una opción visible de "Cerrar sesión" en la aplicación móvil.
- [x] Al cerrar sesión se elimina el token o sesión almacenada en el dispositivo.
- [x] Después de cerrar sesión no se puede volver a las pantallas internas con el botón "atrás".
- [x] La sesión también expira automáticamente tras un periodo de inactividad definido por el equipo.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Implementar endpoint/acción de logout que invalide el token de sesión.
- [x] Eliminar el token almacenado localmente.
- [x] Configurar expiración automática de sesión por inactividad.
- [x] Pruebas de que las rutas protegidas dejan de ser accesibles tras cerrar sesión.

> **Implementación:**
> - **Cerrar sesión:** el botón de los tres inicios pide confirmación. La app avisa al servidor (`POST /auth/logout`, máximo 5 s) y borra el token del teléfono. El servidor incrementa la versión de sesión de la cuenta: todos los tokens emitidos antes dejan de servir (401) en cualquier teléfono, y deja de enviar notificaciones a ese teléfono. Sin conexión la sesión se cierra igual y el aviso queda pendiente; se reintenta al abrir la app o antes del siguiente inicio de sesión.
> - **Sin volver atrás:** al quedar sin sesión se limpia toda la pila de pantallas y se regresa al login.
> - **Expiración:** a los **15 minutos** sin tocar la pantalla la sesión se cierra sola, también si la app estuvo en segundo plano o el sistema la cerró. Además se cierra cuando vence el token (8 h) o cuando el servidor rechaza el token (401) en cualquier pantalla. El login explica el motivo: "Tu sesión se cerró por inactividad" o "Tu sesión expiró".
> - **Pruebas:** en la API, todas las rutas salvo login y health responden 401 sin token, con token inválido, vencido, de una cuenta dada de baja o emitido antes de cerrar sesión; una prueba falla si se agrega una ruta sin protección. En la app: confirmación, aviso pendiente sin red, cierre por inactividad, vencimiento y 401, y que "atrás" no regresa.
