package com.privacyguard.app

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.provider.Settings
import java.io.ByteArrayOutputStream

/**
 * Native Android helper for discovering launcher-visible apps, inspecting
 * individual apps off the UI thread, and checking device security posture.
 */
object PrivacyAuditHelper {

    private val trackedPermissions = setOf(
        android.Manifest.permission.CAMERA,
        android.Manifest.permission.RECORD_AUDIO,
        android.Manifest.permission.ACCESS_FINE_LOCATION,
        android.Manifest.permission.ACCESS_COARSE_LOCATION,
        "android.permission.ACCESS_BACKGROUND_LOCATION",
        android.Manifest.permission.READ_CONTACTS,
        android.Manifest.permission.READ_EXTERNAL_STORAGE,
        "android.permission.READ_MEDIA_IMAGES",
        "android.permission.READ_MEDIA_VIDEO",
        "android.permission.READ_MEDIA_AUDIO",
        android.Manifest.permission.INTERNET,
        android.Manifest.permission.RECEIVE_BOOT_COMPLETED,
    )

    /**
     * Fast discovery of launcher-visible apps (name + packageName only).
     * Icons are loaded per-app in [inspectSingleApp] to avoid UI/IPC stalls.
     */
    fun discoverApps(context: Context): Map<String, Any?> {
        val pm = context.packageManager
        val launcherIntent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
        }

        val resolveInfos = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(
                launcherIntent,
                PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_ALL.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(launcherIntent, 0)
        }

        val discoveredPackages = LinkedHashSet<String>()
        for (info in resolveInfos) {
            val pkg = info.activityInfo?.packageName
            if (!pkg.isNullOrBlank()) {
                discoveredPackages.add(pkg)
            }
        }
        discoveredPackages.add(context.packageName)

