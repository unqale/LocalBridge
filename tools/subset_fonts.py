"""Subset LocalBridge v3.1.0 fonts to Latin + Latin-Ext + Cyrillic + UI punctuation
and remove unused Inter / Phosphor-Duotone / Onest-Medium font files.

Preserves OpenType `tnum` (tabular figures) and kerning/hinting tables.
"""
from pathlib import Path
from fontTools.subset import Subsetter, Options
from fontTools.ttLib import TTFont

FONTS_DIR = Path(__file__).resolve().parent.parent / "assets" / "fonts"

UNUSED_FONTS = [
    "Inter-Regular.ttf",
    "Inter-Medium.ttf",
    "Inter-SemiBold.ttf",
    "Inter-Bold.ttf",
    "Inter-ExtraBold.ttf",
    "Phosphor-Duotone.ttf",
    "Onest-Medium.ttf",
]

SUBSET_TARGETS = [
    "Onest-Regular.ttf",
    "Onest-SemiBold.ttf",
    "JetBrainsMono-Medium.ttf",
    "Unbounded-SemiBold.ttf",
]

# Unicode ranges covering:
# - Basic Latin + Latin-1 Supplement + Latin Extended-A (TR/DE/FR/ES/PL/CZ/etc.)
# - Cyrillic (RU)
# - General Punctuation, Currency, Arrows, Math Operators, Geometric Shapes
UNICODES = []
for start, end in [
    (0x0020, 0x007E),  # Basic Latin
    (0x00A0, 0x00FF),  # Latin-1 Supplement
    (0x0100, 0x017F),  # Latin Extended-A (Turkish İ ı ğ Ğ ş Ş, etc.)
    (0x0180, 0x024F),  # Latin Extended-B
    (0x0400, 0x045F),  # Cyrillic (Russian)
    (0x2010, 0x2027),  # Hyphens, dashes, quotes, bullet, ellipsis
    (0x2030, 0x203A),  # Per mille, guillemets
    (0x20AC, 0x20AC),  # Euro
    (0x20BA, 0x20BA),  # Turkish Lira
    (0x2190, 0x2199),  # Arrows
    (0x2212, 0x2212),  # Minus sign
    (0x2264, 0x2265),  # <= >=
    (0x25A0, 0x25CF),  # Basic geometric shapes
]:
    UNICODES.extend(range(start, end + 1))


def main() -> None:
    total_before = sum(p.stat().st_size for p in FONTS_DIR.glob("*.ttf"))
    removed_bytes = 0
    for name in UNUSED_FONTS:
        p = FONTS_DIR / name
        if p.exists():
            sz = p.stat().st_size
            removed_bytes += sz
            p.unlink()
            print(f"REMOVED  {name:28s} {sz / 1024:7.1f} KB")

    for name in SUBSET_TARGETS:
        p = FONTS_DIR / name
        if not p.exists():
            continue
        before = p.stat().st_size
        font = TTFont(str(p))
        opts = Options()
        opts.layout_features = ["kern", "tnum", "lnum", "liga", "ccmp", "mark", "mkmk"]
        opts.hinting = True
        opts.desubroutinize = False
        opts.notdef_outline = True
        opts.name_IDs = ["*"]
        subsetter = Subsetter(options=opts)
        subsetter.populate(unicodes=UNICODES)
        subsetter.subset(font)
        tmp = p.with_suffix(".subset.ttf")
        font.save(str(tmp))
        font.close()
        after = tmp.stat().st_size
        if after < before:
            tmp.replace(p)
            print(f"SUBSET   {name:28s} {before / 1024:7.1f} KB -> {after / 1024:6.1f} KB (saved {(before - after) / 1024:6.1f} KB)")
        else:
            tmp.unlink()
            print(f"KEPT     {name:28s} {before / 1024:7.1f} KB")

    total_after = sum(p.stat().st_size for p in FONTS_DIR.glob("*.ttf"))
    print(f"\nTOTAL TTF: {total_before / 1024:.1f} KB -> {total_after / 1024:.1f} KB (saved {(total_before - total_after) / 1024:.1f} KB, {(1 - total_after / total_before) * 100:.1f}%)")


if __name__ == "__main__":
    main()
