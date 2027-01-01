#!/usr/bin/env python3
"""
Vectorizes LocalBridge assets/logo.png (1024x1024) into normalized (0..1) Dart Paths
in lib/ui/foundation/lb_bridge_path.dart.

Each architectural component of the Silver Bridge is exported as an independent
normalized path so animations (M1 construction, M2 live throughput suspenders,
M5 completion flash, SpanProgress viaducts, and SpanDial connection bridges)
can drive every part cleanly without re-interpreting the logo.
"""

from pathlib import Path
from PIL import Image
import math


def extract_logo_measurements(logo_path: Path):
    im = Image.open(logo_path).convert("RGBA")
    w, h = im.size
    assert (w, h) == (1024, 1024), f"Expected 1024x1024, got {w}x{h}"
    px = im.load()

    def is_silver(x: int, y: int) -> bool:
        r, g, b, a = px[x, y]
        return a > 128 and (r + g + b) / 3.0 > 105.0

    # Measure container superellipse exponent / corner contour in top-left quadrant
    # Container bounds: x in [40, 983], y in [40, 983] -> center 511.5, half-size 471.5
    c_min, c_max = 40.0, 984.0
    cx = (c_min + c_max) / 2.0
    half = (c_max - c_min) / 2.0
    # Sample top-left boundary where alpha crosses 128
    # Fit |u|^p + |v|^p = 1
    best_p, best_err = 4.0, 1e9
    boundary_pts = []
    for x in range(40, 260, 4):
        for y in range(40, 260):
            if px[x, y][3] >= 128:
                boundary_pts.append((x, y))
                break
    for p_10 in range(25, 70):
        p = p_10 / 10.0
        err = 0.0
        for x, y in boundary_pts:
            u = abs(x - cx) / half
            v = abs(y - cx) / half
            r = (u**p + v**p) ** (1.0 / p)
            err += (r - 1.0) ** 2
        if err < best_err:
            best_err = err
            best_p = p

    # Measure arch outer contour (top edge of bridge x=212..812, y=320..605)
    outer_pts = []
    for x in range(214, 812, 6):
        for y in range(320, 608):
            if is_silver(x, y):
                outer_pts.append((x / 1024.0, y / 1024.0))
                break

    # Measure arch inner contour (between suspenders, skipping suspender columns)
    susp_cols = [(322, 349), (410, 437), (498, 525), (586, 613), (674, 701)]

    def in_susp(x: int) -> bool:
        return any(a - 3 <= x <= b + 3 for a, b in susp_cols)

    inner_pts = []
    for x in range(258, 766, 4):
        if in_susp(x):
            continue
        # Find where silver starts (outer) then ends (inner arch underside)
        started = False
        for y in range(320, 588):
            s = is_silver(x, y)
            if s:
                started = True
            elif started and not s:
                inner_pts.append((x / 1024.0, (y - 1) / 1024.0))
                break

    # Measure exact 5 suspender vertical boxes
    suspenders = []
    for x0, x1 in susp_cols:
        xm = (x0 + x1) // 2
        # Top joins inside arch, bottom joins inside deck
        y_top = 365
        for y in range(328, 560):
            if is_silver(xm, y):
                y_top = y + 18
                break
        y_bot = 595
        suspenders.append((x0 / 1024.0, y_top / 1024.0, (x1 + 1) / 1024.0, y_bot / 1024.0))

    # Measure cambered deck top & bottom contours (x=172..852)
    deck_top = []
    deck_bot = []
    for x in range(173, 852, 6):
        # Scan down from y=570 for deck top (ignoring suspenders/arch by looking in open gaps or taking deck band)
        # For bottom, scan up from y=645 to find deck underside (skipping pier columns x=255..395 & 629..769)
        pass

    # Sample deck top at open gap x positions and endpoints for smooth quadratic camber
    gap_xs = [173, 180, 195, 210, 295, 378, 466, 554, 642, 728, 814, 830, 844, 851]
    for x in gap_xs:
        for y in range(568, 630):
            if is_silver(x, y):
                # In arch zone (210..260 or 764..814), arch meets deck; use symmetry
                deck_top.append((x / 1024.0, y / 1024.0))
                break

    # Sample deck bottom outside pier attachments
    bot_xs = [173, 182, 200, 235, 265, 415, 465, 512, 559, 609, 759, 789, 824, 842, 851]
    for x in bot_xs:
        for y in range(648, 590, -1):
            if is_silver(x, y):
                deck_bot.append((x / 1024.0, y / 1024.0))
                break

    # Measure left pier contour precisely (y=632..752)
    pier_l_left = []
    pier_l_right = []
    for y in range(636, 753, 4):
        xs = [x for x in range(230, 415) if is_silver(x, y)]
        if xs:
            pier_l_left.append((xs[0] / 1024.0, y / 1024.0))
            pier_l_right.append((xs[-1] / 1024.0, y / 1024.0))

    return {
        "superellipse_p": best_p,
        "outer_pts": outer_pts,
        "inner_pts": inner_pts,
        "suspenders": suspenders,
        "deck_top": deck_top,
        "deck_bot": deck_bot,
        "pier_l_left": pier_l_left,
        "pier_l_right": pier_l_right,
    }


