import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'lb_bridge_path.dart';
import 'lb_clock.dart';
import 'lb_icons.dart';
import 'lb_tokens.dart';

// ---------------------------------------------------------------------------
// Picture Cache for Static Authentic App Marks (§2, §6.2)
// ---------------------------------------------------------------------------

final Map<String, ui.Picture> _staticMarkCache = {};

ui.Picture _getCachedPicture(
  String key,
  Size size,
  void Function(Canvas, Size) draw,
) {
  final existing = _staticMarkCache[key];
  if (existing != null) return existing;
  if (_staticMarkCache.length > 36) {
    for (final p in _staticMarkCache.values) {
      p.dispose();
    }
    _staticMarkCache.clear();
  }
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Offset.zero & size);
  draw(c, size);
  final pic = rec.endRecording();
  _staticMarkCache[key] = pic;
  return pic;
}

// ---------------------------------------------------------------------------
// LbBridgeMark — Golden-Verified Authentic Vector Logo Mark (§2)
//
// ONLY used at the 8 permitted brand spots (title bar 22px, sidebar station,
// startup screen, About, What's New header, Handshake "this device", web
// header/favicon, window icon). Never animated or reinterpreted as UI chrome.
// ---------------------------------------------------------------------------

class LbBridgeMark extends StatelessWidget {
  final double size;
  final bool showContainer;
  final bool insetContainer;
  final bool monochrome;
  final bool offline;
  final Color? color;

  /// When true (e.g. title bar 22px brand mark), paints a gentle 6s breathing
  /// accent halo *behind* the static logo when focused & non-Lite (§7.2).
  /// The logo drawing itself NEVER changes.
  final bool breathingHalo;

  const LbBridgeMark.app({
    super.key,
    this.size = 28,
    this.insetContainer = true,
    this.offline = false,
    this.breathingHalo = false,
  })  : showContainer = true,
        monochrome = false,
        color = null;

  const LbBridgeMark.glyph({
    super.key,
    this.size = 24,
    this.color,
    this.monochrome = true,
    this.offline = false,
  })  : showContainer = false,
        insetContainer = false,
        breathingHalo = false;

  const LbBridgeMark({
    super.key,
    this.size = 20,
    this.color,
    double strokeWidth = 1.6,
  })  : showContainer = false,
        insetContainer = false,
        monochrome = true,
        offline = false,
        breathingHalo = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final mark = RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _LbBridgeMarkPainter(
            showContainer: showContainer,
            insetContainer: insetContainer,
            monochrome: monochrome,
            offline: offline,
            color: color ?? t.accent,
            offlineBg: t.offlineLogoBg,
            offlineSilver: t.offlineLogoSilver,
            shadowColor: t.pureBlack.withValues(alpha: 0.28),
          ),
        ),
      ),
    );

    if (!breathingHalo || offline || t.disableEffects || t.isAmoled) {
      return mark;
    }

    // 6s breathing accent halo behind the static title bar mark — 0 widget rebuilds (§7.2)
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _LogoBreathHaloPainter(
            accent: t.accent,
            isLight: t.isLight,
            repaint: LbClock.instance.ambient,
          ),
          child: mark,
        ),
      ),
    );
  }
}

/// Renders the authentic raster `assets/brand/logo.png` asset inside a crisp squircle
/// for prominent brand spots (Startup Screen, About, What's New, Handshake) (§2).
/// Falls back seamlessly to golden-verified [LbBridgeMark.app] if the asset isn't loaded.
class LbAppLogo extends StatelessWidget {
  final double size;
  final bool offline;
  final bool breathingHalo;

  const LbAppLogo({
    super.key,
    required this.size,
    this.offline = false,
    this.breathingHalo = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final cachePx = (size * dpr).round().clamp(32, 256);

    Widget core;
    if (offline) {
      core = LbBridgeMark.app(size: size, offline: true);
    } else {
      core = SizedBox(
        width: size,
        height: size,
        child: Image.asset(
          'assets/brand/logo.png',
          width: size,
          height: size,
          cacheWidth: cachePx,
          cacheHeight: cachePx,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => LbBridgeMark.app(size: size),
        ),
      );
    }

    if (!breathingHalo || offline || t.disableEffects || t.isAmoled) {
      return RepaintBoundary(child: core);
    }

    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _LogoBreathHaloPainter(
            accent: t.accent,
            isLight: t.isLight,
            haloScale: 1.6,
            repaint: LbClock.instance.ambient,
          ),
          child: core,
        ),
      ),
    );
  }
}

