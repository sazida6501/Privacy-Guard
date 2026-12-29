import 'package:material_ui/material_ui.dart';
import '../services/ml_prediction_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ml_shap_charts.dart';
import '../widgets/section_header.dart';
import '../widgets/status_badge.dart';

/// Exploratory Online Identity-Masking Behavior Prediction & SHAP Explainability screen.
/// Connects to the Flask ML backend (Logistic Regression + SHAP LinearExplainer).
class BehaviorPredictorScreen extends StatefulWidget {
  const BehaviorPredictorScreen({
    super.key,
    this.predictionService,
  });

  final MlPredictionService? predictionService;

  @override
  State<BehaviorPredictorScreen> createState() =>
      _BehaviorPredictorScreenState();
}

class _BehaviorPredictorScreenState extends State<BehaviorPredictorScreen> {
  late final MlPredictionService _service;
  late final TextEditingController _urlController;

  bool _isConnected = false;
  bool _isLoadingMetrics = false;
  bool _isWakingUp = false;
  bool _isPredicting = false;
  String? _statusMessage;
  String? _errorMessage;
  MlMetricsSummary? _metrics;
  MlPredictionResult? _prediction;
  String? _selectedModel;

  // Interactive inputs matching AnonymityPoll.csv feature columns.
  bool _internetUse = true;
  bool _smartphone = true;
  String _sex = 'Female';
  double _age = 32;
  String _region = 'West';
  int _conservativeness = 3;
  double _infoOnInternet = 5;
  bool _worryAboutInfo = true;
  double _privacyImportance = 80;
  bool _anonymityPossible = false;
  bool _privacyLawsEffective = false;

  @override
  void initState() {
    super.initState();
    _service = widget.predictionService ?? MlPredictionService();
    _urlController = TextEditingController(text: _service.baseUrl);
    _initAndConnect();
  }

