package mx.edu.utez.sceiqr

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        crearCanalIncidencias()
    }

    /** HU-AL-09 y HU-ST-08: canal "incidencias" que usa el servidor al enviar. */
    private fun crearCanalIncidencias() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val canal = NotificationChannel(
            "incidencias",
            "Incidencias",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Reportes nuevos y cambios de estado de tus reportes"
        }
        getSystemService(NotificationManager::class.java).createNotificationChannel(canal)
    }
}
