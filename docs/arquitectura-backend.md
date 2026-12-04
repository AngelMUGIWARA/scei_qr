# Plan: Backend del sistema (NestJS + PostgreSQL)

**Proyecto:** `scei_qr` (app Flutter) + `scei_qr_api` (backend NestJS)
**Backlog cubierto:** las 32 historias de usuario (HU-GEN-*, HU-AL-*, HU-ST-*, HU-AD-*)
**Fecha:** 2026-10-20
**Relacionado:** [arquitectura-login-sesion.md](./arquitectura-login-sesion.md) (cliente Flutter que consume esta API)

---

## 1. Decisión de tecnología

| Capa | Elección | Motivo |
|---|---|---|
| Runtime | **Node.js 20 LTS** | Ecosistema maduro, despliegue barato |
| Framework | **NestJS (TypeScript)** | Módulos, guards de roles, DTOs e inyección de dependencias = espejo de la Clean Architecture del cliente |
| ORM | **Prisma** | Migraciones, tipos generados y consultas tipadas |
| Base de datos | **PostgreSQL** | Robusto, gratis (Neon/Supabase/Render) |
| Auth | **JWT (access token) + bcrypt** | Contrato ya asumido por el cliente (`role` y `exp` en el token) |
| Documentación | **@nestjs/swagger** | Define el contrato OpenAPI que consume `HttpAuthDataSource` |
| QR | **qrcode** (npm) | Generación del QR único por equipo (HU-AD-06/07) |
| Push | **firebase-admin** | Notificaciones FCM (HU-AL-09, HU-ST-08) |
| Exportación | **exceljs / pdfmake** | Reportes (HU-AD-11) |
| Pruebas | **Jest + supertest** | Cumple el DoD de XP |

*Alternativa evaluada: FastAPI (Python). Se eligió NestJS por su estructura idéntica a la ya planeada en el cliente y por el tipado del contrato de API.*

---

## 2. Estructura del proyecto

Crear en una carpeta hermana: `INTEGRADORA MOVIL/scei_qr_api/`

```
scei_qr_api/
├── prisma/
│   ├── schema.prisma              # modelo de datos
│   ├── migrations/
│   └── seed.ts                    # usuarios de prueba (3 roles) y equipos demo
├── src/
│   ├── main.ts                    # bootstrap:Swagger, ValidationPipe, CORS
│   ├── app.module.ts              # módulos raíz
│   ├── common/
│   │   ├── guards/jwt-auth.guard.ts      # valida token JWT
│   │   ├── guards/roles.guard.ts         # HU-GEN-01: control por rol
│   │   ├── decorators/roles.decorator.ts # @Roles('ADMIN')
│   │   ├── decorators/current-user.decorator.ts
│   │   ├── filters/http-exception.filter.ts  # errores tipados y genéricos
│   │   └── interceptors/logging.interceptor.ts
│   ├── modules/
│   │   ├── auth/                  # login, logout, refresh (HU-AL-01, HU-ST-01, HU-AD-01)
│   │   ├── usuarios/              # alumnos y soporte (HU-AD-02/03, HU-AD-12)
│   │   ├── equipos/               # CRUD equipos + QR (HU-AD-04/05/06/07, HU-ST-03)
│   │   ├── usos/                  # registro de uso de equipos (HU-AL-03/04/05, HU-AD-08)
│   │   ├── incidencias/           # reportes y estados (HU-AL-06/07, HU-ST-02/04/05/06/07, HU-AD-09)
│   │   ├── reportes/              # estadísticas y exportación (HU-AD-10/11)
│   │   └── notificaciones/        # FCM push (HU-AL-09, HU-ST-08)
│   └── config/                    # variables de entorno (app.config.ts)
├── test/                          # pruebas e2e por módulo
├── .env.example
├── Dockerfile
└── package.json
```

Cada módulo sigue el mismo patrón: `*.controller.ts` → `*.service.ts` → `prisma.service.ts`.

---

## 3. Modelo de datos (Prisma)

