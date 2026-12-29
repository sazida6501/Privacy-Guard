package com.privacyguard.app

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "com.privacyguard.app/privacy_audit"
    private val notificationChannelName = "com.privacyguard.app/notifications"
    private val executor = Executors.newFixedThreadPool(4)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var notificationChannel: MethodChannel? = null
    private var pendingPickerResult: MethodChannel.Result? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingNotificationPermResult: MethodChannel.Result? = null
    private var initialNotificationAction: Map<String, String?>? = null

    companion object {
        private const val REQ_PICK_FILES = 9101
        private const val REQ_PICK_FOLDER = 9102
        private const val REQ_STORAGE_PERM = 9103
        private const val REQ_NOTIFICATION_PERM = 9104
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "discoverApps" -> {
                        executor.execute {
                            try {
                                val data = PrivacyAuditHelper.discoverApps(applicationContext)
                                mainHandler.post { result.success(data) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("DISCOVER_FAILED", e.message, null)
                                }
                            }
                        }
                    }

                    "inspectSingleApp" -> {
                        val packageName = call.argument<String>("packageName")
                        if (packageName.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "packageName is required.", null)
                        } else {
                            executor.execute {
                                try {
                                    val data = PrivacyAuditHelper.inspectSingleApp(
                                        applicationContext,
                                        packageName,
                                    )
                                    mainHandler.post { result.success(data) }
                                } catch (e: Exception) {
                                    mainHandler.post {
                                        result.error(
                                            "INSPECT_FAILED",
                                            e.message ?: "Unable to inspect $packageName.",
                                            null,
                                        )
                                    }
                                }
                            }
                        }
                    }

                    "runPrivacyScan" -> {
                        executor.execute {
                            try {
                                val scanData = PrivacyAuditHelper.runPrivacyScan(applicationContext)
                                mainHandler.post { result.success(scanData) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error(
                                        "SCAN_FAILED",
                                        e.message ?: "Unable to inspect installed apps.",
                                        null,
                                    )
                                }
                            }
                        }
                    }

                    "openAppSettings" -> {
                        val packageName = call.argument<String>("packageName")
                        if (packageName.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "packageName is required.", null)
                        } else {
                            val opened = PrivacyAuditHelper.openAppSettings(
                                applicationContext,
                                packageName,
                            )
                            result.success(opened)
                        }
                    }

                    "requestStoragePermission" -> {
                        val perm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            Manifest.permission.READ_MEDIA_IMAGES
                        } else {
                            Manifest.permission.READ_EXTERNAL_STORAGE
                        }
                        if (ContextCompat.checkSelfPermission(this, perm) ==
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(true)
                        } else if (pendingPermissionResult != null) {
                            result.error("PERM_BUSY", "Permission request already in progress.", null)
                        } else {
                            pendingPermissionResult = result
                            ActivityCompat.requestPermissions(this, arrayOf(perm), REQ_STORAGE_PERM)
                        }
                    }

                    "discoverSharedFiles" -> {
                        executor.execute {
                            try {
                                val data = DocumentScanHelper.discoverSharedFiles(applicationContext)
                                mainHandler.post { result.success(data) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("DISCOVER_FILES_FAILED", e.message, null)
                                }
                            }
                        }
                    }

                    "pickFiles" -> {
                        if (pendingPickerResult != null) {
                            result.error("PICKER_BUSY", "File picker is already open.", null)
                        } else {
                            pendingPickerResult = result
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                            }
                            startActivityForResult(intent, REQ_PICK_FILES)
                        }
                    }

                    "pickFolder" -> {
                        if (pendingPickerResult != null) {
                            result.error("PICKER_BUSY", "Folder picker is already open.", null)
                        } else {
                            pendingPickerResult = result
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                            startActivityForResult(intent, REQ_PICK_FOLDER)
                        }
                    }

                    "scanDocumentUri" -> {
                        val uri = call.argument<String>("uri")
                        if (uri.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "uri is required.", null)
                        } else {
                            executor.execute {
                                val docData = DocumentScanHelper.scanDocumentUri(
                                    applicationContext,
                                    uri,
                                )
                                mainHandler.post { result.success(docData) }
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        initialNotificationAction = extractNotificationAction(intent)

        notificationChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            notificationChannelName,
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getNotificationPermissionStatus" -> {
                        val status = currentNotificationPermissionStatus()
                        android.util.Log.d("PrivacyGuardNotif", "getNotificationPermissionStatus -> $status (sdk=${Build.VERSION.SDK_INT})")
                        result.success(status)
                    }

                    "requestNotificationPermission" -> {
                        val before = currentNotificationPermissionStatus()
                        android.util.Log.d("PrivacyGuardNotif", "requestNotificationPermission before -> $before (sdk=${Build.VERSION.SDK_INT})")
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                            result.success(before)
                        } else if (ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.POST_NOTIFICATIONS,
                            ) == PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success("granted")
                        } else {
                            getSharedPreferences("privacy_guard_prefs", MODE_PRIVATE)
                                .edit()
                                .putBoolean("asked_post_notifications", true)
                                .apply()
                            pendingNotificationPermResult?.success("denied")
                            pendingNotificationPermResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQ_NOTIFICATION_PERM,
                            )
                        }
                    }

                    "openNotificationSettings" -> {
                        val settingsIntent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(settingsIntent)
                        result.success(true)
                    }

                    "startForegroundScan" -> {
                        if (!NotificationHelper.canPostNotifications(applicationContext)) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val title = call.argument<String>("title") ?: "Privacy Guard Scan"
                        val body = call.argument<String>("body") ?: "Inspecting installed apps..."
                        val max = call.argument<Int>("max") ?: 0
                        PrivacyScanForegroundService.start(applicationContext, title, body, max)
                        result.success(true)
                    }

                    "updateForegroundScan" -> {
                        if (!NotificationHelper.canPostNotifications(applicationContext)) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val title = call.argument<String>("title") ?: "Privacy Guard Scan"
                        val body = call.argument<String>("body") ?: "Inspecting installed apps..."
                        val progress = call.argument<Int>("progress") ?: 0
                        val max = call.argument<Int>("max") ?: 0
                        PrivacyScanForegroundService.update(
                            applicationContext,
                            title,
                            body,
                            progress,
                            max,
                        )
                        result.success(true)
                    }

                    "stopForegroundScan" -> {
                        PrivacyScanForegroundService.stop(applicationContext)
                        result.success(true)
                    }

                    "showRiskNotification" -> {
                        val pkg = call.argument<String>("packageName") ?: ""
                        val appName = call.argument<String>("appName") ?: pkg
                        val severity = call.argument<String>("severity") ?: "medium"
                        val summary = call.argument<String>("summary") ?: ""
                        executor.execute {
                            NotificationHelper.showRiskNotification(
                                applicationContext,
                                pkg,
                                appName,
                                severity,
                                summary,
                            )
                        }
                        result.success(true)
                    }

                    "showFileAlertNotification" -> {
                        val fileName = call.argument<String>("fileName") ?: "Document"
                        val severity = call.argument<String>("severity") ?: "medium"
                        val findingCount = call.argument<Int>("findingCount") ?: 1
                        executor.execute {
                            NotificationHelper.showFileAlertNotification(
                                applicationContext,
                                fileName,
                                severity,
                                findingCount,
                            )
                        }
                        result.success(true)
                    }

                    "showScanCompleteNotification" -> {
                        val totalApps = call.argument<Int>("totalApps") ?: 0
                        val highCount = call.argument<Int>("highCount") ?: 0
                        val mediumCount = call.argument<Int>("mediumCount") ?: 0
                        val lowCount = call.argument<Int>("lowCount") ?: 0
                        val totalFiles = call.argument<Int>("totalFiles") ?: 0
                        executor.execute {
                            NotificationHelper.showScanCompleteNotification(
                                applicationContext,
                                totalApps,
                                highCount,
                                mediumCount,
                                lowCount,
                                totalFiles,
                            )
                        }
                        result.success(true)
                    }

                    "scheduleBackgroundScan" -> {
                        if (!NotificationHelper.canPostNotifications(applicationContext)) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val hours = (call.argument<Int>("intervalHours") ?: 12).toLong()
                        PrivacyBackgroundScanWorker.schedulePeriodic(applicationContext, hours)
                        result.success(true)
                    }

                    "cancelBackgroundScan" -> {
                        PrivacyBackgroundScanWorker.cancelPeriodic(applicationContext)
                        result.success(true)
                    }

                    "runOneTimeBackgroundScanNow" -> {
                        PrivacyBackgroundScanWorker.runOneTimeNow(applicationContext)
                        result.success(true)
                    }

                    "isBackgroundScanEnabled" -> {
                        result.success(PrivacyBackgroundScanWorker.isPeriodicEnabled(applicationContext))
                    }

                    "getInitialNotificationAction" -> {
                        val action = initialNotificationAction
                        initialNotificationAction = null
                        result.success(action)
                    }

                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun currentNotificationPermissionStatus(): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (granted) return "granted"
            val askedBefore = getSharedPreferences("privacy_guard_prefs", MODE_PRIVATE)
                .getBoolean("asked_post_notifications", false)
            val canShowRationale = ActivityCompat.shouldShowRequestPermissionRationale(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            )
            return if (askedBefore && !canShowRationale) "permanentlyDenied" else "denied"
        }
        return if (NotificationHelper.canPostNotifications(applicationContext)) "granted" else "denied"
    }

    private fun extractNotificationAction(intent: Intent?): Map<String, String?>? {
        val action = intent?.getStringExtra(NotificationHelper.EXTRA_ACTION) ?: return null
        return mapOf(
            "action" to action,
            "packageName" to intent.getStringExtra(NotificationHelper.EXTRA_PACKAGE_NAME),
            "appName" to intent.getStringExtra(NotificationHelper.EXTRA_APP_NAME),
            "fileName" to intent.getStringExtra(NotificationHelper.EXTRA_FILE_NAME),
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = extractNotificationAction(intent) ?: return
        notificationChannel?.invokeMethod("onNotificationTapped", action)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_NOTIFICATION_PERM) {
            val pending = pendingNotificationPermResult ?: return
            pendingNotificationPermResult = null
            val after = currentNotificationPermissionStatus()
            android.util.Log.d("PrivacyGuardNotif", "requestNotificationPermission after -> $after")
            pending.success(after)
            return
        }
        if (requestCode != REQ_STORAGE_PERM) return
        val pending = pendingPermissionResult ?: return
        pendingPermissionResult = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pending.success(granted)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val pending = pendingPickerResult ?: return
        if (requestCode != REQ_PICK_FILES && requestCode != REQ_PICK_FOLDER) return
        pendingPickerResult = null

        if (resultCode != Activity.RESULT_OK || data == null) {
            pending.success(emptyList<Map<String, Any?>>())
            return
        }

        executor.execute {
            try {
                val items = mutableListOf<Map<String, Any?>>()
                if (requestCode == REQ_PICK_FILES) {
                    val clip = data.clipData
                    if (clip != null) {
                        for (i in 0 until clip.itemCount) {
                            val uri = clip.getItemAt(i).uri
                            items.add(DocumentScanHelper.describeUri(applicationContext, uri))
                        }
                    } else {
                        data.data?.let { uri ->
                            items.add(DocumentScanHelper.describeUri(applicationContext, uri))
                        }
                    }
                } else {
                    data.data?.let { treeUri ->
                        try {
                            contentResolver.takePersistableUriPermission(
                                treeUri,
                                Intent.FLAG_GRANT_READ_URI_PERMISSION,
                            )
                        } catch (_: Exception) {
                            // Persistable permission may not be offered by all providers.
                        }
                        items.addAll(DocumentScanHelper.collectUrisFromTree(applicationContext, treeUri))
                    }
                }
                mainHandler.post { pending.success(items) }
            } catch (e: Exception) {
                mainHandler.post { pending.error("PICK_FAILED", e.message, null) }
            }
        }
    }

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }
}
