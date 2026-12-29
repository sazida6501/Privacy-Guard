import 'package:material_ui/material_ui.dart';
import '../services/auth_service.dart';
import '../services/biometric_auth_service.dart';
import '../services/notification_service.dart';
import '../services/theme_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';
import '../widgets/status_badge.dart';

/// Settings screen with Profile, Theme Selector (Dark/Light/System),
/// Notification preferences, Privacy preferences, About, and Sign Out.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.themeController,
    required this.authService,
  });

  final ThemeController themeController;
  final AuthService authService;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _permissionAlerts = true;
  bool _autoTipsDigest = true;
  bool _biometricLock = false;
  bool _localOnlyMode = true;
  bool _backgroundMonitoring = false;
  NotificationPermissionStatus _notificationStatus =
      NotificationPermissionStatus.denied;
  bool _isSigningOut = false;

  @override
  void initState() {
    super.initState();
    _loadNotificationState();
  }

  Future<void> _loadNotificationState() async {
    final svc = NotificationService.instance;
    final status = await svc.getPermissionStatus();
    final bgEnabled = await svc.isBackgroundScanEnabled();
    final uid = widget.authService.currentUser?.uid ?? '';
    final bioEnabled =
        await BiometricAuthService.instance.isBiometricEnabled(uid);
    if (!mounted) return;
    setState(() {
      _notificationStatus = status;
      _backgroundMonitoring = bgEnabled;
      _biometricLock = bioEnabled;
    });
  }

  Future<void> _handleSignOut() async {
    setState(() => _isSigningOut = true);
    try {
      BiometricAuthService.instance.resetSessionUnlock();
      await widget.authService.signOut();
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on AuthFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.authService.currentUser;
    final displayName = (user?.displayName?.trim().isNotEmpty ?? false)
        ? user!.displayName!
        : 'Guardian Profile';
    final emailLabel = user?.email ?? 'Android Device • Local-First Vault';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
      children: [
        // Profile Section
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.cardRadius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                context.surfaceHighlight,
                context.surfaceCard,
              ],
            ),
            border: Border.all(
              color: context.purpleAccent.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Container(
                height: 54,
                width: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      context.colors.primary,
                      context.purpleAccent,
                    ],
                  ),
                ),
                child: Icon(
                  Icons.person_outline_rounded,
                  color: context.colors.onPrimary,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.textPrimary,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      emailLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: 'Protected',
                color: context.protectedColor,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Appearance Settings with persisted ThemeMode selector
        const SectionHeader(
          title: 'Appearance',
          subtitle: 'Choose Dark, Light, or System Default',
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ListenableBuilder(
              listenable: widget.themeController,
              builder: (context, _) {
                final currentMode = widget.themeController.themeMode;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.palette_outlined,
                          color: context.purpleAccent,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'App Theme',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: context.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.dark,
                            label: Text('Dark'),
                            icon: Icon(Icons.dark_mode_outlined),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.light,
                            label: Text('Light'),
                            icon: Icon(Icons.light_mode_outlined),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.system,
                            label: Text('System'),
                            icon: Icon(Icons.brightness_auto_outlined),
                          ),
                        ],
                        selected: {currentMode},
                        onSelectionChanged: (selection) {
                          if (selection.isNotEmpty) {
                            widget.themeController.setThemeMode(selection.first);
                          }
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Notification Preferences
        const SectionHeader(
          title: 'Notification Preferences',
          subtitle: 'Control security alerts and digests',
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              SwitchListTile.adaptive(
                value: _permissionAlerts,
                activeThumbColor: context.colors.primary,
                secondary: Icon(
                  Icons.notifications_active_outlined,
                  color: context.colors.primary,
                ),
                title: Text(
                  'Permission Change Alerts',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
                  ),
                ),
                subtitle: Text(
                  'Notify when a monitored permission is toggled',
                  style: TextStyle(color: context.textSecondary, fontSize: 13),
                ),
                onChanged: (value) {
                  setState(() => _permissionAlerts = value);
                },
              ),
              Divider(height: 1, color: context.colors.outline),
              SwitchListTile.adaptive(
                value: _autoTipsDigest,
                activeThumbColor: context.colors.primary,
                secondary: Icon(
                  Icons.tips_and_updates_outlined,
                  color: context.colors.primary,
                ),
                title: Text(
                  'Weekly Privacy Tips',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
                  ),
                ),
                subtitle: Text(
                  'Show curated security reminders on the dashboard',
                  style: TextStyle(color: context.textSecondary, fontSize: 13),
                ),
                onChanged: (value) {
                  setState(() => _autoTipsDigest = value);
                },
              ),
              Divider(height: 1, color: context.colors.outline),
              SwitchListTile.adaptive(
                value: _backgroundMonitoring,
                activeThumbColor: context.colors.primary,
                secondary: Icon(
                  Icons.schedule_outlined,
                  color: context.colors.primary,
                ),
                title: Text(
                  'Periodic Background Checks',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
                  ),
                ),
                subtitle: Text(
                  'WorkManager local audit (paused if Force Stopped or battery-restricted)',
                  style: TextStyle(color: context.textSecondary, fontSize: 12.5),
                ),
                onChanged: (value) async {
                  setState(() => _backgroundMonitoring = value);
                  if (value) {
                    await NotificationService.instance
                        .ensurePermissionWithRationale(
                      context,
                      fromSettings: true,
                    );
                    await NotificationService.instance.scheduleBackgroundScan();
                  } else {
                    await NotificationService.instance.cancelBackgroundScan();
                  }
                },
              ),
              Divider(height: 1, color: context.colors.outline),
              ListTile(
                leading: Icon(
                  Icons.notifications_outlined,
                  color: context.colors.primary,
                ),
                title: Text(
                  'Android Notification Permission',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
                  ),
                ),
                subtitle: Text(
                  _notificationStatus == NotificationPermissionStatus.granted
                      ? 'Granted for High/Medium Risk & File alerts'
                      : (_notificationStatus ==
                              NotificationPermissionStatus.permanentlyDenied
                          ? 'Permanently denied — tap to open Android Settings'
                          : 'Not granted — tap to allow real-time alerts'),
                  style: TextStyle(color: context.textSecondary, fontSize: 12.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  if (_notificationStatus ==
                      NotificationPermissionStatus.permanentlyDenied) {
                    await NotificationService.instance
                        .openNotificationSettings();
                  } else {
                    final updated = await NotificationService.instance
                        .ensurePermissionWithRationale(
                      context,
                      fromSettings: true,
                    );
                    if (mounted) {
                      setState(() => _notificationStatus = updated);
                    }
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Privacy Settings
        const SectionHeader(
          title: 'Protection Preferences',
          subtitle: 'Access lock and data minimization',
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              SwitchListTile.adaptive(
                value: _biometricLock,
                activeThumbColor: context.colors.primary,
                secondary: Icon(
                  Icons.fingerprint_rounded,
                  color: context.purpleAccent,
                ),
                title: Text(
                  'Biometric App Lock',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
                  ),
                ),
                subtitle: Text(
                  'Require fingerprint or face unlock on launch',
                  style: TextStyle(color: context.textSecondary, fontSize: 13),
                ),
                onChanged: (value) async {
                  final messenger = ScaffoldMessenger.of(context);
                  final uid = widget.authService.currentUser?.uid ?? '';
                  if (uid.isEmpty) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Sign in with a verified account to configure biometric login.',
                        ),
                      ),
                    );
                    return;
                  }
                  final bio = BiometricAuthService.instance;
                  if (!value) {
                    await bio.setBiometricEnabled(uid, false);
                    if (!mounted) return;
                    setState(() => _biometricLock = false);
                    return;
                  }

                  final outcome = await bio.authenticate(
                    reason: 'Authenticate to enable Biometric Login',
                  );
                  if (!mounted) return;
                  if (outcome == BiometricAuthOutcome.authenticated) {
                    await bio.setBiometricEnabled(uid, true);
                    if (!mounted) return;
                    setState(() => _biometricLock = true);
                  } else {
                    final message = switch (outcome) {
                      BiometricAuthOutcome.notSupported =>
                        'Biometric authentication is not supported on this device.',
                      BiometricAuthOutcome.notEnrolled =>
                        'No fingerprint or face is enrolled in Android Settings.',
                      _ =>
                        'Biometric authentication failed or was canceled.',
                    };
                    messenger.showSnackBar(
                      SnackBar(content: Text(message)),
                    );
                  }
                },
              ),
              Divider(height: 1, color: context.colors.outline),
              SwitchListTile.adaptive(
                value: _localOnlyMode,
                activeThumbColor: context.colors.primary,
                secondary: Icon(
                  Icons.lock_outline_rounded,
                  color: context.protectedColor,
                ),
                title: Text(
                  'Strict Local-Only Mode',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
                  ),
                ),
                subtitle: Text(
                  'Keep all audit checks and preferences on-device',
                  style: TextStyle(color: context.textSecondary, fontSize: 13),
                ),
                onChanged: (value) {
                  setState(() => _localOnlyMode = value);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // About Application
        const SectionHeader(
          title: 'About Application',
          subtitle: 'Version and account actions',
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Icon(
              Icons.shield_outlined,
              color: context.colors.primary,
            ),
            title: Text(
              'About Privacy Guard',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: context.textPrimary,
              ),
            ),
            subtitle: Text(
              'Version 1.0.0 • Material Design 3',
              style: TextStyle(color: context.textSecondary, fontSize: 13),
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: context.textMuted,
            ),
            onTap: () {
              showAboutDialog(
                context: context,
                applicationName: 'Privacy Guard',
                applicationVersion: '1.0.0',
                applicationIcon: Icon(
                  Icons.shield_rounded,
                  color: context.colors.primary,
                  size: 36,
                ),
                children: const [
                  Text(
                    'A modern Material Design 3 cybersecurity and privacy protection application built with Flutter.',
                  ),
                ],
              );
            },
          ),
        ),
        if (widget.authService.currentUser != null) ...[
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _isSigningOut ? null : _handleSignOut,
              style: OutlinedButton.styleFrom(
                foregroundColor: context.dangerColor,
                side: BorderSide(
                  color: context.dangerColor.withValues(alpha: 0.45),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: _isSigningOut
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout_rounded),
              label: const Text(
                'Sign Out',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