```prisma
enum Rol        { ALUMNO  SOPORTE  ADMIN }
enum EstadoUso  { ACTIVO  FINALIZADO }
enum EstadoIncidencia { PENDIENTE  EN_ATENCION  RESUELTA }

model Usuario {
  id           Int      @id @default(autoincrement())
  username     String   @unique
  passwordHash String
  fullName     String
  rol          Rol
  activo       Boolean  @default(true)
  createdAt    DateTime @default(now())
  usos         Uso[]
  incidencias  Incidencia[]
}

model Equipo {
  id         Int      @id @default(autoincrement())
  codigo     String   @unique   // código interno del equipo
  nombre     String
  descripcion String?
  ubicacion  String              // laboratorio, salón, fila (HU-ST-03)
  qrToken    String   @unique   // payload del QR único (HU-AD-06); nunca sale en JSON
  activo     Boolean  @default(true)
  usos       Uso[]
  incidencias Incidencia[]
}

model Uso {
  id         Int        @id @default(autoincrement())
  alumno     Usuario    @relation(fields: [alumnoId], references: [id])
  alumnoId   Int
  equipo     Equipo     @relation(fields: [equipoId], references: [id])
  equipoId   Int
  inicio     DateTime   @default(now())
  fin        DateTime?
  estado     EstadoUso  @default(ACTIVO)
  cierre     String?              // HU-AL-04: ALUMNO, ADMIN o AUTOMATICO; nulo mientras sigue activo
  cerradoPorId Int?               // HU-AL-04: quién lo finalizó; nulo en el cierre automático
}

model Incidencia {
  id          Int               @id @default(autoincrement())
  equipo      Equipo            @relation(fields: [equipoId], references: [id])
  equipoId    Int
  reportadaPor Usuario          @relation(fields: [reportadaPorId], references: [id])
  reportadaPorId Int
  atendidaPor Usuario?          @relation(fields: [atendidaPorId], references: [id])
  atendidaPorId Int?
  titulo      String
  descripcion String
  fotoUrl     String?                    // HU-AL-08 (storage: local / S3 / Cloudinary)
  estado      EstadoIncidencia @default(PENDIENTE)
  solucion    String?
  creadaEn    DateTime         @default(now())
  actualizadaEn DateTime       @updatedAt
}
```

---

## 4. Contrato de API (resumen)

Base: `/api/v1`. Todas las rutas protegidas envían `Authorization: Bearer <jwt>`.

> **Usos olvidados (HU-AL-04):** un uso activo por más de `USO_MAX_HORAS` (4 por defecto) se cierra solo, con fin = inicio + 4 h para no inflar la duración, y se avisa al alumno. Lo revisa una tarea del servidor cada `USO_CIERRE_INTERVALO` segundos (300; 0 la desactiva) y, para que un uso vencido nunca bloquee, también se revisa al registrar un uso, al finalizarlo y al consultar los registros. Dar de baja un equipo o a un alumno cierra su uso activo en la misma transacción (cierre `ADMIN`).

> **Token del QR (HU-AD-06):** ninguna respuesta JSON incluye `qrToken`, ni de equipos ni anidado en usos o incidencias. Es la prueba de que el alumno está frente a la computadora (`POST /usos` lo pide): el alumno y soporte lo obtienen solo escaneando la etiqueta y el QR del administrador lo dibuja el servidor (`/equipos/:id/qr`, `/equipos/etiquetas`). `tests/test_token_qr_oculto.py` recorre todas las rutas con los tres roles y falla si alguna lo devuelve.

