package com.privacyguard.app

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

class PrivacyScanForegroundService : Service() {

    companion object {
        const val ACTION_START = "com.privacyguard.app.ACTION_START_SCAN"
        const val ACTION_UPDATE = "com.privacyguard.app.ACTION_UPDATE_SCAN"
        const val ACTION_STOP = "com.privacyguard.app.ACTION_STOP_SCAN"

        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_PROGRESS = "progress"
        const val EXTRA_MAX = "max"

        private const val PREFS_NAME = "privacy_guard_scan_state"

        fun start(context: Context, title: String, body: String, max: Int) {
            val intent = Intent(context, PrivacyScanForegroundService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
                putExtra(EXTRA_PROGRESS, 0)
                putExtra(EXTRA_MAX, max)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun update(context: Context, title: String, body: String, progress: Int, max: Int) {
            val intent = Intent(context, PrivacyScanForegroundService::class.java).apply {
                action = ACTION_UPDATE
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
                putExtra(EXTRA_PROGRESS, progress)
                putExtra(EXTRA_MAX, max)
            }
            context.startService(intent)
        }

        fun stop(context: Context) {
            val intent = Intent(context, PrivacyScanForegroundService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(intent)
        }

        fun saveScanState(
            context: Context,
            inProgress: Boolean,
            processed: Int,
            total: Int,
            lastItem: String,
        ) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
                .putBoolean("in_progress", inProgress)
                .putInt("processed", processed)
                .putInt("total", total)
                .putString("last_item", lastItem)
                .putLong("updated_at", System.currentTimeMillis())
                .apply()
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                saveScanState(this, false, 0, 0, "")
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }

            ACTION_START, ACTION_UPDATE -> {
                val title = intent.getStringExtra(EXTRA_TITLE) ?: "Privacy Guard Scan"
                val body = intent.getStringExtra(EXTRA_BODY) ?: "Inspecting installed applications..."
                val progress = intent.getIntExtra(EXTRA_PROGRESS, 0)
                val max = intent.getIntExtra(EXTRA_MAX, 0)

                saveScanState(this, true, progress, max, body)
                val notification = NotificationHelper.buildForegroundProgressNotification(
                    this,
                    title,
                    body,
                    progress,
                    max,
                )
                if (intent.action == ACTION_START) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        startForeground(
                            NotificationHelper.FOREGROUND_NOTIFICATION_ID,
                            notification,
                            ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                        )
                    } else {
                        startForeground(
                            NotificationHelper.FOREGROUND_NOTIFICATION_ID,
                            notification,
                        )
                    }
                } else if (NotificationHelper.canPostNotifications(this)) {
                    val manager = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
                    manager.notify(NotificationHelper.FOREGROUND_NOTIFICATION_ID, notification)
                }
            }
        }
        return START_REDELIVER_INTENT
    }
}
