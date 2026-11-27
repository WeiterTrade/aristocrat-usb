#!/usr/bin/env python3
"""Генерация картинок темы (фон, подсветка, иконки).
Запуск: python3 _generate.py  (нужен Pillow и шрифты DejaVu)
Файлы кладутся рядом со скриптом."""
import os
from PIL import Image, ImageDraw, ImageFont

OUT = os.path.dirname(os.path.abspath(__file__))
BG = (7, 10, 13); TEAL = (45, 212, 191); FG = (215, 224, 232)
GREY = (139, 153, 166); DIM = (31, 42, 51)

sans_b = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
sans_r = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
mono_b = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"


def F(path, size):
    return ImageFont.truetype(path, size)


def background():
    W, H = 1920, 1080
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    for i in range(8):
        d.line([(W - 420 + i * 60, 0), (W - 120 + i * 60, 300)], fill=(13, 18, 23), width=2)
    d.text((120, 90), "ARISTOCRAT USB", font=F(sans_b, 76), fill=TEAL)
    d.text((124, 185), "Спасательная флешка  ·  Aristocrat TEAM", font=F(sans_r, 30), fill=GREY)
    d.line([(124, 240), (760, 240)], fill=TEAL, width=3)
    d.text((120, H - 70), "v1.0", font=F(mono_b, 24), fill=DIM)
    text = "by Олег Поляев"
    bb = d.textbbox((0, 0), text, font=F(sans_r, 26))
    d.text((W - (bb[2] - bb[0]) - 80, H - 70), text, font=F(sans_r, 26), fill=GREY)
    img.save(os.path.join(OUT, "background.png"))


def tile(name, w, h, color):
    Image.new("RGBA", (w, h), color + (255,)).save(os.path.join(OUT, name))


def selection():
    tile("select_c.png", 16, 16, TEAL)
    tile("select_n.png", 16, 6, TEAL); tile("select_s.png", 16, 6, TEAL)
    tile("select_e.png", 6, 16, TEAL); tile("select_w.png", 6, 16, TEAL)
    for c in ("nw", "ne", "sw", "se"):
        tile(f"select_{c}.png", 6, 6, TEAL)
    tile("scrollbar_c.png", 10, 16, DIM)
    tile("scrollbar_n.png", 10, 6, DIM); tile("scrollbar_s.png", 10, 6, DIM)
    tile("thumb_c.png", 10, 16, TEAL)
    tile("thumb_n.png", 10, 6, TEAL); tile("thumb_s.png", 10, 6, TEAL)


def icons():
    ico = os.path.join(OUT, "icons")
    os.makedirs(ico, exist_ok=True)

    def icon(name, color, glyph):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        dd = ImageDraw.Draw(im)
        dd.rounded_rectangle([2, 2, 29, 29], radius=7, fill=color + (255,))
        f = F(sans_b, 19)
        bb = dd.textbbox((0, 0), glyph, font=f)
        dd.text(((32 - (bb[2] - bb[0])) / 2 - bb[0], (32 - (bb[3] - bb[1])) / 2 - bb[1]),
                glyph, font=f, fill=(4, 16, 14, 255))
        im.save(os.path.join(ico, f"{name}.png"))

    icon("rescue", TEAL, "+")
    icon("tool", GREY, "T")
    icon("windows", (96, 165, 250), "W")
    icon("linux", (249, 115, 22), "L")


if __name__ == "__main__":
    background(); selection(); icons()
    print("Готово: фон, подсветка и иконки обновлены.")
