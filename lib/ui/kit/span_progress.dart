import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:material_color_utilities/hct/hct.dart';

import '../foundation/lb_clock.dart';
import '../foundation/lb_icons.dart';
import '../foundation/lb_tokens.dart';

enum SpanProgressSize { large, inline, compact }

enum SpanProgressState { active, preparing, interrupted, completed, failed }

typedef LbProgressSize = SpanProgressSize;
typedef LbProgressState = SpanProgressState;

/// Glass Shield Transfer Progress Bar (`LbProgress`, aliased as `SpanProgress`) (§11).
///
/// Replaces the invalidated viaduct bridge painter with a sleek frosted-glass
/// squircle track (`large 14px / inline 8px / compact 4px`):
/// - Active: horizontal accent gradient fill + continuously gliding highlight band
///   (driven by [LbClock.instance.active] painter repaint, 0 widget rebuilds!) +
///   crisp bright frontier dot (Single Light Rule).
/// - Interrupted: amber fill + amber frontier dot + `✓ 1.12 GB verified` badge.
/// - Completed: single flash sweep -> settles into success tone + shield-check badge.
/// - Failed: danger fill.
/// - Preparing: accent shimmer band gliding smoothly back and forth.
/// - Lite Mode / dense lists (30+ rows): crisp 4px flat bar.
class LbProgress extends StatefulWidget {
  final double progress; // 0.0 .. 1.0
  final SpanProgressSize size;
  final SpanProgressState state;
  final String? verifiedMarker; // e.g. "1.12 GB verified"
  final bool denseList;
  final String? semanticsLabel;

  const LbProgress({
    super.key,
    required this.progress,
    this.size = SpanProgressSize.inline,
    this.state = SpanProgressState.active,
    this.verifiedMarker,
    this.denseList = false,
    this.semanticsLabel,
  });

  @override
  State<LbProgress> createState() => _LbProgressState();
}

/// Backward-compatible alias so all existing callers and tests render [LbProgress].
typedef SpanProgress = LbProgress;

