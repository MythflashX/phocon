"""Draw Phocon's launcher icon: a pad face in the app's own palette.

Drawn at 4096 px and shrunk with LANCZOS, which is cheaper to write than
antialiasing by hand and better than anything PIL draws directly.
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw

SHELL_LIGHT = (233, 229, 219)
SHELL_DARK = (160, 155, 142)
CHARCOAL = (44, 44, 49)
CHARCOAL_LIGHT = (74, 74, 82)
RED = (190, 58, 43)
RED_DARK = (138, 35, 24)
RED_LIGHT = (214, 92, 76)

S = 4096


def shell(size, radius):
    """Warm plastic, lit from the middle, inside a rounded square."""
    gradient = Image.radial_gradient("L").resize((size, size), Image.BILINEAR)
    light = Image.new("RGB", (size, size), SHELL_LIGHT)
    dark = Image.new("RGB", (size, size), SHELL_DARK)
    face = Image.composite(dark, light, gradient)

    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size - 1, size - 1), radius=radius, fill=255
    )
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(face, (0, 0), mask)
    return out


def glyph(unit):
    """A D-pad and two caps on a transparent layer, trimmed to what it drew."""
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    cx = cy = S / 2
    arm, half = unit * 0.5, unit * 0.165
    drop = unit * 0.045  # how far the shadow falls

    def cross(ox, oy, colour):
        r = half * 0.5
        draw.rounded_rectangle(
            (cx - half + ox, cy - arm + oy, cx + half + ox, cy + arm + oy),
            radius=r,
            fill=colour,
        )
        draw.rounded_rectangle(
            (cx - arm + ox, cy - half + oy, cx + arm + ox, cy + half + oy),
            radius=r,
            fill=colour,
        )

    cross(0, drop, (0, 0, 0, 55))
    cross(0, 0, CHARCOAL)
    dimple = half * 0.42
    draw.ellipse(
        (cx - dimple, cy - dimple, cx + dimple, cy + dimple), fill=CHARCOAL_LIGHT
    )

    cap = unit * 0.27
    for ox, oy in ((unit * 0.95, unit * 0.42), (unit * 1.45, -unit * 0.18)):
        x, y = cx + ox, cy + oy
        draw.ellipse((x - cap, y - cap + drop, x + cap, y + cap + drop), fill=(0, 0, 0, 55))
        draw.ellipse((x - cap, y - cap, x + cap, y + cap), fill=RED_DARK)
        inner = cap * 0.87
        draw.ellipse((x - inner, y - inner, x + inner, y + inner), fill=RED)
        draw.ellipse(
            (x - inner * 0.8, y - inner * 0.85, x + inner * 0.8, y - inner * 0.1),
            fill=RED_LIGHT,
        )

    return img.crop(img.getbbox())


def centred(canvas, unit_fraction, size):
    """The glyph, scaled to a fraction of the canvas and optically centred."""
    mark = glyph(S * unit_fraction)
    scale = (S * 0.9) / max(mark.size)
    if scale < 1:
        mark = mark.resize(
            (round(mark.width * scale), round(mark.height * scale)), Image.LANCZOS
        )
    canvas.alpha_composite(
        mark, ((S - mark.width) // 2, (S - mark.height) // 2)
    )
    return canvas.resize((size, size), Image.LANCZOS)


def legacy(size):
    return centred(shell(S, round(S * 0.22)), 0.30, size)


def foreground(size):
    """Adaptive icon: the glyph alone.

    A launcher shows only the middle 72 of these 108 units and may mask that
    to a circle, so the art is sized to fill that circle without crossing the
    66-unit safe zone.
    """
    return centred(Image.new("RGBA", (S, S), (0, 0, 0, 0)), 0.21, size)


def round_icon(size):
    return centred(shell(S, round(S * 0.5)), 0.27, size)


def monochrome(size):
    """Android 13 themed icons: one silhouette the system tints itself."""
    art = centred(Image.new("RGBA", (S, S), (0, 0, 0, 0)), 0.21, size)
    flat = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    flat.putalpha(art.getchannel("A").point(lambda a: 255 if a > 110 else 0))
    return flat


# Android densities: (folder suffix, legacy px, adaptive-layer px).
DENSITIES = [
    ("mdpi", 48, 108),
    ("hdpi", 72, 162),
    ("xhdpi", 96, 216),
    ("xxhdpi", 144, 324),
    ("xxxhdpi", 192, 432),
]


def write_resources(res: Path) -> None:
    for suffix, square, layer in DENSITIES:
        folder = res / f"mipmap-{suffix}"
        folder.mkdir(parents=True, exist_ok=True)
        legacy(square).save(folder / "ic_launcher.png")
        round_icon(square).save(folder / "ic_launcher_round.png")
        foreground(layer).save(folder / "ic_launcher_foreground.png")
        monochrome(layer).save(folder / "ic_launcher_monochrome.png")

    anydpi = res / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    adaptive = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
"""
    (anydpi / "ic_launcher.xml").write_text(adaptive)
    (anydpi / "ic_launcher_round.xml").write_text(adaptive)

    values = res / "values"
    values.mkdir(parents=True, exist_ok=True)
    (values / "ic_launcher_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<resources>\n"
        '    <color name="ic_launcher_background">#CFCBC0</color>\n'
        "</resources>\n"
    )


if __name__ == "__main__":
    target = Path(sys.argv[1])
    if target.name == "res":
        write_resources(target)
        print(f"wrote launcher icons into {target}")
    else:
        legacy(512).save(target / "preview-legacy.png")
        round_icon(512).save(target / "preview-round.png")
        foreground(512).save(target / "preview-foreground.png")
        monochrome(512).save(target / "preview-monochrome.png")
        legacy(48).resize((192, 192), Image.NEAREST).save(target / "preview-48.png")
