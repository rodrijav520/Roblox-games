# Modela los tres monstruos con campos de distancia (SDF) y los deja listos para Roblox.
#   blender -b -P monsters.py -- Tomas|Pete|Carla|Dog|Cat [preview]
# Salida en docs/modelos/: <Nombre>.glb (piezas de pocos poligonos con color y normales horneados) y <Nombre>.json
# (articulacion y centro de cada pieza, para armarlo en Studio: ver src/shared/CreatureRig.lua).
# Ejes: x = izquierda del monstruo, -y = hacia donde mira, z = arriba. 1 unidad = 1 stud.
# Cada pieza se modela en su propio espacio: la articulacion esta en (0,0,0) y las extremidades cuelgan hacia -z.
import bpy, json, math, os, sys
import numpy as np
import openvdb

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, '..', '..', 'docs', 'modelos'))
TMP = os.path.join(HERE, 'out')
os.makedirs(OUT, exist_ok=True)
os.makedirs(TMP, exist_ok=True)
argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['Pete']
WHO, PREVIEW = argv[0], 'preview' in argv
TEX = 2048          # una lamina para la cabeza y otra para el cuerpo
FINE = .62          # voxel mas chico que el de cada pieza: mas detalle en la malla alta
DENSE = 1.45        # triangulos de la malla final respecto de lo anotado en cada pieza
V = lambda *a: np.array(a, dtype=np.float32)

# ---------------------------------------------------------------- ruido
_rng = np.random.default_rng(11)
_perm = np.concatenate([_rng.permutation(256)] * 3).astype(np.int32)
_val = _rng.uniform(-1, 1, 256).astype(np.float32)

def noise(P, scale=1.0, seed=0):
    Q = P * scale + seed * 17.31
    i = np.floor(Q).astype(np.int32)
    f = Q - i
    f = f * f * (3 - 2 * f)
    i &= 255
    x, y, z = i[:, 0], i[:, 1], i[:, 2]
    def h(a, b, c):
        return _val[_perm[_perm[_perm[(x + a) & 255] + ((y + b) & 255)] + ((z + c) & 255)]]
    fx, fy, fz = f[:, 0], f[:, 1], f[:, 2]
    c00 = h(0,0,0)*(1-fx)+h(1,0,0)*fx; c10 = h(0,1,0)*(1-fx)+h(1,1,0)*fx
    c01 = h(0,0,1)*(1-fx)+h(1,0,1)*fx; c11 = h(0,1,1)*(1-fx)+h(1,1,1)*fx
    return (c00*(1-fy)+c10*fy)*(1-fz)+(c01*(1-fy)+c11*fy)*fz

def fbm(P, scale=1.0, oct=3, seed=0):
    t, a = 0, 1.0
    for k in range(oct):
        t = t + noise(P, scale * 2 ** k, seed + k) * a
        a *= .5
    return t

# ---------------------------------------------------------------- primitivas
def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)
def smax(a, b, k): return -smin(-a, -b, k)
def cap(P, a, b, ra, rb=None):
    rb = ra if rb is None else rb
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    ab = b - a
    t = np.clip(((P - a) @ ab) / max(float(ab @ ab), 1e-6), 0, 1)
    return np.linalg.norm(P - a - t[:, None] * ab, axis=1) - (ra + (rb - ra) * t)
def ell(P, c, r):
    r = np.asarray(r, np.float32)
    q = (P - np.asarray(c, np.float32)) / r
    k = np.linalg.norm(q, axis=1)
    return (k - 1) * float(r.min()) * np.where(k < 1, 1.0, np.minimum(1.6, k ** 0 * 1.0))
def chain(P, pts, rs, k=.05):
    d = None
    for i in range(len(pts) - 1):
        c = cap(P, pts[i], pts[i + 1], rs[i], rs[i + 1])
        d = c if d is None else smin(d, c, k)
    return d
def bez(p0, p1, p2, n):
    t = np.linspace(0, 1, n)[:, None]
    p0, p1, p2 = map(lambda p: np.asarray(p, np.float32), (p0, p1, p2))
    return (1 - t) ** 2 * p0 + 2 * t * (1 - t) * p1 + t * t * p2

