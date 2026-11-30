#!/usr/bin/env python3
"""把 Codex 產生的布偶風原圖縮成遊戲用尺寸，輸出到 assets/plush/。

用法：python3 tools/make_plush_assets.py <原圖資料夾>
- 牌（牌背、空白牌面、J/Q/K）：縮成 256x358，四角用圓角遮罩去掉原圖角落的底色。
- 花色：把白底去背（從邊緣做連通填色，不會把縫線的米白色吃掉），裁邊後縮到最長邊 160。
- 標題背景、牌桌：保留原尺寸（不放大），存成 JPEG（品質 90），另外合成一張橫向標題背景。
Godot 匯入時再壓成 WebP（見 assets/plush/*.import）。
"""
import sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

src = sys.argv[1]
dst = os.path.join(os.path.dirname(__file__), "..", "assets", "plush")
os.makedirs(dst, exist_ok=True)
CW, CH = 256, 358

def rounded_mask(w, h, r, ss=4):
    m = Image.new("L", (w * ss, h * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle((ss, ss, w * ss - 1 - ss, h * ss - 1 - ss), r * ss, fill=255)
    return m.resize((w, h), Image.LANCZOS)

def card(name):
    im = Image.open(os.path.join(src, name + ".png")).convert("RGB")
    # 原圖四邊緣約 3px 是底色，先切掉
    w, h = im.size
    im = im.crop((4, 4, w - 4, h - 4)).resize((CW, CH), Image.LANCZOS)
    out = im.convert("RGBA")
    out.putalpha(rounded_mask(CW, CH, int(CW * 0.065)))
    out.save(os.path.join(dst, name + ".png"), optimize=True)

def suit(name):
    im = Image.open(os.path.join(src, "suit_" + name + ".png")).convert("RGB")
    a = np.asarray(im).astype(np.int32)
    near_white = (a.min(axis=2) > 225) & ((a.max(axis=2) - a.min(axis=2)) < 30)
    lab, _ = ndimage.label(near_white)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    bg = np.isin(lab, list(border))
    # 邊緣再往外吃 2px、羽化 1.5px，去掉白邊
    fg = ~ndimage.binary_dilation(bg, iterations=2)
    alpha = Image.fromarray((fg * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5))
    out = im.convert("RGBA")
    out.putalpha(alpha)
    bbox = alpha.point(lambda v: 255 if v > 8 else 0).getbbox()
    out = out.crop(bbox)
    out.thumbnail((160, 160), Image.LANCZOS)
    pad = Image.new("RGBA", (out.width + 8, out.height + 8), (0, 0, 0, 0))
    pad.paste(out, (4, 4))
    pad.save(os.path.join(dst, "suit_" + name + ".png"), optimize=True)

def copy_bg(name):
    Image.open(os.path.join(src, name + ".png")).convert("RGB").save(os.path.join(dst, name + ".jpg"), quality=90, optimize=True)

def title_landscape():
    """橫向標題背景：用 title_bg 上方的素毛氈當底，右側放原圖下半部的插畫（邊緣羽化）。"""
    tb = Image.open(os.path.join(src, "title_bg.png")).convert("RGB")
    W, H = 1664, 936
    felt = tb.crop((0, 0, tb.width, int(tb.height * 0.30)))
    scale = max(W / felt.width, H / felt.height)
    felt = felt.resize((int(felt.width * scale) + 1, int(felt.height * scale) + 1), Image.LANCZOS)
    canvas = felt.crop((0, 0, W, H))
    art = tb.crop((0, int(tb.height * 0.36), tb.width, tb.height))
    s = H / art.height
    art = art.resize((int(art.width * s), H), Image.LANCZOS)
    m = Image.new("L", art.size, 255)
    d = ImageDraw.Draw(m)
    feather = 60
    for i in range(feather):
        v = int(255 * i / feather)
        d.line([(i, 0), (i, art.height)], fill=v)
        d.line([(art.width - 1 - i, 0), (art.width - 1 - i, art.height)], fill=v)
    top = Image.new("L", art.size, 255)
    dt = ImageDraw.Draw(top)
    for i in range(feather):
        dt.line([(0, i), (art.width, i)], fill=int(255 * i / feather))
    m = Image.fromarray(np.minimum(np.asarray(m), np.asarray(top)))
    canvas.paste(art, (W - art.width - 40, 0), m)
    canvas.convert("RGB").save(os.path.join(dst, "title_landscape.jpg"), quality=90, optimize=True)

for n in ["back", "face_blank"] + [f"{r}_{s}" for r in "KQJ" for s in ["spades", "hearts", "diamonds", "clubs"]]:
    card(n)
for s in ["spades", "hearts", "diamonds", "clubs"]:
    suit(s)
for n in ["title_bg", "table_portrait", "table_landscape"]:
    copy_bg(n)
title_landscape()
print("done", sorted(os.listdir(dst)))
