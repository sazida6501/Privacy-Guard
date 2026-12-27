import 'dart:isolate';
import 'package:flutter/services.dart';

/// Status of an individual application during sequential scanning.
enum AppScanStatus {
  waiting,
  scanning,
  completed,
  failed;

  String get label {
    switch (this) {
      case AppScanStatus.waiting:
        return 'Waiting';
      case AppScanStatus.scanning:
        return 'Scanning';
      case AppScanStatus.completed:
        return 'Completed';
      case AppScanStatus.failed:
        return 'Failed';
    }
  }
}

/// Discovery stub + live status for sequential app scanning.
class AppScanEntry {
  const AppScanEntry({
    required this.appName,
    required this.packageName,
    required this.status,
    this.iconBytes,
    this.auditedApp,
    this.error,
  });

  final String appName;
  final String packageName;
  final AppScanStatus status;
  final Uint8List? iconBytes;
  final AuditedApp? auditedApp;
  final String? error;

  AppScanEntry copyWith({
    AppScanStatus? status,
    Uint8List? iconBytes,
    AuditedApp? auditedApp,
    String? error,
  }) {
    return AppScanEntry(
      appName: appName,
      packageName: packageName,
      status: status ?? this.status,
      iconBytes: iconBytes ?? this.iconBytes,
      auditedApp: auditedApp ?? this.auditedApp,
      error: error,
    );
  }
}

/// Discovery result returned before sequential per-app inspection begins.
class AppDiscoveryResult {
  const AppDiscoveryResult({
    required this.apps,
    required this.devicePosture,
    required this.scanScope,
  });

  final List<AppScanEntry> apps;
  final DevicePosture devicePosture;
  final String scanScope;
}

/// Severity levels for privacy exposure findings.
enum RiskSeverity { high, medium, low }

/// Accurate grant state for a tracked Android permission.
enum PermissionGrantStatus {
  granted,
  denied,
  notRequested,
  notAvailable;

  String get label {
    switch (this) {
      case PermissionGrantStatus.granted:
        return 'Granted';
      case PermissionGrantStatus.denied:
        return 'Denied';
      case PermissionGrantStatus.notRequested:
        return 'Not requested';
      case PermissionGrantStatus.notAvailable:
        return 'Not available';
    }
  }
}

/// Exception thrown when the native Android privacy scan cannot run.
class PrivacyScanFailure implements Exception {
  const PrivacyScanFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Human-readable description of a tracked Android permission.
class SensitivePermissionInfo {
  const SensitivePermissionInfo({
    required this.permission,
    required this.label,
    required this.whyItMatters,
  });

  final String permission;
  final String label;
  final String whyItMatters;
}

/// Pairs a sensitive permission with its observed Android grant status.
class AuditedPermissionDetail {
  const AuditedPermissionDetail({
    required this.info,
    required this.status,
  });

  final SensitivePermissionInfo info;
  final PermissionGrantStatus status;
}

/// A single privacy finding (either a risky granted combination or posture issue).
class PermissionFinding {
  const PermissionFinding({
    required this.title,
    required this.explanation,
    required this.recommendation,
    required this.severity,
    this.packageName,
    this.appName,
  });

  final String title;
  final String explanation;
  final String recommendation;
  final RiskSeverity severity;
  final String? packageName;
  final String? appName;
}

/// Audited app metadata, transparent permission statuses, and risk rationale.
class AuditedApp {
  const AuditedApp({
    required this.appName,
    required this.packageName,
    required this.versionName,
    required this.isSystemApp,
    required this.permissionMetadataAvailable,
    required this.permissionDetails,
    required this.totalRequestedPermissions,
    required this.highestSeverity,
    required this.riskRuleSummary,
    required this.findings,
    this.iconBytes,
  });

  final String appName;
  final String packageName;
  final String versionName;
  final bool isSystemApp;
  final bool permissionMetadataAvailable;
  final List<AuditedPermissionDetail> permissionDetails;
  final int totalRequestedPermissions;
  final RiskSeverity highestSeverity;
  final String riskRuleSummary;
  final List<PermissionFinding> findings;
  final Uint8List? iconBytes;

