import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/services/auth_service.dart';
import 'package:flutter_application_1/services/notification_service.dart';
import 'package:flutter_application_1/services/theme_controller.dart';
import 'package:flutter_application_1/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'ensurePermissionWithRationale skips dialog when already granted',
      (tester) async {
    const channel = MethodChannel('com.privacyguard.app/notifications_test_1');
    var requestCalls = 0;

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        if (call.method == 'getNotificationPermissionStatus') {
          return 'granted';
        }
        if (call.method == 'requestNotificationPermission') {
          requestCalls++;
          return 'granted';
        }
        return null;
      },
    );

    final service = NotificationService(channel: channel);
    late BuildContext capturedContext;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Builder(
          builder: (context) {
            capturedContext = context;
            return const Scaffold(body: Text('Home'));
          },
        ),
      ),
    );

    final status = await service.ensurePermissionWithRationale(capturedContext);
    await tester.pumpAndSettle();

    expect(status, NotificationPermissionStatus.granted);
    expect(requestCalls, 0);
    expect(find.text('Real-Time Security Alerts'), findsNothing);
  });

  testWidgets(
      'ensurePermissionWithRationale requests once on denied and opens settings on permanentlyDenied',
      (tester) async {
    const channelDenied =
        MethodChannel('com.privacyguard.app/notifications_test_2');
    var requestCalls = 0;

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channelDenied,
      (call) async {
        if (call.method == 'getNotificationPermissionStatus') {
          return 'denied';
        }
        if (call.method == 'requestNotificationPermission') {
          requestCalls++;
          return 'denied';
        }
        return null;
      },
    );

    final deniedService = NotificationService(channel: channelDenied);
    late BuildContext ctx1;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Builder(
          builder: (context) {
            ctx1 = context;
            return const Scaffold(body: Text('Home'));
          },
        ),
      ),
    );

    final future = deniedService.ensurePermissionWithRationale(ctx1);
    await tester.pumpAndSettle();

    expect(await future, NotificationPermissionStatus.denied);
    expect(requestCalls, 1);

    // Calling again in the same session must not re-prompt.
    await deniedService.ensurePermissionWithRationale(ctx1);
    await tester.pumpAndSettle();
    expect(requestCalls, 1);

    // Simulating app reopen / re-login (new NotificationService instance)
    // must still respect the user's prior decision and not re-prompt.
    final reopenedService = NotificationService(channel: channelDenied);
    await reopenedService.ensurePermissionWithRationale(ctx1);
    await tester.pumpAndSettle();
    expect(requestCalls, 1);

    // Notifications and background scan scheduling must not run when denied.
    var riskShowCalls = 0;
    var scheduleCalls = 0;
    const channelBlocked =
        MethodChannel('com.privacyguard.app/notifications_test_blocked');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channelBlocked,
      (call) async {
        if (call.method == 'getNotificationPermissionStatus') {
          return 'denied';
        }
        if (call.method == 'showRiskNotification') {
          riskShowCalls++;
          return true;
        }
        if (call.method == 'scheduleBackgroundScan') {
          scheduleCalls++;
          return true;
        }
        return null;
      },
    );
    final blockedService = NotificationService(channel: channelBlocked);
    await blockedService.notifyScanComplete(
      totalApps: 5,
      highCount: 1,
      mediumCount: 0,
      lowCount: 4,
      totalFiles: 0,
    );
    await blockedService.scheduleBackgroundScan();
    expect(riskShowCalls, 0);
    expect(scheduleCalls, 0);

    // Permanently denied offers Open Settings.
    const channelPermDenied =
        MethodChannel('com.privacyguard.app/notifications_test_3');
    var openedSettings = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channelPermDenied,
      (call) async {
        if (call.method == 'getNotificationPermissionStatus') {
          return 'permanentlyDenied';
        }
        if (call.method == 'openNotificationSettings') {
          openedSettings = true;
          return true;
        }
        return null;
      },
    );

    final permDeniedService = NotificationService(channel: channelPermDenied);
    final future2 = permDeniedService.ensurePermissionWithRationale(
      ctx1,
      fromSettings: true,
    );
    await tester.pumpAndSettle();

    expect(find.text('Enable Security Notifications'), findsOneWidget);
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();

    expect(await future2, NotificationPermissionStatus.permanentlyDenied);
    expect(openedSettings, isTrue);
  });

  testWidgets(
      'DashboardScreen checks notification permission once after authenticated entry',
      (tester) async {
    const channel = MethodChannel('com.privacyguard.app/notifications_test_4');
    var statusChecks = 0;

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        if (call.method == 'getNotificationPermissionStatus') {
          statusChecks++;
          return 'granted';
        }
        return null;
      },
    );

    final service = NotificationService(channel: channel);
    final themeController = ThemeController();
    final authService = AuthService(isFirebaseConfigured: false);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: DashboardScreen(
          themeController: themeController,
          authService: authService,
          notificationService: service,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(statusChecks, 1);

    // Switching tabs must not re-request notification permission.
    await tester.tap(find.text('Permissions').last);
    await tester.pumpAndSettle();
    expect(statusChecks, 1);
  });
}
