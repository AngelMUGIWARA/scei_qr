# Manual de firma y empaquetado de SCEI QR (Android)

- **Proyecto:** Sistema móvil para el control de uso e incidencias de equipos de cómputo mediante códigos QR (`scei_qr`)
- **Equipo:** SCEI QR · UTEZ
- **Fecha:** 30 de noviembre de 2026
- **Actualizado:** 07/12/2026
- **Alcance:** cómo se construye, firma, valida e instala el APK de release de nuestra app, paso a paso y con la evidencia de lo que hicimos.

---

## 0. Resumen

| Elemento | Valor |
|---|---|
| Aplicación | SCEI QR |
| Identificador (`applicationId`) | `mx.edu.utez.sceiqr` |
| Versión | `1.0.0` (`versionCode` 1), definida en `pubspec.yaml` como `1.0.0+1` |
| Ambiente del release | `prod` (`--dart-define=AMBIENTE=prod`) |
| Firma | Keystore propio, alias `upload`, RSA de 2048 bits, esquema de firma APK v2 |
| Huella SHA-256 del certificado | `86:E0:AA:6A:98:DB:7F:C5:CD:5A:69:F6:5E:66:86:CD:7B:2C:13:F2:37:BC:92:09:1C:16:E7:D8:9A:B1:F4:A6` |
| Ofuscación del código Dart | Sí (`--obfuscate --split-debug-info`) |
| Entregable | APK universal firmado (`app-release.apk`) |
| Probado en | Teléfono Android físico (Android 16, API 36), instalado por USB |
| Producción | URL de producción definida (ver sección 10); APK final construido y validado el 07/12/2026 (secciones 7 y 8.4) |

Orden de lo que se hizo, cada paso como un issue con su rama, su PR y su revisión:

1. Ambientes `dev` y `prod` (paso previo).
2. `applicationId` real y versión inicial.
3. Firma de release con keystore propio.
4. Generación y validación del release, instalación y este manual.

---

## 1. Entorno usado

| Herramienta | Versión |
|---|---|
| Sistema operativo | Windows 11 |
| Flutter | 3.47.4 (canal stable) |
| Dart | 3.13.3 |
| Android SDK / build-tools | 36.0.0 |
| Java | JDK incluido con Android Studio (OpenJDK 25) |
| Gradle | 9.3.1 (lo descarga el wrapper del proyecto) |
| `minSdk` / `targetSdk` | 24 / 36 |
| Dispositivo de prueba | Teléfono físico Android 16 (API 36), conectado por USB con depuración activada |

Para ver la ruta de Java que usa Flutter se ejecuta `flutter doctor -v` y se busca la línea `Java binary at: ...`. En nuestra máquina es `C:\Program Files\Android\Android Studio1\jbr\bin\`. En esa misma carpeta está `keytool.exe`. Las herramientas `aapt` y `apksigner` están en `...\Android\sdk\build-tools\36.0.0\`.

**Archivos que deben estar en la computadora del custodio antes de compilar el release.** Ninguno se versiona:

| Archivo | Para qué sirve |
|---|---|
| Keystore (`upload-keystore.jks`) | Firma del release (sección 4). |
| `android/key.properties` | Datos del keystore para Gradle (sección 4.4). |
| `android/app/google-services.json` | Configuración de Firebase para las notificaciones push. Se descarga del proyecto de Firebase `sceiqr`, app Android `mx.edu.utez.sceiqr` (ver `README.md`). Está ignorado por Git (`android/.gitignore`). |

`android/app/build.gradle.kts` aplica el plugin `com.google.gms.google-services` solo si el archivo existe. Sin él, la app compila y funciona, pero **sin notificaciones push**, y el build no avisa. Por eso se comprueba antes de compilar:

```text
findstr "project_id package_name" android\app\google-services.json
```

Deben aparecer el proyecto `sceiqr` y el paquete `mx.edu.utez.sceiqr`. Si el comando dice que no encuentra el archivo, hay que descargarlo antes de generar el release.

**Memoria de Gradle.** El `android/gradle.properties` del proyecto trae `org.gradle.jvmargs=-Xmx8G ...`, el valor de la plantilla de Flutter (hasta 8 GB para el proceso de Gradle). En la laptop del custodio ese valor hizo que el daemon de Gradle se cayera, así que la memoria se limitó a 2 GB en el `gradle.properties` del usuario, sin editar el del proyecto (ver Anexo A).

---

## 2. Paso previo: ambientes (dev y prod)

La app se compila para un ambiente concreto con `--dart-define=AMBIENTE=dev|prod`. Cada ambiente define la URL del servidor, el nivel de logs y si se muestra el banner "DEV". Las reglas que importan para el empaquetado:

- En **debug**, si no se indica ambiente, se usa `dev` (servidor local, `http://localhost:3000/api/v1` con `adb reverse tcp:3000 tcp:3000`).
- En **release**, el ambiente es obligatorio. Sin él, la app no arranca y muestra cómo corregirlo:

```text
Falta el ambiente. Compila con --dart-define=AMBIENTE=prod (o AMBIENTE=dev).
Ejemplo: flutter build apk --release --dart-define=AMBIENTE=prod
```

