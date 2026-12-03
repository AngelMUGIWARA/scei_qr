import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// HU-AL-09 y HU-ST-08: Firebase solo si está su configuración; sin ella la app
// compila y funciona sin notificaciones push.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Firma de release: los datos del keystore se leen de android/key.properties
// (no versionado). Ver android/key.properties.example.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val clavesFirmaRequeridas = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")

android {
    namespace = "mx.edu.utez.sceiqr"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "mx.edu.utez.sceiqr"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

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
            // Nunca se usa la llave de debug: si falta key.properties, la tarea
            // verificarFirmaRelease detiene cualquier build de release.
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

// Falla solo al ejecutar tareas de release (no al configurar, ni en debug/tests).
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

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
