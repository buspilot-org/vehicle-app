#!/usr/bin/env python3
"""Rebuild the Android launcher icon PNGs from the brand repo's Crew icon files.

Usage: python3 tool/launcher_icons.py <path to buspilot-org/brand clone>

Reads icons/android/crew/ic_launcher_{foreground,monochrome}.svg (108 dp
canvas) and the brand's legacy mipmaps, and writes, for every density:

- mipmap-*/ic_launcher_foreground.png and ic_launcher_monochrome.png: the
  adaptive layers (108 dp), used on Android 8+ via mipmap-anydpi-v26.
- mipmap-*/ic_launcher.png: the legacy icon (48 dp) for Android 7 and older,
  copied unchanged from the brand's icons/android/crew/mipmap-*/ (the Play
  artwork on a tile with rounded corners, made by the brand's build script).

The tile colour itself lives in values/ic_launcher_background.xml.
Needs rsvg-convert (librsvg) on PATH. The committed PNGs were made with
rsvg-convert 2.63; another version may give slightly different pixels.
"""

import shutil
import subprocess
import sys
from pathlib import Path

RES = Path(__file__).resolve().parent.parent / "android/app/src/main/res"
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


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
    legacy = {d: src / f"mipmap-{d}/ic_launcher.png" for d in DENSITIES}
    missing = [str(f) for f in (fg, mono, *legacy.values()) if not f.is_file()]
    if missing:
        sys.exit("missing in the brand clone:\n" + "\n".join(missing))
    if shutil.which("rsvg-convert") is None:
        sys.exit("rsvg-convert not found on PATH (brew install librsvg)")
    for layer in (fg, mono):
        check_canvas(layer, "0 0 108 108")
    for density, scale in DENSITIES.items():
        out = RES / f"mipmap-{density}"
        render(fg, round(108 * scale), out / "ic_launcher_foreground.png")
        render(mono, round(108 * scale), out / "ic_launcher_monochrome.png")
        shutil.copyfile(legacy[density], out / "ic_launcher.png")


if __name__ == "__main__":
    main()