# ---------------------------------------------------------------- malla desde el campo
def field_mesh(fn, lo, hi, vox):
    lo, hi = np.asarray(lo, np.float32), np.asarray(hi, np.float32)
    n = np.ceil((hi - lo) / vox).astype(int) + 1
    ys, zs = np.meshgrid(np.arange(n[1]), np.arange(n[2]), indexing='ij')
    A = np.empty(tuple(n), np.float32)
    step = max(1, int(160000 // (n[1] * n[2])))
    for s in range(0, n[0], step):
        xs = np.arange(s, min(n[0], s + step))
        P = np.empty((len(xs), n[1], n[2], 3), np.float32)
        P[..., 0] = (lo[0] + xs * vox)[:, None, None]
        P[..., 1] = lo[1] + ys * vox
        P[..., 2] = lo[2] + zs * vox
        A[s:s + len(xs)] = fn(P.reshape(-1, 3)).reshape(len(xs), n[1], n[2])
    A = np.clip(A, -3 * vox, 3 * vox)
    g = openvdb.FloatGrid(3 * vox)
    g.copyFromArray(A)
    pts, quads = g.convertToQuads(isovalue=0.0)
    return pts * vox + lo, quads

def normals_of(fn, P, e=.012):
    g = np.stack([fn(P + V(*(e if i == j else 0 for j in range(3)))) - fn(P - V(*(e if i == j else 0 for j in range(3)))) for i in range(3)], 1)
    return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6)

def occlusion(fn, P, N):
    o = np.ones(len(P), np.float32)
    for d, w in ((.06, .45), (.16, .35), (.36, .3)):
        o -= w * np.clip(1 - fn(P + N * d) / d, 0, 1)
    return np.clip(o, .08, 1)

def lin(c): return np.array([(x / 255) ** 2.2 for x in c], np.float32)
def mix(a, b, t):
    t = np.clip(t, 0, 1)[:, None]
    return a * (1 - t) + b * t

# ---------------------------------------------------------------- piezas
PARTS = []   # dict(name, fn, color, lo, hi, vox, tris, joint, parent)
GLOW = []    # dict(name, verts, faces, joint/parent = misma pieza, color)

def part(name, fn, color, lo, hi, vox, tris, parent=None, at=(0, 0, 0)):
    PARTS.append(dict(name=name, fn=fn, color=color, lo=lo, hi=hi, vox=vox, tris=tris, parent=parent, at=list(map(float, at))))

def tubes(paths, sides=3):
    vs, fs = [], []
    for pts, rs in paths:
        pts = np.asarray(pts, float)
        base = len(vs)
        for i, p in enumerate(pts):
            d = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
            d = d / (np.linalg.norm(d) + 1e-9)
            up = np.array([0, 0, 1.]) if abs(d[2]) < .9 else np.array([1., 0, 0])
            u = np.cross(d, up); u /= np.linalg.norm(u) + 1e-9
            w = np.cross(d, u)
            for s in range(sides):
                a = s / sides * 2 * math.pi
                vs.append(tuple(p + (u * math.cos(a) + w * math.sin(a)) * rs[i]))
        for i in range(len(pts) - 1):
            for s in range(sides):
                a, b = base + i * sides + s, base + i * sides + (s + 1) % sides
                fs.append((a, b, b + sides, a + sides))
        fs.append(tuple(base + s for s in range(sides))[::-1])
        fs.append(tuple(base + (len(pts) - 1) * sides + s for s in range(sides)))
    return vs, fs

def loose(name, parent, vf, color, neon):
    GLOW.append(dict(name=name, parent=parent, verts=vf[0], faces=vf[1], color=color, neon=neon))

# mano generica: palma y dedos con nudillos y garra. fingers = [(x base, abertura, largo)]
def hand_fn(palm, fingers, r, claw, curl=.35, thumb=None, rough=.012):
    tubes_ = []
    for x, spread, L in fingers:
        p0 = V(x, 0, -palm)
        a = p0 + V(spread * .35, -.05, -L * .38)
        b = a + V(spread * .30, -curl * .30, -L * .32)
        c = b + V(spread * .10, -curl * .55, -L * .30)
        tubes_.append((p0, a, b, c))
    def fn(P):
        d = cap(P, (0, 0, .02), (0, 0, -palm * .55), r * 1.5, r * 1.9)
        d = smin(d, ell(P, (0, 0, -palm * .75), (max(abs(f[0]) for f in fingers) + r * 1.6, r * 1.7, palm * .45)), .12)
        for p0, a, b, c in tubes_:
            f = chain(P, (p0, a), (r * .95, r * .8), .03)
            f = smin(f, cap(P, a, b, r * .82, r * .7), .03)
            f = smin(f, cap(P, b, c, r * .72, claw), .03)
            for k, q in ((1.18, a), (1.05, b), (1.2, p0)):
                f = smin(f, np.linalg.norm(P - q, axis=1) - r * k, .04)
            d = smin(d, f, .05)
        if thumb:
            q0, q1, q2 = V(*thumb[0]), V(*thumb[1]), V(*thumb[2])
            f = smin(cap(P, q0, q1, r, r * .85), cap(P, q1, q2, r * .85, claw), .03)
            d = smin(d, smin(f, np.linalg.norm(P - q1, axis=1) - r * 1.1, .04), .06)
        return d + fbm(P, 9, 2, 5) * rough
    return fn

# segmento de extremidad: hueso con nudos en las puntas, tendones y hoyos
def limb_fn(L, r0, r1, r2, knob0, knob1, twist=0, rough=.02, tendon=.03, seed=0, sx=1):
    def fn(P):
        d = cap(P, (0, 0, 0), (.04 * sx, .05, -L * .45), r0, r1)
        d = smin(d, cap(P, (.04 * sx, .05, -L * .45), (0, 0, -L), r1, r2), .08)
        d = smin(d, np.linalg.norm(P, axis=1) - knob0, .09)
        d = smin(d, np.linalg.norm(P - V(0, 0, -L), axis=1) - knob1, .09)
        ang = np.arctan2(P[:, 1], P[:, 0]) + P[:, 2] * twist
        d = d - tendon * np.sin(ang * 3 + seed) * np.clip(np.minimum(-P[:, 2], L + P[:, 2]) / .4, 0, 1) * .5
        return d + fbm(P * V(1, 1, .45), 5, 3, seed) * rough
    return fn

def dark_skin(base, hi, seed, fade=None):
    # piel casi negra con vetas; fade = (z0, z1, color): se aclara hacia una punta
    b, h = lin(base), lin(hi)
    def col(P, N, ao):
        s = fbm(P * V(1, 1, .3), 7, 3, seed)
        c = mix(np.repeat(b[None], len(P), 0), h, np.clip(.35 + s * .55, 0, 1) * ao)
        if fade:
            t = np.clip((P[:, 2] - fade[0]) / (fade[1] - fade[0]), 0, 1) + fbm(P, 6, 2, seed + 3) * .22
            c = mix(c, lin(fade[2]) * (.55 + .45 * ao)[:, None], np.clip(t, 0, 1))
        return c * (.35 + .65 * ao)[:, None]
    return col

# ================================================================= TOMAS: masa negra, hombros sobre la cabeza
def tomas():
    ink, ink2 = (17, 16, 20), (92, 86, 98)
    R = np.random.default_rng(3)
    # tiras que envuelven el cuerpo, como raices o tela retorcida
    def wrap(P, seed, k=1.0):
        a = np.arctan2(P[:, 1], P[:, 0])
        s = np.sin(a * 5 + P[:, 2] * 3.1 + fbm(P, 1.3, 2, seed) * 3.5)
        return (np.abs(s) ** .6 - .5) * .055 * k + fbm(P, 6, 2, seed) * .02
    def hips(P):
        d = ell(P, (0, .05, .1), (.62, .46, .6))
        for s in (-1, 1): d = smin(d, np.linalg.norm(P - V(.5 * s, 0, 0), axis=1) - .36, .2)
        return d + wrap(P, 1)
    part('LowerTorso', hips, dark_skin(ink, ink2, 1), (-1.2, -.9, -.75), (1.2, .9, 1.0), .045, 700, None, (0, 0, 4.1))
    ribs = [bez((.12 * s, .42, z), (1.05 * s, .15, z + .12), (.3 * s, -.62, z - .18), 7) for s in (-1, 1) for z in (.95, 1.3, 1.65, 2.0)]
    def torso(P):
        sp = bez((0, .05, 0), (0, .75, 1.6), (0, .28, 3.0), 7)
        d = chain(P, sp, np.linspace(.42, .62, 7), .2)
        d = smin(d, ell(P, (0, .1, 1.75), (.82, .62, 1.15)), .3)
        d = smin(d, ell(P, (0, .3, 2.75), (1.25, .66, .72)), .35)
        for s in (-1, 1):
            d = smin(d, cap(P, (.3 * s, .32, 2.5), (1.42 * s, .1, 3.0), .5, .52), .3)
            d = smin(d, cap(P, (.55 * s, .4, 2.9), (1.25 * s, .28, 3.45), .3, .16), .25)   # joroba en punta
        for i, r in enumerate(ribs): d = smin(d, chain(P, r, [.055] * 7, .03), .06)
        d = smax(d, -ell(P, (0, -.62, .75), (.42, .34, .55)), .2)   # vientre hundido
        for i, p in enumerate(sp[1:]): d = smin(d, np.linalg.norm(P - p - V(0, .52, .05), axis=1) - .14, .12)
        return d + wrap(P, 2)
    part('UpperTorso', torso, dark_skin(ink, ink2, 2), (-2.3, -1.2, -.6), (2.3, 1.5, 4.1), .05, 2200, 'LowerTorso', (0, 0, .55))
    def head(P):
        d = ell(P, (0, -.2, .12), (.66, .56, .74))
        d = smin(d, ell(P, (0, .15, .1), (.5, .5, .55)), .2)
        d = smin(d, ell(P, (0, -.35, -.42), (.42, .36, .4)), .18)
        for s in (-1, 1): d = smin(d, cap(P, (.3 * s, 0, .55), (.52 * s, .2, 1.05), .13, .025), .12)
        return d + wrap(P, 3, .55)
    part('Head', head, dark_skin((13, 12, 15), (78, 73, 84), 3), (-1, -1.1, -1.1), (1, .95, 1.35), .035, 900, 'UpperTorso', (0, -.62, 2.35))
    # cara garabateada: ojos y sonrisa a rayones, chueca
    def on_face(x, z): return -.2 - .60 * math.sqrt(max(.03, 1 - (x / .70) ** 2 - ((z - .08) / .82) ** 2)) - .02
    strokes = []
    for cx, cz, rx, rz, n in ((-.27, .3, .13, .17, 9), (.3, .36, .095, .11, 7)):
        for k in range(n):
            a = R.uniform(0, 6.28); p = []
            for t in np.linspace(0, 1, 6):
                b = a + t * R.uniform(2.2, 4)
                rr = R.uniform(.45, 1.05)
                x, z = cx + math.cos(b) * rx * rr, cz + math.sin(b) * rz * rr
                p.append((x, on_face(x, z), z))
            strokes.append((p, [.006, .02, .022, .02, .016, .005]))
    for k in range(26):
        x0 = R.uniform(-.52, .35); x1 = min(.56, x0 + R.uniform(.18, .5)); p = []
        off = R.uniform(-.055, .055)
        for t in np.linspace(0, 1, 6):
            x = x0 + (x1 - x0) * t
            z = -.36 + (x + .02) ** 2 * 1.35 + off + R.uniform(-.015, .015) + x * .06
            p.append((x, on_face(x, z), z))
        strokes.append((p, [.005, .018, .022, .022, .016, .004]))
    for k in range(15):   # dientes: rayas que cruzan la sonrisa
        x = -.5 + k * .073; z = -.36 + (x + .02) ** 2 * 1.35 + x * .06; h = R.uniform(.05, .11)
        strokes.append(([(x + R.uniform(-.02, .02), on_face(x, z + h), z + h), (x, on_face(x, z), z), (x + R.uniform(-.02, .02), on_face(x, z - h), z - h)], [.005, .017, .005]))
    loose('Glow', 'Head', tubes(strokes), (240, 240, 235), True)
    # tiras sueltas en antebrazos y espalda
    def rags(n, box, L, seed):
        r = np.random.default_rng(seed); out = []
        for _ in range(n):
            p = np.array([r.uniform(-box[0], box[0]), r.uniform(-box[1], box[1]), r.uniform(box[2], box[3])])
            q = [p]; l = r.uniform(.5, 1) * L
            for t in range(4): q.append(q[-1] + np.array([r.uniform(-.06, .06), r.uniform(-.03, .06), -l / 4]))
            out.append((q, [.05, .045, .035, .02, .004]))
        return out
    loose('RagsBack', 'UpperTorso', tubes([([(x, .72, z), (x * 1.04, .9, z - .5), (x * 1.05, .86, z - 1.2), (x * 1.1, .8, z - 2.0)], [.09, .07, .045, .005]) for x, z in ((-.9, 2.9), (-.55, 3.0), (-.2, 2.8), (.2, 3.0), (.5, 2.75), (.95, 2.95), (-1.2, 2.6), (1.2, 2.7))], 4), (8, 8, 10), False)
    for side, s in (('Left', 1), ('Right', -1)):
        part(side + 'UpperArm', limb_fn(2.7, .4, .3, .2, .46, .26, .8, .035, .07, 4 + s, s), dark_skin(ink, ink2, 5), (-.75, -.7, -3.1), (.75, .7, .6), .042, 800, 'UpperTorso', (1.5 * s, .08, 3.0))
        part(side + 'LowerArm', limb_fn(3.0, .24, .34, .17, .28, .22, -.9, .04, .08, 7 + s, s), dark_skin(ink, ink2, 6), (-.65, -.65, -3.3), (.65, .65, .4), .04, 800, side + 'UpperArm', (0, 0, -2.7))
        loose('Rags' + side, side + 'LowerArm', tubes(rags(7, (.12, .12, -2.4, -.6), 1.1, 20 + s)), (8, 8, 10), False)
        f = [(-.34, -.62, 1.55), (-.12, -.2, 1.85), (.12, .16, 1.8), (.34, .56, 1.5)]
        f = [(x * s, sp * s, L) for x, sp, L in f]
        th = ((-.3 * s, -.05, -.25), (-.78 * s, -.2, -.55), (-.98 * s, -.5, -1.05))
        part(side + 'Hand', hand_fn(.62, f, .115, .012, .9, th, .018), dark_skin(ink, ink2, 8), (-1.45, -1.25, -2.65), (1.45, .5, .35), .03, 1500, side + 'LowerArm', (0, 0, -3.0))
        part(side + 'UpperLeg', limb_fn(2.1, .38, .3, .2, .4, .26, .7, .035, .06, 9 + s, s), dark_skin(ink, ink2, 9), (-.65, -.65, -2.45), (.65, .65, .55), .045, 600, 'LowerTorso', (.5 * s, 0, 0))
        part(side + 'LowerLeg', limb_fn(1.85, .25, .27, .15, .28, .2, -.6, .03, .06, 11 + s, s), dark_skin(ink, ink2, 10), (-.6, -.6, -2.15), (.6, .6, .4), .042, 600, side + 'UpperLeg', (0, 0, -2.1))
        toes = [(-.2, -.35), (0, 0), (.2, .32)]
        def foot(P, s=s):
            d = smin(np.linalg.norm(P, axis=1) - .2, cap(P, (0, 0, 0), (0, -.45, -.06), .17, .15), .08)
            for x, sp in toes: d = smin(d, smin(cap(P, (x * .6, -.35, -.06), (x + sp * .5, -.85, -.03), .09, .08), cap(P, (x + sp * .5, -.85, -.03), (x + sp * .7, -1.2, -.13), .08, .012), .04), .06)
            return smax(d + fbm(P, 7, 2, 4) * .015, -(P[:, 2] + .15), .02)
        part(side + 'Foot', foot, dark_skin(ink, ink2, 12), (-.7, -1.35, -.3), (.7, .4, .4), .035, 500, side + 'LowerLeg', (0, 0, -1.85))

# ================================================================= PETE: huevo de hueso con sonrisa y cuello largo
def pete():
    skin, skin2 = (17, 16, 18), (66, 60, 58)
    bone = (206, 197, 176)
    def hips(P):
        d = ell(P, (0, .05, .12), (.42, .3, .34))
        for s in (-1, 1):
            d = smin(d, cap(P, (.12 * s, .1, .3), (.46 * s, -.05, .42), .1, .13), .1)   # crestas de la cadera
            d = smin(d, np.linalg.norm(P - V(.36 * s, 0, 0), axis=1) - .2, .12)
        return d + fbm(P, 7, 3, 1) * .02
    part('LowerTorso', hips, dark_skin(skin, skin2, 1), (-.8, -.6, -.4), (.8, .6, .75), .03, 700, None, (0, 0, 3.55))
    ribs = []
    for s in (-1, 1):
        for i in range(7):
            z = .75 + i * .21; w = .52 + .16 * math.sin(i / 6 * math.pi)
            ribs.append(bez((.05 * s, .33, z + .12), (w * 1.75 * s, .1, z + .05), (.1 * s, -.42, z - .12), 9))
    def torso(P):
        sp = bez((0, .1, 0), (0, .45, 1.1), (0, .22, 2.25), 9)
        d = chain(P, sp, [.13] * 9, .06)
        for p in sp: d = smin(d, np.linalg.norm(P - p - V(0, .13, 0), axis=1) - .085, .05)
        core = ell(P, (0, .0, 1.40), (.70, .45, 1.10))
        d = smin(d, core, .12)
        for s in (-1, 1): d = smin(d, ell(P, (.42 * s, .12, 1.95), (.42, .3, .36)), .16)
        d = smin(d, chain(P, ((0, .06, -.05), (0, .1, .35), (0, .04, .8)), (.24, .19, .36), .1), .16)   # cintura de piel seca
        for r in ribs: d = smin(d, chain(P, r, [.05] * 9, .02), .07)
        d = smin(d, cap(P, (0, -.4, .95), (0, -.36, 2.0), .06, .08), .06)
        for s in (-1, 1):
            d = smin(d, cap(P, (.06 * s, -.33, 2.08), (.78 * s, .02, 2.2), .07, .1), .06)
            d = smin(d, cap(P, (.2 * s, .3, 1.75), (.72 * s, .15, 2.15), .12, .13), .12)
        d = smax(d, -ell(P, (0, -.46, .45), (.3, .28, .38)), .14)
        pl = np.sin(P[:, 0] * 26 + fbm(P, 2, 2, 5) * 4) * np.clip(1 - np.abs(P[:, 2] - .35) / .45, 0, 1)   # pliegues del vientre
        return d + fbm(P, 8, 3, 2) * .016 + pl * .012
    part('UpperTorso', torso, dark_skin(skin, skin2, 2), (-1.05, -.75, -.25), (1.05, .8, 2.6), .028, 2600, 'LowerTorso', (0, 0, .45))
    # cuello: cuatro vertebras largas
    def neck(P):
        d = cap(P, (0, 0, 0), (0, 0, .5), .13, .125)
        for z in (.02, .17, .33, .5): d = smin(d, smin(np.linalg.norm(P - V(0, .02, z), axis=1) - .15, np.linalg.norm(P - V(0, .15, z), axis=1) - .075, .04), .04)
        for s in (-1, 1): d = smin(d, cap(P, (.09 * s, -.09, 0), (.07 * s, -.1, .5), .035), .03)
        return d + fbm(P, 9, 2, 3) * .01
    for i in range(4):
        part('Neck%d' % (i + 1), neck, dark_skin(skin, skin2, 3 + i, None if i < 2 else (-.4 + (3 - i) * .7, .9 + (3 - i) * .6, bone)), (-.35, -.35, -.25), (.35, .4, .75), .024, 420,
             'UpperTorso' if i == 0 else 'Neck%d' % i, (0, .2, 2.2) if i == 0 else (0, 0, .48))
    A, B, C = .80, .74, 1.04     # medio ancho, medio fondo, medio alto de la cabeza
    CY, CZ = -.18, .82
    def zm(x): return -.40 + .62 * x ** 2          # linea de la sonrisa (relativa al centro)
    def th(x): return .185 * np.sqrt(np.clip(1 - (x / .70) ** 2, 0, 1)) + .0
    def surf(x, z): return CY - B * math.sqrt(max(.02, 1 - (x / A) ** 2 - (z / C) ** 2))
    R = np.random.default_rng(5)
    teeth = []
    for row in (1, -1):
        for i in range(13):
            x = -.60 + i * .1 + R.uniform(-.012, .012)
            h = float(th(np.array([x]))[0]); z0 = zm(x) + row * (h + .05); z1 = zm(x) + row * R.uniform(-.005, .03)
            y = surf(x, zm(x)) + .045 + abs(x) * .03
            teeth.append((V(x, y + .02, CZ + z0), V(x + R.uniform(-.012, .012), y, CZ + z1), R.uniform(.043, .052)))
    def egg(P):
        q = P - V(0, CY, CZ)
        w = 1 - .10 * np.clip(-q[:, 2], 0, 1)      # algo mas angosta abajo
        d = ell(np.stack([q[:, 0] / w, q[:, 1], q[:, 2]], 1), (0, 0, 0), (A, B, C))
        for s in (-1, 1): d = smin(d, ell(q, (.52 * s, -.42, -.12), (.2, .16, .14)), .14)   # pomulos que empuja la sonrisa
        return d
    def sockets(P):
        q = P - V(0, CY, CZ)
        a = ell(q, (-.33, -.66, .25), (.235, .40, .37))
        b = ell(q, (.35, -.64, .29), (.205, .40, .30))
        a = smin(a, ell(q, (-.40, -.60, .02), (.13, .34, .17)), .08)      # la cuenca escurre hacia afuera
        b = smin(b, ell(q, (.42, -.58, .08), (.11, .34, .15)), .08)
        return np.minimum(a, b)
    def mouth(P):
        q = P - V(0, CY, CZ)
        d = np.maximum(np.abs(q[:, 2] - zm(q[:, 0])) - th(q[:, 0]), np.abs(q[:, 0]) - .70)
        return np.maximum(d * .75, q[:, 1] + .02)
    def slit(P):    # la raja sigue hasta atras: la cabeza esta partida
        q = P - V(0, CY, CZ)
        return np.maximum(np.abs(q[:, 2] - zm(np.clip(q[:, 0], -.72, .72)) - np.clip(q[:, 1] + .1, 0, 1) * .12) - .016, -(np.abs(q[:, 0]) - .55))
    def tooth(P):
        d = None
        for a, b, r in teeth:
            c = cap(P * V(1, .8, 1), a * V(1, .8, 1), b * V(1, .8, 1), r, r * .8)
            d = c if d is None else np.minimum(d, c)
        return d
    def crack(P):
        q = P - V(0, CY, CZ)
        n = np.abs(fbm(q, 1.7, 3, 41))
        return n + .06 * np.clip(.45 - q[:, 2], 0, 1)          # valores chicos = grieta (sobre todo arriba)
    def head(P):
        e = egg(P)
        d = smax(e, -sockets(P), .05)
        d = smax(d, -np.maximum(mouth(P), -(e + .42)), .025)
        d = smax(d, -np.maximum(slit(P), -(e + .06)), .012)
        d = d + np.where(e > -.05, np.clip(.018 - crack(P), 0, .018) * 1.5, 0)
        gum = np.maximum(np.maximum(np.abs(np.abs(P[:, 2] - CZ - zm(P[:, 0])) - th(P[:, 0]) - .01) - .05, e + .02), -(e + .20))
        d = smin(d, np.maximum(gum, np.abs(P[:, 0]) - .66), .03)
        d = np.minimum(d, np.maximum(np.maximum(tooth(P), e - .012), .05 - sockets(P)))
        d = smin(d, cap(P, (0, .05, 0), (0, -.02, .35), .15, .3), .12)
        return d + fbm(P, 6, 3, 7) * .010
    def headcol(P, N, ao):
        q = P - V(0, CY, CZ)
        e, so, mo, te = egg(P), sockets(P), mouth(P), tooth(P)
        st = fbm(P, 3, 4, 8)
        c = mix(np.repeat(lin(bone)[None], len(P), 0), lin((122, 104, 82)), np.clip(st * .7 + .15, 0, 1))
        c = mix(c, lin((70, 58, 48)), np.clip((.05 - crack(P)) / .05, 0, 1) * .9)
        # chorreados oscuros bajo los ojos
        for x0 in (-.35, .36):
            t = np.exp(-((q[:, 0] - x0 + noise(q, 3, 2) * .04) / .11) ** 2) * np.clip((.25 - q[:, 2]) / .15, 0, 1) * np.clip((q[:, 2] + .55) / .8, 0, 1)
            c = mix(c, lin((22, 17, 16)), t * np.clip(.75 + st, 0, 1) * np.clip(-q[:, 1] * 3, 0, 1))
        rim = np.clip(1 - so / .11, 0, 1)
        c = mix(c, lin((30, 24, 23)), rim ** 1.5)
        c = mix(c, lin((2, 2, 2)), np.clip((.01 - e) / .04, 0, 1) * (so < .035))
        c = mix(c, lin((2, 2, 2)), (so < .02).astype(np.float32))
        c = mix(c, lin((44, 26, 26)), np.clip(1 - mo / .06, 0, 1) * .85)
        c = mix(c, lin((9, 3, 3)), np.clip((-.05 - e) / .06, 0, 1) * (mo < .02))
        root = np.clip(fbm(P, 9, 2, 9) * .5 + .35, 0, 1)
        tc = mix(np.repeat(lin((222, 206, 158))[None], len(P), 0), lin((116, 84, 46)), root * .7)
        c = mix(c, tc, ((te < .014) & (so > .045)).astype(np.float32))
        c = mix(c, lin(skin), np.clip((.12 - P[:, 2]) / .15, 0, 1) * .7)
        return c * (.25 + .75 * ao)[:, None]
    part('Head', head, headcol, (-1.05, -1.15, -.25), (1.05, .8, 2.05), .021, 7000, 'Neck4', (0, 0, .5))
    pins = []
    def dot(cx, cz, r):
        y = CY - .50
        return [([(cx, y, cz - r), (cx, y - r * .5, cz), (cx, y, cz + r)], [r * .5, r, r * .5])]
    loose('Glow', 'Head', tubes(dot(-.335, CZ + .25, .042) + dot(.35, CZ + .30, .034), 8), (255, 246, 214), True)
    for side, s in (('Left', 1), ('Right', -1)):
        part(side + 'UpperArm', limb_fn(2.15, .17, .15, .10, .22, .155, 1.4, .02, .06, 14 + s, s), dark_skin(skin, skin2, 15), (-.4, -.4, -2.4), (.4, .4, .3), .028, 620, 'UpperTorso', (.82 * s, .05, 2.16))
        part(side + 'LowerArm', limb_fn(2.45, .13, .165, .08, .155, .11, -1.6, .02, .06, 16 + s, s), dark_skin(skin, skin2, 16, (-1.2, -2.5, bone)), (-.36, -.36, -2.65), (.36, .36, .25), .026, 620, side + 'UpperArm', (0, 0, -2.15))
        f = [(x * s, sp * s, L) for x, sp, L in ((-.17, -.34, 1.15), (-.055, -.1, 1.35), (.06, .1, 1.3), (.17, .32, 1.1))]
        th_ = ((-.14 * s, -.04, -.14), (-.4 * s, -.14, -.38), (-.5 * s, -.3, -.72))
        def hcol(P, N, ao, sd=17 + s):
            st = fbm(P, 5, 3, sd)
            c = mix(np.repeat(lin(bone)[None], len(P), 0), lin((112, 92, 72)), np.clip(st * .8 + .2, 0, 1))
            c = mix(c, lin((20, 16, 15)), np.clip((-1.1 - P[:, 2]) / .5, 0, 1))        # puntas ennegrecidas
            return c * (.25 + .75 * ao)[:, None]
        part(side + 'Hand', hand_fn(.34, f, .058, .012, .55, th_, .006), hcol, (-.85, -.8, -1.9), (.85, .3, .22), .019, 1300, side + 'LowerArm', (0, 0, -2.45))
        part(side + 'UpperLeg', limb_fn(1.8, .23, .17, .12, .25, .175, 1.2, .02, .06, 18 + s, s), dark_skin(skin, skin2, 19), (-.4, -.4, -2.1), (.4, .4, .3), .03, 520, 'LowerTorso', (.36 * s, 0, 0))
        part(side + 'LowerLeg', limb_fn(1.6, .14, .19, .085, .17, .115, -1.3, .02, .06, 20 + s, s), dark_skin(skin, skin2, 20), (-.36, -.36, -1.85), (.36, .36, .25), .028, 520, side + 'UpperLeg', (0, 0, -1.8))
        def foot(P, s=s):
            d = smin(np.linalg.norm(P, axis=1) - .11, cap(P, (0, 0, 0), (0, -.42, -.07), .09, .075), .05)
            for x in (-.12, -.04, .04, .12): d = smin(d, cap(P, (x * .7, -.38, -.07), (x * 1.7, -.82 - .1 * abs(x), -.11), .05, .02), .03)
            return smax(d + fbm(P, 9, 2, 4) * .008, -(P[:, 2] + .145), .015)
        part(side + 'Foot', foot, dark_skin(skin, skin2, 21), (-.35, -1.05, -.2), (.35, .22, .22), .024, 420, side + 'LowerLeg', (0, 0, -1.6))

# ================================================================= CARLA: arana de seis patas con mascara larga
def carla():
    ink, ink2 = (15, 13, 16), (64, 52, 56)
    pale = (196, 188, 178)
    # Cuerpo en horizontal. LowerTorso = abdomen; UpperTorso = torax (la raiz esta entre los dos)
    def abdomen(P):
        d = ell(P, (0, .95, .22), (.62, 1.0, .62))
        d = smin(d, cap(P, (0, 0, 0), (0, .6, .1), .24, .4), .2)
        d = smin(d, cap(P, (0, 1.7, .3), (0, 2.25, .62), .22, .03), .2)
        q = P - V(0, .95, .22)
        folds = np.sin(q[:, 1] * 11 + noise(P, 2, 3) * 1.6)
        d = d - .03 * folds * np.clip(1 - np.abs(q[:, 1]), 0, 1)
        for y in np.linspace(.2, 1.8, 7): d = smin(d, np.linalg.norm(P - V(0, y, .22 + .60 * math.sqrt(max(0, 1 - ((y - .95) / 1.0) ** 2))), axis=1) - .10, .07)
        return d + fbm(P, 6, 3, 1) * .022
    part('LowerTorso', abdomen, dark_skin(ink, ink2, 1), (-.95, -.5, -.65), (.95, 2.45, 1.15), .036, 1500, None, (0, .25, 2.75))
    def thorax(P):
        d = ell(P, (0, -.45, .02), (.5, .78, .4))
        for s in (-1, 1):
            for y in (-.95, -.4, .1): d = smin(d, np.linalg.norm(P - V(.45 * s, y, .1), axis=1) - .22, .14)
            for y in (-.8, -.55, -.3, -.05): d = smin(d, chain(P, bez((.02 * s, y, .38), (.75 * s, y, .15), (.1 * s, y - .06, -.38), 7), [.045] * 7, .02), .04)
        for y in np.linspace(-1.0, .2, 6): d = smin(d, np.linalg.norm(P - V(0, y, .38), axis=1) - .1, .07)
        d = smin(d, cap(P, (0, -.95, .05), (0, -1.25, .12), .2, .16), .12)
        return d + fbm(P, 7, 3, 2) * .018
    part('UpperTorso', thorax, dark_skin(ink, ink2, 2), (-1.0, -1.55, -.65), (1.0, .55, .75), .032, 1700, 'LowerTorso', (0, 0, 0))
    def neck(P):
        d = cap(P, (0, 0, 0), (0, -.42, .1), .15, .13)
        for t in (0, .33, .66, 1): d = smin(d, np.linalg.norm(P - V(0, -.42 * t, .1 * t + .05), axis=1) - .15, .04)
        return d + fbm(P, 9, 2, 3) * .012
    part('Neck1', neck, dark_skin(ink, ink2, 3), (-.35, -.75, -.3), (.35, .3, .4), .026, 380, 'UpperTorso', (0, -1.2, .1))
    # Mascara: cara larguisima que cuelga. Centro en (0,-.35,-.35); frente hacia -y
    CY, CZ = -.30, -.30
    def mask(P):
        q = P - V(0, CY, CZ)
        w = 1.0 - .30 * np.clip(-q[:, 2] / 1.2, 0, 1) + .10 * np.clip(q[:, 2], 0, 1)
        d = ell(np.stack([q[:, 0] / w, q[:, 1], q[:, 2]], 1), (0, 0, 0), (.56, .46, 1.28))
        for s in (-1, 1):
            d = smin(d, cap(q, (.40 * s, -.24, .02), (.22 * s, -.36, -.32), .085, .05), .10)      # pomulos filosos
            d = smin(d, cap(q, (.10 * s, -.40, .50), (.42 * s, -.24, .60), .08, .06), .09)          # cejas
        d = smin(d, cap(q, (0, -.42, .42), (0, -.56, -.02), .035, .06), .07)                          # tabique, sin nariz
        return d
    def eyes(P):
        q = P - V(0, CY, CZ)
        return np.minimum(ell(q, (-.235, -.44, .27), (.165, .26, .20)), ell(q, (.24, -.43, .19), (.185, .26, .235)))
    def balls(P):
        q = P - V(0, CY, CZ)
        return np.minimum(np.linalg.norm(q - V(-.225, -.27, .26), axis=1) - .125, np.linalg.norm(q - V(.225, -.26, .18), axis=1) - .14)
    def jaw(P):     # boca abierta de mas, hacia abajo
        q = P - V(0, CY, CZ)
        d = ell(q, (.015, -.34, -.72), (.225, .42, .40))
        return d
    R = np.random.default_rng(9)
    fangs = []
    for i in range(20):
        a = i / 20 * 2 * math.pi
        p = V(.015 + math.cos(a) * .215, CY - .40 + .16 * abs(math.cos(a)), CZ - .72 + math.sin(a) * .38)
        c = V(.015, CY - .30, CZ - .72)
        L = R.uniform(.10, .2)
        fangs.append((p, p + (c - p) / np.linalg.norm(c - p) * L + V(0, .02, 0)))
    def fang(P):
        d = None
        for a, b in fangs:
            c = cap(P, a, b, .026, .005); d = c if d is None else np.minimum(d, c)
        return d
    def crack(P): return np.abs(fbm(P - V(0, CY, CZ), 1.9, 3, 71))
    def head(P):
        m = mask(P)
        d = smax(m, -eyes(P), .045)
        d = smax(d, -np.maximum(jaw(P), -(m + .38)), .03)
        lip = np.abs(jaw(P)) - .034
        d = smin(d, np.maximum(lip, np.abs(m) - .04), .04)
        q = P - V(0, CY, CZ)
        for s in (-1, 1): d = smax(d, -cap(q, (.05 * s, -.62, -.12), (.035 * s, -.52, .0), .02), .02)
        d = d + np.where(m > -.05, np.clip(.016 - crack(P), 0, .016) * 1.4, 0)
        d = np.minimum(d, balls(P))
        d = np.minimum(d, fang(P))
        d = smin(d, cap(P, (0, 0, 0), (0, -.15, -.05), .16, .26), .1)
        return d + fbm(P, 7, 3, 5) * .008
    def headcol(P, N, ao):
        q = P - V(0, CY, CZ)
        m, ey, ja, ba, fa = mask(P), eyes(P), jaw(P), balls(P), fang(P)
        st = fbm(P * V(1, 1, .5), 4, 4, 6)
        c = mix(np.repeat(lin(pale)[None], len(P), 0), lin((128, 112, 108)), np.clip(st * .7 + .2, 0, 1))
        c = mix(c, lin((66, 48, 46)), np.clip((.045 - crack(P)) / .045, 0, 1) * .85)
        rim = np.clip(1 - ey / .16, 0, 1)
        c = mix(c, lin((78, 26, 26)), rim * .9)
        c = mix(c, lin((14, 6, 7)), np.clip(1 - np.abs(ey) / .035, 0, 1) * .8)
        run = np.exp(-((np.abs(q[:, 0]) - .23 + noise(q, 4, 2) * .03) / .06) ** 2) * np.clip((.1 - q[:, 2]) / .15, 0, 1) * np.clip((q[:, 2] + .75) / .8, 0, 1) * (q[:, 1] < -.05)
        c = mix(c, lin((34, 16, 18)), run * .85)
        c = mix(c, lin((48, 22, 26)), np.clip(1 - np.abs(ja) / .07, 0, 1) * .95)
        c = mix(c, lin((6, 2, 3)), np.clip((-.05 - m) / .06, 0, 1) * (ja < .0))
        vein = np.clip(.05 - np.abs(fbm(P, 9, 2, 9)), 0, .05) / .05
        c = mix(c, mix(np.repeat(lin((214, 212, 200))[None], len(P), 0), lin((130, 44, 40)), vein * .6), (ba < .012).astype(np.float32))
        c = mix(c, lin((190, 172, 128)), (fa < .009).astype(np.float32))
        c = mix(c, lin(ink), np.clip((q[:, 1] - .02 + np.clip(q[:, 2] - .62, 0, 1) * .75 + noise(q, 9, 3) * .06) / .10, 0, 1))
        return c * (.25 + .75 * ao)[:, None]
    part('Head', head, headcol, (-.75, -1.05, -1.75), (.75, .4, 1.15), .020, 6200, 'Neck1', (0, -.42, .1))
    # Pelo: mechones largos que caen por los lados y atras, algunos cruzan la cara
    hair = []
    for i in range(150):
        a = R.uniform(-.30, 1.30) * math.pi              # alrededor de la coronilla (deja libre el frente)
        front = i % 15 == 0
        x0, y0 = math.cos(a) * R.uniform(.2, .5), CY + .05 + math.sin(a) * R.uniform(.12, .36)
        if front: x0, y0 = R.uniform(-.4, .4), CY - .28
        z0 = CZ + 1.12 - (x0 / .56) ** 2 * .45 - ((y0 - CY) / .5) ** 2 * .3
        L = R.uniform(1.6, 2.5) if not front else R.uniform(.9, 1.7)
        out = np.array([x0, (y0 - CY)]); out /= np.linalg.norm(out) + 1e-6
        if front: out = np.array([x0 * .6, -.55])
        pts = [(x0 * .75, CY + (y0 - CY) * .75, z0 + .02)]
        for t in np.linspace(.15, 1, 6):
            k = min(1, t * 2.6)
            pts.append((x0 + out[0] * .24 * k + R.uniform(-.03, .03), y0 + out[1] * .22 * k + R.uniform(-.03, .03), z0 - L * t))
        r = R.uniform(.014, .030)
        hair.append((pts, [r * .8, r, r, r * .9, r * .75, r * .5, .003]))
    loose('Hair', 'Head', tubes(hair, 3), (12, 10, 11), False)
    # Seis patas: hacia arriba y afuera, luego una caida larga. Las de adelante terminan en mano.
    for side, s in (('Left', 1), ('Right', -1)):
        for i, (y, name) in enumerate(((-.95, 'Arm'), (-.4, 'Mid'), (.1, 'Leg'))):
            L1, L2 = (2.05, 2.75) if name == 'Arm' else ((2.2, 3.55) if name == 'Mid' else (2.35, 3.75))
            part(side + 'Upper' + name, limb_fn(L1, .13, .1, .085, .2, .15, 1.0, .016, .035, 30 + i * 2 + s, s), dark_skin(ink, ink2, 30 + i), (-.4, -.4, -L1 - .28), (.4, .4, .3), .03, 480, 'UpperTorso', (.5 * s, y, .12))
            def low(P, L=L2, sd=40 + i * 2 + s, hand=(name == 'Arm')):
                d = cap(P, (0, 0, 0), (.02 * s, .06, -L * .5), .105, .085)
                d = smin(d, cap(P, (.02 * s, .06, -L * .5), (0, 0, -L), .085, .065 if hand else .014), .06)
                d = smin(d, np.linalg.norm(P, axis=1) - .14, .06)
                for z in (.3, .55, .78): d = smin(d, np.linalg.norm(P - V(.02 * s, .05, -L * z), axis=1) - .1 * (1 - z * .4), .05)
                for z in (.2, .36, .5, .64): d = smin(d, cap(P, (0, .1, -L * z), (0, .3, -L * z - .12), .03, .004), .03)   # espinas
                return d + fbm(P * V(1, 1, .4), 8, 2, sd) * .012
            part(side + 'Lower' + name, low, dark_skin(ink, ink2, 34 + i, (-1.0, -L2, (120, 104, 98)) if name == 'Arm' else None), (-.3, -.3, -L2 - .15), (.3, .5, .25), .026, 520, side + 'Upper' + name, (0, 0, -L1))
        f = [(x * s, sp * s, L) for x, sp, L in ((-.13, -.42, .85), (-.045, -.14, 1.0), (.045, .14, 1.0), (.13, .42, .85))]
        def hcol(P, N, ao, sd=50 + s):
            c = mix(np.repeat(lin((150, 134, 126))[None], len(P), 0), lin((58, 40, 40)), np.clip(fbm(P, 6, 3, sd) * .8 + .3 + np.clip(-P[:, 2] - .7, 0, 1), 0, 1))
            return c * (.25 + .75 * ao)[:, None]
        part(side + 'HandArm', hand_fn(.26, f, .046, .008, .5, None, .006), hcol, (-.75, -.75, -1.45), (.75, .28, .2), .018, 900, side + 'LowerArm', (0, 0, -2.75))

# ================================================================= MASCOTAS
def fur(base, tip, seed, pattern=None):
    b, h = lin(base), lin(tip)
    def col(P, N, ao):
        s = fbm(P * V(1, .45, .6), 11, 3, seed)
        c = mix(np.repeat(b[None], len(P), 0), h, np.clip(.45 + s * .7, 0, 1))
        if pattern: c = pattern(P, N, c)
        return c * (.4 + .6 * ao)[:, None]
    return col

def quad(o):
    # o: medidas (studs) y colores. Frente hacia -y
    k = o['k']; F, T2, W = o['fur'], o['tip'], lin(o['white'])
    sd = o['seed']
    def coat(P, d, a=.018): return d + fbm(P * V(1, .5, .7), 13, 2, sd) * a * k
    def body_pat(P, N, c):
        if o['tabby']:
            s = np.sin(P[:, 1] * 17 / k + fbm(P, 3 / k, 2, 5) * 2.4) * np.clip(P[:, 2] / (.2 * k) + .7, 0, 1)
            c = mix(c, lin(o['stripe']), np.clip(s * 2 - .7, 0, 1) * .8)
        return mix(c, W, np.clip((-.16 * k - P[:, 2] + noise(P, 5, 3) * .05 * k) / (.10 * k), 0, 1) * o['belly'])
    r = o['r']
    def rear(P):
        d = ell(P, (0, -.05 * k, .02 * k), (r * .86, .52 * k, r * .92))
        for s in (-1, 1): d = smin(d, ell(P, (.62 * r * s, .10 * k, -.10 * k), (r * .5, .30 * k, .34 * k)), .10 * k)
        return coat(P, d)
    part('LowerTorso', rear, fur(F, T2, sd, body_pat), (-r * 1.5, -.75 * k, -.62 * k), (r * 1.5, .65 * k, .55 * k), .024 * k, 700, None, (0, o['zr'], o['hip']))
    def front(P):
        d = ell(P, (0, -.36 * k, 0), (r * .92, .60 * k, r * 1.04))
        d = smin(d, ell(P, (0, -.62 * k, -.04 * k), (r * .84, .34 * k, r * 1.06)), .1 * k)
        d = smin(d, cap(P, (0, -.70 * k, .10 * k), (0, -.95 * k, .30 * k), .24 * k, .19 * k), .12 * k)
        for s in (-1, 1): d = smin(d, ell(P, (.66 * r * s, -.62 * k, -.10 * k), (r * .42, .2 * k, .32 * k)), .08 * k)
        return coat(P, d)
    part('UpperTorso', front, fur(F, T2, sd + 1, body_pat), (-r * 1.5, -1.25 * k, -.62 * k), (r * 1.5, .35 * k, .62 * k), .024 * k, 900, 'LowerTorso', (0, -.38 * k, .03 * k))
    def neck(P): return coat(P, cap(P, (0, .08 * k, -.06 * k), (0, -.22 * k, .24 * k), .215 * k, .19 * k))
    part('Neck1', neck, fur(F, T2, sd + 2, lambda P, N, c: mix(c, W, np.clip((-P[:, 1] * .6 - P[:, 2] - .02 * k) / (.08 * k), 0, 1) * o['belly'])), (-.4 * k, -.6 * k, -.4 * k), (.4 * k, .4 * k, .6 * k), .022 * k, 260, 'UpperTorso', (0, -.80 * k, .20 * k))
    hr, mz = o['head'], o['muzzle']       # radio de la cabeza y largo del hocico
    ey = -hr * .74
    def headshape(P):
        d = ell(P, (0, -.10 * k, .12 * k), (hr, hr * 1.02, hr * .94))
        d = smin(d, cap(P, (0, -hr * .7 - .05 * k, .02 * k), (0, -hr * .7 - mz, -.015 * k), hr * .52, hr * .37), .07 * k)
        for s in (-1, 1): d = smin(d, ell(P, (hr * .52 * s, -hr * .45, -.02 * k), (hr * .42, hr * .5, hr * .42)), .08 * k)
        return d
    def ears(P):
        d = None
        for s in (-1, 1):
            if o['floppy']: e = chain(P, ((hr * .66 * s, .02 * k, .12 * k + hr * .66), (hr * 1.10 * s, -.03 * k, .12 * k + hr * .55), (hr * 1.20 * s, -.09 * k, .12 * k - hr * .25)), (.075 * k, .10 * k, .06 * k), .04 * k)
            else:
                q = P - V(hr * .56 * s, -.04 * k, .12 * k + hr * .82)
                e = np.maximum(np.maximum(np.abs(q[:, 0] - .06 * k * s * 0) - (hr * .40) * np.clip(1 - (q[:, 2] + .06 * k) / (hr * .95), 0, 1), np.abs(q[:, 1]) - .035 * k), -q[:, 2] - .08 * k) * .8
            d = e if d is None else np.minimum(d, e)
        return d
    ex, ez = hr * .43, .12 * k + hr * .16
    def eyeb(P): return np.minimum(np.linalg.norm(P - V(ex, ey - .055 * k, ez), axis=1), np.linalg.norm(P - V(-ex, ey - .055 * k, ez), axis=1)) - hr * o['eye']
    ny = -hr * .7 - mz - hr * .33
    def nose(P): return ell(P, (0, ny, .045 * k), (hr * .20, hr * .13, hr * .14))
    def head(P):
        d = smin(headshape(P), ears(P), .03 * k)
        m = np.maximum(np.abs(P[:, 2] + .075 * k - np.abs(P[:, 0]) * .25) - .008 * k, P[:, 1] + hr * .85)
        d = smax(d, -m, .012 * k)
        d = coat(P, d, .010)
        return np.minimum(np.minimum(d, eyeb(P)), nose(P))
    def hpat(P, N, ao, base=fur(F, T2, sd + 3)):
        c = base(P, N, ao)
        if o['tabby']:
            s = np.sin(np.abs(P[:, 0]) * 34 / k + P[:, 2] * 9 / k) * np.clip((P[:, 2] - .22 * k) / (.1 * k), 0, 1)
            c = mix(c, lin(o['stripe']), np.clip(s * 1.6 - .4, 0, 1) * .75)
        muz = np.clip((-P[:, 1] - hr * .92 + np.clip(.05 * k - P[:, 2], 0, 1) * .8) / (.10 * k), 0, 1)
        c = mix(c, W * (.6 + .4 * ao)[:, None], muz * o['belly'])
        c = mix(c, lin(o['earin']), np.clip(1 - (ears(P)) / (.02 * k), 0, 1) * (N[:, 1] < -.5) * (.0 if o['floppy'] else .8))
        q = np.minimum(np.linalg.norm(P - V(ex, ey - .055 * k, ez), axis=1), np.linalg.norm(P - V(-ex, ey - .055 * k, ez), axis=1))
        c = mix(c, lin((24, 16, 12)), np.clip(1 - (eyeb(P)) / (.028 * k), 0, 1))
        pup = np.minimum(np.linalg.norm((P - V(ex, ey - .055 * k, ez)) * V(1 / o['slit'], 0, 1), axis=1), np.linalg.norm((P - V(-ex, ey - .055 * k, ez)) * V(1 / o['slit'], 0, 1), axis=1)) / (hr * o['eye'])
        eyec = mix(np.repeat(lin(o['iris'])[None], len(P), 0), lin((6, 5, 5)), np.clip((o['pupil'] - pup) * 9, 0, 1))
        gl = np.minimum(np.linalg.norm(P - V(ex + hr * .06, ey - .055 * k - hr * o['eye'], ez + hr * .08), axis=1), np.linalg.norm(P - V(-ex + hr * .06, ey - .055 * k - hr * o['eye'], ez + hr * .08), axis=1))
        eyec = mix(eyec, lin((255, 255, 250)), np.clip(1 - gl / (hr * .055), 0, 1) * 1.4)
        c = mix(c, eyec, (eyeb(P) < .006 * k).astype(np.float32))
        c = mix(c, lin(o['nose']), (nose(P) < .006 * k).astype(np.float32))
        m = np.abs(P[:, 2] + .075 * k - np.abs(P[:, 0]) * .25) / (.02 * k)
        return mix(c, lin((30, 18, 16)), np.clip(1 - m, 0, 1) * (P[:, 1] < -hr * .85))
    part('Head', head, hpat, (-hr * 1.5, ny - .1 * k, -.5 * k), (hr * 1.5, hr * 1.1, .12 * k + hr * 1.85), .0135 * k, 2600, 'Neck1', (0, -.20 * k, .24 * k))
    # cola
    n, L, r0 = o['tail']
    for i in range(n):
        a, b = r0 * (1 - i / n * .45), r0 * (1 - (i + 1) / n * .45)
        def tail(P, a=a, b=b, last=(i == n - 1)): return coat(P, cap(P, (0, -.02 * k, 0), (0, L, 0), a, b * (.5 if last else 1)), .03)
        part('Tail%d' % (i + 1), tail, fur(F if i < n - 1 else o['tailtip'], T2 if i < n - 1 else o['tailtip'], sd + 5 + i), (-.3 * k, -.3 * k, -.3 * k), (.3 * k, L + .25 * k, .3 * k), .02 * k, 220,
             'LowerTorso' if i == 0 else 'Tail%d' % i, (0, .42 * k, .16 * k) if i == 0 else (0, L, 0))
    for side, s in (('Left', 1), ('Right', -1)):
        sock = lambda z0: (lambda P, N, c: mix(c, W, np.clip((z0 - P[:, 2]) / (.12 * k), 0, 1) * o['socks']))
        fl, hl = o['fore'], o['hind']
        part(side + 'UpperFore', lambda P: coat(P, smin(cap(P, (0, 0, 0), (0, .02 * k, -fl[0]), .155 * k, .088 * k), ell(P, (0, 0, -.1 * k), (.15 * k, .19 * k, .24 * k)), .06 * k), .01), fur(F, T2, sd + 9), (-.3 * k, -.3 * k, -fl[0] - .2 * k), (.3 * k, .3 * k, .28 * k), .02 * k, 240, 'UpperTorso', (o['x'] * s, -.60 * k, -.13 * k))
        part(side + 'LowerFore', lambda P: coat(P, cap(P, (0, 0, 0), (0, 0, -fl[1]), .088 * k, .062 * k), .008), fur(F, T2, sd + 10, sock(-fl[1] * .45)), (-.2 * k, -.2 * k, -fl[1] - .15 * k), (.2 * k, .2 * k, .15 * k), .017 * k, 200, side + 'UpperFore', (0, 0, -fl[0]))
        part(side + 'UpperHind', lambda P: coat(P, smin(cap(P, (0, 0, 0), (0, 0, -hl[0]), .19 * k, .09 * k), ell(P, (0, .02 * k, -.14 * k), (.15 * k, .27 * k, .32 * k)), .07 * k), .01), fur(F, T2, sd + 11), (-.35 * k, -.4 * k, -hl[0] - .2 * k), (.35 * k, .4 * k, .32 * k), .021 * k, 260, 'LowerTorso', (o['x'] * s, .08 * k, -.10 * k))
        part(side + 'LowerHind', lambda P: coat(P, cap(P, (0, 0, 0), (0, 0, -hl[1]), .09 * k, .06 * k), .008), fur(F, T2, sd + 12, sock(-hl[1] * .5)), (-.2 * k, -.2 * k, -hl[1] - .15 * k), (.2 * k, .2 * k, .15 * k), .017 * k, 200, side + 'UpperHind', (0, 0, -hl[0]))
        def paw(P):
            d = smin(np.linalg.norm(P, axis=1) - .068 * k, ell(P, (0, -.07 * k, -o['ankle'] + .065 * k), (.095 * k, .15 * k, .07 * k)), .04 * k)
            for x in (-.05, 0, .05): d = smin(d, np.linalg.norm(P - V(x * k, -.185 * k, -o['ankle'] + .05 * k), axis=1) - .043 * k, .012 * k)
            return smax(coat(P, d, .006), -(P[:, 2] + o['ankle']), .01)
        for leg in ('Fore', 'Hind'):
            part(side + 'Paw' + leg, paw, fur(F, T2, sd + 13, lambda P, N, c: mix(c, W, np.full(len(P), o['socks']))), (-.2 * k, -.35 * k, -o['ankle'] - .05 * k), (.2 * k, .2 * k, .2 * k), .0145 * k, 220, side + 'Lower' + leg, (0, 0, -(fl if leg == 'Fore' else hl)[1]))

def dog():
    quad(dict(k=1.0, seed=60, hip=1.62, zr=.62, x=.25, r=.40, fur=(150, 92, 44), tip=(206, 146, 82), white=(236, 226, 208), belly=1, socks=1, tabby=False, head=.36, muzzle=.27,
              floppy=True, eye=.165, iris=(74, 42, 20), pupil=.72, slit=1, nose=(20, 16, 16), earin=(190, 130, 120), tail=(2, .42, .125), tailtip=(236, 226, 208), fore=(.68, .70), hind=(.74, .74), ankle=.2))
def cat():
    quad(dict(k=.66, seed=80, hip=1.08, zr=.44, x=.15, r=.235, fur=(92, 90, 92), tip=(150, 146, 144), white=(232, 230, 226), belly=.9, socks=1, tabby=True, stripe=(38, 36, 40), head=.255, muzzle=.075,
              floppy=False, eye=.225, iris=(150, 186, 62), pupil=.62, slit=.45, nose=(206, 128, 122), earin=(214, 160, 152), tail=(3, .34, .062), tailtip=(44, 42, 46), fore=(.45, .46), hind=(.50, .49), ankle=.13))

# ---------------------------------------------------------------- construir
def lit_mat(name, img_c=None, img_n=None, img_r=None, color=(.5, .5, .5), emit=0):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Roughness'].default_value = .62
    b.inputs['Base Color'].default_value = (*color, 1)
    if emit:
        b.inputs['Emission Color'].default_value = (*color, 1); b.inputs['Emission Strength'].default_value = emit
    if img_c:
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = img_c; nt.links.new(t.outputs[0], b.inputs['Base Color'])
    if img_n:
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = img_n; t.image.colorspace_settings.name = 'Non-Color'
        nm = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(t.outputs[0], nm.inputs['Color']); nt.links.new(nm.outputs[0], b.inputs['Normal'])
    if img_r:
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = img_r; t.image.colorspace_settings.name = 'Non-Color'
        sp = nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(t.outputs[0], sp.inputs[0])
        nt.links.new(sp.outputs[1], b.inputs['Roughness']); nt.links.new(sp.outputs[2], b.inputs['Metallic'])
    return m

def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 1; sc.render.threads_mode = 'AUTO'
    {'Tomas': tomas, 'Pete': pete, 'Carla': carla, 'Dog': dog, 'Cat': cat}[WHO]()
    # Microdetalle del material alto: (fibras, estirado en z, poros, grietas finas, fuerza del relieve)
    MICRO = {
        'Tomas': {'Body': (16, .10, 38, 0, .55), 'Head': (20, .14, 46, 0, .45)},
        'Pete': {'Body': (15, .16, 40, 0, .5), 'Head': (9, .8, 52, 7.5, .30)},
        'Carla': {'Body': (17, .14, 42, 0, .5), 'Head': (12, .45, 50, 6.0, .26)},
    }.get(WHO, {'Body': (26, .12, 60, 0, .6), 'Head': (26, .2, 60, 0, .5)})
    def high_mat(kind):
        m = bpy.data.materials.new('high' + kind); m.use_nodes = True; nt = m.node_tree
        for n in list(nt.nodes): nt.nodes.remove(n)
        fs, fz, pores, craze, strength = MICRO[kind]
        N = lambda t: nt.nodes.new(t)
        L = nt.links.new
        tc = N('ShaderNodeTexCoord')
        mp = N('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (1, 1, fz); L(tc.outputs['Object'], mp.inputs['Vector'])
        n1 = N('ShaderNodeTexNoise'); n1.inputs['Scale'].default_value = fs; n1.inputs['Detail'].default_value = 6; n1.inputs['Roughness'].default_value = .62; n1.inputs['Distortion'].default_value = .5; L(mp.outputs[0], n1.inputs['Vector'])
        v1 = N('ShaderNodeTexVoronoi'); v1.inputs['Scale'].default_value = pores; L(tc.outputs['Object'], v1.inputs['Vector'])
        add = N('ShaderNodeMath'); add.operation = 'MULTIPLY_ADD'; add.inputs[1].default_value = .30; L(v1.outputs['Distance'], add.inputs[0]); L(n1.outputs[0], add.inputs[2])
        height = add
        dirt = N('ShaderNodeMapRange'); dirt.inputs['From Min'].default_value = .36; dirt.inputs['From Max'].default_value = .72; dirt.inputs['To Min'].default_value = .62; dirt.inputs['To Max'].default_value = 1.22; L(n1.outputs[0], dirt.inputs['Value'])
        shade = dirt
        if craze:
            v2 = N('ShaderNodeTexVoronoi'); v2.feature = 'DISTANCE_TO_EDGE'; v2.inputs['Scale'].default_value = craze
            warp = N('ShaderNodeTexNoise'); warp.inputs['Scale'].default_value = 5; L(tc.outputs['Object'], warp.inputs['Vector'])
            mixv = N('ShaderNodeVectorMath'); mixv.operation = 'MULTIPLY_ADD'; mixv.inputs[1].default_value = (.35, .35, .35); L(warp.outputs['Color'], mixv.inputs[0]); L(tc.outputs['Object'], mixv.inputs[2]); L(mixv.outputs[0], v2.inputs['Vector'])
            cr = N('ShaderNodeMapRange'); cr.inputs['From Min'].default_value = .004; cr.inputs['From Max'].default_value = .028; L(v2.outputs['Distance'], cr.inputs['Value'])
            h2 = N('ShaderNodeMath'); h2.operation = 'MULTIPLY_ADD'; h2.inputs[1].default_value = .55; L(cr.outputs[0], h2.inputs[0]); L(add.outputs[0], h2.inputs[2]); height = h2
            s1 = N('ShaderNodeMapRange'); s1.inputs['To Min'].default_value = .48; s1.inputs['To Max'].default_value = 1; L(cr.outputs[0], s1.inputs['Value'])
            s2 = N('ShaderNodeMath'); s2.operation = 'MULTIPLY'; L(s1.outputs[0], s2.inputs[0]); L(dirt.outputs[0], s2.inputs[1]); shade = s2
        a = N('ShaderNodeVertexColor'); a.layer_name = 'Col'
        mul = N('ShaderNodeVectorMath'); mul.operation = 'SCALE'; L(a.outputs[0], mul.inputs[0]); L(shade.outputs[0], mul.inputs['Scale'])
        rg = N('ShaderNodeVertexColor'); rg.layer_name = 'Rgh'
        rv = N('ShaderNodeMath'); rv.operation = 'MULTIPLY_ADD'; rv.inputs[1].default_value = .35; L(n1.outputs[0], rv.inputs[0])
        sep = N('ShaderNodeSeparateColor'); L(rg.outputs[0], sep.inputs[0]); off = N('ShaderNodeMath'); off.operation = 'SUBTRACT'; off.inputs[1].default_value = .17; L(sep.outputs[0], off.inputs[0]); L(off.outputs[0], rv.inputs[2])
        comb = N('ShaderNodeCombineColor'); L(rv.outputs[0], comb.inputs[1])
        emC = N('ShaderNodeEmission'); L(mul.outputs[0], emC.inputs[0])
        emR = N('ShaderNodeEmission'); L(comb.outputs[0], emR.inputs[0])
        bs = N('ShaderNodeBsdfPrincipled'); bp = N('ShaderNodeBump'); bp.inputs['Strength'].default_value = strength; bp.inputs['Distance'].default_value = .05; L(height.outputs[0], bp.inputs['Height']); L(bp.outputs[0], bs.inputs['Normal'])
        out = N('ShaderNodeOutputMaterial')
        return m, {'color': emC, 'rough': emR, 'normal': bs}, out
    HM = {k: high_mat(k) for k in ('Head', 'Body')}
    def use(kind):
        for m, d, out in HM.values(): m.node_tree.links.new(d[kind].outputs[0], out.inputs[0])
    lows, highs = [], []
    for i, p in enumerate(PARTS):
        P, Q = field_mesh(p['fn'], p['lo'], p['hi'], p['vox'] * FINE)
        P = P.astype(np.float32)
        me = bpy.data.meshes.new(p['name'] + '_hi')
        me.from_pydata(P.tolist(), [], Q[:, ::-1].tolist()); me.update()
        # solo la isla mas grande (fuera burbujas sueltas), menos en la cabeza, que lleva dientes y ojos aparte
        N = normals_of(p['fn'], P)
        ao = occlusion(p['fn'], P, N)
        col = np.clip(p['color'](P, N, ao), 0, 1)
        at = me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
        at.data.foreach_set('color', np.concatenate([col, np.ones((len(col), 1), np.float32)], 1).astype(np.float32).ravel())
        at = me.color_attributes.new('Rgh', 'FLOAT_COLOR', 'POINT')
        lum = col.mean(1); wet = np.clip(.30 + 1.1 * lum ** .6 + .25 * (1 - ao), .26, .82)     # lo oscuro brilla humedo, el hueso es mate
        at.data.foreach_set('color', np.stack([wet, wet, wet, np.ones_like(wet)], 1).astype(np.float32).ravel())
        me.materials.append(HM['Head' if p['name'] == 'Head' else 'Body'][0])
        hi = bpy.data.objects.new(p['name'] + '_hi', me); sc.collection.objects.link(hi)
        me.shade_smooth()
        off = (i * 6.0, 0, 0); hi.location = off
        lo = bpy.data.objects.new(p['name'], me.copy()); sc.collection.objects.link(lo); lo.location = off
        lo.data.materials.clear()
        bpy.context.view_layer.objects.active = lo
        tris = len(Q) * 2
        d = lo.modifiers.new('d', 'DECIMATE'); d.ratio = min(1, p['tris'] * DENSE / tris); d.use_collapse_triangulate = True
        bpy.ops.object.select_all(action='DESELECT'); lo.select_set(True)
        bpy.ops.object.modifier_apply(modifier='d')
        lo.data.name = p['name']
        if p['name'] != 'Head':
            import bmesh
            bm_ = bmesh.new(); bm_.from_mesh(lo.data); left, groups = set(bm_.verts), []
            while left:
                st = [left.pop()]; g = list(st)
                while st:
                    for e_ in st.pop().link_edges:
                        for v_ in e_.verts:
                            if v_ in left: left.discard(v_); st.append(v_); g.append(v_)
                groups.append(g)
            groups.sort(key=len)
            for g in groups[:-1]: bmesh.ops.delete(bm_, geom=g, context='VERTS')
            bm_.to_mesh(lo.data); bm_.free()
        for cn in ('Col', 'Rgh'):
            c = lo.data.color_attributes.get(cn)
            if c: lo.data.color_attributes.remove(c)
        lows.append(lo); highs.append(hi)
        print('  %-16s alta %6d  baja %5d' % (p['name'], tris, len(lo.data.polygons)), flush=True)
    # Dos laminas: la cabeza (se ve de cerca) y todo lo demas
    bk = sc.render.bake; bk.use_selected_to_active = True; bk.cage_extrusion = .03; bk.max_ray_distance = .09; bk.margin = 8; bk.use_clear = False
    for kind in ('Head', 'Body'):
        idx = [i for i, l in enumerate(lows) if (l.name == 'Head') == (kind == 'Head')]
        bpy.ops.object.select_all(action='DESELECT')
        for i in idx: lows[i].select_set(True)
        bpy.context.view_layer.objects.active = lows[idx[0]]
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.003, area_weight=0.0)
        bpy.ops.uv.select_all(action='SELECT')
        bpy.ops.uv.pack_islands(margin=.003, scale=True, rotate=True)
        bpy.ops.object.mode_set(mode='OBJECT')
        size = TEX if WHO in ('Tomas', 'Pete', 'Carla') else TEX // 2
        imgs = {}
        bm = bpy.data.materials.new('bake' + kind); bm.use_nodes = True; bt = bm.node_tree
        tn = bt.nodes.new('ShaderNodeTexImage'); bt.nodes.active = tn
        for i in idx: lows[i].data.materials.append(bm)
        for pas, typ, smp in (('color', 'EMIT', 4), ('normal', 'NORMAL', 3), ('rough', 'EMIT', 2)):
            use(pas)
            img = bpy.data.images.new('%s_%s_%s' % (WHO, kind, pas), size, size, is_data=pas != 'color')
            if pas == 'normal': img.generated_color = (.5, .5, 1, 1)
            tn.image = img; sc.cycles.samples = smp
            for i in idx:
                bpy.ops.object.select_all(action='DESELECT'); highs[i].select_set(True); lows[i].select_set(True)
                bpy.context.view_layer.objects.active = lows[i]
                bpy.ops.object.bake(type=typ)
            img.pack(); imgs[pas] = img
        m = lit_mat('%s_%s' % (WHO, kind), imgs['color'], imgs['normal'], imgs['rough'])
        for i in idx: lows[i].data.materials.clear(); lows[i].data.materials.append(m)
    for l in lows: l.location = (0, 0, 0)
    for h in highs:
        md = h.data; bpy.data.objects.remove(h); bpy.data.meshes.remove(md)
    extra = []
    for g in GLOW:
        me = bpy.data.meshes.new(g['name']); me.from_pydata([tuple(map(float, v)) for v in g['verts']], [], g['faces']); me.validate(); me.update(); me.shade_smooth()
        c = tuple(float(x) for x in lin(g['color']))
        ob = bpy.data.objects.new(g['name'], me); sc.collection.objects.link(ob)
        me.materials.append(lit_mat(g['name'], color=c, emit=4 if g['neon'] else 0)); extra.append(ob)
    # datos para armarlo: roblox = (-x, z, y)
    def rb(v): return [round(-float(v[0]), 4), round(float(v[2]), 4), round(float(v[1]), 4)]
    data = {'Parts': []}
    info = [(p['name'], p['parent'], p['at'], lows[i], None, False) for i, p in enumerate(PARTS)] + [(g['name'], g['parent'], [0, 0, 0], extra[i], g['color'], g['neon']) for i, g in enumerate(GLOW)]
    tot = 0
    for name, parent, at, ob, color, neon in info:
        co = np.array([v.co for v in ob.data.vertices]); lo, hi = co.min(0), co.max(0)
        tot += sum(len(f.vertices) - 2 for f in ob.data.polygons)
        data['Parts'].append({'Name': name, 'Parent': parent, 'At': rb(at), 'Center': rb((lo + hi) / 2), 'Size': [round(float(abs(x)), 4) for x in ((hi - lo)[0], (hi - lo)[2], (hi - lo)[1])], 'Color': color, 'Neon': neon, 'Loose': color is not None})
    json.dump(data, open(os.path.join(OUT, WHO + '.json'), 'w'), indent=1)
    print(WHO, 'triangulos:', tot)
    bpy.ops.object.select_all(action='DESELECT')
    # En el archivo van separadas para que el importador no las junte ni recentre
    for i, x in enumerate(lows + extra): x.location = (0, 0, 0); x.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, WHO + '.glb'), export_format='GLB', use_selection=True, export_apply=True, export_image_format='JPEG', export_jpeg_quality=90)
    return info

