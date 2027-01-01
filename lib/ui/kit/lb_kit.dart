import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../foundation/lb_clock.dart';
import '../foundation/lb_icons.dart';
import '../foundation/lb_tokens.dart';

export '../foundation/lb_bridge_path.dart';
export '../foundation/lb_clock.dart';
export '../foundation/lb_glyphs.dart';
export '../foundation/lb_icons.dart';
export '../foundation/lb_tokens.dart';

// ---------------------------------------------------------------------------
// Active Modal Blur Counter — ensures at most ONE BackdropFilter active (§6.2)
// ---------------------------------------------------------------------------

int _lbActiveModalBlurs = 0;
bool get lbHasActiveModalBlur => _lbActiveModalBlurs > 0;

// ---------------------------------------------------------------------------
// LbGlass (aliased as LbPlate) — RAM-Friendly Glass Shield Plate (§6.2, §10)
// ---------------------------------------------------------------------------

enum LbSurfaceTier { plate, raised, overlay }

class _LbGlassScope extends InheritedWidget {
  const _LbGlassScope({required super.child});
  @override
  bool updateShouldNotify(_LbGlassScope oldWidget) => false;
}

/// Primary LocalBridge "Glass Shield" squircle surface (§6.2).
///
/// - Translucent frosted-glass gradient over the Aurora backdrop (RAM-friendly:
///   ZERO `BackdropFilter`, ZERO `saveLayer`, ZERO `Opacity` widget).
/// - 1px diagonal gradient border (top-left white 22% -> bottom-right accent).
/// - Top 1px inner highlight + 24px soft top sheen.
/// - Pointer-following radial hover spotlight (white 8% Dark / accent 7.5% Light)
///   painted directly via `ValueNotifier<Offset?>` with ZERO widget rebuilds!
/// - Nesting an [LbGlass] inside another [LbGlass] is forbidden and enforced by assert.
class LbGlass extends StatefulWidget {
  final Widget child;
  final LbSurfaceTier tier;
  final LbCutSize cut;
  final double? radius;
  final EdgeInsetsGeometry? padding;
  final Color? accentRail;
  final Color? borderColor;
  final bool hairline;
  final bool heroSpotlight;
  final bool allowNestedOverlay;
  final bool enableHoverSpotlight;

  const LbGlass({
    super.key,
    required this.child,
    this.tier = LbSurfaceTier.plate,
    this.cut = LbCutSize.none,
    this.radius,
    this.padding,
    this.accentRail,
    this.borderColor,
    this.hairline = true,
    this.heroSpotlight = false,
    this.allowNestedOverlay = false,
    this.enableHoverSpotlight = true,
  });

  @override
  State<LbGlass> createState() => _LbGlassState();
}

/// Backward-compatible alias so existing call sites & tests referencing [LbPlate]
/// automatically render the Glass Shield [LbGlass] surface.
typedef LbPlate = LbGlass;

class _LbGlassState extends State<LbGlass> {
  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);

  @override
  void dispose() {
    _pointer.dispose();
    super.dispose();
  }

  double _resolvedRadius() {
    if (widget.radius != null) return widget.radius!;
    if (widget.tier == LbSurfaceTier.overlay) {
      return widget.cut == LbCutSize.xl ? LbRadius.xl : LbRadius.lg;
    }
    return switch (widget.cut) {
      LbCutSize.xl => LbRadius.xl,
      LbCutSize.lg => LbRadius.lg,
      LbCutSize.md => LbRadius.md,
      LbCutSize.sm => LbRadius.sm,
      LbCutSize.none =>
        widget.tier == LbSurfaceTier.raised ? LbRadius.sm : LbRadius.md,
    };
  }

  @override
  Widget build(BuildContext context) {
    assert(
      widget.allowNestedOverlay ||
          widget.tier == LbSurfaceTier.overlay ||
          context.dependOnInheritedWidgetOfExactType<_LbGlassScope>() == null,
      'Nested LbGlass/LbPlate detected: LocalBridge forbids cards inside cards. Use hairline dividers or raised rows instead.',
    );

    final t = LbTokens.of(context);
    final r = _resolvedRadius();
    final strokeW = lbHairlineWidth(context);
    final shape = lbSquircleShape(r);

    final shadows = switch (widget.tier) {
      LbSurfaceTier.overlay => t.overlayShadow,
      LbSurfaceTier.plate => t.plateShadow,
      LbSurfaceTier.raised => const <BoxShadow>[],
    };

    final Widget content = widget.padding != null
        ? Padding(padding: widget.padding!, child: widget.child)
        : widget.child;

    final surfaceTone = widget.accentRail != null
        ? Color.alphaBlend(
            widget.accentRail!.withValues(alpha: t.isLight ? 0.04 : 0.055),
            widget.tier == LbSurfaceTier.overlay
                ? t.overlay
                : (widget.tier == LbSurfaceTier.raised ? t.raised : t.plate),
          )
        : null;
    final resolvedBorder = widget.borderColor ??
        widget.accentRail?.withValues(alpha: t.isLight ? 0.34 : 0.38);

    Widget glassBody = Stack(
      fit: StackFit.passthrough,
      children: [
        // Crisp opaque matte surface + uniform 1px neutral hairline border
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _LbGlassSurfacePainter(
                tokens: t,
                tier: widget.tier,
                radius: r,
                strokeWidth: strokeW,
                hairline: widget.hairline,
                borderOverride: resolvedBorder,
                fillOverride: surfaceTone,
                heroSpotlight: null,
                pointer: null,
              ),
            ),
          ),
        ),
        content,
      ],
    );

    Widget surface = ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: glassBody,
    );

    if (shadows.isNotEmpty) {
      surface = DecoratedBox(
        decoration: ShapeDecoration(shape: shape, shadows: shadows),
        child: surface,
      );
    }

    return _LbGlassScope(child: surface);
  }
}

class _LbGlassSurfacePainter extends CustomPainter {
  final LbTokens tokens;
  final LbSurfaceTier tier;
  final double radius;
  final double strokeWidth;
  final bool hairline;
  final Color? borderOverride;
  final Color? fillOverride;
  final RadialGradient? heroSpotlight;
  final ValueNotifier<Offset?>? pointer;

  _LbGlassSurfacePainter({
    required this.tokens,
    required this.tier,
    required this.radius,
    required this.strokeWidth,
    required this.hairline,
    required this.borderOverride,
    this.fillOverride,
    required this.heroSpotlight,
    required this.pointer,
  }) : super(repaint: pointer);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (rect.isEmpty) return;

    // 1. Solid opaque matte fill (zero translucent fog, zero sheen)
    final Color fill = fillOverride ??
        switch (tier) {
          LbSurfaceTier.overlay => tokens.overlay,
          LbSurfaceTier.raised => tokens.raised,
          LbSurfaceTier.plate => tokens.plate,
        };
    canvas.drawRect(rect, Paint()..color = fill);

    // 2. Crisp uniform 1px neutral hairline border
    if (hairline) {
      final inset = strokeWidth * 0.5;
      final borderRect = Rect.fromLTWH(
        inset,
        inset,
        math.max(0.0, size.width - strokeWidth),
        math.max(0.0, size.height - strokeWidth),
      );
      final borderPath = lbSquirclePath(borderRect, radius);
      final Color edge = borderOverride ??
          (tier == LbSurfaceTier.overlay ? tokens.rim : tokens.hairline);
      canvas.drawPath(
        borderPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..color = edge,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LbGlassSurfacePainter old) =>
      old.tokens != tokens ||
      old.tier != tier ||
      old.radius != radius ||
      old.strokeWidth != strokeWidth ||
      old.hairline != hairline ||
      old.borderOverride != borderOverride ||
      old.fillOverride != fillOverride;
}

// ---------------------------------------------------------------------------
// LbInteractiveRow — Ledger/List Row with Spotlight, Left Accent Bar, +1px Shift
// & Optional Transfer Success Ripple (§10, §16)
// ---------------------------------------------------------------------------

class LbInteractiveRow extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  final Color? railColor;
  final int successRippleId;
  final EdgeInsetsGeometry padding;
  final double radius;

