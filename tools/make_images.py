"""由 assets/icon.svg 產生啟動畫面與 1024 方形圖示（皆為本作自製圖形）。需要 cairosvg、Pillow。"""
import io, pathlib, cairosvg
from PIL import Image, ImageDraw, ImageFont
root = pathlib.Path(__file__).resolve().parent.parent
svg = (root / "assets/icon.svg").read_bytes()
def render(size, square=False, no_wave=False):
    data = svg
    if no_wave:  # 啟動畫面不畫海浪色塊，避免方角
        data = data.replace(b'fill="#2c6a6f"', b'fill="#1f4a4f"')
    if square:  # App Store 圖示需要方形、不可有透明
        data = svg.replace(b'rx="56" fill="#1f4a4f"', b'fill="#1f4a4f"')
    png = cairosvg.svg2png(bytestring=data, output_width=size, output_height=size)
    return Image.open(io.BytesIO(png)).convert("RGBA")
sq = render(1024, True).convert("RGB")
sq.save(root / "assets/icon-1024-square.png")
splash = Image.new("RGB", (800, 600), "#1f4a4f")
ic = render(220, no_wave=True)
splash.paste(ic, (290, 150), ic)
d = ImageDraw.Draw(splash)
font = ImageFont.truetype(str(root / "assets/fonts/PaperCoveUI-Bold.ttf"), 40)
t = "紙灣接龍"
w = d.textlength(t, font=font)
d.text(((800 - w) / 2, 395), t, font=font, fill="#f3ecdc")
splash.save(root / "assets/splash.png")
print("ok")