- En `prod`, la URL debe ser `https`: la app rechaza `http`. En `dev`, `http` solo se acepta hacia `localhost`, `127.0.0.1` y `10.0.2.2`.
- El logger imprime mensajes informativos y de depuración en `dev`. En `prod` no los imprime, y los errores muestran solo su tipo, sin mensaje.

Evidencia del logger. En `dev`, `adb logcat -s flutter` muestra la línea de arranque:

```text
I flutter : [INFO] Ambiente: dev · API: http://localhost:3000/api/v1
```

En el release de `prod` solo aparece la línea del motor de Flutter (Impeller), que no es de nuestra app:

```text
I flutter : [IMPORTANT:flutter/shell/platform/android/android_context_vk_impeller.cc(62)] Using the Impeller rendering backend (Vulkan).
```

Por eso el APK que se entrega siempre se construye con `--dart-define=AMBIENTE=prod`.

---

## 3. Identidad de la app y versionado

### 3.1 `applicationId`

El `applicationId` identifica a la app en Android. Si se cambia después de distribuirla, Android la trata como otra app distinta. Por eso se fija antes de firmar. El proyecto traía el valor de plantilla `com.example.scei_qr`; lo cambiamos a **`mx.edu.utez.sceiqr`**.

En `android/app/build.gradle.kts` se cambiaron `namespace` y `applicationId`, y la clase `MainActivity.kt` se movió al paquete nuevo (`android/app/src/main/kotlin/mx/edu/utez/sceiqr/`), con su línea `package` actualizada. No quedó ninguna referencia a `com.example` en `android/`.

![build.gradle.kts con namespace y applicationId nuevos](img/05-build-gradle-appid.png)

*Figura 1. `namespace` (línea 8) y `applicationId` (línea 19) con `mx.edu.utez.sceiqr`.*

### 3.2 Versión

Flutter toma la versión de `pubspec.yaml`:

```yaml
version: 1.0.0+1
```

- `1.0.0` es el **nombre de versión** (`versionName`), el que ve el usuario. Sigue el formato `MAJOR.MINOR.PATCH`.
- `+1` es el **número de compilación** (`versionCode`), un entero interno que Android usa para saber qué versión es más nueva. **Debe aumentar en cada release que se entregue**.

En Gradle, `versionCode` y `versionName` salen de `flutter.versionCode` y `flutter.versionName`, de modo que `pubspec.yaml` es la única fuente. Ambos valores también se pueden sobrescribir al compilar con `--build-name` y `--build-number`.

Cuando se usa `--split-per-abi`, Flutter suma automáticamente `1000 × ABI_VERSION` al `versionCode` de cada APK por arquitectura (lo dice el propio comentario de nuestro `build.gradle.kts`).

![pubspec.yaml con version 1.0.0+1](img/06-pubspec-version.png)

*Figura 2. Línea `version: 1.0.0+1` en `pubspec.yaml`.*

### 3.3 Verificación en el APK

Con `aapt` (de `build-tools`) se lee el paquete y la versión que quedaron dentro del APK:

```text
aapt dump badging build\app\outputs\flutter-apk\app-debug.apk | findstr "package:"
package: name='mx.edu.utez.sceiqr' versionCode='1' versionName='1.0.0' ...
```

![Salida de aapt dump badging](img/07-aapt-badging.png)

*Figura 3. El APK declara el paquete `mx.edu.utez.sceiqr`, `versionCode` 1 y `versionName` 1.0.0.*

---

## 4. Keystore y firma

### 4.1 Qué es y por qué se necesita

Android solo instala APK **firmados**. La firma garantiza dos cosas: que el contenido no fue alterado y que quien publica una actualización es el mismo que publicó la versión anterior. La firma se hace con una llave privada guardada en un archivo **keystore**.

Hasta este punto, el proyecto firmaba el release con la **llave de debug** que Flutter genera automáticamente. Esa llave es genérica (con una contraseña conocida por todos) y se genera por computadora, así que no identifica a nuestro equipo y no sirve para entregar una app. Creamos un keystore propio.

### 4.2 Crear el keystore

Se hace una sola vez, **fuera del proyecto** (para que nunca entre al repositorio). Creamos la carpeta y ejecutamos `keytool` con la ruta completa, porque en Windows no está en el PATH:

```text
mkdir C:\Users\Milca\keys\scei-qr
"C:\Program Files\Android\Android Studio1\jbr\bin\keytool.exe" -genkey -v ^
  -keystore C:\Users\Milca\keys\scei-qr\upload-keystore.jks ^
  -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Qué significa cada parte:

| Parámetro | Significado |
|---|---|
| `-keystore ...upload-keystore.jks` | Archivo donde se guarda la llave. |
| `-storetype JKS` | Formato del archivo. |
| `-keyalg RSA -keysize 2048` | Algoritmo y tamaño de la llave. |
| `-validity 10000` | Validez de 10,000 días (hasta el 16 de abril de 2054). |
| `-alias upload` | Nombre de la llave dentro del keystore. |

`keytool` hace estas preguntas:

1. **Contraseña del almacén de claves.** La elegimos nosotros. No se muestra al escribirla. Se guarda en un gestor de contraseñas.
2. **Nombre, unidad, organización, ciudad, estado y país.** Son los datos del titular del certificado; quedan visibles en el APK. Usamos `CN=Milca Torres, OU=Desarrollo de Software, O=UTEZ, L=Emiliano Zapata, ST=Morelos, C=MX`.
3. **Confirmación.** Con el sistema en español hay que responder **`sí`** (o `s`). Si se escribe `yes`, `keytool` lo toma como "no" y vuelve a preguntar los datos.
4. **Contraseña de la llave.** Presionamos Enter para usar la misma del almacén y tener una sola contraseña que custodiar.

Al terminar aparece un aviso de que el formato JKS es propietario y se recomienda migrar a PKCS12. Es solo un aviso: Gradle lee JKS sin problema, y no ejecutamos el comando de migración que sugiere, porque sobrescribiría el mismo archivo.

![Carpeta con el keystore fuera del proyecto](img/09-keystore-carpeta.png)

*Figura 4. `upload-keystore.jks` en `C:\Users\Milca\keys\scei-qr`, fuera del repositorio.*

### 4.3 Comprobar el contenido del keystore

```text
"C:\Program Files\Android\Android Studio1\jbr\bin\keytool.exe" -list -v ^
  -keystore C:\Users\Milca\keys\scei-qr\upload-keystore.jks -J-Duser.language=en
```

Con el sistema en español y Java 25, `keytool -list -v` falla con `MissingFormatArgumentException` al imprimir el certificado (un error de la herramienta, no del keystore). La bandera `-J-Duser.language=en` hace que `keytool` use inglés y evita el fallo.

![Error de keytool en español](img/08a-keytool-error-idioma.png)

*Figura 5. El error `MissingFormatArgumentException` con `keytool` en español.*

![keytool -list -v en inglés](img/08-keytool-list.png)

*Figura 6. Con `-J-Duser.language=en` se ve el alias `upload`, el titular, la validez (29 nov 2026 a 16 abr 2054), RSA de 2048 bits y las huellas SHA-1 y SHA-256.*

### 4.4 Entregar las credenciales a Gradle sin ponerlas en el repo

Gradle lee los datos del keystore de un archivo local, `android/key.properties`, que **no se versiona**. En el repositorio solo va una plantilla sin secretos, `android/key.properties.example`:

```properties
storeFile=C:/Users/Milca/keys/scei-qr/upload-keystore.jks
storePassword=<contraseña>
keyAlias=upload
keyPassword=<contraseña>
```

La ruta en `storeFile` usa barras normales (`/`), incluso en Windows. Para comprobar que Git ignora el archivo:

```text
git check-ignore -v android/key.properties
android/.gitignore:12:key.properties    android/key.properties
```

![git check-ignore y git status](img/10-check-ignore.png)

*Figura 7. La regla de `android/.gitignore` (línea 12) ignora `key.properties`, y `git status` no lo lista.*

![Contenido de key.properties con contraseñas tapadas](img/11-key-properties.png)

*Figura 8. `key.properties` local, con las contraseñas ocultas. Se ven la ruta fuera del repo y el alias.*

### 4.5 Configuración de Gradle

En `android/app/build.gradle.kts` se hicieron tres cosas.

**a) Leer `key.properties` si existe:**

```kotlin
import java.io.FileInputStream
import java.util.Properties

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val clavesFirmaRequeridas = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
```

![Lectura de key.properties en build.gradle.kts](img/12a-gradle-lectura-key-properties.png)

*Figura 9. Lectura de `key.properties` al inicio de `build.gradle.kts`.*

**b) Definir la firma de release y usarla (sin recurrir nunca a la llave de debug):**

```kotlin
signingConfigs {
    if (keystorePropertiesFile.exists()) {
        create("release") {
            storeFile = keystoreProperties.getProperty("storeFile")?.let { rootProject.file(it) }
            storePassword = keystoreProperties.getProperty("storePassword")
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
        }
    }
}

buildTypes {
    release {
        signingConfig = signingConfigs.findByName("release")
    }
}
```

![signingConfigs y buildTypes.release](img/12b-gradle-signing-configs.png)

*Figura 10. `signingConfigs` y `buildTypes.release`.*

**c) Una tarea que detiene el release si falta algo.** `verificarFirmaRelease` comprueba que exista `key.properties`, que tenga las cuatro claves con valor y que el keystore exista en la ruta indicada. Se ejecuta antes de cualquier build de release y **solo** de release: compilar en debug o correr las pruebas funciona sin el archivo.

```kotlin
val verificarFirmaRelease = tasks.register("verificarFirmaRelease") {
    val archivo = keystorePropertiesFile
    val existe = archivo.exists()
    val faltantes = clavesFirmaRequeridas.filter { keystoreProperties.getProperty(it).isNullOrBlank() }
    val storeFile = keystoreProperties.getProperty("storeFile")?.let { rootProject.file(it) }
    doLast {
        val ayuda = "Copia android/key.properties.example a android/key.properties y " +
            "completa storeFile, storePassword, keyAlias y keyPassword con los datos de tu keystore."
        if (!existe) {
            throw GradleException("No se encontró ${archivo.path}. Es obligatorio para firmar el release.\n$ayuda")
        }
        if (faltantes.isNotEmpty()) {
            throw GradleException("Faltan claves en ${archivo.path}: ${faltantes.joinToString()}.\n$ayuda")
        }
        if (storeFile == null || !storeFile.exists()) {
            throw GradleException("No se encontró el keystore indicado en storeFile: ${storeFile?.path}.\n$ayuda")
        }
    }
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(verificarFirmaRelease)
}
```

![Tarea verificarFirmaRelease](img/12c-gradle-verificar-firma.png)

*Figura 11. Tarea `verificarFirmaRelease` y su enlace con `preReleaseBuild`.*

Con esta decisión, **quien no tiene el keystore no puede generar un release firmado**, pero sí puede compilar y ejecutar en debug. Si se intenta un release sin `key.properties`, el build falla con un mensaje que dice qué hacer (después de compilar el código Dart, por eso tarda alrededor de 1 minuto 44 segundos en fallar):

```text
Execution failed for task ':app:verificarFirmaRelease'.
> No se encontró ...\android\key.properties. Es obligatorio para firmar el release.
  Copia android/key.properties.example a android/key.properties y completa storeFile,
  storePassword, keyAlias y keyPassword con los datos de tu keystore.
