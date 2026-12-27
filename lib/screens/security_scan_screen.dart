import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../services/document_scan_service.dart';
import '../services/dynamic_island_controller.dart';
import '../services/notification_service.dart';
import '../services/privacy_scan_service.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';
import '../widgets/status_badge.dart';

enum _ScannerMode { full, apps, documents }

/// Cyber Device Lab screen providing:
/// 1. Full Device Scan (automatic app + shared-storage file discovery & sequential scan).
/// 2. Sequential Installed App Scanner (Android PackageManager).
/// 3. Local-only PDF, OCR, DOCX, Image & Text File Scanner (Android SAF).
class SecurityScanScreen extends StatefulWidget {
  const SecurityScanScreen({
    super.key,
    this.scanService,
    this.documentScanService,
    this.notificationService,
  });

  final PrivacyScanService? scanService;
  final DocumentScanService? documentScanService;
  final NotificationService? notificationService;

  @override
  State<SecurityScanScreen> createState() => _SecurityScanScreenState();
}

class _SecurityScanScreenState extends State<SecurityScanScreen>
    with WidgetsBindingObserver {
  late final PrivacyScanService _scanService;
  late final DocumentScanService _docService;
  late final NotificationService _notifications;
  bool _isAppInBackground = false;

  _ScannerMode _mode = _ScannerMode.full;

  // Full Device Scan orchestration state
  bool _isFullScanning = false;
  bool _fullScanCancelled = false;
  bool _fullScanFinished = false;
  int _fullScanRunId = 0;
  String? _currentScanningItemName;
  String? _currentScanningItemType;
  int _inaccessibleCount = 0;
  bool? _storagePermissionGranted;
  Duration? _fullScanDuration;
  String? _fullError;

  // Sequential App Scanner state (4-state workflow)
  bool _isScanningApps = false;
  bool _appScanCancelled = false;
  bool _appScanFinished = false;
  int _appScanRunId = 0;
  AppScanEntry? _activeApp;
  int _activeAppNumber = 0;
  int _totalDiscoveredApps = 0;
  List<AppScanEntry> _completedApps = const [];
  List<AppScanEntry> _failedApps = const [];
  List<AppScanEntry> _waitingApps = const [];
  List<AppScanEntry> _appEntries = const [];
  Duration? _appScanDuration;
  String? _appError;

  // Sequential Document & File Scanner state
  bool _isScanningDocs = false;
  bool _docScanCancelled = false;
  bool _docScanFinished = false;
  int _docScanRunId = 0;
  List<DocumentScanItem> _docItems = const [];
  String? _docError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scanService = widget.scanService ?? PrivacyScanService();
    _docService = widget.documentScanService ?? DocumentScanService();
    _notifications = widget.notificationService ?? NotificationService.instance;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fullScanCancelled = true;
    _appScanCancelled = true;
    _docScanCancelled = true;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final backgrounded = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden;
    _isAppInBackground = backgrounded;
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
    }
  }

  bool _shouldUpdateForeground(int index, int total) {
    return total <= 12 || index == 0 || index == total - 1 || index % 3 == 0;
  }

  Future<void> _startFullDeviceScan() async {
    if (_isFullScanning || _isScanningApps || _isScanningDocs) return;
    unawaited(_notifications.ensurePermissionWithRationale(context));
    _notifications.resetSessionDeduplication();
    final runId = ++_fullScanRunId;
    final stopwatch = Stopwatch()..start();

    setState(() {
      _isFullScanning = true;
      _fullScanCancelled = false;
      _fullScanFinished = false;
      _fullError = null;
      _currentScanningItemName = 'Discovering accessible apps & files...';
      _currentScanningItemType = 'Discovery';
      _inaccessibleCount = 0;
      _storagePermissionGranted = null;
      _fullScanDuration = null;
      _appEntries = const [];
      _docItems = const [];
    });

    try {
      // 1. Discover apps & shared-storage files (deduplicated).
      final discovery = await _scanService.discoverApps();
      if (!mounted || runId != _fullScanRunId || _fullScanCancelled) return;

      final seenPackages = <String>{};
      final uniqueApps = <AppScanEntry>[];
      for (final app in discovery.apps) {
        if (seenPackages.add(app.packageName)) {
          uniqueApps.add(app);
        }
      }

      SharedFileDiscoveryResult fileDiscovery;
      try {
        fileDiscovery = await _docService.discoverSharedFiles();
      } on PrivacyScanFailure catch (e) {
        fileDiscovery = SharedFileDiscoveryResult(
          files: const [],
          inaccessibleCount: 1,
          permissionGranted: false,
        );
        if (mounted && runId == _fullScanRunId) {
          _fullError = e.message;
        }
      }
      if (!mounted || runId != _fullScanRunId || _fullScanCancelled) return;

      final seenUris = <String>{};
      final uniqueFiles = <DocumentScanItem>[];
      for (final file in fileDiscovery.files) {
        if (seenUris.add(file.uri)) {
          uniqueFiles.add(file);
        }
      }

      setState(() {
        _appEntries = uniqueApps;
        _docItems = uniqueFiles;
        _inaccessibleCount = fileDiscovery.inaccessibleCount;
        _storagePermissionGranted = fileDiscovery.permissionGranted;
      });

      // 2. Scan applications sequentially, one by one, updating each immediately.
      final totalItems = _appEntries.length + _docItems.length;
      final island = DynamicIslandController.instance;
      unawaited(
        _notifications.startForegroundScan(
          title: 'Privacy Guard Scanning',
          body: 'Scanning $totalItems accessible items...',
          max: totalItems,
        ),
      );
      for (var i = 0; i < _appEntries.length; i++) {
        if (!mounted || runId != _fullScanRunId || _fullScanCancelled) break;
        final current = _appEntries[i];
        island.updateActivity(
          title: 'Scanning ${current.appName}',
          subtitle: 'App ${i + 1} of ${_appEntries.length}',
          progress: totalItems > 0 ? (i + 1) / totalItems : null,
          iconBytes: current.iconBytes,
          iconData: Icons.android_rounded,
        );
        if (_shouldUpdateForeground(i, totalItems)) {
          unawaited(
            _notifications.updateForegroundScan(
              title: 'Scanning ${current.appName}',
              body: 'App ${i + 1} of ${_appEntries.length}',
              progress: i + 1,
              max: totalItems,
            ),
          );
        }
        final scanningList = List<AppScanEntry>.from(_appEntries);
        scanningList[i] = current.copyWith(status: AppScanStatus.scanning);
        _appEntries = scanningList;
        _currentScanningItemName = current.appName;
        _currentScanningItemType = 'Android App';
        if (!_isAppInBackground) {
          setState(() {});
        }
        await Future<void>.delayed(Duration.zero);
        if (!mounted || runId != _fullScanRunId || _fullScanCancelled) break;

        try {
          final audited =
              await _scanService.inspectSingleApp(current.packageName);
          if (!mounted || runId != _fullScanRunId || _fullScanCancelled) break;
          unawaited(_notifications.notifyAppRisk(audited));
          final updated = List<AppScanEntry>.from(_appEntries);
          updated[i] = current.copyWith(
            status: AppScanStatus.completed,
            iconBytes: audited.iconBytes,
            auditedApp: audited,
          );
          _appEntries = updated;
          if (!_isAppInBackground) {
            setState(() {});
          }
        } catch (e) {
          if (!mounted || runId != _fullScanRunId || _fullScanCancelled) break;
          final updated = List<AppScanEntry>.from(_appEntries);
          updated[i] = current.copyWith(
            status: AppScanStatus.failed,
            error: e.toString(),
          );
          _appEntries = updated;
          if (!_isAppInBackground) {
            setState(() {});
          }
        }
        await Future<void>.delayed(Duration.zero);
      }

      // 3. Scan discovered shared-storage files sequentially, one by one.
      for (var i = 0; i < _docItems.length; i++) {
        if (!mounted || runId != _fullScanRunId || _fullScanCancelled) break;
        final current = _docItems[i];
        final overallIndex = _appEntries.length + i;
        island.updateActivity(
          title: 'Scanning ${current.name}',
          subtitle: 'File ${i + 1} of ${_docItems.length}',
          progress: totalItems > 0 ? (overallIndex + 1) / totalItems : null,
          iconData: Icons.description_outlined,
        );
        if (_shouldUpdateForeground(overallIndex, totalItems)) {
          unawaited(
            _notifications.updateForegroundScan(
              title: 'Scanning ${current.name}',
              body: 'File ${i + 1} of ${_docItems.length}',
              progress: overallIndex + 1,
              max: totalItems,
            ),
          );
        }
        final scanningDocs = List<DocumentScanItem>.from(_docItems);
        scanningDocs[i] = current.copyWith(status: DocumentScanStatus.scanning);
        _docItems = scanningDocs;
        _currentScanningItemName = current.name;
        _currentScanningItemType = current.fileType.toUpperCase();
        if (!_isAppInBackground) {
          setState(() {});
        }
        await Future<void>.delayed(Duration.zero);
        if (!mounted || runId != _fullScanRunId || _fullScanCancelled) break;

        final scanned = await _docService.scanDocument(current);
        if (!mounted || runId != _fullScanRunId || _fullScanCancelled) break;
        if (scanned.findings.isNotEmpty) {
          final docSeverity = scanned.findings
                  .any((f) => f.severity == RiskSeverity.high)
              ? RiskSeverity.high
              : RiskSeverity.medium;
          unawaited(
            _notifications.notifyFileAlert(
              fileName: scanned.name,
              severity: docSeverity,
              findingCount: scanned.findings.length,
            ),
          );
        }
        final updatedDocs = List<DocumentScanItem>.from(_docItems);
        updatedDocs[i] = scanned;
        _docItems = updatedDocs;
        if (!_isAppInBackground) {
          setState(() {});
        }
        await Future<void>.delayed(Duration.zero);
      }

      stopwatch.stop();
      unawaited(_notifications.stopForegroundScan());
      debugPrint(
        '[PrivacyGuard][FullScan] apps=${_appEntries.length}, '
        'files=${_docItems.length}, inaccessible=$_inaccessibleCount, '
        'durationMs=${stopwatch.elapsedMilliseconds}',
      );
      if (mounted && runId == _fullScanRunId) {
        if (!_fullScanCancelled) {
          final completed = _appEntries
              .where((e) => e.status == AppScanStatus.completed)
              .toList();
          final high = completed
              .where((e) => e.auditedApp?.highestSeverity == RiskSeverity.high)
              .length;
          final med = completed
              .where((e) => e.auditedApp?.highestSeverity == RiskSeverity.medium)
              .length;
          final low = completed
              .where((e) => e.auditedApp?.highestSeverity == RiskSeverity.low)
              .length;
          island.showCompleted(
            title: 'Device Report Ready',
            subtitle: '${completed.length} apps · ${high}H · ${med}M · ${low}L',
          );
          unawaited(
            _notifications.notifyScanComplete(
              totalApps: completed.length,
              highCount: high,
              mediumCount: med,
              lowCount: low,
              totalFiles: _docItems.length,
            ),
          );
        }
        setState(() {
          _isFullScanning = false;
          _fullScanFinished = !_fullScanCancelled;
          _currentScanningItemName = null;
          _currentScanningItemType = null;
          _fullScanDuration = stopwatch.elapsed;
        });
      }
    } on PrivacyScanFailure catch (e) {
      stopwatch.stop();
      DynamicIslandController.instance.showError(
        title: 'Scan Interrupted',
        subtitle: e.message,
      );
      if (mounted && runId == _fullScanRunId) {
        setState(() {
          _isFullScanning = false;
          _fullError = e.message;
          _currentScanningItemName = null;
          _currentScanningItemType = null;
        });
      }
    } catch (e) {
      stopwatch.stop();
      DynamicIslandController.instance.showError(
        title: 'Scan Failed',
        subtitle: '$e',
      );
      if (mounted && runId == _fullScanRunId) {
        setState(() {
          _isFullScanning = false;
          _fullError = 'Unexpected full scan error: $e';
          _currentScanningItemName = null;
          _currentScanningItemType = null;
        });
      }
    }
  }

  void _cancelFullScan() {
    if (!_isFullScanning) return;
    DynamicIslandController.instance.returnToIdle();
    _notifications.stopForegroundScan();
    setState(() {
      _fullScanCancelled = true;
      _isFullScanning = false;
      _currentScanningItemName = null;
      _currentScanningItemType = null;
    });
  }

  Future<void> _startAppScan() async {
    if (_isScanningApps || _isFullScanning) return;
    unawaited(_notifications.ensurePermissionWithRationale(context));
    _notifications.resetSessionDeduplication();
    final runId = ++_appScanRunId;
    final stopwatch = Stopwatch()..start();

    setState(() {
      _isScanningApps = true;
      _appScanCancelled = false;
      _appScanFinished = false;
      _appError = null;
      _activeApp = null;
      _activeAppNumber = 0;
      _totalDiscoveredApps = 0;
      _completedApps = const [];
      _failedApps = const [];
      _waitingApps = const [];
      _appEntries = const [];
      _appScanDuration = null;
    });

    try {
      final discovery = await _scanService.discoverApps();
      if (!mounted || runId != _appScanRunId || _appScanCancelled) return;

      final queue = discovery.apps;
      setState(() {
        _totalDiscoveredApps = queue.length;
        _waitingApps = queue;
      });

      if (queue.isEmpty) {
        stopwatch.stop();
        setState(() {
          _isScanningApps = false;
          _appScanFinished = true;
          _appScanDuration = stopwatch.elapsed;
        });
        return;
      }

      unawaited(
        _notifications.startForegroundScan(
          title: 'Privacy Guard App Scan',
          body: 'Scanning ${queue.length} installed applications...',
          max: queue.length,
        ),
      );

      for (var i = 0; i < queue.length; i++) {
        if (!mounted || runId != _appScanRunId || _appScanCancelled) break;
        final current = queue[i].copyWith(status: AppScanStatus.scanning);

        DynamicIslandController.instance.updateActivity(
          title: 'Scanning ${current.appName}',
          subtitle: '${i + 1} of ${queue.length}',
          progress: (i + 1) / queue.length,
          iconBytes: current.iconBytes,
          iconData: Icons.android_rounded,
        );
        unawaited(
          _notifications.updateForegroundScan(
            title: 'Scanning ${current.appName}',
            body: '${i + 1} of ${queue.length} applications',
            progress: i + 1,
            max: queue.length,
          ),
        );

        // STATE 2: Show ONLY the currently scanning app in the active card.
        setState(() {
          _activeApp = current;
          _activeAppNumber = i + 1;
          _waitingApps = queue.sublist(i + 1);
        });
        await Future<void>.delayed(Duration.zero);
        if (!mounted || runId != _appScanRunId || _appScanCancelled) break;

        try {
          final audited =
              await _scanService.inspectSingleApp(current.packageName);
          if (!mounted || runId != _appScanRunId || _appScanCancelled) break;
          await _notifications.notifyAppRisk(audited);
          final completed = current.copyWith(
            status: AppScanStatus.completed,
            iconBytes: audited.iconBytes,
            auditedApp: audited,
          );
          // STATE 3: Move finished app into Completed Applications immediately.
          setState(() {
            _activeApp = null;
            _completedApps = [..._completedApps, completed];
            _appEntries = [..._completedApps, ..._failedApps];
          });
        } catch (e) {
          if (!mounted || runId != _appScanRunId || _appScanCancelled) break;
          final failed = current.copyWith(
            status: AppScanStatus.failed,
            error: e.toString(),
          );
          setState(() {
            _activeApp = null;
            _failedApps = [..._failedApps, failed];
            _appEntries = [..._completedApps, ..._failedApps];
          });
        }
        await Future<void>.delayed(Duration.zero);
      }

      stopwatch.stop();
      unawaited(_notifications.stopForegroundScan());
      // STATE 4: Remove active scanning card and show final completion summary.
      if (mounted && runId == _appScanRunId) {
        if (!_appScanCancelled) {
          final high = _completedApps
              .where((e) => e.auditedApp?.highestSeverity == RiskSeverity.high)
              .length;
          final med = _completedApps
              .where((e) => e.auditedApp?.highestSeverity == RiskSeverity.medium)
              .length;
          final low = _completedApps
              .where((e) => e.auditedApp?.highestSeverity == RiskSeverity.low)
              .length;
          DynamicIslandController.instance.showCompleted(
            title: 'App Scan Complete',
            subtitle:
                '${_completedApps.length} apps · ${high}H · ${med}M · ${low}L',
          );
          await _notifications.notifyScanComplete(
            totalApps: _completedApps.length,
            highCount: high,
            mediumCount: med,
            lowCount: low,
          );
        }
        setState(() {
          _activeApp = null;
          _waitingApps = const [];
          _isScanningApps = false;
          _appScanFinished = !_appScanCancelled;
          _appScanDuration = stopwatch.elapsed;
        });
      }
    } on PrivacyScanFailure catch (e) {
      stopwatch.stop();
      DynamicIslandController.instance.showError(
        title: 'App Scan Failed',
        subtitle: e.message,
      );
      if (mounted && runId == _appScanRunId) {
        setState(() {
          _activeApp = null;
          _waitingApps = const [];
          _isScanningApps = false;
          _appError = e.message;
        });
      }
    } catch (e) {
      stopwatch.stop();
      DynamicIslandController.instance.showError(
        title: 'App Scan Failed',
        subtitle: '$e',
      );
      if (mounted && runId == _appScanRunId) {
        setState(() {
          _activeApp = null;
          _waitingApps = const [];
          _isScanningApps = false;
          _appError = 'Unexpected scan error: $e';
        });
      }
    }
  }

  void _cancelAppScan() {
    if (!_isScanningApps) return;
    DynamicIslandController.instance.returnToIdle();
    _notifications.stopForegroundScan();
    setState(() {
      _appScanCancelled = true;
      _isScanningApps = false;
      _activeApp = null;
      _waitingApps = const [];
    });
  }

  Future<void> _pickFiles({required bool folder}) async {
    setState(() => _docError = null);
    try {
      final picked = folder
          ? await _docService.pickFolder()
          : await _docService.pickFiles();
      if (!mounted) return;
      if (picked.isEmpty) return;
      setState(() {
        _docItems = picked;
        _docScanFinished = false;
        _docScanCancelled = false;
      });
    } on PrivacyScanFailure catch (e) {
      if (mounted) setState(() => _docError = e.message);
    }
  }

  Future<void> _startDocScan() async {
    if (_isScanningDocs || _docItems.isEmpty) return;
    final runId = ++_docScanRunId;

    setState(() {
      _isScanningDocs = true;
      _docScanCancelled = false;
      _docScanFinished = false;
      _docError = null;
      _docItems = _docItems
          .map((item) => item.copyWith(status: DocumentScanStatus.waiting))
          .toList();
    });

    for (var i = 0; i < _docItems.length; i++) {
      if (!mounted || runId != _docScanRunId || _docScanCancelled) break;
      final current = _docItems[i];
      DynamicIslandController.instance.updateActivity(
        title: 'Scanning ${current.name}',
        subtitle: 'File ${i + 1} of ${_docItems.length}',
        progress: (i + 1) / _docItems.length,
        iconData: Icons.description_outlined,
      );
      setState(() {
        final updated = List<DocumentScanItem>.from(_docItems);
        updated[i] = current.copyWith(status: DocumentScanStatus.scanning);
        _docItems = updated;
      });

      final scanned = await _docService.scanDocument(current);
      if (!mounted || runId != _docScanRunId || _appScanCancelled && false) {
        break;
      }
      if (!mounted || runId != _docScanRunId || _docScanCancelled) break;
      if (scanned.findings.isNotEmpty) {
        final docSeverity = scanned.findings
                .any((f) => f.severity == RiskSeverity.high)
            ? RiskSeverity.high
            : RiskSeverity.medium;
        await _notifications.notifyFileAlert(
          fileName: scanned.name,
          severity: docSeverity,
          findingCount: scanned.findings.length,
        );
      }
      setState(() {
        final updated = List<DocumentScanItem>.from(_docItems);
        updated[i] = scanned;
        _docItems = updated;
      });
    }

    if (mounted && runId == _docScanRunId) {
      if (!_docScanCancelled) {
        DynamicIslandController.instance.showCompleted(
          title: 'File Scan Complete',
          subtitle: '${_docItems.length} files analyzed locally',
        );
      }
      setState(() {
        _isScanningDocs = false;
        _docScanFinished = !_docScanCancelled;
      });
    }
  }

  void _cancelDocScan() {
    if (!_isScanningDocs) return;
    DynamicIslandController.instance.returnToIdle();
    setState(() {
      _docScanCancelled = true;
      _isScanningDocs = false;
    });
  }

  Future<void> _openSettings(String packageName) async {
    final opened = await _scanService.openAppSettings(packageName);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not open Android settings for $packageName.'),
        ),
      );
    }
  }

  Color _severityColor(BuildContext context, RiskSeverity severity) {
    switch (severity) {
      case RiskSeverity.high:
        return context.dangerColor;
      case RiskSeverity.medium:
        return context.warningColor;
      case RiskSeverity.low:
        return context.protectedColor;
    }
  }

  String _severityLabel(RiskSeverity severity) {
    switch (severity) {
      case RiskSeverity.high:
        return 'High';
      case RiskSeverity.medium:
        return 'Medium';
      case RiskSeverity.low:
        return 'Low';
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalAppsScanned = _appEntries
        .where((e) => e.status == AppScanStatus.completed)
        .length;
    final totalDocsScanned = _docItems
        .where((d) =>
            d.status == DocumentScanStatus.completed &&
            d.fileType.toLowerCase() == 'pdf')
        .length;
    final totalOtherFilesScanned = _docItems
        .where((d) =>
            d.status == DocumentScanStatus.completed &&
            d.fileType.toLowerCase() != 'pdf')
        .length;
    final totalFindingsCount = _appEntries
            .where((e) => e.auditedApp != null)
            .fold<int>(0, (sum, e) => sum + e.auditedApp!.findings.length) +
        _docItems.fold<int>(0, (sum, d) => sum + d.findings.length);
    final totalFailedCount = _appEntries
            .where((e) => e.status == AppScanStatus.failed)
            .length +
        _docItems
            .where((d) =>
                d.status == DocumentScanStatus.failed ||
                d.status == DocumentScanStatus.encrypted ||
                d.status == DocumentScanStatus.unsupported)
            .length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
      children: [
        // Scanner Mode Switcher
        SegmentedButton<_ScannerMode>(
          segments: const [
            ButtonSegment<_ScannerMode>(
              value: _ScannerMode.full,
              label: Text('Full Scan'),
              icon: Icon(Icons.security_rounded),
            ),
            ButtonSegment<_ScannerMode>(
              value: _ScannerMode.apps,
              label: Text('Apps'),
              icon: Icon(Icons.apps_rounded),
            ),
            ButtonSegment<_ScannerMode>(
              value: _ScannerMode.documents,
              label: Text('Files'),
              icon: Icon(Icons.description_outlined),
            ),
          ],
          selected: {_mode},
          onSelectionChanged: (sel) {
            if (sel.isNotEmpty) setState(() => _mode = sel.first);
          },
        ),
        const SizedBox(height: 16),

        // Combined Scan Results Summary (Feature 4)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              children: [
                _MiniStat(label: 'Apps', value: '$totalAppsScanned'),
                _MiniStat(label: 'PDF Docs', value: '$totalDocsScanned'),
                _MiniStat(label: 'Other Files', value: '$totalOtherFilesScanned'),
                _MiniStat(label: 'Findings', value: '$totalFindingsCount'),
                _MiniStat(label: 'Failed', value: '$totalFailedCount'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        if (_mode == _ScannerMode.full)
          ..._buildFullDeviceScanSection(context)
        else if (_mode == _ScannerMode.apps)
          ..._buildAppScannerSection(context)
        else
          ..._buildDocumentScannerSection(context),
      ],
    );
  }

  List<Widget> _buildFullDeviceScanSection(BuildContext context) {
    final primary = context.colors.primary;
    final protected = context.protectedColor;

    final totalItems = _appEntries.length + _docItems.length;
    final completedApps = _appEntries
        .where((e) => e.status == AppScanStatus.completed)
        .length;
    final failedApps =
        _appEntries.where((e) => e.status == AppScanStatus.failed).length;
    final waitingApps =
        _appEntries.where((e) => e.status == AppScanStatus.waiting).length;

    final completedDocs = _docItems
        .where((d) => d.status == DocumentScanStatus.completed)
        .length;
    final failedDocs = _docItems
        .where((d) =>
            d.status == DocumentScanStatus.failed ||
            d.status == DocumentScanStatus.encrypted ||
            d.status == DocumentScanStatus.unsupported)
        .length;
    final waitingDocs = _docItems
        .where((d) => d.status == DocumentScanStatus.waiting)
        .length;

    final scanningApps = _appEntries
        .where((e) => e.status == AppScanStatus.scanning)
        .length;
    final scanningDocs = _docItems
        .where((d) => d.status == DocumentScanStatus.scanning)
        .length;
    final scanningItems = scanningApps + scanningDocs;

    final processedItems =
        completedApps + failedApps + completedDocs + failedDocs;
    final waitingItems = waitingApps + waitingDocs;
    final failedItems = failedApps + failedDocs;
    final progress = totalItems == 0 ? 0.0 : processedItems / totalItems;

    return [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              context.surfaceHighlight,
              context.surfaceElevated,
              context.surfaceCard,
            ],
          ),
          border: Border.all(
            color: _isFullScanning
                ? primary.withValues(alpha: 0.5)
                : context.colors.outline,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.shield_outlined, color: primary, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _isFullScanning
                        ? 'Full Device Scan Running'
                        : (_fullScanFinished
                            ? 'Full Device Scan Complete'
                            : (_fullScanCancelled
                                ? 'Full Device Scan Cancelled'
                                : 'Full Device Scan')),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.textPrimary,
                        ),
                  ),
                ),
                StatusBadge(
                  label: _isFullScanning
                      ? 'Scanning'
                      : (_fullScanFinished ? 'Completed' : 'Ready'),
                  color: _isFullScanning ? primary : protected,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _currentScanningItemName != null
                  ? 'Current ($_currentScanningItemType): $_currentScanningItemName'
                  : (totalItems > 0
                      ? '$processedItems of $totalItems accessible items scanned'
                      : 'Automatically discovers & scans accessible Android apps and shared-storage files (Downloads, Documents, Pictures, Screenshots) locally.'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.textSecondary,
                    height: 1.4,
                  ),
            ),
            if (totalItems > 0) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: _fullScanFinished ? protected : primary,
                  backgroundColor: context.colors.outline.withValues(alpha: 0.4),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Completed: ${completedApps + completedDocs} • Scanning: $scanningItems • Waiting: $waitingItems • Failed: $failedItems • Inaccessible: $_inaccessibleCount',
                style: TextStyle(
                  color: context.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _isFullScanning ? null : _startFullDeviceScan,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      _fullScanFinished || _fullScanCancelled
                          ? 'Restart Full Scan'
                          : 'Full Device Scan',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                if (_isFullScanning) ...[
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: _cancelFullScan,
                    icon: const Icon(Icons.stop_rounded),
                    label: const Text('Cancel'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
      if (_fullError != null) ...[
        const SizedBox(height: 12),
        _ErrorBanner(message: _fullError!),
      ],
      if (_fullScanFinished) ...[
        const SizedBox(height: 16),
        ..._buildFinalRiskSummarySection(
          context,
          completedApps: _appEntries
              .where((e) => e.status == AppScanStatus.completed)
              .toList(),
          failedApps: _appEntries
              .where((e) => e.status == AppScanStatus.failed)
              .toList(),
          title: 'Device Security Report',
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(Icons.description_outlined, color: primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'PDF & Files Summary: ${_docItems.length} files ($completedDocs scanned) • $_inaccessibleCount inaccessible'
                    '${_fullScanDuration != null ? ' • ${_fullScanDuration!.inMilliseconds} ms' : ''}',
                    style: TextStyle(
                      color: context.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_storagePermissionGranted == false) ...[
          const SizedBox(height: 12),
          const _ErrorBanner(
            message:
                'Storage/Media permission was denied. Shared-storage discovery may be limited; you can still grant folder access under the Files tab.',
          ),
        ],
        if (_docItems.isEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '0 Shared-Storage Files Discovered',
                    style: TextStyle(
                      color: context.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'On Android 11+, MediaStore only exposes images/media or files created by this app. To let Privacy Guard scan existing PDFs, DOCX, or TXT files in Downloads or Documents, grant folder access once below.',
                    style: TextStyle(
                      color: context.textSecondary,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => _pickFiles(folder: true),
                    icon: const Icon(Icons.folder_open_outlined, size: 18),
                    label: const Text('Grant Folder Access (Downloads / Documents)'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
      if (_appEntries.any((e) =>
          e.status == AppScanStatus.completed ||
          e.status == AppScanStatus.failed)) ...[
        const SizedBox(height: 20),
        SectionHeader(
          title: 'Scanned Applications',
          subtitle: '${completedApps + failedApps} of ${_appEntries.length} scanned',
        ),
        const SizedBox(height: 10),
        for (final entry in _appEntries.where((e) =>
            e.status == AppScanStatus.completed ||
            e.status == AppScanStatus.failed)) ...[
          _SequentialAppCard(
            key: ValueKey(entry.packageName),
            entry: entry,
            severityColor: entry.auditedApp != null
                ? _severityColor(context, entry.auditedApp!.highestSeverity)
                : context.textMuted,
            severityLabel: entry.auditedApp != null
                ? _severityLabel(entry.auditedApp!.highestSeverity)
                : entry.status.label,
            onOpenSettings: () => _openSettings(entry.packageName),
          ),
          const SizedBox(height: 10),
        ],
      ],
      if (_docItems.isNotEmpty) ...[
        const SizedBox(height: 20),
        SectionHeader(
          title: 'Discovered Shared-Storage Files',
          subtitle: '${completedDocs + failedDocs} of ${_docItems.length} scanned',
        ),
        const SizedBox(height: 10),
        for (final doc in _docItems) ...[
          _DocumentScanCard(
            key: ValueKey(doc.uri),
            item: doc,
            severityColorBuilder: (s) => _severityColor(context, s),
          ),
          const SizedBox(height: 10),
        ],
      ],
    ];
  }

  List<Widget> _buildAppScannerSection(BuildContext context) {
    final primary = context.colors.primary;
    final protected = context.protectedColor;
    final completedCount = _completedApps.length;
    final failedCount = _failedApps.length;
    final processed = completedCount + failedCount;
    final total = _totalDiscoveredApps;
    final progress = total == 0 ? 0.0 : processed / total;
    final isInitialEmpty = !_isScanningApps &&
        !_appScanFinished &&
        !_appScanCancelled &&
        completedCount == 0 &&
        failedCount == 0;

    return [
      // STATE 1: Initial Empty Screen OR STATE 4: Final Completion Header
      if (!_isScanningApps)
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                context.surfaceHighlight,
                context.surfaceElevated,
                context.surfaceCard,
              ],
            ),
            border: Border.all(color: context.colors.outline),
          ),
          child: Column(
            children: [
              Container(
                height: 68,
                width: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: primary.withValues(alpha: 0.14),
                  border: Border.all(color: primary.withValues(alpha: 0.35)),
                ),
                child: Icon(
                  _appScanFinished
                      ? Icons.verified_user_rounded
                      : Icons.shield_outlined,
                  color: _appScanFinished ? protected : primary,
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _appScanFinished
                    ? 'App Scan Complete'
                    : (_appScanCancelled
                        ? 'App Scan Cancelled'
                        : 'Ready to scan'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.textPrimary,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                isInitialEmpty
                    ? 'No applications scanned yet'
                    : '$completedCount applications scanned'
                        '${failedCount > 0 ? ' • $failedCount failed' : ''}'
                        '${_appScanDuration != null ? ' • ${_appScanDuration!.inMilliseconds} ms' : ''}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.textSecondary,
                    ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _startAppScan,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    _appScanFinished || _appScanCancelled
                        ? 'Restart Scan'
                        : 'Start Scan',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),

      // STATE 2: Active Scanning Card (ONLY the currently scanning app)
      if (_isScanningApps) ...[
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: primary.withValues(alpha: 0.08),
            border: Border.all(color: primary, width: 1.6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (_activeApp?.iconBytes != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        _activeApp!.iconBytes!,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    )
                  else
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: context.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.android_rounded, color: primary),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _activeApp?.appName ?? 'Discovering applications...',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: context.textPrimary,
                              ),
                        ),
                        if (_activeApp != null)
                          Text(
                            _activeApp!.packageName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.textMuted,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                total > 0
                    ? 'Application $_activeAppNumber of $total'
                    : 'Querying PackageManager...',
                style: TextStyle(
                  color: primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Checking PackageManager metadata, granted/denied permissions, and risk combinations...',
                style: TextStyle(
                  color: context.textSecondary,
                  fontSize: 12,
                ),
              ),
              if (total > 0) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    color: primary,
                    backgroundColor:
                        context.colors.outline.withValues(alpha: 0.4),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Completed: $completedCount • Scanning: ${_activeApp != null ? 1 : 0} • Waiting: ${_waitingApps.length} • Failed: $failedCount',
                  style: TextStyle(
                    color: context.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: _cancelAppScan,
                  icon: const Icon(Icons.stop_rounded),
                  label: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ],

      if (_appError != null) ...[
        const SizedBox(height: 12),
        _ErrorBanner(message: _appError!),
      ],
      if (_appScanFinished &&
          _completedApps.isEmpty &&
          _failedApps.isEmpty &&
          _appError == null) ...[
        const SizedBox(height: 16),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'No launcher-visible applications were discovered under Android package visibility.',
            ),
          ),
        ),
      ],

      if (_appScanFinished &&
          (_completedApps.isNotEmpty || _failedApps.isNotEmpty)) ...[
        const SizedBox(height: 16),
        ..._buildFinalRiskSummarySection(
          context,
          completedApps: _completedApps,
          failedApps: _failedApps,
          title: 'Final Risk Summary',
        ),
      ],

      // STATE 3 & 4: Accumulating Completed Applications list below active scanner
      if (_completedApps.isNotEmpty) ...[
        const SizedBox(height: 20),
        SectionHeader(
          title: 'Completed Applications',
          subtitle: '$completedCount scanned',
        ),
        const SizedBox(height: 10),
        for (final entry in _completedApps) ...[
          _SequentialAppCard(
            key: ValueKey(entry.packageName),
            entry: entry,
            severityColor: entry.auditedApp != null
                ? _severityColor(context, entry.auditedApp!.highestSeverity)
                : protected,
            severityLabel: entry.auditedApp != null
                ? _severityLabel(entry.auditedApp!.highestSeverity)
                : 'Low',
            forceGreenCompletedBadge: true,
            onOpenSettings: () => _openSettings(entry.packageName),
          ),
          const SizedBox(height: 10),
        ],
      ],

      // Failed Applications shown separately (never labeled Completed)
      if (_failedApps.isNotEmpty) ...[
        const SizedBox(height: 20),
        SectionHeader(
          title: 'Failed Applications',
          subtitle: '$failedCount failed',
        ),
        const SizedBox(height: 10),
        for (final entry in _failedApps) ...[
          _SequentialAppCard(
            key: ValueKey(entry.packageName),
            entry: entry,
            severityColor: context.dangerColor,
            severityLabel: 'Failed',
            onOpenSettings: () => _openSettings(entry.packageName),
          ),
          const SizedBox(height: 10),
        ],
      ],

      // Remaining apps in Waiting section during active sequential scan
      if (_isScanningApps && _waitingApps.isNotEmpty) ...[
        const SizedBox(height: 20),
        SectionHeader(
          title: 'Waiting Applications',
          subtitle: '${_waitingApps.length} queued',
        ),
        const SizedBox(height: 10),
        for (final entry in _waitingApps) ...[
          _SequentialAppCard(
            key: ValueKey(entry.packageName),
            entry: entry,
            severityColor: context.textMuted,
            severityLabel: 'Waiting',
            onOpenSettings: () => _openSettings(entry.packageName),
          ),
          const SizedBox(height: 10),
        ],
      ],
    ];
  }

  List<Widget> _buildDocumentScannerSection(BuildContext context) {
    final primary = context.colors.primary;
    final protected = context.protectedColor;
    final total = _docItems.length;
    final processed = _docItems
        .where((d) =>
            d.status != DocumentScanStatus.waiting &&
            d.status != DocumentScanStatus.scanning)
        .length;
    final progress = total == 0 ? 0.0 : processed / total;

    return [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              context.surfaceHighlight,
              context.surfaceElevated,
              context.surfaceCard,
            ],
          ),
          border: Border.all(color: context.colors.outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.document_scanner_outlined, color: primary, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'PDF, OCR & File Scanner',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.textPrimary,
                        ),
                  ),
                ),
                StatusBadge(
                  label: _isScanningDocs
                      ? 'Scanning'
                      : (_docScanFinished ? 'Completed' : 'Local Only'),
                  color: _isScanningDocs ? primary : protected,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Select PDFs, images (OCR), or text files via Android Storage Access Framework. Under Android scoped storage, private app directories (/data/data) and system folders are inaccessible. Nothing is uploaded externally.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.textSecondary,
                    height: 1.4,
                  ),
            ),
            if (total > 0) ...[
              const SizedBox(height: 12),
              Text(
                '$processed of $total files scanned',
                style: TextStyle(
                  color: context.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: _docScanFinished ? protected : primary,
                  backgroundColor: context.colors.outline.withValues(alpha: 0.4),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      _isScanningDocs ? null : () => _pickFiles(folder: false),
                  icon: const Icon(Icons.file_open_outlined, size: 18),
                  label: const Text('Select Files'),
                ),
                OutlinedButton.icon(
                  onPressed:
                      _isScanningDocs ? null : () => _pickFiles(folder: true),
                  icon: const Icon(Icons.folder_open_outlined, size: 18),
                  label: const Text('Select Folder'),
                ),
              ],
            ),
            if (total > 0) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _isScanningDocs ? null : _startDocScan,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        _docScanFinished || _docScanCancelled
                            ? 'Restart File Scan'
                            : 'Scan Selected Files',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  if (_isScanningDocs) ...[
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: _cancelDocScan,
                      icon: const Icon(Icons.stop_rounded),
                      label: const Text('Cancel'),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
      if (_docError != null) ...[
        const SizedBox(height: 12),
        _ErrorBanner(message: _docError!),
      ],
      if (_docItems.isNotEmpty) ...[
        const SizedBox(height: 20),
        SectionHeader(
          title: 'Selected Documents & Files',
          subtitle: '$processed of $total scanned',
        ),
        const SizedBox(height: 10),
        for (final doc in _docItems) ...[
          _DocumentScanCard(
            key: ValueKey(doc.uri),
            item: doc,
            severityColorBuilder: (s) => _severityColor(context, s),
          ),
          const SizedBox(height: 10),
        ],
      ],
    ];
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: context.colors.primary,
              ),
        ),
        Text(
          label,
          style: TextStyle(
            color: context.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.dangerColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: context.dangerColor.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: context.dangerColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: context.dangerColor,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SequentialAppCard extends StatelessWidget {
  const _SequentialAppCard({
    super.key,
    required this.entry,
    required this.severityColor,
    required this.severityLabel,
    required this.onOpenSettings,
    this.forceGreenCompletedBadge = false,
  });

  final AppScanEntry entry;
  final Color severityColor;
  final String severityLabel;
  final VoidCallback onOpenSettings;
  final bool forceGreenCompletedBadge;

  Color _appStatusColor(BuildContext context) {
    switch (entry.status) {
      case AppScanStatus.waiting:
        return context.textMuted;
      case AppScanStatus.scanning:
        return context.colors.primary;
      case AppScanStatus.completed:
        return severityColor;
      case AppScanStatus.failed:
        return context.dangerColor;
    }
  }

  Color _permStatusColor(BuildContext context, PermissionGrantStatus status) {
    switch (status) {
      case PermissionGrantStatus.granted:
        return context.colors.primary;
      case PermissionGrantStatus.denied:
        return context.warningColor;
      case PermissionGrantStatus.notRequested:
      case PermissionGrantStatus.notAvailable:
        return context.textMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isScanning = entry.status == AppScanStatus.scanning;
    final hasPotentialRisk = entry.status == AppScanStatus.completed &&
        entry.auditedApp != null &&
        entry.auditedApp!.highestSeverity != RiskSeverity.low;
    final badgeText = isScanning
        ? 'Scanning'
        : (forceGreenCompletedBadge && entry.status == AppScanStatus.completed
            ? 'Completed'
            : (hasPotentialRisk
                ? 'Potential Risk'
                : (entry.status == AppScanStatus.completed
                    ? 'Completed'
                    : entry.status.label)));
    final badgeColor = forceGreenCompletedBadge &&
            entry.status == AppScanStatus.completed
        ? context.protectedColor
        : (hasPotentialRisk ? severityColor : _appStatusColor(context));
    final audited = entry.auditedApp;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: isScanning
            ? context.colors.primary.withValues(alpha: 0.08)
            : context.surfaceCard,
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        border: Border.all(
          color: isScanning
              ? context.colors.primary
              : (hasPotentialRisk
                  ? severityColor.withValues(alpha: 0.45)
                  : context.colors.outline),
          width: isScanning ? 1.6 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        leading: entry.iconBytes != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(
                  entry.iconBytes!,
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              )
            : Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: context.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.android_rounded, color: context.colors.primary),
              ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                entry.appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
              ),
            ),
            if (isScanning) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: context.colors.primary,
                ),
              ),
            ],
            const SizedBox(width: 8),
            StatusBadge(label: badgeText, color: badgeColor),
          ],
        ),
        subtitle: Text(
          entry.packageName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: context.textMuted, fontSize: 12),
        ),
        children: [
          if (entry.error != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                entry.error!,
                style: TextStyle(color: context.dangerColor, fontSize: 12.5),
              ),
            )
          else if (audited == null)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Scan status: ${entry.status.label}',
                style: TextStyle(color: context.textSecondary, fontSize: 12.5),
              ),
            )
          else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: severityColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: severityColor.withValues(alpha: 0.25),
                ),
              ),
              child: Text(
                audited.riskRuleSummary,
                style: TextStyle(
                  color: context.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            for (final detail in audited.permissionDetails) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            detail.info.label,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: context.textPrimary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusBadge(
                          label: detail.status.label,
                          color: _permStatusColor(context, detail.status),
                        ),
                      ],
                    ),
                    if (detail.status != PermissionGrantStatus.notRequested)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          detail.info.whyItMatters,
                          style: TextStyle(
                            color: context.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: onOpenSettings,
                icon: const Icon(Icons.settings_applications_outlined, size: 17),
                label: const Text('Open App Settings'),
              ),
            ),
          ],
        ],
      ),
      ),
    );
  }
}

