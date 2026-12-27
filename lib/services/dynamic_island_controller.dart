import 'dart:async';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';

/// Visual state of the in-app Dynamic Island-style status pill.
enum DynamicIslandMode {
  startup,
  idle,
  active,
  completed,
  error,
}

/// Centralized activity state manager for the app-wide Dynamic Island widget.
class DynamicIslandController extends ChangeNotifier {
  DynamicIslandController();

  static final DynamicIslandController instance = DynamicIslandController();

  DynamicIslandMode _mode = DynamicIslandMode.idle;
  bool _isExpanded = false;
  bool _hasTriggeredStartup = false;

  String _idleTitle = 'Shield Active';
  String _idleSubtitle = 'Device protection ready';
  IconData _idleIcon = Icons.shield_outlined;

  String _title = 'Shield Active';
  String _subtitle = 'Device protection ready';
  double? _progress;
  Uint8List? _iconBytes;
  IconData _iconData = Icons.shield_outlined;
  Color? _accentColor;

  Timer? _autoResetTimer;

  DynamicIslandMode get mode => _mode;
  bool get isExpanded => _isExpanded;
  String get title => _title;
  String get subtitle => _subtitle;
  double? get progress => _progress;
  Uint8List? get iconBytes => _iconBytes;
  IconData get iconData => _iconData;
  Color? get accentColor => _accentColor;

  void _cancelTimer() {
    _autoResetTimer?.cancel();
    _autoResetTimer = null;
  }

  /// Displays the initial startup animation once per app session.
  void triggerStartup({
    Duration duration = const Duration(milliseconds: 2200),
  }) {
    if (_hasTriggeredStartup) return;
    _hasTriggeredStartup = true;
    _cancelTimer();
    _mode = DynamicIslandMode.startup;
    _isExpanded = false;
    _title = 'Privacy Guard Active';
    _subtitle = 'Local-first protection initialized';
    _progress = null;
    _iconBytes = null;
    _iconData = Icons.shield_rounded;
    _accentColor = null;
    notifyListeners();

    _autoResetTimer = Timer(duration, () {
      if (_mode == DynamicIslandMode.startup) {
        returnToIdle();
      }
    });
  }

  /// Updates the contextual idle label (does not interrupt active scans).
  void setIdleContext({
    required String title,
    required String subtitle,
    IconData icon = Icons.shield_outlined,
  }) {
    _idleTitle = title;
    _idleSubtitle = subtitle;
    _idleIcon = icon;

    if (_mode == DynamicIslandMode.idle) {
      _title = _idleTitle;
      _subtitle = _idleSubtitle;
      _iconData = _idleIcon;
      _iconBytes = null;
      _progress = null;
      _accentColor = null;
      notifyListeners();
    }
  }

  /// Updates live activity (e.g., sequential app or document scan progress).
  void updateActivity({
    required String title,
    String? subtitle,
    double? progress,
    Uint8List? iconBytes,
    IconData iconData = Icons.radar_rounded,
    Color? accentColor,
    bool expand = false,
  }) {
    _cancelTimer();
    final wasActive = _mode == DynamicIslandMode.active;
    _mode = DynamicIslandMode.active;
    if (expand || !wasActive) {
      _isExpanded = true;
    }
    _title = title;
    _subtitle = subtitle ?? 'Activity in progress';
    _progress = progress?.clamp(0.0, 1.0);
    _iconBytes = iconBytes;
    _iconData = iconData;
    _accentColor = accentColor;
    notifyListeners();
  }

  /// Shows a brief completion state (e.g., scan summary or settings saved)
  /// before transitioning smoothly back to compact idle mode.
  void showCompleted({
    required String title,
    String? subtitle,
    IconData icon = Icons.verified_user_rounded,
    Color? accentColor,
    Duration duration = const Duration(seconds: 4),
    bool expand = false,
  }) {
    _cancelTimer();
    _mode = DynamicIslandMode.completed;
    if (expand) {
      _isExpanded = true;
    }
    _title = title;
    _subtitle = subtitle ?? 'Completed';
    _progress = null;
    _iconBytes = null;
    _iconData = icon;
    _accentColor = accentColor;
    notifyListeners();

    _autoResetTimer = Timer(duration, returnToIdle);
  }

  /// Shows a brief error/warning state before returning to compact idle mode.
  void showError({
    required String title,
    String? subtitle,
    Duration duration = const Duration(seconds: 4),
  }) {
    _cancelTimer();
    _mode = DynamicIslandMode.error;
    _title = title;
    _subtitle = subtitle ?? 'Action interrupted';
    _progress = null;
    _iconBytes = null;
    _iconData = Icons.error_outline_rounded;
    _accentColor = const Color(0xFFEF4444);
    notifyListeners();

    _autoResetTimer = Timer(duration, returnToIdle);
  }

  /// Returns to compact idle mode.
  void returnToIdle() {
    _cancelTimer();
    _mode = DynamicIslandMode.idle;
    _isExpanded = false;
    _title = _idleTitle;
    _subtitle = _idleSubtitle;
    _progress = null;
    _iconBytes = null;
    _iconData = _idleIcon;
    _accentColor = null;
    notifyListeners();
  }

  void toggleExpanded() {
    _isExpanded = !_isExpanded;
    notifyListeners();
  }

  void setExpanded(bool expanded) {
    if (_isExpanded == expanded) return;
    _isExpanded = expanded;
    notifyListeners();
  }

  @override
  void dispose() {
    _cancelTimer();
    super.dispose();
  }
}
