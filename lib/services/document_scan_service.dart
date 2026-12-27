import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'privacy_scan_service.dart';

/// Status of an individual document/file during sequential scanning.
enum DocumentScanStatus {
  waiting,
  scanning,
  completed,
  encrypted,
  unsupported,
  failed;

  String get label {
    switch (this) {
      case DocumentScanStatus.waiting:
        return 'Waiting';
      case DocumentScanStatus.scanning:
        return 'Scanning';
      case DocumentScanStatus.completed:
        return 'Completed';
      case DocumentScanStatus.encrypted:
        return 'Encrypted';
      case DocumentScanStatus.unsupported:
        return 'Unsupported';
      case DocumentScanStatus.failed:
        return 'Failed';
    }
  }
}

/// Finding detected inside a local PDF, image (OCR), or text file.
class DocumentFinding {
  const DocumentFinding({
    required this.category,
    required this.description,
    required this.severity,
    required this.matchedSample,
  });

  final String category;
  final String description;
  final RiskSeverity severity;
  final String matchedSample;
}

/// Represents a selected or discovered document/file and its scan result.
class DocumentScanItem {
  const DocumentScanItem({
    required this.uri,
    required this.name,
    required this.fileType,
    required this.sizeBytes,
    required this.status,
    this.relativePath = 'Shared Storage',
    this.usedOcr = false,
    this.error,
    this.findings = const [],
    this.extractedCharCount = 0,
  });

  final String uri;
  final String name;
  final String fileType;
  final int sizeBytes;
  final DocumentScanStatus status;
  final String relativePath;
  final bool usedOcr;
  final String? error;
  final List<DocumentFinding> findings;
  final int extractedCharCount;

  DocumentScanItem copyWith({
    String? fileType,
    DocumentScanStatus? status,
    String? relativePath,
    bool? usedOcr,
    String? error,
    List<DocumentFinding>? findings,
    int? extractedCharCount,
  }) {
    return DocumentScanItem(
      uri: uri,
      name: name,
      fileType: fileType ?? this.fileType,
      sizeBytes: sizeBytes,
      status: status ?? this.status,
      relativePath: relativePath ?? this.relativePath,
      usedOcr: usedOcr ?? this.usedOcr,
      error: error,
      findings: findings ?? this.findings,
      extractedCharCount: extractedCharCount ?? this.extractedCharCount,
    );
  }
}

/// Result of automatic shared-storage file discovery via Android MediaStore.
class SharedFileDiscoveryResult {
  const SharedFileDiscoveryResult({
    required this.files,
    required this.inaccessibleCount,
    required this.permissionGranted,
  });

  final List<DocumentScanItem> files;
  final int inaccessibleCount;
  final bool permissionGranted;
}

/// Local-only SAF file/folder picker and PDF/OCR/text scanner service.
class DocumentScanService {
  DocumentScanService({MethodChannel? channel})
      : _channel = channel ??
            const MethodChannel('com.privacyguard.app/privacy_audit');

  final MethodChannel _channel;

  static const Duration _timeout = Duration(seconds: 30);

