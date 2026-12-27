import 'package:material_ui/material_ui.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

/// Gate screen shown when a user is signed in via Email/Password
/// but has not yet verified their email address.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({
    super.key,
    required this.authService,
    required this.email,
    required this.onVerified,
  });

  final AuthService authService;
  final String email;
  final VoidCallback onVerified;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool _isLoading = false;
  String? _statusMessage;

  Future<void> _checkVerified() async {
    setState(() {
      _isLoading = true;
      _statusMessage = null;
    });
    try {
      final user = await widget.authService.reloadCurrentUser();
      if (user != null && user.emailVerified) {
        widget.onVerified();
      } else if (mounted) {
        setState(
          () => _statusMessage =
              'Email is not verified yet. Please click the link in your inbox.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _statusMessage = 'Could not refresh verification status.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resendEmail() async {
    setState(() {
      _isLoading = true;
      _statusMessage = null;
    });
    try {
      await widget.authService.sendEmailVerification();
      if (mounted) {
        setState(
          () => _statusMessage = 'Verification email sent to ${widget.email}.',
        );
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _statusMessage = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Verify Email'),
        ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    height: 88,
                    width: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primary.withValues(alpha: 0.14),
                      border: Border.all(color: primary.withValues(alpha: 0.35)),
                    ),
                    child: Icon(
                      Icons.mark_email_unread_outlined,
                      size: 42,
                      color: primary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Verify your email address',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.textPrimary,
                        ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'We sent a verification link to ${widget.email}. Verify your email to unlock Privacy Guard.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.textSecondary,
                          height: 1.5,
                        ),
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _statusMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: _isLoading ? null : _checkVerified,
                      child: _isLoading
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.4),
                            )
                          : const Text(
                              "I've Verified — Continue",
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton(
                      onPressed: _isLoading ? null : _resendEmail,
                      child: const Text('Resend Verification Email'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _isLoading
                        ? null
                        : () => widget.authService.signOut(),
                    child: const Text('Sign Out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }
}
