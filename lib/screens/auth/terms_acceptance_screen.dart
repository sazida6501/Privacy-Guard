import 'package:material_ui/material_ui.dart';
import '../../services/terms_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';

/// First-time (and version-updated) Terms & Conditions and Privacy Policy
/// acceptance screen shown after authentication before entering the Dashboard.
class TermsAcceptanceScreen extends StatefulWidget {
  const TermsAcceptanceScreen({
    super.key,
    required this.uid,
    required this.termsService,
    required this.onAccepted,
    required this.onSignOut,
  });

  final String uid;
  final TermsService termsService;
  final VoidCallback onAccepted;
  final Future<void> Function() onSignOut;

  @override
  State<TermsAcceptanceScreen> createState() => _TermsAcceptanceScreenState();
}

class _TermsAcceptanceScreenState extends State<TermsAcceptanceScreen> {
  bool _agreed = false;
  bool _isSaving = false;
  String? _errorMessage;

  Future<void> _submitAcceptance() async {
    if (!_agreed || _isSaving) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await widget.termsService.acceptCurrentTerms(widget.uid);
      if (!mounted) return;
      widget.onAccepted();
    } on TermsFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = e.message;
      });
    }
  }

  void _showPrivacyPolicyDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Privacy Policy'),
        content: const SingleChildScrollView(
          child: Text(
            'Privacy Guard & Privacy AI Privacy Policy\n\n'
            '1. Local Device Audits: Installed app permission audits and document scans in Cyber Device Lab run locally on your Android device. Personal documents and scanned file contents are never uploaded to Firebase or external servers.\n\n'
            '2. Account & Preferences: Firebase Authentication manages your account credentials. Cloud Firestore stores only your isolated profile metadata and Terms & Conditions acceptance under your authenticated UID.\n\n'
            '3. Research Behavior Predictor: When you submit survey inputs to the Behavior Predictor, only those anonymous survey parameters are sent to the Flask ML backend for prediction and SHAP explanation.\n\n'
            '4. Biometric Lock: Biometric verification is handled locally by Android BiometricPrompt. Passwords and biometric templates are never stored by the app.',
            style: TextStyle(height: 1.45, fontSize: 13.5),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    final purple = context.purpleAccent;

    return Scaffold(
      body: GlassBackground(
        child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        height: 44,
                        width: 44,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              primary.withValues(alpha: 0.22),
                              purple.withValues(alpha: 0.22),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: primary.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Icon(
                          Icons.shield_rounded,
                          color: primary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Privacy Guard',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: context.textPrimary,
                                  ),
                            ),
                            Text(
                              'Version ${widget.termsService.currentVersion}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _isSaving ? null : widget.onSignOut,
                        child: const Text('Sign Out'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Terms & Conditions',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.textPrimary,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Please review and accept our Terms & Conditions and Privacy Policy before continuing.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.textSecondary,
                          height: 1.4,
                        ),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: GlassCard(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '1. Scope of Privacy Guard',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: context.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Privacy Guard inspects accessible Android application permissions and user-accessible files locally to highlight potentially risky permission combinations. Findings are informational risk indicators and do not classify applications as malware.',
                              style: TextStyle(
                                color: context.textSecondary,
                                fontSize: 13,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '2. Research Behavior Predictor',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: context.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'The Behavior Predictor module provides exploratory machine learning and SHAP explainability outputs based on survey parameters. It is separate from local device scanning.',
                              style: TextStyle(
                                color: context.textSecondary,
                                fontSize: 13,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '3. Account Security & Permissions',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: context.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'You are responsible for maintaining the security of your account. Optional runtime permissions (such as notifications or storage access) remain under your control in Android Settings.',
                              style: TextStyle(
                                color: context.textSecondary,
                                fontSize: 13,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Divider(color: context.colors.outline),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  Icons.privacy_tip_outlined,
                                  size: 18,
                                  color: primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Privacy Policy',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: context.textPrimary,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _showPrivacyPolicyDialog,
                                  child: const Text('Read Privacy Policy'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.dangerColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: context.dangerColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: context.dangerColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    value: _agreed,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: _isSaving
                        ? null
                        : (val) => setState(() => _agreed = val ?? false),
                    title: Text(
                      'I have read and agree to the Terms & Conditions and Privacy Policy.',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: context.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed:
                          (_agreed && !_isSaving) ? _submitAcceptance : null,
                      child: _isSaving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Continue'),
                    ),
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