  const LbInteractiveRow({
    super.key,
    required this.child,
    this.onTap,
    this.selected = false,
    this.railColor,
    this.successRippleId = 0,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    this.radius = LbRadius.sm,
  });

  @override
  State<LbInteractiveRow> createState() => _LbInteractiveRowState();
}

class _LbInteractiveRowState extends State<LbInteractiveRow>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);
  bool _hovered = false;
  late final AnimationController _rippleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void didUpdateWidget(covariant LbInteractiveRow old) {
    super.didUpdateWidget(old);
    if (widget.successRippleId != old.successRippleId && widget.successRippleId > 0) {
      final t = LbTokens.of(context);
      if (!t.disableEffects) {
        _rippleCtrl.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _pointer.dispose();
    _rippleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final shape = lbSquircleShape(widget.radius);

    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onHover: (e) {
        if (!t.disableEffects) _pointer.value = e.localPosition;
      },
      onExit: (_) {
        _pointer.value = null;
        if (_hovered) setState(() => _hovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: shape),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _LbRowBgPainter(
                      tokens: t,
                      selected: widget.selected,
                      hovered: _hovered,
                      pointer: null,
                      ripple: _rippleCtrl,
                    ),
                  ),
                ),
              ),
              Padding(padding: widget.padding, child: widget.child),
            ],
          ),
        ),
      ),
    );
  }
}

class _LbRowBgPainter extends CustomPainter {
  final LbTokens tokens;
  final bool selected;
  final bool hovered;
  final ValueNotifier<Offset?>? pointer;
  final Animation<double> ripple;

  _LbRowBgPainter({
    required this.tokens,
    required this.selected,
    required this.hovered,
    required this.pointer,
    required this.ripple,
  }) : super(
          repaint: pointer != null
              ? Listenable.merge([pointer, ripple])
              : ripple,
        );

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (selected) {
      canvas.drawRect(rect, Paint()..color = tokens.accentSoft);
    } else if (hovered) {
      canvas.drawRect(rect, Paint()..color = tokens.glassHoverFill);
    }
    // Clean subtle completion tint flash
    final rv = ripple.value;
    if (rv > 0.005 && rv < 0.995) {
      final fade = (1.0 - rv).clamp(0.0, 1.0);
      canvas.drawRect(
        rect,
        Paint()..color = tokens.success.withValues(alpha: 0.10 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LbRowBgPainter old) =>
      old.tokens != tokens || old.selected != selected || old.hovered != hovered;
}

// ---------------------------------------------------------------------------
// Icon Micro-Animations (§10): Send, Rescan, QR, Power, Chat, Folder
// ---------------------------------------------------------------------------

enum LbIconMotion { auto, none, send, rescan, qr, power, chat, folder }

LbIconMotion _resolveIconMotion(IconData? icon, LbIconMotion requested) {
  if (requested != LbIconMotion.auto) return requested;
  if (icon == null) return LbIconMotion.none;
  if (icon == PhosphorIconsRegular.paperPlaneTilt ||
      icon == PhosphorIconsRegular.paperPlaneRight ||
      icon == PhosphorIconsFill.paperPlaneTilt) {
    return LbIconMotion.send;
  }
  if (icon == PhosphorIconsRegular.arrowsClockwise ||
      icon == PhosphorIconsRegular.arrowClockwise) {
    return LbIconMotion.rescan;
  }
  if (icon == PhosphorIconsRegular.qrCode || icon == PhosphorIconsFill.qrCode) {
    return LbIconMotion.qr;
  }
  if (icon == PhosphorIconsRegular.power) {
    return LbIconMotion.power;
  }
  if (icon == PhosphorIconsRegular.chatCircleText ||
      icon == PhosphorIconsFill.chatCircleText) {
    return LbIconMotion.chat;
  }
  if (icon == PhosphorIconsRegular.folderOpen ||
      icon == PhosphorIconsRegular.folderSimple ||
      icon == PhosphorIconsRegular.filePlus) {
    return LbIconMotion.folder;
  }
  return LbIconMotion.none;
}

class _LbMicroAnimatedIcon extends StatefulWidget {
  final IconData icon;
  final double size;
  final Color color;
  final bool hovered;
  final bool pressed;
  final bool active;
  final bool spinning;
  final LbIconMotion motion;

  const _LbMicroAnimatedIcon({
    required this.icon,
    required this.size,
    required this.color,
    required this.hovered,
    required this.pressed,
    this.active = false,
    this.spinning = false,
    this.motion = LbIconMotion.auto,
  });

  @override
  State<_LbMicroAnimatedIcon> createState() => _LbMicroAnimatedIconState();
}

class _LbMicroAnimatedIconState extends State<_LbMicroAnimatedIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hoverCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void didUpdateWidget(covariant _LbMicroAnimatedIcon old) {
    super.didUpdateWidget(old);
    final t = LbTokens.of(context);
    if (widget.hovered && !old.hovered && !t.disableEffects) {
      _hoverCtrl.forward(from: 0.0);
    } else if (!widget.hovered && old.hovered && !t.disableEffects) {
      _hoverCtrl.reverse();
    }
  }

  @override
  void dispose() {
    _hoverCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final kind = _resolveIconMotion(widget.icon, widget.motion);
    final baseIcon = Icon(widget.icon, size: widget.size, color: widget.color);

    if (t.disableEffects || kind == LbIconMotion.none) {
      return baseIcon;
    }

    switch (kind) {
      case LbIconMotion.send:
        // Paper plane shifts (+3, -3)px NE on hover; launches (+7, -7)px on press (§10)
        final dx = widget.pressed ? 6.0 : (widget.hovered ? 3.0 : 0.0);
        final dy = widget.pressed ? -6.0 : (widget.hovered ? -3.0 : 0.0);
        return AnimatedContainer(
          duration: LbMotion.quick,
          curve: LbMotion.ease,
          transform: Matrix4.translationValues(dx, dy, 0),
          child: baseIcon,
        );

      case LbIconMotion.rescan:
        // Spins 180° on hover; continuous smooth spin while scanning (§10)
        if (widget.spinning) {
          return AnimatedBuilder(
            animation: LbClock.instance.active,
            builder: (_, child) => Transform.rotate(
              angle: (LbClock.instance.seconds * math.pi * 2.0) % (math.pi * 2.0),
              child: child,
            ),
            child: baseIcon,
          );
        }
        return AnimatedRotation(
          turns: widget.hovered ? 0.5 : 0.0,
          duration: const Duration(milliseconds: 240),
          curve: LbMotion.ease,
          child: baseIcon,
        );

      case LbIconMotion.qr:
        // Sweeping scan line passes top-to-bottom across QR glyph on hover (§10)
        return SizedBox(
          width: widget.size + 2,
          height: widget.size + 2,
          child: Stack(
            alignment: Alignment.center,
            children: [
              baseIcon,
              AnimatedBuilder(
                animation: _hoverCtrl,
                builder: (_, __) {
                  final v = _hoverCtrl.value;
                  if (v <= 0.02 || v >= 0.98) return const SizedBox.shrink();
                  final y = (widget.size) * v;
                  return Positioned(
                    left: 0,
                    right: 0,
                    top: y,
                    height: 1.6,
                    child: ColoredBox(color: widget.color.withValues(alpha: 0.85)),
                  );
                },
              ),
            ],
          ),
        );

      case LbIconMotion.power:
        // Expanding accent ring fills when power is active (§10)
        return SizedBox(
          width: widget.size + 6,
          height: widget.size + 6,
          child: Stack(
            alignment: Alignment.center,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: widget.active ? 1.0 : 0.0),
                duration: LbMotion.base,
                curve: LbMotion.ease,
                builder: (_, v, __) => v <= 0.02
                    ? const SizedBox.shrink()
                    : CustomPaint(
                        size: Size(widget.size + 6, widget.size + 6),
                        painter: _PowerRingPainter(
                          progress: v,
                          color: widget.color.withValues(alpha: 0.55),
                        ),
                      ),
              ),
              baseIcon,
            ],
          ),
        );

