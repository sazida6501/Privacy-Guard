package com.privacyguard.app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

object NotificationHelper {
    const val CHANNEL_HIGH_RISK = "high_risk_alerts"
    const val CHANNEL_MEDIUM_RISK = "medium_risk_alerts"
    const val CHANNEL_FILE_ALERTS = "file_alerts"
    const val CHANNEL_SCAN_UPDATES = "scan_updates"

    const val FOREGROUND_NOTIFICATION_ID = 4100
    const val SCAN_COMPLETE_NOTIFICATION_ID = 4101

    const val EXTRA_ACTION = "pg_action"
    const val EXTRA_PACKAGE_NAME = "pg_package_name"
    const val EXTRA_APP_NAME = "pg_app_name"
    const val EXTRA_FILE_NAME = "pg_file_name"

    const val ACTION_APP_DETAIL = "app_detail"
    const val ACTION_FILE_SCAN = "file_scan"
    const val ACTION_SCAN_SUMMARY = "scan_summary"

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val channels = listOf(
            NotificationChannel(
                CHANNEL_HIGH_RISK,
                "High Risk Alerts",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Immediate alerts when sequential scanning confirms a high-risk finding."
            },
            NotificationChannel(
                CHANNEL_MEDIUM_RISK,
                "Medium Risk Alerts",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = "Alerts when an app or file exhibits medium-risk privacy findings."
            },
            NotificationChannel(
                CHANNEL_FILE_ALERTS,
                "File Alerts",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Alerts when local document scanning detects suspicious patterns."
            },
            NotificationChannel(
                CHANNEL_SCAN_UPDATES,
                "Scan Updates",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Ongoing foreground scan progress and completion summaries."
            },
        )
        manager.createNotificationChannels(channels)
    }

    fun canPostNotifications(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return false
        }
        return NotificationManagerCompat.from(context).areNotificationsEnabled()
    }

    fun buildForegroundProgressNotification(
        context: Context,
        title: String,
        body: String,
        progress: Int,
        max: Int,
    ): Notification {
        ensureChannels(context)
        val tapIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_ACTION, ACTION_SCAN_SUMMARY)
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            FOREGROUND_NOTIFICATION_ID,
            tapIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = NotificationCompat.Builder(context, CHANNEL_SCAN_UPDATES)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(pendingIntent)
            .setPriority(NotificationCompat.PRIORITY_LOW)

        if (max > 0) {
            builder.setProgress(max, progress.coerceIn(0, max), false)
        } else {
            builder.setProgress(0, 0, true)
        }
        return builder.build()
    }

    fun showRiskNotification(
        context: Context,
        packageName: String,
        appName: String,
        severity: String,
        summary: String,
    ) {
        if (!canPostNotifications(context)) return
        ensureChannels(context)

        val isHigh = severity.equals("high", ignoreCase = true)
        val channelId = if (isHigh) CHANNEL_HIGH_RISK else CHANNEL_MEDIUM_RISK
        val title = if (isHigh) "High Risk App Detected" else "Medium Risk App Detected"
        val body = "Privacy Guard found a ${if (isHigh) "high-risk" else "medium-risk"} security issue in $appName."

        val tapIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_ACTION, ACTION_APP_DETAIL)
            putExtra(EXTRA_PACKAGE_NAME, packageName)
            putExtra(EXTRA_APP_NAME, appName)
        }
        val requestCode = ("app:$packageName:$severity").hashCode()
        val pendingIntent = PendingIntent.getActivity(
            context,
            requestCode,
            tapIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText("$body $summary"))
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .setPriority(if (isHigh) NotificationCompat.PRIORITY_HIGH else NotificationCompat.PRIORITY_DEFAULT)
            .build()

        NotificationManagerCompat.from(context).notify(requestCode, notification)
    }

    fun showFileAlertNotification(
        context: Context,
        fileName: String,
        severity: String,
        findingCount: Int,
    ) {
        if (!canPostNotifications(context)) return
        ensureChannels(context)

        val title = "Suspicious File Detected"
        val body = "$fileName flagged $findingCount local privacy finding(s). Tap to review."

        val tapIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_ACTION, ACTION_FILE_SCAN)
            putExtra(EXTRA_FILE_NAME, fileName)
        }
        val requestCode = ("file:$fileName:$severity").hashCode()
        val pendingIntent = PendingIntent.getActivity(
            context,
            requestCode,
            tapIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_FILE_ALERTS)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()

        NotificationManagerCompat.from(context).notify(requestCode, notification)
    }

    fun showScanCompleteNotification(
        context: Context,
        totalApps: Int,
        highCount: Int,
        mediumCount: Int,
        lowCount: Int,
        totalFiles: Int,
    ) {
        if (!canPostNotifications(context)) return
        ensureChannels(context)

        val title = "Privacy Scan Complete"
        val body = "$totalApps apps scanned (${highCount}H · ${mediumCount}M · ${lowCount}L)" +
            if (totalFiles > 0) " • $totalFiles files" else ""

        val tapIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_ACTION, ACTION_SCAN_SUMMARY)
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            SCAN_COMPLETE_NOTIFICATION_ID,
            tapIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_SCAN_UPDATES)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()

        NotificationManagerCompat.from(context)
            .notify(SCAN_COMPLETE_NOTIFICATION_ID, notification)
    }
}
