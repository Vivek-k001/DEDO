import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'jelly_glass_button.dart';

/// Navigation item definition for the Liquid Glass Navigation Bar / Segmented Control.
class LiquidNavItem {
  final IconData icon;
  final String label;

  const LiquidNavItem({required this.icon, required this.label});
}

/// iOS 27 Liquid Glass Navigation Bar
///
/// Implements the full Liquid Glass Tab Bar optics and physics:
/// - Floating frosted capsule track with opposing-diagonal `GlassRimPainter`
/// - Touch-down lens inflation & frosted-to-clear magnifying crossfade
/// - Continuous horizontal scrubbing with optical magnification & boundary ticks
/// - Velocity-injected high-damped spring glide (~0.85 damping) & projected landing
/// - Mercury horizontal elongation during motion + subtle arrival droplet jiggle
/// - Outer capsule micro-momentum recoil on edge pull and flick release
class LiquidGlassNavBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<LiquidNavItem> items;
  final bool isDark;

  const LiquidGlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
    required this.isDark,
  });

  @override
  State<LiquidGlassNavBar> createState() => _LiquidGlassNavBarState();
}

class _LiquidGlassNavBarState extends State<LiquidGlassNavBar>
    with TickerProviderStateMixin {
  AnimationController? _posCtrlField;
  AnimationController? _touchCtrlField;
  AnimationController? _jiggleCtrlField;
  AnimationController? _recoilCtrlField;

  AnimationController get _posCtrl => _posCtrlField ??=
      AnimationController.unbounded(
        vsync: this,
        value: widget.currentIndex.toDouble(),
      )..addListener(() {
          if (!mounted) return;
          if (!_arrivalJiggled &&
              !_isDragging &&
              (_flightTarget - _posCtrl.value).abs() <= 0.045) {
            _arrivalJiggled = true;
            _triggerJiggle(_pendingJiggleIntensity);
          }
          setState(() {});
        });

  AnimationController get _touchCtrl => _touchCtrlField ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 140),
        reverseDuration: const Duration(milliseconds: 170),
      )..addListener(() {
          if (mounted) setState(() {});
        });

  AnimationController get _jiggleCtrl =>
      _jiggleCtrlField ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 300),
      )..addListener(() {
          if (mounted) setState(() {});
        });

  AnimationController get _recoilCtrl => _recoilCtrlField ??=
      AnimationController.unbounded(vsync: this, value: 0.0)
        ..addListener(() {
          if (mounted) setState(() {});
        });

  bool _isDragging = false;
  bool _isTouching = false;
  bool _arrivalJiggled = true;
  double _dragStartDx = 0.0;
  double _dragStartPos = 0.0;
  double _dragVelocityPx = 0.0;
  double _edgePullOffset = 0.0;
  int _lastTickedIndex = 0;
  int _flightTarget = 0;

  // Jiggle intensity based on arrival speed
  double _jiggleIntensity = 0.06;
  double _pendingJiggleIntensity = 0.06;

  // High-damped Apple fluid spring (~0.86 damping ratio: 33.5 / (2 * sqrt(380)) ≈ 0.859)
  static const _glideSpring = SpringDescription(
    mass: 1.0,
    stiffness: 380.0,
    damping: 33.5,
  );

  // Outer capsule recoil spring
  static const _recoilSpring = SpringDescription(
    mass: 1.0,
    stiffness: 280.0,
    damping: 20.0,
  );

  @override
  void initState() {
    super.initState();
    _lastTickedIndex = widget.currentIndex;
    _flightTarget = widget.currentIndex;
    _posCtrl;
    _touchCtrl;
    _jiggleCtrl;
    _recoilCtrl;
  }

  @override
  void didUpdateWidget(covariant LiquidGlassNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex && !_isDragging) {
      if ((_flightTarget - widget.currentIndex).abs() > 0 ||
          (_posCtrl.value - widget.currentIndex).abs() > 0.02) {
        _glideTo(widget.currentIndex);
      }
    }
  }

  @override
  void dispose() {
    _recoilCtrlField?.dispose();
    _jiggleCtrlField?.dispose();
    _touchCtrlField?.dispose();
    _posCtrlField?.dispose();
    super.dispose();
  }

  double _getTouchElevationProgress() {
    if (_isTouching || _isDragging) {
      return Curves.easeOutCubic.transform(_touchCtrl.value);
    } else if (_posCtrl.isAnimating) {
      // Keep lens slightly buoyant while gliding into place, then dock smoothly
      final distLeft = (_flightTarget - _posCtrl.value).abs();
      final flightGlow = (distLeft.clamp(0.0, 1.0)) * 0.65;
      final touchVal = Curves.easeInCubic.transform(_touchCtrl.value);
      return math.max(touchVal, flightGlow);
    }
    return Curves.easeInCubic.transform(_touchCtrl.value);
  }

  void _triggerJiggle(double intensity) {
    _jiggleIntensity = intensity.clamp(0.04, 0.11);
    _jiggleCtrl.forward(from: 0.0);
  }

  void _glideTo(int target, {double initialSlotVelocity = 0.0}) {
    _flightTarget = target;
    _lastTickedIndex = target;
    _touchCtrl.reverse();

    final current = _posCtrl.value;
    final dist = (target - current).abs();
    if (dist < 0.045 && initialSlotVelocity.abs() < 0.25) {
      _arrivalJiggled = true;
      _posCtrl.value = target.toDouble();
      _triggerJiggle(0.055);
      return;
    }

    _arrivalJiggled = false;
    _pendingJiggleIntensity = (0.05 + dist * 0.022).clamp(0.05, 0.095);
    _posCtrl.animateWith(
      SpringSimulation(
        _glideSpring,
        current,
        target.toDouble(),
        initialSlotVelocity,
        tolerance: const Tolerance(distance: 0.008, velocity: 0.04),
      ),
    );
  }

  void _selectTab(int index) {
    final changed = index != widget.currentIndex;
    if (changed) {
      HapticFeedback.lightImpact();
      widget.onTap(index);
    } else {
      HapticFeedback.selectionClick();
    }
    _glideTo(index, initialSlotVelocity: _posCtrl.velocity);
  }

  void _onTapDown(TapDownDetails details) {
    _jiggleCtrl.stop();
    _jiggleCtrl.value = 0.0;
    _isTouching = true;
    _touchCtrl.forward();
  }

  void _onTapUp(TapUpDetails details, double trackWidth) {
    final count = widget.items.length;
    if (count == 0) return;
    final itemWidth = trackWidth / count;
    final tapped =
        (details.localPosition.dx / itemWidth).floor().clamp(0, count - 1);

    _isTouching = false;
    _selectTab(tapped);
  }

  void _onTapCancel() {
    _isTouching = false;
    _touchCtrl.reverse();
  }

  void _onHorizontalDragStart(DragStartDetails details, double trackWidth) {
    _posCtrl.stop();
    _jiggleCtrl.stop();
    _jiggleCtrl.value = 0.0;
    _recoilCtrl.stop();
    _recoilCtrl.value = _edgePullOffset;
    _arrivalJiggled = true;
    _isDragging = true;
    _dragStartDx = details.localPosition.dx;
    _dragStartPos = _posCtrl.value;
    _dragVelocityPx = 0.0;
    HapticFeedback.selectionClick();
    _touchCtrl.forward();
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details, double trackWidth) {
    final count = widget.items.length;
    if (count <= 1) return;

    final slotWidth = trackWidth / count;
    final deltaX = details.localPosition.dx - _dragStartDx;
    double nextPos = _dragStartPos + (deltaX / slotWidth);
    double edgeOffset = 0.0;

    // Apple rubber-banding + subtle outer capsule edge tug at boundaries
    if (nextPos < 0.0) {
      edgeOffset = (nextPos * 8.0).clamp(-3.5, 0.0);
      nextPos = nextPos * 0.28;
    } else if (nextPos > count - 1.0) {
      final over = nextPos - (count - 1.0);
      edgeOffset = (over * 8.0).clamp(0.0, 3.5);
      nextPos = (count - 1.0) + over * 0.28;
    }

    setState(() {
      _dragVelocityPx = details.primaryDelta ?? 0.0;
      _posCtrl.value = nextPos;
      _edgePullOffset = edgeOffset;

      final nearest = nextPos.round().clamp(0, count - 1);
      if (nearest != _lastTickedIndex && (nextPos - nearest).abs() < 0.24) {
        _lastTickedIndex = nearest;
        HapticFeedback.selectionClick();
      }
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details, double trackWidth) {
    _isDragging = false;
    _isTouching = false;
    final count = widget.items.length;
    if (count == 0) return;

    final slotWidth = trackWidth / count;
    final pxPerSec = details.primaryVelocity ?? 0.0;
    final slotVelocity = (pxPerSec / slotWidth).clamp(-14.0, 14.0);

    // Stage 1: Projected End Position based on flick velocity
    final projectedPos = _posCtrl.value + (slotVelocity * 0.085);
    final target = projectedPos.round().clamp(0, count - 1);

    if (target != widget.currentIndex) {
      HapticFeedback.mediumImpact();
      widget.onTap(target);
    } else {
      HapticFeedback.selectionClick();
    }

    // Stage 3.3: Outer Capsule Micro-Momentum Recoil
    final startRecoil = _edgePullOffset;
    _edgePullOffset = 0.0;
    final recoilVelocity = (pxPerSec * 0.032).clamp(-36.0, 36.0);
    if (startRecoil.abs() > 0.05 || recoilVelocity.abs() > 2.0) {
      _recoilCtrl.animateWith(
        SpringSimulation(_recoilSpring, startRecoil, 0.0, recoilVelocity),
      );
    }

    // Stage 2: Velocity-injected spring glide
    _glideTo(target, initialSlotVelocity: slotVelocity);
  }

  void _onHorizontalDragCancel() {
    _isDragging = false;
    _isTouching = false;
    final startRecoil = _edgePullOffset;
    _edgePullOffset = 0.0;
    if (startRecoil.abs() > 0.05) {
      _recoilCtrl.animateWith(
        SpringSimulation(_recoilSpring, startRecoil, 0.0, 0.0),
      );
    }
    _glideTo(_lastTickedIndex);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final count = widget.items.length;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          (bottomInset > 0 ? bottomInset : 14) + 6,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final barWidth = constraints.maxWidth;
            final slotWidth = barWidth / count;

            const containerHeight = 78.0;
            const trackHeight = 62.0;
            const trackRadius = 31.0;
            const restingLensHeight = 54.0;
            const activeLensHeight = 72.0;

            final touchT = reduceMotion ? 0.0 : _getTouchElevationProgress();

            // Subtle droplet jiggle upon docking
            double jiggleScaleX = 0.0;
            double jiggleScaleY = 0.0;
            if (!reduceMotion && _jiggleCtrl.isAnimating) {
              final jt = _jiggleCtrl.value;
              final phase = jt * math.pi * 4.0;
              final decay = math.exp(-5.8 * jt);
              final wave = math.sin(phase) * decay * _jiggleIntensity;
              jiggleScaleX = wave;
              jiggleScaleY = -wave * 0.70;
            }

            final baseHeight = restingLensHeight +
                (activeLensHeight - restingLensHeight) * touchT;
            final lensHeight =
                (baseHeight * (1.0 + jiggleScaleY)).clamp(50.0, 76.0);

            final currentInsetX = 5.0 - (2.5 * touchT);
            final baseLensWidth = slotWidth - (currentInsetX * 2.0);

            // Real-time velocity-based mercury stretch during both drag and spring glide
            double stretchX = 0.0;
            double motionSign = 1.0;
            if (!reduceMotion && _isDragging) {
              stretchX = (_dragVelocityPx.abs() * 0.50).clamp(0.0, 18.0);
              if (_dragVelocityPx.abs() > 0.1) {
                motionSign = _dragVelocityPx >= 0 ? 1.0 : -1.0;
              }
            } else if (!reduceMotion && _posCtrl.isAnimating) {
              final vel = _posCtrl.velocity;
              stretchX = (vel.abs() * 2.2).clamp(0.0, 18.0);
              if (vel.abs() > 0.05) {
                motionSign = vel >= 0 ? 1.0 : -1.0;
              }
            }

            final squashY = -(stretchX * 0.08);
            final effectiveLensHeight =
                (lensHeight + squashY).clamp(50.0, 76.0);
            final effectiveLensRadius = effectiveLensHeight / 2.0;

            final lensWidth =
                (baseLensWidth + stretchX) * (1.0 + jiggleScaleX);

            final clampedPosition = _posCtrl.value.clamp(-0.25, count - 0.75);
            final lensCenterX = (clampedPosition + 0.5) * slotWidth;
            final lensLeft = lensCenterX - (lensWidth / 2.0);
            final lensTop = (containerHeight - effectiveLensHeight) / 2.0;

            const trackTop = (containerHeight - trackHeight) / 2.0;

            final glintStrength = ((stretchX / 16.0).clamp(0.0, 1.0) * 0.65) +
                (touchT * 0.25);
            final glintAngle = motionSign >= 0 ? -0.35 : math.pi + 0.35;

            final outerShiftX = reduceMotion
                ? 0.0
                : (_isDragging ? _edgePullOffset : _recoilCtrl.value)
                    .clamp(-4.0, 4.0);

            return Transform.translate(
              offset: Offset(outerShiftX, 0.0),
              child: SizedBox(
                width: barWidth,
                height: containerHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    // ─── 1. Outer Frosted Liquid Glass Track ──────────────────────
                    Positioned(
                      top: trackTop,
                      width: barWidth,
                      height: trackHeight,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(trackRadius),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? Colors.black.withValues(alpha: 0.42)
                                  : Colors.black.withValues(alpha: 0.08),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                            BoxShadow(
                              color: isDark
                                  ? Colors.black.withValues(alpha: 0.22)
                                  : Colors.black.withValues(alpha: 0.04),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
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
                                peakTopLeftAlpha: isDark ? 0.46 : 0.88,
                                peakBottomRightAlpha: isDark ? 0.36 : 0.72,
                                troughAlpha: isDark ? 0.05 : 0.14,
                                innerGlowAlpha: isDark ? 0.14 : 0.22,
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius:
                                      BorderRadius.circular(trackRadius),
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: isDark
                                        ? [
                                            const Color(0x26242428),
                                            const Color(0x201C1C1E),
                                            const Color(0x28141416),
                                          ]
                                        : [
                                            Colors.white.withValues(alpha: 0.34),
                                            const Color(0xFFE5E5EA)
                                                .withValues(alpha: 0.24),
                                            const Color(0xFFE5E5EA)
                                                .withValues(alpha: 0.18),
                                          ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // ─── 2. Inactive Content Layer (Base Track) ───────────────────
                    Positioned(
                      top: trackTop,
                      width: barWidth,
                      height: trackHeight,
                      child: Row(
                        children: List.generate(count, (index) {
                          final item = widget.items[index];
                          return Expanded(
                            child: _InactiveNavItem(
                              item: item,
                              isDark: isDark,
                            ),
                          );
                        }),
                      ),
                    ),

                    // ─── 3. Floating Liquid Glass Lens with Active Aperture ────────
                    Positioned(
                      left: lensLeft,
                      top: lensTop,
                      width: lensWidth,
                      height: effectiveLensHeight,
                      child: _LiquidGlassBubbleAperture(
                        isDark: isDark,
                        lensLeft: lensLeft,
                        lensTop: lensTop,
                        lensWidth: lensWidth,
                        lensHeight: effectiveLensHeight,
                        lensRadius: effectiveLensRadius,
                        barWidth: barWidth,
                        trackTop: trackTop,
                        trackHeight: trackHeight,
                        items: widget.items,
                        touchT: touchT,
                        glintAngle: glintAngle,
                        glintStrength: glintStrength,
                      ),
                    ),

                    // ─── 4. Gesture & Pointer Interaction Layer ────────────────────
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
                          onTapUp: (d) => _onTapUp(d, barWidth),
                          onTapCancel: _onTapCancel,
                          onHorizontalDragStart: (d) =>
                              _onHorizontalDragStart(d, barWidth),
                          onHorizontalDragUpdate: (d) =>
                              _onHorizontalDragUpdate(d, barWidth),
                          onHorizontalDragEnd: (d) =>
                              _onHorizontalDragEnd(d, barWidth),
                          onHorizontalDragCancel: _onHorizontalDragCancel,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Floating Liquid Glass Lens Aperture
class _LiquidGlassBubbleAperture extends StatelessWidget {
  final bool isDark;
  final double lensLeft;
  final double lensTop;
  final double lensWidth;
  final double lensHeight;
  final double lensRadius;
  final double barWidth;
  final double trackTop;
  final double trackHeight;
  final List<LiquidNavItem> items;
  final double touchT;
  final double glintAngle;
  final double glintStrength;

  const _LiquidGlassBubbleAperture({
    required this.isDark,
    required this.lensLeft,
    required this.lensTop,
    required this.lensWidth,
    required this.lensHeight,
    required this.lensRadius,
    required this.barWidth,
    required this.trackTop,
    required this.trackHeight,
    required this.items,
    required this.touchT,
    required this.glintAngle,
    required this.glintStrength,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(lensRadius);

    // Light, subtle elevation shadow so the transparent pill never looks dark/muddy on press
    final shadowBlur = 6.0 + (touchT * 6.0);
    final shadowOffset = Offset(0, 1.5 + (touchT * 2.0));
    final shadowAlpha =
        isDark ? (0.10 + (touchT * 0.06)) : (0.04 + (touchT * 0.04));

    final peakTL = ((isDark ? 0.68 : 0.90) + (touchT * 0.20)).clamp(0.0, 1.0);
    final peakBR = ((isDark ? 0.56 : 0.78) + (touchT * 0.20)).clamp(0.0, 1.0);
    final innerGlow = (isDark ? 0.20 : 0.26) + (touchT * 0.12);

    // Crossfade between resting frosted/tinted selection pill (touchT = 0)
    // and luminous clear magnifying refractive glass lens (touchT = 1).
    final frostedMix = (1.0 - touchT).clamp(0.0, 1.0);
    final clearMix = touchT.clamp(0.0, 1.0);
    final magnification = 1.0 + (touchT * 0.065);

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: shadowAlpha),
              blurRadius: shadowBlur,
              offset: shadowOffset,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 4.5, sigmaY: 4.5),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // ─── A1. Resting Frosted / Tinted Selection Pill ────────────────
                if (frostedMix > 0.01)
                  Opacity(
                    opacity: frostedMix,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: borderRadius,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isDark
                              ? [
                                  Color.alphaBlend(
                                    CupertinoColors.systemBlue
                                        .withValues(alpha: 0.08),
                                    Colors.white.withValues(alpha: 0.18),
                                  ),
                                  Color.alphaBlend(
                                    CupertinoColors.systemBlue
                                        .withValues(alpha: 0.05),
                                    Colors.white.withValues(alpha: 0.09),
                                  ),
                                  Colors.white.withValues(alpha: 0.03),
                                ]
                              : [
                                  Colors.white.withValues(alpha: 0.58),
                                  Color.alphaBlend(
                                    CupertinoColors.systemBlue
                                        .withValues(alpha: 0.04),
                                    Colors.white.withValues(alpha: 0.30),
                                  ),
                                  Colors.white.withValues(alpha: 0.14),
                                ],
                          stops: const [0.0, 0.52, 1.0],
                        ),
                      ),
                    ),
                  ),

                // ─── A2. Active Clear High-Refraction Magnifying Lens ──────────
                if (clearMix > 0.01)
                  Opacity(
                    opacity: clearMix,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: borderRadius,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: isDark
                              ? [
                                  Colors.white.withValues(alpha: 0.22),
                                  Colors.white.withValues(alpha: 0.10),
                                  Colors.white.withValues(alpha: 0.05),
                                ]
                              : [
                                  Colors.white.withValues(alpha: 0.64),
                                  Colors.white.withValues(alpha: 0.32),
                                  Colors.white.withValues(alpha: 0.16),
                                ],
                          stops: const [0.0, 0.48, 1.0],
                        ),
                      ),
                    ),
                  ),

                // ─── B. Active Content Layer (Revealed + Magnified in Lens!) ──
                Positioned(
                  left: -lensLeft,
                  top: trackTop - lensTop,
                  width: barWidth,
                  height: trackHeight,
                  child: Row(
                    children: List.generate(items.length, (index) {
                      final item = items[index];
                      final slotWidth = barWidth / items.length;
                      final itemCenterScreenX = (index + 0.5) * slotWidth;

                      final leftCapEdge = lensLeft;
                      final rightCapEdge = lensLeft + lensWidth;
                      final distToLeft = itemCenterScreenX - leftCapEdge;
                      final distToRight = rightCapEdge - itemCenterScreenX;

                      double compressX = 1.0;
                      double shiftX = 0.0;
                      const meniscusThreshold = 38.0;

                      if (distToLeft < meniscusThreshold && distToLeft > -20.0) {
                        final ratio =
                            (distToLeft / meniscusThreshold).clamp(0.0, 1.0);
                        compressX = 0.82 + (0.18 * ratio);
                        shiftX = 3.5 * (1.0 - ratio);
                      } else if (distToRight < meniscusThreshold &&
                          distToRight > -20.0) {
                        final ratio =
                            (distToRight / meniscusThreshold).clamp(0.0, 1.0);
                        compressX = 0.82 + (0.18 * ratio);
                        shiftX = -3.5 * (1.0 - ratio);
                      }

                      return Expanded(
                        child: Transform.translate(
                          offset: Offset(shiftX, 0.0),
                          child: Transform.scale(
                            scaleX: compressX * magnification,
                            scaleY: magnification,
                            child: _ActiveNavItem(
                              item: item,
                              isDark: isDark,
                              brightBoost: touchT,
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),

                // ─── C. Opposing-Diagonal Specular Rim + Inner Bevel + Glint ────
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: GlassRimPainter(
                        radius: lensRadius,
                        strokeWidth: 1.1,
                        peakTopLeftAlpha: peakTL,
                        peakBottomRightAlpha: peakBR,
                        troughAlpha: isDark ? 0.06 : 0.16,
                        innerGlowAlpha: innerGlow,
                        pullAngle: glintAngle,
                        pullStrength: glintStrength,
                      ),
                    ),
                  ),
                ),

                // ─── D. Top Specular Glint Line (Surface Tension) ───────────────
                Positioned(
                  top: 1.2,
                  left: lensRadius * 0.72,
                  right: lensRadius * 0.72,
                  height: 1.8,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(
                            alpha: ((isDark ? 0.70 : 0.92) + (touchT * 0.18))
                                .clamp(0.0, 1.0),
                          ),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                        stops: const [0.0, 0.5, 1.0],
                      ),
                    ),
                  ),
                ),

                // ─── E. Bottom Ambient Floor Bounce ─────────────────────────────
                Positioned(
                  bottom: 1.2,
                  left: lensRadius * 0.82,
                  right: lensRadius * 0.82,
                  height: 1.4,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(
                            alpha: ((isDark ? 0.34 : 0.62) + (touchT * 0.16))
                                .clamp(0.0, 1.0),
                          ),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                        stops: const [0.0, 0.5, 1.0],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Inactive Navigation Item (Base Layer)
class _InactiveNavItem extends StatelessWidget {
  final LiquidNavItem item;
  final bool isDark;

  const _InactiveNavItem({
    required this.item,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final color = isDark ? const Color(0xFF98989F) : const Color(0xFF8E8E93);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          item.icon,
          size: 21,
          color: color,
        ),
        const SizedBox(height: 3),
        Text(
          item.label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: color,
            letterSpacing: -0.2,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// Active Navigation Item (Inside Lens Aperture)
class _ActiveNavItem extends StatelessWidget {
  final LiquidNavItem item;
  final bool isDark;
  final double brightBoost;

  const _ActiveNavItem({
    required this.item,
    required this.isDark,
    this.brightBoost = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = Color.lerp(
      CupertinoColors.systemBlue,
      const Color(0xFF3898FF),
      brightBoost * 0.55,
    )!;

    IconData activeIcon = item.icon;
    if (item.icon.codePoint == 0xf699) {
      activeIcon = const IconData(0xf69a,
          fontFamily: 'CupertinoIcons', fontPackage: 'cupertino_icons');
    } else if (item.icon.codePoint == 0xf760) {
      activeIcon = const IconData(0xf761,
          fontFamily: 'CupertinoIcons', fontPackage: 'cupertino_icons');
    } else if (item.icon.codePoint == 0xf7a5) {
      activeIcon = const IconData(0xf7a6,
          fontFamily: 'CupertinoIcons', fontPackage: 'cupertino_icons');
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          activeIcon,
          size: 22.5,
          color: activeColor,
          shadows: [
            Shadow(
              color: activeColor.withValues(
                alpha: ((isDark ? 0.34 : 0.16) + brightBoost * 0.18)
                    .clamp(0.0, 1.0),
              ),
              blurRadius: 8 + brightBoost * 4,
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          item.label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: activeColor,
            letterSpacing: -0.2,
            shadows: [
              Shadow(
                color: activeColor.withValues(
                  alpha: ((isDark ? 0.24 : 0.10) + brightBoost * 0.14)
                      .clamp(0.0, 1.0),
                ),
                blurRadius: 6 + brightBoost * 3,
              ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