class _DocumentScanCard extends StatelessWidget {
  const _DocumentScanCard({
    super.key,
    required this.item,
    required this.severityColorBuilder,
  });

  final DocumentScanItem item;
  final Color Function(RiskSeverity) severityColorBuilder;

  Color _statusColor(BuildContext context) {
    switch (item.status) {
      case DocumentScanStatus.waiting:
        return context.textMuted;
      case DocumentScanStatus.scanning:
        return context.colors.primary;
      case DocumentScanStatus.completed:
        return item.findings.isEmpty
            ? context.protectedColor
            : context.warningColor;
      case DocumentScanStatus.encrypted:
      case DocumentScanStatus.unsupported:
        return context.warningColor;
      case DocumentScanStatus.failed:
        return context.dangerColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isScanning = item.status == DocumentScanStatus.scanning;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: isScanning
            ? context.colors.primary.withValues(alpha: 0.08)
            : context.surfaceCard,
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        border: Border.all(
          color: isScanning
              ? context.colors.primary
              : context.colors.outline,
          width: isScanning ? 1.6 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: context.textPrimary,
                        ),
                  ),
                ),
                if (isScanning) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: context.colors.primary,
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                StatusBadge(
                  label: item.usedOcr
                      ? '${item.status.label} (OCR)'
                      : item.status.label,
                  color: _statusColor(context),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Type: ${item.fileType.toUpperCase()} • ${item.relativePath}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.textMuted, fontSize: 12),
            ),
            if (item.error != null) ...[
              const SizedBox(height: 8),
              Text(
                item.error!,
                style: TextStyle(
                  color: context.dangerColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ] else if (item.status == DocumentScanStatus.completed) ...[
              const SizedBox(height: 8),
              if (item.findings.isEmpty)
                Text(
                  'No suspicious URLs, credential patterns, or sensitive markers detected.',
                  style: TextStyle(
                    color: context.protectedColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else
                for (final f in item.findings) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusBadge(
                          label: f.category,
                          color: severityColorBuilder(f.severity),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${f.description} (${f.matchedSample})',
                            style: TextStyle(
                              color: context.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
            ],
          ],
        ),
      ),
    );
  }
}

