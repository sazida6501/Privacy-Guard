import 'package:flutter/services.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/screens/behavior_predictor_screen.dart';
import 'package:flutter_application_1/screens/security_scan_screen.dart';
import 'package:flutter_application_1/services/auth_service.dart';
import 'package:flutter_application_1/services/document_scan_service.dart';
import 'package:flutter_application_1/services/dynamic_island_controller.dart';
import 'package:flutter_application_1/services/notification_service.dart';
import 'package:flutter_application_1/services/theme_controller.dart';
import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_application_1/widgets/dynamic_island.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

class _NoDialogDocService extends DocumentScanService {
  @override
  Future<SharedFileDiscoveryResult> discoverSharedFiles() async {
    return const SharedFileDiscoveryResult(
      files: [],
      inaccessibleCount: 0,
      permissionGranted: false,
    );
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'App Scanner E2E on Android emulator verifies A-F sequential workflow',
    (WidgetTester tester) async {
      final island = DynamicIslandController.instance;
      island.returnToIdle();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          builder: (context, child) => Stack(
            children: [
              ?child,
              DynamicIslandOverlay(controller: island),
            ],
          ),
          home: Scaffold(
            appBar: AppBar(title: const Text('Security Scan')),
            body: SecurityScanScreen(
              documentScanService: _NoDialogDocService(),
              notificationService: NotificationService(
                channel: const MethodChannel('com.privacyguard.app/e2e_notif'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Dynamic Island starts compact, expands when tapped, collapses when tapped again
      expect(island.isExpanded, isFalse);
      final pillFinder = find.descendant(
        of: find.byType(DynamicIslandOverlay),
        matching: find.byType(GestureDetector),
      );
      await tester.tap(pillFinder);
      await tester.pumpAndSettle();
      expect(island.isExpanded, isTrue);
      await tester.tap(pillFinder);
      await tester.pumpAndSettle();
      expect(island.isExpanded, isFalse);

      // Switch to Apps mode
      await tester.tap(find.text('Apps').first);
      await tester.pumpAndSettle();

      // A. Before scanning: no application list
      expect(find.text('Ready to scan'), findsOneWidget);
      expect(find.text('No applications scanned yet'), findsOneWidget);
      expect(find.text('Discovered Applications'), findsNothing);
      expect(find.text('Start Scan'), findsOneWidget);

      // Start Scan
      await tester.tap(find.text('Start Scan'));
      await tester.pump();

      var sawActiveSingleApp = false;
      var sawCompletedAccumulating = false;
      var sawIslandExpandedDuringScan = false;

      // Poll real Android PackageManager sequential scan
      for (var i = 0; i < 300; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (island.mode == DynamicIslandMode.active && island.isExpanded) {
          sawIslandExpandedDuringScan = true;
        }
        if (find.textContaining('Application 1 of ').evaluate().isNotEmpty ||
            find.textContaining('Application ').evaluate().isNotEmpty) {
          sawActiveSingleApp = true;
          expect(find.text('Discovered Applications'), findsNothing);
        }
        if (find.text('Completed Applications').evaluate().isNotEmpty) {
          sawCompletedAccumulating = true;
        }
        if (find.text('App Scan Complete').evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();

      // B & C verified during real scan + Dynamic Island expanded during active scan
      expect(sawActiveSingleApp, isTrue);
      expect(sawCompletedAccumulating, isTrue);
      expect(sawIslandExpandedDuringScan, isTrue);

      // D. After the final scan: risk summary at the top
      expect(find.text('App Scan Complete'), findsWidgets);
      expect(find.text('Final Risk Summary'), findsOneWidget);
      expect(find.text('High Risk'), findsOneWidget);
      expect(find.text('Medium Risk'), findsOneWidget);
      expect(find.text('Low Risk'), findsOneWidget);

      // E & F. Tap each risk category and open an individual app detail report
      var openedDetail = false;
      for (final category in ['High Risk', 'Medium Risk', 'Low Risk']) {
        await tester.ensureVisible(find.text(category));
        await tester.pumpAndSettle();
        await tester.tap(find.text(category));
        await tester.pumpAndSettle();

        expect(find.textContaining('$category ('), findsOneWidget);

        final chevrons = find.byIcon(Icons.chevron_right_rounded);
        if (chevrons.evaluate().isNotEmpty && !openedDetail) {
          await tester.tap(chevrons.first);
          await tester.pumpAndSettle();

          expect(find.text('Risk Assessment Rationale'), findsOneWidget);
          expect(find.text('Available Declared Permissions'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.text('Specific Findings & Recommended Actions'),
            250,
            scrollable: find.byType(Scrollable).last,
          );
          expect(
            find.text('Specific Findings & Recommended Actions'),
            findsOneWidget,
          );
          await tester.scrollUntilVisible(
            find.text('Open App Settings'),
            250,
            scrollable: find.byType(Scrollable).last,
          );
          expect(find.text('Open App Settings'), findsOneWidget);
          openedDetail = true;

          await tester.pageBack();
          await tester.pumpAndSettle();
        }

        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      expect(openedDetail, isTrue);
    },
  );

  testWidgets(
    'Full Device Scan displays interactive Device Security Report and Risk Cards on emulator',
    (WidgetTester tester) async {
      final island = DynamicIslandController.instance;
      island.returnToIdle();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          builder: (context, child) => Stack(
            children: [
              ?child,
              DynamicIslandOverlay(controller: island),
            ],
          ),
          home: Scaffold(
            appBar: AppBar(title: const Text('Security Scan')),
            body: SecurityScanScreen(
              documentScanService: _NoDialogDocService(),
              notificationService: NotificationService(
                channel: const MethodChannel('com.privacyguard.app/e2e_notif'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Dynamic Island starts compact, expands when tapped, collapses when tapped again
      expect(island.isExpanded, isFalse);
      final pillFinder = find.descendant(
        of: find.byType(DynamicIslandOverlay),
        matching: find.byType(GestureDetector),
      );
      await tester.tap(pillFinder);
      await tester.pumpAndSettle();
      expect(island.isExpanded, isTrue);
      await tester.tap(pillFinder);
      await tester.pumpAndSettle();
      expect(island.isExpanded, isFalse);

      await tester.tap(find.text('Full Device Scan').last);
      await tester.pump();

      for (var i = 0; i < 600; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.text('Full Device Scan Complete').evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Device Security Report'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Device Security Report'), findsOneWidget);
      expect(find.text('High Risk'), findsOneWidget);
      expect(find.text('Medium Risk'), findsOneWidget);
      expect(find.text('Low Risk'), findsOneWidget);
      expect(find.textContaining('Failed / Unassessed scans:'), findsOneWidget);
      expect(find.textContaining('PDF & Files Summary:'), findsOneWidget);

      var openedDetail = false;
      for (final category in ['High Risk', 'Medium Risk', 'Low Risk']) {
        await tester.ensureVisible(find.text(category));
        await tester.pumpAndSettle();
        await tester.tap(find.text(category));
        await tester.pumpAndSettle();

        expect(find.textContaining('$category ('), findsOneWidget);

        final chevrons = find.byIcon(Icons.chevron_right_rounded);
        if (chevrons.evaluate().isNotEmpty && !openedDetail) {
          await tester.tap(chevrons.first);
          await tester.pumpAndSettle();
          expect(find.text('Risk Assessment Rationale'), findsOneWidget);
          openedDetail = true;
          await tester.pageBack();
          await tester.pumpAndSettle();
        }

        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      expect(openedDetail, isTrue);
    },
  );

  testWidgets(
    'Dashboard shows Research Predictions card and navigates to BehaviorPredictorScreen on emulator',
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

      await tester.scrollUntilVisible(
        find.text('View Prediction Results'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Research Predictions'), findsOneWidget);
      expect(find.text('Research Behavior Predictor'), findsOneWidget);
      expect(
        find.text('ML-powered Privacy Protection Analysis'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('View Prediction Results'));
      await tester.pumpAndSettle();

      final buttonBottom =
          tester.getBottomLeft(find.text('View Prediction Results')).dy;
      final navTop = tester.getTopLeft(find.byType(NavigationBar)).dy;
      expect(buttonBottom, lessThan(navTop));

      await tester.tap(find.text('View Prediction Results'));
      await tester.pumpAndSettle();

      expect(find.byType(BehaviorPredictorScreen), findsOneWidget);
      expect(find.text('Behavior Predictor (ML + SHAP)'), findsOneWidget);
    },
  );
}
