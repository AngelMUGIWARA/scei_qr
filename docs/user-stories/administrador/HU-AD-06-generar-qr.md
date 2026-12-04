# HU-AD-06: Generar el código QR único de cada equipo

| Metadato | Detalle |
| :--- | :--- |
| **Rol** | Administrador |
| **Plataforma** | Móvil |
| **Prioridad** | Alta |
| **Origen** | Documento |
| **Iteración sugerida** | Iteración 1 |
| **Dependencias** | `HU-AD-04` |

---

### Narrativa (Card)
**Como** administrador,  
**quiero** que el sistema genere un código QR único para cada computadora,  
**para** que los alumnos y técnicos puedan identificarla desde la aplicación móvil.

---

### Criterios de Aceptación (Confirmation / Pruebas)
- [x] Al registrar un equipo se genera automáticamente su QR.
- [x] El QR codifica un identificador estable y único que no cambia al editar el equipo.
- [x] Dos equipos nunca comparten el mismo QR.
- [x] Se puede visualizar el QR en el detalle del equipo.
- [x] Si el QR se regenera, el anterior deja de ser válido y se informa al administrador.

---

### Tareas de Ingeniería (Engineering Tasks)
- [x] Generar identificador único y código QR al crear el equipo.
- [x] Implementar el servicio de generación de QR.
- [x] Mostrar el QR en el detalle del equipo.
- [x] Implementar la regeneración de QR invalidando el anterior.

> **Implementación:** al crear el equipo el servidor le asigna un token UUID único (restricción `unique` en la base de datos) que no cambia al editarlo. El administrador ve el QR en el detalle del equipo (`GET /equipos/{id}/qr`, PNG, SVG o PDF dibujados por el servidor). **Regenerar** pide confirmación, invalida el anterior (escanearlo responde que el QR no es válido) y avisa que el código anterior dejó de ser válido.
>
> **Refactor (token oculto):** el token del QR nunca sale de la API en JSON, ni en equipos ni anidado en usos o incidencias. Antes, cualquier alumno podía listar los equipos, leer sus tokens y registrar uso sin estar frente a la computadora. Ahora `GET /equipos` y `GET /equipos/{id}` son solo del administrador, que no necesita el token porque el servidor dibuja el QR. El alumno y soporte obtienen el equipo únicamente escaneando (`GET /equipos/qr/{token}`). Una prueba recorre todas las rutas con los tres roles y falla si alguna devuelve un token. Quien ya escaneó un QR conoce ese token, porque está impreso; para cortarlo, el administrador regenera el QR.
