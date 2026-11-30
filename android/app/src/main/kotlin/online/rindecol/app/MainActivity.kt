package online.rindecol.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Desde Android 8 un aviso sin canal no se muestra: «avisos» es el que usan los push de Rinde
        // (default_notification_channel_id en el manifiesto). Crearlo de nuevo no cambia nada.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel("avisos", "Avisos de Rinde", NotificationManager.IMPORTANCE_HIGH),
            )
        }
    }
}
