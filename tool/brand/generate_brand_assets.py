"""LocalBridge v3.1.0 Brand Asset Generator.

Generates supersampled metallic Steel Blue / Slate / Charcoal brand artwork
matching the LocalBridge v3.1.0 Brand Identity specification:
  - Charcoal:   #0B0D14
  - Steel Blue: #6E8BAF
  - Slate:      #A7B6C9

Outputs:
  - assets/brand/logo.png (1024x1024 squircle app icon)
  - assets/brand/logo_512.png (512x512 squircle app icon)
  - assets/brand/logo_mark.png (512x512 transparent metallic bridge mark)
  - assets/brand/logo_monochrome.png (512x512 pure white bridge mark)
  - assets/logo.png & assets/icon.png
  - assets/app_icon.ico & windows/runner/resources/app_icon.ico
  - Android mipmap & drawable launch icons (adaptive safe-zone compliant)
"""

import math
import pathlib
from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2]


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def lerp_color(c1, c2, t: float):
    t = max(0.0, min(1.0, t))
    return tuple(int(round(lerp(c1[i], c2[i], t))) for i in range(len(c1)))


def draw_bridge_mask(size: int, scale: float = 1.0, offset_y: float = 0.0) -> Image.Image:
    """Draws an ultra-clean supersampled alpha mask of the LocalBridge arch mark."""
    S = size * 2  # 2x supersampling for crisp antialiased curves
    mask = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(mask)

    cx = S * 0.5
    cy = S * (0.52 + offset_y)
    W = S * 0.80 * scale
    H = S * 0.56 * scale

    def pt(nx: float, ny: float):
        # nx in [-0.5, 0.5], ny in [-0.5, 0.5]
        return (cx + nx * W, cy + ny * H)

    # Geometry matching the refined LocalBridge v3.1.0 primary mark:
    # 1. Sleek parabolic main arch (graceful wide span, consistent refined thickness)
    arch_steps = 180
    outer_pts = []
    inner_pts = []
    span_half = 0.442
    base_y = 0.145
    outer_apex_y = -0.445
    inner_apex_y = -0.355

    for i in range(arch_steps + 1):
        u = i / arch_steps
        x = lerp(-span_half, span_half, u)
        p_val = 4.0 * u * (1.0 - u)
        arch_shape = (p_val ** 0.82)
        yo = lerp(base_y, outer_apex_y, arch_shape)
        outer_pts.append(pt(x, yo))

    inner_half = 0.376
    for i in range(arch_steps, -1, -1):
        u = i / arch_steps
        x = lerp(-inner_half, inner_half, u)
        p_val = 4.0 * u * (1.0 - u)
        arch_shape = (p_val ** 0.85)
        yi = lerp(base_y, inner_apex_y, arch_shape)
        inner_pts.append(pt(x, yi))

    d.polygon(outer_pts + inner_pts, fill=255)

    # 2. Five crisp evenly spaced vertical truss ribs inside the arch
    rib_positions = [-0.256, -0.128, 0.0, 0.128, 0.256]
    rib_half_w = 0.019
    for rx in rib_positions:
        u = (rx + span_half) / (2.0 * span_half)
        u = max(0.0, min(1.0, u))
        p_val = 4.0 * u * (1.0 - u)
        top_y = lerp(base_y, outer_apex_y, p_val ** 0.82) + 0.045
        d.polygon(
            [
                pt(rx - rib_half_w, top_y),
                pt(rx + rib_half_w, top_y),
                pt(rx + rib_half_w, base_y + 0.03),
                pt(rx - rib_half_w, base_y + 0.03),
            ],
            fill=255,
        )

    # 3. Sleek gently-arched horizontal bridge deck with smooth tapered rounded ends
    deck_steps = 160
    deck_half = 0.492
    deck_top_pts = []
    deck_bot_pts = []
    for i in range(deck_steps + 1):
        u = i / deck_steps
        x = lerp(-deck_half, deck_half, u)
        p_val = 4.0 * u * (1.0 - u)
        # Smooth elliptical end rounding at the very tips
        end_profile = math.sqrt(max(0.0, 1.0 - ((x / deck_half) ** 14)))
        camber = -0.045 * (p_val ** 0.85)
        half_thick = 0.052 * (0.62 + 0.38 * end_profile)
        center_y = 0.172 + camber
        deck_top_pts.append(pt(x, center_y - half_thick))
        deck_bot_pts.append(pt(x, center_y + half_thick))

    d.polygon(deck_top_pts + list(reversed(deck_bot_pts)), fill=255)

    # 4. Two sleek outward-angled support piers with clean tapered feet (no protruding bumps)
    for side in (-1, 1):
        p1 = pt(side * 0.165, 0.205)
        p2 = pt(side * 0.342, 0.205)
        p3 = pt(side * 0.384, 0.418)
        p4 = pt(side * 0.372, 0.432)
        p5 = pt(side * 0.304, 0.432)
        p6 = pt(side * 0.292, 0.418)
        p7 = pt(side * 0.236, 0.252)
        d.polygon([p1, p2, p3, p4, p5, p6, p7], fill=255)

    return mask.resize((size, size), Image.Resampling.LANCZOS)