def emit_dart(m: dict, out_path: Path):
    def fmt_pts(pts):
        return ",\n    ".join(f"Offset({x:.5f}, {y:.5f})" for x, y in pts)

    susp_rects = ",\n    ".join(
        f"Rect.fromLTRB({x0:.5f}, {y0:.5f}, {x1:.5f}, {y1:.5f})"
        for x0, y0, x1, y1 in m["suspenders"]
    )

    # Combine left pier polygon (left edge top->bottom, bottom edge, right edge bottom->top)
    pier_l_poly = m["pier_l_left"] + list(reversed(m["pier_l_right"]))
    pier_r_poly = [(1.0 - x, y) for x, y in reversed(pier_l_poly)]

    dart = f"""// GENERATED BY tools/vectorize_logo.py FROM assets/logo.png (1024x1024)
// DO NOT HAND-EDIT GEOMETRY — re-run `python tools/vectorize_logo.py` to refresh.

import 'dart:math' as math;
import 'dart:ui';

/// Exact normalized (0..1) vector geometry of the LocalBridge "Silver Bridge" logo.
///
/// Every architectural section (squircle container, outer/inner arch, 5 vertical
/// suspenders, cambered deck, left pier, right pier) is built independently so
/// motion primitives (M1 startup construction, M2 live throughput logo, M5 viaduct
/// completion, SpanProgress, SpanDial bridges) animate the authentic mark directly.
abstract final class LbBridgePath {{
  /// Container bounds inside 1024x1024 coordinate space (40..984).
  static const double containerInset = 40.0 / 1024.0;
  static const double containerSpan = 944.0 / 1024.0;
  static const double containerCornerRatio = 235.0 / 944.0;
  static const double superellipseN = {m["superellipse_p"]:.2f};
  static const double rimWidthRatio = 6.0 / 1024.0;

  /// Canonical logo palette sampled directly from assets/logo.png.
  static const Color bgTop = Color(0xFF1E2535);
  static const Color bgBottom = Color(0xFF0C1018);
  static const Color radialLight = Color(0xFF263044);
  static const Color rimColor = Color(0xFF39414F);
  static const Color silverTop = Color(0xFFEAF1FC);
  static const Color silverMid = Color(0xFFC3D2E6);
  static const Color silverBottom = Color(0xFF95ACCC);

  /// 5 suspender normalized rectangles (x=335, 423, 512, 600, 688; width≈27/1024).
  static const List<Rect> suspenderRects = [
    {susp_rects},
  ];

  /// Outer arch contour sampled from assets/logo.png (left->right).
  static const List<Offset> archOuterPoints = [
    {fmt_pts(m["outer_pts"])},
  ];

  /// Inner arch underside contour sampled from assets/logo.png (left->right).
  static const List<Offset> archInnerPoints = [
    {fmt_pts(m["inner_pts"])},
  ];

  /// Left pier polygon sampled from assets/logo.png.
  static const List<Offset> leftPierPoints = [
    {fmt_pts(pier_l_poly)},
  ];

  /// Right pier polygon (exact mirror of left pier).
  static const List<Offset> rightPierPoints = [
    {fmt_pts(pier_r_poly)},
  ];

  /// Builds the exact continuous squircle container path for [size].
  /// When [inset] is true (default), matches the 40..984 inset of assets/logo.png.
  /// When [inset] is false, fills 0..size flush (used for UI widgets/buttons).
  static Path containerPath(Size size, {{bool inset = true}}) {{
    final padX = inset ? size.width * containerInset : 0.0;
    final padY = inset ? size.height * containerInset : 0.0;
    final rect = Rect.fromLTWH(
      padX,
      padY,
      size.width - padX * 2,
      size.height - padY * 2,
    );
    return superellipsePath(rect, n: superellipseN);
  }}

  /// Generates a smooth superellipse (squircle) [Path] inscribed in [rect].
  static Path superellipsePath(Rect rect, {{double n = superellipseN, int segments = 64}}) {{
    final cx = rect.center.dx;
    final cy = rect.center.dy;
    final rx = rect.width * 0.5;
    final ry = rect.height * 0.5;
    final exp = 2.0 / n;
    final path = Path();
    for (var i = 0; i <= segments; i++) {{
      final theta = (i / segments) * math.pi * 2.0;
      final c = math.cos(theta);
      final s = math.sin(theta);
      final x = cx + rx * c.sign * math.pow(c.abs(), exp).toDouble();
      final y = cy + ry * s.sign * math.pow(s.abs(), exp).toDouble();
      if (i == 0) {{
        path.moveTo(x, y);
      }} else {{
        path.lineTo(x, y);
      }}
    }}
    path.close();
    return path;
  }}

  /// Builds the filled thick arch [Path] scaled to [size].
  static Path archPath(Size size) {{
    final p = Path();
    final w = size.width;
    final h = size.height;
    if (archOuterPoints.isEmpty || archInnerPoints.isEmpty) return p;
    p.moveTo(archOuterPoints.first.dx * w, archOuterPoints.first.dy * h);
    for (var i = 1; i < archOuterPoints.length; i++) {{
      p.lineTo(archOuterPoints[i].dx * w, archOuterPoints[i].dy * h);
    }}
    // Connect right arch foot cleanly down into deck seam, then trace inner underside right->left
    p.lineTo(0.790 * w, 0.592 * h);
    p.lineTo(0.746 * w, 0.592 * h);
    for (var i = archInnerPoints.length - 1; i >= 0; i--) {{
      p.lineTo(archInnerPoints[i].dx * w, archInnerPoints[i].dy * h);
    }}
    p.lineTo(0.254 * w, 0.592 * h);
    p.lineTo(0.210 * w, 0.592 * h);
    p.close();
    return p;
  }}

  /// Builds the center-line of the arch (for M1 progressive arch drawing animation).
  static Path archCenterLinePath(Size size) {{
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(0.232 * w, 0.588 * h)
      ..quadraticBezierTo(0.500 * w, 0.140 * h, 0.768 * w, 0.588 * h);
  }}

  /// Builds the 5 individual suspender [Path]s (indices 0..4 left-to-right).
  static List<Path> suspenderPaths(Size size, {{double progress = 1.0}}) {{
    final w = size.width;
    final h = size.height;
    final clamped = progress.clamp(0.0, 1.0);
    return [
      for (final r in suspenderRects)
        Path()
          ..addRect(
            Rect.fromLTRB(
              r.left * w,
              r.top * h,
              r.right * w,
              (r.top + (r.bottom - r.top) * clamped) * h,
            ),
          ),
    ];
  }}

  /// Builds a single suspender [Path] (index 0..4) with vertical drop [dropProgress] (0..1).
  static Path suspenderPath(Size size, int index, {{double dropProgress = 1.0}}) {{
    final r = suspenderRects[index.clamp(0, suspenderRects.length - 1)];
    final w = size.width;
    final h = size.height;
    final c = dropProgress.clamp(0.0, 1.0);
    return Path()
      ..addRect(
        Rect.fromLTRB(
          r.left * w,
          r.top * h,
          r.right * w,
          (r.top + (r.bottom - r.top) * c) * h,
        ),
      );
  }}

  /// Builds the cambered, rounded-end bridge deck [Path] (x 172..851, arched crown at center).
  static Path deckPath(Size size) {{
    final w = size.width;
    final h = size.height;
    // Exact cambered upper and lower quadratic arcs matching assets/logo.png:
    // Left end: x=172/1024 (0.168), y=598..641 (0.584..0.626), rounded cap
    // Center crown: x=512/1024 (0.500), top y=575/1024 (0.5615), bottom y=628/1024 (0.6133)
    // Right end: x=852/1024 (0.832), y=598..641, rounded cap
    final p = Path()
      ..moveTo(0.184 * w, 0.585 * h)
      ..quadraticBezierTo(0.500 * w, 0.542 * h, 0.816 * w, 0.585 * h)
      ..cubicTo(0.835 * w, 0.588 * h, 0.836 * w, 0.624 * h, 0.814 * w, 0.627 * h)
      ..quadraticBezierTo(0.500 * w, 0.600 * h, 0.186 * w, 0.627 * h)
      ..cubicTo(0.164 * w, 0.624 * h, 0.165 * w, 0.588 * h, 0.184 * w, 0.585 * h)
      ..close();
    return p;
  }}

  /// Builds the left angled pier [Path].
  static Path leftPierPath(Size size) => _polyPath(leftPierPoints, size);

  /// Builds the right angled pier [Path].
  static Path rightPierPath(Size size) => _polyPath(rightPierPoints, size);

  static Path _polyPath(List<Offset> pts, Size size) {{
    final p = Path();
    if (pts.isEmpty) return p;
    final w = size.width;
    final h = size.height;
    p.moveTo(pts.first.dx * w, pts.first.dy * h);
    for (var i = 1; i < pts.length; i++) {{
      p.lineTo(pts[i].dx * w, pts[i].dy * h);
    }}
    p.close();
    return p;
  }}

  /// Complete Silver Bridge silhouette composite [Path] (arch + 5 suspenders + deck + 2 piers).
  static Path fullSilhouettePath(Size size) {{
    final combined = Path()
      ..addPath(archPath(size), Offset.zero)
      ..addPath(deckPath(size), Offset.zero)
      ..addPath(leftPierPath(size), Offset.zero)
      ..addPath(rightPierPath(size), Offset.zero);
    for (final s in suspenderPaths(size)) {{
      combined.addPath(s, Offset.zero);
    }}
    return combined;
  }}

  /// Creates the canonical vertical metallic silver-to-steel shader for [size].
  static Shader metallicShader(
    Size size, {{
    Color top = silverTop,
    Color mid = silverMid,
    Color bottom = silverBottom,
  }}) {{
    return Gradient.linear(
      Offset(size.width * 0.5, size.height * 0.32),
      Offset(size.width * 0.5, size.height * 0.76),
      [top, mid, bottom],
      const [0.0, 0.52, 1.0],
    );
  }}
}}
"""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(dart, encoding="utf-8")
    print(f"Wrote {out_path} ({len(dart)} bytes, superellipseN={m['superellipse_p']:.2f}, "
          f"outer={len(m['outer_pts'])}, inner={len(m['inner_pts'])}, piers={len(pier_l_poly)})")


if __name__ == "__main__":
    root = Path(__file__).resolve().parent.parent
    m = extract_logo_measurements(root / "assets" / "logo.png")
    emit_dart(m, root / "lib" / "ui" / "foundation" / "lb_bridge_path.dart")
