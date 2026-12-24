# Superficies del patio (Store.Yard): relieve, color, normal y brillo calculados sobre medidas reales en studs.
#   python tools/yard/surfaces.py ground|west|east|back|planks [preview]
# Deja en tools/yard/out/: <nombre>_h.npy (relieve en studs) y <nombre>_{color,normal,orm}.jpg
# Despues tools/yard/yard.py (Blender) les da la forma y exporta el GLB. Solo usa numpy y Pillow.
import os, sys, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
os.makedirs(OUT, exist_ok=True)
F = np.float32
D = 104.0  # pixeles por stud
FONT = "C:/Windows/Fonts/"


class Field:
    """Lienzo de w x h studs. Fila 0 = arriba de la imagen."""

    def __init__(self, w, h, seed, d=D):
        self.w, self.h, self.d, self.seed = w, h, d, seed
        self.nx, self.ny = int(round(w * d / 8)) * 8, int(round(h * d / 8)) * 8
        self.x = (np.arange(self.nx, dtype=F) + 0.5)[None, :] / self.nx * w
        self.y = (np.arange(self.ny, dtype=F) + 0.5)[:, None] / self.ny * h
        fx = np.fft.rfftfreq(self.nx, w / self.nx).astype(F)[None, :]
        fy = np.fft.fftfreq(self.ny, h / self.ny).astype(F)[:, None]
        self.fx, self.fy = fx, fy

    def noise(self, k, lo, hi, slope=1.0, stretch=(1, 1)):
        """Ruido entre las frecuencias lo y hi (ciclos por stud), 0 a 1. slope alto = mas suave.
        stretch (1, 14): vetas verticales catorce veces mas largas que anchas."""
        r = np.random.default_rng(self.seed * 1000 + k)
        a = np.fft.rfft2(r.standard_normal((self.ny, self.nx), dtype=F))
        f = np.sqrt((self.fx * stretch[0]) ** 2 + (self.fy * stretch[1]) ** 2) + 1e-6
        a *= (f / lo) ** -slope * np.exp(-(f / hi) ** 4) * (1 - np.exp(-(f / lo) ** 4))
        n = np.fft.irfft2(a, s=(self.ny, self.nx)).astype(F)
        s = n.std() + 1e-9
        return np.clip(n / (s * 5) + 0.5, 0, 1)

    def cells(self, k, size, warp=None, jitter=0.9):
        """Voronoi: (distancia al borde en studs, id 0..1 por celda, distancia al centro)."""
        r = np.random.default_rng(self.seed * 77 + k)
        gx, gy = int(self.w / size) + 4, int(self.h / size) + 4
        px, py = r.random((gy, gx), dtype=F) * jitter, r.random((gy, gx), dtype=F) * jitter
        ids = r.random((gy, gx), dtype=F)
        X, Y = np.broadcast_to(self.x, (self.ny, self.nx)) / size + 1, np.broadcast_to(self.y, (self.ny, self.nx)) / size + 1
        if warp is not None:
            X, Y = X + warp[0] / size, Y + warp[1] / size
        X, Y = np.clip(X, 1, gx - 2.01), np.clip(Y, 1, gy - 2.01)
        ix, iy = X.astype(np.int32), Y.astype(np.int32)
        d1 = np.full(X.shape, 9, F)
        d2 = np.full(X.shape, 9, F)
        idd = np.zeros(X.shape, F)
        for j in (-1, 0, 1):
            for i in (-1, 0, 1):
                a, b = np.clip(iy + j, 0, gy - 1), np.clip(ix + i, 0, gx - 1)
                d = np.hypot(b + px[a, b] - X, a + py[a, b] - Y)
                near = d < d1
                d2 = np.where(near, d1, np.minimum(d2, d))
                idd = np.where(near, ids[a, b], idd)
                d1 = np.where(near, d, d1)
        return (d2 - d1) * size, idd, d1 * size

    def draw(self, fn, blur=0.0):
        """Dibuja con Pillow en studs. fn(draw, s) con s = pixeles por stud. Devuelve 0..1."""
        im = Image.new("L", (self.nx, self.ny), 0)
        fn(ImageDraw.Draw(im), self.nx / self.w)
        if blur:
            im = im.filter(ImageFilter.GaussianBlur(blur * self.d))
        return np.asarray(im, F) / 255


