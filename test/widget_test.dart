import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/screens/behavior_predictor_screen.dart';
import 'package:flutter_application_1/screens/security_scan_screen.dart';
import 'package:flutter_application_1/services/auth_service.dart';
import 'package:flutter_application_1/services/document_scan_service.dart';
import 'package:flutter_application_1/services/dynamic_island_controller.dart';
import 'package:flutter_application_1/services/ml_prediction_service.dart';
import 'package:flutter_application_1/services/notification_service.dart';
import 'package:flutter_application_1/services/privacy_scan_service.dart';
import 'package:flutter_application_1/services/theme_controller.dart';
import 'package:flutter_application_1/widgets/dynamic_island.dart';
import 'package:flutter_application_1/widgets/ml_shap_charts.dart';

void main() {
  const auditChannel =
      MethodChannel('com.privacyguard.app/privacy_audit');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(auditChannel, (call) async {
      if (call.method == 'discoverApps') {
        return {
          'apps': [
            {
              'appName': 'Sample Maps',
              'packageName': 'com.sample.maps',
              'iconBytes': null,
            },
            {
              'appName': 'Sample Chat',
              'packageName': 'com.sample.chat',
              'iconBytes': null,
            },
          ],
          'scanScope': 'Launcher-visible apps (Android package visibility)',
          'devicePosture': {
            'isDeviceSecure': true,
            'adbEnabled': false,
            'developerOptionsEnabled': false,
            'securityPatch': '2026-12-05',
            'androidVersion': '15',
            'sdkInt': 35,
          },
        };
      }
      if (call.method == 'inspectSingleApp') {
        final args = call.arguments as Map<Object?, Object?>?;
        final pkg = args?['packageName'] as String?;
        if (pkg == 'com.sample.maps') {
          return {
            'appName': 'Sample Maps',
            'packageName': 'com.sample.maps',
            'versionName': '2.1.0',
            'isSystemApp': false,
            'permissionMetadataAvailable': true,
            'totalRequestedPermissions': 10,
            'grantedPermissions': [
              'android.permission.ACCESS_BACKGROUND_LOCATION',
              'android.permission.INTERNET',
            ],
            'deniedPermissions': [
              'android.permission.CAMERA',
            ],
          };
        }
        return {
          'appName': 'Sample Chat',
          'packageName': 'com.sample.chat',
          'versionName': '1.0.4',
          'isSystemApp': false,
          'permissionMetadataAvailable': true,
          'totalRequestedPermissions': 8,
          'grantedPermissions': [
            'android.permission.CAMERA',
            'android.permission.RECORD_AUDIO',
            'android.permission.INTERNET',
          ],
          'deniedPermissions': <String>[],
        };
      }
      if (call.method == 'pickFiles') {
        return [
          {
            'uri': 'content://doc/report.pdf',
            'name': 'report.pdf',
            'mimeType': 'application/pdf',
            'sizeBytes': 1200,
          },
          {
            'uri': 'content://doc/scan.png',
            'name': 'scan.png',
            'mimeType': 'image/png',
            'sizeBytes': 2400,
          },
          {
            'uri': 'content://doc/locked.pdf',
            'name': 'locked.pdf',
            'mimeType': 'application/pdf',
            'sizeBytes': 3000,
          },
          {
            'uri': 'content://doc/archive.zip',
            'name': 'archive.zip',
            'mimeType': 'application/zip',
            'sizeBytes': 5000,
          },
          {
            'uri': 'content://doc/huge.pdf',
            'name': 'huge.pdf',
            'mimeType': 'application/pdf',
            'sizeBytes': 30 * 1024 * 1024,
          },
        ];
      }
      if (call.method == 'requestStoragePermission') {
        return true;
      }
      if (call.method == 'discoverSharedFiles') {
        return {
          'files': [
            {
              'uri': 'content://media/external/file/1',
              'name': 'contract.docx',
              'relativePath': 'Download/',
              'mimeType':
                  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
              'sizeBytes': 4500,
            },
            {
              'uri': 'content://media/external/file/1',
              'name': 'contract.docx',
              'relativePath': 'Download/',
              'mimeType':
                  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
              'sizeBytes': 4500,
            },
          ],
          'inaccessibleCount': 0,
        };
      }
      if (call.method == 'scanDocumentUri') {
        final args = call.arguments as Map<Object?, Object?>?;
        final uri = args?['uri'] as String? ?? '';
        if (uri.endsWith('file/1')) {
          return {
            'uri': uri,
            'name': 'contract.docx',
            'fileType': 'docx',
            'status': 'completed',
            'error': null,
            'extractedText': 'Confidential email alice@example.com',
            'usedOcr': false,
          };
        }
        if (uri.endsWith('report.pdf')) {
          return {
            'uri': uri,
            'name': 'report.pdf',
            'fileType': 'pdf',
            'status': 'completed',
            'error': null,
            'extractedText': 'Visit http://192.168.1.10/login.apk for update.',
            'usedOcr': false,
          };
        }
        if (uri.endsWith('scan.png')) {
          return {
            'uri': uri,
            'name': 'scan.png',
            'fileType': 'png',
            'status': 'completed',
            'error': null,
            'extractedText': 'Contact alice@example.com for details.',
            'usedOcr': true,
          };
        }
        if (uri.endsWith('locked.pdf')) {
          return {
            'uri': uri,
            'name': 'locked.pdf',
            'fileType': 'pdf',
            'status': 'encrypted',
            'error': 'Password-protected PDF cannot be read.',
            'extractedText': '',
            'usedOcr': false,
          };
        }
        if (uri.endsWith('archive.zip')) {
          return {
            'uri': uri,
            'name': 'archive.zip',
            'fileType': 'zip',
            'status': 'unsupported',
            'error': 'Unsupported format.',
            'extractedText': '',
            'usedOcr': false,
          };
        }
        return {
          'uri': uri,
          'name': 'huge.pdf',
          'fileType': 'pdf',
          'status': 'failed',
          'error': 'File exceeds 25 MB local scan limit.',
          'extractedText': '',
          'usedOcr': false,
        };
      }
      if (call.method == 'runPrivacyScan') {
        return {
          'apps': [
            {
              'appName': 'Sample Maps',
              'packageName': 'com.sample.maps',
              'versionName': '2.1.0',
              'isSystemApp': false,
              'totalRequestedPermissions': 10,
              'grantedPermissions': [
                'android.permission.ACCESS_BACKGROUND_LOCATION',
                'android.permission.INTERNET',
              ],
              'deniedPermissions': [
                'android.permission.CAMERA',
              ],
            },
            {
              'appName': 'Sample Chat',
              'packageName': 'com.sample.chat',
              'versionName': '1.0.4',
              'isSystemApp': false,
              'totalRequestedPermissions': 8,
              'grantedPermissions': [
                'android.permission.CAMERA',
                'android.permission.RECORD_AUDIO',
                'android.permission.INTERNET',
              ],
              'deniedPermissions': <String>[],
            },
          ],
          'unavailablePackageCount': 0,
          'scanScope': 'Launcher-visible apps (Android package visibility)',
          'devicePosture': {
            'isDeviceSecure': true,
            'adbEnabled': false,
            'developerOptionsEnabled': false,
            'securityPatch': '2026-12-05',
            'androidVersion': '15',
            'sdkInt': 35,
          },
        };
      }
      if (call.method == 'openAppSettings') {
        return true;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(auditChannel, null);
  });

  test('PrivacyScanService evaluates risky permission combinations accurately',
      () {
    final report = PrivacyScanService.buildReportFromRaw(
      {
        'apps': [
          {
            'appName': 'Tracker App',
            'packageName': 'com.test.tracker',
            'versionName': '1.0',
            'isSystemApp': false,
            'totalRequestedPermissions': 5,
            'grantedPermissions': [
              'android.permission.ACCESS_BACKGROUND_LOCATION',
              'android.permission.INTERNET',
            ],
          },
          {
            'appName': 'Gallery App',
            'packageName': 'com.test.gallery',
            'versionName': '1.2',
            'isSystemApp': false,
            'totalRequestedPermissions': 3,
            'grantedPermissions': [
              'android.permission.READ_MEDIA_IMAGES',
            ],
          },
        ],
        'unavailablePackageCount': 1,
        'devicePosture': {
          'isDeviceSecure': false,
          'adbEnabled': true,
          'developerOptionsEnabled': true,
          'securityPatch': '2026-12-05',
          'androidVersion': '15',
          'sdkInt': 35,
        },
      },
      const Duration(milliseconds: 240),
    );

    expect(report.apps.length, 2);
    expect(report.unavailablePackageCount, 1);
    expect(report.highCount, 2);
    expect(report.mediumCount, 1);
    expect(report.lowCount, 1);
  });

  test(
      'Requested-but-denied permissions are marked Denied and never trigger High/Medium risk',
      () {
    final report = PrivacyScanService.buildReportFromRaw(
      {
        'apps': [
          {
            'appName': 'Denied Location App',
            'packageName': 'com.test.denied',
            'versionName': '1.0',
            'isSystemApp': false,
            'permissionMetadataAvailable': true,
            'totalRequestedPermissions': 4,
            'grantedPermissions': [
              'android.permission.INTERNET',
            ],
            'deniedPermissions': [
              'android.permission.ACCESS_BACKGROUND_LOCATION',
              'android.permission.RECORD_AUDIO',
            ],
          },
          {
            'appName': 'Unavailable Meta App',
            'packageName': 'com.test.unavailable',
            'versionName': '1.0',
            'isSystemApp': true,
            'permissionMetadataAvailable': false,
            'totalRequestedPermissions': 0,
            'grantedPermissions': <String>[],
            'deniedPermissions': <String>[],
          },
        ],
        'unavailablePackageCount': 0,
        'devicePosture': {
          'isDeviceSecure': true,
          'adbEnabled': false,
          'developerOptionsEnabled': false,
          'securityPatch': '2026-12-05',
          'androidVersion': '15',
          'sdkInt': 35,
        },
      },
      const Duration(milliseconds: 120),
    );

    expect(report.highCount, 0);
    expect(report.mediumCount, 0);
    expect(report.lowCount, 0);

    final deniedApp = report.apps.firstWhere(
      (a) => a.packageName == 'com.test.denied',
    );
    expect(deniedApp.highestSeverity, RiskSeverity.low);
    expect(deniedApp.grantedPermissions, isEmpty);
    expect(deniedApp.deniedPermissions.length, 2);
    expect(deniedApp.riskRuleSummary, contains('2 requested but denied'));

    final cameraDetail = deniedApp.permissionDetails.firstWhere(
      (d) => d.info.permission == 'android.permission.CAMERA',
    );
    expect(cameraDetail.status, PermissionGrantStatus.notRequested);

    final unavailableApp = report.apps.firstWhere(
      (a) => a.packageName == 'com.test.unavailable',
    );
    expect(
      unavailableApp.permissionDetails.first.status,
      PermissionGrantStatus.notAvailable,
    );
  });

  testWidgets(
      'Unauthenticated AuthGate shows WelcomeScreen and validates auth forms',
      (WidgetTester tester) async {
    final themeController = ThemeController();
    final authService = AuthService(
      isFirebaseConfigured: false,
      setupError: 'Firebase not configured in test.',
    );

    await tester.pumpWidget(
      PrivacyGuardApp(
        themeController: themeController,
        authService: authService,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Privacy Overview'), findsNothing);

    await tester.ensureVisible(find.text('Sign In'));
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
    await tester.pumpAndSettle();
    expect(find.text('Email is required.'), findsOneWidget);
    expect(find.text('Password is required.'), findsOneWidget);

    await tester.tap(find.text('Forgot Password?'));
    await tester.pumpAndSettle();
    expect(find.text('Forgot your password?'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create Account'));
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    expect(find.text('Create your Guardian account'), findsOneWidget);
  });

  testWidgets('ThemeController persists Dark, Light, and System modes',
      (WidgetTester tester) async {
    final controller = ThemeController();
    await controller.loadThemeMode();
    expect(controller.themeMode, ThemeMode.dark);

    await controller.setThemeMode(ThemeMode.light);
    expect(controller.themeMode, ThemeMode.light);

    final reloaded = ThemeController();
    await reloaded.loadThemeMode();
    expect(reloaded.themeMode, ThemeMode.light);

    await reloaded.setThemeMode(ThemeMode.system);
    expect(reloaded.themeMode, ThemeMode.system);
  });

  testWidgets(
      'Dashboard renders all 5 tabs, runs PrivacyScanService, and switches themes',
      (WidgetTester tester) async {
    final themeController = ThemeController();
    final authService = AuthService(isFirebaseConfigured: false);

    await tester.pumpWidget(
      PrivacyGuardApp(
        themeController: themeController,
        authService: authService,
        homeOverride: DashboardScreen(
          themeController: themeController,
          authService: authService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Privacy Guard'), findsOneWidget);
    expect(find.text('Welcome back, Guardian'), findsOneWidget);

    await tester.tap(find.text('Permissions').last);
    await tester.pumpAndSettle();
    expect(find.text('Permission Categories'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'High Risk'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 3 categories'), findsOneWidget);

    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();

    // Test Full Device Scan (Apps + Shared-Storage DOCX with deduplication).
    await tester.tap(find.widgetWithText(FilledButton, 'Full Device Scan'));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('Full Device Scan Complete').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.text('Full Device Scan Complete'), findsOneWidget);
    expect(find.text('3 of 3 accessible items scanned'), findsOneWidget);

    // Verify 4-state Apps scanner: State 1 (Ready to scan / No applications scanned yet)
    await tester.tap(find.text('Apps').first);
    await tester.pumpAndSettle();
    expect(find.text('Ready to scan'), findsOneWidget);
    expect(find.text('No applications scanned yet'), findsOneWidget);
    await tester.tap(find.text('Start Scan'));
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('Restart Scan').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.text('App Scan Complete'), findsWidgets);
    expect(find.textContaining('2 applications scanned'), findsWidgets);
    expect(find.text('Final Risk Summary'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('High Risk'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('High Risk'), findsOneWidget);
    expect(find.text('Medium Risk'), findsOneWidget);
    expect(find.text('Low Risk'), findsOneWidget);

    // Tap High Risk category -> open category list -> tap app -> open detail report
    await tester.ensureVisible(find.text('High Risk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('High Risk'));
    await tester.pumpAndSettle();
    expect(find.text('Sample Maps'), findsOneWidget);
    await tester.tap(find.text('Sample Maps'));
    await tester.pumpAndSettle();
    expect(find.text('Risk Assessment Rationale'), findsOneWidget);
    expect(find.text('Available Declared Permissions'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Open App Settings'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Open App Settings'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Completed Applications'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Completed Applications'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Sample Maps'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(ListView).first, const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sample Maps'));
    await tester.pumpAndSettle();
    expect(find.text('Granted'), findsWidgets);
    expect(find.text('Denied'), findsWidgets);
    expect(find.text('Not requested'), findsWidgets);

    // Switch to Files scanner and test PDF, OCR, encrypted, unsupported, and large files.
    await tester.scrollUntilVisible(
      find.text('Files'),
      -250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Files'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan Selected Files'));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('5 of 5 files scanned').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.text('5 of 5 files scanned'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Completed (OCR)'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Completed (OCR)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Encrypted'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Encrypted'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Unsupported'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Unsupported'), findsOneWidget);

    await tester.tap(find.text('Tips'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy Best Practices'), findsOneWidget);

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(themeController.themeMode, ThemeMode.light);
    // Let the Dynamic Island's 4-second completion timer settle cleanly.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'BehaviorPredictorScreen connects to Flask API, loads metrics, and displays SHAP prediction',
      (WidgetTester tester) async {
    final mockClient = MockClient((request) async {
      if (request.url.path == '/health') {
        return http.Response(
          jsonEncode({'status': 'ok', 'models_ready': true}),
          200,
        );
      }
      if (request.url.path == '/metrics') {
        return http.Response(
          jsonEncode({
            'experiment_note': 'Exploratory experiment',
            'dataset_file': 'AnonymityPoll.csv',
            'final_sample_size': 784,
            'primary_model': 'Logistic Regression',
            'shap_explainer': 'LinearExplainer',
            'decision_threshold': 0.52,
            'baseline': {
              'model': 'Majority-Class Baseline',
              'accuracy': 0.8344,
              'balanced_accuracy': 0.5,
              'precision': 0.0,
              'recall': 0.0,
              'f1_score': 0.0,
              'roc_auc': 0.5,
            },
            'models': [
              {
                'model': 'Logistic Regression',
                'accuracy': 0.7006,
                'balanced_accuracy': 0.6356,
                'precision': 0.2857,
                'recall': 0.5385,
                'f1_score': 0.3733,
                'roc_auc': 0.7058,
              },
            ],
            'global_shap_importance': [
              {'feature': 'Worry.About.Info', 'mean_abs_shap': 0.28975},
            ],
          }),
          200,
        );
      }
      if (request.url.path == '/predict') {
        return http.Response(
          jsonEncode({
            'model': 'Logistic Regression',
            'shap_explainer': 'LinearExplainer',
            'decision_threshold': 0.52,
            'predicted_class': 1,
            'protection_probability': 0.6842,
            'label': 'Likely to Mask Identity',
            'shap_contributions': [
              {'feature': 'Worry.About.Info', 'shap_value': 0.3412},
              {'feature': 'Age', 'shap_value': -0.1205},
            ],
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    final predictionService = MlPredictionService(
      client: mockClient,
      baseUrl: 'http://127.0.0.1:5000',
    );
    final themeController = ThemeController();
    final authService = AuthService(isFirebaseConfigured: false);

    await tester.pumpWidget(
      PrivacyGuardApp(
        themeController: themeController,
        authService: authService,
        homeOverride: DashboardScreen(
          themeController: themeController,
          authService: authService,
          predictionService: predictionService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('View Prediction Results'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Research Predictions'), findsOneWidget);
    expect(find.text('Research Behavior Predictor'), findsOneWidget);
    expect(
      find.text('ML-powered Privacy Protection Analysis'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('View Prediction Results'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Prediction Results'));
    await tester.pumpAndSettle();

    expect(find.text('Connected'), findsOneWidget);

    final predictorScrollable = find
        .descendant(
          of: find.byType(BehaviorPredictorScreen),
          matching: find.byType(Scrollable),
        )
        .first;

    await tester.scrollUntilVisible(
      find.text('Predict Identity-Masking Behavior'),
      250,
      scrollable: predictorScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Predict Identity-Masking Behavior'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Likely to Mask Identity'),
      250,
      scrollable: predictorScrollable,
    );
    expect(find.text('Likely to Mask Identity'), findsOneWidget);
    expect(find.text('Class 1'), findsOneWidget);
    expect(find.text('+0.3412'), findsOneWidget);
    expect(find.text('-0.1205'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('7-Model Evaluation Comparison'),
      250,
      scrollable: predictorScrollable,
    );
    expect(find.text('7-Model Evaluation Comparison'), findsOneWidget);
  });

  test('DocumentScanService detects suspicious URLs, masked PII, and scripts', () {
    final findings = DocumentScanService.analyzeTextContent(
      'Download http://192.168.1.50/app.apk or email test@example.com '
      'with SSN 123-45-6789 and <script>alert(1)</script>',
    );
    expect(findings.any((f) => f.category == 'Suspicious URL'), isTrue);
    expect(findings.any((f) => f.category == 'Personal Contact Data'), isTrue);
    expect(findings.any((f) => f.category == 'Potential Sensitive ID'), isTrue);
    expect(
      findings.any((f) => f.category == 'Suspicious Script Pattern'),
      isTrue,
    );
    // Ensure SSN is masked in matchedSample
    final ssnFinding =
        findings.firstWhere((f) => f.category == 'Potential Sensitive ID');
    expect(ssnFinding.matchedSample, '***-**-6789');
  });

  testWidgets('SecurityScanScreen handles empty app list and restart cleanly',
      (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(auditChannel, (call) async {
      if (call.method == 'discoverApps') {
        return {
          'apps': <Object?>[],
          'scanScope': 'Launcher-visible apps',
          'devicePosture': {
            'isDeviceSecure': true,
            'adbEnabled': false,
            'developerOptionsEnabled': false,
            'securityPatch': '2026-12-05',
            'androidVersion': '15',
            'sdkInt': 35,
          },
        };
      }
      return null;
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SecurityScanScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apps').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Scan'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'No launcher-visible applications were discovered under Android package visibility.',
      ),
      findsOneWidget,
    );
    expect(find.text('Restart Scan'), findsOneWidget);
  });

  testWidgets('Responsive layout renders without overflow on compact Android phone',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final themeController = ThemeController();
    final authService = AuthService(isFirebaseConfigured: false);

    await tester.pumpWidget(
      PrivacyGuardApp(
        themeController: themeController,
        authService: authService,
        homeOverride: DashboardScreen(
          themeController: themeController,
          authService: authService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in ['Permissions', 'Scan', 'Tips', 'Settings']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
      'DynamicIslandOverlay displays startup, expands/collapses on tap, and tracks live activity',
      (WidgetTester tester) async {
    final island = DynamicIslandController();
    addTearDown(island.dispose);
    final themeController = ThemeController();
    final authService = AuthService(isFirebaseConfigured: false);

    await tester.pumpWidget(
      PrivacyGuardApp(
        themeController: themeController,
        authService: authService,
        islandController: island,
        homeOverride: DashboardScreen(
          themeController: themeController,
          authService: authService,
        ),
      ),
    );

    // Hidden initially on app startup and idle dashboard
    await tester.pump();
    expect(find.byType(DynamicIslandOverlay), findsOneWidget);
    expect(island.isVisible, isFalse);
    expect(find.text('Privacy Guard Active'), findsNothing);
    expect(find.text('Shield Active'), findsNothing);

    // Appears smoothly when an active scan starts
    island.updateActivity(
      title: 'Scanning Sample Maps',
      subtitle: '1 of 22',
      progress: 0.5,
    );
    await tester.pumpAndSettle();
    expect(island.isVisible, isTrue);
    expect(island.isExpanded, isTrue);
    expect(find.text('Scanning Sample Maps'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);

    // Tap collapses and expands while scan is active
    final pillFinder = find.descendant(
      of: find.byType(DynamicIslandOverlay),
      matching: find.byType(GestureDetector),
    );
    await tester.tap(pillFinder);
    await tester.pumpAndSettle();
    expect(island.isExpanded, isFalse);

    await tester.tap(pillFinder);
    await tester.pumpAndSettle();
    expect(island.isExpanded, isTrue);

    // Hides immediately on completion, error, or cancellation
    island.showCompleted(
      title: 'App Scan Complete',
      subtitle: '22 apps · 1H · 2M · 19L',
    );
    await tester.pumpAndSettle();
    expect(island.isVisible, isFalse);
    expect(find.text('App Scan Complete'), findsNothing);

    island.updateActivity(title: 'Scanning Docs', subtitle: '1 of 3');
    await tester.pumpAndSettle();
    expect(island.isVisible, isTrue);
    island.showError(title: 'Scan Failed', subtitle: 'Error');
    await tester.pumpAndSettle();
    expect(island.isVisible, isFalse);

    island.updateActivity(title: 'Scanning Apps', subtitle: '1 of 5');
    await tester.pumpAndSettle();
    expect(island.isVisible, isTrue);
    island.returnToIdle();
    await tester.pumpAndSettle();
    expect(island.isVisible, isFalse);
    expect(
      find.descendant(
        of: find.byType(DynamicIslandOverlay),
        matching: find.text('Shield Active'),
      ),
      findsNothing,
    );
  });

  testWidgets(
      'App Scanner executes strictly one app at a time and updates Dynamic Island sequentially',
      (WidgetTester tester) async {
    final c1 = Completer<AuditedApp>();
    final c2 = Completer<AuditedApp>();
    final startedPackages = <String>[];

    final service = _StrictSequentialScanService(
      onInspect: (pkg) {
        startedPackages.add(pkg);
        return pkg == 'com.app.one' ? c1.future : c2.future;
      },
    );

    final island = DynamicIslandController.instance;
    island.returnToIdle();

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => Stack(
          children: [
            ?child,
            DynamicIslandOverlay(controller: island),
          ],
        ),
        home: Scaffold(
          appBar: AppBar(title: const Text('Security Scan')),
          body: SecurityScanScreen(scanService: service),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apps').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Scan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));

    // App 1 is scanning; App 2 has NOT started yet.
    expect(startedPackages, ['com.app.one']);
    expect(find.text('Scanning App One'), findsOneWidget);
    expect(find.text('Completed Applications'), findsNothing);
    expect(find.text('Waiting Applications'), findsOneWidget);

    // Finish App 1 -> Completed list grows to 1, and only now does App 2 begin.
    c1.complete(_StrictSequentialScanService.buildAudited('App One', 'com.app.one'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));

    expect(startedPackages, ['com.app.one', 'com.app.two']);
    expect(find.text('Completed Applications'), findsOneWidget);
    expect(find.text('1 scanned'), findsOneWidget);
    expect(find.text('Scanning App Two'), findsOneWidget);

    // Finish App 2 -> Completed list grows to 2, scan completes.
    c2.complete(_StrictSequentialScanService.buildAudited('App Two', 'com.app.two'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
      if (find.text('Restart Scan').evaluate().isNotEmpty) break;
    }
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.text('App Scan Complete'), findsWidgets);
    expect(find.text('High Risk'), findsOneWidget);
    expect(find.text('Medium Risk'), findsOneWidget);
    expect(find.text('Low Risk'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('2 scanned'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('2 scanned'), findsOneWidget);
  });

  _registerNotificationTests();
}

class _StrictSequentialScanService extends PrivacyScanService {
  _StrictSequentialScanService({required this.onInspect});

  final Future<AuditedApp> Function(String packageName) onInspect;

  @override
  Future<AppDiscoveryResult> discoverApps() async {
    return AppDiscoveryResult(
      apps: const [
        AppScanEntry(
          appName: 'App One',
          packageName: 'com.app.one',
          status: AppScanStatus.waiting,
        ),
        AppScanEntry(
          appName: 'App Two',
          packageName: 'com.app.two',
          status: AppScanStatus.waiting,
        ),
      ],
      devicePosture: const DevicePosture(
        isDeviceSecure: true,
        adbEnabled: false,
        developerOptionsEnabled: false,
        securityPatch: '2026-01-01',
        androidVersion: '15',
        sdkInt: 35,
      ),
      scanScope: 'Test sequential scope',
    );
  }

  @override
  Future<AuditedApp> inspectSingleApp(String packageName) => onInspect(packageName);

  static AuditedApp buildAudited(String name, String pkg) {
    return AuditedApp(
      appName: name,
      packageName: pkg,
      versionName: '1.0.0',
      isSystemApp: false,
      permissionMetadataAvailable: true,
      permissionDetails: const [],
      totalRequestedPermissions: 0,
      highestSeverity: RiskSeverity.low,
      riskRuleSummary: 'No granted sensitive permissions observed.',
      findings: const [],
    );
  }
}

void _registerNotificationTests() {
  test('NotificationService tracks permission states and prevents duplicate alerts',
      () async {
    const channel = MethodChannel('com.privacyguard.app/notifications_test');
    final recorded = <MethodCall>[];
    var permissionState = 'denied';

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      recorded.add(call);
      switch (call.method) {
        case 'getNotificationPermissionStatus':
          return permissionState;
        case 'requestNotificationPermission':
          permissionState = 'granted';
          return permissionState;
        default:
          return true;
      }
    });

    final service = NotificationService(channel: channel);
    expect(
      await service.getPermissionStatus(),
      NotificationPermissionStatus.denied,
    );
    expect(
      await service.requestPermission(),
      NotificationPermissionStatus.granted,
    );

    permissionState = 'permanentlyDenied';
    expect(
      await service.getPermissionStatus(),
      NotificationPermissionStatus.permanentlyDenied,
    );

    const highRiskApp = AuditedApp(
      appName: 'Risky App',
      packageName: 'com.risky.app',
      versionName: '2.0',
      isSystemApp: false,
      permissionMetadataAvailable: true,
      permissionDetails: [],
      totalRequestedPermissions: 3,
      highestSeverity: RiskSeverity.high,
      riskRuleSummary: 'Granted Location + Contacts.',
      findings: [],
    );

    // Must not send notifications while permission is not granted.
    expect(await service.notifyAppRisk(highRiskApp), isFalse);
    expect(
      recorded.where((c) => c.method == 'showRiskNotification').length,
      0,
    );

    // Once granted, first alert fires; second alert for same finding is deduplicated.
    service.resetSessionDeduplication();
    permissionState = 'granted';
    expect(await service.notifyAppRisk(highRiskApp), isTrue);
    expect(await service.notifyAppRisk(highRiskApp), isFalse);

    final riskCalls =
        recorded.where((c) => c.method == 'showRiskNotification').length;
    expect(riskCalls, 1);

    // Resetting session allows alerting on the next scan.
    service.resetSessionDeduplication();
    expect(await service.notifyAppRisk(highRiskApp), isTrue);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets(
      'Notification tap routes directly to AppDetailReportScreen for target package',
      (WidgetTester tester) async {
    const channel = MethodChannel('com.privacyguard.app/notifications_nav');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getInitialNotificationAction') {
        return <String, String?>{
          'action': 'app_detail',
          'packageName': 'com.sample.maps',
          'appName': 'Sample Maps',
        };
      }
      return null;
    });

    final themeController = ThemeController();
    final authService = AuthService(isFirebaseConfigured: false);
    final notificationService = NotificationService(channel: channel);
    final scanService = _StrictSequentialScanService(
      onInspect: (pkg) async =>
          _StrictSequentialScanService.buildAudited('Sample Maps', pkg),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          themeController: themeController,
          authService: authService,
          scanService: scanService,
          notificationService: notificationService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppDetailReportScreen), findsOneWidget);
    expect(find.text('Sample Maps'), findsWidgets);
    expect(find.text('Risk Assessment Rationale'), findsOneWidget);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('computeWaterfallSteps accumulates baseValue and SHAP contributions accurately',
      () {
    final steps = computeWaterfallSteps(
      -0.25,
      const [
        ShapContribution(feature: 'Worry.About.Info', shapValue: 0.40),
        ShapContribution(feature: 'Age', shapValue: -0.10),
      ],
    );
    expect(steps.length, 2);
    expect(steps[0].start, closeTo(-0.25, 1e-6));
    expect(steps[0].end, closeTo(0.15, 1e-6));
    expect(steps[1].start, closeTo(0.15, 1e-6));
    expect(steps[1].end, closeTo(0.05, 1e-6));
  });

  testWidgets(
      'BehaviorPredictorScreen renders all ML/SHAP charts and synchronizes on model selection',
      (WidgetTester tester) async {
    final mockClient = MockClient((request) async {
      if (request.url.path == '/health') {
        return http.Response(
          jsonEncode({'status': 'ok', 'models_ready': true}),
          200,
        );
      }
      if (request.url.path == '/metrics') {
        return http.Response(
          jsonEncode({
            'experiment_note': 'Exploratory experiment',
            'dataset_file': 'AnonymityPoll.csv',
            'final_sample_size': 784,
            'primary_model': 'Logistic Regression',
            'shap_explainer': 'LinearExplainer',
            'decision_threshold': 0.52,
            'baseline': {
              'model': 'Majority-Class Baseline',
              'accuracy': 0.8344,
              'balanced_accuracy': 0.5,
              'precision': 0.0,
              'recall': 0.0,
              'f1_score': 0.0,
              'roc_auc': 0.5,
            },
            'models': [
              {
                'model': 'Logistic Regression',
                'accuracy': 0.7006,
                'balanced_accuracy': 0.6356,
                'precision': 0.2857,
                'recall': 0.5385,
                'f1_score': 0.3733,
                'roc_auc': 0.7058,
                'training_time_ms': 21.0,
                'roc_curve': [
                  {'fpr': 0.0, 'tpr': 0.0},
                  {'fpr': 1.0, 'tpr': 1.0},
                ],
                'confusion_matrix': {'tn': 96, 'fp': 35, 'fn': 12, 'tp': 14},
              },
              {
                'model': 'Random Forest',
                'accuracy': 0.8089,
                'balanced_accuracy': 0.5926,
                'precision': 0.3889,
                'recall': 0.2692,
                'f1_score': 0.3182,
                'roc_auc': 0.7014,
                'training_time_ms': 185.4,
                'roc_curve': [
                  {'fpr': 0.0, 'tpr': 0.0},
                  {'fpr': 1.0, 'tpr': 1.0},
                ],
                'confusion_matrix': {'tn': 120, 'fp': 11, 'fn': 19, 'tp': 7},
              },
            ],
            'global_shap_importance': [
              {'feature': 'Worry.About.Info', 'mean_abs_shap': 0.28975},
            ],
            'models_shap': {
              'Logistic Regression': {
                'explainer': 'LinearExplainer',
                'base_value': 0.02,
                'global_importance': [
                  {'feature': 'Worry.About.Info', 'mean_abs_shap': 0.28975},
                ],
                'beeswarm': [
                  {
                    'feature': 'Worry.About.Info',
                    'shap_value': 0.25,
                    'feature_value_norm': 1.0,
                  },
                ],
              },
              'Random Forest': {
                'explainer': 'TreeExplainer',
                'base_value': 0.16,
                'global_importance': [
                  {'feature': 'Privacy.Importance', 'mean_abs_shap': 0.145},
                ],
                'beeswarm': [
                  {
                    'feature': 'Privacy.Importance',
                    'shap_value': 0.19,
                    'feature_value_norm': 0.9,
                  },
                ],
              },
            },
          }),
          200,
        );
      }
      if (request.url.path == '/predict') {
        final reqJson = jsonDecode(request.body) as Map<String, dynamic>;
        final modelName =
            reqJson['model'] as String? ?? 'Logistic Regression';
        return http.Response(
          jsonEncode({
            'model': modelName,
            'shap_explainer': modelName == 'Random Forest'
                ? 'TreeExplainer'
                : 'LinearExplainer',
            'decision_threshold': 0.5,
            'predicted_class': 1,
            'protection_probability': 0.65,
            'base_value': 0.10,
            'output_value': 0.35,
            'label': 'Likely to Mask Identity',
            'shap_contributions': [
              {'feature': 'Worry.About.Info', 'shap_value': 0.25},
            ],
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    final service = MlPredictionService(
      client: mockClient,
      baseUrl: 'http://127.0.0.1:5000',
    );
    await tester.pumpWidget(
      MaterialApp(home: BehaviorPredictorScreen(predictionService: service)),
    );
    await tester.pumpAndSettle();

    // Switch selected model to Random Forest -> charts synchronize
    await tester.scrollUntilVisible(
      find.widgetWithText(ChoiceChip, 'Random Forest'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Random Forest'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byType(GroupedMetricsBarChart),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(GroupedMetricsBarChart), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byType(RocCurvesChart),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(RocCurvesChart), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byType(ConfusionMatrixHeatmap),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(ConfusionMatrixHeatmap), findsOneWidget);
    expect(find.text('Confusion Matrix — Random Forest'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byType(TrainingTimeBarChart),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(TrainingTimeBarChart), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byType(ShapBeeswarmChart),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(ShapBeeswarmChart), findsOneWidget);
    expect(
      find.text('SHAP Beeswarm — Random Forest (TreeExplainer)'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Full Device Scan supports responsive Dynamic Island interaction and safe mid-scan cancellation',
      (WidgetTester tester) async {
    final c1 = Completer<AuditedApp>();
    final c2 = Completer<AuditedApp>();
    final startedPackages = <String>[];
    final stopForegroundCalls = <String>[];

    const notifChannel = MethodChannel('com.privacyguard.app/notif_cancel_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notifChannel, (call) async {
      if (call.method == 'getNotificationPermissionStatus') {
        return 'granted';
      }
      if (call.method == 'stopForegroundScan') {
        stopForegroundCalls.add(call.method);
      }
      return true;
    });

    final scanService = _StrictSequentialScanService(
      onInspect: (pkg) {
        startedPackages.add(pkg);
        return pkg == 'com.app.one' ? c1.future : c2.future;
      },
    );
    final docService = _EmptyDocService();
    final island = DynamicIslandController.instance;
    island.returnToIdle();

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => Stack(
          children: [
            ?child,
            DynamicIslandOverlay(controller: island),
          ],
        ),
        home: Scaffold(
          appBar: AppBar(title: const Text('Security Scan')),
          body: SecurityScanScreen(
            scanService: scanService,
            documentScanService: docService,
            notificationService: NotificationService(channel: notifChannel),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Full Device Scan').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));

    // App 1 is actively scanning; UI remains responsive to Dynamic Island taps.
    expect(startedPackages, ['com.app.one']);
    expect(island.isExpanded, isTrue);
    final pillFinder = find.descendant(
      of: find.byType(DynamicIslandOverlay),
      matching: find.byType(GestureDetector),
    );
    await tester.tap(pillFinder);
    await tester.pump(const Duration(milliseconds: 50));
    expect(island.isExpanded, isFalse);

    // Cancel mid-scan before App 1 finishes -> App 2 never starts and foreground service stops.
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    c1.complete(_StrictSequentialScanService.buildAudited('App One', 'com.app.one'));
    await tester.pumpAndSettle();

    expect(startedPackages, ['com.app.one']);
    expect(stopForegroundCalls.isNotEmpty, isTrue);
    expect(find.text('Restart Full Scan'), findsOneWidget);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notifChannel, null);
  });

  testWidgets(
      'Dashboard scrolls smoothly to Research Predictions across compact and large Android screen sizes with fixed bottom navigation',
      (WidgetTester tester) async {
    final themeController = ThemeController();
    final authService = AuthService(isFirebaseConfigured: false);

    for (final size in [const Size(320, 568), const Size(412, 915)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        PrivacyGuardApp(
          themeController: themeController,
          authService: authService,
          homeOverride: DashboardScreen(
            themeController: themeController,
            authService: authService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final navBefore = tester.getTopLeft(find.byType(NavigationBar));
      await tester.scrollUntilVisible(
        find.text('View Prediction Results'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Research Predictions'), findsOneWidget);
      expect(find.text('Research Behavior Predictor'), findsOneWidget);
      expect(find.text('View Prediction Results'), findsOneWidget);

      // Bottom navigation remains fixed in place while Dashboard scrolls.
      final navAfter = tester.getTopLeft(find.byType(NavigationBar));
      expect(navAfter, navBefore);
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  test('MlPredictionService persists and reloads configurable backend URL',
      () async {
    SharedPreferences.setMockInitialValues({});
    final svc1 = MlPredictionService();
    expect(svc1.baseUrl, MlPredictionService.defaultBaseUrl);

    await svc1.saveBaseUrl('https://ml.privacyguard.example.com/');
    expect(svc1.baseUrl, 'https://ml.privacyguard.example.com');

    final svc2 = MlPredictionService();
    await svc2.loadSavedBaseUrl();
    expect(svc2.baseUrl, 'https://ml.privacyguard.example.com');
  });

  testWidgets(
      'BehaviorPredictorScreen shows ML Service Unavailable when Flask is offline and recovers on Retry',
      (WidgetTester tester) async {
    var backendOnline = false;
    final mockClient = MockClient((request) async {
      if (!backendOnline) {
        return http.Response('Service Unavailable', 503);
      }
      if (request.url.path == '/health') {
        return http.Response(
          jsonEncode({'status': 'ok', 'models_ready': true}),
          200,
        );
      }
      if (request.url.path == '/metrics') {
        return http.Response(
          jsonEncode({
            'experiment_note': 'Exploratory experiment',
            'dataset_file': 'AnonymityPoll.csv',
            'final_sample_size': 784,
            'primary_model': 'Logistic Regression',
            'shap_explainer': 'LinearExplainer',
            'decision_threshold': 0.52,
            'baseline': {
              'model': 'Majority-Class Baseline',
              'accuracy': 0.8344,
              'balanced_accuracy': 0.5,
              'precision': 0.0,
              'recall': 0.0,
              'f1_score': 0.0,
              'roc_auc': 0.5,
            },
            'models': [
              {
                'model': 'Logistic Regression',
                'accuracy': 0.7006,
                'balanced_accuracy': 0.6356,
                'precision': 0.2857,
                'recall': 0.5385,
                'f1_score': 0.3733,
                'roc_auc': 0.7058,
              },
            ],
            'global_shap_importance': const [],
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    final service = MlPredictionService(
      client: mockClient,
      baseUrl: 'https://ml.privacyguard.example.com',
    );
    await tester.pumpWidget(
      MaterialApp(home: BehaviorPredictorScreen(predictionService: service)),
    );
    await tester.pumpAndSettle();

    expect(find.text('ML Service Unavailable'), findsWidgets);
    expect(find.text('Retry'), findsOneWidget);

    backendOnline = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Connected'), findsOneWidget);
  });
}

class _EmptyDocService extends DocumentScanService {
  @override
  Future<SharedFileDiscoveryResult> discoverSharedFiles() async {
    return const SharedFileDiscoveryResult(
      files: [],
      inaccessibleCount: 0,
      permissionGranted: true,
    );
  }
}