| Método | Ruta | Rol permitido | Historia |
|---|---|---|---|
| POST | `/auth/login` | público | HU-AL-01, HU-ST-01, HU-AD-01 |
| POST | `/auth/logout` | autenticado | HU-GEN-02 (incrementa `sesionVersion` del usuario: todos los tokens emitidos antes dejan de servir, en cualquier teléfono; también quita el token de notificaciones) |
| GET | `/usuarios` | ADMIN | HU-AD-03, HU-AD-12 |
| POST | `/usuarios` | ADMIN | HU-AD-02, HU-AD-12 |
| PATCH | `/usuarios/:id` | ADMIN | HU-AD-03, HU-AD-12 (al desactivar a un técnico o quitarle el rol de soporte, sus incidencias `EN_ATENCION` vuelven a `PENDIENTE` sin técnico en la misma transacción, con `motivo` en el historial, y se avisa a los técnicos activos; responde el usuario más `incidenciasLiberadas`) |
| GET | `/equipos` | ADMIN | HU-AD-05 (alumno y soporte obtienen el equipo escaneando, con `/equipos/qr/:qrToken`) |
| GET | `/equipos/:id` | ADMIN | HU-AD-05, HU-AD-06 |
| POST | `/equipos` | ADMIN | HU-AD-04 |
| PATCH | `/equipos/:id` | ADMIN | HU-AD-05 |
| GET | `/equipos/:id/qr` | ADMIN | HU-AD-06 (devuelve PNG/SVG/PDF del QR) |
| POST | `/equipos/:id/regenerar-qr` | ADMIN | HU-AD-06 (invalida el QR anterior; responde el equipo sin el token) |
| GET | `/equipos/qr/:qrToken` | autenticado | HU-AL-02, HU-ST-03 (resuelve el QR escaneado) |
| POST | `/usos` | ALUMNO | HU-AL-03 (body: `qrToken`) |
| PATCH | `/usos/:id/finalizar` | ALUMNO, ADMIN | HU-AL-04 (el alumno, solo los suyos; el administrador, cualquiera que siga activo, y se avisa al alumno. Solo uno gana si dos finalizan a la vez: el otro recibe 409 con el motivo, por ejemplo "El uso se cerró automáticamente al cumplir 4 horas.". Cada uso responde `cierre` y, en el historial y para el administrador, `cerradoPor`) |
| GET | `/usos/mis-registros?limit=&antesDeId=` | ALUMNO | HU-AL-04, HU-AL-05 (paginación opcional: `limit` 1-100, `antesDeId` = último registro recibido; sin parámetros devuelve todo) |
| GET | `/usos/historial?desde=&hasta=&laboratorio=&equipoId=&alumnoId=&alumno=&orden=&dir=&pagina=&tamano=` | ADMIN | HU-AD-08 (todos los filtros son opcionales; `desde` incluido y `hasta` no, sobre el inicio; `alumno` busca por nombre, usuario o matrícula sin distinguir acentos; `orden`: `inicio`, `fin`, `duracion`, `equipo`, `laboratorio` o `alumno`, con `dir` `asc` o `desc`, y los usos en curso al final; `tamano` de 1 a 100, 20 por defecto; responde `{items, total, pagina, tamano}`) |
| POST | `/incidencias` | ALUMNO | HU-AL-06 (multipart: `equipoId`, `tipo`, `descripcion`, `idempotencyKey` y `foto` opcionales; responde con `folio`) |
| GET | `/incidencias/:id/foto` | alumno que reportó, SOPORTE, ADMIN | HU-AL-08 (imagen privada; jpg, png o webp de hasta 5 MB) |
| GET | `/usos/historial/exportar?formato=pdf\|csv&zona=&...` | ADMIN | HU-AD-11 (mismos filtros y orden que `/usos/historial`, sin página; todos los registros que cumplen, hasta 5000, o 400 "Son demasiados registros (N). Acota los filtros para exportar hasta 5000."; `zona` es el desfase de la hora local en minutos, de -840 a 840, para fechas y horas del archivo; el archivo lleva título, fecha y hora de generación, quién lo generó, filtros legibles ("Sin filtros" si no hay), orden y total; CSV en UTF-8 con BOM; responde como adjunto `historial-uso-AAAA-MM-DD-HHMM.pdf\|csv`) |
| GET | `/incidencias/:id` | alumno que reportó, SOPORTE, ADMIN | HU-AL-07, HU-ST-06 (detalle con `historial` de estados y `notas`; cada cambio trae `motivo`, nulo salvo cuando no lo decidió quien la atiende, HU-AD-03) |
| GET | `/incidencias/mis-reportes` | ALUMNO | HU-AL-07 |
| GET | `/incidencias?estado=&laboratorio=&desde=&hasta=&asignadas=mias&abiertas=&fechaDe=&q=` | SOPORTE, ADMIN | HU-ST-02, HU-ST-04, HU-ST-07 (`desde` incluido, `hasta` no; `abiertas=true` excluye las resueltas; `fechaDe=resolucion` filtra y ordena por fecha de resolución; `q` busca por folio o código o nombre del equipo; cada incidencia trae `resueltaEn`) |
| GET | `/incidencias/supervision?estado=&laboratorio=&tecnicoId=&sinAsignar=&atrasadas=&desde=&hasta=&orden=&dir=&pagina=&tamano=` | ADMIN | HU-AD-09 (todos los filtros son opcionales; `tecnicoId` y `sinAsignar=true` no se combinan; `atrasadas=true` deja las abiertas con más de 24 h desde el reporte; `desde` incluido y `hasta` no, sobre el reporte; sin `orden`, primero las pendientes y luego las en atención, de la más antigua, y al final las resueltas, de la más reciente; `orden`: `folio`, `equipo`, `laboratorio`, `alumno`, `tecnico`, `estado`, `reporte` o `antiguedad`, con `dir` `asc` o `desc`; `tamano` de 1 a 100, 20 por defecto; responde `{items, total, pagina, tamano}` y el alumno trae su matrícula) |
| GET | `/incidencias/supervision/exportar?formato=pdf\|csv&zona=&...` | ADMIN | HU-AD-11 (mismos filtros y orden que `/incidencias/supervision`, con el mismo encabezado, límite y `zona` que el historial; el CSV agrega descripción y solución, que el PDF omite; adjunto `incidencias-AAAA-MM-DD-HHMM.pdf\|csv`) |
| GET | `/incidencias/laboratorios` | SOPORTE, ADMIN | HU-ST-02 |
| PATCH | `/incidencias/:id/tomar` | SOPORTE | HU-ST-04 (PENDIENTE → EN_ATENCION; repetirla el mismo técnico es correcto, 409 si la tomó otro) |
| PATCH | `/incidencias/:id/estado` | SOPORTE | HU-ST-05 (PENDIENTE → EN_ATENCION; para resolver se usa `/solucion`) |
| PATCH | `/incidencias/:id/solucion` | SOPORTE asignado | HU-ST-05, HU-ST-06 (→ RESUELTA con solución obligatoria; repetirla igual es correcto) |
| POST | `/incidencias/:id/notas` | SOPORTE | HU-ST-06 (solo resueltas; texto de 1 a 1000 caracteres; `idempotencyKey` opcional evita duplicados; responde el detalle) |
| GET | `/incidencias/qr/:qrToken` | SOPORTE | HU-ST-09 (equipo escaneado y sus incidencias abiertas, pendientes primero; 404 si el QR no es válido o el equipo está dado de baja) |
| GET | `/incidencias/historial` | SOPORTE, ADMIN | Anterior a HU-ST-07; la app usa `GET /incidencias?asignadas=mias&estado=RESUELTA&fechaDe=resolucion` |
| GET | `/reportes/estadisticas` | ADMIN | Totales generales sin periodo |
| GET | `/reportes/dashboard?desde=&hasta=` | ADMIN | HU-AD-10 (fechas opcionales; `desde` incluido y `hasta` no; las incidencias cuentan por fecha de reporte y los usos por inicio. Responde `incidencias` con `total`, `pendientes`, `enAtencion`, `resueltas`, `porLaboratorio` (de más a menos incidencias, sin laboratorio como `null`), `resolucion` (`promedioSegundos` de las reportadas en el periodo ya resueltas, o `null`, y cuántas son) y `equiposConMas` (5); y `usos` con `total`, `enCurso`, `segundos` (solo terminados) y `equiposMasUsados` (5, por número de usos). Los empates se resuelven por código del equipo) |
| POST | `/notificaciones/token` | autenticado | HU-AL-09, HU-ST-08 (`{token}` de FCM del teléfono, sin espacios, hasta 4096 caracteres; un token por usuario, el último; si ese teléfono era de otra cuenta, se le quita a esa cuenta; 201) |
| DELETE | `/notificaciones/token` | autenticado | HU-AL-09, HU-ST-08 (el teléfono deja de recibir avisos de la cuenta; 204) |
| GET | `/reportes/exportar?format=xlsx\|pdf` | ADMIN | Totales generales en Excel o PDF; la app usa las dos exportaciones de HU-AD-11 |