```

### 4.6 Verificar que el APK quedó firmado con nuestra llave

`apksigner` necesita Java en el PATH, así que se indica para esa terminal:

```text
set JAVA_HOME=C:\Program Files\Android\Android Studio1\jbr
set PATH=%JAVA_HOME%\bin;%PATH%
C:\Users\Milca\AppData\Local\Android\sdk\build-tools\36.0.0\apksigner.bat verify --verbose --print-certs build\app\outputs\flutter-apk\app-release.apk
```

Resultado:

```text
Verified using v2 scheme (APK Signature Scheme v2): true
Number of signers: 1
Signer #1 certificate DN: CN=Milca Torres, OU=Desarrollo de Software, O=UTEZ, L=Emiliano Zapata, ST=Morelos, C=MX
Signer #1 certificate SHA-256 digest: 86e0aa6a98db7fc5cd5a69f65e6686cd7b2c13f237bc92091c16e7d89ab1f4a6
```

La huella SHA-256 es **idéntica** a la del keystore (`keytool`, Figura 6), comparada byte por byte: el APK está firmado con nuestra llave y no con la de debug. El esquema v2 basta para instalar en Android 7 en adelante, y nuestro `minSdk` es 24. Los avisos `WARNING: restricted method` de la salida vienen de Java 25 al ejecutar `apksigner` y no afectan el resultado.

![Salida de apksigner verify](img/14-apksigner-verify.png)

*Figura 12. `apksigner verify` sobre el APK de release.*

---

## 5. Custodia de credenciales

| Elemento | Dónde está | Reglas |
|---|---|---|
| `upload-keystore.jks` (la llave privada) | Carpeta privada `C:\Users\Milca\keys\scei-qr\`, fuera del repositorio | Nunca va al repo, a un chat ni a una herramienta de IA. Solo la custodia quien genera los releases. Respaldo en un lugar privado y distinto, confirmado el 07/12/2026. |
| Contraseña del keystore y de la llave | Gestor de contraseñas del custodio | Es la misma para el almacén y la llave. No se escribe en archivos del repo ni en mensajes. |
| `android/key.properties` | Solo en la computadora del custodio | Ignorado por Git (`android/.gitignore`). Contiene las contraseñas en texto plano, por eso nunca se comparte ni se sube. |
| `android/key.properties.example` | En el repositorio | Plantilla con valores de ejemplo, sin secretos. |
| `android/app/google-services.json` | Solo en la computadora del custodio (y de quien quiera probar las notificaciones en debug) | Viene de Firebase (proyecto `sceiqr`, app `mx.edu.utez.sceiqr`). Ignorado por Git (`android/.gitignore`). Debe estar antes de compilar el release; sin él, la app compila pero no recibe notificaciones push. Sus identificadores quedan dentro del APK (sección 8.3). |
| `build/symbols` | Carpeta de build del custodio | Se necesita para decodificar errores de una app ofuscada. No se sube al repo (`build/` está ignorado). Se conserva una copia por cada versión entregada. |
| APK entregado y su hash SHA-256 | Carpeta de entrega y este manual | El hash permite comprobar que el archivo no cambió. |

Reglas del equipo:

- **Solo el custodio genera el APK final.** El resto compila y prueba en debug.
- El keystore y `key.properties` nunca pasan por el chat, por GitHub ni por asistentes de código. Las contraseñas solo se escribieron en la terminal de `keytool` y en el `key.properties` local, y a la herramienta de IA se le indicó expresamente que no leyera `key.properties`.
- **Si se pierde el keystore o su contraseña**, no se puede firmar una versión nueva con la misma identidad. Habría que crear otro keystore, y los usuarios tendrían que desinstalar la app e instalar la nueva, porque Android no permite reemplazar una app por otra firmada con una llave distinta. Si algún día se publicara en Google Play con Play App Signing, la llave que se pierde sería la de subida y se recupera con Google. No aplica a esta entrega.
- **Si la contraseña se filtra**, se genera un keystore nuevo con otra contraseña y se vuelve a firmar.

Comprobación de que no hay credenciales en el repositorio:

```text
git ls-files | findstr /i /c:".jks" /c:".keystore" /c:"key.properties" /c:".env"
android/key.properties.example