def create_metallic_bridge_mark(size: int, scale: float = 1.0, offset_y: float = 0.0) -> Image.Image:
    """Applies refined brushed-silver to Steel Blue metallic shading to the bridge mask."""
    mask = draw_bridge_mask(size, scale=scale, offset_y=offset_y)
    grad = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(grad)

    # Brand metallic gradient: bright silver-white top -> cool Slate #A7B6C9 -> Steel Blue #6E8BAF depth
    c_top = (247, 250, 254, 255)
    c_upper = (224, 234, 246, 255)
    c_mid = (182, 200, 220, 255)
    c_steel = (146, 171, 200, 255)
    c_lower = (167, 182, 201, 255)  # Slate #A7B6C9

    y_start = int(size * 0.20)
    y_end = int(size * 0.82)
    span = max(1, y_end - y_start)

    for y in range(size):
        t = (y - y_start) / span
        t = max(0.0, min(1.0, t))
        if t < 0.28:
            col = lerp_color(c_top, c_upper, t / 0.28)
        elif t < 0.62:
            col = lerp_color(c_upper, c_mid, (t - 0.28) / 0.34)
        elif t < 0.84:
            col = lerp_color(c_mid, c_steel, (t - 0.62) / 0.22)
        else:
            col = lerp_color(c_steel, c_lower, (t - 0.84) / 0.16)
        gdraw.line([(0, y), (size, y)], fill=col)

    # Subtle diagonal specular sheen across the metallic surface
    sheen = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sdraw = ImageDraw.Draw(sheen)
    for x in range(size):
        nx = x / max(1, size - 1)
        # Subtle metallic highlight band around center-left
        w = math.exp(-((nx - 0.44) ** 2) / 0.045)
        alpha = int(38 * w)
        if alpha > 0:
            sdraw.line([(x, 0), (x, size)], fill=(255, 255, 255, alpha))
    grad = Image.alpha_composite(grad, sheen)

    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(grad, (0, 0), mask)
    return out


def create_monochrome_bridge_mark(size: int, scale: float = 1.0, offset_y: float = 0.0) -> Image.Image:
    mask = draw_bridge_mask(size, scale=scale, offset_y=offset_y)
    solid = Image.new("RGBA", (size, size), (255, 255, 255, 255))
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(solid, (0, 0), mask)
    return out