### Reglas de negocio clave

1. **Login**: credenciales inválidas o cuenta inactiva → error **genérico** `401 "Usuario o contraseña incorrectos"` (no revelar cuál falló, CA de HU-AL-01).
2. **Token JWT**: payload `{ sub, username, role, ver }`, expiración 8h. El cliente valida `exp` con `jwt_decoder`. `ver` es la `sesionVersion` del usuario al iniciar sesión; si no coincide con la actual (cerró sesión), el servidor responde 401 (HU-GEN-02).
3. **Transiciones de incidencia**: solo `PENDIENTE → EN_ATENCION → RESUELTA`; un `PATCH` fuera de orden devuelve `409 Conflict`.
4. **Tomar incidencia**: debe fallar si alguien más ya la tomó (condición transaccional en Prisma).
5. **Uso de equipo**: solo un `Uso` ACTIVO por alumno a la vez; escanear otro QR con uso activo → `409`.

---

## 5. Pasos de creación (checklist)

```bash
# 1. Crear el proyecto (carpeta hermana de scei_qr)
npx @nestjs/cli new scei_qr_api --package-manager npm
cd scei_qr_api

# 2. Prisma + PostgreSQL
npm i @prisma/client
npm i -D prisma
npx prisma init --datasource-provider postgresql
# Editar prisma/schema.prisma con el modelo de la sección 3
npx prisma migrate dev --name init
npx prisma db seed

# 3. Dependencias principales
npm i @nestjs/config @nestjs/jwt @nestjs/passport passport passport-jwt bcrypt
npm i class-validator class-transformer @nestjs/swagger
npm i qrcode firebase-admin exceljs pdfmake multer
npm i -D @nestjs/testing @types/passport-jwt @types/bcrypt @types/multer

# 4. Módulos en orden de desarrollo (siguiendo las iteraciones del backlog)
nest g resource modules/auth --no-spec        # Iteración 1
nest g resource modules/usuarios --no-spec    # Iteración 1
nest g resource modules/equipos --no-spec     # Iteración 1
nest g resource modules/usos --no-spec        # Iteración 2
nest g resource modules/incidencias --no-spec # Iteración 3
nest g resource modules/reportes --no-spec    # Iteración 4
nest g resource modules/notificaciones --no-spec # Iteración 5

# 5. Variables de entorno (.env)
# DATABASE_URL, JWT_SECRET, JWT_EXPIRATION=8h, PORT=3000
# FIREBASE_SERVICE_ACCOUNT (base64, para push en Iteración 5)
# STORAGE_DRIVER=local|s3|cloudinary (fotos, Iteración 5)

# 6. Levantar
npm run start:dev        # http://localhost:3000/api/docs (Swagger)
```