extension _AppScannerReportHelpers on _SecurityScanScreenState {
  List<Widget> _buildFinalRiskSummarySection(
    BuildContext context, {
    required List<AppScanEntry> completedApps,
    required List<AppScanEntry> failedApps,
    required String title,
  }) {
    final highRiskApps = completedApps
        .where((e) => e.auditedApp?.highestSeverity == RiskSeverity.high)
        .toList();
    final mediumRiskApps = completedApps
        .where((e) => e.auditedApp?.highestSeverity == RiskSeverity.medium)
        .toList();
    final lowRiskApps = completedApps
        .where((e) => e.auditedApp?.highestSeverity == RiskSeverity.low)
        .toList();
    final unassessedCount = failedApps.length +
        completedApps.where((e) => e.auditedApp == null).length;

    return [
      SectionHeader(
        title: title,
        subtitle:
            '${completedApps.length} applications scanned • Tap a risk card to inspect',
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _RiskSummaryCard(
              label: 'High Risk',
              count: highRiskApps.length,
              color: context.dangerColor,
              icon: Icons.gpp_bad_outlined,
              onTap: () => _openRiskCategoryScreen(
                context,
                'High Risk',
                context.dangerColor,
                highRiskApps,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _RiskSummaryCard(
              label: 'Medium Risk',
              count: mediumRiskApps.length,
              color: context.warningColor,
              icon: Icons.warning_amber_rounded,
              onTap: () => _openRiskCategoryScreen(
                context,
                'Medium Risk',
                context.warningColor,
                mediumRiskApps,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _RiskSummaryCard(
              label: 'Low Risk',
              count: lowRiskApps.length,
              color: context.protectedColor,
              icon: Icons.verified_user_outlined,
              onTap: () => _openRiskCategoryScreen(
                context,
                'Low Risk',
                context.protectedColor,
                lowRiskApps,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: context.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.colors.outline),
        ),
        child: Row(
          children: [
            Icon(
              unassessedCount > 0
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 18,
              color: unassessedCount > 0
                  ? context.dangerColor
                  : context.protectedColor,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Failed / Unassessed scans: $unassessedCount',
                style: TextStyle(
                  color: context.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  void _openRiskCategoryScreen(
    BuildContext context,
    String categoryLabel,
    Color categoryColor,
    List<AppScanEntry> apps,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _RiskCategoryScreen(
          categoryLabel: categoryLabel,
          categoryColor: categoryColor,
          apps: apps,
          onOpenAppDetails: (entry) => _openAppDetailScreen(context, entry),
        ),
      ),
    );
  }

  void _openAppDetailScreen(BuildContext context, AppScanEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AppDetailReportScreen(
          entry: entry,
          severityColor: entry.auditedApp != null
              ? _severityColor(context, entry.auditedApp!.highestSeverity)
              : context.protectedColor,
          severityLabel: entry.auditedApp != null
              ? _severityLabel(entry.auditedApp!.highestSeverity)
              : 'Low',
          onOpenSettings: () => _openSettings(entry.packageName),
        ),
      ),
    );
  }
}

class _RiskSummaryCard extends StatelessWidget {
  const _RiskSummaryCard({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AppTokens.cardRadius),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 6),
              Text(
                '$count',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RiskCategoryScreen extends StatelessWidget {
  const _RiskCategoryScreen({
    required this.categoryLabel,
    required this.categoryColor,
    required this.apps,
    required this.onOpenAppDetails,
  });

  final String categoryLabel;
  final Color categoryColor;
  final List<AppScanEntry> apps;
  final void Function(AppScanEntry entry) onOpenAppDetails;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('$categoryLabel (${apps.length})'),
      ),
      body: apps.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No $categoryLabel applications found in this scan.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.textSecondary),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: apps.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final entry = apps[index];
                return Material(
                  color: context.surfaceCard,
                  borderRadius: BorderRadius.circular(AppTokens.cardRadius),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.cardRadius),
                    onTap: () => onOpenAppDetails(entry),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius:
                            BorderRadius.circular(AppTokens.cardRadius),
                        border: Border.all(
                          color: categoryColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (entry.iconBytes != null)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.memory(
                                entry.iconBytes!,
                                width: 42,
                                height: 42,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              ),
                            )
                          else
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: context.surfaceElevated,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.android_rounded,
                                color: categoryColor,
                              ),
                            ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.appName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: context.textPrimary,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  entry.packageName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: context.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  entry.auditedApp?.findings.isNotEmpty == true
                                      ? entry.auditedApp!.findings.first.title
                                      : (entry.auditedApp?.riskRuleSummary ??
                                          'No sensitive permission combinations flagged.'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: context.textSecondary,
                                    fontSize: 11.5,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusBadge(
                            label: categoryLabel,
                            color: categoryColor,
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: context.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class AppDetailReportScreen extends StatelessWidget {
  const AppDetailReportScreen({
    super.key,
    required this.entry,
    required this.severityColor,
    required this.severityLabel,
    required this.onOpenSettings,
  });

  final AppScanEntry entry;
  final Color severityColor;
  final String severityLabel;
  final VoidCallback onOpenSettings;

  Color _grantStatusColor(BuildContext context, PermissionGrantStatus status) {
    switch (status) {
      case PermissionGrantStatus.granted:
        return context.warningColor;
      case PermissionGrantStatus.denied:
        return context.protectedColor;
      case PermissionGrantStatus.notRequested:
      case PermissionGrantStatus.notAvailable:
        return context.textMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final audited = entry.auditedApp;
    final granted = audited?.grantedPermissions ?? const [];
    final details = audited?.permissionDetails ?? const [];
    final findings = audited?.findings ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(entry.appName),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.surfaceCard,
              borderRadius: BorderRadius.circular(AppTokens.cardRadius),
              border: Border.all(color: severityColor.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                if (entry.iconBytes != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      entry.iconBytes!,
                      width: 52,
                      height: 52,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
                  )
                else
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: context.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.android_rounded,
                      color: severityColor,
                      size: 28,
                    ),
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.appName,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: context.textPrimary,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entry.packageName,
                        style: TextStyle(
                          color: context.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      if (audited != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Version ${audited.versionName} • ${audited.totalRequestedPermissions} declared permissions',
                          style: TextStyle(
                            color: context.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                StatusBadge(
                  label: '$severityLabel Risk',
                  color: severityColor,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.colors.outline),
            ),
            child: Text(
              'Observed permissions alone do not prove an application is malicious. Risk levels reflect declared and granted sensitive permission combinations.',
              style: TextStyle(
                color: context.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const SectionHeader(
            title: 'Risk Assessment Rationale',
            subtitle: 'Why this risk level was assigned',
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                audited?.riskRuleSummary ??
                    'Permission metadata unavailable for this package.',
                style: TextStyle(
                  color: context.textPrimary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SectionHeader(
            title: 'Potentially Risky Granted Permissions',
            subtitle: '${granted.length} sensitive permissions granted',
          ),
          const SizedBox(height: 8),
          if (granted.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'No granted sensitive permissions were observed.',
                  style: TextStyle(
                    color: context.protectedColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final perm in granted)
                      StatusBadge(
                        label: perm.label,
                        color: context.warningColor,
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          SectionHeader(
            title: 'Available Declared Permissions',
            subtitle: '${details.length} tracked permissions inspected',
          ),
          const SizedBox(height: 8),
          for (final detail in details) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            detail.info.label,
                            style: TextStyle(
                              color: context.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: detail.status.label,
                          color: _grantStatusColor(context, detail.status),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail.info.whyItMatters,
                      style: TextStyle(
                        color: context.textSecondary,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          SectionHeader(
            title: 'Specific Findings & Recommended Actions',
            subtitle: '${findings.length} findings identified',
          ),
          const SizedBox(height: 8),
          if (findings.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'No high- or medium-risk granted permission combinations detected. Review permissions periodically in Android App Settings.',
                  style: TextStyle(
                    color: context.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            )
          else
            for (final finding in findings) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        finding.title,
                        style: TextStyle(
                          color: context.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        finding.explanation,
                        style: TextStyle(
                          color: context.textSecondary,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Recommended Action: ${finding.recommendation}',
                        style: TextStyle(
                          color: context.colors.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onOpenSettings,
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Open App Settings'),
            ),
          ),
        ],
      ),
    );
  }
}