class _LogoBreathHaloPainter extends CustomPainter {
  final Color accent;
  final bool isLight;
  final double haloScale;

  _LogoBreathHaloPainter({
    required this.accent,
    required this.isLight,
    this.haloScale = 1.15,
    required Listenable repaint,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final sec = LbClock.instance.seconds;
    // 6-second smooth sinusoidal breath (§7.2)
    final breath = 0.5 + 0.5 * math.sin((sec / 6.0) * math.pi * 2.0);
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final radius = size.width * haloScale * (0.92 + 0.14 * breath);
    final peakAlpha = (isLight ? 0.16 : 0.28) * (0.55 + 0.45 * breath);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          [
            accent.withValues(alpha: peakAlpha),
            accent.withValues(alpha: 0.0),
          ],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _LogoBreathHaloPainter old) =>
      old.accent != accent || old.isLight != isLight || old.haloScale != haloScale;
}

/// Directly paints the authentic [LbBridgeMark.app] icon onto [canvas] at [size].
/// Used by both [_LbBridgeMarkPainter] and the §2 golden pixel-diff verification test.
void paintLbBridgeAppMark(
  Canvas canvas,
  Size size, {
  bool insetContainer = true,
  bool offline = false,
}) {
  final t = LbTokens.fromAccent(kLbDefaultAccent, Brightness.dark);
  _LbBridgeMarkPainter(
    showContainer: true,
    insetContainer: insetContainer,
    monochrome: false,
    offline: offline,
    color: t.pureWhite,
    offlineBg: t.offlineLogoBg,
    offlineSilver: t.offlineLogoSilver,
    shadowColor: t.pureBlack.withValues(alpha: 0.28),
  )._drawFull(canvas, size);
}

class _LbBridgeMarkPainter extends CustomPainter {
  final bool showContainer;
  final bool insetContainer;
  final bool monochrome;
  final bool offline;
  final Color color;
  final List<Color> offlineBg;
  final (Color, Color, Color) offlineSilver;
  final Color shadowColor;

