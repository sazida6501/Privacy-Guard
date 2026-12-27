import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

/// Reusable card for displaying a privacy best-practice tip.
class TipCard extends StatelessWidget {
  const TipCard({
    super.key,
    required this.icon,
    required this.category,
    required this.title,
    required this.description,
    this.accentColor,
    this.readTime,
  });

  final IconData icon;
  final String category;
  final String title;
  final String description;
  final Color? accentColor;
  final String? readTime;

  @override
  Widget build(BuildContext context) {
    final resolvedAccent = accentColor ?? context.colors.primary;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.18 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: resolvedAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: resolvedAccent.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Icon(icon, size: 20, color: resolvedAccent),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: StatusBadge(label: category, color: resolvedAccent),
                  ),
                  if (readTime != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      readTime!,
                      style: TextStyle(
                        color: context.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                description,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.textSecondary,
                      height: 1.45,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
