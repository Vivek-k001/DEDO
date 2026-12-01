import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'jelly_glass_button.dart';

/// iOS Liquid Glass Circular Action Button
///
/// Uses the shared [JellyGlassButton] design: opposing-diagonal specular rim
/// reflection (`GlassRimPainter`), soft inner bevel, light/dark glass body,
/// and non-dragging haptic + squishy spring tap bounce.
class CircularGlassButton extends StatelessWidget {
  final double size;
  final IconData? icon;
  final double? iconSize;
  final Color? iconColor;
  final String? badgeText;
  final Color? glowColor;
  final Widget? child;
  final bool isDark;
  final VoidCallback onTap;

  const CircularGlassButton({
    super.key,
    this.size = 44.0,
    this.icon,
    this.iconSize,
    this.iconColor,
    this.badgeText,
    this.glowColor,
    this.child,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return JellyGlassButton(
      size: size,
      icon: icon,
      iconSize: iconSize,
      iconColor: iconColor,
      badgeText: badgeText,
      glowColor: glowColor,
      isDark: isDark,
      onTap: onTap,
      child: child,
    );
  }
}

/// iOS Liquid Glass Pill / Stadium Action Button
///
/// Shares the exact `GlassRimPainter` opposing-diagonal reflection, soft inner
/// bevel, and squishy haptic spring tap physics with [JellyGlassButton].
class LiquidGlassPillButton extends StatelessWidget {
  final Widget child;
  final bool isDark;
  final VoidCallback onTap;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? glowColor;
  final bool isSelected;
  final Color? selectedColor;

  const LiquidGlassPillButton({
    super.key,
    required this.child,
    required this.isDark,
    required this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    this.borderRadius = 20.0,
    this.glowColor,
    this.isSelected = false,
    this.selectedColor,
  });

  @override
  Widget build(BuildContext context) {
    final accent = selectedColor ?? const Color(0xFF0A84FF);
    final baseFill = isSelected
        ? Color.alphaBlend(
            accent.withValues(alpha: isDark ? 0.72 : 0.85),
            isDark ? const Color(0xFF1F1F1F) : Colors.white,
          )
        : (isDark ? const Color(0xFF1F1F1F) : const Color(0xFFE3E3EA));

    final peakTL = isDark ? 0.58 : (isSelected ? 0.72 : 0.94);
    final peakBR = isDark ? 0.50 : (isSelected ? 0.62 : 0.82);
    final trough = isDark ? 0.04 : 0.10;
    final innerGlow = isDark ? 0.18 : 0.26;
    final rrect = BorderRadius.circular(borderRadius);

    return JellySquishTap(
      maxScaleOffset: 0.04,
      onTap: onTap,
      builder: (_, isEngaged, touchAngle, shimmerStrength, __) {
        final fillColor = isEngaged
            ? Color.alphaBlend(
                Colors.white.withValues(alpha: isDark ? 0.16 : 0.32),
                baseFill,
              )
            : baseFill;

        return Container(
          decoration: BoxDecoration(
            borderRadius: rrect,
            boxShadow: [
              BoxShadow(
                color: glowColor ??
                    (isSelected
                        ? accent.withValues(alpha: isDark ? 0.35 : 0.28)
                        : Colors.black.withValues(alpha: isDark ? 0.28 : 0.10)),
                blurRadius: isSelected ? 12 : (isDark ? 8 : 10),
                offset: Offset(0, isDark ? 2 : 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: rrect,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: CustomPaint(
                foregroundPainter: GlassRimPainter(
                  radius: borderRadius,
                  strokeWidth: 1.05,
                  peakTopLeftAlpha: peakTL,
                  peakBottomRightAlpha: peakBR,
                  troughAlpha: trough,
                  innerGlowAlpha: innerGlow,
                  pullAngle: touchAngle,
                  pullStrength: shimmerStrength,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  decoration: BoxDecoration(
                    borderRadius: rrect,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.alphaBlend(
                          Colors.white.withValues(alpha: isDark ? 0.05 : 0.26),
                          fillColor,
                        ),
                        fillColor,
                        Color.alphaBlend(
                          Colors.black.withValues(alpha: isDark ? 0.06 : 0.04),
                          fillColor,
                        ),
                      ],
                    ),
                  ),
                  child: Padding(
                    padding: padding,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Circular Liquid Glass Rim Painter
class CircularGlassRimPainter extends CustomPainter {
  final bool isDark;

  const CircularGlassRimPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 1.2) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final baseOutlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.14)
          : Colors.white.withValues(alpha: 0.45);
    canvas.drawCircle(center, radius, baseOutlinePaint);

    final rimLightPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width > 50 ? 1.3 : 1.1
      ..shader = SweepGradient(
        center: Alignment.center,
        startAngle: 0.0,
        endAngle: math.pi * 2,
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.08),
                Colors.white.withValues(alpha: 0.32),
                Colors.white.withValues(alpha: 0.10),
                Colors.white.withValues(alpha: 0.85),
                Colors.white.withValues(alpha: 0.50),
                Colors.white.withValues(alpha: 0.08),
              ]
            : [
                Colors.white.withValues(alpha: 0.25),
                Colors.white.withValues(alpha: 0.60),
                Colors.white.withValues(alpha: 0.30),
                Colors.white.withValues(alpha: 0.98),
                Colors.white.withValues(alpha: 0.70),
                Colors.white.withValues(alpha: 0.25),
              ],
        stops: const [0.0, 0.25, 0.45, 0.68, 0.85, 1.0],
      ).createShader(rect);

    canvas.drawCircle(center, radius, rimLightPaint);
  }

  @override
  bool shouldRepaint(covariant CircularGlassRimPainter oldDelegate) {
    return oldDelegate.isDark != isDark;
  }
}

/// Pill / Stadium Specular Glass Rim Painter
class PillGlassRimPainter extends CustomPainter {
  final bool isDark;
  final double borderRadius;

  const PillGlassRimPainter({
    required this.isDark,
    required this.borderRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0.5, 0.5, size.width - 1.0, size.height - 1.0);
    final rrect =
        RRect.fromRectAndRadius(rect, Radius.circular(borderRadius - 0.5));

    final baseOutlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.14)
          : Colors.white.withValues(alpha: 0.45);
    canvas.drawRRect(rrect, baseOutlinePaint);

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..shader = LinearGradient(
        begin: const Alignment(-0.8, -1.0),
        end: const Alignment(0.8, 1.0),
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.88),
                Colors.white.withValues(alpha: 0.48),
                Colors.white.withValues(alpha: 0.10),
                Colors.white.withValues(alpha: 0.38),
              ]
            : [
                Colors.white.withValues(alpha: 0.98),
                Colors.white.withValues(alpha: 0.75),
                Colors.white.withValues(alpha: 0.22),
                Colors.white.withValues(alpha: 0.65),
              ],
        stops: const [0.0, 0.35, 0.70, 1.0],
      ).createShader(rect);

    canvas.drawRRect(rrect, rimPaint);
  }

  @override
  bool shouldRepaint(covariant PillGlassRimPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.borderRadius != borderRadius;
  }
}
