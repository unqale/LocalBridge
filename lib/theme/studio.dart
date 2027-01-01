import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../ui/foundation/lb_tokens.dart';

import 'dart:async';

@immutable
class Studio {
  static const madium = Studio._(
    'madium',
    0,
    'Onyx',
    0x0c0d10,
    0xf1f3f6,
    0x373940,
  );
  static const obsidian = Studio._(
    'obsidian',
    1,
    'Obsidian',
    0x09090c,
    0xefeff3,
    0xb8bac8,
  );
  static const pearl = Studio._(
    'pearl',
    2,
    'Pearl',
    0xf3f2f8,
    0x19191c,
    0x9897ab,
  );
  static const aurora = Studio._(
    'aurora',
    3,
    'Aurora',
    0x03151d,
    0x43e8bb,
    0x3832bf,
  );
  static const ember = Studio._(
    'ember',
    4,
    'Ember',
    0x1a0803,
    0xff913c,
    0xff4100,
  );
  static const silk = Studio._('silk', 5, 'Silk', 0x150e29, 0xffbde2, 0x864bd3);
  static const nebula = Studio._(
    'nebula',
    6,
    'Nebula',
    0x11091e,
    0xff86bd,
    0x8918ac,
  );
  static const lava = Studio._(
    'lava',
    7,
    'Lava Lamp',
    0x210823,
    0xff9d43,
    0xfd2047,
  );
  static const lagoon = Studio._(
    'lagoon',
    8,
    'Lagoon',
    0x04252b,
    0x51e8d9,
    0x008eae,
  );
  static const borealis = Studio._(
    'borealis',
    9,
    'Borealis',
    0x0c1226,
    0x45efad,
    0x6335bb,
  );
  static const glass = Studio._('glass', 10, 'Glass', 0x090a0c, 0xe8ecf2);
  static const classic = Studio._('classic', 11, 'Carbon', 0x0c0c0c, 0xffffff);
  static const graphite = Studio._(
    'graphite',
    12,
    'Graphite',
    0x1c1c1d,
    0xfafafa,
  );
  static const midnight = Studio._(
    'midnight',
    13,
    'Midnight',
    0x0d1117,
    0x539bf5,
  );
  static const mocha = Studio._(
    'mocha',
    14,
    'Catppuccin Mocha',
    0x1e1e2e,
    0xcba6f7,
  );
  static const latte = Studio._(
    'latte',
    15,
    'Catppuccin Latte',
    0xeff1f5,
    0x8839ef,
  );
  static const tokyo = Studio._('tokyo', 16, 'Tokyo Night', 0x1a1b26, 0x7aa2f7);
  static const gruvbox = Studio._(
    'gruvbox',
    17,
    'Gruvbox Dark',
    0x212221,
    0xfabd2f,
  );
  static const dracula = Studio._('dracula', 18, 'Dracula', 0x21222c, 0xbd93f9);
  static const kanagawa = Studio._(
    'kanagawa',
    19,
    'Kanagawa',
    0x1f1f28,
    0x7e9cd8,
  );
  static const everforest = Studio._(
    'everforest',
    20,
    'Everforest',
    0x232a2e,
    0xa7c080,
  );
  static const vesper = Studio._('vesper', 21, 'Vesper', 0x101010, 0xffc799);
  static const nord = Studio._('nord', 22, 'Nord', 0x2e3440, 0x88c0d0);
  static const rose = Studio._('rose', 23, 'Rosé', 0x191724, 0xebbcba);
  static const values = [
    madium,
    obsidian,
    pearl,
    aurora,
    ember,
    silk,
    nebula,
    lava,
    lagoon,
    borealis,
    glass,
    classic,
    graphite,
    midnight,
    mocha,
    latte,
    tokyo,
    gruvbox,
    dracula,
    kanagawa,
    everforest,
    vesper,
    nord,
    rose,
  ];
  final String name;
  final int index;
  final double speed;
  final double strength;
  const Studio._(
    this.name,
    this.index,
    this.label,
    this.base,
    this.tint, [
    this.band,
    this.speed = 1,
    this.strength = .36,
  ]);

