#!/usr/bin/env python3
"""Rebuild the Android launcher icon PNGs from the brand repo's Crew icon SVGs.

Usage: python3 tool/launcher_icons.py <path to buspilot-org/brand clone>

Reads icons/android/crew/ic_launcher_{foreground,monochrome}.svg (108 dp
canvas) and play-store.svg, and writes, for every density:

- mipmap-*/ic_launcher_foreground.png and ic_launcher_monochrome.png: the
  adaptive layers (108 dp), used on Android 8+ via mipmap-anydpi-v26.
- mipmap-*/ic_launcher.png: the legacy icon (48 dp) for Android 7 and older,
  play-store.svg (the full-bleed Play listing artwork) with rounded corners.

The tile colour itself lives in values/ic_launcher_background.xml.
Needs rsvg-convert (librsvg) on PATH. The committed PNGs were made with
rsvg-convert 2.63; another version may give slightly different pixels.
"""

import re
import subprocess
import sys
import tempfile
from pathlib import Path

RES = Path(__file__).resolve().parent.parent / "android/app/src/main/res"
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
# Corner radius of the legacy tile, as a share of its side (same as the earlier Arrival icon).
CORNER = 0.23


def inner(svg_text: str) -> str:
    """The SVG's content without the outer <svg> element (expects a bare <svg> root)."""
    body = re.sub(r"^\s*<svg[^>]*>|</svg>\s*$", "", svg_text.strip())
    if "<svg" in body or "<?xml" in body:
        sys.exit("expected an SVG file that starts with its <svg> root element")
    return body


def check_canvas(svg: Path, view_box: str) -> None:
    if f'viewBox="{view_box}"' not in svg.read_text():
        sys.exit(f"{svg.name}: expected viewBox {view_box}")


def render(svg: Path, size: int, out: Path) -> None:
    subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", str(out), str(svg)], check=True)


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    src = Path(sys.argv[1]) / "icons/android/crew"
    fg, mono = (src / f"ic_launcher_{n}.svg" for n in ("foreground", "monochrome"))
    for layer in (fg, mono):
        check_canvas(layer, "0 0 108 108")
    check_canvas(src / "play-store.svg", "0 0 48 48")
    play = (src / "play-store.svg").read_text()
    legacy = (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
        f'<defs><clipPath id="tile"><rect width="48" height="48" rx="{48 * CORNER:g}"/></clipPath></defs>'
        f'<g clip-path="url(#tile)">{inner(play)}</g></svg>'
    )
    with tempfile.TemporaryDirectory() as tmp:
        legacy_svg = Path(tmp) / "legacy.svg"
        legacy_svg.write_text(legacy)
        for density, scale in DENSITIES.items():
            out = RES / f"mipmap-{density}"
            render(fg, round(108 * scale), out / "ic_launcher_foreground.png")
            render(mono, round(108 * scale), out / "ic_launcher_monochrome.png")
            render(legacy_svg, round(48 * scale), out / "ic_launcher.png")


if __name__ == "__main__":
    main()
