"""由 assets/plush/ 的布偶風圖合成 App 圖示與啟動畫面。需要 Pillow。
先跑 tools/make_plush_assets.py 再跑這支。"""
import pathlib
from PIL import Image, ImageDraw, ImageFont
root = pathlib.Path(__file__).resolve().parent.parent
P = root / "assets/plush"

def felt(w, h):
    t = Image.open(P / "table_portrait.jpg").convert("RGB")
    c = t.crop((int(t.width * 0.2), int(t.height * 0.3), int(t.width * 0.8), int(t.height * 0.3 + t.width * 0.6)))
    return c.resize((w, h), Image.LANCZOS).convert("RGBA")

def card(name, h, angle):
    im = Image.open(P / f"{name}.png").convert("RGBA")
    im = im.resize((int(h * im.width / im.height), h), Image.LANCZOS)
    sh = Image.new("RGBA", (im.width + 40, im.height + 40), (0, 0, 0, 0))
    sh.paste(Image.new("RGBA", im.size, (0, 0, 0, 110)), (24, 30), im)
    from PIL import ImageFilter
    sh = sh.filter(ImageFilter.GaussianBlur(8))
    sh.alpha_composite(im, (20, 20))
    return sh.rotate(angle, resample=Image.BICUBIC, expand=True)

def icon(size):
    bg = felt(size, size)
    k = size / 1024
    b = card("back", int(640 * k), 12)
    f = card("K_hearts", int(660 * k), -8)
    bg.alpha_composite(b, (int(150 * k), int(150 * k)))
    bg.alpha_composite(f, (int(360 * k), int(200 * k)))
    return bg

sq = icon(1024).convert("RGB")
sq.save(root / "assets/icon-1024-square.png")
ic = icon(256)
m = Image.new("L", (256, 256), 0)
ImageDraw.Draw(m).rounded_rectangle((0, 0, 255, 255), 56, fill=255)
ic.putalpha(m)
ic.save(root / "assets/icon.png")
splash = Image.new("RGBA", (800, 600), "#123a20")
ic2 = icon(240)
m2 = Image.new("L", (240, 240), 0)
ImageDraw.Draw(m2).rounded_rectangle((0, 0, 239, 239), 52, fill=255)
ic2.putalpha(m2)
splash.alpha_composite(ic2, (280, 130))
d = ImageDraw.Draw(splash)
font = ImageFont.truetype(str(root / "assets/fonts/PaperCoveRound.ttf"), 46)
t = "紙灣接龍"
w = d.textlength(t, font=font)
d.text(((800 - w) / 2, 400), t, font=font, fill="#f6ecd6", stroke_width=4, stroke_fill="#5c111c")
splash.convert("RGB").save(root / "assets/splash.png")
print("ok")
