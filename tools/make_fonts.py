"""產生遊戲用字型子集：由 Noto Sans TC（SIL OFL 1.1）取固定字重並只保留遊戲內用到的字。
用法：python3 tools/make_fonts.py /path/to/NotoSansTC-VariableFont.ttf
需要 fontTools（pip install fonttools）。改了介面文字後要重跑。"""
import sys, pathlib, re
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from fontTools import subset

root = pathlib.Path(__file__).resolve().parent.parent
src = sys.argv[1]
round_src = sys.argv[2] if len(sys.argv) > 2 else None
chars = set(chr(c) for c in range(0x20, 0x7F))
chars |= set("，。、：；！？「」『』（）《》／—–…·＋×％　")
for p in (root / "scripts").rglob("*.gd"):
    for ch in p.read_text(encoding="utf-8"):
        if ord(ch) > 0x7F:
            chars.add(ch)
text = "".join(sorted(chars))
out_dir = root / "assets" / "fonts"
out_dir.mkdir(parents=True, exist_ok=True)
for weight, name in [(500, "Medium"), (800, "Bold")]:
    f = TTFont(src)
    if "fvar" in f:
        f = instancer.instantiateVariableFont(f, {"wght": weight})
    opts = subset.Options()
    opts.layout_features = ["*"]
    opts.name_IDs = ["*"]
    opts.notdef_outline = True
    s = subset.Subsetter(opts)
    s.populate(text=text)
    s.subset(f)
    # 改名：避免與原字型混淆（OFL 允許修改版，但不得冒用原名發行）
    fam = "PaperCove UI"
    for rec in f["name"].names:
        if rec.nameID in (1, 16):
            rec.string = fam
        elif rec.nameID in (4,):
            rec.string = f"{fam} {name}"
        elif rec.nameID in (6,):
            rec.string = f"PaperCoveUI-{name}"
        elif rec.nameID in (2, 17):
            rec.string = name
        elif rec.nameID == 3:
            rec.string = f"PaperCoveUI-{name};subset of Noto Sans TC"
    path = out_dir / f"PaperCoveUI-{name}.ttf"
    f.save(path)
    print(path, path.stat().st_size, "bytes,", len(text), "chars")

# 圓體（標題、按鈕）：jf open 粉圓（SIL OFL 1.1；漢字部分衍生自 Kosugi Maru，Apache-2.0）
# 保留字型名稱 'open huninn'、'huninn'、'Varela'、'Varela Round' 不得用於修改版 → 改名為 PaperCove Round
if round_src:
    f = TTFont(round_src)
    opts = subset.Options(); opts.layout_features = ["*"]; opts.name_IDs = ["*"]; opts.notdef_outline = True
    s = subset.Subsetter(opts); s.populate(text=text); s.subset(f)
    for rec in f["name"].names:
        if rec.nameID in (1, 4, 16, 18):
            rec.string = "PaperCove Round"
        elif rec.nameID == 6:
            rec.string = "PaperCoveRound-Regular"
        elif rec.nameID in (2, 17):
            rec.string = "Regular"
        elif rec.nameID == 3:
            rec.string = "PaperCoveRound-Regular;subset of jf open huninn 2.1"
    path = out_dir / "PaperCoveRound.ttf"
    f.save(path)
    print(path, path.stat().st_size, "bytes")