POSE = {   # giros (grados) de cada articulacion solo para la foto de prueba
    'Tomas': {'LeftUpperArm': (-38, -48, 0), 'LeftLowerArm': (-50, 62, 0), 'LeftHand': (20, -20, 0), 'RightUpperArm': (-20, 62, 0), 'RightLowerArm': (-30, -70, 0), 'RightHand': (0, 30, 0), 'UpperTorso': (14, 0, 0), 'Head': (-10, 8, 0), 'LeftUpperLeg': (-26, 0, 0), 'LeftLowerLeg': (30, 0, 0), 'RightUpperLeg': (10, 0, 0), 'RightLowerLeg': (18, 0, 0)},
    'Pete': {'UpperTorso': (8, -10, 0), 'Neck1': (16, -16, 0), 'Neck2': (14, -16, 0), 'Neck3': (6, -14, 0), 'Neck4': (-8, -10, 0), 'Head': (-24, 8, 0), 'LeftUpperArm': (-50, -30, 0), 'LeftLowerArm': (-85, 0, 0), 'LeftHand': (30, 0, 0), 'RightUpperArm': (12, 14, 0), 'RightLowerArm': (-30, 0, 0), 'LeftUpperLeg': (-24, 0, 0), 'LeftLowerLeg': (34, 0, 0)},
    'Carla': {'Head': (-6, 0, 10), 'LeftUpperArm': (-52, -100, 0), 'RightUpperArm': (-52, 100, 0), 'LeftLowerArm': (24, 118, 0), 'RightLowerArm': (24, -118, 0), 'LeftUpperMid': (0, -125, 0), 'RightUpperMid': (0, 125, 0), 'LeftLowerMid': (0, 128, 0), 'RightLowerMid': (0, -128, 0), 'LeftUpperLeg': (50, -120, 0), 'RightUpperLeg': (50, 120, 0), 'LeftLowerLeg': (-20, 128, 0), 'RightLowerLeg': (-20, -128, 0)},
}

