import 'package:material_ui/material_ui.dart';
import '../services/dynamic_island_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';
import '../widgets/status_badge.dart';
import '../widgets/tip_card.dart';

class _TipEntry {
  const _TipEntry({
    required this.icon,
    required this.category,
    required this.title,
    required this.description,
    required this.readTime,
  });

  final IconData icon;
  final String category;
  final String title;
  final String description;
  final String readTime;
}

/// Educational screen presenting actionable digital privacy best practices.
class PrivacyTipsScreen extends StatefulWidget {
  const PrivacyTipsScreen({super.key});

  @override
  State<PrivacyTipsScreen> createState() => _PrivacyTipsScreenState();
}

class _PrivacyTipsScreenState extends State<PrivacyTipsScreen> {
  String _selectedCategory = 'All';

  static const List<String> _categories = [
    'All',
    'Permissions',
    'Accounts',
    'Network',
    'Hygiene',
    'Device',
  ];

  static const List<_TipEntry> _tips = [
    _TipEntry(
      icon: Icons.location_off_outlined,
      category: 'Permissions',
      title: 'Use "While Using the App" for Location',
      description:
          'Avoid granting "Allow all the time" location access unless an app genuinely requires background tracking, such as navigation or family safety tools.',
      readTime: '1 min read',
    ),
    _TipEntry(
      icon: Icons.password_rounded,
      category: 'Accounts',
      title: 'Enable App-Based Two-Factor Authentication',
      description:
          'Prefer an authenticator app or hardware security key over SMS codes to protect important accounts from SIM-swapping attacks.',
      readTime: '2 min read',
    ),
    _TipEntry(
      icon: Icons.dns_outlined,
      category: 'Network',
      title: 'Configure Private DNS on Android',
      description:
          'Android supports encrypted DNS-over-TLS in Network settings, helping shield your domain lookups on public Wi-Fi networks.',
      readTime: '2 min read',
    ),
    _TipEntry(
      icon: Icons.cleaning_services_outlined,
      category: 'Hygiene',
      title: 'Remove Unused Apps Regularly',
      description:
          'Dormant apps can still retain permissions and receive silent updates. Uninstalling apps you no longer use reduces your privacy surface.',
      readTime: '1 min read',
    ),
    _TipEntry(
      icon: Icons.lock_clock_outlined,
      category: 'Device',
      title: 'Keep Screen Lock Timeout Short',
      description:
          'Set your device auto-lock to 30 seconds or 1 minute and hide sensitive notification content from the lock screen.',
      readTime: '1 min read',
    ),
  ];

  Color _accentFor(BuildContext context, String category) {
    switch (category) {
      case 'Accounts':
      case 'Device':
        return context.protectedColor;
      case 'Network':
        return context.purpleAccent;
      case 'Hygiene':
        return context.warningColor;
      default:
        return context.colors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final purple = context.purpleAccent;
    final filtered = _selectedCategory == 'All'
        ? _tips
        : _tips.where((t) => t.category == _selectedCategory).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.cardRadius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                context.surfaceHighlight,
                context.surfaceCard,
              ],
            ),
            border: Border.all(
              color: purple.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Container(
                height: 50,
                width: 50,
                decoration: BoxDecoration(
                  color: purple.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: purple.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(
                  Icons.school_outlined,
                  color: purple,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusBadge(
                      label: 'Security Academy',
                      color: purple,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Strengthen Your Digital Hygiene',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.textPrimary,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_tips.length} curated guides for everyday Android privacy.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _categories.map((category) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(category),
                  selected: category == _selectedCategory,
                  onSelected: (_) {
                    setState(() => _selectedCategory = category);
                    final count = category == 'All'
                        ? _tips.length
                        : _tips.where((t) => t.category == category).length;
                    DynamicIslandController.instance.showCompleted(
                      title: 'Tip Filter: $category',
                      subtitle: '$count security guides available',
                      icon: Icons.lightbulb_outline_rounded,
                    );
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 20),
        SectionHeader(
          title: 'Privacy Best Practices',
          subtitle: 'Showing ${filtered.length} guides',
        ),
        const SizedBox(height: 12),
        for (final tip in filtered) ...[
          TipCard(
            icon: tip.icon,
            category: tip.category,
            title: tip.title,
            description: tip.description,
            accentColor: _accentFor(context, tip.category),
            readTime: tip.readTime,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}
