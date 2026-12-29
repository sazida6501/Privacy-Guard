import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

/// Ambient smoky charcoal-navy backdrop with soft lavender and warm amber
/// radial glows behind frosted glass cards (matching the Liquid Glass reference).
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [
                  Color(0xFF0E1320),
                  Color(0xFF161D2E),
                  Color(0xFF1A182D),
                ]
              : const [
                  Color(0xFFEEF3FB),
                  Color(0xFFE6ECF9),
                  Color(0xFFF3F0FA),
                ],
        ),
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          if (isDark) ...[
            Positioned(
              top: -60,
              right: -50,
              child: IgnorePointer(
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFF8F7AD8).withValues(alpha: 0.24),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -70,
              left: -50,
              child: IgnorePointer(
                child: Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFB48A64).withValues(alpha: 0.22),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          child,
        ],
      ),
    );
  }
}

/// Frosted translucent Privacy Guard shield-with-lock brand emblem.
class PrivacyGuardLogo extends StatelessWidget {
  const PrivacyGuardLogo({super.key, this.size = 92});

  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final primary = context.colors.primary;
    final purple = context.purpleAccent;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: 0.20),
                  purple.withValues(alpha: 0.16),
                  Colors.white.withValues(alpha: 0.06),
                ]
              : [
                  Colors.white.withValues(alpha: 0.90),
                  primary.withValues(alpha: 0.14),
                ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: isDark ? 0.38 : 0.85),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: purple.withValues(alpha: isDark ? 0.28 : 0.14),
            blurRadius: 28,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.shield_outlined,
            size: size * 0.62,
            color: Colors.white.withValues(alpha: isDark ? 0.88 : 0.85),
          ),
          Icon(
            Icons.lock_rounded,
            size: size * 0.28,
            color: isDark ? Colors.white : primary,
          ),
        ],
      ),
    );
  }
}

/// Frosted Liquid Glass card using BackdropFilter + ImageFilter.blur,
/// translucent gradient, and soft silver-white border.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.borderRadius = AppTokens.cardRadius,
    this.padding,
    this.borderColor,
    this.blurSigma = 14,
    this.onTap,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? borderColor;
  final double blurSigma;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final radius = BorderRadius.circular(borderRadius);
    final effectiveBorder = borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.75));

    final surface = ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? [
                      Colors.white.withValues(alpha: 0.10),
                      Colors.white.withValues(alpha: 0.04),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.85),
                      Colors.white.withValues(alpha: 0.65),
                    ],
            ),
            border: Border.all(color: effectiveBorder, width: 1.1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: onTap != null
              ? Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: onTap,
                    borderRadius: radius,
                    child: padding != null
                        ? Padding(padding: padding!, child: child)
                        : child,
                  ),
                )
              : (padding != null
                  ? Padding(padding: padding!, child: child)
                  : child),
        ),
      ),
    );

    if (onTap == null) return surface;
    return PressableScale(child: surface);
  }
}

/// Subtle tactile scale feedback on press without blocking InkWell taps.
class PressableScale extends StatefulWidget {
  const PressableScale({super.key, required this.child});

  final Widget child;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