git log --all --oneline -- "*.jks" "*key.properties"
(sin resultados)
```

El único archivo parecido que está versionado es la plantilla, y el historial nunca contuvo un `.jks` ni un `key.properties`. Antes del commit que agregó la firma, `git status` mostraba en staging solo `build.gradle.kts` y la plantilla:

![git status antes del commit de la firma](img/13-git-status.png)

*Figura 8b. En staging solo están `android/app/build.gradle.kts` y `android/key.properties.example`; `key.properties` y el keystore no aparecen.*

---

## 6. APK vs AAB

| Formato | Qué es | Se instala directamente | Uso |
|---|---|---|---|
| **APK** | Paquete instalable de Android. | Sí | Instalar por USB, compartir el archivo, entregar la app. |
| **AAB** (Android App Bundle) | Formato de publicación para Google Play. | No | Subirlo a Play, que genera APK optimizados para cada dispositivo. |

Un APK puede ser **universal** (incluye el código nativo de todas las arquitecturas, funciona en cualquier teléfono) o estar **separado por arquitectura** (`--split-per-abi`, uno por cada tipo de procesador, más ligero pero válido solo para ese tipo).

Construimos las tres variantes con las mismas banderas (ofuscado, `AMBIENTE=prod`) y comparamos:

| Archivo | Bytes | Tamaño (Flutter) |
|---|---|---|
| APK universal sin ofuscar | 69,537,480 | 66.3 MB |
| **APK universal ofuscado (entregable del 30/11)** | 66,358,984 | 63.3 MB |
| APK `armeabi-v7a` | 20,071,822 | 19.1 MB |
| APK `arm64-v8a` | 24,546,078 | 23.4 MB |
| APK `x86_64` | 27,020,060 | 25.8 MB |
| AAB | 58,320,151 | 55.6 MB |

*Los tamaños son los reportados por Flutter y por `dir` el 30 de noviembre de 2026; las "MB" de Flutter son MiB.*

El APK final del 07/12/2026 (71,807,623 bytes) está en la sección 7.

Observaciones:

- La **ofuscación** reduce el APK universal unos 3 MB (aproximadamente 4.6 %).
- El APK por arquitectura es mucho más ligero (alrededor de 23 MB para `arm64-v8a`), porque incluye una sola arquitectura. Es lo que recibiría un usuario de Play Store con un AAB.
- El AAB se generó solo para comparar, porque la app **no se publica en Google Play**.

**Decisión:** entregamos el **APK universal**, porque se instala en cualquier teléfono con un archivo y es el que se pide para esta entrega. Si en el futuro se publicara en Google Play, se subiría el AAB.

---

## 7. Generar el release

Desde la raíz del proyecto (cada comando, de uno en uno):

```text
flutter build apk --release --obfuscate --split-debug-info=build/symbols --dart-define=AMBIENTE=prod
```

| Bandera | Para qué sirve |
|---|---|
| `--release` | Compila optimizado, sin herramientas de depuración. |
| `--obfuscate` | Cambia los nombres de clases y funciones de Dart por nombres sin significado. |
| `--split-debug-info=build/symbols` | Saca la información de depuración del binario y la guarda aparte (se necesita para leer errores de una app ofuscada). |
| `--dart-define=AMBIENTE=prod` | Selecciona el ambiente de producción. |

Resultado: `build\app\outputs\flutter-apk\app-release.apk`. Se copia a una carpeta de entrega y se calcula su hash:

```text
mkdir build\entrega
copy build\app\outputs\flutter-apk\app-release.apk build\entrega\app-release.apk
certutil -hashfile build\entrega\app-release.apk SHA256
```

Las variantes de la comparación:

```text
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols --dart-define=AMBIENTE=prod
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols --dart-define=AMBIENTE=prod
```

El primer build de release tardó unos 6 minutos (compilación inicial de Gradle). Los siguientes tardaron entre 2 y 4 minutos.

**R8 y reducción de recursos.** En release, el plugin de Gradle de Flutter activa por defecto `isMinifyEnabled` (R8) e `isShrinkResources`, con las reglas estándar de Android (`proguard-android-optimize.txt`) y las de Flutter (`flutter_proguard_rules.pro`). Nuestro `android/app/build.gradle.kts` no los cambia y no agrega reglas propias: el proyecto no tiene `proguard-rules.pro`. R8 reduce y ofusca el código Java/Kotlin del APK; `--obfuscate` hace lo mismo con el código Dart.

**Build del APK final (07/12/2026).** Se ejecutó el comando de arriba, con la memoria de Gradle limitada a 2 GB (sección 1):

| Dato | Valor |
|---|---|
| Duración | 499.8 s (unos 8 min 20 s) |
| Archivo | `build\entrega\app-release.apk` |
| Tamaño | 71,807,623 bytes (68.5 MB según Flutter) |
| SHA-256 | `7e1319516a7e149344c3c7a33750b9599ed4de5478b616eddb11f1d56a7c9a31` |

En la medición del 30 de noviembre (sección 6), el APK universal ofuscado pesaba 66,358,984 bytes (63.3 MB).

Mensajes que aparecen y no son errores:

- `WARNING: A restricted method in java.lang.System has been called`: aviso de Java 25 al ejecutar Gradle y `apksigner`. No afecta el resultado.
- `Warning: The generated ELF library contains unobfuscated DWARF debugging information`: aviso informativo de las versiones recientes de Flutter con `--obfuscate --split-debug-info`. En la comprobación de la sección 8 los nombres de nuestras clases no aparecen en el binario ofuscado.

---

## 8. Validación: que el release no exponga nada

Se revisó el APK con estos controles (los comandos se ejecutaron en `cmd`, sobre `build\entrega\app-release.apk`; `%AAPT%` es la ruta a `aapt.exe`). Las salidas de esta sección y de 8.1 son de la validación del **30 de noviembre de 2026**, sobre el APK de entonces. La validación del **APK final (07/12/2026)** repitió los mismos controles y está en la sección 8.4.

| # | Qué se revisa | Resultado |
|---|---|---|
| 1 | Firma con nuestro keystore | Correcto: 1 firmante, SHA-256 igual al del keystore |
| 2 | La app no es depurable | Correcto: no aparece `application-debuggable` |
| 3 | El manifest no habilita tráfico sin cifrar | Correcto: no aparece `usesCleartextTraffic` |
| 4 | El APK no contiene keystore ni `.env` | Correcto: sin coincidencias |
| 5 | El APK no contiene credenciales | Correcto: sin coincidencias |
| 6 | El código está ofuscado | Correcto |
| 7 | La app instalada no se puede inspeccionar | Correcto: `run-as` falla |
| 8 | Los respaldos de Android están desactivados | **Hallazgo corregido** (ver 8.1) |
| 9 | El repo no contiene credenciales | Correcto (sección 5) |
| 10 | Sin logs informativos de la app en producción | Correcto (sección 2) |

**Manifest y depuración.** `application-debuggable` no aparece en el APK:

```text
%AAPT% dump badging build\entrega\app-release.apk | findstr "package: application-debuggable"
package: name='mx.edu.utez.sceiqr' versionCode='1' versionName='1.0.0' ...
```

**Contenido del APK.** Listado del contenido, sin coincidencias para archivos sensibles:

```text
tar -tf build\entrega\app-release.apk | findstr /i /c:".jks" /c:".keystore" /c:".env" /c:"key.properties" /c:".pem" /c:".p12"
(sin resultados)
```

Búsqueda de cadenas sensibles dentro de los archivos del APK extraído:

```text
mkdir build\apk-inspect
tar -xf build\entrega\app-release.apk -C build\apk-inspect
findstr /s /m /i /c:"Password123" /c:"JWT_SECRET" /c:"BEGIN PRIVATE" /c:"storePassword" build\apk-inspect\*.*
(sin resultados)
```

**Ofuscación.** Se busca el nombre de una clase propia (`LoggerSeguro`) en las librerías nativas. En el APK sin ofuscar aparece; en el APK final no:

```text
findstr /s /m /c:"LoggerSeguro" build\apk-inspect2\lib\*.so      (APK sin ofuscar)
build\apk-inspect2\lib\arm64-v8a\libapp.so
build\apk-inspect2\lib\armeabi-v7a\libapp.so
build\apk-inspect2\lib\x86_64\libapp.so