class _LbProgressState extends State<LbProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _completeCtrl;
  bool _completionSettled = false;

  @override
  void initState() {
    super.initState();
    _completeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
      value: widget.state == SpanProgressState.completed ? 1.0 : 0.0,
    );
    _completionSettled = widget.state == SpanProgressState.completed;
  }

  @override
  void didUpdateWidget(LbProgress old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      if (widget.state == SpanProgressState.completed) {
        _completionSettled = false;
        _completeCtrl.forward(from: 0.0).then((_) {
          if (mounted) setState(() => _completionSettled = true);
        });
      } else {
        _completeCtrl.stop();
        _completeCtrl.value = 1.0;
      }
    }
  }

  @override
  void dispose() {
    _completeCtrl.dispose();
    super.dispose();
  }

  double get _trackHeight => switch (widget.size) {
        SpanProgressSize.large => 14.0,
        SpanProgressSize.inline => 8.0,
        SpanProgressSize.compact => 4.0,
      };

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final pct = (widget.progress.clamp(0.0, 1.0) * 100).round();
    final flatFallback =
        t.liteMode || widget.denseList || widget.size == SpanProgressSize.compact;

    final Color barTone = switch (widget.state) {
      SpanProgressState.completed => t.success,
      SpanProgressState.interrupted => t.warn,
      SpanProgressState.failed => t.danger,
      _ => t.accent,
    };

    Widget bar;
    if (flatFallback) {
      final h = widget.size == SpanProgressSize.compact ? 4.0 : 6.0;
      bar = SizedBox(
        height: h,
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: lbSquircleShape(h * 0.5)),
          child: Stack(
            children: [
              Positioned.fill(
                child: ColoredBox(color: t.rim.withValues(alpha: 0.55)),
              ),
              FractionallySizedBox(
                widthFactor: widget.state == SpanProgressState.preparing
                    ? 0.30
                    : widget.progress.clamp(0.0, 1.0),
                heightFactor: 1.0,
                child: ColoredBox(
                  color: barTone,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      final animateLive = !t.disableEffects &&
          (widget.state == SpanProgressState.active ||
              widget.state == SpanProgressState.preparing);

      final Listenable? repaint = animateLive
          ? Listenable.merge([LbClock.instance.active, _completeCtrl])
          : (!t.disableEffects && widget.state == SpanProgressState.completed
              ? _completeCtrl
              : null);

      bar = SizedBox(
        height: _trackHeight,
        width: double.infinity,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _LbGlassProgressPainter(
              progress: widget.progress.clamp(0.0, 1.0),
              state: widget.state,
              tokens: t,
              completeCtrl: _completeCtrl,
              completionSettled: _completionSettled || t.disableEffects,
              animate: !t.disableEffects,
              repaint: repaint,
            ),
          ),
        ),
      );

      // Completed state gets a crisp shield-check badge beside large/inline bar (§11)
      if (widget.state == SpanProgressState.completed) {
        bar = Row(
          children: [
            Expanded(child: bar),
            const SizedBox(width: 8),
            Icon(
              PhosphorIconsFill.shieldCheck,
              size: widget.size == SpanProgressSize.large ? 16 : 13.5,
              color: t.success,
            ),
          ],
        );
      }
    }

    if (widget.state == SpanProgressState.interrupted &&
        widget.verifiedMarker != null &&
        widget.size != SpanProgressSize.compact) {
      bar = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          bar,
          const SizedBox(height: 5),
          Align(
            alignment: Alignment(
              (widget.progress.clamp(0.08, 0.92) * 2.0) - 1.0,
              0,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(PhosphorIconsRegular.check, size: 11.5, color: t.warn),
                const SizedBox(width: 4),
                Text(
                  widget.verifiedMarker!,
                  style: t.monoS.copyWith(fontSize: 10.5, color: t.warn),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Semantics(
      label: widget.semanticsLabel,
      value: '%$pct',
      child: bar,
    );
  }
}

class _LbGlassProgressPainter extends CustomPainter {
  final double progress;
  final SpanProgressState state;
  final LbTokens tokens;
  final Animation<double> completeCtrl;
  final bool completionSettled;
  final bool animate;

  _LbGlassProgressPainter({
    required this.progress,
    required this.state,
    required this.tokens,
    required this.completeCtrl,
    required this.completionSettled,
    required this.animate,
    super.repaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (rect.isEmpty) return;

    final r = (size.height * 0.48).clamp(3.0, 7.0);
    final trackPath = lbSquirclePath(rect, r);

    // 1. Frosted glass track + subtle inner top shadow
    canvas.save();
    canvas.clipPath(trackPath);

    canvas.drawRect(
      rect,
      Paint()
        ..color = tokens.isLight
            ? tokens.ink.withValues(alpha: 0.08)
            : tokens.pureWhite.withValues(alpha: 0.06),
    );
    // Subtle inner top recess shadow
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, math.min(4.0, size.height * 0.4)),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, math.min(4.0, size.height * 0.4)),
          [
            tokens.pureBlack.withValues(alpha: tokens.isLight ? 0.07 : 0.22),
            tokens.transparent,
          ],
        ),
    );

    // 2. Preparing state: smooth shuttle highlight band back-and-forth (§11)
    if (state == SpanProgressState.preparing) {
      final sec = animate ? LbClock.instance.seconds : 0.5;
      final t = 0.5 - 0.5 * math.cos(sec * math.pi * 1.35);
      final bandW = size.width * 0.34;
      final left = (size.width - bandW) * t;
      final bandRect = Rect.fromLTWH(left, 0, bandW, size.height);
      canvas.drawRect(
        bandRect,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(bandRect.left, 0),
            Offset(bandRect.right, 0),
            [
              tokens.accent.withValues(alpha: 0.0),
              tokens.accent.withValues(alpha: 0.88),
              tokens.accent.withValues(alpha: 0.0),
            ],
            const [0.0, 0.5, 1.0],
          ),
      );
    } else {
      final effProg = state == SpanProgressState.completed ? 1.0 : progress;
      final fillW = size.width * effProg;

      if (fillW > 0.5) {
        final fillRect = Rect.fromLTWH(0, 0, fillW, size.height);
        final Color baseColor = switch (state) {
          SpanProgressState.completed => tokens.success,
          SpanProgressState.interrupted => tokens.warn,
          SpanProgressState.failed => tokens.danger,
          _ => tokens.accent,
        };

        final hct = Hct.fromInt(baseColor.toARGB32());
        final startColor = Color(
          Hct.from(hct.hue, hct.chroma, (hct.tone - 5.0).clamp(16.0, 86.0)).toInt(),
        );
        final endColor = Color(
          Hct.from(hct.hue, hct.chroma, (hct.tone + 9.0).clamp(24.0, 94.0)).toInt(),
        );

        canvas.drawRect(
          fillRect,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, 0),
              Offset(fillW, 0),
              [startColor, endColor],
            ),
        );

        // Top 1px glass gloss along filled segment
        canvas.drawRect(
          Rect.fromLTWH(0, 0, fillW, math.min(2.0, size.height * 0.22)),
          Paint()..color = tokens.pureWhite.withValues(alpha: 0.30),
        );

        // Active continuously gliding highlight band (§11)
        if (state == SpanProgressState.active && animate && fillW > 18) {
          final phase = (LbClock.instance.seconds * 0.65) % 1.0;
          final bandW = math.max(36.0, fillW * 0.32);
          final bx = (fillW + bandW) * phase - bandW;
          canvas.save();
          canvas.clipRect(fillRect);
          canvas.drawRect(
            Rect.fromLTWH(bx, 0, bandW, size.height),
            Paint()
              ..shader = ui.Gradient.linear(
                Offset(bx, 0),
                Offset(bx + bandW, 0),
                [
                  tokens.pureWhite.withValues(alpha: 0.0),
                  tokens.pureWhite.withValues(alpha: 0.34),
                  tokens.pureWhite.withValues(alpha: 0.0),
                ],
                const [0.0, 0.5, 1.0],
              ),
          );
          canvas.restore();
        }

        // Completed single flash sweep (§11)
        if (state == SpanProgressState.completed &&
            !completionSettled &&
            completeCtrl.value > 0.01 &&
            completeCtrl.value < 0.99) {
          final v = LbMotion.ease.transform(completeCtrl.value);
          final bandW = math.max(48.0, size.width * 0.28);
          final bx = (size.width + bandW) * v - bandW;
          canvas.drawRect(
            Rect.fromLTWH(bx, 0, bandW, size.height),
            Paint()
              ..shader = ui.Gradient.linear(
                Offset(bx, 0),
                Offset(bx + bandW, 0),
                [
                  tokens.pureWhite.withValues(alpha: 0.0),
                  tokens.pureWhite.withValues(alpha: 0.62 * (1.0 - v * 0.5)),
                  tokens.pureWhite.withValues(alpha: 0.0),
                ],
                const [0.0, 0.5, 1.0],
              ),
          );
        }

        // Single bright frontier dot at leading edge (§11 Single Light Rule)
        if ((state == SpanProgressState.active ||
                state == SpanProgressState.interrupted) &&
            effProg > 0.015 &&
            effProg < 0.995) {
          final dotCenter = Offset(fillW - size.height * 0.36, size.height * 0.5);
          final dotR = (size.height * 0.28).clamp(2.0, 4.0);
          final dotColor = state == SpanProgressState.interrupted
              ? tokens.warn
              : tokens.pureWhite;
          canvas.drawCircle(
            dotCenter,
            dotR * 2.1,
            Paint()
              ..shader = ui.Gradient.radial(
                dotCenter,
                dotR * 2.1,
                [
                  dotColor.withValues(alpha: 0.45),
                  dotColor.withValues(alpha: 0.0),
                ],
              ),
          );
          canvas.drawCircle(dotCenter, dotR, Paint()..color = dotColor);
        }
      }
    }

    canvas.restore();

    // 3. Crisp 1px glass border rim around track
    canvas.drawPath(
      trackPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = tokens.rim.withValues(alpha: 0.65),
    );
  }

  @override
  bool shouldRepaint(covariant _LbGlassProgressPainter old) =>
      old.progress != progress ||
      old.state != state ||
      old.tokens != tokens ||
      old.completionSettled != completionSettled ||
      old.animate != animate;
}