  static String hex(int value) =>
      '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  Map<String, dynamic> toJson() => {
    'name': label,
    'bg': hex(base),
    'accent': hex(tint),
    if (band != null) 'band': hex(band!),
    'effect': values[index].name,
    'speed': speed,
    'strength': strength,
  };

  factory Studio.custom(Map data) {
    final title = data['name'];
    if (title is! String ||
        title.trim().isEmpty ||
        title.length > 32 ||
        RegExp(r'[\x00-\x1f]').hasMatch(title)) {
      throw const FormatException();
    }
    final effect = values.firstWhere(
      (v) => v.name == data['effect'],
      orElse: () => classic,
    );
    int color(dynamic value) {
      if (value is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
        throw const FormatException();
      }
      return int.parse(value.substring(1), radix: 16);
    }

    double number(String key, double fallback, double min, double max) {
      final n = data[key];
      if (n == null) return fallback;
      if (n is! num || !n.isFinite) throw const FormatException();
      return n.toDouble().clamp(min, max);
    }

    final bg = color(data['bg']);
    final light = Color(0xff000000 | bg).computeLuminance() > .35;
    final style = effect.band == null ? classic : effect;
    if (style.band != null && style.light != light) {
      throw const FormatException();
    }
    return Studio._(
      'custom:${title.trim()}',
      style.index,
      title.trim(),
      bg,
      color(data['accent']),
      style.band == null ? null : color(data['band'] ?? hex(style.band!)),
      number('speed', 1, .25, 2),
      number('strength', .36, .1, .5),
    );
  }
  final String label;
  final int base, tint;
  final int? band;
  bool get light => bg.computeLuminance() > .35;
  Color get bg => Color(0xff000000 | base);
  Color get accent => Color(0xff000000 | tint);
  Color get ink => light ? const Color(0xff18191d) : const Color(0xfff4f5f7);
  Color mix(double amount) => Color.lerp(bg, ink, amount)!;

  LbTokens apply(LbTokens t, int opacity) {
    if (t.isLight != light) return t;
    final glassy = this == glass;
    final surface = glassy ? const Color(0xff0c0d10) : mix(.045);
    final raised = glassy ? const Color(0xff15171b) : mix(.09);
    final panel = surface.withValues(
      alpha: glassy
          ? opacity / 170
          : this == pearl
          ? .20
          : band != null
          ? .44
          : .72,
    );
    return t.copyWith(
      canvas: bg,
      sidebar: glassy
          ? panel
          : Color.lerp(bg, Colors.black, light ? 0.035 : .16),
      plate: panel,
      plateTop: panel,
      plateBottom: panel,
      glassTop: panel,
      glassBottom: panel,
      raised: raised,
      overlay: raised,
      glassStrong: raised,
      glassHoverFill: glassy ? const Color(0xff22252b) : mix(.13),
      hairline: glassy ? const Color(0xff1d2026) : mix(.12),
      rim: glassy ? const Color(0xff2a2d34) : mix(.19),
      hairlineStrong: glassy ? const Color(0xff2a2d34) : mix(.21),
      ink: ink,
      inkMuted: glassy ? const Color(0xffc2c6ce) : mix(.76),
      inkFaint: glassy ? const Color(0xff868b96) : mix(.60),
      accent: accent,
      onAccent: accent.computeLuminance() > .179 ? Colors.black : Colors.white,
      accentSoft: accent.withValues(alpha: .12),
      accentLightLine: accent.withValues(alpha: .35),
    );
  }
}

class StudioBackground extends StatefulWidget {
  static ui.FragmentProgram? _program;
  static Future<void> prepare() async {
    try {
      _program ??= await ui.FragmentProgram.fromAsset('assets/folds.frag');
    } catch (error) {
      debugPrint('Using gradient fallback: $error');
    }
  }

  static bool get effectsReady => _program != null;

  const StudioBackground({
    super.key,
    required this.theme,
    required this.animate,
    this.preview = false,
    this.selected = false,
  });
  final Studio theme;
  final bool animate, preview, selected;
  @override
  State<StudioBackground> createState() => _StudioBackgroundState();
}

