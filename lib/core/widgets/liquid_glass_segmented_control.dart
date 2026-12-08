import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'jelly_glass_button.dart';

/// Item descriptor for [LiquidGlassSegmentedControl].
class LiquidSegmentItem {
  final String label;
  final int count;
  final Color? accentColor;

  const LiquidSegmentItem({
    required this.label,
    required this.count,
    this.accentColor,
  });
}

/// iOS 27 Liquid Glass Sliding Segmented Control synced with a [TabController].
///
/// Features a frosted stadium capsule track with opposing-diagonal
/// `GlassRimPainter` specular reflections, a sliding liquid glass lens that
/// follows both [TabBarView] swipes and direct horizontal scrubbing with
/// velocity-injected spring glide, and a 1:1 optical aperture revealing bold
/// labels and tinted count badges inside the active lens.
class LiquidGlassSegmentedControl extends StatefulWidget {
  final TabController controller;
  final List<LiquidSegmentItem> items;
  final bool isDark;
  final double height;

  const LiquidGlassSegmentedControl({
    super.key,
    required this.controller,
    required this.items,
    required this.isDark,
    this.height = 44.0,
  });

  @override
  State<LiquidGlassSegmentedControl> createState() =>
      _LiquidGlassSegmentedControlState();
}

class _LiquidGlassSegmentedControlState
    extends State<LiquidGlassSegmentedControl> with TickerProviderStateMixin {
  AnimationController? _posCtrlField;
  AnimationController? _touchCtrlField;

  AnimationController get _posCtrl => _posCtrlField ??=
      AnimationController.unbounded(
        vsync: this,
        value: widget.controller.index.toDouble(),
      )..addListener(() {
          if (mounted) setState(() {});
        });

  AnimationController get _touchCtrl => _touchCtrlField ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 120),
        reverseDuration: const Duration(milliseconds: 180),
      )..addListener(() {
          if (mounted) setState(() {});
        });

  bool _isTouching = false;
  bool _isDragging = false;
  double _dragStartDx = 0.0;
  double _dragStartPos = 0.0;
  double _dragVelocityPx = 0.0;
  int _lastTickedIndex = 0;
  double _lastAnimPos = 0.0;
  double _animVel = 0.0;

  Animation<double>? _tabAnim;

  static const _glideSpring = SpringDescription(
    mass: 1.0,
    stiffness: 380.0,
    damping: 33.5,
  );

  @override
  void initState() {
    super.initState();
    _posCtrl;
    _touchCtrl;
    _attachTabAnimation();
    _lastTickedIndex = widget.controller.index;
    _lastAnimPos = widget.controller.index.toDouble();
  }

  @override
  void didUpdateWidget(covariant LiquidGlassSegmentedControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detachTabAnimation();
      _attachTabAnimation();
    }
  }

  void _attachTabAnimation() {
    _tabAnim = widget.controller.animation;
    _tabAnim?.addListener(_onTabAnimTick);
  }

  void _detachTabAnimation() {
    _tabAnim?.removeListener(_onTabAnimTick);
    _tabAnim = null;
  }

  void _onTabAnimTick() {
    if (!mounted) return;
    final val = _tabAnim?.value ?? widget.controller.index.toDouble();
    _animVel = (val - _lastAnimPos) * 60.0;
    _lastAnimPos = val;
    if (!_isDragging && !_posCtrl.isAnimating) {
      _posCtrl.value = val;
    }
  }

  @override
  void dispose() {
    _detachTabAnimation();
    _touchCtrlField?.dispose();
    _posCtrlField?.dispose();
    super.dispose();
  }

  void _glideTo(int target, {double initialSlotVelocity = 0.0}) {
    _posCtrl.animateWith(
      SpringSimulation(
        _glideSpring,
        _posCtrl.value,
        target.toDouble(),
        initialSlotVelocity,
        tolerance: const Tolerance(distance: 0.006, velocity: 0.03),
      ),
    );
  }

  void _onTapDown(TapDownDetails _) {
    _isTouching = true;
    _touchCtrl.forward();
  }

  void _onTapUp(TapUpDetails details, double trackWidth) {
    final count = widget.items.length;
    if (count == 0) return;
    final tapped =
        (details.localPosition.dx / (trackWidth / count)).floor().clamp(0, count - 1);
    _isTouching = false;
    _touchCtrl.reverse();
    HapticFeedback.selectionClick();
    _glideTo(tapped, initialSlotVelocity: _posCtrl.velocity);
    widget.controller.animateTo(
      tapped,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _onTapCancel() {
    _isTouching = false;
    _touchCtrl.reverse();
  }

  void _onDragStart(DragStartDetails details, double trackWidth) {
    _posCtrl.stop();
    _isDragging = true;
    _isTouching = true;
    _dragStartDx = details.localPosition.dx;
    _dragStartPos = _posCtrl.value;
    _dragVelocityPx = 0.0;
    _lastTickedIndex = _dragStartPos.round().clamp(0, widget.items.length - 1);
    HapticFeedback.selectionClick();
    _touchCtrl.forward();
  }

  void _onDragUpdate(DragUpdateDetails details, double trackWidth) {
    final count = widget.items.length;
    if (count <= 1) return;
    final slotWidth = trackWidth / count;
    final deltaX = details.localPosition.dx - _dragStartDx;
    double nextPos = _dragStartPos + (deltaX / slotWidth);

    if (nextPos < 0.0) {
      nextPos *= 0.25;
    } else if (nextPos > count - 1.0) {
      nextPos = (count - 1.0) + (nextPos - (count - 1.0)) * 0.25;
    }

    setState(() {
      _dragVelocityPx = details.primaryDelta ?? 0.0;
      _posCtrl.value = nextPos;
      final nearest = nextPos.round().clamp(0, count - 1);
      if (nearest != _lastTickedIndex && (nextPos - nearest).abs() < 0.28) {
        _lastTickedIndex = nearest;
        HapticFeedback.selectionClick();
      }
    });
  }

  void _onDragEnd(DragEndDetails details, double trackWidth) {
    final count = widget.items.length;
    if (count == 0) return;
    final slotWidth = trackWidth / count;
    final pxPerSec = details.primaryVelocity ?? 0.0;
    final slotVel = (pxPerSec / slotWidth).clamp(-12.0, 12.0);
    final projected = _posCtrl.value + (slotVel * 0.08);
    final target = projected.round().clamp(0, count - 1);

    _isDragging = false;
    _isTouching = false;
    _touchCtrl.reverse();

    if (target != widget.controller.index) {
      HapticFeedback.selectionClick();
    }
    _glideTo(target, initialSlotVelocity: slotVel);
    widget.controller.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _onDragCancel() {
    _isDragging = false;
    _isTouching = false;
    _touchCtrl.reverse();
    _glideTo(widget.controller.index);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.items.length;
    if (count == 0) return const SizedBox.shrink();

    final isDark = widget.isDark;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final trackHeight = widget.height;
    final trackRadius = trackHeight / 2.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final trackWidth = constraints.maxWidth;
        final slotWidth = trackWidth / count;

        final clampedPos = _posCtrl.value.clamp(-0.18, count - 0.82);

        final touchT = reduceMotion
            ? 0.0
            : (_isTouching || _isDragging
                ? Curves.easeOutCubic.transform(_touchCtrl.value)
                : Curves.easeInCubic.transform(_touchCtrl.value));

        // Motion stretch while sliding or swiping TabBarView
        double activeVel = 0.0;
        double motionSign = 1.0;
        if (_isDragging) {
          activeVel = _dragVelocityPx.abs() * 0.45;
          motionSign = _dragVelocityPx >= 0 ? 1.0 : -1.0;
        } else if (_posCtrl.isAnimating) {
          activeVel = _posCtrl.velocity.abs() * 1.4;
          motionSign = _posCtrl.velocity >= 0 ? 1.0 : -1.0;
        } else {
          activeVel = _animVel.abs() * 1.15;
          motionSign = _animVel >= 0 ? 1.0 : -1.0;
        }
        final stretchX = reduceMotion ? 0.0 : activeVel.clamp(0.0, 12.0);

        const restingInsetY = 3.5;
        const activeInsetY = 2.0;
        final insetY = restingInsetY - (restingInsetY - activeInsetY) * touchT;
        final baseLensHeight = trackHeight - (insetY * 2.0);
        final lensHeight =
            (baseLensHeight - stretchX * 0.08).clamp(32.0, trackHeight);
        final lensRadius = lensHeight / 2.0;

        final insetX = 3.5 - (1.5 * touchT);
        final lensWidth = (slotWidth - insetX * 2.0) + stretchX;
        final lensCenterX = (clampedPos + 0.5) * slotWidth;
        final lensLeft = lensCenterX - (lensWidth / 2.0);
        final lensTop = (trackHeight - lensHeight) / 2.0;

        final glintStrength =
            ((stretchX / 12.0).clamp(0.0, 1.0) * 0.55) + (touchT * 0.30);
        final glintAngle = motionSign >= 0 ? -0.35 : math.pi + 0.35;

        return SizedBox(
          width: trackWidth,
          height: trackHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // ─── 1. Outer Translucent Liquid Glass Track ──────────────────
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(trackRadius),
                    boxShadow: [
                      BoxShadow(
                        color:
                            Colors.black.withValues(alpha: isDark ? 0.24 : 0.05),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(trackRadius),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                      child: CustomPaint(
                        foregroundPainter: GlassRimPainter(
                          radius: trackRadius,
                          strokeWidth: 1.0,
                          peakTopLeftAlpha: isDark ? 0.42 : 0.86,
                          peakBottomRightAlpha: isDark ? 0.34 : 0.70,
                          troughAlpha: isDark ? 0.05 : 0.14,
                          innerGlowAlpha: isDark ? 0.12 : 0.20,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(trackRadius),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isDark
                                  ? [
                                      const Color(0x28242428),
                                      const Color(0x221C1C1E),
                                      const Color(0x2A141416),
                                    ]
                                  : [
                                      Colors.white.withValues(alpha: 0.40),
                                      const Color(0xFFE5E5EA)
                                          .withValues(alpha: 0.28),
                                      const Color(0xFFE5E5EA)
                                          .withValues(alpha: 0.22),
                                    ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // ─── 2. Inactive Base Row ─────────────────────────────────────
              Positioned.fill(
                child: Row(
                  children: widget.items.map((item) {
                    return Expanded(
                      child: _SegmentItemContent(
                        item: item,
                        isDark: isDark,
                        isActive: false,
                        brightBoost: 0.0,
                      ),
                    );
                  }).toList(),
                ),
              ),

              // ─── 3. Sliding Liquid Glass Pill Lens (1:1 Optical Aperture) ─
              Positioned(
                left: lensLeft,
                top: lensTop,
                width: lensWidth,
                height: lensHeight,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(lensRadius),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark
                              ? (0.28 + touchT * 0.14)
                              : (0.08 + touchT * 0.06),
                        ),
                        blurRadius: 8 + touchT * 6,
                        offset: Offset(0, 2 + touchT * 2),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(lensRadius),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // Frosted-to-clear refractive pill body
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(lensRadius),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: isDark
                                    ? [
                                        Colors.white.withValues(
                                          alpha: (0.18 - touchT * 0.04)
                                              .clamp(0.0, 1.0),
                                        ),
                                        Colors.white.withValues(
                                          alpha: (0.10 - touchT * 0.03)
                                              .clamp(0.0, 1.0),
                                        ),
                                        Colors.white.withValues(alpha: 0.04),
                                      ]
                                    : [
                                        Colors.white.withValues(
                                          alpha: (0.84 - touchT * 0.18)
                                              .clamp(0.0, 1.0),
                                        ),
                                        Colors.white.withValues(
                                          alpha: (0.64 - touchT * 0.22)
                                              .clamp(0.0, 1.0),
                                        ),
                                        Colors.white.withValues(alpha: 0.42),
                                      ],
                                stops: const [0.0, 0.52, 1.0],
                              ),
                            ),
                          ),

                          // Active 1:1 optical aperture content
                          Positioned(
                            left: -lensLeft,
                            top: -lensTop,
                            width: trackWidth,
                            height: trackHeight,
                            child: Row(
                              children: widget.items.map((item) {
                                final magnification = 1.0 + (touchT * 0.035);
                                return Expanded(
                                  child: Transform.scale(
                                    scale: magnification,
                                    child: _SegmentItemContent(
                                      item: item,
                                      isDark: isDark,
                                      isActive: true,
                                      brightBoost: touchT,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),

                          // Opposing-diagonal specular rim & inner bevel
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: GlassRimPainter(
                                  radius: lensRadius,
                                  strokeWidth: 1.05,
                                  peakTopLeftAlpha:
                                      ((isDark ? 0.64 : 0.94) + touchT * 0.16)
                                          .clamp(0.0, 1.0),
                                  peakBottomRightAlpha:
                                      ((isDark ? 0.54 : 0.82) + touchT * 0.16)
                                          .clamp(0.0, 1.0),
                                  troughAlpha: isDark ? 0.05 : 0.14,
                                  innerGlowAlpha:
                                      (isDark ? 0.20 : 0.26) + touchT * 0.08,
                                  pullAngle: glintAngle,
                                  pullStrength: glintStrength,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // ─── 4. Tap & Scrub Hit Layer ─────────────────────────────────
              Positioned.fill(
                child: Listener(
                  onPointerDown: (_) {
                    _isTouching = true;
                    _touchCtrl.forward();
                  },
                  onPointerCancel: (_) {
                    _isTouching = false;
                    _isDragging = false;
                    _touchCtrl.reverse();
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: _onTapDown,
                    onTapUp: (d) => _onTapUp(d, trackWidth),
                    onTapCancel: _onTapCancel,
                    onHorizontalDragStart: (d) => _onDragStart(d, trackWidth),
                    onHorizontalDragUpdate: (d) => _onDragUpdate(d, trackWidth),
                    onHorizontalDragEnd: (d) => _onDragEnd(d, trackWidth),
                    onHorizontalDragCancel: _onDragCancel,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SegmentItemContent extends StatelessWidget {
  final LiquidSegmentItem item;
  final bool isDark;
  final bool isActive;
  final double brightBoost;

  const _SegmentItemContent({
    required this.item,
    required this.isDark,
    required this.isActive,
    required this.brightBoost,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = isActive
        ? (isDark ? Colors.white : const Color(0xFF111111))
        : (isDark ? const Color(0xFF98989F) : const Color(0xFF8E8E93));

    final accent = item.accentColor ?? const Color(0xFF0A84FF);
    final badgeBg = isActive
        ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
        : (isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.05));
    final badgeTextColor = isActive
        ? accent
        : (isDark ? const Color(0xFF98989F) : const Color(0xFF8E8E93));

    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                color: textColor,
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(10),
              border: isActive
                  ? Border.all(
                      color: accent.withValues(alpha: isDark ? 0.35 : 0.25),
                      width: 0.7,
                    )
                  : null,
            ),
            child: Text(
              '${item.count}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: badgeTextColor,
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
