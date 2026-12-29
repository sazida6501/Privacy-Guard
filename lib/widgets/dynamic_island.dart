import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../services/dynamic_island_controller.dart';
import '../theme/app_theme.dart';

/// App-wide in-app Dynamic Island-style status pill for Android.
///
/// Mounted once at the application root so it persists across startup, auth,
/// tabs, and pushed detail screens without duplicating widgets or rebuilding
/// the underlying page tree.
class DynamicIslandOverlay extends StatelessWidget {
  const DynamicIslandOverlay({
    super.key,
    required this.controller,
  });

  final DynamicIslandController controller;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 2, left: 12, right: 12),
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final visible = controller.isVisible;
              final screenWidth = MediaQuery.sizeOf(context).width;
              final expanded = controller.isExpanded;
              final maxWidth = math.max(
                160.0,
                math.min(
                  screenWidth - 116,
                  expanded ? 290.0 : 200.0,
                ),
              );

              final accent = _resolveAccent(context);
              final isActive = controller.mode == DynamicIslandMode.active;
              final isStartup = controller.mode == DynamicIslandMode.startup;

              return IgnorePointer(
                ignoring: !visible,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    return FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.9, end: 1.0)
                            .animate(animation),
                        alignment: Alignment.topCenter,
                        child: child,
                      ),
                    );
                  },
                  child: !visible
                      ? const SizedBox.shrink(key: ValueKey('island-hidden'))
                      : Material(
                          key: const ValueKey('island-visible'),
                          type: MaterialType.transparency,
                          child: Semantics(
                            button: true,
                            label:
                                'Privacy Guard status pill: ${controller.title}',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: controller.toggleExpanded,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 280),
                                curve: Curves.easeOutCubic,
                                constraints: BoxConstraints(
                                  minWidth: expanded
                                      ? math.min(280.0, maxWidth)
                                      : 148.0,
                                  maxWidth: maxWidth,
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: expanded ? 14 : 10,
                                  vertical: expanded ? 10 : 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black,
                                  borderRadius: BorderRadius.circular(
                                    expanded ? 24 : 999,
                                  ),
                                  border: Border.all(
                                    color: accent.withValues(
                                      alpha: isActive || isStartup ? 0.90 : 0.72,
                                    ),
                                    width: isActive ? 1.5 : 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: accent.withValues(
                                        alpha:
                                            isActive || isStartup ? 0.34 : 0.22,
                                      ),
                                      blurRadius: expanded ? 20 : 14,
                                      offset: const Offset(0, 4),
                                    ),
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.65),
                                      blurRadius: 12,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: AnimatedSize(
                                  duration: const Duration(milliseconds: 260),
                                  curve: Curves.easeOutCubic,
                                  alignment: Alignment.topCenter,
                                  child: expanded
                                      ? _ExpandedIslandContent(
                                          controller: controller,
                                          accent: accent,
                                        )
                                      : _CompactIslandContent(
                                          controller: controller,
                                          accent: accent,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Color _resolveAccent(BuildContext context) {
    if (controller.accentColor != null) return controller.accentColor!;
    switch (controller.mode) {
      case DynamicIslandMode.startup:
      case DynamicIslandMode.active:
        return const Color(0xFF22D3EE);
      case DynamicIslandMode.completed:
        return context.protectedColor;
      case DynamicIslandMode.error:
        return context.dangerColor;
      case DynamicIslandMode.idle:
        return context.colors.primary;
    }
  }
}

class _CompactIslandContent extends StatelessWidget {
  const _CompactIslandContent({
    required this.controller,
    required this.accent,
  });

  final DynamicIslandController controller;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isActive = controller.mode == DynamicIslandMode.active;
    final progress = controller.progress;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _IslandLeadingIcon(
          controller: controller,
          accent: accent,
          size: 18,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            controller.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (isActive)
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 2,
              color: accent,
              backgroundColor: Colors.white.withValues(alpha: 0.16),
            ),
          )
        else
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent,
            ),
          ),
      ],
    );
  }
}

class _ExpandedIslandContent extends StatelessWidget {
  const _ExpandedIslandContent({
    required this.controller,
    required this.accent,
  });

  final DynamicIslandController controller;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isActive = controller.mode == DynamicIslandMode.active;
    final progress = controller.progress;
    final percentText =
        progress != null ? '${(progress * 100).round()}%' : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: _IslandLeadingIcon(
                controller: controller,
                accent: accent,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    controller.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    controller.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (percentText != null) ...[
              const SizedBox(width: 8),
              Text(
                percentText,
                style: TextStyle(
                  color: accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ] else ...[
              const SizedBox(width: 6),
              Icon(
                Icons.keyboard_arrow_up_rounded,
                size: 18,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ],
          ],
        ),
        if (isActive && progress != null) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              color: accent,
              backgroundColor: Colors.white.withValues(alpha: 0.14),
            ),
          ),
        ],
      ],
    );
  }
}

class _IslandLeadingIcon extends StatelessWidget {
  const _IslandLeadingIcon({
    required this.controller,
    required this.accent,
    required this.size,
  });

  final DynamicIslandController controller;
  final Color accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bytes = controller.iconBytes;
    if (bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      );
    }
    return Icon(
      controller.iconData,
      size: size,
      color: accent,
    );
  }
}
