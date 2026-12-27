import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

/// Reusable card representing an Android permission category with risk level
/// and interactive monitoring toggle.
class PermissionItemCard extends StatelessWidget {
  const PermissionItemCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.riskLabel,
    required this.riskColor,
    required this.isMonitored,
    required this.onToggle,
    this.metaInfo,
  });

  final IconData icon;
  final String title;
  final String description;
  final String riskLabel;
  final Color riskColor;
  final bool isMonitored;
  final ValueChanged<bool> onToggle;
  final String? metaInfo;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: context.surfaceCard,
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        border: Border.all(
          color: isMonitored
              ? context.colors.primary.withValues(alpha: 0.45)
              : context.colors.outline,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.2 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 46,
              width: 46,
              decoration: BoxDecoration(
                color: riskColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: riskColor.withValues(alpha: 0.28),
                ),
              ),
              child: Icon(icon, color: riskColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title,
                        style:
                            Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: context.textPrimary,
                                ),
                      ),
                      StatusBadge(label: riskLabel, color: riskColor),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    description,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.textSecondary,
                          height: 1.4,
                        ),
                  ),
                  if (metaInfo != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      metaInfo!,
                      style: TextStyle(
                        color: context.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch.adaptive(
              value: isMonitored,
              activeThumbColor: context.colors.primary,
              onChanged: onToggle,
            ),
          ],
        ),
      ),
    );
  }
}
