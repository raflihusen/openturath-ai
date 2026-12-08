package id.openturath.ngajitahawwulat

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Play Store flavor: tanpa API penginstal APK dan tanpa izin REQUEST_INSTALL_PACKAGES. */
class FlavorUpdaterBridge(private val activity: Activity) {
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        // Tidak ada proses instalasi APK mandiri pada build Play Store.
    }

    fun register(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "id.openturath.ngajitahawwulat/updater"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "install" -> result.error(
                    "ERR_UNSUPPORTED_CHANNEL",
                    "Pembaruan aplikasi dikelola melalui Google Play Store.",
                    null
                )
                "status" -> result.success("idle")
                "isMetered" -> result.success(
                    (activity.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager).isActiveNetworkMetered
                )
                else -> result.notImplemented()
            }
        }
    }
}
