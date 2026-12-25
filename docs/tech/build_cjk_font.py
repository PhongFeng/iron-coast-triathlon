"""Run ~/.smitharness/venv/bin/python docs/tech/build_cjk_font.py [source_dir].

fontTools 4.69.1. Inputs from google/fonts, SIL OFL 1.1 (game/assets/fonts/OFL.txt).
Both have fsType 0. Hiragino Sans GB (8) and STHeiti Medium (0) have no
redistribution grant in their name tables. Embedding flags alone don't suffice.
The optional directory supplies cached sc.ttf and emoji.ttf for offline builds.
"""
import hashlib
import io
import json
from pathlib import Path
import sys
from urllib.request import urlopen

from fontTools import subset
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.transformPen import TransformPen
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[2]
BASE = "https://raw.githubusercontent.com/google/fonts/main/ofl/"
SOURCES = {
    "sc": ("notosanssc/NotoSansSC", "a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da"),
    "emoji": ("notoemoji/NotoEmoji", "de6c18832938afc99caf132b39d6a30a19bac7f2e812e28db2535b4608d27551"),
}


def load(name, codes):
    path, digest = SOURCES[name]
    if len(sys.argv) > 1:
        data = (Path(sys.argv[1]) / (name + ".ttf")).read_bytes()
    else:
        data = urlopen(BASE + path + "%5Bwght%5D.ttf", timeout=90).read()
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError("Unexpected source revision: " + name)
    font = TTFont(io.BytesIO(data), recalcTimestamp=False)
    assert font["OS/2"].fsType == 0
    options = subset.Options()
    options.name_IDs += [13, 14]
    options.layout_features = []
    options.hinting = False
    sub = subset.Subsetter(options)
    sub.populate(unicodes=codes)
    sub.subset(font)
    instantiateVariableFont(font, {"wght": 500}, inplace=True)
    return font


def build():
    script = (ROOT / "game/scripts/i18n.gd").read_text()
    codes = set(range(32, 127))
    for key in ("EN", "ZH", "SYMBOLS"):
        value, _ = json.JSONDecoder().raw_decode(script.split(f"const {key} := ")[1])
        text = value if isinstance(value, str) else "".join(value.values())
        codes.update(ord(c) for c in text if c.isprintable())
    font = load("sc", codes)
    missing = codes.difference(font.getBestCmap())
    if missing:
        add_symbols(font, missing)
    names = font["name"]
    license_text = (ROOT / "game/assets/fonts/OFL.txt").read_text()
    names.setName(license_text, 13, 3, 1, 0x409)
    for index, value in {0: "Copyright 2014-2021 Adobe. Copyright 2013 Google LLC.",
                         1: "Iron Coast UI", 2: "Regular", 3: "IronCoastUI-Regular",
                         4: "Iron Coast UI", 6: "IronCoastUI-Regular"}.items():
        names.setName(value, index, 3, 1, 0x409)
    font.recalcTimestamp = False
    output = io.BytesIO()
    font.save(output)
    assert codes <= TTFont(output).getBestCmap().keys()
    data = output.getvalue()
    assert len(data) < 500_000
    (ROOT / "game/assets/fonts/ui_cjk.ttf").write_bytes(data)
    print(len(codes), "characters,", len(data), "bytes,", hashlib.sha256(data).hexdigest())


def add_symbols(font, missing):
    from fontTools.ttLib.tables._c_m_a_p import CmapSubtable
    emoji = load("emoji", missing)
    glyphs = emoji.getGlyphSet()
    scale = font["head"].unitsPerEm / emoji["head"].unitsPerEm
    full = CmapSubtable.newSubtable(12)
    full.platformID, full.platEncID, full.language = 3, 10, 0
    full.cmap = font.getBestCmap().copy()
    font["cmap"].tables.append(full)
    for code in sorted(missing):
        src = glyphs[emoji.getBestCmap()[code]]
        name = f"u{code:05X}"
        pen = TTGlyphPen(None)
        src.draw(TransformPen(pen, (scale, 0, 0, scale, 0, 0)))
        glyph = pen.glyph()
        font["glyf"][name] = glyph
        glyph.recalcBounds(font["glyf"])
        font["hmtx"][name] = (round(src.width * scale), glyph.xMin)
        if "vmtx" in font:
            font["vmtx"][name] = (font["head"].unitsPerEm, 0)
        for table in font["cmap"].tables:
            if table.isUnicode() and (code <= 65535 or table.format == 12):
                table.cmap[code] = name


if __name__ == "__main__":
    build()
