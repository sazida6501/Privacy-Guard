import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'privacy_scan_service.dart';

/// Permission state for Android 13+ POST_NOTIFICATIONS.
enum NotificationPermissionStatus {
  granted,
  denied,
  permanentlyDenied;

  static NotificationPermissionStatus fromString(String? raw) {
    switch (raw) {
      case 'granted':
        return NotificationPermissionStatus.granted;
      case 'permanentlyDenied':
        return NotificationPermissionStatus.permanentlyDenied;
      default:
        return NotificationPermissionStatus.denied;
    }
  }
}

/// Payload delivered when the user taps a Privacy Guard notification.
class NotificationTapAction {
  const NotificationTapAction({
    required this.action,
    this.packageName,
    this.appName,
    this.fileName,
  });

  final String action;
  final String? packageName;
  final String? appName;
  final String? fileName;

  static NotificationTapAction? fromMap(Map<Object?, Object?>? map) {
    if (map == null) return null;
    final action = map['action'] as String?;
    if (action == null || action.isEmpty) return null;
    return NotificationTapAction(
      action: action,
      packageName: map['packageName'] as String?,
      appName: map['appName'] as String?,
      fileName: map['fileName'] as String?,
    );
  }
}

/// Real-time Android notification, foreground service, and WorkManager bridge.
class NotificationService {
  NotificationService({MethodChannel? channel})
      : _channel = channel ??
            const MethodChannel('com.privacyguard.app/notifications') {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static final NotificationService instance = NotificationService();

  static const String _askedPrefKey = 'privacy_guard_asked_notifications';
  final MethodChannel _channel;
  final Set<String> _notifiedSessionKeys = <String>{};
  final StreamController<NotificationTapAction> _tapController =
      StreamController<NotificationTapAction>.broadcast();
  bool _rationaleShownThisSession = false;
  bool _platformSupported = true;

  Stream<NotificationTapAction> get onNotificationTap => _tapController.stream;

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onNotificationTapped') {
      final action = NotificationTapAction.fromMap(
        call.arguments as Map<Object?, Object?>?,
      );
      if (action != null) {
        _tapController.add(action);
      }
    }
  }

  /// Clears per-scan deduplication keys when a new scan begins.
  void resetSessionDeduplication() {
    _notifiedSessionKeys.clear();
  }

  Future<NotificationPermissionStatus> getPermissionStatus() async {
    try {
      final status = await _channel
          .invokeMethod<String>('getNotificationPermissionStatus');
      _platformSupported = true;
      return NotificationPermissionStatus.fromString(status);
    } on MissingPluginException {
      _platformSupported = false;
      return NotificationPermissionStatus.denied;
    } catch (_) {
      return NotificationPermissionStatus.denied;
    }
  }

  Future<NotificationPermissionStatus> requestPermission() async {
    try {
      final status = await _channel
          .invokeMethod<String>('requestNotificationPermission');
      return NotificationPermissionStatus.fromString(status);
    } on MissingPluginException {
      return NotificationPermissionStatus.denied;
    } catch (_) {
      return NotificationPermissionStatus.denied;
    }
  }

  Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod<bool>('openNotificationSettings');
    } on MissingPluginException {
      // Ignored in non-Android test environments.
    } catch (_) {
      // Ignored safely.
    }
  }

  /// Checks Android notification permission after login and requests
  /// POST_NOTIFICATIONS on Android 13+ when not yet granted and not previously asked.
  Future<NotificationPermissionStatus> ensurePermissionWithRationale(
    BuildContext context, {
    bool fromSettings = false,
  }) async {
    final current = await getPermissionStatus();
    debugPrint(
      '[PrivacyGuard][Notifications] Status before request: ${current.name} (platformSupported=$_platformSupported, fromSettings=$fromSettings)',
    );
    if (!_platformSupported ||
        current == NotificationPermissionStatus.granted) {
      if (current == NotificationPermissionStatus.granted) {
        debugPrint(
          '[PrivacyGuard][Notifications] Android already has notification permission; skipping popup.',
        );
      }
      return current;
    }

    if (!fromSettings) {
      if (_rationaleShownThisSession || !context.mounted) return current;
      bool askedBefore = false;
      try {
        final prefs = await SharedPreferences.getInstance();
        askedBefore = prefs.getBool(_askedPrefKey) ?? false;
      } catch (_) {}
      if (askedBefore) {
        debugPrint(
          '[PrivacyGuard][Notifications] Previously asked (${current.name}); respecting prior decision on login.',
        );
        return current;
      }
      _rationaleShownThisSession = true;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_askedPrefKey, true);
      } catch (_) {}
    }

    if (current == NotificationPermissionStatus.denied) {
      final updated = await requestPermission();
      debugPrint(
        '[PrivacyGuard][Notifications] Status after runtime request: ${updated.name}',
      );
      if (updated == NotificationPermissionStatus.permanentlyDenied &&
          context.mounted) {
        await _showOpenSettingsDialog(context);
      }
      return updated;
    }

    if (context.mounted) {
      await _showOpenSettingsDialog(context);
    }
    return current;
  }

  Future<void> _showOpenSettingsDialog(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enable Security Notifications'),
        content: const Text(
          'Notifications are permanently denied in Android Settings. Privacy Guard can still run scans, but real-time high-risk alerts and background scan summaries require enabling notifications.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Continue Without'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              openNotificationSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  Future<bool> _canDeliverNotifications() async {
    final status = await getPermissionStatus();
    if (!_platformSupported) return true;
    if (status == NotificationPermissionStatus.granted) return true;
    debugPrint(
      '[PrivacyGuard][Notifications] Blocked local notification delivery because status=${status.name}.',
    );
    return false;
  }

  Future<void> startForegroundScan({
    required String title,
    required String body,
    required int max,
  }) async {
    if (!await _canDeliverNotifications()) return;
    try {
      await _channel.invokeMethod<bool>('startForegroundScan', {
        'title': title,
        'body': body,
        'max': max,
      });
    } on MissingPluginException {
      // No-op in widget tests.
    } catch (_) {
      // Keep scanning even if foreground service cannot start.
    }
  }

  Future<void> updateForegroundScan({
    required String title,
    required String body,
    required int progress,
    required int max,
  }) async {
    try {
      await _channel.invokeMethod<bool>('updateForegroundScan', {
        'title': title,
        'body': body,
        'progress': progress,
        'max': max,
      });
    } on MissingPluginException {
      // No-op in widget tests.
    } catch (_) {}
  }

  Future<void> stopForegroundScan() async {
    try {
      await _channel.invokeMethod<bool>('stopForegroundScan');
    } on MissingPluginException {
      // No-op in widget tests.
    } catch (_) {}
  }

  /// Sends a deduplicated High or Medium risk notification for a confirmed finding.
  Future<bool> notifyAppRisk(AuditedApp app) async {
    if (app.highestSeverity == RiskSeverity.low) return false;
    final severityName = app.highestSeverity.name;
    final key = 'app:$severityName:${app.packageName}';
    if (!_notifiedSessionKeys.add(key)) return false;
    if (!await _canDeliverNotifications()) return false;

    try {
      await _channel.invokeMethod<bool>('showRiskNotification', {
        'packageName': app.packageName,
        'appName': app.appName,
        'severity': severityName,
        'summary': app.riskRuleSummary,
      });
      return true;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Sends a deduplicated notification when a local file has suspicious findings.
  Future<bool> notifyFileAlert({
    required String fileName,
    required RiskSeverity severity,
    required int findingCount,
  }) async {
    if (findingCount <= 0) return false;
    final key = 'file:${severity.name}:$fileName';
    if (!_notifiedSessionKeys.add(key)) return false;
    if (!await _canDeliverNotifications()) return false;

    try {
      await _channel.invokeMethod<bool>('showFileAlertNotification', {
        'fileName': fileName,
        'severity': severity.name,
        'findingCount': findingCount,
      });
      return true;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> notifyScanComplete({
    required int totalApps,
    required int highCount,
    required int mediumCount,
    required int lowCount,
    int totalFiles = 0,
  }) async {
    if (!await _canDeliverNotifications()) return;
    try {
      await _channel.invokeMethod<bool>('showScanCompleteNotification', {
        'totalApps': totalApps,
        'highCount': highCount,
        'mediumCount': mediumCount,
        'lowCount': lowCount,
        'totalFiles': totalFiles,
      });
    } on MissingPluginException {
      // No-op in widget tests.
    } catch (_) {}
  }

  Future<void> scheduleBackgroundScan({int intervalHours = 12}) async {
    if (!await _canDeliverNotifications()) return;
    try {
      await _channel.invokeMethod<bool>('scheduleBackgroundScan', {
        'intervalHours': intervalHours,
      });
    } on MissingPluginException {
      // No-op in widget tests.
    } catch (_) {}
  }

  Future<void> cancelBackgroundScan() async {
    try {
      await _channel.invokeMethod<bool>('cancelBackgroundScan');
    } on MissingPluginException {
      // No-op in widget tests.
    } catch (_) {}
  }

  Future<void> runOneTimeBackgroundScanNow() async {
    if (!await _canDeliverNotifications()) return;
    try {
      await _channel.invokeMethod<bool>('runOneTimeBackgroundScanNow');
    } on MissingPluginException {
      // No-op in widget tests.
    } catch (_) {}
  }

  Future<bool> isBackgroundScanEnabled() async {
    try {
      return (await _channel.invokeMethod<bool>('isBackgroundScanEnabled')) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<NotificationTapAction?> getInitialNotificationAction() async {
    try {
      final raw = await _channel
          .invokeMethod<Map<Object?, Object?>>('getInitialNotificationAction');
      return NotificationTapAction.fromMap(raw);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