  const _LbBridgeMarkPainter({
    required this.showContainer,
    required this.insetContainer,
    required this.monochrome,
    required this.offline,
    required this.color,
    required this.offlineBg,
    required this.offlineSilver,
    required this.shadowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final key =
        'mark_${size.width.round()}x${size.height.round()}_${showContainer}_${insetContainer}_${monochrome}_${offline}_${color.toARGB32()}';
    final pic = _getCachedPicture(key, size, _drawFull);
    canvas.drawPicture(pic);
  }

  void _drawFull(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (showContainer) {
      final container = LbBridgePath.containerPath(size, inset: insetContainer);
      final bgRect = container.getBounds();
      canvas.drawPath(
        container,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(bgRect.center.dx, bgRect.top),
            Offset(bgRect.center.dx, bgRect.bottom),
            offline
                ? offlineBg
                : const [LbBridgePath.bgTop, LbBridgePath.bgBottom],
          ),
      );

      if (!offline) {
        canvas.save();
        canvas.clipPath(container);
        final spotCenter = Offset(w * 0.5, h * (250.0 / 1024.0));
        final spotR = w * (350.0 / 1024.0);
        canvas.drawCircle(
          spotCenter,
          spotR,
          Paint()
            ..shader = ui.Gradient.radial(
              spotCenter,
              spotR,
              [
                LbBridgePath.radialLight.withValues(alpha: 0.72),
                LbBridgePath.radialLight.withValues(alpha: 0.0),
              ],
            ),
        );
        canvas.restore();
      }

      final rimW = math.max(1.0, w * LbBridgePath.rimWidthRatio);
      canvas.drawPath(
        container,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rimW
          ..color = offline
              ? LbBridgePath.rimColor.withValues(alpha: 0.50)
              : LbBridgePath.rimColor,
      );
    }

    final Paint bodyPaint;
    if (monochrome) {
      bodyPaint = Paint()..color = color;
    } else if (offline) {
      bodyPaint = Paint()
        ..shader = LbBridgePath.metallicShader(
          size,
          top: offlineSilver.$1,
          mid: offlineSilver.$2,
          bottom: offlineSilver.$3,
        );
    } else {
      bodyPaint = Paint()..shader = LbBridgePath.metallicShader(size);
    }

    if (showContainer && !offline) {
      final shadowShift = Offset(0, math.max(1.0, h * 0.012));
      canvas.save();
      canvas.translate(shadowShift.dx, shadowShift.dy);
      canvas.drawPath(
        LbBridgePath.fullSilhouettePath(size),
        Paint()..color = shadowColor,
      );
      canvas.restore();
    }

    canvas.drawPath(LbBridgePath.archPath(size), bodyPaint);
    canvas.drawPath(LbBridgePath.deckPath(size), bodyPaint);
    canvas.drawPath(LbBridgePath.leftPierPath(size), bodyPaint);
    canvas.drawPath(LbBridgePath.rightPierPath(size), bodyPaint);
    for (final s in LbBridgePath.suspenderPaths(size)) {
      canvas.drawPath(s, bodyPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LbBridgeMarkPainter old) =>
      old.showContainer != showContainer ||
      old.insetContainer != insetContainer ||
      old.monochrome != monochrome ||
      old.offline != offline ||
      old.color != color;
}

// ---------------------------------------------------------------------------
// Middle-Ellipsis Filename Formatting (preserves extension + last 6 chars, §12)
// ---------------------------------------------------------------------------

String lbMiddleEllipsis(String input, {int maxChars = 28}) {
  if (input.length <= maxChars || maxChars < 12) return input;
  final dot = input.lastIndexOf('.');
  final hasExt = dot > 0 && dot < input.length - 1 && (input.length - dot) <= 8;
  final ext = hasExt ? input.substring(dot) : '';
  final tailLen = math.max(6, ext.length + 4).clamp(6, maxChars - 6);
  final headLen = math.max(4, maxChars - tailLen - 1);
  return '${input.substring(0, headLen)}…${input.substring(input.length - tailLen)}';
}

class LbMiddleEllipsisText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final bool showTooltip;

  const LbMiddleEllipsisText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.showTooltip = true,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = style ?? LbTokens.of(context).body;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        if (!maxW.isFinite || maxW <= 0) {
          return Text(text, style: effectiveStyle, maxLines: 1, textAlign: textAlign);
        }
        final scaler = MediaQuery.textScalerOf(context);
        double measure(String s) {
          final tp = TextPainter(
            text: TextSpan(text: s, style: effectiveStyle),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            textScaler: scaler,
          )..layout();
          return tp.width;
        }

        if (measure(text) <= maxW) {
          return Text(text, style: effectiveStyle, maxLines: 1, textAlign: textAlign);
        }

        var lo = 10;
        var hi = text.length;
        var best = lbMiddleEllipsis(text, maxChars: 12);
        while (lo <= hi) {
          final mid = (lo + hi) >> 1;
          final cand = lbMiddleEllipsis(text, maxChars: mid);
          if (measure(cand) <= maxW) {
            best = cand;
            lo = mid + 1;
          } else {
            hi = mid - 1;
          }
        }
        final widget = Text(
          best,
          style: effectiveStyle,
          maxLines: 1,
          overflow: TextOverflow.clip,
          textAlign: textAlign,
        );
        return showTooltip ? Tooltip(message: text, child: widget) : widget;
      },
    );
  }
}

// ---------------------------------------------------------------------------
// File Category Glass Tile (Flat squircle + category top strip + mono ext, §9)
// ---------------------------------------------------------------------------

enum LbFileCategory { document, image, video, audio, archive, code, generic }

typedef EditorialFileKind = LbFileCategory;

LbFileCategory classifyEditorialFile(String fileName) => lbClassifyFile(fileName);

