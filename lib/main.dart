import 'dart:async';
import 'dart:ui';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'firebase_options.dart';
import 'screens/app_permissions_screen.dart';
import 'screens/auth/biometric_lock_screen.dart';
import 'screens/auth/terms_acceptance_screen.dart';
import 'screens/auth/verify_email_screen.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/behavior_predictor_screen.dart';
import 'screens/privacy_tips_screen.dart';
import 'screens/security_scan_screen.dart';
import 'screens/settings_screen.dart';
import 'services/auth_service.dart';
import 'services/biometric_auth_service.dart';
import 'services/document_scan_service.dart';
import 'services/dynamic_island_controller.dart';
import 'services/ml_prediction_service.dart';
import 'services/notification_service.dart';
import 'services/privacy_scan_service.dart';
import 'services/terms_service.dart';
import 'services/theme_controller.dart';
import 'theme/app_theme.dart';
import 'widgets/dynamic_island.dart';
import 'widgets/feature_tile_card.dart';
import 'widgets/glass_card.dart';
import 'widgets/privacy_status_card.dart';
import 'widgets/section_header.dart';
import 'widgets/status_badge.dart';
import 'widgets/tip_card.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    PrivacyGuardApp(
      themeController: ThemeController(),
    ),
  );
}

class PrivacyGuardApp extends StatefulWidget {
  const PrivacyGuardApp({
    super.key,
    required this.themeController,
    this.authService,
    this.homeOverride,
    this.islandController,
  });

  final ThemeController themeController;
  final AuthService? authService;
  final Widget? homeOverride;
  final DynamicIslandController? islandController;

  @override
  State<PrivacyGuardApp> createState() => _PrivacyGuardAppState();
}

class _PrivacyGuardAppState extends State<PrivacyGuardApp> {
  DynamicIslandController get _island =>
      widget.islandController ?? DynamicIslandController.instance;

  AuthService? _authService;
  String? _initError;
  bool _isInitializing = false;
  late bool _splashCompleted;

  @override
  void initState() {
    super.initState();
    _splashCompleted =
        widget.authService != null || widget.homeOverride != null;
    if (widget.authService != null) {
      _authService = widget.authService;
    } else {
      unawaited(_initializeAppServices());
    }
  }

  Future<void> _initializeAppServices() async {
    if (_isInitializing || _authService != null) return;
    _isInitializing = true;
    final minSplashFuture = Future<void>.delayed(
      const Duration(milliseconds: 800),
    );
    try {
      await widget.themeController.loadThemeMode();
      final auth = await AuthService.initialize(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      await minSplashFuture;
      if (!mounted) return;
      setState(() {
        _authService = auth;
        _initError = null;
        _isInitializing = false;
        _splashCompleted = true;
      });
    } catch (e) {
      await minSplashFuture;
      if (!mounted) return;
      setState(() {
        _initError = 'Startup initialization failed: $e';
        _isInitializing = false;
        _splashCompleted = true;
      });
    }
  }

  Widget _buildHome() {
    if (widget.homeOverride != null) {
      return KeyedSubtree(
        key: const ValueKey('home-override'),
        child: widget.homeOverride!,
      );
    }
    if (_initError != null) {
      return _StartupErrorScreen(
        key: const ValueKey('startup-error'),
        message: _initError!,
        onRetry: () {
          setState(() => _initError = null);
          unawaited(_initializeAppServices());
        },
      );
    }
    final auth = _authService;
    if (auth == null || !_splashCompleted) {
      return const _StartupLoadingScreen(key: ValueKey('branded-splash'));
    }
    return AuthGate(
      key: const ValueKey('auth-gate'),
      authService: auth,
      themeController: widget.themeController,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.themeController,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Privacy Guard',
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: widget.themeController.themeMode,
          builder: (context, child) {
            return Stack(
              children: [
                ?child,
                DynamicIslandOverlay(controller: _island),
              ],
            );
          },
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: _buildHome(),
          ),
        );
      },
    );
  }
}

class _StartupLoadingScreen extends StatefulWidget {
  const _StartupLoadingScreen({super.key});

  @override
  State<_StartupLoadingScreen> createState() => _StartupLoadingScreenState();
}

