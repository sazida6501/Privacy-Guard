package com.privacyguard.app

import android.content.Context
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import java.util.concurrent.TimeUnit

class PrivacyBackgroundScanWorker(
    context: Context,
    params: WorkerParameters,
) : Worker(context, params) {

    companion object {
        const val PERIODIC_WORK_NAME = "privacy_guard_periodic_scan"
        const val ONE_TIME_WORK_NAME = "privacy_guard_onetime_scan"
        private const val PREFS_NAME = "privacy_guard_background_prefs"

        fun schedulePeriodic(context: Context, intervalHours: Long = 12L) {
            val clampedHours = intervalHours.coerceAtLeast(1L)
            val request = PeriodicWorkRequestBuilder<PrivacyBackgroundScanWorker>(
                clampedHours,
                TimeUnit.HOURS,
            ).build()
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                PERIODIC_WORK_NAME,
                ExistingPeriodicWorkPolicy.KEEP,
                request,
            )
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putBoolean("periodic_enabled", true)
                .apply()
        }

        fun cancelPeriodic(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork(PERIODIC_WORK_NAME)
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putBoolean("periodic_enabled", false)
                .apply()
        }

        fun runOneTimeNow(context: Context) {
            val request = OneTimeWorkRequestBuilder<PrivacyBackgroundScanWorker>().build()
            WorkManager.getInstance(context).enqueueUniqueWork(
                ONE_TIME_WORK_NAME,
                ExistingWorkPolicy.REPLACE,
                request,
            )
        }

        fun isPeriodicEnabled(context: Context): Boolean {
            return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getBoolean("periodic_enabled", false)
        }
    }

    override fun doWork(): Result {
        return try {
            val discovery = PrivacyAuditHelper.discoverApps(applicationContext)
            @Suppress("UNCHECKED_CAST")
            val apps = discovery["apps"] as? List<Map<String, Any?>> ?: emptyList()

            var highCount = 0
            var mediumCount = 0
            var lowCount = 0
            val prefs = applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val notifiedSet = prefs.getStringSet("notified_findings", emptySet())?.toMutableSet()
                ?: mutableSetOf()

            for (app in apps) {
                if (isStopped) return Result.retry()
                val packageName = app["packageName"] as? String ?: continue
                val audited = PrivacyAuditHelper.inspectSingleApp(applicationContext, packageName)
                val appName = audited["appName"] as? String ?: packageName
                val severity = audited["highestSeverity"] as? String ?: "low"
                val summary = audited["riskRuleSummary"] as? String ?: ""

                when (severity) {
                    "high" -> {
                        highCount++
                        val key = "high:$packageName"
                        if (notifiedSet.add(key)) {
                            NotificationHelper.showRiskNotification(
                                applicationContext,
                                packageName,
                                appName,
                                "high",
                                summary,
                            )
                        }
                    }
                    "medium" -> {
                        mediumCount++
                        val key = "medium:$packageName"
                        if (notifiedSet.add(key)) {
                            NotificationHelper.showRiskNotification(
                                applicationContext,
                                packageName,
                                appName,
                                "medium",
                                summary,
                            )
                        }
                    }
                    else -> lowCount++
                }
            }

            prefs.edit()
                .putStringSet("notified_findings", notifiedSet)
                .putLong("last_scan_at", System.currentTimeMillis())
                .putInt("last_total", apps.size)
                .putInt("last_high", highCount)
                .putInt("last_medium", mediumCount)
                .putInt("last_low", lowCount)
                .apply()

            NotificationHelper.showScanCompleteNotification(
                applicationContext,
                apps.size,
                highCount,
                mediumCount,
                lowCount,
                0,
            )
            Result.success()
        } catch (_: Exception) {
            Result.retry()
        }
    }
}
