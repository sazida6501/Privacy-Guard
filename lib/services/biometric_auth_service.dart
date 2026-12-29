import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Result of checking Android biometric hardware and enrollment.
enum BiometricAvailability {
  available,
  notSupported,
  notEnrolled,
}

/// Outcome of an interactive biometric authentication prompt.
enum BiometricAuthOutcome {
  authenticated,
  failedOrCanceled,
  notSupported,
  notEnrolled,
  error,
}

/// Abstraction over `local_auth` so biometric flows are cleanly testable.
abstract class BiometricBackend {
  Future<bool> isDeviceSupported();
  Future<bool> canCheckBiometrics();
  Future<List<BiometricType>> getAvailableBiometrics();
  Future<bool> authenticate({required String localizedReason});
}

class LocalAuthBiometricBackend implements BiometricBackend {
  LocalAuthBiometricBackend({LocalAuthentication? localAuth})
      : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  @override
  Future<bool> isDeviceSupported() => _localAuth.isDeviceSupported();

  @override
  Future<bool> canCheckBiometrics() => _localAuth.canCheckBiometrics;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() =>
      _localAuth.getAvailableBiometrics();

  @override
  Future<bool> authenticate({required String localizedReason}) {
    return _localAuth.authenticate(
      localizedReason: localizedReason,
      biometricOnly: true,
      persistAcrossBackgrounding: true,
    );
  }
}

/// Abstraction over encrypted key-value storage (`FlutterSecureStorage`).
abstract class SecurePrefStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class FlutterSecurePrefStore implements SecurePrefStore {
  FlutterSecurePrefStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}

/// Manages biometric opt-in preferences and local Android BiometricPrompt checks.
/// Never stores Firebase passwords or biometric data.
class BiometricAuthService {
  BiometricAuthService({
    BiometricBackend? backend,
    SecurePrefStore? store,
  })  : _backend = backend ?? LocalAuthBiometricBackend(),
        _store = store ?? FlutterSecurePrefStore();

  static final BiometricAuthService instance = BiometricAuthService();

  static const String _enabledPrefix = 'privacy_guard_biometric_enabled_';
  static const String _promptedPrefix = 'privacy_guard_biometric_prompted_';

  final BiometricBackend _backend;
  final SecurePrefStore _store;

  /// Set when the user completes an interactive email/password login in this
  /// session so subsequent app launches can distinguish persisted sessions.
  bool _recentInteractiveEmailLogin = false;

  /// Set once the user unlocks with biometrics (or signed in interactively)
  /// during the current app launch.
  bool _unlockedThisLaunch = false;

  bool get isUnlockedThisLaunch => _unlockedThisLaunch;
  bool get hasRecentInteractiveEmailLogin => _recentInteractiveEmailLogin;

  void markInteractiveLoginSuccess({required bool isEmailPassword}) {
    _unlockedThisLaunch = true;
    if (isEmailPassword) {
      _recentInteractiveEmailLogin = true;
    }
  }

  void clearInteractiveEmailLoginFlag() {
    _recentInteractiveEmailLogin = false;
  }

  void resetSessionUnlock() {
    _unlockedThisLaunch = false;
    _recentInteractiveEmailLogin = false;
  }

  Future<bool> isBiometricEnabled(String uid) async {
    if (uid.isEmpty) return false;
    try {
      return (await _store.read('$_enabledPrefix$uid')) == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<void> setBiometricEnabled(String uid, bool enabled) async {
    if (uid.isEmpty) return;
    await _store.write('$_enabledPrefix$uid', enabled ? 'true' : 'false');
  }

  Future<bool> hasPromptedEnrollment(String uid) async {
    if (uid.isEmpty) return true;
    try {
      return (await _store.read('$_promptedPrefix$uid')) == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<void> markEnrollmentPrompted(String uid) async {
    if (uid.isEmpty) return;
    await _store.write('$_promptedPrefix$uid', 'true');
  }

  Future<BiometricAvailability> checkAvailability() async {
    try {
      final supported = await _backend.isDeviceSupported();
      final canCheck = await _backend.canCheckBiometrics();
      if (!supported || !canCheck) {
        return BiometricAvailability.notSupported;
      }
      final enrolled = await _backend.getAvailableBiometrics();
      if (enrolled.isEmpty) {
        return BiometricAvailability.notEnrolled;
      }
      return BiometricAvailability.available;
    } on PlatformException {
      return BiometricAvailability.notSupported;
    } catch (_) {
      return BiometricAvailability.notSupported;
    }
  }

  Future<BiometricAuthOutcome> authenticate({
    String reason = 'Verify your identity to unlock Privacy Guard',
  }) async {
    final availability = await checkAvailability();
    if (availability == BiometricAvailability.notSupported) {
      return BiometricAuthOutcome.notSupported;
    }
    if (availability == BiometricAvailability.notEnrolled) {
      return BiometricAuthOutcome.notEnrolled;
    }

    try {
      final ok = await _backend.authenticate(localizedReason: reason);
      if (ok) {
        _unlockedThisLaunch = true;
        return BiometricAuthOutcome.authenticated;
      }
      return BiometricAuthOutcome.failedOrCanceled;
    } on PlatformException {
      return BiometricAuthOutcome.error;
    } catch (_) {
      return BiometricAuthOutcome.error;
    }
  }
}
