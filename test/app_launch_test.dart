import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/screens/auth/welcome_screen.dart';
import 'package:flutter_application_1/services/auth_service.dart';
import 'package:flutter_application_1/services/dynamic_island_controller.dart';
import 'package:flutter_application_1/services/theme_controller.dart';
import 'package:flutter_application_1/widgets/dynamic_island.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Logged-out launch shows WelcomeScreen without Dynamic Island',
      (tester) async {
    final island = DynamicIslandController();
    addTearDown(island.dispose);
    final themeController = ThemeController();
    final authService = AuthService(isFirebaseConfigured: false);

    await tester.pumpWidget(
      PrivacyGuardApp(
        themeController: themeController,
        authService: authService,
        islandController: island,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(FlutterLogo), findsNothing);
    expect(island.isVisible, isFalse);
    expect(
      find.descendant(
        of: find.byType(DynamicIslandOverlay),
        matching: find.text('Shield Active'),
      ),
      findsNothing,
    );
  });

  testWidgets('Authenticated Dashboard supports Dark/Light without splash or island',
      (tester) async {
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
    await tester.pumpAndSettle();

    expect(find.text('Privacy Overview'), findsOneWidget);
    expect(island.isVisible, isFalse);

    // Switch to Light theme and navigate tabs — no splash or island appears.
    await themeController.setThemeMode(ThemeMode.light);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Permissions').last);
    await tester.pumpAndSettle();

    expect(find.text('Permission Categories'), findsOneWidget);
    expect(island.isVisible, isFalse);
  });
}
