package com.openturath.ai

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Uri
import android.webkit.WebSettings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val updater by lazy { AndroidUpdateInstaller(this) }

    override fun onResume() {
        super.onResume()
        updater.onResumeCheckPendingPermission()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        updater.onResult(requestCode, resultCode)
    }

    private val CHANNEL = "com.openturath.ai/native_launcher"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.openturath.ai/updater").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "install" -> result.success(updater.install(requireNotNull(call.argument<String>("path")),
                        requireNotNull(call.argument<Number>("build")).toLong()))
                    "status" -> result.success(updater.status())
                    "isMetered" -> result.success(
                        (getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager).isActiveNetworkMetered)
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isNotebookAppInstalled" -> {
                    try {
                        packageManager.getPackageInfo("com.google.android.apps.labs.language.tailwind", 0)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "openInNotebookApp" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrEmpty()) {
                        result.error("INVALID_URL", "URL is null or empty", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                            setPackage("com.google.android.apps.labs.language.tailwind")
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        if (intent.resolveActivity(packageManager) != null) {
                            startActivity(intent)
                            result.success(true)
                        } else {
                            try {
                                packageManager.getPackageInfo("com.google.android.apps.labs.language.tailwind", 0)
                                startActivity(intent)
                                result.success(true)
                            } catch (e: Exception) {
                                result.success(false)
                            }
                        }
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "shareText" -> {
                    val text = call.argument<String>("text") ?: ""
                    val title = call.argument<String>("title") ?: "Bagikan"
                    try {
                        val sendIntent = Intent().apply {
                            action = Intent.ACTION_SEND
                            putExtra(Intent.EXTRA_TEXT, text)
                            type = "text/plain"
                        }
                        val shareIntent = Intent.createChooser(sendIntent, title).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(shareIntent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHARE_FAILED", e.message, null)
                    }
                }
                "shareImage" -> {
                    val path = call.argument<String>("path") ?: ""
                    val text = call.argument<String>("text") ?: ""
                    val title = call.argument<String>("title") ?: "Bagikan"
                    if (path.isEmpty()) {
                        result.error("INVALID_PATH", "Image path is empty", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val file = java.io.File(path)
                        val contentUri = androidx.core.content.FileProvider.getUriForFile(
                            this,
                            "${applicationContext.packageName}.fileprovider",
                            file
                        )
                        val sendIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "image/png"
                            putExtra(Intent.EXTRA_STREAM, contentUri)
                            if (text.isNotEmpty()) {
                                putExtra(Intent.EXTRA_TEXT, text)
                            }
                            clipData = android.content.ClipData.newRawUri(title, contentUri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        val shareIntent = Intent.createChooser(sendIntent, title).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(shareIntent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHARE_IMAGE_FAILED", e.message, null)
                    }
                }
                "getRuntimeUserAgent" -> {
                    try {
                        val raw = WebSettings.getDefaultUserAgent(this)
                        val cleaned = raw.replace(Regex(";\\s*wv\\b", RegexOption.IGNORE_CASE), "")
                        result.success(cleaned)
                    } catch (_: Exception) {
                        result.success("")
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
