import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Exception thrown when the Flask ML backend is unreachable or returns an error.
class MlApiFailure implements Exception {
  const MlApiFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

class RocPoint {
  const RocPoint({required this.fpr, required this.tpr});

  final double fpr;
  final double tpr;

  factory RocPoint.fromJson(Map<String, dynamic> json) {
    return RocPoint(
      fpr: (json['fpr'] as num?)?.toDouble() ?? 0.0,
      tpr: (json['tpr'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ConfusionMatrixCounts {
  const ConfusionMatrixCounts({
    required this.tn,
    required this.fp,
    required this.fn,
    required this.tp,
  });

  final int tn;
  final int fp;
  final int fn;
  final int tp;

  int get total => tn + fp + fn + tp;

  factory ConfusionMatrixCounts.fromJson(Map<String, dynamic> json) {
    return ConfusionMatrixCounts(
      tn: (json['tn'] as num?)?.toInt() ?? 0,
      fp: (json['fp'] as num?)?.toInt() ?? 0,
      fn: (json['fn'] as num?)?.toInt() ?? 0,
      tp: (json['tp'] as num?)?.toInt() ?? 0,
    );
  }
}

class ModelEvaluationMetric {
  const ModelEvaluationMetric({
    required this.model,
    required this.accuracy,
    required this.balancedAccuracy,
    required this.precision,
    required this.recall,
    required this.f1Score,
    required this.rocAuc,
    this.trainingTimeMs = 0.0,
    this.rocCurve = const [],
    this.confusionMatrix,
  });

  final String model;
  final double accuracy;
  final double balancedAccuracy;
  final double precision;
  final double recall;
  final double f1Score;
  final double rocAuc;
  final double trainingTimeMs;
  final List<RocPoint> rocCurve;
  final ConfusionMatrixCounts? confusionMatrix;

  factory ModelEvaluationMetric.fromJson(Map<String, dynamic> json) {
    final cmJson = json['confusion_matrix'];
    final rocList = (json['roc_curve'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(RocPoint.fromJson)
        .toList();

    return ModelEvaluationMetric(
      model: json['model'] as String? ?? 'Unknown',
      accuracy: (json['accuracy'] as num?)?.toDouble() ?? 0.0,
      balancedAccuracy:
          (json['balanced_accuracy'] as num?)?.toDouble() ?? 0.0,
      precision: (json['precision'] as num?)?.toDouble() ?? 0.0,
      recall: (json['recall'] as num?)?.toDouble() ?? 0.0,
      f1Score: (json['f1_score'] as num?)?.toDouble() ?? 0.0,
      rocAuc: (json['roc_auc'] as num?)?.toDouble() ?? 0.0,
      trainingTimeMs:
          (json['training_time_ms'] as num?)?.toDouble() ?? 0.0,
      rocCurve: rocList,
      confusionMatrix: cmJson is Map<String, dynamic>
          ? ConfusionMatrixCounts.fromJson(cmJson)
          : null,
    );
  }
}

class ShapGlobalFeature {
  const ShapGlobalFeature({
    required this.feature,
    required this.meanAbsShap,
  });

  final String feature;
  final double meanAbsShap;

  factory ShapGlobalFeature.fromJson(Map<String, dynamic> json) {
    return ShapGlobalFeature(
      feature: json['feature'] as String? ?? '',
      meanAbsShap: (json['mean_abs_shap'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ShapBeeswarmPoint {
  const ShapBeeswarmPoint({
    required this.feature,
    required this.shapValue,
    required this.featureValueNorm,
  });

  final String feature;
  final double shapValue;
  final double featureValueNorm;

  factory ShapBeeswarmPoint.fromJson(Map<String, dynamic> json) {
    return ShapBeeswarmPoint(
      feature: json['feature'] as String? ?? '',
      shapValue: (json['shap_value'] as num?)?.toDouble() ?? 0.0,
      featureValueNorm:
          ((json['feature_value_norm'] as num?)?.toDouble() ?? 0.5)
              .clamp(0.0, 1.0),
    );
  }
}

class ModelShapSummary {
  const ModelShapSummary({
    required this.explainer,
    required this.baseValue,
    required this.globalImportance,
    required this.beeswarm,
  });

  final String explainer;
  final double baseValue;
  final List<ShapGlobalFeature> globalImportance;
  final List<ShapBeeswarmPoint> beeswarm;

  factory ModelShapSummary.fromJson(Map<String, dynamic> json) {
    final global = (json['global_importance'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ShapGlobalFeature.fromJson)
        .toList();
    final swarm = (json['beeswarm'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ShapBeeswarmPoint.fromJson)
        .toList();
    return ModelShapSummary(
      explainer: json['explainer'] as String? ?? 'SHAP',
      baseValue: (json['base_value'] as num?)?.toDouble() ?? 0.0,
      globalImportance: global,
      beeswarm: swarm,
    );
  }
}

class MlMetricsSummary {
  const MlMetricsSummary({
    required this.experimentNote,
    required this.datasetFile,
    required this.finalSampleSize,
    required this.primaryModel,
    required this.shapExplainer,
    required this.decisionThreshold,
    required this.baseline,
    required this.models,
    required this.globalShapImportance,
    this.modelsShap = const {},
  });

  final String experimentNote;
  final String datasetFile;
  final int finalSampleSize;
  final String primaryModel;
  final String shapExplainer;
  final double decisionThreshold;
  final ModelEvaluationMetric baseline;
  final List<ModelEvaluationMetric> models;
  final List<ShapGlobalFeature> globalShapImportance;
  final Map<String, ModelShapSummary> modelsShap;

  factory MlMetricsSummary.fromJson(Map<String, dynamic> json) {
    final baselineJson =
        (json['baseline'] as Map<String, dynamic>?) ?? const {};
    final modelsList = (json['models'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ModelEvaluationMetric.fromJson)
        .toList();
    final shapList =
        (json['global_shap_importance'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ShapGlobalFeature.fromJson)
            .toList();
    final rawModelsShap =
        (json['models_shap'] as Map<String, dynamic>?) ?? const {};
    final parsedModelsShap = <String, ModelShapSummary>{};
    rawModelsShap.forEach((key, value) {
      if (value is Map<String, dynamic>) {
        parsedModelsShap[key] = ModelShapSummary.fromJson(value);
      }
    });

    return MlMetricsSummary(
      experimentNote: json['experiment_note'] as String? ?? '',
      datasetFile: json['dataset_file'] as String? ?? '',
      finalSampleSize: (json['final_sample_size'] as num?)?.toInt() ?? 0,
      primaryModel: json['primary_model'] as String? ?? 'Logistic Regression',
      shapExplainer: json['shap_explainer'] as String? ?? 'LinearExplainer',
      decisionThreshold:
          (json['decision_threshold'] as num?)?.toDouble() ?? 0.5,
      baseline: ModelEvaluationMetric.fromJson(baselineJson),
      models: modelsList,
      globalShapImportance: shapList,
      modelsShap: parsedModelsShap,
    );
  }
}

class ShapContribution {
  const ShapContribution({
    required this.feature,
    required this.shapValue,
  });

  final String feature;
  final double shapValue;

  factory ShapContribution.fromJson(Map<String, dynamic> json) {
    return ShapContribution(
      feature: json['feature'] as String? ?? '',
      shapValue: (json['shap_value'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class MlPredictionResult {
  const MlPredictionResult({
    required this.model,
    required this.shapExplainer,
    required this.decisionThreshold,
    required this.predictedClass,
    required this.protectionProbability,
    required this.label,
    required this.shapContributions,
    this.baseValue = 0.0,
    this.outputValue = 0.0,
  });

  final String model;
  final String shapExplainer;
  final double decisionThreshold;
  final int predictedClass;
  final double protectionProbability;
  final String label;
  final List<ShapContribution> shapContributions;
  final double baseValue;
  final double outputValue;

  factory MlPredictionResult.fromJson(Map<String, dynamic> json) {
    final contribList =
        (json['shap_contributions'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ShapContribution.fromJson)
            .toList();

    return MlPredictionResult(
      model: json['model'] as String? ?? 'Logistic Regression',
      shapExplainer: json['shap_explainer'] as String? ?? 'LinearExplainer',
      decisionThreshold:
          (json['decision_threshold'] as num?)?.toDouble() ?? 0.5,
      predictedClass: (json['predicted_class'] as num?)?.toInt() ?? 0,
      protectionProbability:
          (json['protection_probability'] as num?)?.toDouble() ?? 0.0,
      label: json['label'] as String? ?? 'Unknown',
      shapContributions: contribList,
      baseValue: (json['base_value'] as num?)?.toDouble() ?? 0.0,
      outputValue: (json['output_value'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// REST client connecting Flutter to the Privacy Guard Flask ML & SHAP backend.
class MlPredictionService {
  MlPredictionService({
    http.Client? client,
    String? baseUrl,
  })  : _client = client ?? http.Client(),
        _hasExplicitBaseUrl = baseUrl != null,
        _baseUrl = _normalizeBaseUrl(baseUrl ?? defaultBaseUrl);

  static const String _storageKey = 'privacy_guard_ml_backend_url';
  static const String _legacyDefaultUrl = 'http://10.0.2.2:5000';
  static const String defaultBaseUrl = String.fromEnvironment(
    'ML_BACKEND_URL',
    defaultValue: 'https://privacy-guard-dybk.onrender.com',
  );

  final http.Client _client;
  final bool _hasExplicitBaseUrl;
  String _baseUrl;

  static const Duration _healthTimeout = Duration(seconds: 20);
  static const Duration _requestTimeout = Duration(seconds: 35);
  static const Duration _retryDelay = Duration(seconds: 3);

  String get baseUrl => _baseUrl;

  void setBaseUrl(String url) {
    final normalized = _normalizeBaseUrl(url);
    if (normalized.isNotEmpty) {
      _baseUrl = normalized;
    }
  }

  /// Loads a previously saved backend URL unless an explicit URL was injected.
  /// Migrates the legacy emulator default URL to the current default URL while
  /// preserving any genuinely custom URL entered by the user.
  Future<void> loadSavedBaseUrl() async {
    if (_hasExplicitBaseUrl) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);
      if (saved != null && saved.trim().isNotEmpty) {
        final normalized = _normalizeBaseUrl(saved);
        if (normalized == _legacyDefaultUrl &&
            _normalizeBaseUrl(defaultBaseUrl) != _legacyDefaultUrl) {
          _baseUrl = _normalizeBaseUrl(defaultBaseUrl);
          await prefs.setString(_storageKey, _baseUrl);
        } else {
          _baseUrl = normalized;
        }
      }
    } catch (_) {
      // Keep default URL if local preferences are unavailable.
    }
  }

  /// Saves and activates a configurable backend URL (e.g. production HTTPS).
  Future<void> saveBaseUrl(String url) async {
    setBaseUrl(url);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, _baseUrl);
    } catch (_) {
      // Keep in-memory URL if persistence fails.
    }
  }

  static String _normalizeBaseUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static bool _isColdStartStatus(int statusCode) =>
      statusCode == 502 || statusCode == 503 || statusCode == 504;

  Future<bool> checkHealth({
    void Function(int attempt, int maxAttempts)? onWakingUp,
    int maxAttempts = 4,
    Duration? retryDelay,
  }) async {
    final delay = retryDelay ?? _retryDelay;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final response = await _client
            .get(Uri.parse('$_baseUrl/health'))
            .timeout(_healthTimeout);
        if (response.statusCode == 200) {
          final body = jsonDecode(response.body) as Map<String, dynamic>;
          return body['models_ready'] == true;
        }
        if (!_isColdStartStatus(response.statusCode)) {
          return false;
        }
      } catch (_) {
        // Retry on timeout or transient cold-start connection error.
      }
      if (attempt < maxAttempts) {
        onWakingUp?.call(attempt + 1, maxAttempts);
        await Future<void>.delayed(delay);
      }
    }
    return false;
  }

  Future<MlMetricsSummary> fetchMetrics({
    void Function(int attempt, int maxAttempts)? onWakingUp,
    int maxAttempts = 2,
    Duration? retryDelay,
  }) async {
    final delay = retryDelay ?? _retryDelay;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final response = await _client
            .get(Uri.parse('$_baseUrl/metrics'))
            .timeout(_requestTimeout);
        if (_isColdStartStatus(response.statusCode) && attempt < maxAttempts) {
          onWakingUp?.call(attempt + 1, maxAttempts);
          await Future<void>.delayed(delay);
          continue;
        }
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode != 200) {
          throw MlApiFailure(
            body['error'] as String? ??
                'Failed to load model metrics (HTTP ${response.statusCode}).',
          );
        }
        return MlMetricsSummary.fromJson(body);
      } on TimeoutException {
        if (attempt < maxAttempts) {
          onWakingUp?.call(attempt + 1, maxAttempts);
          await Future<void>.delayed(delay);
          continue;
        }
        throw const MlApiFailure(
          'Connection timed out while fetching metrics from Flask backend.',
        );
      } on MlApiFailure {
        rethrow;
      } catch (e) {
        if (attempt < maxAttempts) {
          onWakingUp?.call(attempt + 1, maxAttempts);
          await Future<void>.delayed(delay);
          continue;
        }
        throw MlApiFailure('Unable to reach ML backend at $_baseUrl ($e).');
      }
    }
    throw const MlApiFailure('Unable to load model metrics from ML backend.');
  }

  Future<MlPredictionResult> predict(
    Map<String, dynamic> features, {
    String? model,
    void Function(int attempt, int maxAttempts)? onWakingUp,
    int maxAttempts = 2,
    Duration? retryDelay,
  }) async {
    final delay = retryDelay ?? _retryDelay;
    final payload = <String, dynamic>{
      ...features,
      if (model != null && model.isNotEmpty) 'model': model,
    };
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final response = await _client
            .post(
              Uri.parse('$_baseUrl/predict'),
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode(payload),
            )
            .timeout(_requestTimeout);
        if (_isColdStartStatus(response.statusCode) && attempt < maxAttempts) {
          onWakingUp?.call(attempt + 1, maxAttempts);
          await Future<void>.delayed(delay);
          continue;
        }
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode != 200) {
          throw MlApiFailure(
            body['error'] as String? ??
                'Prediction failed (HTTP ${response.statusCode}).',
          );
        }
        return MlPredictionResult.fromJson(body);
      } on TimeoutException {
        if (attempt < maxAttempts) {
          onWakingUp?.call(attempt + 1, maxAttempts);
          await Future<void>.delayed(delay);
          continue;
        }
        throw const MlApiFailure(
          'Prediction request timed out. The ML service may still be waking up—please retry.',
        );
      } on MlApiFailure {
        rethrow;
      } catch (e) {
        if (attempt < maxAttempts) {
          onWakingUp?.call(attempt + 1, maxAttempts);
          await Future<void>.delayed(delay);
          continue;
        }
        throw MlApiFailure('Unable to reach ML backend at $_baseUrl ($e).');
      }
    }
    throw const MlApiFailure('Unable to complete prediction request.');
  }
}