findstr /s /m /c:"LoggerSeguro" build\apk-inspect\lib\*.so       (APK final)
(sin resultados)
```

**Aplicación instalada.** En el teléfono, `run-as` no puede entrar a los datos de la app, y los `flags` no incluyen `DEBUGGABLE`:

```text
adb shell run-as mx.edu.utez.sceiqr
run-as: package not debuggable: mx.edu.utez.sceiqr
```

### 8.1 Hallazgo: respaldos de Android activados

Al instalar la primera versión, `dumpsys package` mostró el flag `ALLOW_BACKUP`: el manifest no declaraba `android:allowBackup`, y Android lo toma como activo por defecto. Como la app guarda un token de sesión en el dispositivo, se desactivó agregando un atributo al elemento `<application>`:

```xml
android:allowBackup="false"
```

Verificación después de reconstruir e instalar:

```text
%AAPT% dump xmltree build\entrega\app-release.apk AndroidManifest.xml | findstr /i "allowBackup"
      A: android:allowBackup(0x01010280)=(type 0x12)0x0

adb shell dumpsys package mx.edu.utez.sceiqr | findstr /i "flags"
    flags=[ HAS_CODE ALLOW_CLEAR_USER_DATA ]
```

`0x0` es "falso", y el flag `ALLOW_BACKUP` ya no aparece.

### 8.2 Tráfico sin cifrar

La app declara un archivo de configuración de red (`android:networkSecurityConfig`) con tres copias según el tipo de compilación:

| Compilación | Configuración |
|---|---|
| `main` (la que usa el **release**) | `<base-config cleartextTrafficPermitted="false" />`: bloquea todo `http`, sin excepciones. |
| `debug` | Permite `http` solo para `10.0.2.2`, `localhost` y `127.0.0.1` (el servidor local de desarrollo). Existe también una copia para `profile`. El release no usa ninguna de las dos. |

Es decir, el release rechaza cualquier conexión sin cifrar, y esto se suma a la validación del código, que en `prod` también rechaza URLs `http`. Es una defensa en dos capas.

### 8.3 Hallazgos aceptados

- **La URL de dev está dentro del binario.** Una búsqueda de `localhost:3000` y `10.0.2.2` encuentra coincidencias en `libapp.so` (las tres arquitecturas del APK universal); en el APK final del 07/12/2026 siguen apareciendo. Son la configuración de `dev` y la lista de hosts permitidos para `http`, compilados aunque el ambiente en uso sea `prod`. No son secretos (son direcciones locales), así que se acepta. Una mejora posible sería excluirlos del binario de producción.
- **La configuración de Firebase está dentro de la app.** El plugin `google-services` convierte `google-services.json` en recursos de Android, así que el APK final contiene los identificadores públicos del proyecto y de la app de Firebase (`project_id`, `google_app_id`, `gcm_defaultSenderId`, `google_api_key` y `google_storage_bucket`, en `resources.arsc`). Es lo normal en cualquier app que usa Firebase: no son secretos ni dan acceso de administrador, y no es una cuenta de servicio ni una llave privada. Se acepta.
- **Aviso de DWARF.** Informativo (sección 7). No requiere acción.

### 8.4 Validación del APK final (07/12/2026)

Se repitieron los controles sobre el APK final, `build\entrega\app-release.apk` (71,807,623 bytes), con SHA-256 `7e1319516a7e149344c3c7a33750b9599ed4de5478b616eddb11f1d56a7c9a31`. **Resultado: todos los controles son correctos.**

| Control | Resultado en el APK final |
|---|---|
| Firma (`apksigner verify --verbose --print-certs`) | Esquema v2 verificado; v1, v3, v3.1 y v4 en `false` (suficiente con `minSdk` 24). 1 firmante, `CN=Milca Torres, OU=Desarrollo de Software, O=UTEZ, L=Emiliano Zapata, ST=Morelos, C=MX`, RSA de 2048 bits. SHA-256 del certificado `86e0aa6a98db7fc5cd5a69f65e6686cd7b2c13f237bc92091c16e7d89ab1f4a6`, idéntica a la del keystore (sección 4.6). |
| Paquete y versión (`aapt dump badging`) | `mx.edu.utez.sceiqr`, `versionCode` 1, `versionName` 1.0.0. No aparece `application-debuggable`. |
| Archivos sensibles en el APK | Sin `.jks`, `.keystore`, `.env`, `key.properties`, `.pem` ni `.p12`. |
| Cadenas sensibles en los archivos extraídos | Sin `Password123`, `JWT_SECRET`, `BEGIN PRIVATE` ni `storePassword`. |
| Ofuscación | `LoggerSeguro` no aparece en las `.so`. |
| Manifest | `allowBackup` = `0x0`; no aparece `usesCleartextTraffic`. |
| App instalada (`adb uninstall` + `adb install`: `Success`) | `flags=[ HAS_CODE ALLOW_CLEAR_USER_DATA ]`, sin `DEBUGGABLE` ni `ALLOW_BACKUP`. `run-as` responde `package not debuggable`. Permisos concedidos: `POST_NOTIFICATIONS` y `CAMERA`. |
| Prueba funcional contra producción | Con el teléfono sin túnel (`adb reverse --remove-all` previo) y datos de prueba: inicio de sesión de alumno y de soporte, un flujo de alumno, uno de soporte y la llegada de una notificación push. Todo funcionó. |

---

## 9. Instalar el APK en un teléfono físico

Con el teléfono conectado por USB y la depuración activada:

```text
adb uninstall mx.edu.utez.sceiqr
adb install build\entrega\app-release.apk
```

Primero se desinstala la versión anterior. Antes de firmar con nuestro keystore, el teléfono tenía la app instalada con la llave de debug, y Android no permite reemplazar una app por otra firmada con una llave diferente.

```text
Performing Streamed Install
Success
```

Comprobación de lo instalado:

```text
adb shell dumpsys package mx.edu.utez.sceiqr | findstr /i "versionName versionCode flags"
    versionCode=1 minSdk=24 targetSdk=36
    versionName=1.0.0
    flags=[ HAS_CODE ALLOW_CLEAR_USER_DATA ]
