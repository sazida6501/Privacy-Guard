import 'package:material_ui/material_ui.dart';
import '../services/dynamic_island_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/permission_item_card.dart';
import '../widgets/section_header.dart';
import '../widgets/status_badge.dart';

class _PermissionEntry {
  _PermissionEntry({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.metaInfo,
    required this.riskLabel,
    required this.icon,
    required this.isMonitored,
  });

  final String id;
  final String title;
  final String category;
  final String description;
  final String metaInfo;
  final String riskLabel;
  final IconData icon;
  bool isMonitored;
}

/// Screen for reviewing and toggling monitored Android permission categories.
class AppPermissionsScreen extends StatefulWidget {
  const AppPermissionsScreen({super.key});

  @override
  State<AppPermissionsScreen> createState() => _AppPermissionsScreenState();
}

class _AppPermissionsScreenState extends State<AppPermissionsScreen> {
  String _selectedCategory = 'All';

  final List<String> _categories = const [
    'All',
    'High Risk',
    'Medium Risk',
    'Standard',
  ];

  final List<_PermissionEntry> _permissions = [
    _PermissionEntry(
      id: 'camera',
      title: 'Camera',
      category: 'High Risk',
      description:
          'Monitors foreground and background camera access requests across installed applications.',
      metaInfo: 'Scope: Video & Photo Capture',
      riskLabel: 'High Risk',
      icon: Icons.camera_alt_outlined,
      isMonitored: true,
    ),
    _PermissionEntry(
      id: 'microphone',
      title: 'Microphone',
      category: 'High Risk',
      description:
          'Tracks audio recording permissions so no app captures voice input unexpectedly.',
      metaInfo: 'Scope: Live Audio Input',
      riskLabel: 'High Risk',
      icon: Icons.mic_none_rounded,
      isMonitored: true,
    ),
    _PermissionEntry(
      id: 'location',
      title: 'Location',
      category: 'High Risk',
      description:
          'Controls which apps can read precise GPS or approximate network location in the background.',
      metaInfo: 'Scope: GPS & Network Coordinates',
      riskLabel: 'High Risk',
      icon: Icons.location_on_outlined,
      isMonitored: true,
    ),
    _PermissionEntry(
      id: 'contacts',
      title: 'Contacts',
      category: 'Medium Risk',
      description:
          'Reviews apps requesting access to your personal address book and contact metadata.',
      metaInfo: 'Scope: Address Book Read/Write',
      riskLabel: 'Medium Risk',
      icon: Icons.contacts_outlined,
      isMonitored: false,
    ),
    _PermissionEntry(
      id: 'storage',
      title: 'Storage',
      category: 'Medium Risk',
      description:
          'Audits scoped storage, downloads, and media gallery permissions granted to third-party apps.',
      metaInfo: 'Scope: Photos, Media & Files',
      riskLabel: 'Medium Risk',
      icon: Icons.folder_open_rounded,
      isMonitored: true,
    ),
    _PermissionEntry(
      id: 'notifications',
      title: 'Notifications',
      category: 'Standard',
      description:
          'Manages notification listener and push alert permissions for distraction-free privacy.',
      metaInfo: 'Scope: Alert & Listener Access',
      riskLabel: 'Low Risk',
      icon: Icons.notifications_none_rounded,
      isMonitored: false,
    ),
  ];

  Color _riskColorFor(BuildContext context, String category) {
    switch (category) {
      case 'High Risk':
        return context.dangerColor;
      case 'Medium Risk':
        return context.warningColor;
      default:
        return context.protectedColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    final filtered = _selectedCategory == 'All'
        ? _permissions
        : _permissions
            .where((item) => item.category == _selectedCategory)
            .toList();
    final monitoredCount =
        _permissions.where((item) => item.isMonitored).length;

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
              color: primary.withValues(alpha: 0.28),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black
                    .withValues(alpha: context.isDark ? 0.22 : 0.06),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                height: 52,
                width: 52,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(
                  Icons.admin_panel_settings_rounded,
                  color: primary,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusBadge(
                      label: 'Permission Watchlist',
                      color: primary,
                      icon: Icons.visibility_outlined,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$monitoredCount of ${_permissions.length} categories monitored',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.textPrimary,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Toggle sensitive sensors and data categories to keep under active watch.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.textSecondary,
                            height: 1.35,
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
              final selected = category == _selectedCategory;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  onSelected: (_) {
                    setState(() => _selectedCategory = category);
                    DynamicIslandController.instance.setIdleContext(
                      title: 'Audit: $category',
                      subtitle: 'Permission watchlist filter',
                      icon: Icons.admin_panel_settings_outlined,
                    );
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 20),
        SectionHeader(
          title: 'Permission Categories',
          subtitle: 'Showing ${filtered.length} categories',
        ),
        const SizedBox(height: 12),
        for (final item in filtered) ...[
          PermissionItemCard(
            icon: item.icon,
            title: item.title,
            description: item.description,
            metaInfo: item.metaInfo,
            riskLabel: item.riskLabel,
            riskColor: _riskColorFor(context, item.category),
            isMonitored: item.isMonitored,
            onToggle: (value) {
              setState(() => item.isMonitored = value);
              final updatedCount =
                  _permissions.where((p) => p.isMonitored).length;
              DynamicIslandController.instance.showCompleted(
                title: '${item.title} ${value ? 'Monitored' : 'Paused'}',
                subtitle: '$updatedCount of ${_permissions.length} watched',
                icon: item.icon,
              );
            },
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}
