#!/usr/bin/env python3
"""Build every Manabee app icon from the one 1024 master.

The master is assets/icon/manabee-icon-1024.png: 1024x1024, the pinned mascot
(seed 207415, gene in assets/icon/manabee-gene-207415.json) in the sitting pose Al
chose for every shelf mascot on 26 Dec 2026 (tk-c848), rendered from the 3D
critter by tool/render_icon.mjs, on Night's obsidian. Ported from Kaopop's, which
came from Filefoto's tool/make_critter_icons.py. Nothing here draws or poses the mascot: everything
below is cut from the master.

No mask is applied: every output is the full square, and the launcher (or Play)
applies its own shape.

Writes:
* android/.../mipmap-<density>/ic_launcher.png -- legacy launcher icon, the full square
* android/.../mipmap-<density>/ic_launcher_foreground.png -- adaptive foreground (API 26+):
  108dp canvas, the full square scaled into the central 72dp a launcher shows, so
  the visible icon is exactly the master (before the launcher's mask)
* android/.../mipmap-<density>/ic_launcher_background.png -- adaptive background, the
  master's own edge colour
* android/.../mipmap-anydpi-v26/ic_launcher.xml pointing at both layers
* docs/play/icon-512.png -- Play Store high-res icon, 512x512 32-bit PNG

Usage:  python3 tool/make_icons.py
"""

import pathlib
import sys
from collections import Counter

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res"
MASTER = ROOT / "assets" / "icon" / "manabee-icon-1024.png"

LEGACY = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
ADAPTIVE = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}

ADAPTIVE_XML = """<?xml version="1.0" encoding="utf-8"?>
<!-- Manabee: the pinned mascot (seed 207415), sitting. Built by tool/make_icons.py. -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
"""


def sized(im, px):
    return im.resize((px, px), Image.LANCZOS)


def edge_colour(im):
    """The background: the commonest colour along the left and right edges."""
    w, h = im.size
    px = [im.getpixel((x, y)) for y in range(0, h, 4) for x in (0, 1, 2, w - 3, w - 2, w - 1)]
    return Counter(px).most_common(1)[0][0]


def foreground(full, px):
    """108dp adaptive layer: the full square in the central 72dp, the rest clear."""
    canvas = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    inner = round(px * 72 / 108)
    off = (px - inner) // 2
    canvas.paste(sized(full, inner).convert("RGBA"), (off, off))
    return canvas


def main():
    if not MASTER.exists():
        sys.exit(f"no master icon: export the 1024x1024 PNG to {MASTER.relative_to(ROOT)}")
    full = Image.open(MASTER).convert("RGB")
    if full.size != (1024, 1024):
        sys.exit(f"expected 1024x1024, got {full.size[0]}x{full.size[1]}")
    bg = edge_colour(full)
    for density, px in ADAPTIVE.items():
        d = RES / f"mipmap-{density}"
        d.mkdir(parents=True, exist_ok=True)
        foreground(full, px).save(d / "ic_launcher_foreground.png", optimize=True)
        Image.new("RGB", (px, px), bg).save(d / "ic_launcher_background.png", optimize=True)
    for density, px in LEGACY.items():
        sized(full, px).save(RES / f"mipmap-{density}" / "ic_launcher.png", optimize=True)
    anydpi = RES / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(ADAPTIVE_XML)
    (ROOT / "docs" / "play").mkdir(parents=True, exist_ok=True)
    sized(full, 512).convert("RGBA").save(ROOT / "docs" / "play" / "icon-512.png", optimize=True)
    print("background", "#%02X%02X%02X" % bg)
    print("written: android mipmaps (legacy + adaptive), docs/play/icon-512.png")


if __name__ == "__main__":
    main()