        val apps = mutableListOf<Map<String, Any?>>()
        for (packageName in discoveredPackages) {
            try {
                val appInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    pm.getApplicationInfo(
                        packageName,
                        PackageManager.ApplicationInfoFlags.of(0),
                    )
                } else {
                    @Suppress("DEPRECATION")
                    pm.getApplicationInfo(packageName, 0)
                }
                val appName = appInfo.loadLabel(pm).toString().trim()
                    .takeIf { it.isNotEmpty() } ?: packageName
                apps.add(
                    mapOf(
                        "appName" to appName,
                        "packageName" to packageName,
                        "iconBytes" to null,
                    ),
                )
            } catch (_: Exception) {
                apps.add(
                    mapOf(
                        "appName" to packageName,
                        "packageName" to packageName,
                        "iconBytes" to null,
                    ),
                )
            }
        }

        apps.sortBy { (it["appName"] as? String)?.lowercase() ?: "" }

        return mapOf(
            "apps" to apps,
            "devicePosture" to readDevicePosture(context),
            "scanScope" to "Launcher-visible apps (Android package visibility)",
        )
    }

    /** Inspects a single package's metadata, permissions, and 48x48 PNG icon. */
    fun inspectSingleApp(context: Context, packageName: String): Map<String, Any?> {
        val pm = context.packageManager
        val pkgInfo = getPackageInfoWithPermissions(pm, packageName)
        val appInfo = pkgInfo.applicationInfo
        val appName = appInfo?.loadLabel(pm)?.toString()?.trim()
            ?.takeIf { it.isNotEmpty() } ?: packageName
        val isSystemApp = appInfo != null &&
            (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0

        val permResult = extractTrackedPermissionStatus(pkgInfo)
        val totalRequested = pkgInfo.requestedPermissions?.size ?: 0
        val iconBytes = if (appInfo != null) {
            drawableToPngBytes(pm.getApplicationIcon(appInfo))
        } else {
            null
        }

        return mapOf(
            "appName" to appName,
            "packageName" to packageName,
            "versionName" to (pkgInfo.versionName ?: "Unavailable"),
            "isSystemApp" to isSystemApp,
            "iconBytes" to iconBytes,
            "permissionMetadataAvailable" to permResult.metadataAvailable,
            "grantedPermissions" to permResult.granted,
            "deniedPermissions" to permResult.denied,
            "totalRequestedPermissions" to totalRequested,
        )
    }

    fun runPrivacyScan(context: Context): Map<String, Any?> {
        val discovery = discoverApps(context)
        @Suppress("UNCHECKED_CAST")
        val stubs = discovery["apps"] as? List<Map<String, Any?>> ?: emptyList()

        val apps = mutableListOf<Map<String, Any?>>()
        var unavailableCount = 0

        for (stub in stubs) {
            val pkg = stub["packageName"] as? String ?: continue
            try {
                apps.add(inspectSingleApp(context, pkg))
            } catch (_: Exception) {
                unavailableCount++
            }
        }

        return mapOf(
            "apps" to apps,
            "unavailablePackageCount" to unavailableCount,
            "devicePosture" to (discovery["devicePosture"] ?: readDevicePosture(context)),
            "scanScope" to (discovery["scanScope"] ?: "Launcher-visible apps (Android package visibility)"),
        )
    }

    fun openAppSettings(context: Context, packageName: String): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.fromParts("package", packageName, null)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun drawableToPngBytes(drawable: Drawable): ByteArray? {
        return try {
            val bitmap = if (drawable is BitmapDrawable && drawable.bitmap != null) {
                Bitmap.createScaledBitmap(drawable.bitmap, 48, 48, true)
            } else {
                val created = Bitmap.createBitmap(48, 48, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(created)
                drawable.setBounds(0, 0, canvas.width, canvas.height)
                drawable.draw(canvas)
                created
            }
            ByteArrayOutputStream().use { out ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 85, out)
                out.toByteArray()
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun getPackageInfoWithPermissions(
        pm: PackageManager,
        packageName: String,
    ): PackageInfo {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageInfo(
                packageName,
                PackageManager.PackageInfoFlags.of(PackageManager.GET_PERMISSIONS.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(packageName, PackageManager.GET_PERMISSIONS)
        }
    }

    private data class TrackedPermissionResult(
        val metadataAvailable: Boolean,
        val granted: List<String>,
        val denied: List<String>,
    )

    private fun extractTrackedPermissionStatus(pkgInfo: PackageInfo): TrackedPermissionResult {
        val requested = pkgInfo.requestedPermissions
        val flags = pkgInfo.requestedPermissionsFlags
        if (requested == null || flags == null) {
            return TrackedPermissionResult(
                metadataAvailable = requested != null,
                granted = emptyList(),
                denied = emptyList(),
            )
        }

        val granted = mutableListOf<String>()
        val denied = mutableListOf<String>()

        for (i in requested.indices) {
            val perm = requested[i]
            if (!trackedPermissions.contains(perm)) continue
            val isGranted = i < flags.size &&
                (flags[i] and PackageInfo.REQUESTED_PERMISSION_GRANTED) != 0
            if (isGranted) {
                granted.add(perm)
            } else {
                denied.add(perm)
            }
        }
        return TrackedPermissionResult(
            metadataAvailable = true,
            granted = granted,
            denied = denied,
        )
    }

    private fun readDevicePosture(context: Context): Map<String, Any?> {
        val keyguard = context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        val isDeviceSecure = keyguard?.isDeviceSecure ?: false

        val adbEnabled = try {
            Settings.Global.getInt(context.contentResolver, Settings.Global.ADB_ENABLED, 0) == 1
        } catch (_: Exception) {
            false
        }

        val devOptionsEnabled = try {
            Settings.Global.getInt(
                context.contentResolver,
                Settings.Global.DEVELOPMENT_SETTINGS_ENABLED,
                0,
            ) == 1
        } catch (_: Exception) {
            false
        }

        val securityPatch = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Build.VERSION.SECURITY_PATCH
        } else {
            "Unavailable"
        }

        return mapOf(
            "isDeviceSecure" to isDeviceSecure,
            "adbEnabled" to adbEnabled,
            "developerOptionsEnabled" to devOptionsEnabled,
            "securityPatch" to securityPatch,
            "androidVersion" to Build.VERSION.RELEASE,
            "sdkInt" to Build.VERSION.SDK_INT,
        )
    }
}