// One clock for all visible brushes. A hidden window suspends it, but a
// visible window can still animate while focus is in another application.
class _ThemeFrames extends ChangeNotifier with WidgetsBindingObserver {
  static final shared = _ThemeFrames();
  Timer? _timer;
  double seconds = 0;
  void _sync(AppLifecycleState? state) {
    final visible =
        state == null ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (!visible || !hasListeners) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(milliseconds: 50), (_) {
      seconds += .05;
      notifyListeners();
    });
  }

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) WidgetsBinding.instance.addObserver(this);
    super.addListener(listener);
    _sync(WidgetsBinding.instance.lifecycleState);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) {
      WidgetsBinding.instance.removeObserver(this);
      _sync(null);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _sync(state);
}

class _StudioBackgroundState extends State<StudioBackground> {
  ui.FragmentShader? shader;
  @override
  void dispose() {
    shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    if (LbTokens.of(context).liteMode) {
      shader?.dispose();
      shader = null;
      return ColoredBox(color: theme.bg);
    }
    if (theme.band != null) {
      shader ??= StudioBackground._program?.fragmentShader();
    }
    final moving =
        widget.animate &&
        TickerMode.of(context) &&
        !MediaQuery.disableAnimationsOf(context) &&
        !LbTokens.of(context).disableEffects;
    return RepaintBoundary(
      child: CustomPaint(painter: _Wash(theme, moving, widget.preview, shader)),
    );
  }
}

class _Wash extends CustomPainter {
  final Studio theme;
  final bool moving, preview;
  final ui.FragmentShader? shader;
  _Wash(this.theme, this.moving, this.preview, this.shader)
    : super(repaint: moving ? _ThemeFrames.shared : null);
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    if (!moving && theme.band == null && theme != Studio.glass) {
      canvas.drawRect(rect, Paint()..color = theme.bg);
      return;
    }
    final effect = shader;
    if (effect != null && theme.band != null) {
      final base = theme.bg;
      final dye = Color(0xff000000 | theme.band!);
      final light = theme.accent;
      effect
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(
          2,
          moving ? _ThemeFrames.shared.seconds * 2.1 * theme.speed : 0,
        )
        ..setFloat(3, theme.index.toDouble())
        ..setFloat(4, base.r)
        ..setFloat(5, base.g)
        ..setFloat(6, base.b)
        ..setFloat(7, dye.r)
        ..setFloat(8, dye.g)
        ..setFloat(9, dye.b)
        ..setFloat(10, light.r)
        ..setFloat(11, light.g)
        ..setFloat(12, light.b)
        ..setFloat(13, preview ? .90 : theme.strength);
      canvas.drawRect(rect, Paint()..shader = effect);
      return;
    }
    final shift = moving
        ? 0.55 * math.sin(_ThemeFrames.shared.seconds * .55 * theme.speed)
        : 0.0;
    final band = theme.band == null
        ? theme.accent
        : Color(0xff000000 | theme.band!);
    final highlight =
        theme == Studio.pearl || theme == Studio.madium || theme == Studio.glass
        ? band
        : theme.accent;
    final strength = theme.band == null
        ? (theme == Studio.glass ? .115 : .073)
        : preview
        ? 0.93
        : theme == Studio.madium
        ? 0.40
        : .24;
    final gradient = LinearGradient(
      // Extend the wash beyond both viewport edges throughout its cycle.
      begin: Alignment(-1.55 + shift, -1.2),
      end: Alignment(1.55 + shift, 1.2),
      colors: [
        Color.lerp(theme.bg, band, strength * .15)!,
        Color.lerp(theme.bg, band, strength * .68)!,
        Color.lerp(theme.bg, highlight, strength)!,
        Color.lerp(theme.bg, highlight, strength * .12)!,
      ],
      stops: const [0, .36, .55, 1],
    );
    canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));
  }

  @override
  bool shouldRepaint(_Wash old) =>
      theme != old.theme || moving != old.moving || preview != old.preview;
}

