package com.openturath.ai

import android.app.Activity
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import java.io.File
import java.io.FileInputStream

/** Installs only a newer, same-package APK signed by the existing publisher via PackageInstaller.Session. */
class AndroidUpdateInstaller(private val activity: Activity) {
    companion object {
        const val INSTALL = 8092
        const val PERMISSION = 8093
        private const val ACTION_INSTALL_RESULT = "com.openturath.ai.INSTALL_RESULT"
    }

    private val prefs get() = activity.getSharedPreferences("openturath_updater", 0)

    @Suppress("DEPRECATION")
    private fun validate(path: String, expected: Long): File {
        val file = File(path).canonicalFile
        if (!file.path.startsWith(File(activity.filesDir, "updates").canonicalPath + File.separator) ||
            !file.isFile || file.extension != "apk") {
            throw IllegalArgumentException("ERR_FILE_INVALID:Berkas APK tidak ditemukan atau jalur tidak sah.")
        }
        val pm = activity.packageManager
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val candidate = pm.getPackageArchiveInfo(file.path, flags)
            ?: throw IllegalStateException("ERR_FILE_INVALID:Berkas APK tidak dapat dibaca oleh sistem Android.")
        val current = pm.getPackageInfo(activity.packageName, flags)
        if (candidate.packageName != activity.packageName) {
            throw SecurityException("ERR_PACKAGE_MISMATCH:Identitas paket APK berbeda.")
        }
        val candidateVersion = if (Build.VERSION.SDK_INT >= 28) candidate.longVersionCode else candidate.versionCode.toLong()
        val currentVersion = if (Build.VERSION.SDK_INT >= 28) current.longVersionCode else current.versionCode.toLong()
        if (candidateVersion != expected || candidateVersion <= currentVersion) {
            throw IllegalStateException("ERR_VERSION_MISMATCH:Versi APK ($candidateVersion) tidak lebih baru dari terpasang ($currentVersion) atau tidak sesuai manifes ($expected).")
        }
        val currentSigners = if (Build.VERSION.SDK_INT >= 28) current.signingInfo?.apkContentsSigners else current.signatures
        val candidateSigners = if (Build.VERSION.SDK_INT >= 28) {
            val info = candidate.signingInfo
            if (info?.hasMultipleSigners() == true) info.apkContentsSigners else info?.signingCertificateHistory
        } else candidate.signatures
        if (currentSigners.isNullOrEmpty() || candidateSigners.isNullOrEmpty() ||
            !currentSigners.all { candidateSigners.contains(it) }) {
            throw SecurityException("ERR_SIGNATURE_MISMATCH:Tanda tangan APK pembaruan tidak cocok dengan aplikasi terpasang.")
        }
        return file
    }

    fun install(path: String, expected: Long): String {
        val file = validate(path, expected)
        prefs.edit()
            .putString("path", file.path)
            .putLong("build", expected)
            .putString("status", "waiting")
            .putBoolean("pending_permission", false)
            .commit()

        if (Build.VERSION.SDK_INT >= 26 && !activity.packageManager.canRequestPackageInstalls()) {
            prefs.edit().putBoolean("pending_permission", true).apply()
            activity.startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${activity.packageName}"),
                ),
            )
            return "permission_required"
        }

        val packageInstaller = activity.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(activity.packageName)
            setSize(file.length())
            if (Build.VERSION.SDK_INT >= 31) {
                setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            }
        }
        val sessionId = packageInstaller.createSession(params)
        Thread {
            try {
                packageInstaller.openSession(sessionId).use { session ->
                    FileInputStream(file).use { input ->
                        session.openWrite("base.apk", 0, file.length()).use { output ->
                            input.copyTo(output)
                            session.fsync(output)
                        }
                    }
                    val callbackIntent = Intent(activity, InstallResultReceiver::class.java).apply {
                        action = ACTION_INSTALL_RESULT
                    }
                    val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                        (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                    val statusIntent = PendingIntent.getBroadcast(activity, sessionId, callbackIntent, piFlags)
                    session.commit(statusIntent.intentSender)
                }
            } catch (_: Exception) {
                prefs.edit().putString("status", "failed").apply()
            }
        }.start()
        return "started"
    }

    fun onResumeCheckPendingPermission() {
        if (!prefs.getBoolean("pending_permission", false)) return
        if (Build.VERSION.SDK_INT >= 26 && !activity.packageManager.canRequestPackageInstalls()) return
        prefs.edit().putBoolean("pending_permission", false).apply()
        val path = prefs.getString("path", null) ?: return
        val build = prefs.getLong("build", 0)
        if (build <= 0) return
        try {
            install(path, build)
        } catch (_: Exception) {
            prefs.edit().putString("status", "failed").apply()
        }
    }

    fun onResult(request: Int, result: Int) {
        if (request == PERMISSION) {
            onResumeCheckPendingPermission()
        } else if (request == INSTALL) {
            prefs.edit().putString("status", if (result == Activity.RESULT_OK) "installed" else "cancelled").apply()
        }
    }

    fun status(): String = prefs.getString("status", "idle") ?: "idle"
}