```

También se puede copiar el APK al teléfono e instalarlo desde el administrador de archivos, habilitando antes "instalar apps de orígenes desconocidos" para esa aplicación. Android o Google Play Protect pueden advertir que la app no está verificada, porque está firmada con un certificado propio y no viene de Google Play.

La app abre sin el banner "DEV". En la primera apertura después de una instalación limpia, Android 13 o superior pide el permiso de notificaciones: hay que tocar **"Permitir"**, o la app no mostrará las notificaciones push. Con el APK final, el inicio de sesión funciona contra el servidor de producción (sección 8.4).

<img src="img/20-app-instalada-login.png" alt="App instalada: pantalla de inicio de sesión" width="240">

*Figura 13. SCEI QR instalada y abierta (release, `prod`), sin banner DEV. La conexión con el servidor de producción se comprueba en la sección 8.4.*

<img src="img/21-info-aplicacion.png" alt="Información de la aplicación en Ajustes" width="240">

*Figura 14. Información de la aplicación en Ajustes: versión 1.0.0.*

---

## 10. Estado y pendientes

| Pendiente | Detalle                                                                                                                                                                                                   |
|---|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **URL de producción** | Definida: `https://scei-qr.duckdns.org/api/v1` (EC2 + Caddy + DuckDNS, certificado Let's Encrypt). El APK se construye con `--dart-define=AMBIENTE=prod` y el inicio de sesión conecta al servidor real.  |
| **APK final** | Hecho: construido y validado el 07/12/2026 con la URL de producción (secciones 7 y 8.4).                                                                                                                  |
| **Hash del APK** | Definitivo: `7e1319516a7e149344c3c7a33750b9599ed4de5478b616eddb11f1d56a7c9a31` (`build\entrega\app-release.apk`, 71,807,623 bytes). Si se vuelve a compilar, el hash cambia y hay que registrar el nuevo. |
| **Nombre visible e icono** | El nombre de la app se cambió de `scei_qr` a "SCEI QR". El icono sigue siendo el predeterminado de Flutter; un icono propio queda como mejora futura.                                                     |
| **Custodia** | Hecho: respaldo del keystore confirmado el 07/12/2026 (sección 5). |
| **Dev dentro del binario** | Opcional: excluir la configuración de `dev` del binario de producción.                                                                                                                                    |

