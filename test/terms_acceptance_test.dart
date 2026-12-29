import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_application_1/main.dart';
import 'package:flutter_application_1/screens/auth/terms_acceptance_screen.dart';
import 'package:flutter_application_1/services/terms_service.dart';
import 'package:flutter_application_1/theme/app_theme.dart';

class _MemoryTermsStore implements TermsAcceptanceStore {
  final Map<String, TermsAcceptanceRecord> records = {};
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<TermsAcceptanceRecord?> readAcceptance(String uid) async {
    if (failReads) {
      throw const TermsFailure('Simulated Firestore read failure');
    }
    return records[uid];
  }

  @override
  Future<void> saveAcceptance({
    required String uid,
    required String version,
  }) async {
    if (failWrites) {
      throw const TermsFailure('Simulated Firestore write failure');
    }
    records[uid] = TermsAcceptanceRecord(
      termsAccepted: true,
      termsVersion: version,
    );
  }
}

void main() {
  testWidgets(
      'First-time user sees TermsAcceptanceScreen, Continue is disabled until checked, and acceptance unlocks Dashboard',
      (tester) async {
    final store = _MemoryTermsStore();
    final service = TermsService(store: store, currentVersion: '1.0.0');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: TermsGate(
          uid: 'user-1',
          termsService: service,
          onSignOut: () async {},
          child: const Scaffold(body: Text('Dashboard Ready')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TermsAcceptanceScreen), findsOneWidget);
    expect(find.text('Dashboard Ready'), findsNothing);

    // Continue button must remain disabled until checkbox is selected.
    final continueButton = find.widgetWithText(FilledButton, 'Continue');
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);

    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNotNull);

    // Privacy Policy dialog opens cleanly.
    final privacyLink = find.text('Read Privacy Policy');
    await tester.ensureVisible(privacyLink);
    await tester.tap(privacyLink);
    await tester.pumpAndSettle();
    expect(find.text('Privacy Policy'), findsWidgets);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Tapping Continue saves acceptance and unlocks Dashboard.
    await tester.tap(continueButton);
    await tester.pumpAndSettle();

    expect(find.text('Dashboard Ready'), findsOneWidget);
    expect(store.records['user-1']?.termsAccepted, isTrue);
    expect(store.records['user-1']?.termsVersion, '1.0.0');
  });

  testWidgets(
      'Already-accepted user goes directly to Dashboard without TermsAcceptanceScreen',
      (tester) async {
    final store = _MemoryTermsStore();
    store.records['user-2'] = const TermsAcceptanceRecord(
      termsAccepted: true,
      termsVersion: '1.0.0',
    );
    final service = TermsService(store: store, currentVersion: '1.0.0');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: TermsGate(
          uid: 'user-2',
          termsService: service,
          onSignOut: () async {},
          child: const Scaffold(body: Text('Dashboard Ready')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dashboard Ready'), findsOneWidget);
    expect(find.byType(TermsAcceptanceScreen), findsNothing);
  });

  testWidgets(
      'Updated terms version requires re-acceptance and Firestore errors block entry safely',
      (tester) async {
    final store = _MemoryTermsStore();
    store.records['user-3'] = const TermsAcceptanceRecord(
      termsAccepted: true,
      termsVersion: '1.0.0',
    );
    store.failReads = true;

    final updatedService = TermsService(store: store, currentVersion: '2.0.0');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: TermsGate(
          uid: 'user-3',
          termsService: updatedService,
          onSignOut: () async {},
          child: const Scaffold(body: Text('Dashboard Ready')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Firestore read failure must block Dashboard entry and show Retry.
    expect(find.text('Dashboard Ready'), findsNothing);
    expect(find.text('Verification Required'), findsOneWidget);

    store.failReads = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    // Outdated version 1.0.0 must require accepting 2.0.0.
    expect(find.byType(TermsAcceptanceScreen), findsOneWidget);
    expect(find.text('Version 2.0.0'), findsOneWidget);
  });
}