  Future<void> _initAndConnect() async {
    await _service.loadSavedBaseUrl();
    if (!mounted) return;
    _urlController.text = _service.baseUrl;
    await _refreshConnectionAndMetrics();
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _refreshConnectionAndMetrics() async {
    await _service.saveBaseUrl(_urlController.text);
    if (!mounted) return;
    setState(() {
      _isLoadingMetrics = true;
      _isWakingUp = false;
      _statusMessage = 'Connecting to ML service...';
      _errorMessage = null;
    });

    void handleWakingUp(int attempt, int maxAttempts) {
      if (!mounted) return;
      setState(() {
        _isWakingUp = true;
        _statusMessage =
            'Waking up ML service (attempt $attempt of $maxAttempts)... '
            'Free Render services sleep after 15 minutes of inactivity and may take up to 60 seconds to start.';
      });
    }

    try {
      final healthy = await _service.checkHealth(onWakingUp: handleWakingUp);
      if (!healthy) {
        if (mounted) {
          setState(() {
            _isConnected = false;
            _isLoadingMetrics = false;
            _isWakingUp = false;
            _statusMessage = null;
            _errorMessage =
                'ML Service Unavailable at ${_service.baseUrl}. Local Cyber Device Lab and App Permissions remain active offline.';
          });
        }
        return;
      }

      final metrics = await _service.fetchMetrics(onWakingUp: handleWakingUp);
      if (mounted) {
        setState(() {
          _isConnected = true;
          _metrics = metrics;
          _selectedModel ??= metrics.primaryModel;
          _isLoadingMetrics = false;
          _isWakingUp = false;
          _statusMessage = null;
        });
      }
    } on MlApiFailure catch (e) {
      if (mounted) {
        setState(() {
          _isConnected = false;
          _isLoadingMetrics = false;
          _isWakingUp = false;
          _statusMessage = null;
          _errorMessage = e.message;
        });
      }
    }
  }

  Future<void> _runPrediction() async {
    _service.setBaseUrl(_urlController.text);
    setState(() {
      _isPredicting = true;
      _isWakingUp = false;
      _statusMessage = null;
      _errorMessage = null;
    });

    try {
      final result = await _service.predict(
        {
          'Internet.Use': _internetUse ? 1 : 0,
          'Smartphone': _smartphone ? 1 : 0,
          'Sex': _sex,
          'Age': _age.round(),
          'Region': _region,
          'Conservativeness': _conservativeness,
          'Info.On.Internet': _infoOnInternet.round(),
          'Worry.About.Info': _worryAboutInfo ? 1 : 0,
          'Privacy.Importance': _privacyImportance,
          'Anonymity.Possible': _anonymityPossible ? 1 : 0,
          'Privacy.Laws.Effective': _privacyLawsEffective ? 1 : 0,
        },
        model: _selectedModel,
        onWakingUp: (attempt, maxAttempts) {
          if (!mounted) return;
          setState(() {
            _isWakingUp = true;
            _statusMessage =
                'Waking up ML service (attempt $attempt of $maxAttempts)...';
          });
        },
      );
      if (mounted) {
        setState(() {
          _isConnected = true;
          _prediction = result;
          _isPredicting = false;
          _isWakingUp = false;
          _statusMessage = null;
        });
      }
    } on MlApiFailure catch (e) {
      if (mounted) {
        setState(() {
          _isPredicting = false;
          _isWakingUp = false;
          _statusMessage = null;
          _errorMessage = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    final purple = context.purpleAccent;
    final protected = context.protectedColor;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Behavior Predictor (ML + SHAP)',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              children: [
                // Clear Exploratory Disclaimer Banner
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: purple.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: purple.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.science_outlined, color: purple, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Exploratory Online Identity-Masking Behavior Experiment (AnonymityPoll.csv, n=784) — NOT a real-time mobile security scanner.',
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: context.textPrimary,
                                    fontWeight: FontWeight.w600,
                                    height: 1.4,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Flask Connection Status Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Flask ML Backend',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: context.textPrimary,
                                    ),
                              ),
                            ),
                            StatusBadge(
                              label: _isConnected
                                  ? 'Connected'
                                  : _isWakingUp
                                      ? 'Waking Up...'
                                      : _isLoadingMetrics
                                          ? 'Connecting...'
                                          : 'ML Service Unavailable',
                              color: _isConnected
                                  ? protected
                                  : (_isWakingUp || _isLoadingMetrics)
                                      ? primary
                                      : context.warningColor,
                              icon: _isConnected
                                  ? Icons.cloud_done_outlined
                                  : (_isWakingUp || _isLoadingMetrics)
                                      ? Icons.cloud_sync_outlined
                                      : Icons.cloud_off_outlined,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _urlController,
                                decoration: const InputDecoration(
                                  labelText: 'Server URL',
                                  hintText: 'https://privacy-guard-dybk.onrender.com',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'Connect & Refresh Metrics',
                              onPressed: _isLoadingMetrics
                                  ? null
                                  : _refreshConnectionAndMetrics,
                              icon: _isLoadingMetrics
                                  ? const SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.refresh_rounded),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                if (_isLoadingMetrics || _isWakingUp) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isWakingUp
                                    ? 'Waking up ML service'
                                    : 'Connecting to ML service',
                                style: TextStyle(
                                  color: context.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _statusMessage ??
                                    'Checking Flask ML backend availability. Local Cyber Device Lab and App Permissions remain active offline.',
                                style: TextStyle(
                                  color: context.textSecondary,
                                  fontSize: 12.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if ((!_isConnected && !_isLoadingMetrics && !_isWakingUp) ||
                    _errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: context.warningColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: context.warningColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isConnected
                              ? 'ML Request Notice'
                              : 'ML Service Unavailable',
                          style: TextStyle(
                            color: context.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _errorMessage ??
                              'Unable to reach the online Flask ML backend. Local device protection and Cyber Device Lab remain available offline.',
                          style: TextStyle(
                            color: context.textSecondary,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _isLoadingMetrics
                              ? null
                              : _refreshConnectionAndMetrics,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),

                // Input Form
                const SectionHeader(
                  title: 'Respondent Profile Inputs',
                  subtitle: '11 features used by Logistic Regression',
                ),
                const SizedBox(height: 10),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Age: ${_age.round()} years',
                          style: TextStyle(
                            color: context.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Slider(
                          value: _age,
                          min: 18,
                          max: 90,
                          divisions: 72,
                          onChanged: (v) => setState(() => _age = v),
                        ),
                        Text(
                          'Privacy Importance: ${_privacyImportance.round()}%',
                          style: TextStyle(
                            color: context.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Slider(
                          value: _privacyImportance,
                          min: 0,
                          max: 100,
                          divisions: 20,
                          onChanged: (v) =>
                              setState(() => _privacyImportance = v),
                        ),
                        Text(
                          'Personal Info Online Score: ${_infoOnInternet.round()} / 11',
                          style: TextStyle(
                            color: context.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Slider(
                          value: _infoOnInternet,
                          min: 0,
                          max: 11,
                          divisions: 11,
                          onChanged: (v) => setState(() => _infoOnInternet = v),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _sex,
                                decoration:
                                    const InputDecoration(labelText: 'Sex'),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'Female',
                                    child: Text('Female'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Male',
                                    child: Text('Male'),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _sex = v);
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _region,
                                decoration:
                                    const InputDecoration(labelText: 'Region'),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'West',
                                    child: Text('West'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'South',
                                    child: Text('South'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Midwest',
                                    child: Text('Midwest'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Northeast',
                                    child: Text('Northeast'),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _region = v);
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                          initialValue: _conservativeness,
                          decoration: const InputDecoration(
                            labelText: 'Conservativeness (1 = Low, 5 = High)',
                          ),
                          items: [1, 2, 3, 4, 5]
                              .map(
                                (v) => DropdownMenuItem(
                                  value: v,
                                  child: Text('$v'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _conservativeness = v);
                          },
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Uses Internet'),
                          value: _internetUse,
                          onChanged: (v) => setState(() => _internetUse = v),
                        ),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Uses Smartphone'),
                          value: _smartphone,
                          onChanged: (v) => setState(() => _smartphone = v),
                        ),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Worries About Personal Info'),
                          value: _worryAboutInfo,
                          onChanged: (v) => setState(() => _worryAboutInfo = v),
                        ),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Believes Anonymity Is Possible'),
                          value: _anonymityPossible,
                          onChanged: (v) =>
                              setState(() => _anonymityPossible = v),
                        ),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Believes Privacy Laws Effective'),
                          value: _privacyLawsEffective,
                          onChanged: (v) =>
                              setState(() => _privacyLawsEffective = v),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: FilledButton.icon(
                            onPressed: _isPredicting ? null : _runPrediction,
                            icon: _isPredicting
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.auto_graph_rounded),
                            label: Text(
                              _isPredicting
                                  ? 'Predicting...'
                                  : 'Predict Identity-Masking Behavior',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Live Prediction + SHAP Contributions + Waterfall
                if (_prediction != null) ...[
                  const SizedBox(height: 24),
                  SectionHeader(
                    title: 'Prediction & SHAP Explanation',
                    subtitle:
                        '${_prediction!.model} + SHAP ${_prediction!.shapExplainer}',
                  ),
                  const SizedBox(height: 10),
                  _PredictionResultCard(
                    prediction: _prediction!,
                    primary: primary,
                    protected: protected,
                  ),
                  const SizedBox(height: 14),
                  ShapWaterfallChart(prediction: _prediction!),
                ],

                // 7-Model Comparison, Interactive Charts & SHAP Visualizations
                if (_metrics != null) ...[
                  const SizedBox(height: 24),
                  const SectionHeader(
                    title: 'Select Model for Charts & SHAP',
                    subtitle: 'Synchronizes confusion matrix, SHAP & predictions',
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final m in _metrics!.models) ...[
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(m.model),
                              selected: (_selectedModel ?? _metrics!.primaryModel) ==
                                  m.model,
                              onSelected: (_) {
                                setState(() {
                                  _selectedModel = m.model;
                                });
                                if (_prediction != null && !_isPredicting) {
                                  _runPrediction();
                                }
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SectionHeader(
                    title: '7-Model Evaluation Comparison',
                    subtitle:
                        'Test set (n=157) vs. Baseline (${_metrics!.baseline.accuracy.toStringAsFixed(4)} acc)',
                  ),
                  const SizedBox(height: 10),
                  _ModelComparisonCard(metrics: _metrics!),
                  const SizedBox(height: 14),
                  GroupedMetricsBarChart(
                    models: _metrics!.models,
                    selectedModel: _selectedModel ?? _metrics!.primaryModel,
                  ),
                  const SizedBox(height: 14),
                  RocCurvesChart(
                    models: _metrics!.models,
                    selectedModel: _selectedModel ?? _metrics!.primaryModel,
                  ),
                  const SizedBox(height: 14),
                  ConfusionMatrixHeatmap(
                    metric: _metrics!.models.cast<ModelEvaluationMetric?>().firstWhere(
                          (m) =>
                              m?.model ==
                              (_selectedModel ?? _metrics!.primaryModel),
                          orElse: () => _metrics!.models.isNotEmpty
                              ? _metrics!.models.first
                              : null,
                        ),
                  ),
                  const SizedBox(height: 14),
                  TrainingTimeBarChart(
                    models: _metrics!.models,
                    selectedModel: _selectedModel ?? _metrics!.primaryModel,
                  ),
                  const SizedBox(height: 20),
                  Builder(
                    builder: (context) {
                      final activeModel =
                          _selectedModel ?? _metrics!.primaryModel;
                      final modelShap = _metrics!.modelsShap[activeModel];
                      final globalItems = modelShap?.globalImportance ??
                          _metrics!.globalShapImportance;
                      final explainer =
                          modelShap?.explainer ?? _metrics!.shapExplainer;
                      final beeswarm = modelShap?.beeswarm ?? const [];

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SectionHeader(
                            title: 'Global SHAP Feature Importance',
                            subtitle: '$activeModel ($explainer) • Mean |SHAP|',
                          ),
                          const SizedBox(height: 10),
                          _GlobalShapCard(items: globalItems),
                          const SizedBox(height: 14),
                          ShapBeeswarmChart(
                            modelName: activeModel,
                            explainerName: explainer,
                            points: beeswarm,
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PredictionResultCard extends StatelessWidget {
  const _PredictionResultCard({
    required this.prediction,
    required this.primary,
    required this.protected,
  });

  final MlPredictionResult prediction;
  final Color primary;
  final Color protected;

  @override
  Widget build(BuildContext context) {
    final isPositive = prediction.predictedClass == 1;
    final badgeColor = isPositive ? protected : context.warningColor;
    final topContributions = prediction.shapContributions.take(8).toList();
    final maxAbs = topContributions.isEmpty
        ? 1.0
        : topContributions
            .map((e) => e.shapValue.abs())
            .reduce((a, b) => a > b ? a : b)
            .clamp(0.0001, double.infinity);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    prediction.label,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.textPrimary,
                        ),
                  ),
                ),
                StatusBadge(
                  label: 'Class ${prediction.predictedClass}',
                  color: badgeColor,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Probability: ${(prediction.protectionProbability * 100).toStringAsFixed(1)}%  •  Threshold: ${prediction.decisionThreshold.toStringAsFixed(2)}  •  Model: ${prediction.model}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.textSecondary,
                  ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: prediction.protectionProbability.clamp(0.0, 1.0),
                minHeight: 8,
                color: badgeColor,
                backgroundColor: context.colors.outline.withValues(alpha: 0.4),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Feature-Level SHAP Contributions (${prediction.shapExplainer})',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Positive (+) pushes toward masking identity; Negative (−) pushes against.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.textMuted,
                  ),
            ),
            const SizedBox(height: 12),
            for (final item in topContributions) ...[
              _ShapBarRow(
                feature: item.feature,
                value: item.shapValue,
                maxAbs: maxAbs,
                positiveColor: protected,
                negativeColor: context.dangerColor,
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _ShapBarRow extends StatelessWidget {
  const _ShapBarRow({
    required this.feature,
    required this.value,
    required this.maxAbs,
    required this.positiveColor,
    required this.negativeColor,
  });

  final String feature;
  final double value;
  final double maxAbs;
  final Color positiveColor;
  final Color negativeColor;

  @override
  Widget build(BuildContext context) {
    final isPos = value >= 0;
    final barColor = isPos ? positiveColor : negativeColor;
    final fraction = (value.abs() / maxAbs).clamp(0.05, 1.0);
    final sign = isPos ? '+' : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                feature,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '$sign${value.toStringAsFixed(4)}',
              style: TextStyle(
                color: barColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 6,
            color: barColor,
            backgroundColor: context.colors.outline.withValues(alpha: 0.35),
          ),
        ),
      ],
    );
  }
}

class _ModelComparisonCard extends StatelessWidget {
  const _ModelComparisonCard({required this.metrics});

  final MlMetricsSummary metrics;

  @override
  Widget build(BuildContext context) {
    final allRows = [metrics.baseline, ...metrics.models];

    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(12),
        child: DataTable(
          columnSpacing: 16,
          headingRowHeight: 38,
          dataRowMinHeight: 36,
          dataRowMaxHeight: 42,
          columns: const [
            DataColumn(label: Text('Model')),
            DataColumn(label: Text('Acc')),
            DataColumn(label: Text('Bal Acc')),
            DataColumn(label: Text('Prec')),
            DataColumn(label: Text('Recall')),
            DataColumn(label: Text('F1')),
            DataColumn(label: Text('AUC')),
          ],
          rows: allRows.map((m) {
            final isPrimary = m.model == metrics.primaryModel;
            final style = TextStyle(
              fontWeight: isPrimary ? FontWeight.w800 : FontWeight.w500,
              color: isPrimary ? context.colors.primary : context.textPrimary,
              fontSize: 12.5,
            );
            return DataRow(
              cells: [
                DataCell(Text(m.model, style: style)),
                DataCell(Text(m.accuracy.toStringAsFixed(3), style: style)),
                DataCell(
                  Text(m.balancedAccuracy.toStringAsFixed(3), style: style),
                ),
                DataCell(Text(m.precision.toStringAsFixed(3), style: style)),
                DataCell(Text(m.recall.toStringAsFixed(3), style: style)),
                DataCell(Text(m.f1Score.toStringAsFixed(3), style: style)),
                DataCell(Text(m.rocAuc.toStringAsFixed(3), style: style)),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _GlobalShapCard extends StatelessWidget {
  const _GlobalShapCard({required this.items});

  final List<ShapGlobalFeature> items;

  @override
  Widget build(BuildContext context) {
    final top = items.take(8).toList();
    final maxVal = top.isEmpty
        ? 1.0
        : top
            .map((e) => e.meanAbsShap)
            .reduce((a, b) => a > b ? a : b)
            .clamp(0.0001, double.infinity);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            for (final item in top) ...[
              _ShapBarRow(
                feature: item.feature,
                value: item.meanAbsShap,
                maxAbs: maxVal,
                positiveColor: context.colors.primary,
                negativeColor: context.colors.primary,
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}
