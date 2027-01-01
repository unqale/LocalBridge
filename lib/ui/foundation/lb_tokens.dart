import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_color_utilities/hct/hct.dart';

/// LocalBridge v3.1.0 — "Glass Shield" Design Tokens (§4, §5, §6, §7).
///
/// Single source of truth for ALL colors across the entire Flutter UI.
/// Outside token files (`lb_tokens.dart`, `editorial_theme.dart`, `lb_bridge_path.dart`),
/// ZERO hardcoded `Color(0x...)` or `Colors.*` literals are permitted.
enum LbThemeKind { dark, light, amoled }

/// Canonical default brand accent: Bridge Cobalt (#3370E0 family).
const Color kLbDefaultAccent = Color(0xFF3370E0);
const Color kLbDefaultAccentLight = Color(0xFF2154B8);
const Color kLbDefaultAccentAmoled = Color(0xFF5A91F2);

/// Curated 24 studio pigment accents — index 0 is canonical Bridge Cobalt (#3370E0).
/// User swatches preserve their chosen hue & chroma; only tone adapts for WCAG AA.
const List<Color> kLbAccents = <Color>[
  Color(0xFF3370E0), // 0  Bridge Cobalt (canonical default)
  Color(0xFF4A7BA7), // 1  Fjord Steel
  Color(0xFF1E88C7), // 2  Aegean Blue
  Color(0xFF0D8FA3), // 3  Deep Petrol
  Color(0xFF149682), // 4  Verdigris
  Color(0xFF1F9D68), // 5  Alpine Pine
  Color(0xFF4B9B3F), // 6  Moss Leaf
  Color(0xFF7D9B28), // 7  Olive Citron
  Color(0xFFC28B1E), // 8  Brass Ochre
  Color(0xFFD97724), // 9  Amber Signal
  Color(0xFFD8572A), // 10 Burnt Vermilion
  Color(0xFFC84B31), // 11 Kiln Terracotta
  Color(0xFFD43F52), // 12 Carmine Red
  Color(0xFFC43E6B), // 13 Damask Rose
  Color(0xFFB8458B), // 14 Mulberry
  Color(0xFF8E4EC6), // 15 Iris Violet
  Color(0xFF6B5CE7), // 16 Indigo Ink
  Color(0xFF5264D6), // 17 Periwinkle
  Color(0xFF3B8296), // 18 Baltic Slate
  Color(0xFF5A8F7B), // 19 Sage Mineral
  Color(0xFFA66D4F), // 20 Sienna Bronze
  Color(0xFF9E5A63), // 21 Dusty Mauve
  Color(0xFF738294), // 22 Brushed Pewter
  Color(0xFF85858F), // 23 Raw Titanium
];

/// Human-readable accent names matching [kLbAccents] 1:1.
const List<String> kLbAccentNames = <String>[
  'Bridge Cobalt',
  'Fjord Steel',
  'Aegean Blue',
  'Deep Petrol',
  'Verdigris',
  'Alpine Pine',
  'Moss Leaf',
  'Olive Citron',
  'Brass Ochre',
  'Amber Signal',
  'Burnt Vermilion',
  'Kiln Terracotta',
  'Carmine Red',
  'Damask Rose',
  'Mulberry',
  'Iris Violet',
  'Indigo Ink',
  'Periwinkle',
  'Baltic Slate',
  'Sage Mineral',
  'Sienna Bronze',
  'Dusty Mauve',
  'Brushed Pewter',
  'Raw Titanium',
];

/// Crisp architectural corner radii: chip 6, button/input 8, plate 12, hero 14, dialog 16.
abstract final class LbRadius {
  static const double chip = 6;
  static const double sm = 8; // buttons, inputs, small tiles
  static const double md = 12; // matte plates & cards
  static const double lg = 14; // hero plate
  static const double xl = 16; // dialogs & modals

  /// Tile corner radius = side * 0.22 (matches logo.png container ratio).
  static double tile(double size) => (size * 0.22).clamp(6.0, 20.0);
}

/// Builds a crisp architectural rounded border (true geometric radius).
ShapeBorder lbSquircleShape(double radius, {BorderSide side = BorderSide.none}) {
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: side,
  );
}

/// Builds a matching squircle [Path] for [ClipPath] (zero `ClipRRect(antiAliasWithSaveLayer)`).
Path lbSquirclePath(Rect rect, double radius) {
  return lbSquircleShape(radius).getOuterPath(rect);
}

/// Logical cut size enum retained ONLY for internal API compatibility;
/// mapped strictly to squircle radii (zero 45° chamfered corners exist).
enum LbCutSize { none, sm, md, lg, xl }

