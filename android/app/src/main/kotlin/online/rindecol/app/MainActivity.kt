package online.rindecol.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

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

    // «Activar avisos» de la app (notification_settings.dart).
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rinde/ajustes").setMethodCallHandler { call, result ->
            if (call.method == "avisos") {
                startActivity(notificationSettings())
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    private fun notificationSettings() =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            // Android 7 no tiene esa pantalla: la ficha de la app.
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
        }
}