  Future<bool> requestStoragePermission() async {
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestStoragePermission');
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Automatically discovers accessible files in Android shared storage
  /// (Downloads, Documents, Pictures, Screenshots) via MediaStore.
  Future<SharedFileDiscoveryResult> discoverSharedFiles() async {
    final permGranted = await requestStoragePermission();
    try {
      final raw = await _channel
          .invokeMethod<Map<Object?, Object?>>('discoverSharedFiles')
          .timeout(
            _timeout,
            onTimeout: () => throw const PrivacyScanFailure(
              'Timed out discovering shared storage files.',
            ),
          );
      if (raw == null) {
        return SharedFileDiscoveryResult(
          files: const [],
          inaccessibleCount: 0,
          permissionGranted: permGranted,
        );
      }
      final rawFiles = (raw['files'] as List<Object?>?) ?? const [];
      final inaccessible = (raw['inaccessibleCount'] as num?)?.toInt() ?? 0;
      final parsed = _parsePickedItems(rawFiles);
      debugPrint(
        '[PrivacyGuard][FileDiscovery] permGranted=$permGranted, '
        'discovered=${parsed.length}, inaccessible=$inaccessible',
      );
      return SharedFileDiscoveryResult(
        files: parsed,
        inaccessibleCount: inaccessible,
        permissionGranted: permGranted,
      );
    } on MissingPluginException {
      throw const PrivacyScanFailure(
        'Automatic file discovery is only available on Android.',
      );
    } on PlatformException catch (e) {
      throw PrivacyScanFailure(
        e.message ?? 'Unable to discover shared files (${e.code}).',
      );
    }
  }

  Future<List<DocumentScanItem>> pickFiles() async {
    return _pick('pickFiles');
  }

  Future<List<DocumentScanItem>> pickFolder() async {
    return _pick('pickFolder');
  }

  Future<List<DocumentScanItem>> _pick(String method) async {
    try {
      final rawList = await _channel.invokeMethod<List<Object?>>(method);
      if (rawList == null) return const [];
      return _parsePickedItems(rawList);
    } on MissingPluginException {
      throw const PrivacyScanFailure(
        'Storage Access Framework picker is only available on Android.',
      );
    } on PlatformException catch (e) {
      throw PrivacyScanFailure(
        e.message ?? 'Unable to open Android file picker (${e.code}).',
      );
    }
  }

  static List<DocumentScanItem> _parsePickedItems(List<Object?> rawList) {
    final items = <DocumentScanItem>[];
    final seenUris = <String>{};
    for (final raw in rawList) {
      if (raw is! Map<Object?, Object?>) continue;
      final uri = raw['uri'] as String? ?? '';
      if (uri.isEmpty || !seenUris.add(uri)) continue;
      final name = raw['name'] as String? ?? 'unknown';
      final relPath = raw['relativePath'] as String? ?? 'Shared Storage';
      final mime = raw['mimeType'] as String? ?? 'application/octet-stream';
      final ext = name.contains('.') ? name.split('.').last.toLowerCase() : mime;
      final sizeBytes = (raw['sizeBytes'] as num?)?.toInt() ?? -1;
      items.add(
        DocumentScanItem(
          uri: uri,
          name: name,
          fileType: ext,
          sizeBytes: sizeBytes,
          status: DocumentScanStatus.waiting,
          relativePath: relPath,
        ),
      );
    }
    return items;
  }

  Future<DocumentScanItem> scanDocument(DocumentScanItem item) async {
    try {
      final raw = await _channel
          .invokeMethod<Map<Object?, Object?>>(
            'scanDocumentUri',
            {'uri': item.uri},
          )
          .timeout(
            _timeout,
            onTimeout: () => throw const PrivacyScanFailure(
              'Document scan timed out.',
            ),
          );

      if (raw == null) {
        return item.copyWith(
          status: DocumentScanStatus.failed,
          error: 'No response from native document scanner.',
        );
      }

      final statusStr = raw['status'] as String? ?? 'failed';
      final status = _parseStatus(statusStr);
      final fileType = raw['fileType'] as String? ?? item.fileType;
      final error = raw['error'] as String?;
      final usedOcr = raw['usedOcr'] as bool? ?? false;
      final text = raw['extractedText'] as String? ?? '';

      final findings = status == DocumentScanStatus.completed
          ? await Isolate.run(() => analyzeTextContent(text))
          : const <DocumentFinding>[];

      if (error != null) {
        debugPrint(
          '[PrivacyGuard][FileScan] ${item.name} -> $statusStr ($error)',
        );
      }

      return item.copyWith(
        fileType: fileType,
        status: status,
        usedOcr: usedOcr,
        error: error,
        findings: findings,
        extractedCharCount: text.length,
      );
    } on MissingPluginException {
      return item.copyWith(
        status: DocumentScanStatus.failed,
        error: 'Document scanning is only available on Android.',
      );
    } on PlatformException catch (e) {
      return item.copyWith(
        status: DocumentScanStatus.failed,
        error: e.message ?? 'Document scan failed (${e.code}).',
      );
    } on PrivacyScanFailure catch (e) {
      return item.copyWith(
        status: DocumentScanStatus.failed,
        error: e.message,
      );
    }
  }

  static DocumentScanStatus _parseStatus(String status) {
    switch (status) {
      case 'completed':
        return DocumentScanStatus.completed;
      case 'encrypted':
        return DocumentScanStatus.encrypted;
      case 'unsupported':
        return DocumentScanStatus.unsupported;
      default:
        return DocumentScanStatus.failed;
    }
  }

  /// Analyzes extracted document/image/text content locally for suspicious URLs,
  /// potentially sensitive PII/credential patterns, and script/macro markers.
  static List<DocumentFinding> analyzeTextContent(String text) {
    if (text.trim().isEmpty) return const [];
    final findings = <DocumentFinding>[];

    // 1. Suspicious URLs (IP-literal URLs, insecure HTTP, shorteners, executable links).
    final urlRegex = RegExp(
      r'https?://[^\s<>"\)\]]+',
      caseSensitive: false,
    );
    for (final match in urlRegex.allMatches(text).take(25)) {
      final url = match.group(0) ?? '';
      final lower = url.toLowerCase();
      final isIpLiteral = RegExp(r'^https?://\d{1,3}(\.\d{1,3}){3}').hasMatch(lower);
      final isShortener = lower.contains('bit.ly/') ||
          lower.contains('tinyurl.com/') ||
          lower.contains('t.co/');
      final isExecutableLink = lower.endsWith('.apk') ||
          lower.endsWith('.exe') ||
          lower.endsWith('.bat') ||
          lower.endsWith('.ps1');
      final isInsecureHttp = lower.startsWith('http://');

      if (isIpLiteral || isExecutableLink) {
        findings.add(
          DocumentFinding(
            category: 'Suspicious URL',
            description: isExecutableLink
                ? 'Contains direct link to an executable or APK download.'
                : 'Contains raw IP-address URL instead of a verified domain.',
            severity: RiskSeverity.high,
            matchedSample: _truncate(url, 60),
          ),
        );
      } else if (isShortener || isInsecureHttp) {
        findings.add(
          DocumentFinding(
            category: 'Unverified / Insecure Link',
            description: isShortener
                ? 'Contains shortened URL whose final destination is hidden.'
                : 'Contains unencrypted HTTP link.',
            severity: RiskSeverity.medium,
            matchedSample: _truncate(url, 60),
          ),
        );
      }
    }

    // 2. Credential / API key / Private key patterns.
    final secretRegex = RegExp(
      r'(-----BEGIN [A-Z ]*PRIVATE KEY-----|AIza[0-9A-Za-z\-_]{20,}|sk_(?:live|test)_[0-9A-Za-z]{16,}|Bearer\s+[A-Za-z0-9\-._~+/]+=*)',
    );
    final secretMatch = secretRegex.firstMatch(text);
    if (secretMatch != null) {
      findings.add(
        DocumentFinding(
          category: 'Potential Credential / Key',
          description:
              'Detected a pattern resembling an API key, bearer token, or private key.',
          severity: RiskSeverity.high,
          matchedSample: _mask(secretMatch.group(0) ?? ''),
        ),
      );
    }

    // 3. Potentially sensitive PII (SSN-like or email addresses).
    final ssnRegex = RegExp(r'\b\d{3}-\d{2}-\d{4}\b');
    final ssnMatch = ssnRegex.firstMatch(text);
    if (ssnMatch != null) {
      final raw = ssnMatch.group(0) ?? '';
      findings.add(
        DocumentFinding(
          category: 'Potential Sensitive ID',
          description: 'Detected a number matching SSN formatting (XXX-XX-XXXX).',
          severity: RiskSeverity.medium,
          matchedSample: '***-**-${raw.substring(raw.length - 4)}',
        ),
      );
    }

    final emailRegex = RegExp(
      r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b',
    );
    final emailMatches = emailRegex.allMatches(text).toList();
    if (emailMatches.isNotEmpty) {
      findings.add(
        DocumentFinding(
          category: 'Personal Contact Data',
          description:
              'Contains ${emailMatches.length} email address(es) that may be sensitive if shared.',
          severity: RiskSeverity.low,
          matchedSample: _maskEmail(emailMatches.first.group(0) ?? ''),
        ),
      );
    }

    // 4. Suspicious script / macro patterns.
    final scriptRegex = RegExp(
      r'(<script\b|javascript:|powershell\s+-|cmd\.exe|eval\()',
      caseSensitive: false,
    );
    final scriptMatch = scriptRegex.firstMatch(text);
    if (scriptMatch != null) {
      findings.add(
        DocumentFinding(
          category: 'Suspicious Script Pattern',
          description:
              'Contains script or command execution syntax inside document text.',
          severity: RiskSeverity.high,
          matchedSample: _truncate(scriptMatch.group(0) ?? '', 40),
        ),
      );
    }

    return findings;
  }

  static String _truncate(String value, int max) =>
      value.length <= max ? value : '${value.substring(0, max)}...';

  static String _mask(String value) {
    if (value.length <= 8) return '********';
    return '${value.substring(0, 4)}****${value.substring(value.length - 4)}';
  }

  static String _maskEmail(String email) {
    final parts = email.split('@');
    if (parts.length != 2) return '***';
    final user = parts[0];
    final prefix = user.isEmpty ? '*' : user[0];
    return '$prefix***@${parts[1]}';
  }
}
