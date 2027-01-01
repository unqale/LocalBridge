import 'dart:collection';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../ui/foundation/lb_tokens.dart';

export '../ui/foundation/lb_tokens.dart';

/// Core LocalBridge v3.1.0 Brand Palette Anchors (synchronized with Matte Workbench [LbTokens]).
abstract final class BridgeBrandColors {
  static const Color charcoal = Color(0xFF141416);
  static const Color charcoalElevated = Color(0xFF242429);
  static const Color charcoalSurface = Color(0xFF1B1B1F);
  static const Color steelBlue = kLbDefaultAccent; // #3370E0
  static const Color steelBlueBright = Color(0xFF5A91F2);
  static const Color steelBlueDeep = Color(0xFF2154B8);
  static const Color slate = Color(0xFFA3A3AE);
  static const Color slateLight = Color(0xFFEAEAE5);
  static const Color slateCanvas = Color(0xFFF3F3F0);

  static const Color statusSuccessDark = Color(0xFF34C78A);
  static const Color statusSuccessLight = Color(0xFF158055);
  static const Color statusWarningDark = Color(0xFFE8A838);
  static const Color statusWarningLight = Color(0xFFA16207);
  static const Color statusDangerDark = Color(0xFFF06A72);
  static const Color statusDangerLight = Color(0xFFC82838);
}

/// Centralized spacing scale for LocalBridge v3.1.0 surfaces.
abstract final class BridgeSpacing {
  static const double xxs = LbSpace.s4;
  static const double xs = LbSpace.s8;
  static const double sm = LbSpace.s12;
  static const double md = LbSpace.s16;
  static const double lg = LbSpace.s20;
  static const double xl = LbSpace.s24;
  static const double xxl = LbSpace.s32;
}

/// Centralized corner radius scale for LocalBridge v3.1.0 surfaces.
abstract final class BridgeRadii {
  static const double xs = LbRadius.chip;
  static const double sm = LbRadius.sm;
  static const double md = LbRadius.md;
  static const double lg = LbRadius.lg;
  static const double xl = LbRadius.xl;
  static const double pill = 999.0;
}

/// Curated LocalBridge v3.1.0 accent palette (canonical Bridge Steel #8DA9D0 at index 0).
const List<Color> kBridgeAccents = kLbAccents;
const List<String> kBridgeAccentNames = kLbAccentNames;

/// LocalBridge v3.1.0 Unified Design System Palette.
///
/// Harmonizes Charcoal Dark, Slate Light, and True AMOLED modes around
/// Charcoal (#0B0D14), Steel Blue (#6E8BAF), and Slate (#A7B6C9).
@immutable
class EditorialPalette {
  final Brightness brightness;
  final bool isAmoled;
  final bool liteMode;
  final Color accent;
  final Color secondaryAccent;
  final Color warmHighlight;

  /// Primary background canvas
  final Color canvas;

  /// Secondary recessed or sidebar surface
  final Color surfaceRecessed;

  /// Primary card surface
  final Color card;

  /// Elevated or layered nested card surface
  final Color cardElevated;

  /// Subtle steel-tinted interactive or highlight surface
  final Color cardTinted;

  /// Crisp hairline border color
  final Color border;

  /// Emphasized metallic border color
  final Color borderStrong;

  /// Primary foreground ink
  final Color ink;

  /// Secondary foreground ink
  final Color inkSecondary;

  /// Muted caption/label ink
  final Color inkMuted;

  /// Interactive state overlay colors
  final Color hoverSurface;
  final Color pressedSurface;
  final Color focusRing;

  /// Functional status colors (used exclusively for real state feedback)
  final Color success;
  final Color warning;
  final Color danger;

  const EditorialPalette({
    required this.brightness,
    required this.isAmoled,
    this.liteMode = false,
    required this.accent,
    required this.secondaryAccent,
    required this.warmHighlight,
    required this.canvas,
    required this.surfaceRecessed,
    required this.card,
    required this.cardElevated,
    required this.cardTinted,
    required this.border,
    required this.borderStrong,
    required this.ink,
    required this.inkSecondary,
    required this.inkMuted,
    required this.hoverSurface,
    required this.pressedSurface,
    required this.focusRing,
    this.success = BridgeBrandColors.statusSuccessDark,
    this.warning = BridgeBrandColors.statusWarningDark,
    this.danger = BridgeBrandColors.statusDangerDark,
  });

  bool get isDark => brightness == Brightness.dark;

  /// High-contrast foreground ink calculated from accent luminance so primary
  /// actions stay readable across both Steel Blue and bright Custom Accents.
  Color get onAccent => accent.computeLuminance() > 0.52
      ? const Color(0xFF0B0D14)
      : const Color(0xFFF6F9FC);

