import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../kit/lb_kit.dart';
import '../kit/span_progress.dart';

// ---------------------------------------------------------------------------
// SpectrumSlider — Single-layer gradient track + 16px ring thumb (§14)
// ---------------------------------------------------------------------------

class SpectrumSlider extends StatelessWidget {
  final String label;
  final double value; // 0..1
  final List<Color> gradientColors;
  final Color thumbColor;
  final String readout;
  final ValueChanged<double> onChanged;

  const SpectrumSlider({
    super.key,
    required this.label,
    required this.value,
    required this.gradientColors,
    required this.thumbColor,
    required this.readout,
    required this.onChanged,
  });

  void _handleGesture(Offset localPos, double width) {
    if (width <= 0) return;
    onChanged((localPos.dx / width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(label.toUpperCase(), style: t.labelCaps),
            const Spacer(),
            Text(readout, style: t.monoS.copyWith(color: t.ink)),
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            final thumbX = (value.clamp(0.0, 1.0) * (w - 16))
                .clamp(0.0, math.max(0.0, w - 16))
                .toDouble();
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _handleGesture(d.localPosition, w),
              onHorizontalDragUpdate: (d) => _handleGesture(d.localPosition, w),
              child: SizedBox(
                height: 24,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      height: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: gradientColors),
                          borderRadius: BorderRadius.circular(LbRadius.sm),
                          border: Border.all(
                            color: t.hairlineStrong,
                            width: lbHairlineWidth(context),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: thumbX,
                      width: 16,
                      height: 16,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: thumbColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: t.pureWhite, width: 2.2),
                          boxShadow: [
                            BoxShadow(
                              color: t.pureBlack.withValues(alpha: 0.42),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Custom Accent Studio Dialog (§14)
// ---------------------------------------------------------------------------

Future<Color?> showLbCustomAccentDialog({
  required BuildContext context,
  required Color initialColor,
  required String Function(String) tr,
}) {
  return showLbDialog<Color>(
    context: context,
    builder: (ctx) => _LbCustomAccentDialog(initialColor: initialColor, tr: tr),
  );
}

class _LbCustomAccentDialog extends StatefulWidget {
  final Color initialColor;
  final String Function(String) tr;

  const _LbCustomAccentDialog({
    required this.initialColor,
    required this.tr,
  });

  @override
  State<_LbCustomAccentDialog> createState() => _LbCustomAccentDialogState();
}

class _LbCustomAccentDialogState extends State<_LbCustomAccentDialog> {
  late HSVColor _hsv;
  late final TextEditingController _hexCtrl;
  String? _hexError;
  bool _previewSwitch = true;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor);
    _hexCtrl = TextEditingController(text: lbColorToHex(_hsv.toColor()));
  }

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  void _setHsv(HSVColor next) {
    setState(() {
      _hsv = next;
      _hexError = null;
      _hexCtrl.text = lbColorToHex(next.toColor());
    });
  }

  void _onHexChanged(String raw) {
    final parsed = lbParseHexColor(raw);
    if (parsed != null) {
      setState(() {
        _hsv = HSVColor.fromColor(parsed);
        _hexError = null;
      });
      return;
    }
    setState(() => _hexError = 'Use 6-digit hex, e.g. #5592D9');
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final seed = _hsv.toColor();
    final derived = lbDeriveAccent(
      seed: seed,
      brightness: t.isLight ? Brightness.light : Brightness.dark,
      isAmoled: t.isAmoled,
    );
    final ratio = lbContrastRatio(derived.onAccent, derived.accent);
    final previewTokens = LbTokens.fromAccent(
      seed,
      t.isLight ? Brightness.light : Brightness.dark,
      isAmoled: t.isAmoled,
      liteMode: t.liteMode,
    );

    final pureHue = HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor();
    final grayVal = HSVColor.fromAHSV(1, _hsv.hue, 0, _hsv.value).toColor();
    final fullSatVal = HSVColor.fromAHSV(1, _hsv.hue, 1, _hsv.value).toColor();

    return LbDialog(
      icon: PhosphorIconsRegular.palette,
      iconColor: derived.accent,
      title: widget.tr('customAccentTitle'),
      subtitle: widget.tr('customAccentSub'),
      maxWidth: 510,
      actions: [
        LbButton(
          label: widget.tr('cancel'),
          variant: LbButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        LbButton(
          label: widget.tr('save'),
          icon: PhosphorIconsRegular.check,
          onTap: _hexError == null ? () => Navigator.pop(context, seed) : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SpectrumSlider(
            label: widget.tr('accentCustomHue'),
            value: _hsv.hue / 360.0,
            readout: '${_hsv.hue.round()}°',
            thumbColor: pureHue,
            gradientColors: t.hueSpectrum,
            onChanged: (v) =>
                _setHsv(_hsv.withHue((v * 360.0).clamp(0.0, 359.9))),
          ),
          const SizedBox(height: 14),
          SpectrumSlider(
            label: widget.tr('accentCustomSaturation'),
            value: _hsv.saturation,
            readout: '${(_hsv.saturation * 100).round()}%',
            thumbColor: seed,
            gradientColors: [grayVal, fullSatVal],
            onChanged: (v) => _setHsv(_hsv.withSaturation(v)),
          ),
          const SizedBox(height: 14),
          SpectrumSlider(
            label: widget.tr('accentCustomLightness'),
            value: _hsv.value,
            readout: '${(_hsv.value * 100).round()}%',
            thumbColor: seed,
            gradientColors: [
              t.pureBlack,
              HSVColor.fromAHSV(1, _hsv.hue, _hsv.saturation, 1).toColor(),
            ],
            onChanged: (v) => _setHsv(_hsv.withValue(v)),
          ),
          const SizedBox(height: 16),
          LbField(
            controller: _hexCtrl,
            label: 'HEX',
            hint: '#5592D9',
            mono: true,
            errorText: _hexError,
            onChanged: _onHexChanged,
            suffix: Container(
              width: 22,
              height: 22,
              decoration: ShapeDecoration(
                color: derived.accent,
                shape: lbSquircleShape(
                  LbRadius.chip,
                  side: BorderSide(color: t.rim),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Live Glass Shield component preview strip with WCAG contrast guard (§14)
          Theme(
            data: buildLbThemeData(previewTokens),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: ShapeDecoration(
                gradient: previewTokens.glassGradient,
                shape: lbSquircleShape(
                  LbRadius.md,
                  side: BorderSide(
                    color: previewTokens.accent.withValues(alpha: 0.38),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(widget.tr('labelLivePreview'), style: previewTokens.labelCaps),
                      const Spacer(),
                      Icon(
                        ratio >= 4.5
                            ? PhosphorIconsFill.shieldCheck
                            : PhosphorIconsRegular.warning,
                        size: 13.5,
                        color: ratio >= 4.5
                            ? previewTokens.success
                            : previewTokens.warn,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'WCAG ${ratio.toStringAsFixed(1)}:1',
                        style: previewTokens.monoS.copyWith(
                          color: ratio >= 4.5
                              ? previewTokens.success
                              : previewTokens.warn,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      LbButton(
                        label: widget.tr('actionSendFiles'),
                        icon: PhosphorIconsRegular.paperPlaneTilt,
                        compact: true,
                        onTap: () {},
                      ),
                      LbButton(
                        label: widget.tr('actionQrShare'),
                        variant: LbButtonVariant.secondary,
                        compact: true,
                        onTap: () {},
                      ),
                      LbChip(
                        label: 'TLS 1.3',
                        icon: PhosphorIconsFill.shieldCheck,
                        color: previewTokens.accent,
                        mono: true,
                      ),
                      LbSwitch(
                        value: _previewSwitch,
                        onChanged: (v) => setState(() => _previewSwitch = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const LbProgress(
                    progress: 0.68,
                    size: LbProgressSize.inline,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Reset Settings Dialog (§15) — Two-group "Will reset" vs "Will not touch"
// ---------------------------------------------------------------------------

Future<bool?> showLbResetSettingsDialog({
  required BuildContext context,
  required String Function(String) tr,
}) {
  return showLbDialog<bool>(
    context: context,
    builder: (ctx) {
      final t = LbTokens.of(ctx);
      Widget bullet(IconData icon, Color color, String text) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(text, style: t.bodyS.copyWith(color: t.ink)),
                ),
              ],
            ),
          );

      return LbDialog(
        icon: PhosphorIconsRegular.arrowCounterClockwise,
        iconColor: t.danger,
        title: tr('resetDefaults'),
        subtitle: tr('resetDefaultsDesc'),
        maxWidth: 460,
        actions: [
          LbButton(
            label: tr('cancel'),
            variant: LbButtonVariant.ghost,
            onTap: () => Navigator.pop(ctx, false),
          ),
          LbButton(
            label: tr('reset'),
            variant: LbButtonVariant.danger,
            icon: PhosphorIconsRegular.arrowCounterClockwise,
            onTap: () => Navigator.pop(ctx, true),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('labelWillReset'), style: t.labelCaps.copyWith(color: t.danger)),
            const SizedBox(height: 6),
            bullet(
              PhosphorIconsRegular.x,
              t.danger,
              '${tr('theme')}, ${tr('language')} & ${tr('accentColor')}',
            ),
            bullet(
              PhosphorIconsRegular.x,
              t.danger,
              '${tr('navSharing')}, ${tr('navTransferCenter')} & ${tr('network')}',
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: t.hairline),
            const SizedBox(height: 14),
            Text(
              tr('labelWillNotTouch'),
              style: t.labelCaps.copyWith(color: t.success),
            ),
            const SizedBox(height: 6),
            bullet(PhosphorIconsRegular.check, t.success, tr('saveFolder')),
            bullet(PhosphorIconsRegular.check, t.success, tr('history')),
          ],
        ),
      );
    },
  );
}

// ---------------------------------------------------------------------------
// What's New Dialog (§2, §15) — Logo header + vertical version rail + accordion
// ---------------------------------------------------------------------------

class LbReleaseNoteEntry {
  final String version;
  final String title;
  final List<String> bullets;
  final bool isCurrent;

  const LbReleaseNoteEntry({
    required this.version,
    required this.title,
    required this.bullets,
    this.isCurrent = false,
  });
}

Future<void> showLbWhatsNewDialog({
  required BuildContext context,
  required List<LbReleaseNoteEntry> entries,
  required String Function(String) tr,
}) {
  return showLbDialog<void>(
    context: context,
    builder: (ctx) => _LbWhatsNewDialog(entries: entries, tr: tr),
  );
}

class _LbWhatsNewDialog extends StatefulWidget {
  final List<LbReleaseNoteEntry> entries;
  final String Function(String) tr;

  const _LbWhatsNewDialog({required this.entries, required this.tr});

  @override
  State<_LbWhatsNewDialog> createState() => _LbWhatsNewDialogState();
}

class _LbWhatsNewDialogState extends State<_LbWhatsNewDialog> {
  int _expandedIdx = 0;

  String _allNotesText() {
    final buf = StringBuffer();
    for (final e in widget.entries) {
      buf.writeln('${e.version} — ${e.title}');
      for (final b in e.bullets) {
        buf.writeln('  - $b');
      }
      buf.writeln();
    }
    return buf.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return LbDialog(
      icon: PhosphorIconsRegular.sparkle,
      leadingWidget: const LbAppLogo(size: 40),
      title: widget.tr('whatsNew'),
      maxWidth: 540,
      actions: [
        LbButton(
          label: widget.tr('copy'),
          icon: PhosphorIconsRegular.copy,
          variant: LbButtonVariant.ghost,
          compact: true,
          onTap: () {
            Clipboard.setData(ClipboardData(text: _allNotesText()));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(widget.tr('copied'))),
            );
          },
        ),
        LbButton(
          label: widget.tr('close'),
          compact: true,
          onTap: () => Navigator.pop(context),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < widget.entries.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Container(
              decoration: ShapeDecoration(
                color: _expandedIdx == i ? t.raised : t.transparent,
                shape: lbSquircleShape(
                  LbRadius.sm,
                  side: BorderSide(
                    color: _expandedIdx == i ? t.hairlineStrong : t.hairline,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () =>
                        setState(() => _expandedIdx = _expandedIdx == i ? -1 : i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 18,
                            decoration: BoxDecoration(
                              color: widget.entries[i].isCurrent
                                  ? t.accent
                                  : t.hairlineStrong,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            widget.entries[i].version,
                            style: t.monoM.copyWith(
                              color: widget.entries[i].isCurrent
                                  ? t.accent
                                  : t.ink,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (widget.entries[i].isCurrent)
                            LbChip(
                              label: widget.tr('labelCurrent'),
                              color: t.accent,
                              mono: true,
                            ),
                          const Spacer(),
                          Icon(
                            _expandedIdx == i
                                ? PhosphorIconsRegular.caretUp
                                : PhosphorIconsRegular.caretDown,
                            size: 14,
                            color: t.inkFaint,
                          ),
                        ],
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: t.dur(LbMotion.quick),
                    curve: LbMotion.ease,
                    child: _expandedIdx == i
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(26, 0, 14, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final b in widget.entries[i].bullets)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 5),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 5,
                                          height: 5,
                                          margin: const EdgeInsets.only(
                                            top: 7,
                                            right: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: t.accent,
                                            borderRadius:
                                                BorderRadius.circular(2),
                                          ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            b,
                                            style: t.bodyS.copyWith(color: t.ink),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Incoming Connection / Handshake Dialog (§2, §15)
//
// - Two glass tiles: THIS DEVICE (real logo) <-> INCOMING (platform glyph)
// - Connected by a >=160px smooth curved accent arc with flowing glow dots
//   + centered shield-check badge (NO bridge viaduct!)
// - Countdown ring around Allow bound to Request timeout
// - On approval: arc fills bright + shield turns green check before closing
// - Zero meaningless "MAC4 · 2910" labels; shows real peerShortId only if present
// ---------------------------------------------------------------------------

Future<bool?> showLbHandshakeDialog({
  required BuildContext context,
  required String localAlias,
  required String peerAlias,
  required String peerIp,
  required String peerShortId,
  required bool encrypted,
  required String subtitle,
  required String Function(String) tr,
  String peerPlatform = 'desktop',
  Widget? details,
  int timeoutSeconds = 60,
}) {
  return showLbDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _LbHandshakeDialog(
      localAlias: localAlias,
      peerAlias: peerAlias,
      peerIp: peerIp,
      peerShortId: peerShortId,
      peerPlatform: peerPlatform,
      encrypted: encrypted,
      subtitle: subtitle,
      details: details,
      timeoutSeconds: timeoutSeconds,
      tr: tr,
    ),
  );
}

class _LbHandshakeDialog extends StatefulWidget {
  final String localAlias;
  final String peerAlias;
  final String peerIp;
  final String peerShortId;
  final String peerPlatform;
  final bool encrypted;
  final String subtitle;
  final Widget? details;
  final int timeoutSeconds;
  final String Function(String) tr;

  const _LbHandshakeDialog({
    required this.localAlias,
    required this.peerAlias,
    required this.peerIp,
    required this.peerShortId,
    required this.peerPlatform,
    required this.encrypted,
    required this.subtitle,
    required this.details,
    required this.timeoutSeconds,
    required this.tr,
  });

  @override
  State<_LbHandshakeDialog> createState() => _LbHandshakeDialogState();
}

class _LbHandshakeDialogState extends State<_LbHandshakeDialog>
    with TickerProviderStateMixin {
  late final AnimationController _timeoutCtrl;
  late final AnimationController _approveCtrl;
  bool _approved = false;

  @override
  void initState() {
    super.initState();
    _timeoutCtrl = AnimationController(
      vsync: this,
      duration: Duration(seconds: widget.timeoutSeconds.clamp(10, 300)),
    )..forward();
    _approveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
  }

  @override
  void dispose() {
    _timeoutCtrl.dispose();
    _approveCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleApprove() async {
    if (_approved) return;
    final t = LbTokens.of(context);
    setState(() => _approved = true);
    _timeoutCtrl.stop();
    if (!t.disableEffects) {
      await _approveCtrl.forward();
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final validId = widget.peerShortId.trim();

    return LbDialog(
      icon: PhosphorIconsFill.shieldCheck,
      iconColor: _approved ? t.success : t.accent,
      title: widget.peerAlias,
      subtitle: widget.subtitle,
      maxWidth: 500,
      topBar: AnimatedBuilder(
        animation: _timeoutCtrl,
        builder: (_, __) => SizedBox(
          height: 2.5,
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor:
                  _approved ? 1.0 : (1.0 - _timeoutCtrl.value).clamp(0.0, 1.0),
              heightFactor: 1.0,
              child: ColoredBox(
                color: _approved ? t.success : t.accent,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
      actions: [
        LbButton(
          label: widget.tr('decline'),
          variant: LbButtonVariant.ghost,
          onTap: _approved ? null : () => Navigator.pop(context, false),
        ),
        AnimatedBuilder(
          animation: _timeoutCtrl,
          builder: (_, __) {
            final rem = (1.0 - _timeoutCtrl.value).clamp(0.0, 1.0);
            final remSec = (widget.timeoutSeconds * rem).ceil();
            return Stack(
              alignment: Alignment.center,
              children: [
                // Countdown squircle border ring around the Allow button (§15)
                CustomPaint(
                  painter: _AllowCountdownRingPainter(
                    remaining: _approved ? 1.0 : rem,
                    trackColor: t.rim.withValues(alpha: 0.35),
                    color: _approved
                        ? t.success
                        : (rem < 0.25 ? t.warn : t.accent),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3.5),
                    child: LbButton(
                      label: _approved
                          ? widget.tr('allow')
                          : '${widget.tr('allow')} (${remSec}s)',
                      icon: _approved
                          ? PhosphorIconsFill.shieldCheck
                          : PhosphorIconsRegular.check,
                      onTap: _handleApprove,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Two-Node Glass Shield Conduit (>=160px curved accent arc + flowing dots + shield badge, §15)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: ShapeDecoration(
              gradient: t.glassGradient,
              shape: lbSquircleShape(
                LbRadius.md,
                side: BorderSide(
                  color: (_approved ? t.success : t.accent).withValues(alpha: 0.32),
                ),
              ),
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const LbAppLogo(size: 40),
                    Expanded(
                      child: SizedBox(
                        height: 54,
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _HandshakeArcPainter(
                              accent: t.accent,
                              success: t.success,
                              white: t.pureWhite,
                              rim: t.rim,
                              approved: _approved,
                              approveAnim: _approveCtrl,
                              animate: !t.disableEffects,
                              repaint: t.disableEffects
                                  ? _approveCtrl
                                  : Listenable.merge(
                                      [LbClock.instance.active, _approveCtrl],
                                    ),
                            ),
                            child: Center(
                              child: AnimatedContainer(
                                duration: t.dur(LbMotion.quick),
                                width: 28,
                                height: 28,
                                decoration: ShapeDecoration(
                                  color: _approved
                                      ? t.success.withValues(alpha: 0.18)
                                      : t.glassStrong,
                                  shape: lbSquircleShape(
                                    LbRadius.chip,
                                    side: BorderSide(
                                      color: _approved
                                          ? t.success
                                          : t.accent.withValues(alpha: 0.55),
                                    ),
                                  ),
                                ),
                                child: Icon(
                                  _approved
                                      ? PhosphorIconsFill.shieldCheck
                                      : (widget.encrypted
                                          ? PhosphorIconsRegular.shieldCheck
                                          : PhosphorIconsRegular.shield),
                                  size: 15,
                                  color: _approved
                                      ? t.success
                                      : (widget.encrypted ? t.accent : t.warn),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    LbDeviceTile(
                      platform: widget.peerPlatform,
                      online: true,
                      selected: true,
                      size: 40,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.tr('labelThisDevice'), style: t.labelCaps),
                          const SizedBox(height: 2),
                          Text(
                            widget.localAlias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            widget.tr('labelIncoming'),
                            style: t.labelCaps.copyWith(color: t.accent),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.peerAlias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.bodyMedium.copyWith(color: t.accent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (widget.peerIp.isNotEmpty)
                LbChip(label: widget.peerIp, mono: true),
              if (validId.isNotEmpty)
                LbChip(label: 'ID $validId', mono: true),
              LbChip(
                label: widget.encrypted ? 'TLS 1.3' : 'LAN HTTP',
                icon: widget.encrypted
                    ? PhosphorIconsFill.shieldCheck
                    : PhosphorIconsRegular.wifiHigh,
                color: widget.encrypted ? t.success : t.warn,
                mono: true,
              ),
            ],
          ),
          if (widget.details != null) ...[
            const SizedBox(height: 14),
            widget.details!,
          ],
        ],
      ),
    );
  }
}

class _HandshakeArcPainter extends CustomPainter {
  final Color accent;
  final Color success;
  final Color white;
  final Color rim;
  final bool approved;
  final Animation<double> approveAnim;
  final bool animate;

  _HandshakeArcPainter({
    required this.accent,
    required this.success,
    required this.white,
    required this.rim,
    required this.approved,
    required this.approveAnim,
    required this.animate,
    super.repaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final start = Offset(8, size.height * 0.56);
    final end = Offset(size.width - 8, size.height * 0.56);
    final ctrl = Offset(size.width * 0.5, size.height * 0.08);
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(ctrl.dx, ctrl.dy, end.dx, end.dy);

    final approveV = approveAnim.value;
    final lineTone = Color.lerp(accent, success, approveV)!;

    // Base faint track arc
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..color = rim.withValues(alpha: 0.45),
    );

    // Active accent gradient arc
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = approved ? 2.8 : 2.0
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          start,
          end,
          [
            lineTone.withValues(alpha: approved ? 0.95 : 0.45),
            lineTone.withValues(alpha: 0.95),
            lineTone.withValues(alpha: approved ? 0.95 : 0.45),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );

    // Flowing glow dots streaming along the handshake arc (§15)
    if (animate && !approved) {
      final metrics = path.computeMetrics().toList();
      if (metrics.isNotEmpty) {
        final m = metrics.first;
        final sec = LbClock.instance.seconds;
        for (var k = 0; k < 3; k++) {
          final t = ((sec * 0.65) + k / 3.0) % 1.0;
          final tan = m.getTangentForOffset(m.length * t);
          if (tan == null) continue;
          canvas.drawCircle(
            tan.position,
            5.5,
            Paint()
              ..shader = ui.Gradient.radial(
                tan.position,
                5.5,
                [accent.withValues(alpha: 0.65), accent.withValues(alpha: 0.0)],
              ),
          );
          canvas.drawCircle(tan.position, 2.2, Paint()..color = white);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HandshakeArcPainter old) =>
      old.accent != accent ||
      old.success != success ||
      old.approved != approved ||
      old.animate != animate;
}

class _AllowCountdownRingPainter extends CustomPainter {
  final double remaining;
  final Color trackColor;
  final Color color;

  const _AllowCountdownRingPainter({
    required this.remaining,
    required this.trackColor,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(1, 1, size.width - 2, size.height - 2);
    final path = lbSquirclePath(rect, LbRadius.sm + 2);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = trackColor,
    );
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final m = metrics.first;
    canvas.drawPath(
      m.extractPath(0, m.length * remaining.clamp(0.0, 1.0)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _AllowCountdownRingPainter old) =>
      old.remaining != remaining || old.color != color;
}

// ---------------------------------------------------------------------------
// Live 4-Theme Mini-Window Previews for Settings -> Appearance (§14)
// ---------------------------------------------------------------------------

class LbThemePreviewOption {
  final String label;
  final bool selected;
  final Color canvas;
  final Color sidebar;
  final Color plate;
  final Color accent;
  final bool splitSystem;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onTapWithOrigin;

  const LbThemePreviewOption({
    required this.label,
    required this.selected,
    required this.canvas,
    required this.sidebar,
    required this.plate,
    required this.accent,
    this.splitSystem = false,
    required this.onTap,
    this.onTapWithOrigin,
  });
}

class LbThemePreviewRow extends StatelessWidget {
  final List<LbThemePreviewOption> options;
  const LbThemePreviewRow({super.key, required this.options});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final maxW = box.maxWidth.isFinite ? box.maxWidth : 600.0;
        // On narrow mobile screens (<560px), render a crisp 2x2 full-width grid
        // instead of cramped or uneven fixed-width cards.
        if (maxW < 560.0) {
          const gap = 10.0;
          final tileW = ((maxW - gap) / 2.0).clamp(120.0, 260.0);
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final opt in options)
                _LbThemePreviewCard(option: opt, width: tileW),
            ],
          );
        }
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final opt in options) _LbThemePreviewCard(option: opt),
          ],
        );
      },
    );
  }
}

class _LbThemePreviewCard extends StatefulWidget {
  final LbThemePreviewOption option;
  final double width;
  const _LbThemePreviewCard({required this.option, this.width = 136});

  @override
  State<_LbThemePreviewCard> createState() => _LbThemePreviewCardState();
}

class _LbThemePreviewCardState extends State<_LbThemePreviewCard>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);
  late final AnimationController _scaleCtrl = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  @override
  void dispose() {
    _pointer.dispose();
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _pressDown(LbTokens t) {
    setState(() => _pressed = true);
    if (!t.disableEffects) {
      _scaleCtrl.animateTo(
        0.96,
        duration: const Duration(milliseconds: 80),
        curve: LbMotion.ease,
      );
    }
  }

  void _pressUp(LbTokens t) {
    setState(() => _pressed = false);
    if (!t.disableEffects) {
      _scaleCtrl.animateWith(
        SpringSimulation(LbMotion.pressSpring, _scaleCtrl.value, 1.0, 0.0),
      );
    }
  }

  void _handleTap() {
    final cbOrigin = widget.option.onTapWithOrigin;
    if (cbOrigin != null) {
      final box = context.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        cbOrigin(box.localToGlobal(box.size.center(Offset.zero)));
      }
    }
    widget.option.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final opt = widget.option;
    final darkPrev = t.themePreviewPalette(LbThemeKind.dark);
    final lightPrev = t.themePreviewPalette(LbThemeKind.light);
    final shape = lbSquircleShape(
      LbRadius.sm,
      side: BorderSide(
        color: opt.selected
            ? t.accent.withValues(alpha: 0.85)
            : (_hovered ? t.accent.withValues(alpha: 0.45) : t.rim),
        width: opt.selected ? 1.6 : lbHairlineWidth(context),
      ),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) {
        _pointer.value = null;
        setState(() => _hovered = false);
      },
      onHover: !t.disableEffects ? (e) => _pointer.value = e.localPosition : null,
      child: GestureDetector(
        onTapDown: (_) => _pressDown(t),
        onTapUp: (_) => _pressUp(t),
        onTapCancel: () => _pressUp(t),
        onTap: _handleTap,
        child: AnimatedBuilder(
          animation: _scaleCtrl,
          builder: (_, child) => Transform.scale(
            scale: _scaleCtrl.value.clamp(0.94, 1.03),
            child: child,
          ),
          child: AnimatedContainer(
            duration: t.dur(const Duration(milliseconds: 180)),
            curve: LbMotion.ease,
            transform: Matrix4.translationValues(
              0,
              !t.disableEffects ? (_pressed ? 1.0 : (_hovered ? -2.5 : 0.0)) : 0.0,
              0,
            ),
            width: widget.width,
            decoration: ShapeDecoration(
              color: opt.selected
                  ? t.accentSoft
                  : (_hovered ? t.glassHoverFill : t.raised),
              shape: shape,
            ),
            child: ClipPath(
              clipper: ShapeBorderClipper(shape: lbSquircleShape(LbRadius.sm)),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 60,
                      child: ClipPath(
                        clipper: ShapeBorderClipper(
                          shape: lbSquircleShape(LbRadius.chip),
                        ),
                        child: opt.splitSystem
                            ? Row(
                                children: [
                                  Expanded(
                                    child: _miniWindow(
                                      darkPrev.canvas,
                                      darkPrev.sidebar,
                                      darkPrev.plate,
                                      opt.accent,
                                      t.transparent,
                                    ),
                                  ),
                                  Expanded(
                                    child: _miniWindow(
                                      lightPrev.canvas,
                                      lightPrev.sidebar,
                                      lightPrev.plate,
                                      opt.accent,
                                      t.transparent,
                                    ),
                                  ),
                                ],
                              )
                            : _miniWindow(
                                opt.canvas,
                                opt.sidebar,
                                opt.plate,
                                opt.accent,
                                t.transparent,
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            opt.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.caption.copyWith(
                              color: opt.selected || _hovered ? t.ink : t.inkMuted,
                              fontWeight:
                                  opt.selected ? FontWeight.w600 : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (opt.selected)
                          Icon(
                            PhosphorIconsFill.checkCircle,
                            size: 14,
                            color: t.accent,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniWindow(
    Color canvas,
    Color sidebar,
    Color plate,
    Color accent,
    Color aurora,
  ) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: canvas),
        Row(
          children: [
            Container(
              width: 24,
              color: sidebar,
              padding: const EdgeInsets.all(4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 2),
                  Container(
                    width: 14,
                    height: 3.5,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 14,
                    height: 2,
                    color: accent.withValues(alpha: 0.36),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    width: 10,
                    height: 2,
                    color: accent.withValues(alpha: 0.24),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: plate.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(3.5),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.34),
                            width: 0.8,
                          ),
                        ),
                        padding: const EdgeInsets.all(4),
                        child: Align(
                          alignment: Alignment.bottomRight,
                          child: Container(
                            width: 16,
                            height: 5.5,
                            decoration: BoxDecoration(
                              color: accent,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PreviewWashPainter extends CustomPainter {
  final double progress;
  final Color color;
  const _PreviewWashPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final bandW = 90.0;
    final x = -bandW + (size.width + bandW * 2 + size.height * 0.5) * progress;
    final slant = size.height * 0.45;
    final path = Path()
      ..moveTo(x, 0)
      ..lineTo(x + bandW, 0)
      ..lineTo(x + bandW - slant, size.height)
      ..lineTo(x - slant, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(x - slant, 0),
          Offset(x + bandW, 0),
          [color.withValues(alpha: 0.0), color, color.withValues(alpha: 0.0)],
          const [0.0, 0.5, 1.0],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _PreviewWashPainter old) =>
      old.progress != progress || old.color != color;
}

// ---------------------------------------------------------------------------
// Settings -> Appearance Live Preview Strip & Animated Squircle Swatch (§14)
// ---------------------------------------------------------------------------

class LbAppearanceLivePreview extends StatefulWidget {
  final String primaryLabel;
  final String secondaryLabel;
  final String badgeLabel;

  const LbAppearanceLivePreview({
    super.key,
    this.primaryLabel = 'Send Files',
    this.secondaryLabel = 'QR Share',
    this.badgeLabel = 'Glass Shield',
    this.headerLabel = 'LIVE PREVIEW',
  });
  final String headerLabel;

  @override
  State<LbAppearanceLivePreview> createState() =>
      _LbAppearanceLivePreviewState();
}

class _LbAppearanceLivePreviewState extends State<LbAppearanceLivePreview>
    with SingleTickerProviderStateMixin {
  bool _sw = true;
  double _slider = 0.64;
  Color? _lastAccent;
  LbThemeKind? _lastKind;
  late final AnimationController _washCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = LbTokens.of(context);
    if (_lastAccent != null &&
        (_lastAccent != t.seedAccent || _lastKind != t.kind) &&
        !t.disableEffects) {
      _washCtrl.forward(from: 0.0);
    }
    _lastAccent = t.seedAccent;
    _lastKind = t.kind;
  }

  @override
  void dispose() {
    _washCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final shape = lbSquircleShape(
      LbRadius.md,
      side: BorderSide(color: t.accent.withValues(alpha: 0.30)),
    );
    return ClipPath(
      clipper: ShapeBorderClipper(shape: lbSquircleShape(LbRadius.md)),
      child: Container(
        key: const ValueKey('appearance-live-preview'),
        decoration: ShapeDecoration(
          gradient: t.isAmoled ? null : t.glassGradient,
          color: t.isAmoled ? t.glassTop : null,
          shape: shape,
        ),
        child: Stack(
          children: [
            if (!t.disableEffects)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _washCtrl,
                    builder: (_, __) {
                      final v = _washCtrl.value;
                      if (v <= 0.005 || v >= 0.995) {
                        return const SizedBox.shrink();
                      }
                      return CustomPaint(
                        painter: _PreviewWashPainter(
                          progress: LbMotion.ease.transform(v),
                          color: t.accent.withValues(alpha: t.isLight ? 0.16 : 0.22),
                        ),
                      );
                    },
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(widget.headerLabel,
                          style: t.labelCaps.copyWith(color: t.accent)),
                      LbChip(
                        label: widget.badgeLabel,
                        icon: PhosphorIconsFill.shieldCheck,
                        color: t.accent,
                        mono: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      LbButton(
                        label: widget.primaryLabel,
                        icon: PhosphorIconsRegular.paperPlaneTilt,
                        compact: true,
                        onTap: () {},
                      ),
                      LbButton(
                        label: widget.secondaryLabel,
                        icon: PhosphorIconsRegular.qrCode,
                        variant: LbButtonVariant.secondary,
                        compact: true,
                        onTap: () {},
                      ),
                      LbSwitch(
                        value: _sw,
                        onChanged: (v) => setState(() => _sw = v),
                      ),
                      SizedBox(
                        width: 120,
                        child: LbSlider(
                          value: _slider,
                          min: 0.1,
                          max: 1.0,
                          valueLabel: (v) => '${(v * 100).round()}%',
                          onChanged: (v) => setState(() => _slider = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LbProgress(
                    progress: _slider,
                    size: LbProgressSize.inline,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tactile circular glass-orb accent swatch with radial specular shading,
/// hover lift + scale, press spring, concentric selection ring, and color-wheel
/// custom picker orb (§14).
class LbAccentSwatchTile extends StatefulWidget {
  final Color color;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final IconData? customIcon;

  const LbAccentSwatchTile({
    super.key,
    required this.color,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    this.customIcon,
  });

  @override
  State<LbAccentSwatchTile> createState() => _LbAccentSwatchTileState();
}

class _LbAccentSwatchTileState extends State<LbAccentSwatchTile>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  late final AnimationController _scaleCtrl = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  @override
  void dispose() {
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _pressDown(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateTo(
        0.86,
        duration: const Duration(milliseconds: 70),
        curve: LbMotion.ease,
      );
    }
  }

  void _pressUp(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateWith(
        SpringSimulation(
          const SpringDescription(mass: 1, stiffness: 480, damping: 22),
          _scaleCtrl.value,
          1.0,
          0.0,
        ),
      );
    }
  }

  static List<Color> _wheelStops(bool isLight) {
    final l = isLight ? 0.52 : 0.62;
    return [
      for (final h in const [0.0, 60.0, 125.0, 195.0, 260.0, 315.0, 360.0])
        HSLColor.fromAHSL(0.86, h % 360.0, 0.72, l).toColor(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final isCustom = widget.customIcon != null;
    final showCustomFill = isCustom && widget.selected;
    final orbColor = (!isCustom || showCustomFill) ? widget.color : t.raised;
    final ringColor = (!isCustom || showCustomFill) ? widget.color : t.accent;
    final iconColor = (isCustom && !showCustomFill)
        ? (_hovered ? t.ink : t.inkMuted)
        : (orbColor.computeLuminance() > 0.44 ? t.pureBlack : t.pureWhite);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTapDown: (_) => _pressDown(t),
          onTapUp: (_) => _pressUp(t),
          onTapCancel: () => _pressUp(t),
          onTap: widget.onTap,
          child: AnimatedBuilder(
            animation: _scaleCtrl,
            builder: (_, child) => Transform.scale(
              scale: _scaleCtrl.value.clamp(0.82, 1.12),
              child: child,
            ),
            child: AnimatedContainer(
              duration: t.dur(const Duration(milliseconds: 190)),
              curve: LbMotion.ease,
              transform: Matrix4.translationValues(
                0,
                _hovered && !t.disableEffects ? -2.0 : 0.0,
                0,
              ),
              width: 34,
              height: 34,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.selected
                    ? ringColor.withValues(alpha: 0.14)
                    : t.transparent,
                border: widget.selected
                    ? Border.all(
                        color: ringColor,
                        width: 1.8,
                      )
                    : (_hovered
                        ? Border.all(
                            color: ringColor.withValues(alpha: 0.55),
                            width: 1.2,
                          )
                        : Border.all(color: t.transparent, width: 1.2)),
              ),
              child: (isCustom && !showCustomFill)
                  ? Container(
                      padding: const EdgeInsets.all(1.8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(
                          colors: _wheelStops(t.isLight),
                        ),
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: t.raised,
                        ),
                        child: Center(
                          child: Icon(
                            widget.customIcon,
                            size: 13.5,
                            color: iconColor,
                          ),
                        ),
                      ),
                    )
                  : Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: orbColor,
                        border: Border.all(
                          color: t.ink.withValues(alpha: 0.14),
                          width: 0.85,
                        ),
                      ),
                      child: Center(
                        child: isCustom
                            ? Icon(
                                PhosphorIconsRegular.palette,
                                size: 13,
                                color: iconColor,
                              )
                            : (widget.selected
                                ? Icon(
                                    PhosphorIconsRegular.check,
                                    size: 13.5,
                                    color: iconColor,
                                  )
                                : null),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
