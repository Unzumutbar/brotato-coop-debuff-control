"""Renders art/preview.png, the Steam Workshop preview image (1024x1024, original artwork).

Four glowing player rings, as in a four-player co-op run: only the red one carries the debuff (-50%),
the other three keep their full 100%.
"""
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

SIZE = 1024
HERE = os.path.dirname(os.path.abspath(__file__))
FONTS = os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts")

DEBUFF = (255, 77, 94)
PLAYERS = [(63, 202, 252), (255, 206, 70), (120, 230, 90)]
ACCENT = (255, 140, 60)
WHITE = (250, 244, 236)


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name), size)


def background():
    img = Image.new("RGB", (SIZE, SIZE), (12, 8, 14))
    glow = Image.new("RGB", (SIZE, SIZE), (0, 0, 0))
    d = ImageDraw.Draw(glow)
    d.ellipse((132, 262, 892, 1022), fill=(78, 30, 34))
    glow = glow.filter(ImageFilter.GaussianBlur(170))
    return Image.blend(img, glow, 0.9)


def add_glowing(img, draw_fn, blur=18, strength=2):
    layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(layer))
    blurred = layer.filter(ImageFilter.GaussianBlur(blur))
    for _ in range(strength - 1):
        blurred = Image.alpha_composite(blurred, layer.filter(ImageFilter.GaussianBlur(blur)))
    img = Image.alpha_composite(img, blurred)
    return Image.alpha_composite(img, layer)


def text_at(draw, center_x, y, text, fnt, fill):
    box = draw.textbbox((0, 0), text, font=fnt)
    draw.text((center_x - (box[2] - box[0]) / 2 - box[0], y - box[1]), text, font=fnt, fill=fill)


def centered_text(draw, y, text, fnt, fill):
    text_at(draw, SIZE / 2, y, text, fnt, fill)


def main():
    img = background().convert("RGBA")

    # Four player rings in a 2x2 grid; the first one carries the debuff.
    cx, cy, gap, radius, width = SIZE // 2, 680, 142, 112, 16
    centers = [(cx - gap, cy - gap), (cx + gap, cy - gap), (cx - gap, cy + gap), (cx + gap, cy + gap)]
    colors = [DEBUFF] + PLAYERS
    value_font = font("ariblk.ttf", 48)
    for (x, y), color in zip(centers, colors):
        img = add_glowing(
            img,
            lambda d, x=x, y=y, c=color: d.ellipse((x - radius, y - radius, x + radius, y + radius), outline=c + (255,), width=width),
            blur=16,
        )
        label = "-50%" if color == DEBUFF else "100%"
        fill = WHITE if color == DEBUFF else color
        img = add_glowing(
            img, lambda d, x=x, y=y, t=label, f=fill: text_at(d, x, y - 25, t, value_font, f + (255,)), blur=10
        )

    # Title on two lines.
    title_font = font("ariblk.ttf", 104)
    for y, line in ((48, "CO-OP DEBUFF"), (166, "CONTROL")):
        img = add_glowing(img, lambda d, y=y, t=line: centered_text(d, y, t, title_font, ACCENT + (255,)), blur=22, strength=3)
        centered_text(ImageDraw.Draw(img), y, line, title_font, WHITE)

    # Subtitle: the two ways of handling a debuff.
    d = ImageDraw.Draw(img)
    sub_font = font("seguibl.ttf", 48)
    parts = [("ONLY THAT CHARACTER", DEBUFF), ("   OR   ", WHITE), ("OFF", PLAYERS[0])]
    widths = [d.textlength(text, font=sub_font) for text, _ in parts]
    x = (SIZE - sum(widths)) / 2
    for (text, color), w in zip(parts, widths):
        d.text((x, 318), text, font=sub_font, fill=color)
        x += w

    img.convert("RGB").save(os.path.join(HERE, "preview.png"), optimize=True)


if __name__ == "__main__":
    main()
