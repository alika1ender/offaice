#!/usr/bin/env python3
"""Draws the coffee cup icon: writes icon.icns and assets/logo.png. Needs Pillow and iconutil."""
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
INK, WHITE, SHADE, EDGE = "#12294d", "#ffffff", "#d3e4f8", "#a9c6ea"
COFFEE, CREMA, STEAM = "#5a3425", "#9a6240", "#d9ecff"
COLORS = {"#": INK, "w": WHITE, "s": SHADE, "e": EDGE, "c": COFFEE, "l": CREMA, "~": STEAM}
CUP = """
.....~~...~~........
....~~...~~.........
....~~...~~.........
.....~~...~~........
.....~~...~~........
....~~...~~.........
....................
..############......
.#llccccccccll#.....
.##############.....
.#wwwwwwwwwwse####..
.#wwwwwwwwwwse#www#.
.#wwwwwwwwwwse###w#.
.#wwwwwwwwwwse#.#w#.
.#wwwwwwwwwwse#.#w#.
.#wwwwwwwwwwse###w#.
.#wwwwwwwwwwse#www#.
.##wwwwwwwwse#####..
..############......
####################
#wwwwwwwwwwwwwwwwse#
.##################.
""".split()
assert all(len(row) == 20 for row in CUP)


def draw(size, margin, cell):
    """Paints at 1024 px so every pixel of the cup lands on whole pixels."""
    top, low = (0x5A, 0xC8, 0xFA), (0x00, 0x7A, 0xFF)
    fill = Image.new("RGBA", (1024, 1024))
    pen = ImageDraw.Draw(fill)
    for y in range(1024):
        t = min(1, max(0, (y - margin) / (1024 - 2 * margin)))
        pen.line([(0, y), (1024, y)], tuple(round(a + (b - a) * t) for a, b in zip(top, low)))
    side = 1024 - 2 * margin
    mask = Image.new("L", (2048, 2048))
    ImageDraw.Draw(mask).rounded_rectangle(
        (2 * margin, 2 * margin, 2048 - 2 * margin - 1, 2048 - 2 * margin - 1), side * 0.45, 255)
    icon = Image.new("RGBA", (1024, 1024))
    icon.paste(fill, (0, 0), mask.resize((1024, 1024), Image.LANCZOS))
    pen = ImageDraw.Draw(icon)
    left, up = (1024 - 20 * cell) // 2, (1024 - len(CUP) * cell) // 2
    for y, row in enumerate(CUP):
        for x, key in enumerate(row):
            if key != ".":
                a, b = left + x * cell, up + y * cell
                pen.rectangle((a, b, a + cell - 1, b + cell - 1), COLORS[key])
    return icon.resize((size, size), Image.LANCZOS) if size != 1024 else icon


with tempfile.TemporaryDirectory() as folder:
    icons = Path(folder) / "icon.iconset"
    icons.mkdir()
    for size in (16, 32, 128, 256, 512):
        draw(size, 100, 28).save(icons / f"icon_{size}x{size}.png")
        draw(size * 2, 100, 28).save(icons / f"icon_{size}x{size}@2x.png")
    subprocess.run(["iconutil", "-c", "icns", icons, "-o", ROOT / "icon.icns"], check=True)
draw(256, 0, 36).save(ROOT / "assets/logo.png")