def create_app_icon(size: int = 1024, circular: bool = False) -> Image.Image:
    """Renders the v3.1.0 Charcoal squircle app icon matching Brand Identity Concept."""
    S = size
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    # Supersampled squircle or circle mask
    smask = Image.new("L", (S * 2, S * 2), 0)
    mdraw = ImageDraw.Draw(smask)
    pad = int(S * 2 * 0.04)
    radius = int(S * 2 * 0.225)
    if circular:
        mdraw.ellipse([pad, pad, S * 2 - pad, S * 2 - pad], fill=255)
    else:
        mdraw.rounded_rectangle([pad, pad, S * 2 - pad, S * 2 - pad], radius=radius, fill=255)
    mask = smask.resize((S, S), Image.Resampling.LANCZOS)

    # Background: Deep Charcoal #0B0D14 with subtle architectural Steel Blue top sheen
    bg = Image.new("RGBA", (S, S), (11, 13, 20, 255))
    bdraw = ImageDraw.Draw(bg)
    top_col = (26, 33, 50, 255)
    mid_col = (14, 18, 29, 255)
    bot_col = (11, 13, 20, 255)  # Charcoal #0B0D14
    for y in range(S):
        t = y / max(1, S - 1)
        if t < 0.45:
            c = lerp_color(top_col, mid_col, t / 0.45)
        else:
            c = lerp_color(mid_col, bot_col, (t - 0.45) / 0.55)
        bdraw.line([(0, y), (S, y)], fill=c)

    # Controlled radial steel highlight centered softly near top-center
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glow)
    cx, cy = int(S * 0.5), int(S * 0.26)
    max_r = int(S * 0.52)
    for r in range(max_r, 0, -4):
        k = (1.0 - r / max_r) ** 2.2
        gdraw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(110, 139, 175, int(46 * k)))
    bg = Image.alpha_composite(bg, glow)

    img.paste(bg, (0, 0), mask)

    # Crisp subtle metallic border rim
    srim = Image.new("RGBA", (S * 2, S * 2), (0, 0, 0, 0))
    rdraw = ImageDraw.Draw(srim)
    rim_w = max(2, int(S * 2 * 0.008))
    if circular:
        rdraw.ellipse([pad, pad, S * 2 - pad, S * 2 - pad], outline=(167, 182, 201, 78), width=rim_w)
    else:
        rdraw.rounded_rectangle(
            [pad, pad, S * 2 - pad, S * 2 - pad],
            radius=radius,
            outline=(167, 182, 201, 78),
            width=rim_w,
        )
    rim = srim.resize((S, S), Image.Resampling.LANCZOS)
    img = Image.alpha_composite(img, rim)

    # Soft drop shadow under bridge mark for subtle metallic depth
    mark = create_metallic_bridge_mark(S, scale=0.84, offset_y=0.01)
    shadow_alpha = mark.getchannel("A")
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    shadow_solid = Image.new("RGBA", (S, S), (0, 0, 0, 110))
    shadow.paste(shadow_solid, (0, int(S * 0.016)), shadow_alpha)
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=max(2, S // 42)))

    art_layer = Image.alpha_composite(shadow, mark)
    clipped_art = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    clipped_art.paste(art_layer, (0, 0), mask)
    img = Image.alpha_composite(img, clipped_art)
    return img


def main():
    print(f"Generating LocalBridge v3.1.0 brand assets in {ROOT} ...")
    icon_1024 = create_app_icon(1024, circular=False)
    icon_round_1024 = create_app_icon(1024, circular=True)
    icon_512 = icon_1024.resize((512, 512), Image.Resampling.LANCZOS)
    mark_512 = create_metallic_bridge_mark(512, scale=0.96, offset_y=0.0)
    mono_512 = create_monochrome_bridge_mark(512, scale=0.96, offset_y=0.0)

    # Adaptive foreground needs safe-zone padding (~62% scale) so Android masks never clip
    adaptive_fg_1024 = create_metallic_bridge_mark(1024, scale=0.62, offset_y=0.01)
    adaptive_mono_1024 = create_monochrome_bridge_mark(1024, scale=0.62, offset_y=0.01)

    brand_dir = ROOT / "assets" / "brand"
    brand_dir.mkdir(parents=True, exist_ok=True)
    icon_1024.save(brand_dir / "logo.png")
    icon_512.save(brand_dir / "logo_512.png")
    mark_512.save(brand_dir / "logo_mark.png")
    mono_512.save(brand_dir / "logo_monochrome.png")
    icon_1024.save(ROOT / "assets" / "logo.png")
    icon_1024.save(ROOT / "assets" / "icon.png")

    # Windows multi-resolution .ico
    ico_sizes = [(16, 16), (20, 20), (24, 24), (32, 32), (40, 40), (48, 48), (64, 64), (128, 128), (256, 256)]
    ico_path_1 = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
    ico_path_2 = ROOT / "assets" / "app_icon.ico"
    ico_path_1.parent.mkdir(parents=True, exist_ok=True)
    icon_1024.save(ico_path_1, format="ICO", sizes=ico_sizes)
    icon_1024.save(ico_path_2, format="ICO", sizes=ico_sizes)

    # Android mipmap launcher icons & drawable launch logos
    mipmaps = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    res_dir = ROOT / "android" / "app" / "src" / "main" / "res"
    for folder, px in mipmaps.items():
        d = res_dir / folder
        d.mkdir(parents=True, exist_ok=True)
        icon_1024.resize((px, px), Image.Resampling.LANCZOS).save(d / "ic_launcher.png")
        icon_round_1024.resize((px, px), Image.Resampling.LANCZOS).save(d / "ic_launcher_round.png")
        fg_px = int(round(px * 2.25))  # 108dp adaptive icon size
        adaptive_fg_1024.resize((fg_px, fg_px), Image.Resampling.LANCZOS).save(d / "ic_launcher_foreground.png")
        adaptive_mono_1024.resize((fg_px, fg_px), Image.Resampling.LANCZOS).save(d / "ic_launcher_monochrome.png")

    drawables = {
        "drawable-mdpi": 96,
        "drawable-hdpi": 144,
        "drawable-xhdpi": 192,
        "drawable-xxhdpi": 288,
        "drawable-xxxhdpi": 384,
    }
    for folder, px in drawables.items():
        d = res_dir / folder
        d.mkdir(parents=True, exist_ok=True)
        icon_1024.resize((px, px), Image.Resampling.LANCZOS).save(d / "launch_logo.png")

    print("Successfully generated all LocalBridge v3.1.0 brand assets.")


if __name__ == "__main__":
    main()