  /// Subtle architectural surface gradient without saturated glow wash.
  LinearGradient get surfaceGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                Color.alphaBlend(
                  accent.withValues(alpha: isAmoled ? 0.032 : 0.048),
                  cardElevated,
                ),
                card,
              ]
            : [
                cardElevated,
                card,
              ],
      );

  /// Subtle machined hairline catchlight for elevated panel rims.
  Color get metallicRim => isDark
      ? Color.lerp(Colors.white, accent, 0.25)!
          .withValues(alpha: isAmoled ? 0.14 : 0.20)
      : Colors.white.withValues(alpha: 0.85);

  /// Calm, machined tonal gradient for primary actions — never drifts to violet
  /// or electric blue on the default Steel Blue brand accent.
  LinearGradient get primaryActionGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(accent, Colors.white, isDark ? 0.08 : 0.06)!,
          accent,
          Color.lerp(accent, Colors.black, isDark ? 0.14 : 0.10)!,
        ],
        stops: const [0.0, 0.55, 1.0],
      );

  /// Returns true when the accent is in the calm architectural Steel/Slate range.
  static bool _isArchitecturalSteel(HSLColor hsl) =>
      hsl.saturation <= 0.42 || (hsl.hue >= 195.0 && hsl.hue <= 228.0 && hsl.saturation <= 0.48);

  /// Derives a calm companion tone from the active accent.
  ///
  /// For the signature Steel Blue (#6E8BAF) and neutral slate tones, stays strictly
  /// inside the Steel Blue -> Slate family (zero purple/violet hue drift).
  /// For vivid user-selected custom accents, derives a restrained +12 deg analogous tone.
  static Color deriveSecondaryAccent(Color primary) {
    final hsl = HSLColor.fromColor(primary);
    if (_isArchitecturalSteel(hsl)) {
      return hsl
          .withHue((hsl.hue - 3.0 + 360.0) % 360.0)
          .withSaturation((hsl.saturation * 0.82).clamp(0.18, 0.36))
          .withLightness((hsl.lightness + 0.12).clamp(0.56, 0.74))
          .toColor();
    }
    final shiftedHue = (hsl.hue + 12.0) % 360.0;
    return hsl
        .withHue(shiftedHue)
        .withSaturation((hsl.saturation * 0.84).clamp(0.28, 0.76))
        .withLightness((hsl.lightness + 0.04).clamp(0.46, 0.68))
        .toColor();
  }

  /// Derives a quiet supporting highlight for subtle edge framing.
  static Color deriveWarmHighlight(Color primary) {
    final hsl = HSLColor.fromColor(primary);
    if (_isArchitecturalSteel(hsl)) {
      return BridgeBrandColors.slate;
    }
    final shiftedHue = (hsl.hue + 346.0) % 360.0;
    return hsl
        .withHue(shiftedHue)
        .withSaturation((hsl.saturation * 0.76).clamp(0.24, 0.72))
        .withLightness((hsl.lightness + 0.07).clamp(0.52, 0.72))
        .toColor();
  }

  factory EditorialPalette.fromSettings({
    LbTokens? overrideTokens,
    required Brightness brightness,
    required Color accent,
    bool amoled = false,
    bool liteMode = false,
  }) {
    final t = overrideTokens ?? LbTokens.from(
      brightness: brightness,
      seedAccent: accent,
      isAmoled: amoled,
      liteMode: liteMode,
    );
    final secondary = deriveSecondaryAccent(t.accent);
    final highlight = deriveWarmHighlight(t.accent);

    return EditorialPalette(
      brightness: brightness,
      isAmoled: t.isAmoled,
      liteMode: liteMode,
      accent: t.accent,
      secondaryAccent: secondary,
      warmHighlight: highlight,
      canvas: t.canvas,
      surfaceRecessed: t.raised,
      card: t.plate,
      cardElevated: t.overlay,
      cardTinted: t.accentSoft,
      border: t.hairline,
      borderStrong: t.hairlineStrong,
      ink: t.ink,
      inkSecondary: t.inkMuted,
      inkMuted: t.inkFaint,
      hoverSurface: t.accent.withValues(alpha: 0.06),
      pressedSurface: t.accent.withValues(alpha: 0.14),
      focusRing: t.accent,
      success: t.success,
      warning: t.warn,
      danger: t.danger,
    );
  }

  /// Shadows follow Span elevation rules: zero drop shadows in Dark/AMOLED, soft 2-layer in Light.
  List<BoxShadow> get cardShadow => LbTokens.from(
        brightness: brightness,
        seedAccent: accent,
        isAmoled: isAmoled,
        liteMode: liteMode,
      ).plateShadow;

  /// Single Light Rule: ambient box glows are disabled.
  List<BoxShadow> accentGlow([double opacity = 0.0]) => const [];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EditorialPalette &&
          other.brightness == brightness &&
          other.isAmoled == isAmoled &&
          other.liteMode == liteMode &&
          other.accent == accent &&
          other.canvas == canvas &&
          other.card == card &&
          other.ink == ink;

  @override
  int get hashCode =>
      Object.hash(brightness, isAmoled, liteMode, accent, canvas, card, ink);
}

