import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import '../theme/glass_theme.dart';

/// Shared non-dragging, haptic + squishy spring press container.
///
/// Inflates smoothly on touch down, cancels cleanly if the pointer slides
/// outside the hit margin, and settles back via an underdamped spring on
/// release—without translating or dragging the widget out of position.
class JellySquishTap extends StatefulWidget {
  const JellySquishTap({
    super.key,
    required this.onTap,
    required this.builder,
    this.child,
    this.maxScaleOffset = 0.08,
    this.hapticsEnabled = true,
  });

  final VoidCallback onTap;
  final Widget Function(
    BuildContext context,
    bool isEngaged,
    double touchAngle,
    double shimmerStrength,
    Widget? child,
  ) builder;
  final Widget? child;
  final double maxScaleOffset;
  final bool hapticsEnabled;

  @override
  State<JellySquishTap> createState() => _JellySquishTapState();
}

class _JellySquishTapState extends State<JellySquishTap>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _scaleCtrl;

  int? _activePointer;
  bool _pressed = false;
  bool _outsideCancel = false;
  double _touchAngle = 0.0;

  static const _spring = SpringDescription(
    mass: 1.0,
    stiffness: 460.0,
    damping: 18.0,
  );

  @override
  void initState() {
    super.initState();
    _scaleCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scaleCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _activePointer != null) {
      _release();
    }
  }

  Size _widgetSize() {
    final renderObj = context.findRenderObject();
    if (renderObj is RenderBox && renderObj.hasSize) {
      return renderObj.size;
    }
    return const Size(44.0, 44.0);
  }

  bool _isOutsideBounds(Offset localPos, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final delta = localPos - center;
    if ((size.width - size.height).abs() < 0.5) {
      return delta.distance > size.width * 0.68;
    }
    final margin = math.min(size.width, size.height) * 0.25;
    return delta.dx.abs() > (size.width / 2 + margin) ||
        delta.dy.abs() > (size.height / 2 + margin);
  }

  void _inflate() {
    _scaleCtrl.animateTo(
      widget.maxScaleOffset,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
    );
  }

  void _springBack() {
    _scaleCtrl.animateWith(
      SpringSimulation(_spring, _scaleCtrl.value, 0.0, -0.35),
    );
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_activePointer != null) return;
    if (widget.hapticsEnabled) {
      HapticFeedback.lightImpact();
    }
    _scaleCtrl.stop();

    final size = _widgetSize();
    final delta = event.localPosition - Offset(size.width / 2, size.height / 2);
    final angle = delta.distance > 0.5 ? math.atan2(delta.dy, delta.dx) : 0.0;

    setState(() {
      _activePointer = event.pointer;
      _pressed = true;
      _outsideCancel = false;
      _touchAngle = angle;
    });
    _inflate();
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    final size = _widgetSize();
    final isOutside = _isOutsideBounds(event.localPosition, size);

    if (isOutside && !_outsideCancel) {
      if (widget.hapticsEnabled) {
        HapticFeedback.selectionClick();
      }
      setState(() => _outsideCancel = true);
      _springBack();
    } else if (!isOutside && _outsideCancel) {
      _scaleCtrl.stop();
      setState(() => _outsideCancel = false);
      _inflate();
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    final size = _widgetSize();
    final shouldTap =
        !_outsideCancel && !_isOutsideBounds(event.localPosition, size);
    _release();
    if (shouldTap) {
      widget.onTap();
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) return;
    _release();
  }

  void _release() {
    setState(() {
      _activePointer = null;
      _pressed = false;
      _outsideCancel = false;
    });
    _springBack();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: AnimatedBuilder(
        animation: _scaleCtrl,
        builder: (ctx, child) {
          final isEngaged = _pressed && !_outsideCancel;
          final scale = reduceMotion
              ? 1.0
              : (1.0 + _scaleCtrl.value).clamp(0.85, 1.15);
          final shimmerProgress = widget.maxScaleOffset > 0
              ? (_scaleCtrl.value / widget.maxScaleOffset).clamp(0.0, 1.0)
              : 0.0;
          final shimmerStrength = isEngaged ? 0.38 : shimmerProgress * 0.38;

          return Transform.scale(
            scale: scale,
            alignment: Alignment.center,
            child: widget.builder(
              ctx,
              isEngaged,
              _touchAngle,
              shimmerStrength,
              child,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// Liquid Glass circular / pill button with squishy haptic tap physics,
/// opposing-diagonal specular rim reflection (`GlassRimPainter`), and
/// light/dark theme adaptation for DEDO.
class JellyGlassButton extends StatelessWidget {
  const JellyGlassButton({
    super.key,
    this.size = 44.0,
    this.width,
    this.height,
    this.icon,
    this.iconSize,
    this.iconColor,
    this.child,
    this.badgeText,
    this.badgeColor,
    this.bgColor,
    this.glowColor,
    required this.isDark,
    required this.onTap,
    this.hapticsEnabled = true,
  });

  final double size;
  final double? width;
  final double? height;
  final IconData? icon;
  final double? iconSize;
  final Color? iconColor;
  final Widget? child;
  final String? badgeText;
  final Color? badgeColor;
  final Color? bgColor;
  final Color? glowColor;
  final bool isDark;
  final VoidCallback onTap;
  final bool hapticsEnabled;

  @override
  Widget build(BuildContext context) {
    final w = width ?? size;
    final h = height ?? size;
    final radius = h / 2;
    final baseFill =
        bgColor ?? (isDark ? const Color(0xFF1F1F1F) : const Color(0xFFE3E3EA));
    final effectiveIconColor =
        iconColor ?? (isDark ? Colors.white : const Color(0xFF1C1C1E));

    final peakTL = isDark ? 0.60 : 0.94;
    final peakBR = isDark ? 0.52 : 0.82;
    final trough = isDark ? 0.04 : 0.10;
    final innerGlow = isDark ? 0.20 : 0.28;

    return JellySquishTap(
      maxScaleOffset: (w - h).abs() > 8 ? 0.045 : 0.08,
      hapticsEnabled: hapticsEnabled,
      onTap: onTap,
      builder: (_, isEngaged, touchAngle, shimmerStrength, __) {
        final fillColor = isEngaged
            ? Color.alphaBlend(
                Colors.white.withValues(alpha: isDark ? 0.16 : 0.36),
                baseFill,
              )
            : baseFill;

        return Stack(
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              foregroundPainter: GlassRimPainter(
                radius: radius,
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
                width: w,
                height: h,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.alphaBlend(
                        Colors.white.withValues(alpha: isDark ? 0.04 : 0.28),
                        fillColor,
                      ),
                      fillColor,
                      Color.alphaBlend(
                        Colors.black.withValues(alpha: isDark ? 0.06 : 0.04),
                        fillColor,
                      ),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: [
                    BoxShadow(
                      color: glowColor ??
                          Colors.black.withValues(alpha: isDark ? 0.28 : 0.10),
                      blurRadius: isDark ? 8 : 10,
                      offset: Offset(0, isDark ? 2 : 3),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: child ??
                    Icon(
                      icon,
                      color: effectiveIconColor,
                      size: iconSize ?? (h * 0.48),
                    ),
              ),
            ),
            if (badgeText != null)
              Positioned(
                top: -3,
                right: -6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5.5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor ?? GlassTheme.accentPrimary,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: (badgeColor ?? GlassTheme.accentPrimary)
                            .withValues(alpha: 0.5),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    badgeText!,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Reusable frosted Liquid Glass container with backdrop blur and
/// opposing-diagonal specular rim reflection (`GlassRimPainter`).
class LiquidGlassSurface extends StatelessWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    required this.borderRadius,
    this.color,
    this.isDark,
    this.blurSigma = 28,
    this.rimWidth = 1.0,
    this.topRimAlpha,
    this.midRimAlpha,
    this.botRimAlpha,
    this.boxShadow,
  });

  final Widget child;
  final double borderRadius;
  final Color? color;
  final bool? isDark;
  final double blurSigma;
  final double rimWidth;
  final double? topRimAlpha;
  final double? midRimAlpha;
  final double? botRimAlpha;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    final dark = isDark ?? (Theme.of(context).brightness == Brightness.dark);
    final surfaceColor = color ??
        (dark
            ? const Color(0xE018181A)
            : Colors.white.withValues(alpha: 0.72));

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: boxShadow ?? GlassTheme.glassShadow(dark),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: CustomPaint(
            foregroundPainter: GlassRimPainter(
              radius: borderRadius,
              strokeWidth: rimWidth,
              peakTopLeftAlpha: topRimAlpha ?? (dark ? 0.46 : 0.85),
              peakBottomRightAlpha: botRimAlpha ?? (dark ? 0.38 : 0.70),
              troughAlpha: midRimAlpha ?? (dark ? 0.06 : 0.12),
              innerGlowAlpha: dark ? 0.14 : 0.22,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(borderRadius),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the iOS 26 Liquid Glass opposing-diagonal rim reflection:
/// crisp specular peaks at top-left (~225°) and bottom-right (~45°), fading
/// cleanly at top-right (~315°) and bottom-left (~135°), plus a soft inner bevel
/// and dynamic directional light gleam shifting toward [pullAngle].
class GlassRimPainter extends CustomPainter {
  const GlassRimPainter({
    required this.radius,
    this.strokeWidth = 1.05,
    this.peakTopLeftAlpha = 0.58,
    this.peakBottomRightAlpha = 0.50,
    this.troughAlpha = 0.04,
    this.innerGlowAlpha = 0.18,
    this.pullAngle = 0.0,
    this.pullStrength = 0.0,
  });

  final double radius;
  final double strokeWidth;
  final double peakTopLeftAlpha;
  final double peakBottomRightAlpha;
  final double troughAlpha;
  final double innerGlowAlpha;
  final double pullAngle;
  final double pullStrength;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outerClip = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    final midGlowBR = (peakBottomRightAlpha + troughAlpha) * 0.42;
    final midGlowTL = (peakTopLeftAlpha + troughAlpha) * 0.42;

    final sweepColors = [
      Colors.white.withValues(alpha: midGlowBR), // 0° (right)
      Colors.white.withValues(alpha: peakBottomRightAlpha), // 45° (BR peak)
      Colors.white.withValues(alpha: midGlowBR), // 90° (bottom)
      Colors.white.withValues(alpha: troughAlpha), // 135° (BL trough)
      Colors.white.withValues(alpha: midGlowTL), // 180° (left)
      Colors.white.withValues(alpha: peakTopLeftAlpha), // 225° (TL peak)
      Colors.white.withValues(alpha: midGlowTL), // 270° (top)
      Colors.white.withValues(alpha: troughAlpha), // 315° (TR trough)
      Colors.white.withValues(alpha: midGlowBR), // 360° (right)
    ];

    const stops = [0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1.0];

    canvas.save();
    canvas.clipRRect(outerClip);

    // Dynamic specular surface sheen toward the active touch point
    if (pullStrength > 0.01) {
      final alignX = math.cos(pullAngle) * 0.72;
      final alignY = math.sin(pullAngle) * 0.72;
      final sheenPaint = Paint()
        ..shader = RadialGradient(
          center: Alignment(alignX, alignY),
          radius: 1.05,
          colors: [
            Colors.white.withValues(alpha: 0.22 * pullStrength),
            Colors.white.withValues(alpha: 0.06 * pullStrength),
            Colors.transparent,
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(rect);
      canvas.drawRRect(outerClip, sheenPaint);
    }

    // Soft inner specular bevel sheen right inside the rim
    if (innerGlowAlpha > 0) {
      final glowColors = [
        Colors.white.withValues(alpha: innerGlowAlpha * 0.40),
        Colors.white.withValues(alpha: innerGlowAlpha),
        Colors.white.withValues(alpha: innerGlowAlpha * 0.35),
        Colors.white.withValues(alpha: 0.0),
        Colors.white.withValues(alpha: innerGlowAlpha * 0.40),
        Colors.white.withValues(alpha: innerGlowAlpha * 1.1),
        Colors.white.withValues(alpha: innerGlowAlpha * 0.35),
        Colors.white.withValues(alpha: 0.0),
        Colors.white.withValues(alpha: innerGlowAlpha * 0.40),
      ];
      final glowRect = rect.deflate(1.1);
      final glowRRect = RRect.fromRectAndRadius(
        glowRect,
        Radius.circular((radius - 1.1).clamp(0.0, radius)),
      );
      final glowPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4)
        ..shader = SweepGradient(
          colors: glowColors,
          stops: stops,
        ).createShader(rect);
      canvas.drawRRect(glowRRect, glowPaint);
    }

    // Crisp outer specular glass rim
    final inset = strokeWidth / 2;
    final rimRRect = RRect.fromRectAndRadius(
      rect.deflate(inset),
      Radius.circular((radius - inset).clamp(0.0, radius)),
    );
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = SweepGradient(
        colors: sweepColors,
        stops: stops,
      ).createShader(rect);
    canvas.drawRRect(rimRRect, rimPaint);

    // Extra specular rim flare near the touch point
    if (pullStrength > 0.05) {
      final alignX = math.cos(pullAngle);
      final alignY = math.sin(pullAngle);
      final pullRimPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth * 1.35
        ..shader = RadialGradient(
          center: Alignment(alignX, alignY),
          radius: 0.95,
          colors: [
            Colors.white.withValues(alpha: 0.45 * pullStrength),
            Colors.white.withValues(alpha: 0.10 * pullStrength),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect);
      canvas.drawRRect(rimRRect, pullRimPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(GlassRimPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.peakTopLeftAlpha != peakTopLeftAlpha ||
      oldDelegate.peakBottomRightAlpha != peakBottomRightAlpha ||
      oldDelegate.troughAlpha != troughAlpha ||
      oldDelegate.innerGlowAlpha != innerGlowAlpha ||
      oldDelegate.pullAngle != pullAngle ||
      oldDelegate.pullStrength != pullStrength;
}
