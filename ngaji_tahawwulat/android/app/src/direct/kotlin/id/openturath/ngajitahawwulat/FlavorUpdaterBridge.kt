package id.openturath.ngajitahawwulat

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class FlavorUpdaterBridge(private val activity: Activity) {
    private val updater by lazy { AndroidUpdateInstaller(activity) }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        updater.onResult(requestCode, resultCode)
    }

    fun register(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "id.openturath.ngajitahawwulat/updater"
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "install" -> result.success(
                        updater.install(
                            requireNotNull(call.argument<String>("path")),
                            requireNotNull(call.argument<Number>("build")).toLong()
                        )
                    )
                    "status" -> result.success(updater.status())
                    "isMetered" -> result.success(
                        (activity.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager).isActiveNetworkMetered
                    )
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                val raw = e.message ?: ""
                val parts = raw.split(":", limit = 2)
                val code = if (parts.size == 2 && parts[0].startsWith("ERR_")) parts[0] else "UPDATE_INSTALL_FAILED"
                val detail = if (parts.size == 2 && parts[0].startsWith("ERR_")) parts[1] else "Paket pembaruan tidak dapat dipasang."
                result.error(code, detail, null)
            }
        }
    }
}
