package id.openturath.ngajitahawwulat

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val updater by lazy { AndroidUpdateInstaller(this) }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        updater.onResult(requestCode, resultCode)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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
                        (getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager).isActiveNetworkMetered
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

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "id.openturath.ngajitahawwulat/screen_security"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecure" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.setFlags(
                                WindowManager.LayoutParams.FLAG_SECURE,
                                WindowManager.LayoutParams.FLAG_SECURE
                            )
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
