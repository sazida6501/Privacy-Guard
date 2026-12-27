import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../services/ml_prediction_service.dart';
import '../theme/app_theme.dart';

const List<Color> _modelPalette = [
  Color(0xFF22D3EE), // Cyan
  Color(0xFF3B82F6), // Electric Blue
  Color(0xFFA855F7), // Purple
  Color(0xFF10B981), // Emerald
  Color(0xFFF59E0B), // Amber
  Color(0xFFEC4899), // Pink
  Color(0xFF6366F1), // Indigo
];

String _shortModelName(String name) {
  switch (name) {
    case 'Logistic Regression':
      return 'LogReg';
    case 'Decision Tree':
      return 'DecTree';
    case 'Random Forest':
      return 'RandFor';
    case 'K-Nearest Neighbors':
      return 'KNN';
    case 'Support Vector Machine':
      return 'SVM';
    default:
      return name;
  }
}

class WaterfallStep {
  const WaterfallStep({
    required this.feature,
    required this.shapValue,
    required this.start,
    required this.end,
  });

  final String feature;
  final double shapValue;
  final double start;
  final double end;
}

/// Computes cumulative waterfall steps from [baseValue] across top SHAP contributions.
List<WaterfallStep> computeWaterfallSteps(
  double baseValue,
  List<ShapContribution> contributions, {
  int maxFeatures = 8,
}) {
  final top = contributions.take(maxFeatures).toList();
  var running = baseValue;
  final steps = <WaterfallStep>[];
  for (final item in top) {
    final next = running + item.shapValue;
    steps.add(
      WaterfallStep(
        feature: item.feature,
        shapValue: item.shapValue,
        start: running,
        end: next,
      ),
    );
    running = next;
  }
  return steps;
}

/// 1. Grouped Bar Chart comparing Accuracy, Precision, Recall, F1, and ROC-AUC.
class GroupedMetricsBarChart extends StatelessWidget {
  const GroupedMetricsBarChart({
    super.key,
    required this.models,
    required this.selectedModel,
  });

  final List<ModelEvaluationMetric> models;
  final String selectedModel;