      case LbIconMotion.chat:
        // Chat bubble lifts gently on hover (§10)
        return AnimatedContainer(
          duration: LbMotion.quick,
          curve: LbMotion.ease,
          transform: Matrix4.translationValues(0, widget.hovered ? -2.2 : 0, 0),
          child: baseIcon,
        );

      case LbIconMotion.folder:
        // Folder lid opens via subtle tilt/lift on hover (§10)
        return AnimatedContainer(
          duration: LbMotion.quick,
          curve: LbMotion.ease,
          transformAlignment: Alignment.bottomLeft,
          transform: Matrix4.identity()
            ..translateByDouble(0.0, widget.hovered ? -1.5 : 0.0, 0.0, 1.0)
            ..rotateZ(widget.hovered ? -0.09 : 0.0),
          child: baseIcon,
        );

      case LbIconMotion.auto:
      case LbIconMotion.none:
        return baseIcon;
    }
  }
}

class _PowerRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  const _PowerRingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(1, 1, size.width - 2, size.height - 2);
    canvas.drawArc(
      rect,
      -math.pi * 0.5,
      math.pi * 2.0 * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _PowerRingPainter old) =>
      old.progress != progress || old.color != color;
}

// ---------------------------------------------------------------------------
// LbButton — Accent Glass "Cart Curt" Button (§10)
//
// - Primary: accent tone+8 -> tone-6 vertical gradient, 1px white 35% top highlight,
//   1px dark foot. Hover: -1px lift + 300ms 28° 36px white 26% sheen + pointer
//   spotlight (white 14%). Press: 80ms +1px / 0.97 / -6% brightness.
//   Release: crisp spring (stiffness 520, damping 26).
// - Secondary: glass surface, hover lifts -1px, border turns accent, fill +8%.
// - Ghost: center-out expanding accent underline (140ms) on hover.
// - Danger: same accent-glass silhouette in danger tone.
// ---------------------------------------------------------------------------

enum LbButtonVariant { primary, secondary, ghost, danger }

class LbButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final LbButtonVariant variant;
  final bool loading;
  final bool compact;
  final bool fullWidth;
  final String? tooltip;
  final LbIconMotion iconMotion;
  final bool iconSpinning;

  const LbButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.variant = LbButtonVariant.primary,
    this.loading = false,
    this.compact = false,
    this.fullWidth = false,
    this.tooltip,
    this.iconMotion = LbIconMotion.auto,
    this.iconSpinning = false,
  });

  @override
  State<LbButton> createState() => _LbButtonState();
}

class _LbButtonState extends State<LbButton> with TickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);

  late final AnimationController _sheenCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  late final AnimationController _scaleCtrl = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );
  bool _loadingSubscribed = false;

  @override
  void initState() {
    super.initState();
    _syncLoadingClock();
  }

  @override
  void didUpdateWidget(LbButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loading != widget.loading) {
      _syncLoadingClock();
    }
  }

  void _syncLoadingClock() {
    if (widget.loading && !_loadingSubscribed) {
      LbClock.instance.active.addListener(_onLoadingTick);
      _loadingSubscribed = true;
    } else if (!widget.loading && _loadingSubscribed) {
      LbClock.instance.active.removeListener(_onLoadingTick);
      _loadingSubscribed = false;
    }
  }

  void _onLoadingTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    if (_loadingSubscribed) {
      LbClock.instance.active.removeListener(_onLoadingTick);
    }
    _pointer.dispose();
    _sheenCtrl.dispose();
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _handleHover(bool v, LbTokens t) {
    if (_hovered == v) return;
    setState(() => _hovered = v);
    if (!v) _pointer.value = null;
    if (v &&
        !t.disableEffects &&
        (widget.variant == LbButtonVariant.primary ||
            widget.variant == LbButtonVariant.danger)) {
      _sheenCtrl.forward(from: 0.0);
    }
  }

  void _pressDown(LbTokens t) {
    setState(() => _pressed = true);
    if (t.disableEffects) {
      _scaleCtrl.value = 1.0;
    } else {
      _scaleCtrl.animateTo(
        0.97,
        duration: const Duration(milliseconds: 80),
        curve: LbMotion.ease,
      );
    }
  }

  void _pressRelease(LbTokens t) {
    if (_pressed) setState(() => _pressed = false);
    if (t.disableEffects) {
      _scaleCtrl.value = 1.0;
    } else {
      final sim = SpringSimulation(
        LbMotion.pressSpring,
        _scaleCtrl.value,
        1.0,
        0.0,
      );
      _scaleCtrl.animateWith(sim);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final enabled = widget.onTap != null && !widget.loading;
    final h = widget.compact ? 34.0 : 40.0;
    final isAccentGlass = widget.variant == LbButtonVariant.primary ||
        widget.variant == LbButtonVariant.danger;

    final LinearGradient? fillGradient;
    final Color? flatFill;
    final Color fg;
    final Color border;

    switch (widget.variant) {
      case LbButtonVariant.primary:
        if (enabled) {
          fillGradient = null;
          flatFill = _pressed
              ? Color.lerp(t.accent, t.pureBlack, 0.14)!
              : (_hovered
                  ? Color.lerp(t.accent, t.isLight ? t.pureBlack : t.pureWhite, 0.12)!
                  : t.accent);
          fg = t.onAccent;
          border = t.transparent;
        } else {
          fillGradient = null;
          flatFill = t.raised;
          fg = t.inkFaint;
          border = t.hairline;
        }
      case LbButtonVariant.danger:
        if (enabled) {
          fillGradient = null;
          flatFill = _pressed
              ? Color.lerp(t.danger, t.pureBlack, 0.10)!
              : (_hovered
                  ? Color.lerp(t.danger, t.isLight ? t.pureBlack : t.pureWhite, 0.07)!
                  : t.danger);
          fg = lbBestOnColor(t.danger);
          border = t.transparent;
        } else {
          fillGradient = null;
          flatFill = t.raised;
          fg = t.inkFaint;
          border = t.hairline;
        }
      case LbButtonVariant.secondary:
        fillGradient = null;
        flatFill = enabled
            ? (_hovered
                ? Color.lerp(t.isLight ? t.plate : t.raised, t.ink, 0.05)!
                : (t.isLight ? t.plate : t.raised))
            : t.raised;
        fg = enabled ? t.ink : t.inkFaint;
        border = _hovered && enabled ? t.hairlineStrong : t.rim;
      case LbButtonVariant.ghost:
        fillGradient = null;
        flatFill = _hovered && enabled ? t.glassHoverFill : t.transparent;
        fg = enabled ? (_hovered ? t.ink : t.inkMuted) : t.inkFaint;
        border = t.transparent;
    }

    final shape = lbSquircleShape(
      LbRadius.sm,
      side: border == t.transparent
          ? BorderSide.none
          : BorderSide(color: border, width: lbHairlineWidth(context)),
    );

    final liftY = 0.0;

    final inner = Row(
      mainAxisSize: widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          _LbMicroAnimatedIcon(
            icon: widget.icon!,
            size: widget.compact ? 15 : 16.5,
            color: fg,
            hovered: _hovered && enabled,
            pressed: _pressed && enabled,
            spinning: widget.iconSpinning,
            motion: widget.iconMotion,
          ),
          if (widget.label.isNotEmpty) const SizedBox(width: 7),
        ],
        if (widget.label.isNotEmpty)
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (widget.compact ? t.bodyS : t.body).copyWith(
                fontWeight: isAccentGlass ? FontWeight.w600 : FontWeight.w500,
                color: fg,
              ),
            ),
          ),
      ],
    );

    final loadingPhase = (LbClock.instance.seconds * 1.05) % 1.0;

    Widget btn = FocusableActionDetector(
      enabled: enabled,
      onShowHoverHighlight: (v) => _handleHover(v, t),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            if (enabled) widget.onTap?.call();
            return null;
          },
        ),
      },
      child: MouseRegion(
        opaque: false,
        onEnter: enabled ? (_) => _handleHover(true, t) : null,
        onHover: enabled && !t.disableEffects
            ? (e) => _pointer.value = e.localPosition
            : null,
        onExit: (_) {
          _pointer.value = null;
          _handleHover(false, t);
        },
        child: GestureDetector(
          onTapDown: enabled ? (_) => _pressDown(t) : null,
          onTapUp: enabled ? (_) => _pressRelease(t) : null,
          onTapCancel: enabled ? () => _pressRelease(t) : null,
          onTap: enabled ? widget.onTap : null,
          child: AnimatedBuilder(
            animation: _scaleCtrl,
            builder: (_, child) => Transform.scale(
              scale: _scaleCtrl.value.clamp(0.94, 1.04),
              child: child,
            ),
            child: AnimatedContainer(
              duration: t.dur(LbMotion.quick),
              curve: LbMotion.ease,
              transform: Matrix4.translationValues(0, liftY, 0),
              padding: _focused ? const EdgeInsets.all(2) : EdgeInsets.zero,
              decoration: _focused
                  ? ShapeDecoration(
                      shape: lbSquircleShape(
                        LbRadius.sm + 2,
                        side: BorderSide(color: t.accent, width: 2),
                      ),
                    )
                  : null,
              child: ClipPath(
                clipper: ShapeBorderClipper(shape: shape),
                child: Container(
                  height: h,
                  constraints: widget.fullWidth
                      ? const BoxConstraints(minWidth: double.infinity)
                      : null,
                  decoration: ShapeDecoration(
                    color: fillGradient == null ? flatFill : null,
                    gradient: fillGradient,
                    shape: shape,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Subtle press darken for secondary/ghost
                      if (_pressed && enabled && !isAccentGlass)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ColoredBox(color: t.pureBlack.withValues(alpha: 0.05)),
                          ),
                        ),
                      // Loading runner bar
                      if (widget.loading)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 2,
                          child: CustomPaint(
                            painter: _LoadingRunnerPainter(
                              phase: loadingPhase,
                              color: isAccentGlass ? fg : t.accent,
                            ),
                          ),
                        ),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.compact ? 12 : 16,
                        ),
                        child: inner,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      btn = Tooltip(message: widget.tooltip!, child: btn);
    }

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label.isNotEmpty ? widget.label : widget.tooltip,
      child: btn,
    );
  }
}