  List<SensitivePermissionInfo> get grantedPermissions => permissionDetails
      .where((d) => d.status == PermissionGrantStatus.granted)
      .map((d) => d.info)
      .toList();

  List<SensitivePermissionInfo> get deniedPermissions => permissionDetails
      .where((d) => d.status == PermissionGrantStatus.denied)
      .map((d) => d.info)
      .toList();
}

/// Device-level security posture from Android system APIs.
class DevicePosture {
  const DevicePosture({
    required this.isDeviceSecure,
    required this.adbEnabled,
    required this.developerOptionsEnabled,
    required this.securityPatch,
    required this.androidVersion,
    required this.sdkInt,
  });

  final bool isDeviceSecure;
  final bool adbEnabled;
  final bool developerOptionsEnabled;
  final String securityPatch;
  final String androidVersion;
  final int sdkInt;

  factory DevicePosture.fromMap(Map<Object?, Object?> map) {
    return DevicePosture(
      isDeviceSecure: map['isDeviceSecure'] as bool? ?? false,
      adbEnabled: map['adbEnabled'] as bool? ?? false,
      developerOptionsEnabled: map['developerOptionsEnabled'] as bool? ?? false,
      securityPatch: map['securityPatch'] as String? ?? 'Unavailable',
      androidVersion: map['androidVersion'] as String? ?? 'Unknown',
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Complete privacy scan report returned by [PrivacyScanService].
class PrivacyScanReport {
  const PrivacyScanReport({
    required this.apps,
    required this.findings,
    required this.devicePosture,
    required this.scanDuration,
    required this.completedAt,
    required this.scanScope,
    required this.unavailablePackageCount,
  });

  final List<AuditedApp> apps;
  final List<PermissionFinding> findings;
  final DevicePosture devicePosture;
  final Duration scanDuration;
  final DateTime completedAt;
  final String scanScope;
  final int unavailablePackageCount;

  int get highCount =>
      findings.where((f) => f.severity == RiskSeverity.high).length;
  int get mediumCount =>
      findings.where((f) => f.severity == RiskSeverity.medium).length;
  int get lowCount =>
      findings.where((f) => f.severity == RiskSeverity.low).length;
}

/// Bridges Flutter to native Android `PackageManager` and `Settings` APIs
/// to perform real, on-device privacy audits without `QUERY_ALL_PACKAGES`.
class PrivacyScanService {
  PrivacyScanService({MethodChannel? channel})
      : _channel = channel ??
            const MethodChannel('com.privacyguard.app/privacy_audit');

  final MethodChannel _channel;

  static const Duration _scanTimeout = Duration(seconds: 25);

  static const List<SensitivePermissionInfo> sensitiveCatalog = [
    SensitivePermissionInfo(
      permission: 'android.permission.CAMERA',
      label: 'Camera',
      whyItMatters:
          'Allows capturing photos and video. Only grant to apps that actively use the camera.',
    ),
    SensitivePermissionInfo(
      permission: 'android.permission.RECORD_AUDIO',
      label: 'Microphone',
      whyItMatters:
          'Allows recording audio from the microphone. Review if voice features are unused.',
    ),
    SensitivePermissionInfo(
      permission: 'android.permission.ACCESS_FINE_LOCATION',
      label: 'Precise Location',
      whyItMatters:
          'Provides exact GPS coordinates. Prefer "While using the app" or approximate location.',
    ),
    SensitivePermissionInfo(
      permission: 'android.permission.ACCESS_COARSE_LOCATION',
      label: 'Approximate Location',
      whyItMatters:
          'Shares general city or neighborhood location via Wi-Fi and cell towers.',
    ),
    SensitivePermissionInfo(
      permission: 'android.permission.ACCESS_BACKGROUND_LOCATION',
      label: 'Background Location',
      whyItMatters:
          'Allows reading location even when the app is closed. Reserve for navigation or safety apps.',
    ),
    SensitivePermissionInfo(
      permission: 'android.permission.READ_CONTACTS',
      label: 'Contacts',
      whyItMatters:
          'Exposes names, phone numbers, and emails stored in your personal address book.',
    ),
    SensitivePermissionInfo(
      permission: 'android.permission.READ_EXTERNAL_STORAGE',
      label: 'Storage',
      whyItMatters:
          'Allows reading files and media saved on shared device storage.',
    ),
    SensitivePermissionInfo(
      permission: 'android.permission.READ_MEDIA_IMAGES',
      label: 'Photos',
      whyItMatters:
          'Allows reading images from your gallery. Consider Android Photo Picker where supported.',
    ),
    SensitivePermissionInfo(
      permission: 'android.permission.READ_MEDIA_VIDEO',
      label: 'Videos',
      whyItMatters: 'Allows reading video files stored in your media library.',
    ),
    SensitivePermissionInfo(
      permission: 'android.permission.READ_MEDIA_AUDIO',
      label: 'Audio Files',
      whyItMatters: 'Allows reading audio recordings and music files on device.',
    ),
  ];

  /// Discovers launcher-visible Android apps and device posture for sequential scanning.
  Future<AppDiscoveryResult> discoverApps() async {
    try {
      final raw = await _channel
          .invokeMethod<Map<Object?, Object?>>('discoverApps')
          .timeout(
            _scanTimeout,
            onTimeout: () => throw const PrivacyScanFailure(
              'Timed out while discovering installed applications.',
            ),
          );
      if (raw == null) {
        throw const PrivacyScanFailure('No discovery data returned.');
      }

      final posture = DevicePosture.fromMap(
        (raw['devicePosture'] as Map<Object?, Object?>?) ?? const {},
      );
      final scope = raw['scanScope'] as String? ??
          'Launcher-visible apps (Android package visibility)';
      final rawApps = (raw['apps'] as List<Object?>?) ?? const [];
      final entries = <AppScanEntry>[];
      for (final item in rawApps) {
        if (item is! Map<Object?, Object?>) continue;
        final pkg = item['packageName'] as String? ?? '';
        if (pkg.isEmpty) continue;
        final rawIcon = item['iconBytes'];
        entries.add(
          AppScanEntry(
            appName: item['appName'] as String? ?? pkg,
            packageName: pkg,
            status: AppScanStatus.waiting,
            iconBytes: rawIcon is Uint8List ? rawIcon : null,
          ),
        );
      }

      return AppDiscoveryResult(
        apps: entries,
        devicePosture: posture,
        scanScope: scope,
      );
    } on MissingPluginException {
      throw const PrivacyScanFailure(
        'Android privacy scanning is only available on an Android device or emulator.',
      );
    } on PlatformException catch (e) {
      throw PrivacyScanFailure(
        e.message ?? 'Failed to discover installed apps (${e.code}).',
      );
    }
  }

  /// Inspects a single package by [packageName] and evaluates its permission risk
  /// off the Flutter main isolate via [Isolate.run].
  Future<AuditedApp> inspectSingleApp(String packageName) async {
    try {
      final raw = await _channel
          .invokeMethod<Map<Object?, Object?>>(
            'inspectSingleApp',
            {'packageName': packageName},
          )
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () => throw PrivacyScanFailure(
              'Timed out inspecting $packageName.',
            ),
          );
      if (raw == null) {
        throw PrivacyScanFailure('No metadata returned for $packageName.');
      }
      final rawIcon = raw['iconBytes'];
      final iconBytes = rawIcon is Uint8List ? rawIcon : null;
      final sanitized = Map<Object?, Object?>.from(raw)..remove('iconBytes');
      final parsed = await Isolate.run(() => parseAuditedApp(sanitized));
      return AuditedApp(
        appName: parsed.appName,
        packageName: parsed.packageName,
        versionName: parsed.versionName,
        isSystemApp: parsed.isSystemApp,
        permissionMetadataAvailable: parsed.permissionMetadataAvailable,
        permissionDetails: parsed.permissionDetails,
        totalRequestedPermissions: parsed.totalRequestedPermissions,
        highestSeverity: parsed.highestSeverity,
        riskRuleSummary: parsed.riskRuleSummary,
        findings: parsed.findings,
        iconBytes: iconBytes,
      );
    } on MissingPluginException {
      throw const PrivacyScanFailure(
        'Android privacy scanning is only available on an Android device or emulator.',
      );
    } on PlatformException catch (e) {
      throw PrivacyScanFailure(
        e.message ?? 'Unable to inspect $packageName (${e.code}).',
      );
    }
  }

  /// Executes a real Android privacy scan via the native `MethodChannel`.
  Future<PrivacyScanReport> runScan() async {
    final stopwatch = Stopwatch()..start();
    try {
      final raw = await _channel
          .invokeMethod<Map<Object?, Object?>>('runPrivacyScan')
          .timeout(
            _scanTimeout,
            onTimeout: () => throw const PrivacyScanFailure(
              'Privacy scan timed out while inspecting installed apps.',
            ),
          );

      if (raw == null) {
        throw const PrivacyScanFailure(
          'Native privacy scan returned no data.',
        );
      }

      stopwatch.stop();
      return buildReportFromRaw(raw, stopwatch.elapsed);
    } on MissingPluginException {
      throw const PrivacyScanFailure(
        'Android privacy scanning is only available on an Android device or emulator.',
      );
    } on PlatformException catch (e) {
      throw PrivacyScanFailure(
        e.message ?? 'Failed to run Android privacy scan (${e.code}).',
      );
    }
  }

  /// Opens the Android System App Info / Permissions screen for [packageName].
  Future<bool> openAppSettings(String packageName) async {
    try {
      final opened = await _channel.invokeMethod<bool>(
        'openAppSettings',
        {'packageName': packageName},
      );
      return opened ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Evaluates raw native scan data into a deterministic [PrivacyScanReport].
  static PrivacyScanReport buildReportFromRaw(
    Map<Object?, Object?> raw,
    Duration elapsed,
  ) {
    final postureMap =
        (raw['devicePosture'] as Map<Object?, Object?>?) ?? const {};
    final posture = DevicePosture.fromMap(postureMap);
    final unavailableCount =
        (raw['unavailablePackageCount'] as num?)?.toInt() ?? 0;
    final scanScope = raw['scanScope'] as String? ??
        'Launcher-visible apps (Android package visibility)';

    final allFindings = <PermissionFinding>[];
    allFindings.addAll(_evaluateDevicePosture(posture));

    final rawApps = (raw['apps'] as List<Object?>?) ?? const [];
    final auditedApps = <AuditedApp>[];

    for (final entry in rawApps) {
      if (entry is! Map<Object?, Object?>) continue;
      final app = parseAuditedApp(entry);
      allFindings.addAll(app.findings);
      auditedApps.add(app);
    }

    auditedApps.sort((a, b) {
      final sevCmp = a.highestSeverity.index.compareTo(b.highestSeverity.index);
      if (sevCmp != 0) return sevCmp;
      return a.appName.toLowerCase().compareTo(b.appName.toLowerCase());
    });

    return PrivacyScanReport(
      apps: auditedApps,
      findings: allFindings,
      devicePosture: posture,
      scanDuration: elapsed,
      completedAt: DateTime.now(),
      scanScope: scanScope,
      unavailablePackageCount: unavailableCount,
    );
  }

  /// Parses a single native app map into an [AuditedApp] with risk evaluation.
  static AuditedApp parseAuditedApp(Map<Object?, Object?> entry) {
    final appName = entry['appName'] as String? ?? 'Unknown App';
    final packageName = entry['packageName'] as String? ?? 'unknown.package';
    final versionName = entry['versionName'] as String? ?? 'Unavailable';
    final isSystemApp = entry['isSystemApp'] as bool? ?? false;
    final metadataAvailable =
        entry['permissionMetadataAvailable'] as bool? ?? true;
    final totalRequested =
        (entry['totalRequestedPermissions'] as num?)?.toInt() ?? 0;

    final grantedSet =
        ((entry['grantedPermissions'] as List<Object?>?) ?? const [])
            .whereType<String>()
            .toSet();
    final deniedSet =
        ((entry['deniedPermissions'] as List<Object?>?) ?? const [])
            .whereType<String>()
            .toSet();

    final details = <AuditedPermissionDetail>[];
    for (final info in sensitiveCatalog) {
      final PermissionGrantStatus status;
      if (!metadataAvailable) {
        status = PermissionGrantStatus.notAvailable;
      } else if (grantedSet.contains(info.permission)) {
        status = PermissionGrantStatus.granted;
      } else if (deniedSet.contains(info.permission)) {
        status = PermissionGrantStatus.denied;
      } else {
        status = PermissionGrantStatus.notRequested;
      }
      details.add(AuditedPermissionDetail(info: info, status: status));
    }

    final appFindings = metadataAvailable
        ? _evaluateAppPermissions(
            appName: appName,
            packageName: packageName,
            isSystemApp: isSystemApp,
            granted: grantedSet,
            grantedSensitive: details
                .where((d) => d.status == PermissionGrantStatus.granted)
                .map((d) => d.info)
                .toList(),
          )
        : const <PermissionFinding>[];

    final highest = _highestSeverity(appFindings);
    final summary = _buildRiskRuleSummary(
      metadataAvailable: metadataAvailable,
      highest: highest,
      findings: appFindings,
      details: details,
    );

    return AuditedApp(
      appName: appName,
      packageName: packageName,
      versionName: versionName,
      isSystemApp: isSystemApp,
      permissionMetadataAvailable: metadataAvailable,
      permissionDetails: details,
      totalRequestedPermissions: totalRequested,
      highestSeverity: highest,
      riskRuleSummary: summary,
      findings: appFindings,
    );
  }

  static String _buildRiskRuleSummary({
    required bool metadataAvailable,
    required RiskSeverity highest,
    required List<PermissionFinding> findings,
    required List<AuditedPermissionDetail> details,
  }) {
    if (!metadataAvailable) {
      return 'Low: Permission metadata is not available from Android PackageManager.';
    }
    if (findings.isNotEmpty) {
      final label = highest == RiskSeverity.high
          ? 'High'
          : (highest == RiskSeverity.medium ? 'Medium' : 'Low');
      final reasons = findings.map((f) => f.title.split(': ').last).join('; ');
      return '$label: Based on granted permissions ($reasons).';
    }
    final deniedCount =
        details.where((d) => d.status == PermissionGrantStatus.denied).length;
    if (deniedCount > 0) {
      return 'Low: No sensitive permissions granted ($deniedCount requested but denied).';
    }
    return 'Low: No tracked sensitive permissions requested or granted.';
  }

  static List<PermissionFinding> _evaluateDevicePosture(DevicePosture posture) {
    final findings = <PermissionFinding>[];
    if (!posture.isDeviceSecure) {
      findings.add(
        const PermissionFinding(
          title: 'Screen Lock Not Configured',
          explanation:
              'No PIN, pattern, password, or biometric lock was detected on this device.',
          recommendation:
              'Enable a screen lock in Android Security settings to protect local app data.',
          severity: RiskSeverity.high,
        ),
      );
    }
    if (posture.adbEnabled) {
      findings.add(
        const PermissionFinding(
          title: 'USB Debugging (ADB) Enabled',
          explanation:
              'USB debugging allows connected computers to inspect or install apps over ADB.',
          recommendation:
              'Turn off USB debugging in Developer Options when not actively developing.',
          severity: RiskSeverity.medium,
        ),
      );
    }
    return findings;
  }

  static List<PermissionFinding> _evaluateAppPermissions({
    required String appName,
    required String packageName,
    required bool isSystemApp,
    required Set<String> granted,
    required List<SensitivePermissionInfo> grantedSensitive,
  }) {
    final findings = <PermissionFinding>[];
    final hasInternet = granted.contains('android.permission.INTERNET');
    final hasBgLocation =
        granted.contains('android.permission.ACCESS_BACKGROUND_LOCATION');
    final hasFineLocation =
        granted.contains('android.permission.ACCESS_FINE_LOCATION');
    final hasCamera = granted.contains('android.permission.CAMERA');
    final hasMic = granted.contains('android.permission.RECORD_AUDIO');
    final hasContacts = granted.contains('android.permission.READ_CONTACTS');

    if (hasBgLocation && hasInternet) {
      findings.add(
        PermissionFinding(
          title: '$appName: Background Location + Network (Granted)',
          explanation:
              'Both Background Location and Internet permissions are granted, allowing location reads while closed and network transmission.',
          recommendation:
              'Change Location permission to "While using the app" unless continuous tracking is needed.',
          severity: RiskSeverity.high,
          packageName: packageName,
          appName: appName,
        ),
      );
    }

    if (!isSystemApp && hasCamera && hasMic && hasFineLocation && hasInternet) {
      findings.add(
        PermissionFinding(
          title: '$appName: Camera + Microphone + GPS + Network (Granted)',
          explanation:
              'All four permissions are granted together. Common in social or communication apps, but represents broad sensor exposure.',
          recommendation:
              'Verify that each granted sensor permission is actively required for features you use.',
          severity: RiskSeverity.high,
          packageName: packageName,
          appName: appName,
        ),
      );
    } else if (hasCamera && hasMic && hasInternet) {
      findings.add(
        PermissionFinding(
          title: '$appName: Camera + Microphone + Network (Granted)',
          explanation:
              'Both Camera and Microphone are granted alongside network access.',
          recommendation:
              'Review Camera and Microphone access in Android App Settings if you only use text features.',
          severity: RiskSeverity.medium,
          packageName: packageName,
          appName: appName,
        ),
      );
    }

    if (hasContacts && hasInternet) {
      findings.add(
        PermissionFinding(
          title: '$appName: Contacts + Network (Granted)',
          explanation:
              'Contacts permission is granted alongside network access.',
          recommendation:
              'Revoke Contacts permission if contact syncing is not needed.',
          severity: RiskSeverity.medium,
          packageName: packageName,
          appName: appName,
        ),
      );
    } else if (hasFineLocation && hasInternet && !hasBgLocation) {
      findings.add(
        PermissionFinding(
          title: '$appName: Precise Location + Network (Granted)',
          explanation:
              'Precise GPS location is granted while active alongside network access.',
          recommendation:
              'Consider switching to Approximate Location if exact GPS is unnecessary.',
          severity: RiskSeverity.medium,
          packageName: packageName,
          appName: appName,
        ),
      );
    }

    if (findings.isEmpty && grantedSensitive.isNotEmpty) {
      final labels = grantedSensitive.map((e) => e.label).join(', ');
      findings.add(
        PermissionFinding(
          title: '$appName: Granted $labels',
          explanation:
              'Granted ${grantedSensitive.length} sensitive permission(s) without High or Medium risk combinations.',
          recommendation:
              'Periodically confirm these granted permissions still match how you use the app.',
          severity: RiskSeverity.low,
          packageName: packageName,
          appName: appName,
        ),
      );
    }

    return findings;
  }

  static RiskSeverity _highestSeverity(List<PermissionFinding> findings) {
    if (findings.any((f) => f.severity == RiskSeverity.high)) {
      return RiskSeverity.high;
    }
    if (findings.any((f) => f.severity == RiskSeverity.medium)) {
      return RiskSeverity.medium;
    }
    return RiskSeverity.low;
  }
}
