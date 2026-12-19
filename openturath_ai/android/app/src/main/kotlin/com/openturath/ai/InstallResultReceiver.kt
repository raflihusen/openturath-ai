package com.openturath.ai

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build

/** Handles PackageInstaller session commit callbacks cleanly on Android. */
class InstallResultReceiver : BroadcastReceiver() {
    companion object {
        private const val CHANNEL_ID = "openturath_updates"
        private const val NOTIF_ID = 4102
    }

    @Suppress("DEPRECATION")
    override fun onReceive(context: Context, intent: Intent) {
        val status = intent.getIntExtra(
            PackageInstaller.EXTRA_STATUS,
            PackageInstaller.STATUS_FAILURE,
        )
        val prefs = context.getSharedPreferences("openturath_updater", 0)
        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirmIntent = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                if (confirmIntent != null) {
                    confirmIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    try {
                        context.startActivity(confirmIntent)
                    } catch (_: Exception) {
                        prefs.edit().putString("status", "pending_user_action").apply()
                        postActionNotification(
                            context,
                            "Konfirmasi pembaruan OpenTurath AI",
                            "Ketuk untuk menyelesaikan pemasangan pembaruan",
                            confirmIntent,
                        )
                    }
                }
            }
            PackageInstaller.STATUS_SUCCESS -> {
                prefs.edit().putString("status", "installed").commit()
                postInstalledNotification(context)
            }
            PackageInstaller.STATUS_FAILURE_ABORTED -> {
                prefs.edit().putString("status", "cancelled").apply()
            }
            else -> {
                prefs.edit().putString("status", "install_exit_$status").apply()
            }
        }
    }

    private fun postInstalledNotification(context: Context) {
        try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
            if (Build.VERSION.SDK_INT >= 26) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Pembaruan Aplikasi",
                    NotificationManager.IMPORTANCE_DEFAULT,
                )
                nm.createNotificationChannel(channel)
            }
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)?.apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            } ?: return
            postActionNotification(
                context,
                "OpenTurath AI diperbarui",
                "Pembaruan terpasang — ketuk untuk membuka",
                launch,
            )
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS not granted on Android 13+; ignore safely.
        } catch (_: Exception) {
        }
    }

    private fun postActionNotification(
        context: Context,
        title: String,
        body: String,
        targetIntent: Intent,
    ) {
        try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
            if (Build.VERSION.SDK_INT >= 26) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Pembaruan Aplikasi",
                    NotificationManager.IMPORTANCE_DEFAULT,
                )
                nm.createNotificationChannel(channel)
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
            val pi = PendingIntent.getActivity(context, targetIntent.hashCode(), targetIntent, flags)
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                android.app.Notification.Builder(context, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                android.app.Notification.Builder(context)
            }
            val notification = builder
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentTitle(title)
                .setContentText(body)
                .setContentIntent(pi)
                .setAutoCancel(true)
                .build()
            nm.notify(NOTIF_ID, notification)
        } catch (_: SecurityException) {
        } catch (_: Exception) {
        }
    }
}