class _LoadingRunnerPainter extends CustomPainter {
  final double phase;
  final Color color;
  const _LoadingRunnerPainter({required this.phase, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final segW = size.width * 0.34;
    final startX = (size.width + segW) * phase - segW;
    final rect = Rect.fromLTWH(startX, 0, segW, size.height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(rect.left, 0),
          Offset(rect.right, 0),
          [
            color.withValues(alpha: 0.0),
            color.withValues(alpha: 0.90),
            color.withValues(alpha: 0.0),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _LoadingRunnerPainter old) =>
      old.phase != phase || old.color != color;
}

// ---------------------------------------------------------------------------
// LbSwitch — Mandal Squircle Switch (40x22, 110ms squash, L->R accent fill, §10)
// ---------------------------------------------------------------------------

class LbSwitch extends StatefulWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticsLabel;

  const LbSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticsLabel,
  });

  @override
  State<LbSwitch> createState() => _LbSwitchState();
}

class _LbSwitchState extends State<LbSwitch> with TickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final AnimationController _pulseCtrl;
  bool _focused = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: widget.value ? 1.0 : 0.0,
    );
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
  }

  @override
  void didUpdateWidget(LbSwitch old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value) {
      final t = LbTokens.of(context);
      if (t.disableEffects) {
        _ctrl.value = widget.value ? 1.0 : 0.0;
      } else {
        if (widget.value) {
          _ctrl.forward();
          _pulseCtrl.forward(from: 0.0);
        } else {
          _ctrl.reverse();
        }
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final enabled = widget.onChanged != null;

    return Semantics(
      toggled: widget.value,
      enabled: enabled,
      label: widget.semanticsLabel,
      child: FocusableActionDetector(
        enabled: enabled,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (enabled) widget.onChanged!(!widget.value);
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => widget.onChanged!(!widget.value) : null,
          child: Container(
            padding: _focused ? const EdgeInsets.all(2) : EdgeInsets.zero,
            decoration: _focused
                ? ShapeDecoration(
                    shape: lbSquircleShape(
                      LbRadius.chip + 2,
                      side: BorderSide(color: t.accent, width: 2),
                    ),
                  )
                : null,
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) {
                final vc = Curves.easeOutCubic.transform(_ctrl.value.clamp(0.0, 1.0));
                const trackW = 40.0;
                const trackH = 22.0;
                const thumbSize = 16.0;
                const pad = 3.0;
                final maxLeft = trackW - pad * 2 - thumbSize;
                final left = pad + maxLeft * vc;

                final trackColor = Color.lerp(
                  enabled
                      ? (t.isLight ? Color.lerp(t.sidebar, t.ink, 0.12)! : t.raised)
                      : t.raised.withValues(alpha: 0.5),
                  enabled ? t.accent : t.accent.withValues(alpha: 0.45),
                  vc,
                )!;
                final borderColor = Color.lerp(
                  _hovered && enabled ? t.hairlineStrong : t.rim,
                  t.transparent,
                  vc,
                )!;
                final thumbColor = t.pureWhite;

                return Container(
                  width: trackW,
                  height: trackH,
                  decoration: BoxDecoration(
                    color: trackColor,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: borderColor,
                      width: lbHairlineWidth(context),
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        left: left,
                        top: (trackH - thumbSize) / 2 - lbHairlineWidth(context),
                        width: thumbSize,
                        height: thumbSize,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: thumbColor,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: t.pureBlack.withValues(alpha: t.isLight ? 0.16 : 0.28),
                                blurRadius: 2,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// LbCheckbox — 18px Squircle with Animated Check Stroke (§10)
// ---------------------------------------------------------------------------

class LbCheckbox extends StatefulWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  const LbCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });

  @override
  State<LbCheckbox> createState() => _LbCheckboxState();
}

class _LbCheckboxState extends State<LbCheckbox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      value: widget.value ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant LbCheckbox old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value) {
      final t = LbTokens.of(context);
      if (t.disableEffects) {
        _ctrl.value = widget.value ? 1.0 : 0.0;
      } else {
        widget.value ? _ctrl.forward() : _ctrl.reverse();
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
    final enabled = widget.onChanged != null;

    final box = AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final v = LbMotion.ease.transform(_ctrl.value);
        final shape = lbSquircleShape(
          5.5,
          side: BorderSide(
            color: Color.lerp(t.rim, t.accent, v)!,
            width: lbHairlineWidth(context) * 1.2,
          ),
        );
        return Container(
          width: 18,
          height: 18,
          decoration: ShapeDecoration(
            color: Color.lerp(t.raised, t.accent, v),
            shape: shape,
          ),
          child: v > 0.05
              ? Center(
                  child: CustomPaint(
                    size: const Size(12, 12),
                    painter: _LbCheckboxTickPainter(
                      progress: v,
                      color: t.onAccent,
                    ),
                  ),
                )
              : null,
        );
      },
    );

    return Semantics(
      checked: widget.value,
      enabled: enabled,
      label: widget.label,
      child: InkWell(
        onTap: enabled ? () => widget.onChanged!(!widget.value) : null,
        borderRadius: BorderRadius.circular(LbRadius.chip),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              box,
              if (widget.label != null) ...[
                const SizedBox(width: 8),
                Text(widget.label!, style: t.bodyS.copyWith(color: t.ink)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LbCheckboxTickPainter extends CustomPainter {
  final double progress;
  final Color color;
  const _LbCheckboxTickPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.14, size.height * 0.56)
      ..lineTo(size.width * 0.40, size.height * 0.80)
      ..lineTo(size.width * 0.88, size.height * 0.24);
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final sub =
        metrics.first.extractPath(0, metrics.first.length * progress.clamp(0.0, 1.0));
    canvas.drawPath(
      sub,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_LbCheckboxTickPainter old) =>
      old.progress != progress || old.color != color;
}

// ---------------------------------------------------------------------------
// LbChip — Squircle r=8, optional 6px LED (§10)
// ---------------------------------------------------------------------------

class LbChip extends StatelessWidget {
  final String label;
  final Color? color;
  final bool showLed;
  final bool mono;
  final IconData? icon;
  final VoidCallback? onTap;

  const LbChip({
    super.key,
    required this.label,
    this.color,
    this.showLed = false,
    this.mono = false,
    this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final tone = color ?? t.inkMuted;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: ShapeDecoration(
        color: color != null
            ? tone.withValues(alpha: t.isLight ? 0.11 : 0.14)
            : t.raised,
        shape: lbSquircleShape(
          LbRadius.chip,
          side: BorderSide(
            color: color != null
                ? tone.withValues(alpha: t.isLight ? 0.30 : 0.34)
                : t.rim,
            width: lbHairlineWidth(context),
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLed) ...[
            Container(
              width: 6,
              height: 6,
              decoration: ShapeDecoration(
                color: tone,
                shape: lbSquircleShape(2),
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: 12.5, color: tone),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (mono ? t.monoS : t.caption).copyWith(
              color: color != null ? tone : t.inkMuted,
              fontWeight: FontWeight.w500,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return chip;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(LbRadius.chip),
      child: chip,
    );
  }
}

// ---------------------------------------------------------------------------
// LbField & LbJoinedField — Squircle r=12, label lifts & focus line expands (§10)
// ---------------------------------------------------------------------------

class LbField extends StatefulWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? hint;
  final String? errorText;
  final IconData? prefixIcon;
  final Widget? suffix;
  final bool obscureText;
  final bool mono;
  final bool enabled;
  final int maxLines;
  final int minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onEditingComplete;

  const LbField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.hint,
    this.errorText,
    this.prefixIcon,
    this.suffix,
    this.obscureText = false,
    this.mono = false,
    this.enabled = true,
    this.maxLines = 1,
    this.minLines = 1,
    this.maxLength,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
  });

  @override
  State<LbField> createState() => _LbFieldState();
}

class _LbFieldState extends State<LbField> {
  FocusNode? _internalFocus;
  bool _focused = false;

  FocusNode get _node => widget.focusNode ?? (_internalFocus ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocus);
  }

  void _onFocus() {
    if (mounted && _focused != _node.hasFocus) {
      setState(() => _focused = _node.hasFocus);
    }
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    _internalFocus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final shape = lbSquircleShape(
      LbRadius.sm,
      side: BorderSide(
        color: hasError
            ? t.danger
            : (_focused ? t.accent : t.rim),
        width: (hasError || _focused) ? 1.5 : lbHairlineWidth(context),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null && widget.label!.isNotEmpty) ...[
          Text(
            widget.label!,
            style: t.caption.copyWith(
              fontWeight: FontWeight.w500,
              color: hasError ? t.danger : (_focused ? t.ink : t.inkMuted),
            ),
          ),
          const SizedBox(height: 5),
        ],
        DecoratedBox(
          decoration: ShapeDecoration(color: t.raised, shape: shape),
          child: Row(
            crossAxisAlignment: widget.maxLines > 1
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.center,
            children: [
              if (widget.prefixIcon != null)
                Padding(
                  padding: const EdgeInsets.only(left: 11, right: 2),
                  child: Icon(
                    widget.prefixIcon,
                    size: 16.5,
                    color: _focused ? t.accent : t.inkFaint,
                  ),
                ),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _node,
                  enabled: widget.enabled,
                  obscureText: widget.obscureText,
                  minLines: widget.minLines,
                  maxLines: widget.maxLines,
                  maxLength: widget.maxLength,
                  keyboardType: widget.keyboardType,
                  textCapitalization: widget.textCapitalization,
                  textInputAction: widget.textInputAction,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  onEditingComplete: widget.onEditingComplete,
                  style: (widget.mono ? t.monoM : t.body).copyWith(
                    color: widget.enabled ? t.ink : t.inkFaint,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: widget.hint,
                    hintStyle: (widget.mono ? t.monoM : t.bodyS)
                        .copyWith(color: t.inkFaint),
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              if (widget.suffix != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: widget.suffix!,
                ),
            ],
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 4),
          Text(widget.errorText!, style: t.caption.copyWith(color: t.danger)),
        ],
      ],
    );
  }
}

class LbJoinedField extends StatelessWidget {
  final TextEditingController controller;
  final String? label;
  final String? hint;
  final String actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final bool loading;
  final bool enabled;
  final bool mono;
  final TextCapitalization textCapitalization;

  const LbJoinedField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    required this.actionLabel,
    this.actionIcon,
    required this.onAction,
    this.loading = false,
    this.enabled = true,
    this.mono = true,
    this.textCapitalization = TextCapitalization.characters,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null && label!.isNotEmpty) ...[
          Text(
            label!,
            style: t.caption.copyWith(
              fontWeight: FontWeight.w500,
              color: t.inkMuted,
            ),
          ),
          const SizedBox(height: 5),
        ],
        Row(
          children: [
            Expanded(
              child: LbField(
                controller: controller,
                hint: hint,
                mono: mono,
                enabled: enabled && !loading,
                textCapitalization: textCapitalization,
                onSubmitted: (_) {
                  if (enabled && !loading) onAction?.call();
                },
              ),
            ),
            const SizedBox(width: 8),
            LbButton(
              label: actionLabel,
              icon: actionIcon,
              loading: loading,
              onTap: enabled ? onAction : null,
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// LbSegment — Sliding 220ms Accent Underline Tab Bar (§10)
// ---------------------------------------------------------------------------

class LbSegmentItem<T> {
  final T value;
  final String label;
  final int? count;
  const LbSegmentItem({required this.value, required this.label, this.count});
}

class LbSegment<T> extends StatefulWidget {
  final List<LbSegmentItem<T>> items;
  final T value;
  final ValueChanged<T> onChanged;

  const LbSegment({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
  });

  @override
  State<LbSegment<T>> createState() => _LbSegmentState<T>();
}

class _LbSegmentState<T> extends State<LbSegment<T>> {
  final GlobalKey _rowKey = GlobalKey();
  final Map<int, GlobalKey> _tabKeys = {};
  double _indLeft = 0;
  double _indWidth = 0;
  bool _measured = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureIndicator());
  }

  @override
  void didUpdateWidget(covariant LbSegment<T> old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureIndicator());
  }

  void _measureIndicator() {
    if (!mounted) return;
    final idx = widget.items.indexWhere((e) => e.value == widget.value);
    if (idx < 0) return;
    final rowBox = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    final tabBox = _tabKeys[idx]?.currentContext?.findRenderObject() as RenderBox?;
    if (rowBox == null || tabBox == null) return;
    final pos = tabBox.localToGlobal(Offset.zero, ancestor: rowBox);
    if ((pos.dx - _indLeft).abs() > 0.5 ||
        (tabBox.size.width - _indWidth).abs() > 0.5 ||
        !_measured) {
      setState(() {
        _indLeft = pos.dx;
        _indWidth = tabBox.size.width;
        _measured = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: t.hairline, width: lbHairlineWidth(context)),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Stack(
          key: _rowKey,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < widget.items.length; i++)
                  _LbSegmentTab<T>(
                    key: _tabKeys.putIfAbsent(i, () => GlobalKey()),
                    item: widget.items[i],
                    selected: widget.items[i].value == widget.value,
                    showStaticUnderline: !_measured,
                    onTap: () => widget.onChanged(widget.items[i].value),
                  ),
              ],
            ),
            if (_measured && _indWidth > 0)
              AnimatedPositioned(
                duration: t.dur(const Duration(milliseconds: 220)),
                curve: LbMotion.ease,
                left: _indLeft,
                width: _indWidth,
                bottom: 0,
                height: 2,
                child: ColoredBox(color: t.accent),
              ),
          ],
        ),
      ),
    );
  }
}

class _LbSegmentTab<T> extends StatefulWidget {
  final LbSegmentItem<T> item;
  final bool selected;
  final bool showStaticUnderline;
  final VoidCallback onTap;

  const _LbSegmentTab({
    super.key,
    required this.item,
    required this.selected,
    required this.showStaticUnderline,
    required this.onTap,
  });

  @override
  State<_LbSegmentTab<T>> createState() => _LbSegmentTabState<T>();
}

class _LbSegmentTabState<T> extends State<_LbSegmentTab<T>> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final active = widget.selected;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
          decoration: widget.showStaticUnderline
              ? BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: active ? t.accent : t.transparent,
                      width: 2,
                    ),
                  ),
                )
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.item.label,
                style: t.bodyS.copyWith(
                  color: active ? t.ink : (_hovered ? t.ink : t.inkMuted),
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              if (widget.item.count != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1),
                  decoration: ShapeDecoration(
                    color: active ? t.accent.withValues(alpha: 0.16) : t.raised,
                    shape: lbSquircleShape(LbRadius.chip),
                  ),
                  child: Text(
                    '${widget.item.count}',
                    style: t.monoS.copyWith(
                      fontSize: 10.5,
                      color: active ? t.accent : t.inkFaint,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// LbIconButton — 36px Glass Squircle Icon Button with Micro-Animations (§10)
// ---------------------------------------------------------------------------

class LbIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final Color? color;
  final double size;
  final double iconSize;
  final bool active;
  final int badgeCount;
  final LbIconMotion iconMotion;
  final bool spinning;

  const LbIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color,
    this.size = 36,
    this.iconSize = 18,
    this.active = false,
    this.badgeCount = 0,
    this.iconMotion = LbIconMotion.auto,
    this.spinning = false,
  });

  @override
  State<LbIconButton> createState() => _LbIconButtonState();
}

