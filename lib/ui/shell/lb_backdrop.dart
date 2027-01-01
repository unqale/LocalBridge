import '../../theme/studio.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../foundation/lb_glyphs.dart';
import '../foundation/lb_tokens.dart';

// Keep shell chrome clear only when the shared window backdrop is present.
class _WindowWash extends InheritedWidget {
  const _WindowWash({required this.enabled, required super.child});
  final bool enabled;
  @override
  bool updateShouldNotify(_WindowWash oldWidget) => enabled != oldWidget.enabled;
}

bool hasWindowWash(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<_WindowWash>()?.enabled ?? false;

class LbAuroraBackdrop extends StatelessWidget {
  final Widget child;
  final Studio? studio;
  final bool showAurora;

  const LbAuroraBackdrop({
    super.key,
    required this.child,
    this.studio,
    this.showAurora = true,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return ColoredBox(
      color: t.canvas,
      child: Stack(fit: StackFit.expand, children: [
        if (studio != null) StudioBackground(theme: studio!, animate: showAurora),
        _WindowWash(enabled: studio != null, child: RepaintBoundary(child: child)),
      ]),
    );
  }
}

/// Backward-compatible wrapper alias so existing imports of [LbSurveyBackdrop]
/// render the new Glass Shield [LbAuroraBackdrop].
class LbSurveyBackdrop extends StatelessWidget {
  final Widget child;
  final bool showGroundLine;

  const LbSurveyBackdrop({
    super.key,
    required this.child,
    this.showGroundLine = false,
  });

  @override
  Widget build(BuildContext context) => LbAuroraBackdrop(child: child);
}

// ---------------------------------------------------------------------------
// Page Transition (crisp subtle glide, zero light-line sweep)
// ---------------------------------------------------------------------------

class LbPageTransition extends StatefulWidget {
  final int tabIndex;
  final int previousTabIndex;
  final Widget child;

  const LbPageTransition({
    super.key,
    required this.tabIndex,
    required this.previousTabIndex,
    required this.child,
  });

  @override
  State<LbPageTransition> createState() => _LbPageTransitionState();
}

class _LbPageTransitionState extends State<LbPageTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: 1.0,
    );
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
    );
  }

  @override
  void didUpdateWidget(LbPageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabIndex != widget.tabIndex) {
      final t = LbTokens.of(context);
      if (t.disableEffects) {
        _ctrl.value = 1.0;
      } else {
        _ctrl.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    // Keep tree shape invariant across Lite Mode toggles so child state never unmounts.
    final anim = t.disableEffects ? kAlwaysCompleteAnimation : _curved;

    return FadeTransition(
      opacity: Tween<double>(begin: 0.15, end: 1.0).animate(anim),
      child: AnimatedBuilder(
        animation: anim,
        builder: (_, child) {
          final dy = (1.0 - anim.value) * 6.0;
          return Transform.translate(
            offset: Offset(0, dy),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// Staggered entry block (§10): glides up to 6 key blocks 12px staggered 24ms apart.
class LbStaggerBlock extends StatefulWidget {
  final int index; // 0..5
  final Widget child;

  const LbStaggerBlock({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  State<LbStaggerBlock> createState() => _LbStaggerBlockState();
}

class _LbStaggerBlockState extends State<LbStaggerBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    final clamped = widget.index.clamp(0, 5);
    final totalMs = 220 + clamped * 24;
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    final startFrac = (clamped * 24.0) / totalMs;
    _anim = CurvedAnimation(
      parent: _ctrl,
      curve: Interval(startFrac, 1.0, curve: LbMotion.ease),
    );
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final anim = t.disableEffects ? kAlwaysCompleteAnimation : _anim;
    return FadeTransition(
      opacity: Tween<double>(begin: 0.0, end: 1.0).animate(anim),
      child: AnimatedBuilder(
        animation: anim,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, (1.0 - anim.value) * 12.0),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Theme Wave Overlay (§16): 320ms Radial ClipPath Wave From Theme Button
// ---------------------------------------------------------------------------

/// Lightweight radial theme wave triggered when switching themes (§16).
/// Uses a single [ClipPath] + soft tinted frontier ring — ZERO screenshot capture,
/// ZERO extra GPU texture RAM.
class LbThemeWaveOverlay extends StatefulWidget {
  final int triggerId;
  final Offset origin;
  final Color waveColor;
  final Color accentColor;

  const LbThemeWaveOverlay({
    super.key,
    required this.triggerId,
    required this.origin,
    required this.waveColor,
    required this.accentColor,
  });

  @override
  State<LbThemeWaveOverlay> createState() => _LbThemeWaveOverlayState();
}

class _LbThemeWaveOverlayState extends State<LbThemeWaveOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: LbMotion.themeSwitch,
  );
  int _lastTrigger = 0;

  @override
  void initState() {
    super.initState();
    _lastTrigger = widget.triggerId;
  }

  @override
  void didUpdateWidget(covariant LbThemeWaveOverlay old) {
    super.didUpdateWidget(old);
    if (widget.triggerId != _lastTrigger && widget.triggerId > 0) {
      _lastTrigger = widget.triggerId;
      final t = LbTokens.of(context);
      if (!t.disableEffects) {
        _ctrl.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ctrl.isDismissed || _ctrl.isCompleted) {
      return AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) => _buildWave(),
      );
    }
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => _buildWave(),
    );
  }

  Widget _buildWave() {
    final v = _ctrl.value;
    if (v <= 0.001 || v >= 0.999) return const SizedBox.shrink();
    final eased = LbMotion.ease.transform(v);
    final fade = (1.0 - v).clamp(0.0, 1.0);
    return IgnorePointer(
      child: ClipPath(
        clipper: _RadialWaveClipper(origin: widget.origin, progress: eased),
        child: CustomPaint(
          size: Size.infinite,
          painter: _RadialWavePainter(
            origin: widget.origin,
            progress: eased,
            fade: fade,
            waveColor: widget.waveColor,
            accentColor: widget.accentColor,
          ),
        ),
      ),
    );
  }
}

class _RadialWaveClipper extends CustomClipper<Path> {
  final Offset origin;
  final double progress;
  const _RadialWaveClipper({required this.origin, required this.progress});

  @override
  Path getClip(Size size) {
    final maxR = math.sqrt(size.width * size.width + size.height * size.height) * 1.15;
    final center = origin == Offset.zero
        ? Offset(size.width - 140, 20)
        : origin;
    return Path()
      ..addOval(Rect.fromCircle(center: center, radius: maxR * progress));
  }

  @override
  bool shouldReclip(covariant _RadialWaveClipper old) =>
      old.progress != progress || old.origin != origin;
}

class _RadialWavePainter extends CustomPainter {
  final Offset origin;
  final double progress;
  final double fade;
  final Color waveColor;
  final Color accentColor;

  const _RadialWavePainter({
    required this.origin,
    required this.progress,
    required this.fade,
    required this.waveColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final maxR = math.sqrt(size.width * size.width + size.height * size.height) * 1.15;
    final r = maxR * progress;
    final center = origin == Offset.zero
        ? Offset(size.width - 140, 20)
        : origin;
    // Soft translucent tint wash inside the expanding wave
    canvas.drawCircle(
      center,
      r,
      Paint()..color = waveColor.withValues(alpha: 0.14 * fade),
    );
    // Crisp accent frontier ring
    if (r > 4) {
      canvas.drawCircle(
        center,
        math.max(1.0, r - 2.0),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = accentColor.withValues(alpha: 0.55 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadialWavePainter old) =>
      old.progress != progress ||
      old.fade != fade ||
      old.waveColor != waveColor ||
      old.accentColor != accentColor;
}

// ---------------------------------------------------------------------------
// §8 Mandatory Real-Logo Startup Screen (Glass Shield)
//
// Timeline (full = 2000ms, short = 1200ms, lite/reduce = 600ms static):
// - 0..200ms:   Aurora backdrop fades in
// - 150..650ms: Real logo.png squircle scales 0.82 -> 1.0 (spring) + breathing
//               accent halo (r ≈ 180)
// - 500..900ms: 28° diagonal light sheen sweeps across squircle (420ms, ClipPath)
// - Continuous: 2px squircle progress ring around logo driven by real initProgress
// - Wordmark:   "LocalBridge" (Unbounded) letter-spacing compresses 0.3em -> 0.02em
// - Status:     Mono rolling status line fed by real service startup stages
// - Exit 320ms: Logo smoothly flies to title bar top-left anchor (22px) while
//               backdrop dissolves into Home!
// ---------------------------------------------------------------------------

class LbStartupHero extends StatelessWidget {
  /// Normalized overall entrance timeline `0.0..1.0`.
  final double value;

  /// Real initialization stage progress `0.0..1.0` driving the 2px squircle ring.
  final double initProgress;

  /// Closing fly-to-titlebar exit progress `0.0..1.0` (0 during entrance, 0->1 on close).
  final double exitProgress;

  /// Real status text (e.g. "Starting bridge", "Binding :53317", "Scanning network", "Ready").
  final String subtitle;

  /// Static simplified presentation for Lite Mode / reduceMotion.
  final bool simplified;

  const LbStartupHero({
    super.key,
    required this.value,
    required this.subtitle,
    this.initProgress = 1.0,
    this.exitProgress = 0.0,
    this.simplified = false,
  });

  double _seg(double start, double end) =>
      ((value - start) / (end - start)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final staticMode = simplified || t.disableEffects;

    if (staticMode) {
      final alpha = (1.0 - exitProgress).clamp(0.0, 1.0);
      return ColoredBox(
        color: t.canvas.withValues(alpha: alpha),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LbAppLogo(size: 88),
              const SizedBox(height: 20),
              Text(
                'LocalBridge',
                style: t.displayL.copyWith(
                  fontSize: 24,
                  letterSpacing: 0.4,
                  color: t.ink.withValues(alpha: alpha),
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: t.monoS.copyWith(
                  color: t.inkMuted.withValues(alpha: alpha),
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 150..650ms (~0.08..0.38): Logo 0.82 -> 1.0 spring-like overshoot <= 3%
    final logoRaw = _seg(0.08, 0.38);
    final logoSpring = logoRaw <= 0.0
        ? 0.0
        : (logoRaw >= 1.0
            ? 1.0
            : (1.0 - math.pow(2.0, -9.0 * logoRaw) * math.cos(logoRaw * math.pi * 1.45))
                .clamp(0.0, 1.035));
    final logoScale = 0.82 + 0.18 * logoSpring;
    final logoAlpha = Curves.easeOut.transform(_seg(0.08, 0.24));
    final wordT = LbMotion.ease.transform(_seg(0.22, 0.56));
    final statusAlpha = Curves.easeOut.transform(_seg(0.28, 0.48));

    // Exit transition (320ms): fly logo toward title bar top-left (22, 20), fade veil
    final exitEase = LbMotion.ease.transform(exitProgress.clamp(0.0, 1.0));
    final veilAlpha = (1.0 - exitEase).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        const logoSize = 96.0;
        const ringPad = 10.0;
        const ringBox = logoSize + ringPad * 2;

        // Center position -> Title bar logo anchor (22px square at left=14, top=9)
        final startCenter = Offset(w * 0.5, h * 0.5 - 32);
        const endCenter = Offset(25.0, 20.0);
        final curCenter = Offset.lerp(startCenter, endCenter, exitEase)!;
        final curScale = ui.lerpDouble(logoScale, 22.0 / logoSize, exitEase)!;

        return Stack(
          fit: StackFit.expand,
          children: [
            // Solid matte canvas veil (zero aurora halo)
            Positioned.fill(
              child: ColoredBox(
                color: t.canvas.withValues(alpha: veilAlpha),
              ),
            ),

            // Wordmark + Rolling real status line (fades out cleanly on exit)
            Positioned(
              left: 24,
              right: 24,
              top: startCenter.dy + ringBox * 0.5 + 22,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'LocalBridge',
                    textAlign: TextAlign.center,
                    style: t.displayL.copyWith(
                      fontSize: 22,
                      letterSpacing: -0.35,
                      color: t.ink.withValues(
                        alpha: (wordT * veilAlpha).clamp(0.0, 1.0),
                      ),
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 22,
                    child: ClipRect(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: LbMotion.ease,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) {
                          final slide = Tween<Offset>(
                            begin: const Offset(0, 0.65),
                            end: Offset.zero,
                          ).animate(anim);
                          return FadeTransition(
                            opacity: anim,
                            child: SlideTransition(position: slide, child: child),
                          );
                        },
                        child: Text(
                          subtitle,
                          key: ValueKey<String>(subtitle),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.monoS.copyWith(
                            color: t.inkMuted.withValues(
                              alpha: (statusAlpha * veilAlpha).clamp(0.0, 1.0),
                            ),
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Logo + 2px Squircle Progress Ring + 28° Sheen (flies to title bar on exit)
            Positioned(
              left: curCenter.dx - ringBox * 0.5,
              top: curCenter.dy - ringBox * 0.5,
              width: ringBox,
              height: ringBox,
              child: Transform.scale(
                scale: curScale,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // 2px squircle progress ring around logo driven by real initProgress
                    if (veilAlpha > 0.02)
                      SizedBox(
                        width: ringBox,
                        height: ringBox,
                        child: CustomPaint(
                          painter: _SquircleRingPainter(
                            progress: initProgress.clamp(0.0, 1.0),
                            trackColor: t.rim.withValues(alpha: 0.35 * logoAlpha * veilAlpha),
                            accentColor: t.accent.withValues(alpha: logoAlpha * veilAlpha),
                            radius: LbRadius.tile(ringBox),
                          ),
                        ),
                      ),
                    // Real assets/brand/logo.png (clean matte, zero diagonal sheen)
                    SizedBox(
                      width: logoSize,
                      height: logoSize,
                      child: LbAppLogo(size: logoSize),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SquircleRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color accentColor;
  final double radius;

  const _SquircleRingPainter({
    required this.progress,
    required this.trackColor,
    required this.accentColor,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(1.5, 1.5, size.width - 3.0, size.height - 3.0);
    final path = lbSquirclePath(rect, radius);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = trackColor,
    );
    if (progress <= 0.005) return;
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final m = metrics.first;
    final sub = m.extractPath(0.0, m.length * progress.clamp(0.0, 1.0));
    canvas.drawPath(
      sub,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = accentColor,
    );
  }

  @override
  bool shouldRepaint(covariant _SquircleRingPainter old) =>
      old.progress != progress ||
      old.trackColor != trackColor ||
      old.accentColor != accentColor;
}
