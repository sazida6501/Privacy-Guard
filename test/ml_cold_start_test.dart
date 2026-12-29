import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/screens/behavior_predictor_screen.dart';
import 'package:flutter_application_1/services/ml_prediction_service.dart';
import 'package:flutter_application_1/theme/app_theme.dart';

Map<String, dynamic> _sampleMetricsJson() => {
      'dataset': 'AnonymityPoll.csv',
      'n_samples': 784,
      'train_size': 627,
      'test_size': 157,
      'majority_class_baseline_accuracy': 0.8344,
      'primary_model': 'Logistic Regression',
      'decision_threshold': 0.52,
      'feature_columns': [
        'Internet.Use',
        'Smartphone',
        'Sex',
        'Age',
        'Region',
        'Conservativeness',
        'Info.On.Internet',
        'Worry.About.Info',
        'Privacy.Importance',
        'Anonymity.Possible',
        'Privacy.Laws.Effective',
      ],
      'models': [
        {
          'model': 'Logistic Regression',
          'accuracy': 0.72,
          'balanced_accuracy': 0.68,
          'precision': 0.31,
          'recall': 0.62,
          'f1_score': 0.41,
          'roc_auc': 0.71,
        },
      ],
      'global_shap_importance': [
        {'feature': 'num__Privacy.Importance', 'mean_abs_shap': 0.42},
      ],
    };

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('checkHealth retries cold-start 503 and notifies onWakingUp', () async {
    var calls = 0;
    final wakingAttempts = <int>[];
    final client = MockClient((request) async {
      calls++;
      if (calls == 1) {
        return http.Response('Service waking', 503);
      }
      return http.Response(
        jsonEncode({'status': 'ok', 'models_ready': true}),
        200,
      );
    });

    final service = MlPredictionService(
      client: client,
      baseUrl: 'https://example.onrender.com',
    );
    final ok = await service.checkHealth(
      retryDelay: Duration.zero,
      onWakingUp: (attempt, maxAttempts) => wakingAttempts.add(attempt),
    );

    expect(ok, isTrue);
    expect(calls, 2);
    expect(wakingAttempts, [2]);
  });

  test('fetchMetrics retries TimeoutException and succeeds on second attempt',
      () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      if (calls == 1) {
        throw TimeoutException('Cold start timeout');
      }
      return http.Response(jsonEncode(_sampleMetricsJson()), 200);
    });

    final service = MlPredictionService(
      client: client,
      baseUrl: 'https://example.onrender.com',
    );
    final summary = await service.fetchMetrics(retryDelay: Duration.zero);

    expect(calls, 2);
    expect(summary.primaryModel, 'Logistic Regression');
    expect(summary.models, hasLength(1));
  });

  testWidgets('BehaviorPredictorScreen shows Waking up ML service during wake',
      (tester) async {
    final completer = Completer<http.Response>();
    var healthCalls = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/health') {
        healthCalls++;
        if (healthCalls == 1) {
          return http.Response('Waking', 503);
        }
        return completer.future;
      }
      return http.Response(jsonEncode(_sampleMetricsJson()), 200);
    });

    final service = MlPredictionService(
      client: client,
      baseUrl: 'https://example.onrender.com',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: BehaviorPredictorScreen(predictionService: service),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('Waking up ML service'), findsOneWidget);
    expect(find.text('Waking Up...'), findsOneWidget);
    expect(find.text('ML Service Unavailable'), findsNothing);

    completer.complete(
      http.Response(jsonEncode({'status': 'ok', 'models_ready': true}), 200),
    );
    await tester.pumpAndSettle();

    expect(find.text('Connected'), findsOneWidget);
  });

  test('loadSavedBaseUrl migrates legacy 10.0.2.2 URL and preserves custom URL',
      () async {
    SharedPreferences.setMockInitialValues({
      'privacy_guard_ml_backend_url': 'http://10.0.2.2:5000',
    });
    final service = MlPredictionService(client: MockClient((_) async {
      return http.Response('{}', 200);
    }));
    await service.loadSavedBaseUrl();
    expect(service.baseUrl, 'https://privacy-guard-dybk.onrender.com');
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('privacy_guard_ml_backend_url'),
      'https://privacy-guard-dybk.onrender.com',
    );

    SharedPreferences.setMockInitialValues({
      'privacy_guard_ml_backend_url': 'https://custom-ml.example.com',
    });
    final customService = MlPredictionService(client: MockClient((_) async {
      return http.Response('{}', 200);
    }));
    await customService.loadSavedBaseUrl();
    expect(customService.baseUrl, 'https://custom-ml.example.com');
  });
}