class StudioPicker extends StatelessWidget {
  const StudioPicker({
    super.key,
    this.custom = const [],
    required this.selected,
    required this.turkish,
    required this.animate,
    required this.opacity,
    required this.onSelect,
    required this.onAnimate,
    required this.onOpacity,
  });
  final List<Studio> custom;
  final Studio? selected;
  final bool turkish, animate;
  final int opacity;
  final ValueChanged<Studio> onSelect;
  final ValueChanged<bool> onAnimate;
  final ValueChanged<int> onOpacity;
  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(turkish ? 'Tema animasyonları' : 'Theme animations'),
            value: animate,
            onChanged: onAnimate,
            subtitle: t.liteMode
                ? Text(
                    turkish
                        ? 'Hafif modda duraklatıldı'
                        : 'Paused in Lite Mode',
                  )
                : null,
          ),
          if (selected == Studio.glass)
            Row(
              children: [
                Text(turkish ? 'Opaklık' : 'Opacity'),
                Expanded(
                  child: Slider(
                    min: 65,
                    max: 100,
                    divisions: 35,
                    value: opacity.toDouble(),
                    onChanged: (v) => onOpacity(v.round()),
                  ),
                ),
                Text('$opacity%'),
              ],
            ),
          LayoutBuilder(
            builder: (context, c) {
              final cols = ((c.maxWidth + 10) / 165).floor().clamp(1, 4);
              final w = (c.maxWidth - 10 * (cols - 1)) / cols;
              return Wrap(
                spacing: 9.99,
                runSpacing: 10,
                children: [
                  for (final v in [...custom, ...Studio.values])
                    SizedBox(
                      width: w,
                      child: Semantics(
                        selected: selected == v,
                        button: true,
                        child: Material(
                          color: selected == v
                              ? (t.isLight ? Colors.white : t.raised)
                              : t.canvas.withValues(alpha: .48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: selected == v ? t.ink : t.hairline,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => onSelect(v),
                            child: Padding(
                              padding: const EdgeInsets.all(7),
                              child: Column(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(7),
                                    child: SizedBox(
                                      height: (w * .53).clamp(76, 130),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          StudioBackground(
                                            theme: v,
                                            animate: animate,
                                            selected: selected == v,
                                            preview: true,
                                          ),
                                          CustomPaint(painter: _Mini(v)),
                                          if (animate && !t.liteMode)
                                            Positioned(
                                              left: 5,
                                              bottom: 5,
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  color: Colors.black87,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 5,
                                                        vertical: 2,
                                                      ),
                                                  child: Text(
                                                    turkish
                                                        ? 'Animasyonlu'
                                                        : 'Animated',
                                                    style: const TextStyle(
                                                      fontSize: 10,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      4,
                                      9,
                                      4,
                                      3,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            v.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: t.ink,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        if (selected == v)
                                          Icon(
                                            Icons.check,
                                            size: 15,
                                            color: t.ink,
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Mini extends CustomPainter {
  const _Mini(this.v);
  final Studio v;
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    void bar(
      double x,
      double y,
      double width,
      double height,
      Color color, [
      double radius = 2,
    ]) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x * w, y * h, width * w, height * h),
          Radius.circular(radius),
        ),
        Paint()..color = color,
      );
    }

    bar(0, 0, .31, 1, v.bg.withValues(alpha: .18), 0);
    bar(.31, 0, .005, 1, v.mix(.22));
    bar(.31, .17, .69, .008, v.ink.withValues(alpha: .17));
    bar(.36, .148, .17, .018, v.accent);
    for (var i = 0; i < 4; i++) {
      bar(.035, .08 + i * .12, .03, .048, i == 0 ? v.ink : v.mix(.34));
      bar(
        .11,
        .086 + i * .12,
        i == 0 ? 0.1 : .14,
        .03,
        i == 0 ? v.ink : v.mix(.34),
      );
    }
    for (var i = 0; i < 3; i++) {
      bar(.395, .32 + i * .16, .05, .085, v.ink.withValues(alpha: .24));
      bar(.47, .33 + i * .16, .23 - .035 * i, .029, v.ink);
      bar(.47, .38 + i * .16, .1, .018, v.ink.withValues(alpha: .6));
    }
    bar(.82, .8, .125, .11, v.accent, 10);
  }

  @override
  bool shouldRepaint(_Mini old) => v != old.v;
}
