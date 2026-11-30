"""Rebuilds the bundled M PLUS Rounded 1c subsets in assets/fonts/.

Keeps Latin, punctuation, arrows, kana and full-width forms, every
character of the Japanese character set of Windows and most office data
(Shift_JIS / CP932: JIS level 1 and 2 kanji plus the NEC and IBM extras such
as 髙 and 﨑) that the font has, every character used in
lib/src/l10n/app_ja.arb and the characters of Japanese dates.

The JIS kanji are there for texts that come from the server: checklist
questions (「12時間以内にお酒を飲んでいません」), stop, route and operator
names, notes (vehicle-app#48). A character the font does not have at all
(about 4,960 kanji are in it) is drawn by the phone's own Japanese font
(fontFamilyFallback in lib/src/ui/theme.dart). Run it again after changing
the Japanese texts:

    uv run --with fonttools python tool/subset_fonts.py [path/to/brand/fonts]

The source fonts are the full TTFs of the buspilot-org/brand repository
(default: ../brand/fonts next to this repository's clone).
"""

import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WEIGHTS = ["Medium", "Bold", "ExtraBold"]

# Latin-1, Latin Extended-A (macrons in romanised names: Kōbe, Ōsaka),
# general punctuation, euro, arrows, CJK punctuation, kana,
# full-width forms.
BASE_RANGES = [
    "U+0020-007E",
    "U+00A0-00FF",
    "U+0100-017F",
    "U+2000-206F",
    "U+20AC",
    "U+2190-2193",
    "U+3000-303F",
    "U+3041-30FF",
    "U+FF01-FF60",
]


# Characters of dates and times formatted by intl (DateFormat in Japanese,
# for example 11月30日(月)), which are not in the .arb texts.
DATE_TEXT = "年月日時分秒曜火水木金土午前後"


def jis_text() -> str:
    """Every double-byte character of CP932 (JIS X 0208 plus NEC/IBM extras)."""
    chars = set()
    for lead in [*range(0x81, 0xA0), *range(0xE0, 0xFD)]:
        for trail in range(0x40, 0xFD):
            try:
                chars.add(bytes([lead, trail]).decode("cp932"))
            except UnicodeDecodeError:
                pass
    return "".join(chars)


def arb_text() -> str:
    arb = json.loads((ROOT / "lib/src/l10n/app_ja.arb").read_text("utf-8"))
    return "".join(v for k, v in arb.items() if not k.startswith("@") and isinstance(v, str))


def main() -> None:
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT.parent / "brand" / "fonts"
    text = "".join(sorted({c for c in arb_text() + DATE_TEXT + jis_text() if ord(c) > 0x7E}))
    for weight in WEIGHTS:
        out = ROOT / "assets/fonts" / f"MPLUSRounded1c-{weight}.ttf"
        subprocess.run(
            [
                sys.executable,
                "-m",
                "fontTools.subset",
                str(src / f"MPLUSRounded1c-{weight}.ttf"),
                f"--output-file={out}",
                f"--unicodes={','.join(BASE_RANGES)}",
                f"--text={text}",
            ],
            check=True,
        )
        print(f"{out.relative_to(ROOT)}: {out.stat().st_size} bytes")


if __name__ == "__main__":
    main()