class _StartupLoadingScreenState extends State<_StartupLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();

    _scaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.78, end: 1.04)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 70,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.04, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 30,
      ),
    ]).animate(_controller);

    _fadeAnim = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final purple = context.purpleAccent;

    return Scaffold(
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: FadeTransition(
              opacity: _fadeAnim,
              child: ScaleTransition(
                scale: _scaleAnim,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const PrivacyGuardLogo(size: 100),
                      const SizedBox(height: 22),
                      Text(
                        'Privacy Guard',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: context.textPrimary,
                              letterSpacing: -0.3,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Your Personal Privacy AI',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.textSecondary,
                            ),
                      ),
                      const SizedBox(height: 26),
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: purple,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  color: context.dangerColor,
                  size: 46,
                ),
                const SizedBox(height: 14),
                Text(
                  'Unable to Initialize Privacy Guard',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: context.textPrimary,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.textSecondary,
                      ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Enforces Firebase authentication before allowing access to protected screens.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.authService,
    required this.themeController,
    this.biometricService,
    this.termsService,
  });

  final AuthService authService;
  final ThemeController themeController;
  final BiometricAuthService? biometricService;
  final TermsService? termsService;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _checkedBiometricUid;
  Future<bool>? _biometricEnabledFuture;

  BiometricAuthService get _biometrics =>
      widget.biometricService ?? BiometricAuthService.instance;
  TermsService get _terms => widget.termsService ?? TermsService.instance;

  Future<bool> _getBiometricEnabledFuture(String uid) {
    if (_checkedBiometricUid != uid || _biometricEnabledFuture == null) {
      _checkedBiometricUid = uid;
      _biometricEnabledFuture = _biometrics.isBiometricEnabled(uid);
    }
    return _biometricEnabledFuture!;
  }

  Widget _buildTermsOrDashboard(User user) {
    return TermsGate(
      key: ValueKey('terms-${user.uid}-${_terms.currentVersion}'),
      uid: user.uid,
      termsService: _terms,
      onSignOut: () async {
        _biometrics.resetSessionUnlock();
        await widget.authService.signOut();
      },
      child: DashboardScreen(
        themeController: widget.themeController,
        authService: widget.authService,
        biometricService: _biometrics,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.authService.isFirebaseConfigured) {
      return WelcomeScreen(authService: widget.authService);
    }

    return StreamBuilder<User?>(
      stream: widget.authService.authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = snapshot.data;
        if (user == null) {
          _checkedBiometricUid = null;
          _biometricEnabledFuture = null;
          return WelcomeScreen(authService: widget.authService);
        }

        if (!user.emailVerified) {
          return VerifyEmailScreen(
            authService: widget.authService,
            email: user.email ?? '',
            onVerified: () => setState(() {}),
          );
        }

        if (!_biometrics.isUnlockedThisLaunch) {
          return FutureBuilder<bool>(
            future: _getBiometricEnabledFuture(user.uid),
            builder: (context, bioSnap) {
              if (bioSnap.connectionState == ConnectionState.waiting) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              if (bioSnap.data == true) {
                return BiometricLockScreen(
                  email: user.email ?? '',
                  biometricService: _biometrics,
                  onUnlocked: () => setState(() {}),
                  onUseEmailPassword: () async {
                    _biometrics.resetSessionUnlock();
                    await widget.authService.signOut();
                  },
                );
              }
              return _buildTermsOrDashboard(user);
            },
          );
        }

        return _buildTermsOrDashboard(user);
      },
    );
  }
}

/// Verifies versioned Terms & Conditions acceptance in Firestore before
/// allowing access to the authenticated Dashboard.
class TermsGate extends StatefulWidget {
  const TermsGate({
    super.key,
    required this.uid,
    required this.termsService,
    required this.onSignOut,
    required this.child,
  });

  final String uid;
  final TermsService termsService;
  final Future<void> Function() onSignOut;
  final Widget child;

  @override
  State<TermsGate> createState() => _TermsGateState();
}

class _TermsGateState extends State<TermsGate> {
  late Future<bool> _acceptanceFuture;

  @override
  void initState() {
    super.initState();
    _acceptanceFuture =
        widget.termsService.hasAcceptedCurrentTerms(widget.uid);
  }

