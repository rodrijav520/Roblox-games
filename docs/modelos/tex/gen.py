# Genera las manchas con transparencia para Config.Textures (se suben a Roblox a mano y se pone el id).
# Uso: python docs/modelos/tex/gen.py   (necesita Pillow)
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
S = 1024


def blob(draw, cx, cy, r, rng, rough=0.22):
    """Contorno irregular: un circulo con radio que varia suave."""
    waves = [(rng.randint(2, 9), rng.uniform(0, 6.28), rng.uniform(0.02, rough / 2)) for _ in range(5)]
    pts = []
    for i in range(180):
        a = i / 180 * math.tau
        k = 1 + sum(amp * math.sin(n * a + ph) for n, ph, amp in waves)
        pts.append((cx + math.cos(a) * r * k, cy + math.sin(a) * r * k))
    draw.polygon(pts, fill=255)


def paint(mask, color, alpha):
    layer = Image.new("RGBA", (S, S), color + (0,))
    layer.putalpha(mask.point(lambda v: int(v * alpha / 255)))
    return layer


def stain(name, seed, body, edge, shine, alpha):
    rng = random.Random(seed)
    mask = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(mask)
    blob(d, 512, 512, 250, rng)
    for _ in range(5):
        a = rng.uniform(0, math.tau)
        blob(d, 512 + math.cos(a) * 190, 512 + math.sin(a) * 190, rng.uniform(70, 140), rng)
    for _ in range(46):  # gotas y salpicaduras
        a, dist = rng.uniform(0, math.tau), rng.uniform(300, 480)
        blob(d, 512 + math.cos(a) * dist, 512 + math.sin(a) * dist, rng.choice([5, 7, 9, 12, 18, 26]), rng, 0.3)
    mask = mask.filter(ImageFilter.GaussianBlur(1.5))
    img = paint(mask, body, alpha)
    # Borde mas oscuro (donde el liquido se seca)
    inner = mask.filter(ImageFilter.MinFilter(17))
    img = Image.alpha_composite(img, paint(ImageChops.subtract(mask, inner).filter(ImageFilter.GaussianBlur(3)), edge, 235))
    # Brillos
    gloss = Image.new("L", (S, S), 0)
    g = ImageDraw.Draw(gloss)
    for _ in range(9):
        x, y = rng.uniform(330, 690), rng.uniform(330, 690)
        w = rng.uniform(20, 90)
        g.arc([x - w, y - w / 2, x + w, y + w / 2], 190, 300, fill=255, width=rng.randint(4, 10))
    gloss = ImageChops.multiply(gloss.filter(ImageFilter.GaussianBlur(3)), inner)
    img = Image.alpha_composite(img, paint(gloss, shine, 170))
    img.save(os.path.join(HERE, name), optimize=True)


def footprint(name):
    rng = random.Random(7)
    w, h = 512, 1024
    mask = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(mask)
    d.ellipse([96, 170, 420, 640], fill=255)   # suela
    d.ellipse([140, 690, 372, 950], fill=255)  # talon
    for i, x in enumerate((130, 220, 310, 392)):
        d.ellipse([x - 34, 70 + abs(i - 1.5) * 28, x + 34, 170 + abs(i - 1.5) * 28], fill=255)
    for y in range(250, 640, 70):              # dibujo de la suela
        d.line([90, y, 256, y + 40, 430, y], fill=60, width=20)
    for _ in range(900):                       # lodo disparejo
        x, y, r = rng.randrange(w), rng.randrange(h), rng.randint(2, 9)
        d.ellipse([x - r, y - r, x + r, y + r], fill=0 if rng.random() < 0.75 else 200)
    mask = mask.filter(ImageFilter.GaussianBlur(2))
    img = Image.new("RGBA", (w, h), (92, 64, 40, 0))
    img.putalpha(mask.point(lambda v: int(v * 0.9)))
    img.save(os.path.join(HERE, name), optimize=True)


stain("spill.png", 11, (146, 80, 32), (74, 34, 12), (255, 232, 196), 175)
stain("puddle.png", 23, (14, 17, 22), (38, 40, 44), (170, 190, 210), 225)
footprint("footprint.png")
