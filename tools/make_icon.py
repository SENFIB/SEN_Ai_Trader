from PIL import Image, ImageDraw, ImageFont
import os

S = 1024
img = Image.new("RGB", (S, S))
d = ImageDraw.Draw(img)

# پس‌زمینه گرادیان
for y in range(S):
    t = y / S
    d.line([(0, y), (S, y)], fill=(int(10 + 35 * t), int(12 + 8 * t), int(38 + 70 * t)))

# حلقه نئونی
d.ellipse([90, 90, S - 90, S - 90], outline=(0, 229, 200), width=10)

# کندل‌ها: (x, low, high, open, close)
candles = [
    (260, 640, 780, 740, 680),
    (390, 560, 740, 690, 600),
    (520, 470, 650, 600, 510),
    (650, 380, 560, 510, 420),
    (780, 270, 470, 430, 310),
]
for x, lo, hi, op, cl in candles:
    up = cl < op
    col = (0, 230, 150) if up else (255, 85, 115)
    d.line([(x, lo - 60), (x, hi - 60)], fill=col, width=10)
    d.rounded_rectangle([x - 36, min(op, cl) - 60, x + 36, max(op, cl) - 60], 10, fill=col)

# فلش رشد
d.line([(220, 700), (470, 520), (600, 560), (830, 250)], fill=(255, 255, 255), width=14, joint="curve")
d.polygon([(870, 205), (770, 235), (845, 315)], fill=(255, 255, 255))

# متن SEN
font = None
for p in [
    "C:/Windows/Fonts/arialbd.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
]:
    if os.path.exists(p):
        font = ImageFont.truetype(p, 210)
        break
if font is None:
    font = ImageFont.load_default(size=210)
text = "SEN"
w = d.textlength(text, font=font)
d.text(((S - w) / 2, 740), text, font=font, fill=(0, 229, 200))

os.makedirs("assets", exist_ok=True)
img.save("assets/icon.png")
print("icon ok")