---

## 6. Mapeo iteraciones (backlog ↔ backend)

| Iteración | Backend incluye |
|---|---|
| **1** (acceso + equipos + QR) | `auth`, `usuarios`, `equipos` con generación de QR; seed con los 3 usuarios de prueba; login entrega JWT con `role` |
| **2** (uso del alumno) | `usos`: iniciar con `qrToken`, finalizar, consultar mis registros; reglas de uso único activo |
| **3** (incidencias) | `incidencias`: crear con foto, listar por rol, máquina de estados, tomar incidencia, registrar solución |
| **4** (supervisión) | `reportes`: estadísticas (usos por equipo, incidencias por estado/técnico) y exportación xlsx/pdf; historiales |
| **5** (mejoras) | `notificaciones` FCM, fotos en S3/Cloudinary, QR por soporte en sitio |

---

## 7. Pruebas (DoD de XP)

- **Unitarias (Jest):** servicios de `auth` (login ok/invalido/inactivo), `incidencias` (transiciones válidas e inválidas, tomar en paralelo), `usos` (uso duplicado).
- **E2E (supertest):** flujo login → crear equipo → generar QR → alumno escanea (usa `qrToken`) → inicia uso → reporta incidencia → soporte toma → resuelve → admin consulta estadísticas.
- **Contrato:** validar con Swagger que las respuestas calzan con `AuthResponseModel` del cliente.

---

## 8. Despliegue

| Entorno | Opción |
|---|---|
| Desarrollo | Docker Compose (Postgres local) o Neon/Supabase free |
| Demo/producción | Render / Railway (free tier) + Neon (Postgres free) |
| Producción real | VPS (DigitalOcean/Hetzner) con Docker + Caddy/Nginx, o contenedor en la infraestructura de la institución |

CI: GitHub Actions — en cada PR correr `npm run test` y `npx prisma migrate deploy` antes del merge (exigido por el DoD).

---

## 9. Interfaz con el cliente Flutter

Al terminar cada iteración, actualizar en `scei_qr`:

1. `AppConfig.baseUrl` (via `--dart-define=API_URL=...`).
2. `MockAuthDataSource` → `HttpAuthDataSource` (cambio de inyección en `main()`, sin tocar UI ni Dominio).
3. Documentar cada endpoint en Swagger antes de consumirlo desde Flutter (el Swagger es la fuente de verdad del contrato).