  @override
  Widget build(BuildContext context) {
    if (models.isEmpty) {
      return const _EmptyChartCard(
        title: '7-Model Metrics Comparison',
        message: 'Model evaluation metrics are unavailable.',
      );
    }

    const metricLabels = ['Acc', 'Prec', 'Recall', 'F1', 'AUC'];
    const metricColors = [
      Color(0xFF22D3EE),
      Color(0xFF3B82F6),
      Color(0xFFA855F7),
      Color(0xFF10B981),
      Color(0xFFF59E0B),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Grouped Performance Comparison (All 7 Models)',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.textPrimary,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                for (var i = 0; i < metricLabels.length; i++)
                  _LegendDot(color: metricColors[i], label: metricLabels[i]),
              ],
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final m in models) ...[
                    _ModelBarGroup(
                      label: _shortModelName(m.model),
                      values: [
                        m.accuracy,
                        m.precision,
                        m.recall,
                        m.f1Score,
                        m.rocAuc,
                      ],
                      colors: metricColors,
                      isSelected: m.model == selectedModel,
                    ),
                    const SizedBox(width: 14),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModelBarGroup extends StatelessWidget {
  const _ModelBarGroup({
    required this.label,
    required this.values,
    required this.colors,
    required this.isSelected,
  });

  final String label;
  final List<double> values;
  final List<Color> colors;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    const maxHeight = 110.0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: isSelected
            ? context.colors.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: isSelected
            ? Border.all(color: context.colors.primary.withValues(alpha: 0.5))
            : null,
      ),
      child: Column(
        children: [
          SizedBox(
            height: maxHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < values.length; i++) ...[
                  Tooltip(
                    message: values[i].toStringAsFixed(3),
                    child: Container(
                      width: 9,
                      height: (values[i].clamp(0.0, 1.0) * maxHeight)
                          .clamp(3.0, maxHeight),
                      decoration: BoxDecoration(
                        color: colors[i],
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  if (i < values.length - 1) const SizedBox(width: 3),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              color:
                  isSelected ? context.colors.primary : context.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 2. ROC Curve Chart showing all 7 models with AUC values in the legend.
class RocCurvesChart extends StatelessWidget {
  const RocCurvesChart({
    super.key,
    required this.models,
    required this.selectedModel,
  });

  final List<ModelEvaluationMetric> models;
  final String selectedModel;

  @override
  Widget build(BuildContext context) {
    final withRoc = models.where((m) => m.rocCurve.isNotEmpty).toList();
    if (withRoc.isEmpty) {
      return const _EmptyChartCard(
        title: 'ROC Curves (Test Set)',
        message: 'ROC curve coordinates are unavailable for these metrics.',
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ROC Curves Across All 7 Models',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.textPrimary,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'True Positive Rate vs. False Positive Rate (held-out test set)',
              style: TextStyle(color: context.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 200,
              width: double.infinity,
              child: CustomPaint(
                painter: _RocPainter(
                  models: withRoc,
                  selectedModel: selectedModel,
                  gridColor: context.colors.outline.withValues(alpha: 0.45),
                  labelColor: context.textMuted,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                for (var i = 0; i < withRoc.length; i++)
                  _LegendDot(
                    color: _modelPalette[i % _modelPalette.length],
                    label:
                        '${_shortModelName(withRoc[i].model)} (${withRoc[i].rocAuc.toStringAsFixed(3)})',
                    bold: withRoc[i].model == selectedModel,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RocPainter extends CustomPainter {
  _RocPainter({
    required this.models,
    required this.selectedModel,
    required this.gridColor,
    required this.labelColor,
  });

  final List<ModelEvaluationMetric> models;
  final String selectedModel;
  final Color gridColor;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 34.0;
    const bottomPad = 24.0;
    const topPad = 8.0;
    const rightPad = 8.0;
    final chartW = math.max(10.0, size.width - leftPad - rightPad);
    final chartH = math.max(10.0, size.height - topPad - bottomPad);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (final frac in [0.0, 0.5, 1.0]) {
      final y = topPad + chartH * (1 - frac);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + chartW, y),
        gridPaint,
      );
      final x = leftPad + chartW * frac;
      canvas.drawLine(
        Offset(x, topPad),
        Offset(x, topPad + chartH),
        gridPaint,
      );
    }

    // Diagonal chance line
    canvas.drawLine(
      Offset(leftPad, topPad + chartH),
      Offset(leftPad + chartW, topPad),
      Paint()
        ..color = labelColor.withValues(alpha: 0.45)
        ..strokeWidth = 1.2,
    );

    for (var i = 0; i < models.length; i++) {
      final m = models[i];
      if (m.rocCurve.isEmpty) continue;
      final isSelected = m.model == selectedModel;
      final paint = Paint()
        ..color = _modelPalette[i % _modelPalette.length]
            .withValues(alpha: isSelected ? 1.0 : 0.65)
        ..strokeWidth = isSelected ? 2.8 : 1.6
        ..style = PaintingStyle.stroke;

      final path = Path();
      for (var j = 0; j < m.rocCurve.length; j++) {
        final pt = m.rocCurve[j];
        final px = leftPad + pt.fpr.clamp(0.0, 1.0) * chartW;
        final py = topPad + (1.0 - pt.tpr.clamp(0.0, 1.0)) * chartH;
        if (j == 0) {
          path.moveTo(px, py);
        } else {
          path.lineTo(px, py);
        }
      }
      canvas.drawPath(path, paint);
    }

    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (final label in [
      ('1.0', Offset(4, topPad - 2)),
      ('0.5', Offset(4, topPad + chartH * 0.5 - 6)),
      ('0.0', Offset(4, topPad + chartH - 8)),
      ('FPR →', Offset(leftPad + chartW * 0.42, topPad + chartH + 6)),
    ]) {
      tp.text = TextSpan(
        text: label.$1,
        style: TextStyle(color: labelColor, fontSize: 10),
      );
      tp.layout();
      tp.paint(canvas, label.$2);
    }
  }

  @override
  bool shouldRepaint(covariant _RocPainter oldDelegate) {
    return oldDelegate.selectedModel != selectedModel ||
        oldDelegate.models != models;
  }
}

/// 3. Confusion Matrix 2x2 Heatmap for the selected model.
class ConfusionMatrixHeatmap extends StatelessWidget {
  const ConfusionMatrixHeatmap({
    super.key,
    required this.metric,
  });

  final ModelEvaluationMetric? metric;

  @override
  Widget build(BuildContext context) {
    final cm = metric?.confusionMatrix;
    if (metric == null || cm == null || cm.total == 0) {
      return const _EmptyChartCard(
        title: 'Confusion Matrix Heatmap',
        message: 'Confusion matrix counts are unavailable for this model.',
      );
    }

    final maxCell = [cm.tn, cm.fp, cm.fn, cm.tp]
        .reduce((a, b) => a > b ? a : b)
        .clamp(1, 1000000);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Confusion Matrix — ${metric!.model}',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.textPrimary,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Actual vs. Predicted on ${cm.total} held-out test samples',
              style: TextStyle(color: context.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox(width: 68),
                Expanded(
                  child: Center(
                    child: Text(
                      'Pred: 0',
                      style: TextStyle(
                        color: context.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Center(
                    child: Text(
                      'Pred: 1',
                      style: TextStyle(
                        color: context.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _MatrixRow(
              rowLabel: 'Actual: 0',
              leftLabel: 'TN',
              leftVal: cm.tn,
              rightLabel: 'FP',
              rightVal: cm.fp,
              maxCell: maxCell,
              leftColor: context.protectedColor,
              rightColor: context.warningColor,
            ),
            const SizedBox(height: 8),
            _MatrixRow(
              rowLabel: 'Actual: 1',
              leftLabel: 'FN',
              leftVal: cm.fn,
              rightLabel: 'TP',
              rightVal: cm.tp,
              maxCell: maxCell,
              leftColor: context.dangerColor,
              rightColor: context.colors.primary,
            ),
          ],
        ),
      ),
    );
  }
}

class _MatrixRow extends StatelessWidget {
  const _MatrixRow({
    required this.rowLabel,
    required this.leftLabel,
    required this.leftVal,
    required this.rightLabel,
    required this.rightVal,
    required this.maxCell,
    required this.leftColor,
    required this.rightColor,
  });

  final String rowLabel;
  final String leftLabel;
  final int leftVal;
  final String rightLabel;
  final int rightVal;
  final int maxCell;
  final Color leftColor;
  final Color rightColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 68,
          child: Text(
            rowLabel,
            style: TextStyle(
              color: context.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: _MatrixCell(
            label: leftLabel,
            value: leftVal,
            intensity: (leftVal / maxCell).clamp(0.12, 0.75),
            color: leftColor,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MatrixCell(
            label: rightLabel,
            value: rightVal,
            intensity: (rightVal / maxCell).clamp(0.12, 0.75),
            color: rightColor,
          ),
        ),
      ],
    );
  }
}

class _MatrixCell extends StatelessWidget {
  const _MatrixCell({
    required this.label,
    required this.value,
    required this.intensity,
    required this.color,
  });

  final String label;
  final int value;
  final double intensity;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: intensity * 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              color: context.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              color: context.textSecondary,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// 4. Training-Time Comparison Horizontal Bar Chart.
class TrainingTimeBarChart extends StatelessWidget {
  const TrainingTimeBarChart({
    super.key,
    required this.models,
    required this.selectedModel,
  });

  final List<ModelEvaluationMetric> models;
  final String selectedModel;

  @override
  Widget build(BuildContext context) {
    if (models.isEmpty) {
      return const _EmptyChartCard(
        title: 'Training Time Comparison',
        message: 'Training durations are unavailable.',
      );
    }

    final maxMs = models
        .map((m) => m.trainingTimeMs)
        .reduce((a, b) => a > b ? a : b)
        .clamp(1.0, double.infinity);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Training Time Comparison (ms)',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.textPrimary,
                  ),
            ),
            const SizedBox(height: 10),
            for (final m in models) ...[
              Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Text(
                      _shortModelName(m.model),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: m.model == selectedModel
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: m.model == selectedModel
                            ? context.colors.primary
                            : context.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: (m.trainingTimeMs / maxMs).clamp(0.02, 1.0),
                        minHeight: 10,
                        color: m.model == selectedModel
                            ? context.colors.primary
                            : context.purpleAccent,
                        backgroundColor:
                            context.colors.outline.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 64,
                    child: Text(
                      '${m.trainingTimeMs.toStringAsFixed(1)} ms',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

/// 5. SHAP Summary / Beeswarm Plot synchronized to selected model.
class ShapBeeswarmChart extends StatelessWidget {
  const ShapBeeswarmChart({
    super.key,
    required this.modelName,
    required this.explainerName,
    required this.points,
  });

  final String modelName;
  final String explainerName;
  final List<ShapBeeswarmPoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const _EmptyChartCard(
        title: 'SHAP Summary / Beeswarm Plot',
        message: 'Beeswarm data is unavailable for this model.',
      );
    }

    final features = <String>[];
    for (final p in points) {
      if (!features.contains(p.feature)) features.add(p.feature);
    }
    final visibleFeatures = features.take(8).toList();
    final visiblePoints =
        points.where((p) => visibleFeatures.contains(p.feature)).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SHAP Beeswarm — $modelName ($explainerName)',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.textPrimary,
                  ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  'Feature value: ',
                  style: TextStyle(color: context.textSecondary, fontSize: 11),
                ),
                const _LegendDot(color: Color(0xFF3B82F6), label: 'Low'),
                const SizedBox(width: 10),
                const _LegendDot(color: Color(0xFFEC4899), label: 'High'),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: visibleFeatures.length * 28.0 + 24,
              width: double.infinity,
              child: CustomPaint(
                painter: _BeeswarmPainter(
                  features: visibleFeatures,
                  points: visiblePoints,
                  labelColor: context.textSecondary,
                  axisColor: context.colors.outline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BeeswarmPainter extends CustomPainter {
  _BeeswarmPainter({
    required this.features,
    required this.points,
    required this.labelColor,
    required this.axisColor,
  });

  final List<String> features;
  final List<ShapBeeswarmPoint> points;
  final Color labelColor;
  final Color axisColor;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 112.0;
    const rightPad = 12.0;
    const rowHeight = 28.0;
    final plotW = math.max(20.0, size.width - leftPad - rightPad);

    var maxAbs = 0.05;
    for (final p in points) {
      if (p.shapValue.abs() > maxAbs) maxAbs = p.shapValue.abs();
    }

    final zeroX = leftPad + plotW / 2;
    canvas.drawLine(
      Offset(zeroX, 0),
      Offset(zeroX, features.length * rowHeight),
      Paint()
        ..color = axisColor
        ..strokeWidth = 1.2,
    );

    final tp = TextPainter(textDirection: TextDirection.ltr);
    final featureRow = {for (var i = 0; i < features.length; i++) features[i]: i};

    for (var i = 0; i < features.length; i++) {
      final yCenter = i * rowHeight + rowHeight / 2;
      canvas.drawLine(
        Offset(leftPad, yCenter),
        Offset(leftPad + plotW, yCenter),
        Paint()
          ..color = axisColor.withValues(alpha: 0.25)
          ..strokeWidth = 1,
      );
      tp.text = TextSpan(
        text: features[i],
        style: TextStyle(color: labelColor, fontSize: 10.5),
      );
      tp.layout(maxWidth: leftPad - 8);
      tp.paint(canvas, Offset(0, yCenter - tp.height / 2));
    }

    for (var idx = 0; idx < points.length; idx++) {
      final p = points[idx];
      final row = featureRow[p.feature];
      if (row == null) continue;
      final normX = (p.shapValue / maxAbs).clamp(-1.0, 1.0);
      final cx = zeroX + normX * (plotW / 2 - 6);
      final jitter = ((idx % 5) - 2) * 2.4;
      final cy = row * rowHeight + rowHeight / 2 + jitter;

      final dotColor = Color.lerp(
        const Color(0xFF3B82F6),
        const Color(0xFFEC4899),
        p.featureValueNorm,
      )!
          .withValues(alpha: 0.85);
      canvas.drawCircle(Offset(cx, cy), 3.3, Paint()..color = dotColor);
    }

    tp.text = TextSpan(
      text: 'SHAP value (0.0 center)',
      style: TextStyle(color: labelColor, fontSize: 10),
    );
    tp.layout();
    tp.paint(canvas, Offset(zeroX - tp.width / 2, features.length * rowHeight + 4));
  }

  @override
  bool shouldRepaint(covariant _BeeswarmPainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.features != features;
  }
}

/// 6. Individual Prediction SHAP Waterfall Plot.
class ShapWaterfallChart extends StatelessWidget {
  const ShapWaterfallChart({
    super.key,
    required this.prediction,
  });

  final MlPredictionResult prediction;

  @override
  Widget build(BuildContext context) {
    final steps = computeWaterfallSteps(
      prediction.baseValue,
      prediction.shapContributions,
    );
    if (steps.isEmpty) {
      return const _EmptyChartCard(
        title: 'Individual SHAP Waterfall Plot',
        message: 'Run a prediction to view the SHAP waterfall breakdown.',
      );
    }

    var minV = prediction.baseValue;
    var maxV = prediction.baseValue;
    for (final s in steps) {
      minV = math.min(minV, math.min(s.start, s.end));
      maxV = math.max(maxV, math.max(s.start, s.end));
    }
    final span = math.max(0.01, maxV - minV);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SHAP Waterfall — ${prediction.model}',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.textPrimary,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'E[f(x)] = ${prediction.baseValue.toStringAsFixed(3)} → f(x) = ${prediction.outputValue.toStringAsFixed(3)}',
              style: TextStyle(color: context.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            for (final step in steps) ...[
              _WaterfallBarRow(step: step, minV: minV, span: span),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

class _WaterfallBarRow extends StatelessWidget {
  const _WaterfallBarRow({
    required this.step,
    required this.minV,
    required this.span,
  });

  final WaterfallStep step;
  final double minV;
  final double span;

  @override
  Widget build(BuildContext context) {
    final isPos = step.shapValue >= 0;
    final barColor = isPos ? context.protectedColor : context.dangerColor;
    final leftFrac = ((math.min(step.start, step.end) - minV) / span)
        .clamp(0.0, 1.0);
    final widthFrac = ((step.end - step.start).abs() / span).clamp(0.02, 1.0);

    return Row(
      children: [
        SizedBox(
          width: 105,
          child: Text(
            step.feature,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: context.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final totalW = constraints.maxWidth;
              final leftPx = leftFrac * totalW;
              final barW = math.max(4.0, math.min(totalW - leftPx, widthFrac * totalW));
              return Container(
                height: 12,
                decoration: BoxDecoration(
                  color: context.surfaceElevated,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: leftPx,
                      top: 1,
                      bottom: 1,
                      width: barW,
                      child: Container(
                        decoration: BoxDecoration(
                          color: barColor,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 58,
          child: Text(
            '${isPos ? '+' : ''}${step.shapValue.toStringAsFixed(3)}',
            textAlign: TextAlign.end,
            style: TextStyle(
              color: barColor,
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    this.bold = false,
  });

  final Color color;
  final String label;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: bold ? context.textPrimary : context.textSecondary,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _EmptyChartCard extends StatelessWidget {
  const _EmptyChartCard({
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.textPrimary,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              style: TextStyle(color: context.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