class _LbIconButtonState extends State<LbIconButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final enabled = widget.onTap != null;
    final fg = widget.color ??
        (widget.active ? t.accent : (enabled ? t.inkMuted : t.inkFaint));

    Widget btn = FocusableActionDetector(
      enabled: enabled,
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            if (enabled) widget.onTap?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTap: enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: t.dur(LbMotion.instant),
          curve: LbMotion.ease,
          transform: Matrix4.translationValues(
            0,
            enabled && !t.disableEffects ? (_pressed ? 1.0 : (_hovered ? -0.5 : 0.0)) : 0.0,
            0,
          ),
          width: widget.size,
          height: widget.size,
          decoration: ShapeDecoration(
            color: widget.active
                ? t.accent.withValues(alpha: 0.16)
                : (_hovered && enabled
                    ? t.accent.withValues(alpha: 0.10)
                    : t.transparent),
            shape: lbSquircleShape(
              LbRadius.sm,
              side: BorderSide(
                color: _focused
                    ? t.accent
                    : (widget.active
                        ? t.accent.withValues(alpha: 0.44)
                        : (_hovered && enabled
                            ? t.accent.withValues(alpha: 0.25)
                            : t.transparent)),
                width: _focused ? 2 : lbHairlineWidth(context),
              ),
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              _LbMicroAnimatedIcon(
                icon: widget.icon,
                size: widget.iconSize,
                color: _hovered && enabled ? t.ink : fg,
                hovered: _hovered && enabled,
                pressed: _pressed && enabled,
                active: widget.active,
                spinning: widget.spinning,
                motion: widget.iconMotion,
              ),
              if (widget.badgeCount > 0)
                Positioned(
                  right: 3,
                  top: 3,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
                    decoration: ShapeDecoration(
                      color: t.warn,
                      shape: lbSquircleShape(4),
                    ),
                    child: Text(
                      widget.badgeCount > 9 ? '9+' : '${widget.badgeCount}',
                      style: t.monoS.copyWith(
                        fontSize: 9.5,
                        height: 1.1,
                        color: lbBestOnColor(t.warn),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      btn = Tooltip(message: widget.tooltip!, child: btn);
    }
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.tooltip,
      child: btn,
    );
  }
}

// ---------------------------------------------------------------------------
// LbSlider — 4px track, 14px squircle thumb, mono drag readout (§10)
// ---------------------------------------------------------------------------

class LbSlider extends StatefulWidget {
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String Function(double)? valueLabel;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  const LbSlider({
    super.key,
    required this.value,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.valueLabel,
    required this.onChanged,
    this.onChangeEnd,
  });

  @override
  State<LbSlider> createState() => _LbSliderState();
}

class _LbSliderState extends State<LbSlider> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final labelText = widget.valueLabel?.call(widget.value);

    return SliderTheme(
      data: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: t.accent,
        inactiveTrackColor: t.rim,
        overlayColor: t.accent.withValues(alpha: 0.16),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        thumbShape: _SquircleThumbShape(
          size: 14,
          fillColor: t.accent,
          borderColor: t.plate,
        ),
        valueIndicatorColor: t.glassStrong,
        valueIndicatorTextStyle: t.monoS.copyWith(color: t.ink),
        showValueIndicator: _dragging && labelText != null
            ? ShowValueIndicator.onDrag
            : ShowValueIndicator.never,
      ),
      child: Slider(
        value: widget.value.clamp(widget.min, widget.max),
        min: widget.min,
        max: widget.max,
        divisions: widget.divisions,
        label: labelText,
        onChangeStart: (_) => setState(() => _dragging = true),
        onChanged: widget.onChanged,
        onChangeEnd: (v) {
          setState(() => _dragging = false);
          widget.onChangeEnd?.call(v);
        },
      ),
    );
  }
}