/// Motion tokens (§7.3).
abstract final class LbMotion {
  static const Duration instant = Duration(milliseconds: 90);
  static const Duration quick = Duration(milliseconds: 120);
  static const Duration base = Duration(milliseconds: 240);
  static const Duration themeSwitch = Duration(milliseconds: 320);
  static const Duration slow = Duration(milliseconds: 420);
  static const Duration hero = Duration(milliseconds: 700);
  static const Duration startup = Duration(milliseconds: 2000);
  static const Curve ease = Curves.easeOutQuart;

  /// Entry pop spring: mass 1, stiffness 380, damping 26 (overshoot <= 4%).
  static const SpringDescription popSpring = SpringDescription(
    mass: 1.0,
    stiffness: 380.0,
    damping: 26.0,
  );

  /// Crisp button release spring (§10): mass 1, stiffness 520, damping 26.
  static const SpringDescription pressSpring = SpringDescription(
    mass: 1.0,
    stiffness: 520.0,
    damping: 26.0,
  );
}

/// Spacing scale.
abstract final class LbSpace {
  static const double s2 = 2;
  static const double s4 = 4;
  static const double s6 = 6;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
  static const double s48 = 48;

  static double pagePad(double width) {
    if (width >= 1200) return 24;
    if (width >= 760) return 18;
    return 14;
  }
}