---

## Anexo A. Problemas frecuentes

| Síntoma | Causa y solución |
|---|---|
| `"keytool" no se reconoce como un comando` | `keytool` no está en el PATH. Usar la ruta completa del JDK de Android Studio (`flutter doctor -v`, línea `Java binary at`). |
| `keytool` repite las preguntas al confirmar | En español hay que escribir `sí` (o `s`), no `yes`. |
| `MissingFormatArgumentException` al hacer `keytool -list -v` | Falla de `keytool` en español con Java 25. Agregar `-J-Duser.language=en`. |
| Aviso "el almacén JKS utiliza un formato propietario" | Solo es un aviso. No ejecutar el comando de migración. |
| `apksigner` dice que no encuentra Java | Definir `JAVA_HOME` y agregar `%JAVA_HOME%\bin` al `PATH` en esa terminal. |
| El release falla con "No se encontró ...key.properties" | Es intencional. Copiar `key.properties.example` a `key.properties` y completarlo. |
| La instalación falla porque la firma no coincide | Desinstalar la versión anterior: `adb uninstall mx.edu.utez.sceiqr`. |
| `git status` muestra archivos de `linux/`, `macos/` o `windows/` modificados | Son archivos generados cuyos finales de línea cambian. Se restauran con `git restore linux/flutter macos/Flutter windows/flutter`. No se agregan al commit. |
| `git status` muestra `android/build/` sin rastrear | Es salida de compilación. No se agrega al commit. |
| `Gradle build daemon disappeared unexpectedly` | Gradle se quedó sin memoria: el proyecto pide hasta 8 GB (`-Xmx8G`, valor de plantilla). Sin editar el archivo del proyecto, limitar la memoria en `%USERPROFILE%\.gradle\gradle.properties` (en PowerShell, `$env:USERPROFILE\.gradle\gradle.properties`) con la línea `org.gradle.jvmargs=-Xmx2G -XX:MaxMetaspaceSize=1G`. Después, dentro de `android`, ejecutar `.\gradlew --stop`, cerrar programas pesados y volver a compilar. |
| La app no recibe notificaciones push | Falta `android/app/google-services.json` al compilar (la app compila igual, sin avisar). Comprobar con `findstr "project_id package_name" android\app\google-services.json` y recompilar. En Android 13 o superior, revisar también que se haya permitido el permiso de notificaciones. |
| Release con `AMBIENTE=dev` | No es el flujo soportado: el release de `dev` no puede conectarse a un servidor `http`, porque la configuración de red de release lo bloquea. |

## Anexo B. Referencia rápida (flujo completo)

```text
1. Cambios en una rama:       issue -> rama -> commit -> PR -> revisión -> merge
2. Keystore (una sola vez):   keytool -genkey ... (fuera del repo)
3. android/key.properties:    copiar de key.properties.example y completar
   google-services.json:      findstr "project_id package_name" android\app\google-services.json
4. Release:                   flutter build apk --release --obfuscate --split-debug-info=build/symbols --dart-define=AMBIENTE=prod
5. Firma:                     apksigner verify --verbose --print-certs app-release.apk
6. Hash:                      certutil -hashfile app-release.apk SHA256
7. Validación:                sección 8
8. Instalación:               adb uninstall ... / adb install app-release.apk
```

## Referencias

- Flutter: [Obfuscate Dart code](https://docs.flutter.dev/deployment/obfuscate)
- Flutter: [Build and release an Android app](https://docs.flutter.dev/deployment/android)
- [Aviso "unobfuscated DWARF debugging information" en Flutter 3.44 y posteriores](https://startdebugging.net/2026/11/fix-unobfuscated-dwarf-debugging-information-warning-in-flutter-android-builds/)