/// Alias for new v3.1.0 modules.
typedef BridgePalette = EditorialPalette;

/// Inherited theme carrier so any widget can read LocalBridge's design tokens.
class EditorialTheme extends InheritedWidget {
  final EditorialPalette palette;

  const EditorialTheme({
    super.key,
    required this.palette,
    required super.child,
  });

  static EditorialPalette of(BuildContext context) {
    final inherited =
        context.dependOnInheritedWidgetOfExactType<EditorialTheme>();
    if (inherited != null) return inherited.palette;
    final theme = Theme.of(context);
    return EditorialPalette.fromSettings(
      brightness: theme.brightness,
      accent: theme.colorScheme.primary,
    );
  }

  @override
  bool updateShouldNotify(EditorialTheme oldWidget) =>
      oldWidget.palette != palette;
}

/// Real-time 120Hz FrameTiming Telemetry Collector.
class FrameTimingSnapshot {
  final double avgUiMs;
  final double avgRasterMs;
  final double p95TotalMs;
  final double hz120BudgetPassRate;
  final int sampleCount;

  const FrameTimingSnapshot({
    this.avgUiMs = 1.2,
    this.avgRasterMs = 1.6,
    this.p95TotalMs = 3.4,
    this.hz120BudgetPassRate = 100.0,
    this.sampleCount = 0,
  });

  double get avgTotalMs => avgUiMs + avgRasterMs;
  bool get is120HzReady => avgTotalMs <= 8.33;
}

class FrameTimingMonitor {
  FrameTimingMonitor._();
  static final FrameTimingMonitor instance = FrameTimingMonitor._();

  static const int _maxSamples = 120;
  static const double budget120HzMs = 8.33;

  final ListQueue<FrameTiming> _samples = ListQueue<FrameTiming>(_maxSamples);
  final ValueNotifier<FrameTimingSnapshot> snapshot =
      ValueNotifier<FrameTimingSnapshot>(const FrameTimingSnapshot());

  bool _attached = false;
  int _throttleCounter = 0;

  void attach() {
    if (_attached) return;
    _attached = true;
    try {
      SchedulerBinding.instance.addTimingsCallback(_onTimings);
    } catch (_) {
      _attached = false;
    }
  }

  void detach() {
    if (!_attached) return;
    _attached = false;
    try {
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    } catch (_) {}
  }

  @visibleForTesting
  void ingestTimingsForTest(List<FrameTiming> timings) {
    _onTimings(timings, forceUpdate: true);
  }

  void _onTimings(List<FrameTiming> timings, {bool forceUpdate = false}) {
    if (timings.isEmpty) return;
    for (final t in timings) {
      if (_samples.length >= _maxSamples) {
        _samples.removeFirst();
      }
      _samples.addLast(t);
    }
    _throttleCounter++;
    if (!forceUpdate && _throttleCounter % 6 != 0 && _samples.length > 6) {
      return;
    }

    final count = _samples.length;
    if (count == 0) return;

    double sumUi = 0;
    double sumRaster = 0;
    int within120Hz = 0;
    final totals = <double>[];

    for (final s in _samples) {
      final uiMs = s.buildDuration.inMicroseconds / 1000.0;
      final rasterMs = s.rasterDuration.inMicroseconds / 1000.0;
      final totalMs = uiMs + rasterMs;
      sumUi += uiMs;
      sumRaster += rasterMs;
      totals.add(totalMs);
      if (totalMs <= budget120HzMs) {
        within120Hz++;
      }
    }

    totals.sort();
    final p95Index = ((count - 1) * 0.95).round().clamp(0, count - 1);

    snapshot.value = FrameTimingSnapshot(
      avgUiMs: sumUi / count,
      avgRasterMs: sumRaster / count,
      p95TotalMs: totals[p95Index],
      hz120BudgetPassRate: (within120Hz / count) * 100.0,
      sampleCount: count,
    );
  }
}