LbFileCategory lbClassifyFile(String fileName) {
  final lower = fileName.toLowerCase();
  final dot = lower.lastIndexOf('.');
  final ext = dot >= 0 && dot < lower.length - 1 ? lower.substring(dot + 1) : '';
  switch (ext) {
    case 'jpg':
    case 'jpeg':
    case 'png':
    case 'gif':
    case 'webp':
    case 'svg':
    case 'bmp':
    case 'heic':
    case 'ico':
      return LbFileCategory.image;
    case 'mp4':
    case 'mov':
    case 'mkv':
    case 'avi':
    case 'webm':
    case 'm4v':
      return LbFileCategory.video;
    case 'mp3':
    case 'wav':
    case 'flac':
    case 'aac':
    case 'ogg':
    case 'm4a':
      return LbFileCategory.audio;
    case 'zip':
    case 'tar':
    case 'gz':
    case '7z':
    case 'rar':
    case 'xz':
    case 'zst':
      return LbFileCategory.archive;
    case 'dart':
    case 'py':
    case 'js':
    case 'ts':
    case 'tsx':
    case 'jsx':
    case 'json':
    case 'yaml':
    case 'yml':
    case 'html':
    case 'css':
    case 'rs':
    case 'go':
    case 'cpp':
    case 'c':
    case 'h':
    case 'sh':
    case 'sql':
      return LbFileCategory.code;
    case 'pdf':
    case 'doc':
    case 'docx':
    case 'txt':
    case 'md':
    case 'rtf':
    case 'csv':
    case 'xlsx':
    case 'pptx':
      return LbFileCategory.document;
    default:
      return LbFileCategory.generic;
  }
}

class LbFileTile extends StatelessWidget {
  final String fileName;
  final double size;

