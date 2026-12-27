import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

/// Hero card on the dashboard displaying an animated circular Privacy Score
/// gauge, device protection status, and primary action button.
class PrivacyStatusCard extends StatelessWidget {
  const PrivacyStatusCard({
    super.key,
    required this.score,
    required this.statusTitle,
    required this.statusSubtitle,
    required this.badgeLabel,
    required this.onReviewTap,
  });

  final int score;
  final String statusTitle;
  final String statusSubtitle;
  final String badgeLabel;
  final VoidCallback onReviewTap;

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    final protected = context.protectedColor;
    final purple = context.purpleAccent;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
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
          color: purple.withValues(alpha: 0.35),
        ),
        boxShadow: [
          BoxShadow(
            color: purple.withValues(alpha: context.isDark ? 0.12 : 0.07),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 340;
          final gaugeSize = isCompact ? 112.0 : 128.0;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _PrivacyScoreGauge(
                    score: score,
                    size: gaugeSize,
                  ),
                  SizedBox(width: isCompact ? 14 : 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusBadge(
                          label: badgeLabel,
                          color: protected,
                          icon: Icons.verified_user_rounded,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          statusTitle,
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: context.textPrimary,
                                    letterSpacing: -0.3,
                                  ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          statusSubtitle,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: context.textSecondary,
                                    height: 1.45,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _StatusPill(
                    icon: Icons.shield_outlined,
                    label: 'Real-Time Guard',
                    color: primary,
                  ),
                  _StatusPill(
                    icon: Icons.lock_outline_rounded,
                    label: 'Local-First',
                    color: purple,
                  ),
                  _StatusPill(
                    icon: Icons.check_circle_outline_rounded,
                    label: 'Device Protected',
                    color: protected,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onReviewTap,
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: context.colors.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.tune_rounded, size: 19),
                  label: const Text(
                    'Review App Permissions',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PrivacyScoreGauge extends StatelessWidget {
  const _PrivacyScoreGauge({
    required this.score,
    required this.size,
  });

  final int score;
  final double size;

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    final purple = context.purpleAccent;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: score / 100),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        final displayScore = (value * 100).round();
        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: size,
                height: size,
                child: CircularProgressIndicator(
                  value: 1,
                  strokeWidth: 9,
                  color: context.colors.outline.withValues(alpha: 0.45),
                ),
              ),
              SizedBox(
                width: size,
                height: size,
                child: CircularProgressIndicator(
                  value: value,
                  strokeWidth: 9,
                  strokeCap: StrokeCap.round,
                  valueColor: AlwaysStoppedAnimation<Color>(primary),
                ),
              ),
              Container(
                width: size - 24,
                height: size - 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.surfaceCard.withValues(alpha: 0.85),
                  border: Border.all(
                    color: purple.withValues(alpha: 0.28),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$displayScore',
                      style: TextStyle(
                        fontSize: size * 0.26,
                        fontWeight: FontWeight.w800,
                        color: context.textPrimary,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'SCORE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                        color: primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: context.surfaceCard.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colors.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: context.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