def preview(info):
    from mathutils import Matrix, Euler, Vector
    sc = bpy.context.scene
    W = {}
    for name, parent, at, ob, color, neon in info:
        r = Euler([math.radians(a) for a in POSE.get(WHO, {}).get(name, (0, 0, 0))]).to_matrix().to_4x4()
        W[name] = (W[parent] if parent else Matrix()) @ Matrix.Translation(at) @ r
        ob.matrix_world = W[name]
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (.05, .06, .09, 1); bg.inputs[1].default_value = .6
    def area(loc, e, size, c, tgt=(0, 0, 5)):
        l = bpy.data.lights.new('a', 'AREA'); l.energy = e; l.size = size; l.color = c; o = bpy.data.objects.new('a', l); o.location = loc; sc.collection.objects.link(o)
        o.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    area((-6, -9, 10), 1500, 1.5, (1, .92, .8)); area((8, 4, 9), 1400, 2, (.55, .7, 1)); area((3, -8, 2), 160, 3, (1, .5, .4))
    bpy.ops.mesh.primitive_plane_add(size=60); f = bpy.context.object; f.data.materials.append(lit_mat('f', color=(.12, .12, .13)))
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 5, 0), rotation=(math.pi / 2, 0, 0)); f = bpy.context.object; f.data.materials.append(lit_mat('g', color=(.16, .13, .12)))
    cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co
    sc.cycles.samples = 40; sc.cycles.use_denoising = True; sc.view_settings.view_transform = 'Standard'
    hp = W['Head'].translation
    shots = {'Tomas': [((3.5, -13, 4.5), (0, 0, 4.6), 38, 'cuerpo'), ((hp.x + .6, hp.y - 4.2, hp.z + .2), (hp.x, hp.y, hp.z + .1), 50, 'cara')],
             'Pete': [((3.5, -13, 4.5), (0, 0, 4.7), 38, 'cuerpo'), ((hp.x + .9, hp.y - 4.6, hp.z + .6), (hp.x + .1, hp.y - .3, hp.z + .7), 50, 'cara')],
             'Carla': [((6, -11, 5), (0, 0, 2.4), 36, 'cuerpo'), ((hp.x + .8, hp.y - 4.4, hp.z), (hp.x, hp.y, hp.z - .35), 50, 'cara')]}.get(WHO, [((3.4, -4.2, 2.6), (0, 0, 1.0), 45, 'cuerpo'), None])
    hw = W['Head']; ctr = hw @ Vector({'Tomas': (0, -.4, .1), 'Pete': (0, -.3, .8), 'Carla': (0, -.4, -.4)}.get(WHO, (0, -.2, .1))); frt = (hw.to_3x3() @ Vector((.22, -1, .05))).normalized()
    shots[1] = (tuple(ctr + frt * (4.4 if WHO in POSE else 2.2)), tuple(ctr), 50, 'cara')
    for loc, tgt, lens, tag in shots:
        co.location = loc; co.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); cam.lens = lens
        sc.render.resolution_x, sc.render.resolution_y = 620, 700
        sc.render.filepath = os.path.join(TMP, '%s_%s.png' % (WHO, tag)); bpy.ops.render.render(write_still=True)

info = build()
if PREVIEW: preview(info)
print('LISTO', WHO)