  const LbFileTile({
    super.key,
    required this.fileName,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final cat = lbClassifyFile(fileName);
    final dot = fileName.lastIndexOf('.');
    final rawExt = dot > 0 && dot < fileName.length - 1
        ? fileName.substring(dot + 1).toUpperCase()
        : 'BIN';
    final ext = rawExt.length > 4 ? rawExt.substring(0, 4) : rawExt;

    final (IconData glyph, Color hue) = switch (cat) {
      LbFileCategory.document => (PhosphorIconsRegular.fileText, t.fileCategoryColor('document')),
      LbFileCategory.image => (PhosphorIconsRegular.image, t.fileCategoryColor('image')),
      LbFileCategory.video => (PhosphorIconsRegular.filmStrip, t.fileCategoryColor('video')),
      LbFileCategory.audio => (PhosphorIconsRegular.waveform, t.fileCategoryColor('audio')),
      LbFileCategory.archive => (PhosphorIconsRegular.fileArchive, t.fileCategoryColor('archive')),
      LbFileCategory.code => (PhosphorIconsRegular.code, t.fileCategoryColor('code')),
      LbFileCategory.generic => (PhosphorIconsRegular.file, t.fileCategoryColor('generic')),
    };

    final radius = LbRadius.tile(size);

    return ClipPath(
      clipper: ShapeBorderClipper(shape: lbSquircleShape(radius)),
      child: Container(
        width: size,
        height: size,
        decoration: ShapeDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(hue.withValues(alpha: 0.08), t.glassTop),
              t.glassBottom,
            ],
          ),
          shape: lbSquircleShape(
            radius,
            side: BorderSide(color: hue.withValues(alpha: 0.34), width: 1.0),
          ),
        ),
        child: Stack(
          children: [
            // Crisp category top accent strip (§9)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 2.5,
              child: ColoredBox(color: hue.withValues(alpha: 0.85)),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 1.5),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(glyph, size: (size * 0.36).clamp(12.0, 17.0), color: hue),
                    const SizedBox(height: 1),
                    Text(
                      ext,
                      maxLines: 1,
                      style: t.monoS.copyWith(
                        fontSize: (size * 0.195).clamp(7.5, 9.5),
                        fontWeight: FontWeight.w600,
                        color: hue,
                        height: 1.0,
                        letterSpacing: 0.25,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Device Platform Glass Tile (Squircle + Platform Glyph + Status LED, §9)
// ---------------------------------------------------------------------------

IconData lbPlatformIcon(String platform, {bool remote = false}) {
  if (remote) return PhosphorIconsRegular.globeHemisphereWest;
  final p = platform.toLowerCase();
  if (p.contains('android') ||
      p.contains('ios') ||
      p.contains('phone') ||
      p.contains('mobile')) {
    return PhosphorIconsRegular.deviceMobile;
  }
  if (p.contains('mac')) return PhosphorIconsRegular.laptop;
  if (p.contains('linux')) return PhosphorIconsRegular.terminalWindow;
  if (p.contains('win')) return PhosphorIconsRegular.desktop;
  return PhosphorIconsRegular.monitor;
}

class LbDeviceTile extends StatelessWidget {
  final String platform;
  final bool online;
  final bool selected;
  final bool remote;
  final double size;

  const LbDeviceTile({
    super.key,
    required this.platform,
    this.online = true,
    this.selected = false,
    this.remote = false,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final ledColor = online ? t.success : t.inkFaint;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: ShapeDecoration(
            color: selected ? t.accentSoft : t.raised,
            shape: lbSquircleShape(
              LbRadius.tile(size),
              side: BorderSide(
                color: selected ? t.accent : t.rim,
                width: selected ? 1.3 : 1.0,
              ),
            ),
          ),
          child: Center(
            child: Icon(
              lbPlatformIcon(platform, remote: remote),
              size: size * 0.48,
              color: selected ? t.accent : (online ? t.ink : t.inkFaint),
            ),
          ),
        ),
        Positioned(
          right: -1.5,
          bottom: -1.5,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: ledColor,
              borderRadius: BorderRadius.circular(2.5),
              border: Border.all(color: t.plate, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Copy Micro-Interaction: icon -> animated check (400ms) + optional toast (§10)
// ---------------------------------------------------------------------------

class LbCopyButton extends StatefulWidget {
  final String textToCopy;
  final String? tooltip;
  final String copiedLabel;
  final double size;
  final VoidCallback? onCopied;

  const LbCopyButton({
    super.key,
    required this.textToCopy,
    this.tooltip,
    this.copiedLabel = 'Copied',
    this.size = 32,
    this.onCopied,
  });

  @override
  State<LbCopyButton> createState() => _LbCopyButtonState();
}

class _LbCopyButtonState extends State<LbCopyButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  bool _copied = false;
  bool _hovered = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  void _copy() {
    if (widget.textToCopy.isEmpty) return;
    Clipboard.setData(ClipboardData(text: widget.textToCopy)).catchError((_) {});
    final t = LbTokens.of(context);
    setState(() => _copied = true);
    widget.onCopied?.call();
    if (t.disableEffects) {
      _anim.value = 1.0;
    } else {
      _anim.forward(from: 0.0);
    }
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) {
        setState(() => _copied = false);
        _anim.reset();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return Tooltip(
      message: _copied ? widget.copiedLabel : (widget.tooltip ?? 'Copy'),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: Material(
          color: t.transparent,
          child: InkWell(
            onTap: _copy,
            customBorder: lbSquircleShape(LbRadius.chip),
            child: AnimatedContainer(
              duration: t.dur(LbMotion.quick),
              curve: LbMotion.ease,
              width: widget.size,
              height: widget.size,
              decoration: ShapeDecoration(
                color: _copied
                    ? t.success.withValues(alpha: 0.16)
                    : (_hovered ? t.accent.withValues(alpha: 0.10) : t.raised),
                shape: lbSquircleShape(
                  LbRadius.chip,
                  side: BorderSide(
                    color: _copied
                        ? t.success.withValues(alpha: 0.60)
                        : (_hovered ? t.accent.withValues(alpha: 0.45) : t.rim),
                    width: 1.0,
                  ),
                ),
              ),
              child: Center(
                child: _copied
                    ? AnimatedBuilder(
                        animation: _anim,
                        builder: (_, __) => CustomPaint(
                          size: const Size(15, 15),
                          painter: _CheckStrokePainter(
                            progress: _anim.value,
                            color: t.success,
                          ),
                        ),
                      )
                    : Icon(
                        PhosphorIconsRegular.copy,
                        size: 15,
                        color: _hovered ? t.accent : t.inkMuted,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckStrokePainter extends CustomPainter {
  final double progress;
  final Color color;
  const _CheckStrokePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(size.width * 0.16, size.height * 0.54)
      ..lineTo(size.width * 0.42, size.height * 0.78)
      ..lineTo(size.width * 0.86, size.height * 0.24);
    final metrics = p.computeMetrics().toList();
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
  bool shouldRepaint(covariant _CheckStrokePainter old) =>
      old.progress != progress || old.color != color;
}