def step(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def rgb(*c):
    return np.array(c, F) / 255


def mix(a, b, t):
    return a + (b - a) * t[..., None]


def blur(a, studs, d):
    lo, hi = float(a.min()), float(a.max())
    k = max(1, int(studs * d / 6))
    im = Image.fromarray((a - lo) / (hi - lo + 1e-9))
    small = im.resize((max(8, im.size[0] // k), max(8, im.size[1] // k)), Image.BOX).filter(ImageFilter.GaussianBlur(studs * d / k)) if k > 1 else im
    if k == 1:  # PIL no desenfoca flotantes: se aproxima por reduccion
        small = im.resize((max(8, im.size[0] // 2), max(8, im.size[1] // 2)), Image.BOX)
    return np.asarray(small.resize(im.size, Image.BICUBIC), F) * (hi - lo) + lo


def soft(a, studs, d):
    """Desenfoque por reduccion y ampliacion (sirve en flotantes)."""
    k = max(2, int(studs * d))
    im = Image.fromarray(a.astype(F))
    s = im.resize((max(4, im.size[0] // k), max(4, im.size[1] // k)), Image.BOX)
    return np.asarray(s.resize(im.size, Image.BICUBIC), F)


def save(f, name, h, col, rough, size, strength=1.0, preview=False):
    d = f.d
    # rincones oscuros y aristas claras, sacados del relieve
    cav = h - soft(h, 0.12, d)
    cav2 = h - soft(h, 0.6, d)
    ao = np.clip(1 + cav * 9 + cav2 * 3.2, 0.35, 1.22)
    col = np.clip(col * ao[..., None], 0, 1)
    gy, gx = np.gradient(h, 1 / d)
    nx, ny, nz = -gx * strength, gy * strength, np.ones_like(h)
    l = np.sqrt(nx * nx + ny * ny + 1)
    n = np.stack([nx / l, ny / l, nz / l], -1) * 0.5 + 0.5
    np.save(os.path.join(OUT, name + "_h.npy"), h.astype(F))

    def out(a, tag, q):
        im = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
        im = im.resize(size, Image.LANCZOS)
        im.save(os.path.join(OUT, "%s_%s.jpg" % (name, tag)), quality=q, subsampling=0)
    out(col, "color", 84)
    out(n, "normal", 86)
    out(np.stack([np.ones_like(h), np.clip(rough, 0.04, 1), np.zeros_like(h)], -1), "orm", 80)
    if preview:  # luz rasante para ver el relieve
        L = np.array([0.55, 0.45, 0.70])
        k = np.clip((n * 2 - 1) @ L, 0, 1)
        R = np.array([-0.35, 0.35, 0.87])
        spec = np.clip((n * 2 - 1) @ R, 0, 1) ** 60 * (1 - np.clip(rough, 0, 1)) ** 2 * 0.8
        im = Image.fromarray((np.clip(col * (0.25 + k * 1.25)[..., None] + spec[..., None], 0, 1) * 255).astype(np.uint8))
        im.thumbnail((2000, 2000))
        im.save(os.path.join(OUT, name + "_ver.jpg"), quality=90)
    print(name, h.shape, "relieve", round(float(h.min()), 3), round(float(h.max()), 3), "color", col.mean((0, 1)).round(3))


# ---------------------------------------------------------------- el piso: x -4..33, z 21.5..37
def ground(preview):
    X0, Z0, W, H = -4.0, 21.5, 37.0, 15.5
    f = Field(W, H, 11)
    x, z = f.x + X0, f.y + Z0
    big = f.noise(1, 0.08, 0.6, 1.2)
    mid = f.noise(2, 0.5, 4, 1.3)
    fine = f.noise(3, 4, 22, 0.8)
    warp = (f.noise(4, 0.35, 5, 1.9) - 0.5) * 1.3, (f.noise(5, 0.35, 5, 1.9) - 0.5) * 1.3
    bite = (f.noise(16, 3, 18, 1.0) - 0.5)  # muerde las orillas

    # agregado: piedritas en el asfalto
    e, sid, c = f.cells(1, 0.085, (bite * 0.10, (fine - 0.5) * 0.10), 1.0)
    stone = step(e, 0.004, 0.03) * step(sid, 0.25, 0.5)
    h = (big - 0.5) * 0.12 + (mid - 0.5) * 0.03 + stone * 0.006 + (fine - 0.5) * 0.007
    base = rgb(70, 71, 74)
    col = base * (0.72 + 0.5 * mid + 0.25 * (fine - 0.5))[..., None]
    col = mix(col, rgb(116, 112, 105) * (0.4 + 0.75 * sid)[..., None], stone * step(sid, 0.55, 1.0) * 0.5)
    rough = 0.86 - 0.1 * stone

    # parches de asfalto nuevo con su junta de brea
    seam = np.zeros_like(h)
    for (cx, cz, w, l, a, tone) in ((3, 24.6, 4.4, 2.6, 4, 0.62), (19.2, 27.6, 5.4, 3.4, -5, 0.7), (27.3, 24.3, 3.2, 2.4, 9, 0.56), (6.5, 33.8, 3.8, 2.6, -7, 0.66)):
        r = math.radians(a)
        u = (x - cx) * math.cos(r) + (z - cz) * math.sin(r) + warp[0] * 0.12
        v = -(x - cx) * math.sin(r) + (z - cz) * math.cos(r) + warp[1] * 0.12
        dd = np.minimum(w / 2 - np.abs(u), l / 2 - np.abs(v))
        inn = step(dd, -0.02, 0.05)
        col = mix(col, col * tone, inn)
        h = h + inn * 0.022
        rough = rough - inn * 0.06
        seam = np.maximum(seam, step(0.09 - np.abs(dd + (mid - 0.5) * 0.12), 0, 0.05))
    col = mix(col, rgb(17, 17, 19), seam * 0.9)
    rough = rough * (1 - seam * 0.45)
    h += seam * 0.012

    # rayas de carga despintadas frente a la puerta y letrero en el piso
    def paint(dr, s):
        P = lambda a, b: ((a - X0) * s, (b - Z0) * s)
        w = int(0.28 * s)
        dr.line([P(10.2, 22.4), P(10.2, 27.6), P(18.8, 27.6), P(18.8, 22.4)], fill=255, width=w, joint="curve")
        for i in range(9):
            a = 10.4 + i * 1.05
            dr.line([P(a, 27.45), P(a + 1.0, 26.2)], fill=255, width=int(0.22 * s))
        ft = ImageFont.truetype(FONT + "impact.ttf", int(1.25 * s))
        dr.text(P(14.5, 25.0), "DELIVERIES", font=ft, fill=255, anchor="mm")
        for i in range(5):  # lugar del contenedor
            dr.line([P(19.4 + i * 1.5, 32.2), P(20.2 + i * 1.5, 31.3)], fill=255, width=int(0.2 * s))
        dr.line([P(19.2, 31.2), P(26.8, 31.2)], fill=255, width=int(0.2 * s))
    pt = f.draw(paint)
    wearp = step(f.noise(6, 0.5, 9, 1.1) + (fine - 0.5) * 0.5 - stone * 0.12, 0.36, 0.50)
    pt = pt * wearp
    col = mix(col, rgb(176, 146, 52) * (0.7 + 0.5 * mid)[..., None], pt * 0.82)
    h += pt * 0.006
    rough = rough - pt * 0.18

    # red de grietas grandes, y piel de cocodrilo alrededor de los baches
    e1, id1, _ = f.cells(2, 4.2, (warp[0] * 1.6 + bite * 0.10, warp[1] * 1.6 + bite * 0.10))
    keep = step(f.noise(7, 0.1, 0.8, 1.2), 0.40, 0.52)
    width = 0.02 + 0.085 * f.noise(8, 0.3, 2, 1) + bite * 0.04
    crack = step(width - e1 * 0.55, 0, 0.03) * keep
    holes = [(9.2, 29.6, 1.25, 0.95), (22.0, 25.4, 0.95, 0.7), (29.2, 34.4, 1.1, 0.8), (0.6, 30.6, 0.9, 1.1)]
    near = np.zeros_like(h)
    pit = np.zeros_like(h)
    for (cx, cz, rx, rz) in holes:
        q = np.hypot((x - cx + warp[0] * 0.8) / rx, (z - cz + warp[1] * 0.8) / rz)
        near = np.maximum(near, step(2.1 - q, 0, 0.9))
        pit = np.maximum(pit, step(1.0 - q + bite * 0.5, 0, 0.12))
    e2, id2, _ = f.cells(3, 0.6, (bite * 0.12, (fine - 0.5) * 0.12))
    croc = step(0.026 - e2 * 0.6, 0, 0.02) * near
    h += near * (id2 - 0.5) * 0.035
    crack = np.maximum(crack, croc)
    e3, id3, c3 = f.cells(4, 0.2, (bite * 0.18, (mid - 0.5) * 0.3), 1.0)
    gravel = step(e3, 0.0, 0.07)
    h = h * (1 - pit) + pit * (-0.13 + gravel * 0.055 * (0.5 + id3) + (big - 0.5) * 0.05)
    col = mix(col, rgb(98, 88, 74) * (0.45 + 0.8 * id3 * gravel)[..., None], pit)
    rough = rough * (1 - pit) + pit * 0.93
    h -= crack * 0.055 * (1 - pit)
    col = mix(col, rgb(20, 18, 16), crack * 0.88 * (1 - pit))

    # orillas: tierra, musgo y hojas podridas junto a los muros
    wall = np.minimum(np.minimum(x + 4, 33 - x), np.minimum(37 - z, (z - 21.5) + 0.35))
    dirt = step(0.95 + (mid - 0.5) * 2.1 - wall, 0, 0.9)
    door = step(np.abs(x - 14.5), 3.4, 4.6)
    dirt = dirt * np.where(z < 24, door, 1)
    col = mix(col, rgb(58, 46, 33) * (0.55 + 0.9 * fine)[..., None], dirt * 0.8)
    h += dirt * (0.035 + 0.03 * fine)
    rough = rough + dirt * 0.08
    moss = step(f.noise(9, 0.7, 12, 0.9) * (0.2 + dirt * 0.72 + crack * 0.55 * step(5 - wall, 0, 4)), 0.47, 0.58)
    col = mix(col, rgb(52, 70, 30) * (0.5 + 0.9 * f.noise(10, 6, 40, 0.4))[..., None], moss * 0.85)
    h += moss * 0.03 * f.noise(10, 6, 40, 0.4)

    # manchas de aceite y chorreado del contenedor
    oil = np.zeros_like(h)
    for (cx, cz, r) in ((17.2, 29.2, 1.0), (24.6, 30.6, 1.5), (21.3, 31.6, 0.8), (12.6, 34.2, 0.7), (28.2, 29.8, 0.6)):
        q = np.hypot(x - cx + warp[0], z - cz + warp[1] * 1.3) / r
        oil = np.maximum(oil, step(1 - q, 0, 0.6))
    col = mix(col, rgb(13, 12, 13), oil * 0.72)
    rough = rough * (1 - oil * 0.5)
    drag = f.draw(lambda dr, s: [dr.line([((a - X0) * s, (32 - Z0) * s), ((a - 1.6 - X0) * s, (28.4 - Z0) * s), ((a - 4 - X0) * s, (26.6 - Z0) * s)], fill=200, width=int(0.16 * s), joint="curve") for a in (20.6, 25.5)], 0.02)
    drag = drag * step(f.noise(12, 1, 14, 0.8), 0.45, 0.62)
    col = mix(col, rgb(24, 24, 26), drag * 0.6)

    # collar de concreto de la coladera (la reja va aparte, modelada)
    u, v = np.abs(x - 12), np.abs(z - 31.5)
    dd = np.maximum(u, v)
    collar = step(1.35 - dd, 0, 0.05)
    hole = step(0.9 - dd, 0, 0.03)
    col = mix(col, rgb(122, 118, 108) * (0.6 + 0.6 * mid)[..., None], collar * (1 - hole))
    h = h * (1 - collar) + collar * (0.02 + (fine - 0.5) * 0.01)
    h = h * (1 - hole) - hole * 0.14
    col = mix(col, rgb(6, 6, 7), hole)

    # charcos: el agua llena los hundidos; alrededor el piso queda mojado
    pool = np.zeros_like(h)
    for (cx, cz, rx, rz) in ((7.2, 25.8, 2.3, 1.3), (15.4, 30.4, 2.9, 1.5), (26.4, 27.6, 1.6, 2.1), (0.8, 34.2, 2.0, 1.1), (20.4, 24.0, 1.3, 0.8), (9.2, 29.6, 1.0, 0.7), (29.2, 34.4, 0.9, 0.6), (12, 31.5, 0.0001, 0.0001)):
        q = np.hypot((x - cx) / rx, (z - cz) / rz)
        pool = np.maximum(pool, np.clip(1.25 - q, 0, 1))
    lvl = pool - (h - soft(h, 1.2, f.d)) * 3.2 + (mid - 0.5) * 0.75 + (big - 0.5) * 0.5
    water = step(lvl, 0.44, 0.50) * (1 - collar)
    wet = step(lvl, 0.02, 0.46) * (1 - hole)
    wet = np.maximum(wet, step(f.noise(13, 0.2, 2.5, 1.2), 0.60, 0.74) * 0.75)
    col = col * (1 - 0.52 * wet)[..., None]
    rough = rough * (1 - 0.55 * wet)
    level = soft(h, 1.6, f.d) - 0.025
    ripple = (f.noise(14, 1.2, 4, 1) - 0.5) * 0.0045
    h = h * (1 - water) + (level + ripple) * water
    col = mix(col, col * 0.42 + rgb(9, 11, 13), water)
    rough = rough * (1 - water) + 0.05 * water

    # hojas, colillas, chicles y papelitos pegados al piso
    r = np.random.default_rng(5)
    im = Image.new("RGBA", (f.nx, f.ny), (0, 0, 0, 0))
    hi = Image.new("L", (f.nx, f.ny), 0)
    dr, dh = ImageDraw.Draw(im), ImageDraw.Draw(hi)
    s = f.nx / W
    leaves = [(92, 62, 34), (108, 78, 42), (70, 48, 28), (120, 96, 52), (62, 52, 34), (96, 50, 32)]
    for i in range(620):
        if i < 430:  # el viento las junta en las orillas
            side = r.integers(0, 4)
            off = abs(r.normal(0, 0.8))
            px, pz = [(-3.9 + off, r.uniform(21.8, 36.9)), (32.9 - off, r.uniform(21.8, 36.9)), (r.uniform(-4, 33), 36.9 - off), (r.uniform(-4, 9), 21.7 + off * 0.7)][side]
        else:
            px, pz = r.uniform(-4, 33), r.uniform(22, 37)
        L, A = r.uniform(0.13, 0.27), r.uniform(0, 6.28)
        c = leaves[r.integers(0, 6)]
        k = r.uniform(0.6, 1.15)
        pts, up_, dn_ = [], [], []
        teeth = r.uniform(0.12, 0.3)
        for m, t in enumerate(np.linspace(0, 1, 13)):  # hoja con punta y orilla dentada, algo enroscada
            half = L * 0.5 * math.sin(math.pi * t ** 0.8) ** 0.8 * (1 - teeth * (m % 2))
            u0, curl = (t * 2 - 1) * L, 0.25 * L * math.sin(t * 2.6)
            up_.append((u0, curl + half))
            dn_.append((u0, curl - half * 0.9))
        for pu, pv in up_ + dn_[::-1]:
            pts.append(((px + pu * math.cos(A) - pv * math.sin(A) - X0) * s, (pz + pu * math.sin(A) + pv * math.cos(A) - Z0) * s))
        dr.polygon(pts, fill=tuple(int(q * k) for q in c) + (255,))
        dh.polygon(pts, fill=255)
        a, b = (px - L * 1.35 * math.cos(A) - X0) * s, (pz - L * 1.35 * math.sin(A) - Z0) * s
        a2, b2 = (px + L * 0.9 * math.cos(A) - X0) * s, (pz + L * 0.9 * math.sin(A) - Z0) * s
        dr.line([a, b, a2, b2], fill=(44, 32, 20, 255), width=2)
    for i in range(70):  # colillas y chicles
        px, pz = 14.5 + r.normal(0, 4), 22.6 + abs(r.normal(0, 2.4))
        A = r.uniform(0, 3.14)
        q = [(px - X0) * s, (pz - Z0) * s]
        if i % 2:
            e_ = [q[0] + 0.14 * s * math.cos(A), q[1] + 0.14 * s * math.sin(A)]
            dr.line(q + e_, fill=(190, 184, 170, 255), width=5)
            dr.line([(q[0] * 0.7 + e_[0] * 0.3), (q[1] * 0.7 + e_[1] * 0.3)] + q, fill=(170, 108, 52, 255), width=5)
            dh.line(q + e_, fill=200, width=5)
        else:
            rr = r.uniform(0.03, 0.07) * s
            dr.ellipse([q[0] - rr, q[1] - rr * 0.8, q[0] + rr, q[1] + rr * 0.8], fill=(60, 58, 58, 255))
    a = np.asarray(im, F) / 255
    lm = a[..., 3] * (1 - hole)
    col = mix(col, a[..., :3] * (0.7 + 0.5 * fine)[..., None] * (1 - 0.35 * wet)[..., None], lm)
    lh = np.asarray(hi.filter(ImageFilter.GaussianBlur(2)), F) / 255
    h += lh * 0.016
    rough = rough * (1 - lm) + lm * (0.75 - 0.3 * wet)

    # tres losas de textura de izquierda a derecha
    n = f.nx // 3
    save(f, "ground", h, col, rough, (f.nx // 8 * 8, f.ny), 1.25, preview)
    for t in ("color", "normal", "orm"):
        im = Image.open(os.path.join(OUT, "ground_%s.jpg" % t))
        w = im.size[0] / 3
        for i in range(3):
            im.crop((int(i * w), 0, int((i + 1) * w), im.size[1])).resize((2048, 2048), Image.LANCZOS).save(os.path.join(OUT, "ground%d_%s.jpg" % (i, t)), quality=86, subsampling=0)


# ---------------------------------------------------------------- muros
def text_mask(f, items):
    def go(dr, s):
        for (tx, ty, size, txt, font, anchor) in items:
            dr.text((tx * s, ty * s), txt, font=ImageFont.truetype(FONT + font, int(size * s)), fill=255, anchor=anchor)
    return f.draw(go)


def brick(name, w, hgt, seed, preview, art=None, scratch=None, holes=()):
    """Muro de ladrillo visto de frente. y va de arriba hacia abajo."""
    f = Field(w, hgt, seed, 116)
    x, y = np.broadcast_to(f.x, (f.ny, f.nx)), np.broadcast_to(f.y, (f.ny, f.nx))
    up = hgt - y
    big, mid, fine = f.noise(1, 0.08, 0.7, 1.2), f.noise(2, 0.6, 5, 1.2), f.noise(3, 5, 30, 0.7)
    wx, wy = (f.noise(4, 1.5, 12, 1.2) - 0.5) * 0.05, (f.noise(5, 1.5, 12, 1.2) - 0.5) * 0.05
    BW, BH, M = 0.92, 0.34, 0.034
    row = np.floor((y + wy) / BH).astype(np.int32)
    u = (x + wx) / BW + (row % 2) * 0.5
    cidx = np.floor(u).astype(np.int32)
    r = np.random.default_rng(seed)
    tab = r.random((row.max() + 3, cidx.max() + 4, 4), dtype=F)
    t = tab[row, cidx]
    du = np.minimum(u - cidx, 1 - (u - cidx)) * BW
    v = (y + wy) / BH - row
    dv = np.minimum(v, 1 - v) * BH
    edge = np.minimum(du, dv) - M / 2 + (fine - 0.5) * 0.028 - step(t[..., 3], 0.75, 1) * 0.02 * mid
    b = step(edge, 0, 0.03)
    # ladrillos que faltan o estan hundidos
    gone = (t[..., 2] > 0.985).astype(F)
    for (hx, hy) in holes:
        cxh, cyh = (cidx + 0.5 - (row % 2) * 0.5) * BW, hgt - (row + 0.5) * BH
        gone = np.maximum(gone, (np.hypot(cxh - hx, (cyh - hy) * 1.7) < 0.62 + 0.5 * t[..., 1]).astype(F))
    gone = soft(gone, 0.03, f.d)
    h = b * (0.05 + (t[..., 1] - 0.5) * 0.028) + (fine - 0.5) * 0.012 + (mid - 0.5) * 0.02 + (big - 0.5) * 0.08
    h = h - gone * 0.24
    k = t[..., 0]
    A, B, C, E = rgb(106, 62, 50), rgb(84, 50, 44), rgb(126, 86, 68), rgb(60, 45, 44)
    bc = np.where((k < 0.4)[..., None], A, np.where((k < 0.7)[..., None], B, np.where((k < 0.9)[..., None], C, E)))
    bc = bc * (0.72 + 0.35 * t[..., 1] + 0.5 * (mid - 0.5) + 0.5 * (fine - 0.5))[..., None]
    mc = rgb(112, 104, 92) * (0.62 + 0.6 * mid)[..., None]
    col = mix(mc, bc, b)
    col = mix(col, rgb(14, 11, 10), gone * 0.95)
    rough = 0.93 - 0.08 * b
    # pintura vieja (anuncio fantasma) que sobrevivio en las caras
    if art:
        stay = step(f.noise(6, 0.35, 7, 1.1) + (fine - 0.5) * 0.35, 0.30, 0.54) * (0.4 + 0.6 * b)
        for (mask, c, op) in art(f):
            col = mix(col, c * (0.75 + 0.5 * mid)[..., None], mask * stay * op * (1 - gone))
    if scratch:
        m = text_mask(f, scratch) * step(fine + 0.35 * b, 0.45, 0.7)
        col = mix(col, rgb(206, 200, 186), m * 0.8)
    # repello caido: quedan placas de cemento pintado
    jag = (f.noise(12, 1.2, 14, 1.0) - 0.5) * 0.22 + (dv / BH - 0.25) * 0.05
    side = step(np.abs(x - w / 2), 3.4, 7.0)  # el repello queda en las orillas, el centro se lee
    pl = step(f.noise(7, 0.14, 1.2, 1.5) + jag + 0.2 * side - 0.12 * step(np.abs(up - 5.5), 3.2, 0.5), 0.72, 0.728)
    if name == "east":
        pl = pl * 0
    ph = 0.105 + (mid - 0.5) * 0.02 + (fine - 0.5) * 0.006
    h = h * (1 - pl) + np.maximum(h, ph) * pl
    e2, _, _ = f.cells(9, 2.4, ((f.noise(13, 0.6, 9, 1.6) - 0.5) * 0.9, (f.noise(14, 0.6, 9, 1.6) - 0.5) * 0.9))
    pc = step(0.014 - e2 * 0.5, 0, 0.01) * pl
    h -= pc * 0.03
    col = mix(col, rgb(142, 134, 114) * (0.6 + 0.55 * mid)[..., None], pl)
    col = mix(col, rgb(36, 32, 28), pc * 0.8)
    # humedad que sube, salitre, chorreado desde arriba y musgo
    damp = step(2.3 + (big - 0.5) * 4 + (mid - 0.5) * 1.2 - up, 0, 1.5)
    col = col * (1 - 0.46 * damp)[..., None]
    rough -= 0.2 * damp
    salt = step(np.abs(up - 2.5 - (big - 0.5) * 4), 0.75, 0.1) * step(f.noise(8, 0.8, 14, 0.8), 0.5, 0.68)
    col = mix(col, rgb(176, 172, 160), salt * 0.4)
    drip = f.noise(10, 0.5, 9, 0.7, (1, 14)) * step(up, hgt * 0.25, hgt)
    drip = step(drip, 0.40, 0.62)
    col = col * (1 - 0.45 * drip)[..., None]
    moss = step(f.noise(11, 0.8, 16, 0.8) + 0.30 * step(1.5 - up + (big - 0.5) * 3, 0, 1.4) + 0.06 * (1 - b), 0.78, 0.9)
    col = mix(col, rgb(54, 72, 32) * (0.5 + 0.8 * fine)[..., None], moss * 0.85)
    h += moss * 0.03 * fine
    save(f, name, h, col, rough, (2048, 2048), 1.1, preview)


def west(preview):  # muro izquierdo (se ve desde el patio mirando a -X): anuncio viejo de la tienda
    def art(f):
        s = lambda a, lo, hi: step(a, lo, hi)
        x, y = np.broadcast_to(f.x, (f.ny, f.nx)), np.broadcast_to(f.y, (f.ny, f.nx))
        panel = s(np.minimum(np.minimum(x - 2.1, 14.0 - x), np.minimum(y - 1.0, 7.1 - y)), 0, 0.04)
        rim = panel * (1 - s(np.minimum(np.minimum(x - 2.35, 13.75 - x), np.minimum(y - 1.25, 6.85 - y)), 0, 0.04))
        big = text_mask(f, [(8.05, 2.95, 2.7, "ALICE'S", "impact.ttf", "mm")])
        small = text_mask(f, [(8.05, 4.95, 0.95, "COLD MILK  \u00b7  WARM BREAD", "arialbd.ttf", "mm"), (8.05, 6.05, 0.78, "OPEN ALL NIGHT SINCE 1961", "arialbd.ttf", "mm")])
        return [(panel, rgb(34, 66, 62), 0.85), (rim, rgb(196, 176, 130), 0.9), (big, rgb(208, 190, 148), 0.95), (small, rgb(196, 176, 130), 0.9)]
    brick("west", 16, 10, 21, preview, art, None, [(13.2, 1.9), (3.0, 8.3)])


def east(preview):  # muro derecho (mirando a +X): rayas de tiza de alguien que contaba
    marks = [(9.6, 5.0, 0.62, "SHE IS NOT", "segoesc.ttf", "lm"), (10.0, 5.75, 0.8, "ALICE", "segoesc.ttf", "lm")]
    brick("east", 16, 10, 33, preview, None, marks, [(6.0, 7.4), (14.0, 2.4)])


def back(preview):
    """Pared de atras de la tienda: bloque de cemento con pintura crema que se cae. x -4..33, de izquierda a derecha."""
    W, H = 37.0, 14.0
    f = Field(W, H, 41, 96)
    X = np.broadcast_to(f.x, (f.ny, f.nx)) - 4
    y = np.broadcast_to(f.y, (f.ny, f.nx))
    up = H - y
    big, mid, fine = f.noise(1, 0.06, 0.6, 1.2), f.noise(2, 0.5, 5, 1.2), f.noise(3, 5, 28, 0.7)
    BW, BH, M = 1.72, 0.86, 0.05
    row = np.floor(y / BH).astype(np.int32)
    u = f.x / BW + (row % 2) * 0.5
    ci = np.floor(u).astype(np.int32)
    t = np.random.default_rng(4).random((row.max() + 2, ci.max() + 3, 3), dtype=F)[row, ci]
    du, v = np.minimum(u - ci, 1 - (u - ci)) * BW, y / BH - row
    edge = np.minimum(du, np.minimum(v, 1 - v) * BH) - M / 2
    b = step(edge + (fine - 0.5) * 0.02, 0, 0.045)
    h = b * (0.035 + (t[..., 1] - 0.5) * 0.012) + (fine - 0.5) * 0.012 + (mid - 0.5) * 0.012
    block = rgb(116, 114, 108) * (0.66 + 0.25 * t[..., 0] + 0.5 * (mid - 0.5) + 0.7 * (fine - 0.5))[..., None]
    col = mix(rgb(84, 80, 74) * (0.7 + 0.5 * mid)[..., None], block, b)
    rough = np.full(h.shape, 0.92, F)
    # pintura crema con faja verde abajo; se descascara mas abajo y bajo el aire acondicionado
    leak = step(2.6 - np.abs(X - 9.5), 0, 1.6) * step(7 - up, 0, 5) * 0.12
    n = f.noise(4, 0.10, 6, 1.75) + (mid - 0.5) * 0.10 + (fine - 0.5) * 0.06 - 0.13 * step(2.6 - up, 0, 2.6) - leak * 1.3
    paint = step(n, 0.315, 0.323)
    lift = step(n, 0.315, 0.35) * (1 - step(n, 0.35, 0.39))
    band = step(3.05 - up, 0, 0.03)
    pc = mix(np.broadcast_to(rgb(150, 143, 120), col.shape), rgb(46, 74, 68), band) * (0.78 + 0.35 * mid + 0.18 * (fine - 0.5))[..., None]
    line = step(0.06 - np.abs(up - 3.2), 0, 0.02)
    pc = mix(pc, rgb(150, 46, 34), line * 0.8)
    col = mix(col, pc, paint)
    h += paint * 0.012 + lift * paint * 0.018
    rough = rough - paint * 0.28
    # escurrido oscuro desde el techo, oxido bajo los soportes, humedad y salpicado abajo
    d1 = step(f.noise(5, 0.5, 10, 0.7, (1, 16)) * step(up, 3, H), 0.42, 0.62)
    col = col * (1 - 0.5 * d1)[..., None]
    rust = np.zeros_like(h)
    for (rx, ry, ln) in ((8.2, 6.0, 3.6), (10.8, 6.0, 2.8), (-0.3, 8.5, 3.2), (5.3, 8.5, 4.2), (20.2, 3.2, 2.2), (21.0, 3.2, 1.6), (14.0, 10.2, 1.2), (-2.6, 6.4, 2.6)):
        q = step(0.24 - np.abs(X - rx + (mid - 0.5) * 0.35), 0, 0.2) * step(ry - up, 0, 0.1) * step(ry - ln - up, 0, -ln)
        rust = np.maximum(rust, q)
    col = mix(col, rgb(118, 62, 26) * (0.6 + 0.7 * mid)[..., None], rust * 0.75)
    damp = step(1.5 + (big - 0.5) * 3 + (mid - 0.5) - up, 0, 1.0)
    col = mix(col * (1 - 0.35 * damp)[..., None], rgb(46, 42, 30), damp * 0.4)
    rough -= damp * 0.18
    e2, _, _ = f.cells(6, 6.5, ((f.noise(10, 0.4, 9, 1.7) - 0.5) * 1.5, (f.noise(7, 0.4, 9, 1.7) - 0.5) * 1.5))
    cr = step(0.022 - e2 * 0.5, 0, 0.016) * step(big, 0.42, 0.54)
    h -= cr * 0.04
    col = mix(col, rgb(24, 22, 20), cr * 0.85)
    moss = step(f.noise(8, 0.8, 14, 0.8) + 0.33 * step(1.0 - up, 0, 1.0), 0.78, 0.88)
    col = mix(col, rgb(52, 68, 32) * (0.5 + 0.8 * fine)[..., None], moss * 0.8)
    # manos sucias junto a la puerta
    hands = step(f.noise(9, 1.2, 8, 0.9), 0.55, 0.75) * step(1.5 - np.abs(X - 18.4), 0, 1) * step(1.6 - np.abs(up - 4.4), 0, 1.2)
    col = mix(col, rgb(40, 34, 28), hands * 0.5)
    save(f, "back", h, col, rough, (4096, 2048), 1.2, preview)
    for t_ in ("color", "normal", "orm"):
        im = Image.open(os.path.join(OUT, "back_%s.jpg" % t_))
        for i in range(2):
            im.crop((i * 2048, 0, (i + 1) * 2048, 2048)).save(os.path.join(OUT, "back%d_%s.jpg" % (i, t_)), quality=86, subsampling=0)


def planks(preview):
    """Doce tablones distintos, uno junto a otro (1.4 x 9.5 studs cada uno)."""
    N, PW, PH = 12, 1.4, 9.5
    f = Field(N * PW, PH, 51, 150)
    x, y = np.broadcast_to(f.x, (f.ny, f.nx)), np.broadcast_to(f.y, (f.ny, f.nx))
    up = PH - y
    i = np.minimum((x / PW).astype(np.int32), N - 1)
    r = np.random.default_rng(8)
    tone = r.uniform(0.7, 1.15, N).astype(F)[i]
    grey = r.uniform(0.1, 0.85, N).astype(F)[i]
    ux = x - i * PW
    # vetas: lineas a lo largo que rodean los nudos
    bend = (f.noise(1, 0.15, 1.2, 1.2, (1, 3)) - 0.5) * 0.9
    knot = np.zeros_like(x)
    for k in range(N):
        for _ in range(r.integers(1, 4)):
            kx, ky, kr = k * PW + r.uniform(0.3, 1.1), r.uniform(0.8, 8.8), r.uniform(0.07, 0.15)
            q = np.hypot(x - kx, (y - ky) * 0.62) / kr
            m = (i == k)
            bend = bend + m * np.exp(-(q / 2.2) ** 2) * 0.32 * np.sign(x - kx + 1e-4)
            knot = np.maximum(knot, m * step(1.15 - q, 0, 0.3))
    g = ux + bend + i * 3.7
    ring = 0.5 + 0.5 * np.sin(g * 26 + 3 * f.noise(2, 0.3, 3, 1, (1, 6)))
    fib = f.noise(3, 3, 40, 0.5, (1, 26))
    mid = f.noise(4, 0.4, 5, 1.2)
    wood = mix(np.broadcast_to(rgb(92, 64, 42), (*x.shape, 3)), rgb(112, 108, 100), np.clip(grey * (0.55 + 0.8 * (mid - 0.2)), 0, 1))
    col = wood * (tone * (0.56 + 0.34 * ring + 0.55 * (fib - 0.3)))[..., None]
    col = mix(col, rgb(38, 24, 15), knot * 0.85)
    h = ring * 0.012 + fib * 0.022 + knot * 0.012
    # rajaduras a lo largo, mas en los extremos
    sp = f.noise(5, 1.4, 12, 0.6, (1, 30)) + 0.09 * step(np.abs(y - PH / 2), 2.6, 4.7)
    split = step(sp, 0.69, 0.73)
    h -= split * 0.07
    col = mix(col, rgb(16, 12, 9), split * 0.92)
    # clavos con chorro de oxido
    for k in range(N):
        for ry in (1.6, 7.2):
            for s in (0.4, 1.0):
                nx, ny = k * PW + s + r.uniform(-0.05, 0.05), PH - ry + r.uniform(-0.05, 0.05)
                q = np.hypot(x - nx, y - ny)
                run = step(0.05 - np.abs(x - nx + (mid - 0.5) * 0.08), 0, 0.05) * step(y - ny, 0, 0.05) * (1 - step(y - ny, 0.3, 1.2))
                col = mix(col, rgb(82, 40, 18), run * 0.65)
                col = mix(col, rgb(60, 48, 42), step(0.045 - q, 0, 0.012))
                h += step(0.045 - q, 0, 0.02) * 0.02
    alg = step(f.noise(6, 0.5, 9, 0.9) + 0.36 * step(2.4 - up, 0, 2.4), 0.70, 0.92)
    col = mix(col, rgb(50, 64, 34) * (0.55 + 0.7 * fib)[..., None], alg * 0.7)
    damp = step(1.6 + (mid - 0.5) * 2 - up, 0, 1.2)
    col = col * (1 - 0.5 * damp)[..., None]
    save(f, "planks", h, col, 0.88 - 0.12 * damp, (2048, 2048), 1.0, preview)


def lighten():
    """Relieve y brillo a 1024: el color se queda en 2048. Ahorra memoria de video en telefonos."""
    for n in ("ground0", "ground1", "ground2", "west", "east", "back0", "back1", "planks"):
        for t in ("normal", "orm"):
            path = os.path.join(OUT, "%s_%s.jpg" % (n, t))
            if os.path.exists(path):
                im = Image.open(path).convert("RGB")
                if im.size[0] > 1024:
                    im.resize((1024, 1024), Image.LANCZOS).save(path, quality=90, subsampling=0)


if __name__ == "__main__":
    todo = {"ground": ground, "west": west, "east": east, "back": back, "planks": planks}
    for a in sys.argv[1:]:
        if a in todo:
            todo[a]("preview" in sys.argv)
    lighten()