class _SquircleThumbShape extends SliderComponentShape {
  final double size;
  final Color fillColor;
  final Color borderColor;

  const _SquircleThumbShape({
    required this.size,
    required this.fillColor,
    required this.borderColor,
  });

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => Size(size, size);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final rect = Rect.fromCenter(center: center, width: size, height: size);
    final path = lbSquirclePath(rect, 4.5);
    context.canvas.drawPath(path, Paint()..color = fillColor);
    context.canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }
}

// ---------------------------------------------------------------------------
// LbDropdown — Squircle r=12 trigger, glass r=20 popover
// ---------------------------------------------------------------------------

class LbDropdownOption<T> {
  final T value;
  final String label;
  final IconData? icon;
  const LbDropdownOption({required this.value, required this.label, this.icon});
}

class LbDropdown<T> extends StatelessWidget {
  final String? label;
  final T value;
  final List<LbDropdownOption<T>> options;
  final ValueChanged<T> onChanged;
  final IconData? leadingIcon;
  final bool compact;

  const LbDropdown({
    super.key,
    this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.leadingIcon,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final selected = options.cast<LbDropdownOption<T>?>().firstWhere(
          (o) => o?.value == value,
          orElse: () => options.isNotEmpty ? options.first : null,
        );

    return PopupMenuButton<T>(
      initialValue: selected?.value,
      onSelected: onChanged,
      offset: const Offset(0, 40),
      tooltip: '',
      color: t.glassStrong,
      elevation: 0,
      shape: lbSquircleShape(
        LbRadius.md,
        side: BorderSide(color: t.rim, width: lbHairlineWidth(context)),
      ),
      itemBuilder: (_) => [
        for (final opt in options)
          PopupMenuItem<T>(
            value: opt.value,
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 18,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: opt.value == value ? t.accent : t.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                if (opt.icon != null) ...[
                  Icon(
                    opt.icon,
                    size: 15,
                    color: opt.value == value ? t.accent : t.inkMuted,
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    opt.label,
                    style: t.bodyS.copyWith(
                      color: opt.value == value ? t.ink : t.inkMuted,
                      fontWeight:
                          opt.value == value ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        height: compact ? 34 : 38,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: ShapeDecoration(
          color: t.raised,
          shape: lbSquircleShape(
            LbRadius.sm,
            side: BorderSide(color: t.rim, width: lbHairlineWidth(context)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leadingIcon != null) ...[
              Icon(leadingIcon, size: 15, color: t.inkFaint),
              const SizedBox(width: 7),
            ],
            if (label != null && label!.isNotEmpty) ...[
              Text('$label: ', style: t.caption.copyWith(color: t.inkFaint)),
            ],
            Flexible(
              child: Text(
                selected?.label ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodyS.copyWith(color: t.ink, fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: 6),
            Icon(PhosphorIconsRegular.caretDown, size: 13.5, color: t.inkFaint),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// LbRollingCounter — 160ms vertical digit roll on changed digits only (§10)
// ---------------------------------------------------------------------------

class LbRollingCounter extends StatefulWidget {
  final String text;
  final TextStyle? style;

  const LbRollingCounter({
    super.key,
    required this.text,
    this.style,
  });

  @override
  State<LbRollingCounter> createState() => _LbRollingCounterState();
}

class _LbRollingCounterState extends State<LbRollingCounter>
    with SingleTickerProviderStateMixin {
  late String _prevText;
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _prevText = widget.text;
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(LbRollingCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _prevText = oldWidget.text;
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

  static bool _isDigit(int codeUnit) => codeUnit >= 0x30 && codeUnit <= 0x39;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final baseStyle = (widget.style ?? t.monoM).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    if (t.disableEffects || _ctrl.value >= 0.999 || _prevText == widget.text) {
      return Text(
        widget.text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }

    final curr = widget.text;
    final prev = _prevText;
    final maxLen = math.max(curr.length, prev.length);

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final v = LbMotion.ease.transform(_ctrl.value);
        return ClipRect(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < curr.length; i++)
                () {
                  final ch = curr[i];
                  final prevIdx = prev.length - (maxLen - i);
                  final prevCh =
                      (prevIdx >= 0 && prevIdx < prev.length) ? prev[prevIdx] : '';
                  final changedDigit = prevCh != ch &&
                      _isDigit(ch.codeUnitAt(0)) &&
                      prevCh.isNotEmpty;
                  if (!changedDigit) {
                    return Text(ch, style: baseStyle);
                  }
                  final h =
                      (baseStyle.fontSize ?? 14.0) * (baseStyle.height ?? 1.25);
                  return SizedBox(
                    height: h,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Transform.translate(
                          offset: Offset(0, -h * v),
                          child: Text(
                            prevCh,
                            style: baseStyle.copyWith(
                              color: (baseStyle.color ?? t.ink)
                                  .withValues(alpha: (1.0 - v).clamp(0.0, 1.0)),
                            ),
                          ),
                        ),
                        Transform.translate(
                          offset: Offset(0, h * (1.0 - v)),
                          child: Text(
                            ch,
                            style: baseStyle.copyWith(
                              color: (baseStyle.color ?? t.ink)
                                  .withValues(alpha: v.clamp(0.0, 1.0)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }(),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// LbSpeedReadout — Unbounded Big Number + Small Mono Unit (§16)
// ---------------------------------------------------------------------------

class LbSpeedReadout extends StatelessWidget {
  final String text;
  final Color? color;
  final double numberSize;
  final bool rolling;

  const LbSpeedReadout({
    super.key,
    required this.text,
    this.color,
    this.numberSize = 24,
    this.rolling = true,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final match = RegExp(r'^([0-9.,]+)\s*(.*)$').firstMatch(text.trim());
    if (match == null) {
      return Text(text, style: t.displayL.copyWith(fontSize: numberSize, color: color ?? t.ink));
    }
    final numPart = match.group(1) ?? text;
    final unitPart = (match.group(2) ?? '').trim();
    final numStyle = t.displayL.copyWith(
      fontSize: numberSize,
      color: color ?? t.ink,
      height: 1.05,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        rolling
            ? LbRollingCounter(text: numPart, style: numStyle)
            : Text(numPart, style: numStyle),
        if (unitPart.isNotEmpty) ...[
          const SizedBox(width: 5),
          Text(
            unitPart,
            style: t.monoS.copyWith(
              fontSize: (numberSize * 0.46).clamp(10.5, 13.0),
              color: t.inkMuted,
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// LbReadout — Engineering Readout (caps label + tabular mono / optional roll)
// ---------------------------------------------------------------------------

class LbReadout extends StatelessWidget {
  final String label;
  final String value;
  final Color? ledColor;
  final Color? valueColor;
  final bool large;
  final bool rolling;

  const LbReadout({
    super.key,
    required this.label,
    required this.value,
    this.ledColor,
    this.valueColor,
    this.large = false,
    this.rolling = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final valStyle = (large ? t.displayL : t.monoM).copyWith(
      color: valueColor ?? t.ink,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ledColor != null) ...[
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.only(right: 5),
                decoration: ShapeDecoration(
                  color: ledColor,
                  shape: lbSquircleShape(2),
                ),
              ),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.caption.copyWith(color: t.inkFaint),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        rolling
            ? LbRollingCounter(text: value, style: valStyle)
            : Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: valStyle,
              ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// LbSkeleton — Glass 30° Shimmer Placeholder (1.4s, zero rebuilds, §11)
// ---------------------------------------------------------------------------

class LbSkeleton extends StatelessWidget {
  final double width;
  final double height;
  final double radius;

  const LbSkeleton({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.radius = LbRadius.sm,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final shape = lbSquircleShape(radius);

    return RepaintBoundary(
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: shape),
        child: SizedBox(
          width: width,
          height: height,
          child: CustomPaint(
            painter: _LbSkeletonPainter(
              baseColor: t.raised,
              shimmerColor: t.isLight
                  ? t.pureWhite.withValues(alpha: 0.72)
                  : t.pureWhite.withValues(alpha: 0.12),
              animate: !t.disableEffects,
              repaint: t.disableEffects ? null : LbClock.instance.ambient,
            ),
          ),
        ),
      ),
    );
  }
}

class _LbSkeletonPainter extends CustomPainter {
  final Color baseColor;
  final Color shimmerColor;
  final bool animate;

  _LbSkeletonPainter({
    required this.baseColor,
    required this.shimmerColor,
    required this.animate,
    super.repaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = baseColor);
    if (!animate) return;
    // 1.4s period, 30° diagonal light band (§11)
    final phase = (LbClock.instance.seconds / 1.4) % 1.0;
    const angle = 30.0 * math.pi / 180.0;
    final bandW = math.max(44.0, size.width * 0.28);
    final span = size.width + size.height * math.tan(angle) + bandW * 2;
    final x = -bandW - size.height * math.tan(angle) * 0.5 + span * phase;
    canvas.save();
    canvas.translate(x, size.height * 0.5);
    canvas.rotate(angle);
    final bandRect = Rect.fromCenter(
      center: Offset.zero,
      width: bandW,
      height: size.height * 3.0,
    );
    canvas.drawRect(
      bandRect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(bandRect.left, 0),
          Offset(bandRect.right, 0),
          [
            shimmerColor.withValues(alpha: 0.0),
            shimmerColor,
            shimmerColor.withValues(alpha: 0.0),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LbSkeletonPainter old) =>
      old.baseColor != baseColor ||
      old.shimmerColor != shimmerColor ||
      old.animate != animate;
}

// ---------------------------------------------------------------------------
// LbDialog & showLbDialog — Squircle r=28, Sigma-6 Blur Scrim (max 1, flat Lite)
// Enters 10px from above + fade in 160ms (§6.2, §10, §15)
// ---------------------------------------------------------------------------

class LbDialog extends StatelessWidget {
  final IconData icon;
  final Widget? leadingWidget;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> actions;
  final double maxWidth;
  final Widget? topBar;

  const LbDialog({
    super.key,
    required this.icon,
    this.leadingWidget,
    this.iconColor,
    required this.title,
    this.subtitle,
    required this.child,
    required this.actions,
    this.maxWidth = 480,
    this.topBar,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final tone = iconColor ?? t.accent;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Material(
            color: t.transparent,
            child: LbGlass(
              tier: LbSurfaceTier.overlay,
              cut: LbCutSize.xl,
              heroSpotlight: true,
              allowNestedOverlay: true,
              enableHoverSpotlight: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?topBar,
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        leadingWidget ??
                            Container(
                              width: 40,
                              height: 40,
                              decoration: ShapeDecoration(
                                color: tone.withValues(alpha: 0.14),
                                shape: lbSquircleShape(
                                  LbRadius.sm,
                                  side: BorderSide(color: tone.withValues(alpha: 0.35)),
                                ),
                              ),
                              child: Icon(icon, size: 20, color: tone),
                            ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: t.title),
                              if (subtitle != null && subtitle!.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(subtitle!, style: t.bodyS),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: t.hairline),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                      child: child,
                    ),
                  ),
                  if (actions.isNotEmpty) ...[
                    Divider(height: 1, color: t.hairline),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          for (var i = 0; i < actions.length; i++) ...[
                            if (i > 0) const SizedBox(width: 10),
                            actions[i],
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a LocalBridge modal dialog with sigma-6 [BackdropFilter] scrim
/// (max 1 active at once, flat translucent in Lite Mode / reduceMotion)
/// entering 10px from above + fade in 160ms (§6.2, §10, §15).
Future<T?> showLbDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) async {
  final t = LbTokens.of(context);
  return await showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: t.scrim,
    transitionDuration: t.dur(const Duration(milliseconds: 150)),
    pageBuilder: (ctx, _, __) => builder(ctx),
    transitionBuilder: (ctx, anim, secAnim, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: LbMotion.ease,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: AnimatedBuilder(
          animation: curved,
          builder: (_, c) => Transform.translate(
            offset: Offset(0, (1.0 - curved.value) * -8.0),
            child: c,
          ),
          child: child,
        ),
      );
    },
  );
}

// ---------------------------------------------------------------------------
// LbToastBanner — Glass squircle toast (optional sigma-6 blur when no dialog open)
// ---------------------------------------------------------------------------

enum LbToastKind { info, success, warn, danger }

class LbToastBanner extends StatelessWidget {
  final String message;
  final LbToastKind kind;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;
  final double progress;

  const LbToastBanner({
    super.key,
    required this.message,
    this.kind = LbToastKind.info,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
    this.progress = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final Color tone = switch (kind) {
      LbToastKind.info => t.accent,
      LbToastKind.success => t.success,
      LbToastKind.warn => t.warn,
      LbToastKind.danger => t.danger,
    };
    final IconData glyph = switch (kind) {
      LbToastKind.info => PhosphorIconsRegular.info,
      LbToastKind.success => PhosphorIconsRegular.shieldCheck,
      LbToastKind.warn => PhosphorIconsRegular.warning,
      LbToastKind.danger => PhosphorIconsRegular.xCircle,
    };

    final inner = LbGlass(
      tier: LbSurfaceTier.overlay,
      cut: LbCutSize.sm,
      borderColor: tone.withValues(alpha: t.isLight ? 0.34 : 0.40),
      allowNestedOverlay: true,
      enableHoverSpotlight: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
            child: Row(
              children: [
                Icon(glyph, size: 18, color: tone),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodyS.copyWith(
                      color: t.ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(width: 8),
                  LbButton(
                    label: actionLabel!,
                    variant: LbButtonVariant.ghost,
                    compact: true,
                    onTap: onAction,
                  ),
                ],
                if (onDismiss != null)
                  LbIconButton(
                    icon: PhosphorIconsRegular.x,
                    size: 28,
                    iconSize: 15,
                    onTap: onDismiss,
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 2.5,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.0, 1.0),
                heightFactor: 1.0,
                child: ColoredBox(
                  color: tone.withValues(alpha: 0.85),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final useBlur = !t.disableEffects && !t.isAmoled && !lbHasActiveModalBlur;
    final shape = lbSquircleShape(LbRadius.sm);

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 300, maxWidth: 460),
      child: useBlur
          ? ClipPath(
              clipper: ShapeBorderClipper(shape: shape),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: inner,
              ),
            )
          : inner,
    );
  }
}

// ---------------------------------------------------------------------------
// LbEmptyState — Glass Shield Icon Badge (NO Bridge!) + Gentle Float (§6.3, §11)
// ---------------------------------------------------------------------------

class LbEmptyState extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool dashed;
  final IconData icon;

  const LbEmptyState({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.dashed = true,
    this.icon = PhosphorIconsRegular.shieldCheck,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final shape = lbSquircleShape(
      LbRadius.md,
      side: BorderSide(color: t.hairline, width: 1.0),
    );

    final badge = Container(
      width: 56,
      height: 56,
      decoration: ShapeDecoration(
        color: t.raised,
        shape: shape,
      ),
      child: Center(
        child: Icon(icon, size: 26, color: t.inkMuted),
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              badge,
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: t.section,
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: t.bodyS,
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: actions.take(2).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
