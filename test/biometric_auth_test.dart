import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_application_1/screens/auth/biometric_lock_screen.dart';
import 'package:flutter_application_1/services/biometric_auth_service.dart';
import 'package:flutter_application_1/theme/app_theme.dart';

class _MemorySecureStore implements SecurePrefStore {
  final Map<String, String> data = <String, String>{};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    data[key] = value;
  }
}

class _FakeBiometricBackend implements BiometricBackend {
  _FakeBiometricBackend({
    this.supported = true,
    this.enrolled = const [BiometricType.fingerprint],
    this.authResult = true,
  });

  final bool supported;
  final List<BiometricType> enrolled;
  final bool authResult;
  int authCalls = 0;

  @override
  Future<bool> isDeviceSupported() async => supported;

  @override
  Future<bool> canCheckBiometrics() async => supported;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => enrolled;

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    authCalls++;
    return authResult;
  }
}

void main() {
  test('BiometricAuthService checks hardware, enrollment, and stores opt-in',
      () async {
    final store = _MemorySecureStore();

    final unsupported = BiometricAuthService(
      backend: _FakeBiometricBackend(supported: false),
      store: store,
    );
    expect(
      await unsupported.checkAvailability(),
      BiometricAvailability.notSupported,
    );
    expect(
      await unsupported.authenticate(),
      BiometricAuthOutcome.notSupported,
    );

    final notEnrolled = BiometricAuthService(
      backend: _FakeBiometricBackend(enrolled: const []),
      store: store,
    );
    expect(
      await notEnrolled.checkAvailability(),
      BiometricAvailability.notEnrolled,
    );
    expect(
      await notEnrolled.authenticate(),
      BiometricAuthOutcome.notEnrolled,
    );

    final readyBackend = _FakeBiometricBackend(authResult: true);
    final ready = BiometricAuthService(backend: readyBackend, store: store);
    expect(await ready.isBiometricEnabled('uid-1'), isFalse);
    expect(await ready.authenticate(), BiometricAuthOutcome.authenticated);
    expect(readyBackend.authCalls, 1);

    await ready.setBiometricEnabled('uid-1', true);
    expect(await ready.isBiometricEnabled('uid-1'), isTrue);
    expect(await ready.isBiometricEnabled('uid-2'), isFalse);

    expect(await ready.hasPromptedEnrollment('uid-1'), isFalse);
    await ready.markEnrollmentPrompted('uid-1');
    expect(await ready.hasPromptedEnrollment('uid-1'), isTrue);
  });

  testWidgets(
      'BiometricLockScreen unlocks on success and supports email fallback',
      (tester) async {
    final store = _MemorySecureStore();
    final backend = _FakeBiometricBackend(authResult: true);
    final service = BiometricAuthService(backend: backend, store: store);

    var unlocked = false;
    var fellBack = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: BiometricLockScreen(
          email: 'user@example.com',
          biometricService: service,
          onUnlocked: () => unlocked = true,
          onUseEmailPassword: () async => fellBack = true,
        ),
      ),
    );

    expect(find.text('Login with Biometrics'), findsOneWidget);
    expect(find.text('Signed in as user@example.com'), findsOneWidget);

    await tester.tap(find.text('Login with Biometrics'));
    await tester.pumpAndSettle();

    expect(unlocked, isTrue);
    expect(backend.authCalls, 1);

    await tester.tap(find.text('Use Email & Password Instead'));
    await tester.pumpAndSettle();

    expect(fellBack, isTrue);
  });
}
