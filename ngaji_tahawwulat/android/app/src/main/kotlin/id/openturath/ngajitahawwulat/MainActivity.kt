package id.openturath.ngajitahawwulat

import android.content.Intent
import android.os.Debug
import android.view.WindowManager
import java.io.File
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val updaterBridge by lazy { FlavorUpdaterBridge(this) }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        updaterBridge.onActivityResult(requestCode, resultCode, data)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        updaterBridge.register(flutterEngine)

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
                "checkRuntimeIntegrity" -> {
                    val debuggerAttached = Debug.isDebuggerConnected() || Debug.waitingForDebugger()
                    var tracerActive = false
                    try {
                        val statusText = File("/proc/self/status").readText()
                        val tracerLine = statusText.lines().firstOrNull { it.startsWith("TracerPid:") }
                        val pid = tracerLine?.substringAfter(":")?.trim()?.toIntOrNull() ?: 0
                        tracerActive = pid != 0
                    } catch (_: Exception) {}
                    result.success(!(debuggerAttached || tracerActive))
                }
                else -> result.notImplemented()
            }
        }
    }
}