  void _retryCheck() {
    setState(() {
      _acceptanceFuture =
          widget.termsService.hasAcceptedCurrentTerms(widget.uid);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _acceptanceFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          final errorMsg = snapshot.error is TermsFailure
              ? (snapshot.error as TermsFailure).message
              : 'Unable to verify Terms & Conditions acceptance.';
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.cloud_off_rounded,
                        color: context.warningColor,
                        size: 44,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Verification Required',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: context.textPrimary,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        errorMsg,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.textSecondary,
                            ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _retryCheck,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Retry'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: widget.onSignOut,
                        child: const Text('Sign Out'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        if (snapshot.data == true) {
          return widget.child;
        }

        return TermsAcceptanceScreen(
          uid: widget.uid,
          termsService: widget.termsService,
          onAccepted: () {
            setState(() {
              _acceptanceFuture = Future<bool>.value(true);
            });
          },
          onSignOut: widget.onSignOut,
        );
      },
    );
  }
}

/// Primary shell and dashboard screen for Privacy Guard.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.themeController,
    required this.authService,
    this.scanService,
    this.documentScanService,
    this.predictionService,
    this.notificationService,
    this.biometricService,
  });

  final ThemeController themeController;
  final AuthService authService;
  final PrivacyScanService? scanService;
  final DocumentScanService? documentScanService;
  final MlPredictionService? predictionService;
  final NotificationService? notificationService;
  final BiometricAuthService? biometricService;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _currentIndex = 0;
  StreamSubscription<NotificationTapAction>? _notificationTapSub;

  NotificationService get _notifications =>
      widget.notificationService ?? NotificationService.instance;
  BiometricAuthService get _biometrics =>
      widget.biometricService ?? BiometricAuthService.instance;

  @override
  void initState() {
    super.initState();
    if (widget.authService.isFirebaseConfigured &&
        widget.authService.currentUser != null) {
      unawaited(widget.authService.syncCurrentUserProfile());
    }
    _notificationTapSub = _notifications.onNotificationTap.listen(
      _handleNotificationTap,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final initial = await _notifications.getInitialNotificationAction();
      if (initial != null && mounted) {
        await _handleNotificationTap(initial);
      }
      final currentUser = widget.authService.currentUser;
      if (mounted &&
          currentUser != null &&
          _biometrics.hasRecentInteractiveEmailLogin) {
        await _maybeOfferBiometricEnrollment(currentUser.uid);
      }
      if (mounted) {
        await _notifications.ensurePermissionWithRationale(context);
      }
    });
  }

  Future<void> _maybeOfferBiometricEnrollment(String uid) async {
    _biometrics.clearInteractiveEmailLoginFlag();
    if (await _biometrics.hasPromptedEnrollment(uid) ||
        await _biometrics.isBiometricEnabled(uid)) {
      return;
    }
    await _biometrics.markEnrollmentPrompted(uid);
    if (!mounted) return;

    final shouldEnable = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enable Biometric Login?'),
        content: const Text(
          'Use your fingerprint or face unlock to access Privacy Guard on future launches. Your password and biometric data are never stored.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not Now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Enable'),
          ),
        ],
      ),
    );

    if (shouldEnable != true || !mounted) return;

    final outcome = await _biometrics.authenticate(
      reason: 'Confirm your fingerprint or face to enable Biometric Login',
    );
    if (!mounted) return;

    switch (outcome) {
      case BiometricAuthOutcome.authenticated:
        await _biometrics.setBiometricEnabled(uid, true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Biometric login enabled for future launches.'),
            ),
          );
        }
      case BiometricAuthOutcome.notSupported:
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Biometrics Not Supported'),
            content: const Text(
              'This device does not support biometric authentication. You can continue signing in with email and password.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      case BiometricAuthOutcome.notEnrolled:
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('No Biometrics Enrolled'),
            content: const Text(
              'No fingerprint or face unlock is enrolled in Android Settings. You can enroll one in device settings and enable Biometric Login later in Settings.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      case BiometricAuthOutcome.failedOrCanceled:
      case BiometricAuthOutcome.error:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Biometric verification was not completed. Biometric login remains disabled.',
            ),
          ),
        );
    }
  }

  @override
  void dispose() {
    _notificationTapSub?.cancel();
    super.dispose();
  }

  Future<void> _handleNotificationTap(NotificationTapAction tap) async {
    if (!mounted) return;
    if (tap.action == 'app_detail' &&
        tap.packageName != null &&
        tap.packageName!.isNotEmpty) {
      final scanService = widget.scanService ?? PrivacyScanService();
      try {
        final audited = await scanService.inspectSingleApp(tap.packageName!);
        if (!mounted) return;
        final severityColor = switch (audited.highestSeverity) {
          RiskSeverity.high => context.dangerColor,
          RiskSeverity.medium => context.warningColor,
          RiskSeverity.low => context.protectedColor,
        };
        final severityLabel = switch (audited.highestSeverity) {
          RiskSeverity.high => 'High',
          RiskSeverity.medium => 'Medium',
          RiskSeverity.low => 'Low',
        };
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AppDetailReportScreen(
              entry: AppScanEntry(
                appName: audited.appName,
                packageName: audited.packageName,
                status: AppScanStatus.completed,
                iconBytes: audited.iconBytes,
                auditedApp: audited,
              ),
              severityColor: severityColor,
              severityLabel: severityLabel,
              onOpenSettings: () => scanService.openAppSettings(audited.packageName),
            ),
          ),
        );
        return;
      } catch (_) {
        // Fall back to Security Scan tab if package inspection fails.
      }
    }
    _selectTab(2);
  }

  static const List<String> _titles = [
    'Privacy Guard',
    'App Permissions',
    'Security Scan',
    'Privacy Tips',
    'Settings',
  ];

  void _selectTab(int index) {
    if (_currentIndex == index) return;
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    debugPrint('[PrivacyGuard][Dashboard] Building Research Predictions card');
    final primary = context.colors.primary;
    final purple = context.purpleAccent;

    final pages = [
      _DashboardOverview(
        onNavigateTab: _selectTab,
        userName: widget.authService.currentUser?.displayName,
        predictionService: widget.predictionService,
      ),
      const AppPermissionsScreen(),
      SecurityScanScreen(
        scanService: widget.scanService,
        documentScanService: widget.documentScanService,
        notificationService: widget.notificationService,
      ),
      const PrivacyTipsScreen(),
      SettingsScreen(
        themeController: widget.themeController,
        authService: widget.authService,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: [
            Container(
              height: 38,
              width: 38,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primary.withValues(alpha: 0.22),
                    purple.withValues(alpha: 0.22),
                  ],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: primary.withValues(alpha: 0.35),
                ),
              ),
              child: Icon(
                Icons.shield_rounded,
                color: primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _titles[_currentIndex],
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () => _selectTab(4),
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: TweenAnimationBuilder<double>(
                key: ValueKey<int>(_currentIndex),
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                builder: (context, t, child) {
                  return Opacity(
                    opacity: 0.72 + (0.28 * t),
                    child: Transform.translate(
                      offset: Offset(0, 6 * (1 - t)),
                      child: child,
                    ),
                  );
                },
                child: IndexedStack(
                  index: _currentIndex,
                  children: pages,
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: BoxDecoration(
              color: context.isDark
                  ? Colors.black.withValues(alpha: 0.35)
                  : Colors.white.withValues(alpha: 0.75),
              border: Border(
                top: BorderSide(color: context.colors.outline, width: 1),
              ),
            ),
            child: NavigationBar(
              backgroundColor: Colors.transparent,
          selectedIndex: _currentIndex,
          onDestinationSelected: _selectTab,
          animationDuration: const Duration(milliseconds: 350),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.space_dashboard_outlined),
              selectedIcon: Icon(Icons.space_dashboard_rounded),
              label: 'Dashboard',
            ),
            NavigationDestination(
              icon: Icon(Icons.admin_panel_settings_outlined),
              selectedIcon: Icon(Icons.admin_panel_settings_rounded),
              label: 'Permissions',
            ),
            NavigationDestination(
              icon: Icon(Icons.radar_outlined),
              selectedIcon: Icon(Icons.radar_rounded),
              label: 'Scan',
            ),
            NavigationDestination(
              icon: Icon(Icons.tips_and_updates_outlined),
              selectedIcon: Icon(Icons.tips_and_updates_rounded),
              label: 'Tips',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded),
              label: 'Settings',
            ),
          ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardOverview extends StatelessWidget {
  const _DashboardOverview({
    required this.onNavigateTab,
    this.userName,
    this.predictionService,
  });

  final ValueChanged<int> onNavigateTab;
  final String? userName;
  final MlPredictionService? predictionService;

  @override
  Widget build(BuildContext context) {
    debugPrint('[PrivacyGuard][Dashboard] Building Research Predictions card');
    final primary = context.colors.primary;
    final purple = context.purpleAccent;
    final protected = context.protectedColor;
    final warning = context.warningColor;
    final greetingName =
        (userName != null && userName!.trim().isNotEmpty) ? userName! : 'Guardian';

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        // Welcome Header
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Device Security Center',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: purple,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Welcome back, $greetingName',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.textPrimary,
                          letterSpacing: -0.3,
                        ),
                  ),
                ],
              ),
            ),
            StatusBadge(
              label: 'Local Audit',
              color: protected,
              icon: Icons.verified_user_outlined,
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Hero Privacy Score & Status Card
        PrivacyStatusCard(
          score: 86,
          badgeLabel: 'Protected',
          statusTitle: 'Privacy Overview',
          statusSubtitle:
              'Your device protection posture is strong. Review permission watchlists or run a local audit.',
          onReviewTap: () => onNavigateTab(1),
        ),
        const SizedBox(height: 16),

        // 2x2 Liquid Glass Quick Action Grid matching reference layout
        Row(
          children: [
            Expanded(
              child: _QuickGlassTile(
                icon: Icons.verified_user_outlined,
                accent: primary,
                label: 'Security Scan',
                onTap: () => onNavigateTab(2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _QuickGlassTile(
                icon: Icons.grid_view_rounded,
                accent: purple,
                label: 'App Analysis',
                onTap: () => onNavigateTab(2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _QuickGlassTile(
                icon: Icons.admin_panel_settings_outlined,
                accent: protected,
                label: 'Permission Manager',
                onTap: () => onNavigateTab(1),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _QuickGlassTile(
                icon: Icons.science_outlined,
                accent: primary,
                label: 'Cyber Device Lab',
                onTap: () => onNavigateTab(2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Research Predictions Section (ML + SHAP) — visible above Protection Sections
        const SectionHeader(
          title: 'Research Predictions',
          subtitle: 'Machine Learning-Based Privacy Protection Analysis',
        ),
        const SizedBox(height: 10),
        GlassCard(
          onTap: () {
            Navigator.of(context).push(
              PageRouteBuilder<void>(
                transitionDuration: const Duration(milliseconds: 280),
                reverseTransitionDuration: const Duration(milliseconds: 220),
                pageBuilder: (_, _, _) => BehaviorPredictorScreen(
                  predictionService: predictionService,
                ),
                transitionsBuilder: (_, animation, _, child) {
                  final curved = CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  );
                  return FadeTransition(
                    opacity: curved,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0.04, 0),
                        end: Offset.zero,
                      ).animate(curved),
                      child: child,
                    ),
                  );
                },
              ),
            );
          },
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                  Row(
                    children: [
                      Container(
                        height: 42,
                        width: 42,
                        decoration: BoxDecoration(
                          color: purple.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.psychology_alt_rounded,
                          color: purple,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Research Behavior Predictor',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: context.textPrimary,
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'ML-powered Privacy Protection Analysis',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: purple,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => BehaviorPredictorScreen(
                              predictionService: predictionService,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.analytics_outlined),
                      label: const Text(
                        'View Prediction Results',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 22),

        // Quick Action Cards
        const SectionHeader(
          title: 'Protection Sections',
          subtitle: 'Jump directly to any security module',
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final useTwoColumns = constraints.maxWidth >= 340;
            if (useTwoColumns) {
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _QuickActionCard(
                          icon: Icons.admin_panel_settings_rounded,
                          accentColor: primary,
                          title: 'App Permissions',
                          subtitle: '6 categories',
                          onTap: () => onNavigateTab(1),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _QuickActionCard(
                          icon: Icons.radar_rounded,
                          accentColor: purple,
                          title: 'Security Scan',
                          subtitle: 'Audit ready',
                          onTap: () => onNavigateTab(2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _QuickActionCard(
                          icon: Icons.tips_and_updates_rounded,
                          accentColor: protected,
                          title: 'Privacy Tips',
                          subtitle: '5 guides',
                          onTap: () => onNavigateTab(3),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _QuickActionCard(
                          icon: Icons.tune_rounded,
                          accentColor: warning,
                          title: 'Settings',
                          subtitle: 'Preferences',
                          onTap: () => onNavigateTab(4),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            }

            return Column(
              children: [
                FeatureTileCard(
                  icon: Icons.admin_panel_settings_rounded,
                  accentColor: primary,
                  title: 'App Permissions',
                  subtitle: 'Camera, mic, location, contacts & storage.',
                  statusLabel: 'Configure',
                  onTap: () => onNavigateTab(1),
                ),
                const SizedBox(height: 12),
                FeatureTileCard(
                  icon: Icons.radar_rounded,
                  accentColor: purple,
                  title: 'Security Scan',
                  subtitle: 'Run an interactive device security audit.',
                  statusLabel: 'Ready',
                  onTap: () => onNavigateTab(2),
                ),
                const SizedBox(height: 12),
                FeatureTileCard(
                  icon: Icons.tips_and_updates_rounded,
                  accentColor: protected,
                  title: 'Privacy Tips',
                  subtitle: 'Best practices for Android security.',
                  statusLabel: '5 Guides',
                  onTap: () => onNavigateTab(3),
                ),
                const SizedBox(height: 12),
                FeatureTileCard(
                  icon: Icons.tune_rounded,
                  accentColor: warning,
                  title: 'Settings',
                  subtitle: 'Alerts, biometric lock & preferences.',
                  statusLabel: 'Options',
                  onTap: () => onNavigateTab(4),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),

        // Recent Security Activity
        const SectionHeader(
          title: 'Recent Security Activity',
          subtitle: 'Latest local protection events',
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                _ActivityRow(
                  icon: Icons.verified_user_outlined,
                  color: protected,
                  title: 'Permission Watchlist Active',
                  subtitle: 'Camera, Microphone & Location are monitored',
                  timeLabel: 'Active',
                ),
                Divider(height: 1, color: context.colors.outline),
                _ActivityRow(
                  icon: Icons.fingerprint_rounded,
                  color: purple,
                  title: 'Biometric Lock Standby',
                  subtitle: 'Enable app lock in Settings for extra security',
                  timeLabel: 'Recommended',
                ),
                Divider(height: 1, color: context.colors.outline),
                _ActivityRow(
                  icon: Icons.lock_outline_rounded,
                  color: primary,
                  title: 'Local-First Privacy Mode',
                  subtitle: 'Zero external telemetry or cloud tracking',
                  timeLabel: 'Verified',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Featured Tip
        SectionHeader(
          title: 'Featured Privacy Tip',
          actionLabel: 'See all',
          onActionTap: () => onNavigateTab(3),
        ),
        const SizedBox(height: 10),
        const TipCard(
          icon: Icons.location_off_outlined,
          category: 'Permissions',
          title: 'Limit Background Location Access',
          description:
              'Set location access to "While Using the App" wherever possible to prevent unnecessary background tracking.',
          readTime: '1 min read',
        ),
        ],
      ),
    );
  }
}

class _QuickGlassTile extends StatelessWidget {
  const _QuickGlassTile({
    required this.icon,
    required this.accent,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      borderRadius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 44,
            width: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.18),
                  blurRadius: 10,
                ),
              ],
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: context.textPrimary,
                ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color accentColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.2 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.cardRadius),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      height: 42,
                      width: 42,
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: accentColor.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Icon(icon, color: accentColor, size: 22),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: context.textMuted,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.textMuted,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.timeLabel,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String timeLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            height: 38,
            width: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.textSecondary,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusBadge(label: timeLabel, color: color),
        ],
      ),
    );
  }
}