/// Relative luminance (WCAG 2.1).
double lbRelativeLuminance(Color c) {
  double lin(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

/// Contrast ratio (1.0 .. 21.0) between two opaque colors.
double lbContrastRatio(Color a, Color b) {
  final l1 = lbRelativeLuminance(a);
  final l2 = lbRelativeLuminance(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

/// Composites translucent [fg] over opaque [bg].
Color lbCompositeOver(Color fg, Color bg) => Color.alphaBlend(fg, bg);

/// Returns the higher-contrast foreground ink (`#111114` vs `#FFFFFF`) on [bg].
Color lbBestOnColor(Color bg) {
  const darkInk = Color(0xFF111114);
  const lightInk = Color(0xFFFFFFFF);
  return lbContrastRatio(bg, darkInk) >= lbContrastRatio(bg, lightInk)
      ? darkInk
      : lightInk;
}

/// Pixel-crisp 1px hairline width.
double lbHairlineWidth(BuildContext context) {
  final dpr = MediaQuery.devicePixelRatioOf(context);
  return dpr >= 1.5 ? (1.0 / dpr).clamp(0.5, 1.0) : 1.0;
}

/// Formats a color as `#RRGGBB`.
String lbColorToHex(Color c) {
  final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
  final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
  final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
  return '#${(r + g + b).toUpperCase()}';
}

/// Parses `#RRGGBB` or `RRGGBB` into an opaque [Color], or returns null.
Color? lbParseHexColor(String raw) {
  final hex = raw.trim().replaceAll('#', '');
  if (hex.length != 6) return null;
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) return null;
  return Color(0xFF000000 | parsed);
}

/// Derives theme-calibrated accent + onAccent + soft tint against opaque matte plates.
///
/// - Canonical Bridge Cobalt (`#3370E0`): Dark tone 66, Light tone 40, AMOLED tone 64.
/// - Preserves chosen hue & chroma without muddying warm pigments or washing reds pink.
/// - Adjusts tone ONLY as needed to guarantee WCAG AA >= 4.5:1 on both `plate` and `onAccent`.
({Color accent, Color onAccent, Color accentSoft}) lbDeriveAccent({
  required Color seed,
  required Brightness brightness,
  required bool isAmoled,
}) {
  final isLight = brightness == Brightness.light;
  final hct = Hct.fromInt(seed.toARGB32());
  final hue = hct.hue;
  final chroma = hct.chroma;
  final isDefaultCobalt =
      (seed.toARGB32() & 0xFFFFFF) == (kLbDefaultAccent.toARGB32() & 0xFFFFFF);

  final Color plateBg = isLight
      ? const Color(0xFFFFFFFF)
      : (isAmoled ? const Color(0xFF0B0B0D) : const Color(0xFF1B1B1F));

  if (isLight) {
    double tone = isDefaultCobalt ? 40.0 : hct.tone.clamp(34.0, 46.0);
    var c = Color(Hct.from(hue, chroma, tone).toInt());
    while ((lbContrastRatio(c, plateBg) < 4.65 ||
            lbContrastRatio(lbBestOnColor(c), c) < 4.65) &&
        tone > 18.0) {
      tone -= 1.0;
      c = Color(Hct.from(hue, chroma, tone).toInt());
    }
    return (
      accent: c,
      onAccent: lbBestOnColor(c),
      accentSoft: c.withValues(alpha: 0.10),
    );
  }

  double tone = isDefaultCobalt
      ? (isAmoled ? 64.0 : 66.0)
      : hct.tone.clamp(isAmoled ? 62.0 : 64.0, 74.0);
  var c = Color(Hct.from(hue, chroma, tone).toInt());
  while ((lbContrastRatio(c, plateBg) < 4.65 ||
          lbContrastRatio(lbBestOnColor(c), c) < 4.65) &&
      tone < 88.0) {
    tone += 1.0;
    c = Color(Hct.from(hue, chroma, tone).toInt());
  }
  return (
    accent: c,
    onAccent: lbBestOnColor(c),
    accentSoft: c.withValues(alpha: isAmoled ? 0.16 : 0.14),
  );
}

/// Complete Glass Shield [ThemeExtension] (§5, §6).
@immutable
class LbTokens extends ThemeExtension<LbTokens> {
  final LbThemeKind kind;
  final bool liteMode;
  final bool reduceMotion;
  final Color seedAccent;

  // Surfaces (§5.2)
  final Color canvas;
  final Color sidebar;
  final Color plate;
  final Color plateTop;
  final Color plateBottom;
  final Color raised;
  final Color overlay;

  // Glass Shield tokens (§5.2, §6.1, §6.2)
  final Color glassTop;
  final Color glassBottom;
  final Color glassStrong;
  final Color glassBorderTopLeft;
  final Color glassBorderMid;
  final Color glassBorderBottomRight;
  final Color glassInnerTopLine;
  final Color glassInnerSheen;
  final Color glassSpotlight;
  final Color glassHoverFill;
  final Color glassHoverEdge;

  // Aurora backdrop blob colors (§6.1)
  final Color auroraPrimary;
  final Color auroraWarm;
  final Color auroraCool;

  // Rims & Hairlines
  final Color rim;
  final Color hairline;
  final Color hairlineStrong;
  final Color litEdge;

  // Inks (§5.2)
  final Color ink;
  final Color inkMuted;
  final Color inkFaint;

  // Accents & Semantics
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color accentLightLine;
  final Color success;
  final Color warn;
  final Color warnBg;
  final Color warnInk;
  final Color danger;

  // Shadows (Light glass plates get 2-layer soft shadow; overlays get single soft shadow)
  final List<BoxShadow> plateShadow;
  final List<BoxShadow> overlayShadow;

  const LbTokens({
    required this.kind,
    required this.liteMode,
    required this.reduceMotion,
    required this.seedAccent,
    required this.canvas,
    required this.sidebar,
    required this.plate,
    required this.plateTop,
    required this.plateBottom,
    required this.raised,
    required this.overlay,
    required this.glassTop,
    required this.glassBottom,
    required this.glassStrong,
    required this.glassBorderTopLeft,
    required this.glassBorderMid,
    required this.glassBorderBottomRight,
    required this.glassInnerTopLine,
    required this.glassInnerSheen,
    required this.glassSpotlight,
    required this.glassHoverFill,
    required this.glassHoverEdge,
    required this.auroraPrimary,
    required this.auroraWarm,
    required this.auroraCool,
    required this.rim,
    required this.hairline,
    required this.hairlineStrong,
    required this.litEdge,
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.accentLightLine,
    required this.success,
    required this.warn,
    required this.warnBg,
    required this.warnInk,
    required this.danger,
    required this.plateShadow,
    required this.overlayShadow,
  });

  bool get isDark => kind != LbThemeKind.light;
  bool get isLight => kind == LbThemeKind.light;
  bool get isAmoled => kind == LbThemeKind.amoled;
  bool get disableEffects => liteMode || reduceMotion;

  Duration dur(Duration d) => disableEffects ? Duration.zero : d;

  // -------------------------------------------------------------------------
  // Token-owned utility colors (eliminates all Color(0x...) / Colors.* outside tokens)
  // -------------------------------------------------------------------------

  Color get transparent => const Color(0x00000000);
  Color get pureWhite => const Color(0xFFFFFFFF);
  Color get pureBlack => const Color(0xFF000000);
  Color get scrim => const Color(0xFF000000).withValues(alpha: isLight ? 0.36 : 0.62);
  Color get windowCloseRed => const Color(0xFFE81123);
  Color get qrSurface => const Color(0xFFFFFFFF);
  Color get qrInk => const Color(0xFF0B1220);

  /// Full 360° hue spectrum stops for the Custom Accent Studio HSB slider.
  List<Color> get hueSpectrum => const <Color>[
        Color(0xFFFF3B30),
        Color(0xFFFFCC00),
        Color(0xFF34C759),
        Color(0xFF00C7BE),
        Color(0xFF007AFF),
        Color(0xFFAF52DE),
        Color(0xFFFF3B30),
      ];

  /// Semantic file-category hues derived cleanly inside the token file.
  Color fileCategoryColor(String category) {
    final dark = isDark;
    return switch (category) {
      'document' => accent,
      'image' => dark ? const Color(0xFF42C4B6) : const Color(0xFF0E877A),
      'video' => dark ? const Color(0xFF9B8BF4) : const Color(0xFF5D4DC4),
      'audio' => dark ? const Color(0xFFE57FA3) : const Color(0xFFB53D69),
      'archive' => warn,
      'code' => success,
      _ => inkMuted,
    };
  }

  /// Offline logo container & metallic fallback colors.
  List<Color> get offlineLogoBg => const [Color(0xFF161A22), Color(0xFF0A0D13)];
  (Color top, Color mid, Color bottom) get offlineLogoSilver => (
        const Color(0xFF8B95A5),
        const Color(0xFF6B7585),
        const Color(0xFF4F5866),
      );

  /// Exact miniature window preview colors for Appearance theme cards.
  ({Color canvas, Color sidebar, Color plate, Color ink, Color border, Color aurora})
      themePreviewPalette(LbThemeKind target) {
    final t = LbTokens.fromAccent(
      seedAccent,
      target == LbThemeKind.light ? Brightness.light : Brightness.dark,
      isAmoled: target == LbThemeKind.amoled,
    );
    return (
      canvas: t.canvas,
      sidebar: t.sidebar,
      plate: t.plate,
      ink: t.ink,
      border: t.rim,
      aurora: const Color(0x00000000),
    );
  }

  // -------------------------------------------------------------------------
  // Matte Surface Gradients & Neutral Borders
  // -------------------------------------------------------------------------

  /// Solid matte plate fill expressed as a flat LinearGradient for compatibility.
  LinearGradient get glassGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [plate, plate],
      );

  /// Backward-compatible alias returning null (surfaces are solid opaque matte).
  LinearGradient? get plateGradient => null;

  /// Crisp uniform neutral border gradient (zero diagonal glow tint).
  LinearGradient glassBorderGradient({bool hovered = false, bool highlighted = false}) {
    final c = (highlighted || hovered) ? hairlineStrong : hairline;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [c, c],
    );
  }

  /// Primary matte button gradient (micro-subtle depth, zero glossy sheen).
  LinearGradient primaryButtonGradient([Color? customAccent]) {
    final base = customAccent ?? accent;
    final bottom = Color.lerp(base, const Color(0xFF000000), 0.04)!;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [base, bottom],
    );
  }

  /// Compatibility alias routing button calls to solid matte primary fill.
  LinearGradient metal([Color? customAccent]) => primaryButtonGradient(customAccent);

  /// Foreground ink guaranteed >= 4.5:1 over [primaryButtonGradient].
  Color metalOnColor([Color? customAccent]) {
    if (customAccent == null) return onAccent;
    final g = primaryButtonGradient(customAccent);
    final mid = Color.lerp(g.colors.first, g.colors.last, 0.5)!;
    return lbBestOnColor(mid);
  }

  /// Subtle edge constants (disabled glare on matte surfaces).
  Color get buttonTopEdge => const Color(0x00000000);
  Color get buttonFoot => const Color(0xFF000000).withValues(alpha: isLight ? 0.14 : 0.20);
  Color get buttonSheen => const Color(0x00000000);
  Color get buttonSpotlight => const Color(0x00000000);

  /// Disabled hero radial glow (pure opaque matte surfaces).
  RadialGradient? get heroSpotlight => null;

  /// Canonical factory: derives EVERY matte architectural token from [accent] and [brightness].
  factory LbTokens.fromAccent(
    Color accent,
    Brightness brightness, {
    bool isAmoled = false,
    bool liteMode = false,
    bool reduceMotion = false,
  }) {
    final effectiveAmoled = brightness == Brightness.dark && isAmoled;
    final kind = brightness == Brightness.light
        ? LbThemeKind.light
        : (effectiveAmoled ? LbThemeKind.amoled : LbThemeKind.dark);

    final derived = lbDeriveAccent(
      seed: accent,
      brightness: brightness,
      isAmoled: effectiveAmoled,
    );

    const white = Color(0xFFFFFFFF);
    const black = Color(0xFF000000);
    const clear = Color(0x00000000);

    switch (kind) {
      case LbThemeKind.dark:
        // Graphite Dark — true neutral charcoal grays harmonizing with ALL 24 pigments
        const canvas = Color(0xFF141416);
        const sidebar = Color(0xFF101012);
        const plate = Color(0xFF1B1B1F);
        const raised = Color(0xFF242429);
        const overlay = Color(0xFF202025);
        final hairline = white.withValues(alpha: 0.075);
        final rim = white.withValues(alpha: 0.125);
        final hairlineStrong = white.withValues(alpha: 0.18);

        return LbTokens(
          kind: kind,
          liteMode: liteMode,
          reduceMotion: reduceMotion,
          seedAccent: accent,
          canvas: canvas,
          sidebar: sidebar,
          plate: plate,
          plateTop: plate,
          plateBottom: plate,
          raised: raised,
          overlay: overlay,
          glassTop: plate,
          glassBottom: plate,
          glassStrong: overlay,
          glassBorderTopLeft: hairline,
          glassBorderMid: hairline,
          glassBorderBottomRight: hairline,
          glassInnerTopLine: white.withValues(alpha: 0.04),
          glassInnerSheen: clear,
          glassSpotlight: clear,
          glassHoverFill: white.withValues(alpha: 0.04),
          glassHoverEdge: white.withValues(alpha: 0.20),
          auroraPrimary: clear,
          auroraWarm: clear,
          auroraCool: clear,
          rim: rim,
          hairline: hairline,
          hairlineStrong: hairlineStrong,
          litEdge: white.withValues(alpha: 0.045),
          ink: const Color(0xFFF3F3F5),
          inkMuted: const Color(0xFFA3A3AE),
          inkFaint: const Color(0xFF767682),
          accent: derived.accent,
          onAccent: derived.onAccent,
          accentSoft: derived.accentSoft,
          accentLightLine: derived.accent.withValues(alpha: 0.34),
          success: const Color(0xFF34C78A),
          warn: const Color(0xFFE8A838),
          warnBg: const Color(0xFF261E10),
          warnInk: const Color(0xFFE8A838),
          danger: const Color(0xFFF06A72),
          plateShadow: const [],
          overlayShadow: liteMode
              ? const []
              : [
                  BoxShadow(
                    color: black.withValues(alpha: 0.45),
                    offset: const Offset(0, 14),
                    blurRadius: 36,
                    spreadRadius: -10,
                  ),
                ],
        );

      case LbThemeKind.light:
        // Studio Stone — warm neutral alabaster canvas + crisp white cards
        const canvas = Color(0xFFF3F3F0);
        const sidebar = Color(0xFFEAEAE5);
        const plate = Color(0xFFFFFFFF);
        const raised = Color(0xFFF6F6F3);
        const overlay = Color(0xFFFFFFFF);
        const darkInk = Color(0xFF141417);
        final hairline = darkInk.withValues(alpha: 0.085);
        final rim = darkInk.withValues(alpha: 0.13);
        final hairlineStrong = darkInk.withValues(alpha: 0.20);

        return LbTokens(
          kind: kind,
          liteMode: liteMode,
          reduceMotion: reduceMotion,
          seedAccent: accent,
          canvas: canvas,
          sidebar: sidebar,
          plate: plate,
          plateTop: plate,
          plateBottom: plate,
          raised: raised,
          overlay: overlay,
          glassTop: plate,
          glassBottom: plate,
          glassStrong: overlay,
          glassBorderTopLeft: hairline,
          glassBorderMid: hairline,
          glassBorderBottomRight: hairline,
          glassInnerTopLine: clear,
          glassInnerSheen: clear,
          glassSpotlight: clear,
          glassHoverFill: darkInk.withValues(alpha: 0.035),
          glassHoverEdge: darkInk.withValues(alpha: 0.20),
          auroraPrimary: clear,
          auroraWarm: clear,
          auroraCool: clear,
          rim: rim,
          hairline: hairline,
          hairlineStrong: hairlineStrong,
          litEdge: white.withValues(alpha: 0.90),
          ink: darkInk,
          inkMuted: const Color(0xFF52525B),
          inkFaint: const Color(0xFF71717A),
          accent: derived.accent,
          onAccent: derived.onAccent,
          accentSoft: derived.accentSoft,
          accentLightLine: derived.accent.withValues(alpha: 0.36),
          success: const Color(0xFF158055),
          warn: const Color(0xFFA16207),
          warnBg: const Color(0xFFFEF7E6),
          warnInk: const Color(0xFF854D0E),
          danger: const Color(0xFFC82838),
          plateShadow: liteMode
              ? const []
              : [
                  BoxShadow(
                    color: darkInk.withValues(alpha: 0.04),
                    offset: const Offset(0, 1),
                    blurRadius: 3,
                    spreadRadius: 0,
                  ),
                  BoxShadow(
                    color: darkInk.withValues(alpha: 0.045),
                    offset: const Offset(0, 6),
                    blurRadius: 16,
                    spreadRadius: -6,
                  ),
                ],
          overlayShadow: liteMode
              ? const []
              : [
                  BoxShadow(
                    color: darkInk.withValues(alpha: 0.14),
                    offset: const Offset(0, 14),
                    blurRadius: 36,
                    spreadRadius: -10,
                  ),
                ],
        );

      case LbThemeKind.amoled:
        // Carbon Black — true #000000 canvas + neutral titanium hairlines (zero neon!)
        const canvas = Color(0xFF000000);
        const plate = Color(0xFF0B0B0D);
        const raised = Color(0xFF141417);
        const overlay = Color(0xFF121215);
        final hairline = white.withValues(alpha: 0.10);
        final rim = white.withValues(alpha: 0.16);
        final hairlineStrong = white.withValues(alpha: 0.22);

        return LbTokens(
          kind: kind,
          liteMode: liteMode,
          reduceMotion: reduceMotion,
          seedAccent: accent,
          canvas: canvas,
          sidebar: canvas,
          plate: plate,
          plateTop: plate,
          plateBottom: plate,
          raised: raised,
          overlay: overlay,
          glassTop: plate,
          glassBottom: plate,
          glassStrong: overlay,
          glassBorderTopLeft: hairline,
          glassBorderMid: hairline,
          glassBorderBottomRight: hairline,
          glassInnerTopLine: clear,
          glassInnerSheen: clear,
          glassSpotlight: clear,
          glassHoverFill: white.withValues(alpha: 0.045),
          glassHoverEdge: white.withValues(alpha: 0.22),
          auroraPrimary: clear,
          auroraWarm: clear,
          auroraCool: clear,
          rim: rim,
          hairline: hairline,
          hairlineStrong: hairlineStrong,
          litEdge: white.withValues(alpha: 0.05),
          ink: const Color(0xFFF5F5F7),
          inkMuted: const Color(0xFFA1A1AA),
          inkFaint: const Color(0xFF75757F),
          accent: derived.accent,
          onAccent: derived.onAccent,
          accentSoft: derived.accentSoft,
          accentLightLine: derived.accent.withValues(alpha: 0.45),
          success: const Color(0xFF34C78A),
          warn: const Color(0xFFE8A838),
          warnBg: const Color(0xFF1D1609),
          warnInk: const Color(0xFFE8A838),
          danger: const Color(0xFFF06A72),
          plateShadow: const [],
          overlayShadow: const [],
        );
    }
  }

  /// Convenience factory preserving existing named-parameter call sites.
  factory LbTokens.from({
    required Brightness brightness,
    required Color seedAccent,
    bool isAmoled = false,
    bool liteMode = false,
    bool reduceMotion = false,
  }) =>
      LbTokens.fromAccent(
        seedAccent,
        brightness,
        isAmoled: isAmoled,
        liteMode: liteMode,
        reduceMotion: reduceMotion,
      );

  static LbTokens of(BuildContext context) {
    final ext = Theme.of(context).extension<LbTokens>();
    if (ext != null) return ext;
    final b = Theme.of(context).brightness;
    return LbTokens.fromAccent(kLbDefaultAccent, b);
  }

  // -------------------------------------------------------------------------
  // Typography Roles — Onest (UI / Display / Wordmark) + JetBrainsMono (data)
  // -------------------------------------------------------------------------

  static const _uiFallback = <String>['Segoe UI', 'Roboto', 'sans-serif'];
  static const _monoFallback = <String>['Consolas', 'monospace'];

  TextStyle get displayXl => TextStyle(
        fontFamily: 'Onest',
        fontFamilyFallback: _uiFallback,
        fontSize: 27,
        fontWeight: FontWeight.w700,
        height: 1.12,
        letterSpacing: -0.65,
        color: ink,
      );

  TextStyle get displayL => TextStyle(
        fontFamily: 'Onest',
        fontFamilyFallback: _uiFallback,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.16,
        letterSpacing: -0.40,
        color: ink,
      );

  TextStyle get wordmark => TextStyle(
        fontFamily: 'Onest',
        fontFamilyFallback: _uiFallback,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        height: 1.1,
        letterSpacing: -0.25,
        color: ink,
      );

  TextStyle get title => TextStyle(
        fontFamily: 'Onest',
        fontFamilyFallback: _uiFallback,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.24,
        letterSpacing: -0.30,
        color: ink,
      );

  TextStyle get section => TextStyle(
        fontFamily: 'Onest',
        fontFamilyFallback: _uiFallback,
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: -0.15,
        color: ink,
      );

  TextStyle get body => TextStyle(
        fontFamily: 'Onest',
        fontFamilyFallback: _uiFallback,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: ink,
      );

  TextStyle get bodyMedium => TextStyle(
        fontFamily: 'Onest',
        fontFamilyFallback: _uiFallback,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: ink,
      );

  TextStyle get bodyS => TextStyle(
        fontFamily: 'Onest',
        fontFamilyFallback: _uiFallback,
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: inkMuted,
      );

  TextStyle get caption => TextStyle(
        fontFamily: 'Onest',
        fontFamilyFallback: _uiFallback,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: inkFaint,
      );

  TextStyle get labelCaps => TextStyle(
        fontFamily: 'Onest',
        fontFamilyFallback: _uiFallback,
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        height: 1.25,
        letterSpacing: 0.12,
        color: inkMuted,
      );

  TextStyle get monoM => TextStyle(
        fontFamily: 'JetBrainsMono',
        fontFamilyFallback: _monoFallback,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.3,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: ink,
      );

  TextStyle get monoS => TextStyle(
        fontFamily: 'JetBrainsMono',
        fontFamilyFallback: _monoFallback,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.3,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: inkMuted,
      );

  @override
  LbTokens copyWith({
    LbThemeKind? kind,
    bool? liteMode,
    bool? reduceMotion,
    Color? seedAccent,
    Color? canvas,
    Color? sidebar,
    Color? plate,
    Color? plateTop,
    Color? plateBottom,
    Color? raised,
    Color? overlay,
    Color? glassTop,
    Color? glassBottom,
    Color? glassStrong,
    Color? glassBorderTopLeft,
    Color? glassBorderMid,
    Color? glassBorderBottomRight,
    Color? glassInnerTopLine,
    Color? glassInnerSheen,
    Color? glassSpotlight,
    Color? glassHoverFill,
    Color? glassHoverEdge,
    Color? auroraPrimary,
    Color? auroraWarm,
    Color? auroraCool,
    Color? rim,
    Color? hairline,
    Color? hairlineStrong,
    Color? litEdge,
    Color? ink,
    Color? inkMuted,
    Color? inkFaint,
    Color? accent,
    Color? onAccent,
    Color? accentSoft,
    Color? accentLightLine,
    Color? success,
    Color? warn,
    Color? warnBg,
    Color? warnInk,
    Color? danger,
    List<BoxShadow>? plateShadow,
    List<BoxShadow>? overlayShadow,
  }) {
    return LbTokens(
      kind: kind ?? this.kind,
      liteMode: liteMode ?? this.liteMode,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      seedAccent: seedAccent ?? this.seedAccent,
      canvas: canvas ?? this.canvas,
      sidebar: sidebar ?? this.sidebar,
      plate: plate ?? this.plate,
      plateTop: plateTop ?? this.plateTop,
      plateBottom: plateBottom ?? this.plateBottom,
      raised: raised ?? this.raised,
      overlay: overlay ?? this.overlay,
      glassTop: glassTop ?? this.glassTop,
      glassBottom: glassBottom ?? this.glassBottom,
      glassStrong: glassStrong ?? this.glassStrong,
      glassBorderTopLeft: glassBorderTopLeft ?? this.glassBorderTopLeft,
      glassBorderMid: glassBorderMid ?? this.glassBorderMid,
      glassBorderBottomRight: glassBorderBottomRight ?? this.glassBorderBottomRight,
      glassInnerTopLine: glassInnerTopLine ?? this.glassInnerTopLine,
      glassInnerSheen: glassInnerSheen ?? this.glassInnerSheen,
      glassSpotlight: glassSpotlight ?? this.glassSpotlight,
      glassHoverFill: glassHoverFill ?? this.glassHoverFill,
      glassHoverEdge: glassHoverEdge ?? this.glassHoverEdge,
      auroraPrimary: auroraPrimary ?? this.auroraPrimary,
      auroraWarm: auroraWarm ?? this.auroraWarm,
      auroraCool: auroraCool ?? this.auroraCool,
      rim: rim ?? this.rim,
      hairline: hairline ?? this.hairline,
      hairlineStrong: hairlineStrong ?? this.hairlineStrong,
      litEdge: litEdge ?? this.litEdge,
      ink: ink ?? this.ink,
      inkMuted: inkMuted ?? this.inkMuted,
      inkFaint: inkFaint ?? this.inkFaint,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentSoft: accentSoft ?? this.accentSoft,
      accentLightLine: accentLightLine ?? this.accentLightLine,
      success: success ?? this.success,
      warn: warn ?? this.warn,
      warnBg: warnBg ?? this.warnBg,
      warnInk: warnInk ?? this.warnInk,
      danger: danger ?? this.danger,
      plateShadow: plateShadow ?? this.plateShadow,
      overlayShadow: overlayShadow ?? this.overlayShadow,
    );
  }

  @override
  LbTokens lerp(ThemeExtension<LbTokens>? other, double t) {
    if (other is! LbTokens) return this;
    return LbTokens(
      kind: t < 0.5 ? kind : other.kind,
      liteMode: t < 0.5 ? liteMode : other.liteMode,
      reduceMotion: t < 0.5 ? reduceMotion : other.reduceMotion,
      seedAccent: Color.lerp(seedAccent, other.seedAccent, t)!,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      plate: Color.lerp(plate, other.plate, t)!,
      plateTop: Color.lerp(plateTop, other.plateTop, t)!,
      plateBottom: Color.lerp(plateBottom, other.plateBottom, t)!,
      raised: Color.lerp(raised, other.raised, t)!,
      overlay: Color.lerp(overlay, other.overlay, t)!,
      glassTop: Color.lerp(glassTop, other.glassTop, t)!,
      glassBottom: Color.lerp(glassBottom, other.glassBottom, t)!,
      glassStrong: Color.lerp(glassStrong, other.glassStrong, t)!,
      glassBorderTopLeft: Color.lerp(glassBorderTopLeft, other.glassBorderTopLeft, t)!,
      glassBorderMid: Color.lerp(glassBorderMid, other.glassBorderMid, t)!,
      glassBorderBottomRight: Color.lerp(glassBorderBottomRight, other.glassBorderBottomRight, t)!,
      glassInnerTopLine: Color.lerp(glassInnerTopLine, other.glassInnerTopLine, t)!,
      glassInnerSheen: Color.lerp(glassInnerSheen, other.glassInnerSheen, t)!,
      glassSpotlight: Color.lerp(glassSpotlight, other.glassSpotlight, t)!,
      glassHoverFill: Color.lerp(glassHoverFill, other.glassHoverFill, t)!,
      glassHoverEdge: Color.lerp(glassHoverEdge, other.glassHoverEdge, t)!,
      auroraPrimary: Color.lerp(auroraPrimary, other.auroraPrimary, t)!,
      auroraWarm: Color.lerp(auroraWarm, other.auroraWarm, t)!,
      auroraCool: Color.lerp(auroraCool, other.auroraCool, t)!,
      rim: Color.lerp(rim, other.rim, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      hairlineStrong: Color.lerp(hairlineStrong, other.hairlineStrong, t)!,
      litEdge: Color.lerp(litEdge, other.litEdge, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      inkFaint: Color.lerp(inkFaint, other.inkFaint, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accentLightLine: Color.lerp(accentLightLine, other.accentLightLine, t)!,
      success: Color.lerp(success, other.success, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      warnBg: Color.lerp(warnBg, other.warnBg, t)!,
      warnInk: Color.lerp(warnInk, other.warnInk, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      plateShadow: BoxShadow.lerpList(plateShadow, other.plateShadow, t) ?? const [],
      overlayShadow: BoxShadow.lerpList(overlayShadow, other.overlayShadow, t) ?? const [],
    );
  }
}

/// Builds a complete Flutter [ThemeData] powered by Glass Shield [LbTokens] (§5.1).
ThemeData buildLbThemeData(LbTokens t) {
  final brightness = t.isLight ? Brightness.light : Brightness.dark;
  final cs = ColorScheme(
    brightness: brightness,
    primary: t.accent,
    onPrimary: t.onAccent,
    secondary: t.accent,
    onSecondary: t.onAccent,
    error: t.danger,
    onError: lbBestOnColor(t.danger),
    surface: t.plate,
    onSurface: t.ink,
    surfaceContainerLowest: t.canvas,
    surfaceContainerLow: t.sidebar,
    surfaceContainer: t.plate,
    surfaceContainerHigh: t.raised,
    surfaceContainerHighest: t.overlay,
    outline: t.rim,
    outlineVariant: t.hairline,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: cs,
    fontFamily: 'Onest',
    fontFamilyFallback: const ['Segoe UI', 'Roboto', 'sans-serif'],
    scaffoldBackgroundColor: t.canvas,
    canvasColor: t.canvas,
    dividerColor: t.hairline,
    hoverColor: t.accent.withValues(alpha: 0.06),
    splashColor: t.accent.withValues(alpha: 0.10),
    highlightColor: t.transparent,
    focusColor: t.accent.withValues(alpha: 0.22),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: t.accent,
      selectionColor: t.accent.withValues(alpha: 0.30),
      selectionHandleColor: t.accent,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.all(5),
      radius: const Radius.circular(3),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.dragged)) {
          return t.accent.withValues(alpha: 0.72);
        }
        return Color.lerp(t.rim, t.accent, 0.40)!.withValues(alpha: 0.55);
      }),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 340),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      textStyle: t.caption.copyWith(color: t.ink, fontWeight: FontWeight.w500),
      decoration: ShapeDecoration(
        color: t.glassStrong,
        shape: lbSquircleShape(LbRadius.chip, side: BorderSide(color: t.rim)),
      ),
    ),
    extensions: <ThemeExtension<dynamic>>[t],
  );
}
