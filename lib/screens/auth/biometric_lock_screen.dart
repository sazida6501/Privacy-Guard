import 'package:material_ui/material_ui.dart';
import '../../services/biometric_auth_service.dart';
import '../../theme/app_theme.dart';

/// Gate displayed on subsequent app launches when a persisted Firebase session
/// exists and the user has opted into biometric login.
class BiometricLockScreen extends StatefulWidget {
  const BiometricLockScreen({
    super.key,
    required this.email,
    required this.biometricService,
    required this.onUnlocked,
    required this.onUseEmailPassword,
  });

  final String email;
  final BiometricAuthService biometricService;
  final VoidCallback onUnlocked;
  final Future<void> Function() onUseEmailPassword;

  @override
  State<BiometricLockScreen> createState() => _BiometricLockScreenState();
}

class _BiometricLockScreenState extends State<BiometricLockScreen> {
  bool _isAuthenticating = false;
  String? _statusMessage;

  Future<void> _authenticateWithBiometrics() async {
    if (_isAuthenticating) return;
    setState(() {
      _isAuthenticating = true;
      _statusMessage = null;
    });

    final outcome = await widget.biometricService.authenticate(
      reason: 'Authenticate to restore your Privacy Guard session',
    );
    if (!mounted) return;

    setState(() => _isAuthenticating = false);
    switch (outcome) {
      case BiometricAuthOutcome.authenticated:
        widget.onUnlocked();
      case BiometricAuthOutcome.notSupported:
        setState(() {
          _statusMessage =
              'Biometric authentication is not supported on this device. Please sign in with your email and password.';
        });
      case BiometricAuthOutcome.notEnrolled:
        setState(() {
          _statusMessage =
              'No fingerprint or face is enrolled in Android Settings. Please sign in with your email and password.';
        });
      case BiometricAuthOutcome.failedOrCanceled:
      case BiometricAuthOutcome.error:
        setState(() {
          _statusMessage =
              'Biometric verification was not completed. Tap "Login with Biometrics" to try again or use your email and password.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    height: 92,
                    width: 92,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primary.withValues(alpha: 0.14),
                      border: Border.all(color: primary.withValues(alpha: 0.4)),
                    ),
                    child: Icon(
                      Icons.fingerprint_rounded,
                      size: 48,
                      color: primary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Privacy Guard Locked',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.textPrimary,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.email.isNotEmpty
                        ? 'Signed in as ${widget.email}'
                        : 'Verify your identity to continue',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.textSecondary,
                        ),
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.warningColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: context.warningColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          color: context.textPrimary,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isAuthenticating
                          ? null
                          : _authenticateWithBiometrics,
                      icon: _isAuthenticating
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.fingerprint_rounded),
                      label: Text(
                        _isAuthenticating
                            ? 'Verifying...'
                            : 'Login with Biometrics',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _isAuthenticating
                        ? null
                        : () => widget.onUseEmailPassword(),
                    child: const Text('Use Email & Password Instead'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
