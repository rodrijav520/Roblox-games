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
PET_TRIS = .5 if WHO in ('Dog', 'Cat') else 1       # las mascotas se ven chicas: la mitad de triangulos
FINE = .58          # voxel mas chico que el de cada pieza: mas detalle en la malla alta
FINE_HEAD = .48     # la cabeza se ve de cerca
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
    return pts * vox + lo, quads[:, ::-1]      # convertToQuads las deja mirando hacia adentro: en Roblox se veia el modelo por dentro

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

# Trazos pegados a la cara: cada punto se proyecta sobre la malla final de la pieza (build), nunca sobre una forma ideal
def painted(name, parent, paths, color, neon, sides=4, lift=.008):
    GLOW.append(dict(name=name, parent=parent, paths=paths, sides=sides, lift=lift, color=color, neon=neon))

# Punto de la superficie que se ve de frente (desde -y) en (x, z)
def front_y(fn, x, z, y0=-3.0):
    y = y0
    for _ in range(160):
        d = float(fn(V(x, y, z)[None])[0])
        if d < .0015: break
        y += max(d * .7, .0015)
        if y > 2: break
    return y

# Listones planos de dos caras (pelo): lista de (puntos, anchos, direccion del ancho)
def ribbons(strands):
    vs, fs = [], []
    for pts, ws, side in strands:
        base = len(vs); side = np.asarray(side, float)
        for i, q in enumerate(pts):
            q = np.asarray(q, float)
            vs += [tuple(q - side * ws[i] / 2), tuple(q + side * ws[i] / 2)]
        for i in range(len(pts) - 1):
            a = base + i * 2
            fs.append((a, a + 1, a + 3, a + 2))
    return vs, fs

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
    def strand(P, seed):
        a = np.arctan2(P[:, 1], P[:, 0])
        return np.abs(np.sin(a * 5 + P[:, 2] * 3.1 + fbm(P, 1.3, 2, seed) * 3.5)) ** .6
    def wrap(P, seed, k=1.0):
        return (strand(P, seed) - .5) * .055 * k + fbm(P, 6, 2, seed) * .02
    # El lomo de cada fibra es mas claro y el surco es negro: el dibujo sigue a la forma, sin manchas sueltas
    def tar(seed, limb=False, lo_=(9, 8, 11), hi_=(98, 92, 106)):
        b, h = lin(lo_), lin(hi_)
        def col(P, N, ao):
            t = (.5 + .5 * np.sin(np.arctan2(P[:, 1], P[:, 0]) * 3 + seed + fbm(P * V(1, 1, .3), 4, 3, seed) * 3)) if limb else 1 - strand(P, seed)
            fib = fbm(P * V(1, 1, .16), 19, 3, seed + 2)
            c = mix(np.repeat(b[None], len(P), 0), h, np.clip(t ** 1.5 * .75 + fib * .30, 0, 1) * (ao ** 1.3))
            return c * (.30 + .70 * ao)[:, None]
        return col
    def hips(P):
        d = ell(P, (0, .05, .1), (.62, .46, .6))
        for s in (-1, 1): d = smin(d, np.linalg.norm(P - V(.5 * s, 0, 0), axis=1) - .36, .2)
        return d + wrap(P, 1)
    part('LowerTorso', hips, tar(1), (-1.2, -.9, -.75), (1.2, .9, 1.0), .045, 700, None, (0, 0, 4.1))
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
    part('UpperTorso', torso, tar(2), (-2.3, -1.2, -.6), (2.3, 1.5, 4.1), .05, 2200, 'LowerTorso', (0, 0, .55))
    def head(P):
        d = ell(P, (0, -.2, .12), (.66, .56, .74))
        d = smin(d, ell(P, (0, .15, .1), (.5, .5, .55)), .2)
        d = smin(d, ell(P, (0, -.35, -.42), (.42, .36, .4)), .18)
        for s in (-1, 1): d = smin(d, cap(P, (.3 * s, 0, .55), (.52 * s, .2, 1.05), .13, .025), .12)
        return d + wrap(P, 3, .55)
    # cara garabateada: ojos y sonrisa a rayones, chueca. Todo queda dentro del contorno de la cabeza.
    strokes = []
    def smile(x): return -.33 + (x + .02) ** 2 * 1.55 + x * .06
    for cx, cz, rx, rz, n in ((-.235, .27, .125, .165, 10), (.255, .33, .092, .108, 8)):
        for k in range(n):
            a = R.uniform(0, 6.28); span = R.uniform(2.6, 5.0); rr = R.uniform(.62, 1.02); el = R.uniform(-.10, .10); q = []
            for t in np.linspace(0, 1, 10):
                b = a + t * span; w = rr + el * math.sin(t * 3)
                q.append((cx + math.cos(b) * rx * w, 0, cz + math.sin(b) * rz * w))
            m = R.uniform(.012, .019)
            strokes.append((q, [m * f for f in (.25, .7, .95, 1, 1, 1, .95, .85, .6, .2)]))
    for k in range(24):
        x0 = R.uniform(-.42, .22); x1 = min(.43, x0 + R.uniform(.2, .55)); off = R.uniform(-.045, .045); tilt = R.uniform(-.05, .05); q = []
        for t in np.linspace(0, 1, 10):
            x = x0 + (x1 - x0) * t
            q.append((x, 0, smile(x) + off + tilt * (t - .5) + .006 * math.sin(t * 9 + k)))
        m = R.uniform(.012, .019)
        strokes.append((q, [m * f for f in (.2, .7, .95, 1, 1, 1, .95, .85, .55, .15)]))
    for k in range(15):   # dientes: rayas que cruzan la sonrisa
        x = -.41 + k * .0585; h = R.uniform(.045, .10); dx = R.uniform(-.018, .018)
        strokes.append(([(x + dx * t, 0, smile(x) + h * t) for t in (1, .5, 0, -.5, -1)], [.004, .013, .015, .013, .004]))
    pts2 = np.array([[q[0], q[2]] for st, _ in strokes for q in st], np.float32)
    tar_head = tar(3, hi_=(84, 78, 92))
    def headcol(P, N, ao):
        c = tar_head(P, N, ao)
        d = np.full(len(P), 9, np.float32)
        f = np.where(P[:, 1] < -.2)[0]
        for i in range(0, len(f), 20000):
            q = P[f[i:i + 20000]][:, [0, 2]]
            d[f[i:i + 20000]] = np.sqrt(((q[:, None, :] - pts2[None]) ** 2).sum(2)).min(1)
        c = c * (1 - .75 * np.exp(-(d / .055) ** 2))[:, None]            # carne quemada alrededor del trazo
        return c + lin((120, 118, 112)) * np.exp(-(d / .022) ** 2)[:, None] * .8
    part('Head', head, headcol, (-1, -1.1, -1.1), (1, .95, 1.35), .035, 3800, 'UpperTorso', (0, -.62, 2.35))
    painted('Glow', 'Head', strokes, (240, 240, 235), True, lift=.006)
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
        part(side + 'UpperArm', limb_fn(2.7, .4, .3, .2, .46, .26, .8, .035, .07, 4 + s, s), tar(5, True), (-.75, -.7, -3.1), (.75, .7, .6), .042, 800, 'UpperTorso', (1.5 * s, .08, 3.0))
        part(side + 'LowerArm', limb_fn(3.0, .24, .34, .17, .28, .22, -.9, .04, .08, 7 + s, s), tar(6, True), (-.65, -.65, -3.3), (.65, .65, .4), .04, 800, side + 'UpperArm', (0, 0, -2.7))
        loose('Rags' + side, side + 'LowerArm', tubes(rags(7, (.12, .12, -2.4, -.6), 1.1, 20 + s)), (8, 8, 10), False)
        f = [(-.34, -.62, 1.55), (-.12, -.2, 1.85), (.12, .16, 1.8), (.34, .56, 1.5)]
        f = [(x * s, sp * s, L) for x, sp, L in f]
        th = ((-.3 * s, -.05, -.25), (-.78 * s, -.2, -.55), (-.98 * s, -.5, -1.05))
        part(side + 'Hand', hand_fn(.62, f, .115, .012, .9, th, .018), tar(8, True), (-1.45, -1.25, -2.65), (1.45, .5, .35), .03, 1500, side + 'LowerArm', (0, 0, -3.0))
        part(side + 'UpperLeg', limb_fn(2.1, .38, .3, .2, .4, .26, .7, .035, .06, 9 + s, s), tar(9, True), (-.65, -.65, -2.45), (.65, .65, .55), .045, 600, 'LowerTorso', (.5 * s, 0, 0))
        part(side + 'LowerLeg', limb_fn(1.85, .25, .27, .15, .28, .2, -.6, .03, .06, 11 + s, s), tar(10, True), (-.6, -.6, -2.15), (.6, .6, .4), .042, 600, side + 'UpperLeg', (0, 0, -2.1))
        toes = [(-.2, -.35), (0, 0), (.2, .32)]
        def foot(P, s=s):
            d = smin(np.linalg.norm(P, axis=1) - .2, cap(P, (0, 0, 0), (0, -.45, -.06), .17, .15), .08)
            for x, sp in toes: d = smin(d, smin(cap(P, (x * .6, -.35, -.06), (x + sp * .5, -.85, -.03), .09, .08), cap(P, (x + sp * .5, -.85, -.03), (x + sp * .7, -1.2, -.13), .08, .012), .04), .06)
            return smax(d + fbm(P, 7, 2, 4) * .015, -(P[:, 2] + .15), .02)
        part(side + 'Foot', foot, tar(12, True), (-.7, -1.35, -.3), (.7, .4, .4), .035, 500, side + 'LowerLeg', (0, 0, -1.85))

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
        y = front_y(head, cx, cz) - r * .9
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
    # Pelo fino y mojado: hebras planas agrupadas en mechones que se juntan en la punta. Unos pocos cruzan la cara.
    hair = []
    def crown(a, rad):     # punto del craneo en el angulo a (0 = derecha, 90 = nuca) a rad (0..1) del centro de la coronilla
        x, y = math.cos(a) * .50 * rad, CY + .06 + math.sin(a) * .40 * rad
        z = CZ + 1.27 * math.sqrt(max(.05, 1 - (x / .60) ** 2 - ((y - CY) / .50) ** 2))
        return np.array([x, y, z])
    for i in range(64):
        front = i % 16 == 5
        a = R.uniform(-.16, 1.16) * math.pi if not front else R.uniform(1.30, 1.70) * math.pi
        rad = R.uniform(.35, 1.0)
        root = crown(a, rad)
        out = np.array([math.cos(a), math.sin(a), 0.]); L = R.uniform(1.5, 2.7) if not front else R.uniform(1.2, 2.0)
        drift = R.uniform(-.10, .10, 2); wave = R.uniform(0, 6.28)
        spine = [root]
        for t in np.linspace(.14, 1, 8):
            k = min(1, t * 2.4)
            q = np.array([out[0] * (.52 + .06 * k), CY + .04 + out[1] * (.44 + .08 * k), 0.])
            q[2] = root[2] - L * t ** 1.15
            q[0] += drift[0] * t + .035 * math.sin(t * 6 + wave); q[1] += drift[1] * t * (.4 if front else 1) + .025 * math.cos(t * 5 + wave)
            if t < .3: q = q * (t / .3) + (root + np.array([0, 0, -.02])) * (1 - t / .3)
            spine.append(q)
        side = np.array([-out[1], out[0], 0.])
        for j in range(6):
            sp = R.uniform(-.085, .085); dp = R.uniform(-.03, .03); l2 = R.uniform(.72, 1.0); tw = R.uniform(-.5, .5); ph = R.uniform(0, 6)
            pts = []
            for m_, q in enumerate(spine):
                t = m_ / (len(spine) - 1); gather = 1 - .72 * t ** 1.4       # se juntan hacia la punta
                z = root[2] + (q[2] - root[2]) * l2
                pts.append((q[0] + side[0] * sp * gather + out[0] * dp + .008 * math.sin(t * 14 + ph), q[1] + side[1] * sp * gather + out[1] * dp, z))
            w = R.uniform(.016, .030)
            sd = side * math.cos(tw) + out * math.sin(tw)
            hair.append((pts, [w * f for f in (.8, 1, 1, 1, .95, .85, .7, .45, .08)], sd))
    loose('Hair', 'Head', ribbons(hair), (17, 13, 15), False)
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
# Pelo corto: el color sale de hebras finas en el sentido en que crece (flow: 1 = a lo largo del cuerpo, 2 = hacia abajo)
def hairs(P, flow, seed, f=46):
    k = V(1, .09, 1) if flow == 1 else V(1, 1, .09)
    return fbm(P * k, f, 2, seed) * .6 + fbm(P * k, f * .35, 2, seed + 3) * .4

def edge(P, v, w, flow, seed):
    """0..1 con orilla de pelo: v pasa de -w a w, con hebras que invaden el otro color."""
    return np.clip(.5 + (v + hairs(P, flow, seed, 30) * w * 1.5) / (2 * w), 0, 1)

def coat(base, tip, flow, seed, pattern=None):
    b, t_ = lin(base), lin(tip)
    def col(P, N, ao):
        c = mix(np.repeat(b[None], len(P), 0), t_, np.clip(.46 + hairs(P, flow, seed) * .75 + fbm(P, 3, 2, seed) * .18, 0, 1))
        if pattern: c = pattern(P, N, c, flow, seed)
        return np.clip(c * (.42 + .58 * ao)[:, None], 0, 1)
    return col

def shade(c, k): return c * np.asarray(k, np.float32)

def eye_at(shape, x, z, r, sink):
    """Centro del ojo apoyado en la superficie de verdad (antes quedaban enterrados en la cabeza)."""
    return V(x, front_y(shape, x, z) + r * sink, z)

def eye_color(P, c, centers, r, iris, rim, pupil, slit, tol):
    for i, e in enumerate(centers):
        s = 1 if e[0] > 0 else -1
        d = np.linalg.norm(P - e, axis=1) - r
        look = P - e - V(.10 * r * s, 0, 0)                              # miran al frente
        u = np.sqrt((look[:, 0] / slit) ** 2 + look[:, 2] ** 2) / r
        disc = np.sqrt(look[:, 0] ** 2 + look[:, 2] ** 2) / r
        ic = mix(np.repeat(lin(iris)[None], len(P), 0), lin(iris) * .32, np.clip((disc - .55) / .35, 0, 1))
        ic = mix(ic, lin((255, 255, 255)) * .55 + lin(iris) * .5, np.clip(-look[:, 2] / r - .15, 0, 1) * .35)   # luz de abajo en el iris
        ic = mix(ic, lin((5, 4, 4)), np.clip((pupil - u) * 14, 0, 1))
        ic = mix(ic, lin((22, 14, 12)), np.clip((disc - .86) * 10, 0, 1))
        g = np.linalg.norm(P - (e + V(-.30 * r, -.86 * r, .42 * r)), axis=1)
        g2 = np.linalg.norm(P - (e + V(.34 * r, -.90 * r, -.28 * r)), axis=1)
        ic = mix(ic, V(1, 1, 1), np.clip(1.25 - g / (.20 * r), 0, 1)); ic = mix(ic, V(1, 1, 1), np.clip(1 - g2 / (.12 * r), 0, 1) * .5)
        c = mix(c, lin(rim), np.clip(1 - (d - tol) / (.26 * r), 0, 1) * .92)
        c = mix(c, ic, (d < tol).astype(np.float32))
    return c

def leg_parts(k, sd, x, fl, hl, ank, F, T2, girth, sock, fore_y, hind_y, claw, top=None):
    """Patas con codo, corvejon y dedos. Solo se modela el lado izquierdo; el derecho es su espejo."""
    def rough(P, d): return d + hairs(P, 2, sd, 40) * .0035 * k
    pat = lambda z0: (lambda P, N, c, fl_, sd_: mix(c, lin(sock), edge(P, z0 - P[:, 2], .05 * k, 2, sd_)) if sock else c)
    def ufore(P):
        d = cap(P, (0, .0, .0), (0, .03 * k, -fl[0]), .135 * k * girth, .078 * k * girth)
        d = smin(d, ell(P, (0, -.02 * k, -.12 * k), (.12 * k * girth, .19 * k * girth, .27 * k)), .07 * k)
        return rough(P, smin(d, np.linalg.norm(P - V(0, .05 * k, -fl[0] + .02 * k), axis=1) - .075 * k * girth, .03 * k))   # codo
    def lfore(P):
        d = cap(P, (0, .02 * k, 0), (0, 0, -fl[1] * .55), .078 * k * girth, .058 * k * girth)
        d = smin(d, cap(P, (0, 0, -fl[1] * .55), (0, 0, -fl[1]), .058 * k * girth, .056 * k * girth), .03 * k)
        return rough(P, smin(d, np.linalg.norm(P - V(0, -.01 * k, -fl[1] * .86), axis=1) - .066 * k * girth, .04 * k))
    def uhind(P):
        d = cap(P, (0, 0, 0), (0, -.01 * k, -hl[0]), .165 * k * girth, .078 * k * girth)
        d = smin(d, ell(P, (0, .03 * k, -.17 * k), (.125 * k * girth, .27 * k * girth, .34 * k)), .08 * k)
        return rough(P, smin(d, np.linalg.norm(P - V(0, -.04 * k, -hl[0] + .02 * k), axis=1) - .082 * k * girth, .04 * k))   # rodilla
    def lhind(P):
        d = cap(P, (0, -.01 * k, 0), (0, .02 * k, -hl[1] * .6), .082 * k * girth, .046 * k * girth)
        d = smin(d, cap(P, (0, .02 * k, -hl[1] * .6), (0, 0, -hl[1]), .046 * k * girth, .054 * k * girth), .03 * k)
        return rough(P, smin(d, cap(P, (0, .05 * k, -hl[1] * .97), (0, .035 * k, -hl[1] * .60), .042 * k * girth, .022 * k), .03 * k))   # tendon del corvejon
    def paw(P, w=1.0):
        d = cap(P, (0, 0, .02 * k), (0, -.02 * k, -ank * .62), .058 * k * girth, .062 * k * girth)
        d = smin(d, ell(P, (0, -.07 * k, -ank + .062 * k), (.092 * k * w, .125 * k, .062 * k)), .04 * k)
        toes = ((-.066, -.150), (-.023, -.182), (.023, -.182), (.066, -.150))
        for tx, ty in toes: d = smin(d, ell(P, (tx * k * w, ty * k, -ank + .044 * k), (.030 * k * w, .052 * k, .043 * k)), .010 * k)
        d = rough(P, d)
        for tx, ty in toes: d = np.minimum(d, cap(P, (tx * k * w, (ty - .040) * k, -ank + .040 * k), (tx * k * w, (ty - .072) * k, -ank + .016 * k), .011 * k, .004 * k))
        return smax(d, -(P[:, 2] + ank), .008 * k)
    def pawcol(P, N, ao, base=coat(sock or F, sock or T2, 2, sd + 13)):
        c = base(P, N, ao)
        return mix(c, lin(claw), np.clip((-.205 * k - P[:, 1]) / (.012 * k), 0, 1) * (P[:, 2] < -ank + .07 * k))
    for side, s in (('Left', 1), ('Right', -1)):
        part(side + 'UpperFore', ufore, coat(F, T2, 2, sd + 9, top), (-.3 * k, -.32 * k, -fl[0] - .16 * k), (.3 * k, .3 * k, .26 * k), .018 * k, 300, 'UpperTorso', (x * s, fore_y, -.13 * k))
        part(side + 'LowerFore', lfore, coat(F, T2, 2, sd + 10, pat(-fl[1] * .42)), (-.18 * k, -.18 * k, -fl[1] - .1 * k), (.18 * k, .18 * k, .14 * k), .0145 * k, 240, side + 'UpperFore', (0, 0, -fl[0]))
        part(side + 'UpperHind', uhind, coat(F, T2, 2, sd + 11, top), (-.3 * k, -.36 * k, -hl[0] - .16 * k), (.3 * k, .42 * k, .3 * k), .019 * k, 320, 'LowerTorso', (x * s, hind_y, -.10 * k))
        part(side + 'LowerHind', lhind, coat(F, T2, 2, sd + 12, pat(-hl[1] * .55)), (-.18 * k, -.18 * k, -hl[1] - .1 * k), (.18 * k, .2 * k, .16 * k), .0145 * k, 240, side + 'UpperHind', (0, 0, -hl[0]))
        for leg, L in (('Fore', fl), ('Hind', hl)):
            part(side + 'Paw' + leg, paw, pawcol, (-.17 * k, -.30 * k, -ank - .04 * k), (.17 * k, .14 * k, .12 * k), .0100 * k, 420, side + 'Lower' + leg, (0, 0, -L[1]))

def dog():
    # Canelo de la tienda: mestizo tipo sabueso, orejas caidas, manto cafe, pecho y hocico claros, collar rojo con placa
    sd = 60
    F, T2 = (134, 78, 36), (196, 130, 72)
    cream, dark = lin((238, 224, 200)), lin((66, 36, 20))
    def belly(P, N, c, flow, seed):
        c = mix(c, dark, edge(P, P[:, 2] - .20 + np.abs(P[:, 0]) * .25, .10, flow, seed) * .72)      # manto oscuro en el lomo
        return mix(c, cream, edge(P, -.20 - P[:, 2] + np.abs(P[:, 0]) * .10, .05, flow, seed + 1))
    def rear(P):
        d = ell(P, (0, .0, .0), (.285, .40, .315))
        d = smin(d, cap(P, (0, -.10, .03), (0, -.62, .03), .255, .27), .12)                         # cintura recogida
        for s in (-1, 1): d = smin(d, ell(P, (.17 * s, .06, -.10), (.145, .26, .28)), .09)
        return d + hairs(P, 1, sd, 40) * .004
    part('LowerTorso', rear, coat(F, T2, 1, sd, belly), (-.5, -.98, -.55), (.5, .56, .5), .022, 900, None, (0, .52, 1.62))
    def front(P):
        d = ell(P, (0, -.30, -.03), (.315, .56, .395))
        d = smin(d, ell(P, (0, -.70, -.04), (.25, .27, .345)), .12)                                 # quilla del pecho
        for s in (-1, 1): d = smin(d, ell(P, (.205 * s, -.60, -.04), (.115, .19, .28)), .08)
        d = smin(d, cap(P, (0, -.66, .14), (0, -.90, .36), .245, .19), .12)
        d = smin(d, cap(P, (0, -.2, .30), (0, .2, .27), .07, .06), .12)                              # cruz y lomo
        return d + hairs(P, 1, sd + 1, 40) * .004
    def chest(P, N, c, flow, seed):
        c = belly(P, N, c, flow, seed)
        return mix(c, cream, edge(P, -P[:, 1] - .74 - np.abs(P[:, 0]) * .8 - np.clip(P[:, 2] - .1, 0, 1) * .8, .05, 2, seed + 2))
    part('UpperTorso', front, coat(F, T2, 1, sd + 1, chest), (-.5, -1.2, -.55), (.5, .5, .62), .022, 1300, 'LowerTorso', (0, -.50, .03))
    ax = V(0, -.30, .32); ax = ax / np.linalg.norm(ax)
    cm = V(0, -.055, .085)
    def collar(P):
        q = P - cm; h = q @ ax; rad = np.linalg.norm(q - h[:, None] * ax, axis=1)
        return np.maximum(np.abs(h) - .040, np.abs(rad - .222) - .016) - .008
    def tag(P): return np.maximum(np.linalg.norm((P - V(0, -.262, -.115)) * V(1, 0, 1), axis=1) - .050, np.abs(P[:, 1] + .262 + .25 * (P[:, 2] + .115)) - .010) - .004
    def neck(P):
        d = cap(P, (0, .10, -.08), (0, -.20, .24), .225, .175) + hairs(P, 2, sd + 2, 40) * .004
        return np.minimum(np.minimum(d, collar(P)), tag(P))
    def neckcol(P, N, ao, base=coat(F, T2, 2, sd + 2, lambda P, N, c, fl, s_: mix(c, cream, edge(P, -P[:, 1] * .75 - P[:, 2] * .55 - .10 - np.abs(P[:, 0]) * .35, .05, 2, s_)))):
        c = base(P, N, ao); a_ = (.5 + .5 * ao)[:, None]
        q = P - cm; h = q @ ax
        red = mix(np.repeat(lin((176, 26, 24))[None], len(P), 0), lin((236, 190, 170)), (np.abs(np.abs(h) - .032) < .004) * .8)
        c = mix(c, red * a_, (collar(P) < .006).astype(np.float32))
        return mix(c, lin((226, 178, 72)) * a_, (tag(P) < .005).astype(np.float32))
    part('Neck1', neck, neckcol, (-.36, -.52, -.38), (.36, .40, .52), .0145, 900, 'UpperTorso', (0, -.80, .22))
    # --- cabeza
    def skull(P):
        d = ell(P, (0, -.13, .16), (.262, .30, .255))
        for s in (-1, 1):
            d = smin(d, ell(P, (.135 * s, -.22, .05), (.135, .20, .15)), .07)                        # mejillas
            d = smin(d, ell(P, (.105 * s, -.345, .262), (.070, .062, .048)), .045)                    # cejas
        d = smin(d, cap(P, (0, -.36, .075), (0, -.665, .045), .125, .094), .075)                      # hocico
        for s in (-1, 1): d = smin(d, ell(P, (.050 * s, -.585, -.012), (.062, .155, .074)), .035)      # belfos
        return smin(d, cap(P, (0, -.34, -.060), (0, -.60, -.072), .088, .056), .025)                   # quijada
    def ear(P):
        q = np.stack([np.abs(P[:, 0]), P[:, 1], P[:, 2]], 1) * V(2.3, 1, 1)
        d = chain(q, ((.215 * 2.3, -.02, .340), (.300 * 2.3, -.055, .235), (.326 * 2.3, -.100, .080), (.312 * 2.3, -.135, -.070)), (.060, .115, .128, .075), .05)
        return d / 1.9
    noz = V(0, -.775, .098)
    def nose(P):
        d = smin(ell(P, noz, (.060, .040, .042)), ell(P, noz + V(0, .012, -.028), (.034, .032, .030)), .015)
        for s in (-1, 1): d = smax(d, -ell(P, noz + V(.031 * s, -.034, -.006), (.014, .024, .011)), .006)
        return d
    r = .054
    E_ = [eye_at(skull, .122 * s, .186, r, .60) for s in (1, -1)]
    def balls(P): return np.minimum(np.linalg.norm(P - E_[0], axis=1), np.linalg.norm(P - E_[1], axis=1)) - r
    def lip(P): return -.030 + .20 * np.clip(P[:, 1] + .55, 0, .3) - .16 * np.abs(P[:, 0])
    def head(P):
        d = skull(P)
        lids = np.minimum(np.linalg.norm((P - E_[0]) * V(1, 1, 1.12), axis=1), np.linalg.norm((P - E_[1]) * V(1, 1, 1.12), axis=1)) - r * 1.20
        d = smin(d, lids, .022)
        for e in E_: d = smax(d, -ell(P, e + V(0, -r * .85, -.004), (r * .92, r * 1.1, r * .74)), .010)   # abertura de los parpados
        d = smin(d, ear(P), .022)
        d = smax(d, -np.maximum(np.abs(P[:, 2] - lip(P)) - .0055, P[:, 1] + .335), .008)                  # boca
        d = smax(d, -np.maximum(np.abs(P[:, 0]) - .004, np.maximum(P[:, 1] + .66, np.abs(P[:, 2] - .035) - .05)), .006)
        d = d + hairs(P, 1, sd + 3, 60) * .0026
        return np.minimum(np.minimum(d, balls(P)), nose(P))
    def headcol(P, N, ao, base=coat(F, T2, 1, sd + 3)):
        c = base(P, N, ao); a_ = (.45 + .55 * ao)[:, None]
        blaze = -np.abs(P[:, 0]) + .028 + np.clip(-P[:, 1] - .40, 0, 1) * .55 + np.clip(.06 - P[:, 2], 0, 1) * .9 - np.clip(-.30 - P[:, 1], -1, 0) * -.0
        blaze = np.where(P[:, 1] < -.16, blaze, blaze - (P[:, 1] + .16) * 1.2)
        c = mix(c, cream * a_, edge(P, blaze, .022, 1, sd + 4))
        c = mix(c, dark * a_, edge(P, .012 - ear(P), .012, 2, sd + 5) * .80)
        for e in E_: c = mix(c, lin((214, 156, 96)) * a_, np.clip(1 - np.linalg.norm(P - e - V(0, .02, .088), axis=1) / .042, 0, 1) * .8)   # motas sobre los ojos
        dots = (np.abs(P[:, 2] - lip(P) - .035) < .030) & (P[:, 1] < -.50) & (np.abs(P[:, 0]) > .05)
        c = mix(c, lin((60, 40, 30)), (noise(P, 46, 9) > .62) * dots * .8)                                       # base de los bigotes
        c = eye_color(P, c, E_, r, (84, 46, 20), (18, 11, 9), .62, 1, .0035)
        c = mix(c, mix(np.repeat(lin((30, 25, 26))[None], len(P), 0), lin((74, 66, 66)), np.clip(noise(P, 60, 4) * .5 + .2, 0, 1)) * a_, (nose(P) < .0045).astype(np.float32))
        return mix(c, lin((28, 14, 14)), np.clip(1 - np.abs(P[:, 2] - lip(P)) / .011, 0, 1) * (P[:, 1] < -.335) * .95)
    part('Head', head, headcol, (-.45, -.86, -.30), (.45, .30, .52), .0118, 4200, 'Neck1', (0, -.17, .22))
    for i, (a, b) in enumerate(((.082, .062), (.062, .022))):
        def tail(P, a=a, b=b):
            return smin(cap(P, (0, 0, 0), (0, .24, .02), a, (a + b) * .53), cap(P, (0, .24, .02), (0, .44, .06 if b > .05 else .04), (a + b) * .53, b), .04) + hairs(P, 1, sd + 6, 40) * .006
        part('Tail%d' % (i + 1), tail, coat(F, T2, 1, sd + 5 + i, (lambda P, N, c, fl, s_: mix(c, cream, edge(P, P[:, 1] - .24, .05, 1, s_))) if i else None), (-.16, -.14, -.14), (.16, .54, .2), .0135, 260,
             'LowerTorso' if i == 0 else 'Tail1', (0, .37, .17) if i == 0 else (0, .43, .05))
    leg_parts(1.0, sd, .215, (.68, .70), (.74, .74), .20, F, T2, 1.14, (238, 224, 200), -.62, .10, (34, 26, 24))

def cat():
    # Gata atigrada gris: cuerpo largo y fino, orejas grandes, ojos verdes de raya, cola en tres tramos y bigotes
    sd, k = 80, .66
    F, T2 = (104, 98, 94), (164, 154, 144)
    white, stripe = lin((236, 232, 226)), lin((34, 30, 32))
    def tabby(P, N, c, flow, seed):
        f = P[:, 1] if flow == 1 else P[:, 2]
        s = np.sin(f * 34 + fbm(P, 4.5, 2, seed) * 1.9 + np.abs(P[:, 0]) * 5)
        side = np.clip((P[:, 2] + .16) / .16, 0, 1) if flow == 1 else 1.0
        c = mix(c, stripe, np.clip(s * 2.6 - .9 + hairs(P, flow, seed, 34) * .9, 0, 1) * side * .86)
        if flow == 1:
            c = mix(c, stripe, edge(P, .022 - np.abs(P[:, 0]) - (P[:, 2] < 0) * 1.0, .012, 1, seed) * .9)       # raya del lomo
            c = mix(c, white, edge(P, -.115 - P[:, 2], .030, 1, seed + 1))
        return c
    def rear(P):
        d = ell(P, (0, .01, .0), (.180, .27, .195))
        d = smin(d, cap(P, (0, -.05, .01), (0, -.42, .02), .165, .170), .08)
        for s in (-1, 1): d = smin(d, ell(P, (.098 * s, .035, -.05), (.088, .165, .175)), .05)
        return d + hairs(P, 1, sd, 60) * .003
    part('LowerTorso', rear, coat(F, T2, 1, sd, tabby), (-.31, -.66, -.34), (.31, .36, .30), .0145, 900, None, (0, .36, .80))
    def front(P):
        d = ell(P, (0, -.20, -.01), (.168, .37, .205))
        d = smin(d, ell(P, (0, -.44, -.02), (.135, .16, .185)), .07)
        for s in (-1, 1): d = smin(d, ell(P, (.110 * s, -.38, -.01), (.064, .115, .165)), .05)
        d = smin(d, cap(P, (0, -.43, .07), (0, -.57, .19), .140, .112), .07)
        return d + hairs(P, 1, sd + 1, 60) * .003
    part('UpperTorso', front, coat(F, T2, 1, sd + 1, lambda P, N, c, fl, s_: mix(tabby(P, N, c, fl, s_), white, edge(P, -P[:, 1] - .485 - np.abs(P[:, 0]) * .7 - np.clip(P[:, 2] - .05, 0, 1) * .7, .03, 2, s_))), (-.31, -.78, -.34), (.31, .32, .36), .0145, 1100, 'LowerTorso', (0, -.34, .02))
    def neck(P): return cap(P, (0, .06, -.06), (0, -.10, .12), .158, .136) + hairs(P, 2, sd + 2, 60) * .003
    part('Neck1', neck, coat(F, T2, 2, sd + 2, lambda P, N, c, fl, s_: mix(tabby(P, N, c, fl, s_), white, edge(P, -P[:, 1] * .8 - P[:, 2] * .5 - .055, .03, 2, s_))), (-.22, -.30, -.24), (.22, .24, .30), .0125, 420, 'UpperTorso', (0, -.52, .13))
    def skull(P):
        d = ell(P, (0, -.080, .100), (.186, .176, .146))
        for s in (-1, 1):
            d = smin(d, ell(P, (.092 * s, -.110, .046), (.104, .112, .088)), .05)
            d = smin(d, ell(P, (.031 * s, -.238, .048), (.043, .046, .034)), .022)                                # almohadillas del bigote
        d = smin(d, cap(P, (0, -.16, .115), (0, -.262, .080), .056, .026), .045)                                 # puente
        return smin(d, ell(P, (0, -.215, .010), (.046, .052, .030)), .022)
    def ear(P):
        # Oreja: triangulo ancho, macizo y curvo, con la cuenca por delante (una lamina hueca no se deja hornear)
        q = np.stack([np.abs(P[:, 0]) - .112, P[:, 1] + .045, P[:, 2] - .185], 1)
        q = np.stack([q[:, 0] * .96 - q[:, 2] * .27, q[:, 1], q[:, 2] * .96 + q[:, 0] * .27], 1)
        h = np.clip(q[:, 2] / .165, -.3, 1)
        half = .083 * (1 - h) ** .80
        y0 = -.016 + 2.6 * q[:, 0] ** 2                                      # curva hacia atras en el centro
        thick = .026 - .013 * np.clip(h, 0, 1)
        flat = np.abs(q[:, 1] + y0 * 1.0 - .018) - thick
        return smax(smax(flat, np.abs(q[:, 0]) - half, .010), q[:, 2] - .160, .010) * .8
    def inner(P):
        q = np.stack([np.abs(P[:, 0]) - .112, P[:, 1], P[:, 2] - .185], 1)
        return np.sqrt((q[:, 0] - .022) ** 2 + ((q[:, 2] - .062) * .52) ** 2) - .036
    noz = V(0, -.292, .076)
    def nose(P): return ell(P, noz, (.021, .013, .014))
    r = .041
    E_ = [eye_at(skull, .078 * s, .126, r, .40) for s in (1, -1)]
    def lip(P):       # boca en forma de w, con las esquinas hacia arriba
        x = np.abs(P[:, 0]); return .036 - .020 * np.sin(np.clip(x / .042, 0, 1) * np.pi * .75) + .30 * np.clip(x - .042, 0, .05)
    def balls(P): return np.minimum(np.linalg.norm(P - E_[0], axis=1), np.linalg.norm(P - E_[1], axis=1)) - r
    def head(P):
        d = skull(P)
        lids = np.minimum(np.linalg.norm(P - E_[0], axis=1), np.linalg.norm(P - E_[1], axis=1)) - r * 1.17
        d = smin(d, lids, .014)
        for i, e in enumerate(E_):      # abertura almendrada, con la esquina de afuera mas alta
            s = 1 - 2 * i; q = P - e
            q = np.stack([q[:, 0] * .966 + q[:, 2] * .259 * s, q[:, 1], q[:, 2] * .966 - q[:, 0] * .259 * s], 1)
            d = smax(d, -ell(q, (0, -r * .85, 0), (r * .98, r * 1.1, r * .76)), .007)
        d = smin(d, ear(P), .012)
        lipz = lip(P)
        d = smax(d, -np.maximum(np.abs(P[:, 2] - lipz) - .0032, np.maximum(P[:, 1] + .205, np.abs(P[:, 0]) - .074)), .005)
        d = smax(d, -np.maximum(np.abs(P[:, 0]) - .0025, np.maximum(P[:, 1] + .24, np.abs(P[:, 2] - .054) - .014)), .004)
        d = d + hairs(P, 1, sd + 3, 80) * .0018
        return np.minimum(np.minimum(d, balls(P)), nose(P))
    def headcol(P, N, ao, base=coat(F, T2, 1, sd + 3)):
        c = base(P, N, ao); a_ = (.45 + .55 * ao)[:, None]
        top = np.clip((P[:, 2] - .165) / .03, 0, 1)
        c = mix(c, stripe * a_, np.clip(np.cos(np.abs(P[:, 0]) * 92) * 2.2 - .7 + hairs(P, 1, sd, 34) * .6, 0, 1) * top * (np.abs(P[:, 0]) < .115) * .88)         # la M de la frente
        cheek = np.clip((np.abs(P[:, 0]) - .095) / .03, 0, 1) * (P[:, 2] < .14)
        c = mix(c, stripe * a_, np.clip(np.sin(P[:, 2] * 78 + P[:, 1] * 26) * 2.2 - .8, 0, 1) * cheek * .8)
        c = mix(c, white * a_, edge(P, .062 - P[:, 2] + np.clip(-P[:, 1] - .16, 0, 1) * .55 - np.abs(P[:, 0]) * .25, .018, 1, sd + 4))
        for e in E_: c = mix(c, white * a_, np.clip(1 - np.abs(np.linalg.norm(P - e, axis=1) - r * 1.42) / (.24 * r), 0, 1) * .65)
        c = mix(c, lin((222, 158, 150)) * a_, np.clip(1 - inner(P) / .02, 0, 1) * (N[:, 1] < -.15) * (P[:, 2] > .20) * (ear(P) < .012) * .8)
        c = eye_color(P, c, E_, r, (150, 196, 66), (20, 15, 15), .60, .40, .003)
        c = mix(c, lin((214, 126, 122)) * a_, (nose(P) < .003).astype(np.float32))
        lipz = lip(P)
        return mix(c, lin((70, 40, 40)), np.clip(1 - np.abs(P[:, 2] - lipz) / .006, 0, 1) * (P[:, 1] < -.205) * .9)
    part('Head', head, headcol, (-.27, -.33, -.10), (.27, .14, .42), .0076, 4200, 'Neck1', (0, -.075, .105))
    wh = []
    for s in (-1, 1):
        for j in range(4):
            z0 = .058 - j * .011; y0 = -.262 + j * .010
            wh.append(([tuple(q) for q in bez((.036 * s, y0, z0), (.15 * s, y0 - .030, z0 + .034 - j * .014), (.245 * s, y0 + .040, z0 + .002 - j * .028), 6)], list(np.linspace(.0030, .0006, 6))))
    loose('Whiskers', 'Head', tubes(wh, 3), (240, 238, 232), False)
    for i in range(3):
        a, b = (.052, .046, .042)[i], (.046, .042, .022)[i]
        ring = (lambda P, N, c, fl, s_, last=(i == 2): mix(c, stripe, np.clip(np.sin(P[:, 1] * 40 + 1) * 2.6 - .4 + last * np.clip((P[:, 1] - .16) * 30, 0, 4), 0, 1) * .9))
        part('Tail%d' % (i + 1), lambda P, a=a, b=b: cap(P, (0, 0, 0), (0, .33, 0), a, b) + hairs(P, 1, sd + 5, 60) * .005, coat(F, T2, 1, sd + 5 + i, ring), (-.11, -.09, -.11), (.11, .42, .11), .0095, 220,
             'LowerTorso' if i == 0 else 'Tail%d' % i, (0, .235, .095) if i == 0 else (0, .325, 0))
    leg_parts(k, sd, .118, (.305, .315), (.355, .345), .13, F, T2, 1.10, (236, 232, 226), -.40, .05, (190, 176, 168), tabby)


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
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'
    sc.cycles.samples = 1; sc.render.threads_mode = 'AUTO'
    {'Tomas': tomas, 'Pete': pete, 'Carla': carla, 'Dog': dog, 'Cat': cat}[WHO]()
    # Microdetalle del material alto: (fibras, estirado en z, poros, grietas finas, fuerza del relieve)
    MICRO = {
        'Tomas': {'Body': (16, .10, 38, 0, .55), 'Head': (20, .14, 46, 0, .45)},
        'Pete': {'Body': (15, .16, 40, 0, .5), 'Head': (9, .8, 52, 7.5, .30)},
        'Carla': {'Body': (17, .14, 42, 0, .5), 'Head': (12, .45, 50, 6.0, .26)},
    }.get(WHO, {'Body': (62, .10, 90, 0, .34), 'Along': (62, .10, 90, 0, .34), 'Head': (74, .22, 110, 0, .26)})   # pelo corto: hebras finas en el sentido del cuerpo
    def high_mat(kind):
        m = bpy.data.materials.new('high' + kind); m.use_nodes = True; nt = m.node_tree
        for n in list(nt.nodes): nt.nodes.remove(n)
        fs, fz, pores, craze, strength = MICRO[kind]
        N = lambda t: nt.nodes.new(t)
        L = nt.links.new
        tc = N('ShaderNodeTexCoord')
        mp = N('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (1, fz, 1) if kind == 'Along' else (1, 1, fz); L(tc.outputs['Object'], mp.inputs['Vector'])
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
    HM = {k: high_mat(k) for k in MICRO}
    def use(kind):
        for m, d, out in HM.values(): m.node_tree.links.new(d[kind].outputs[0], out.inputs[0])
    lows, highs = [], []
    # Las extremidades derechas son el espejo de las izquierdas: comparten textura, que asi rinde casi el doble
    names = {p['name'] for p in PARTS}
    twin = lambda n: 'Left' + n[5:] if n.startswith('Right') and 'Left' + n[5:] in names else None
    for i, p in enumerate(PARTS):
        if twin(p['name']):
            lows.append(None); highs.append(None)
            continue
        P, Q = field_mesh(p['fn'], p['lo'], p['hi'], p['vox'] * (FINE_HEAD if p['name'] == 'Head' else FINE))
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
        me.materials.append(HM['Head' if p['name'] == 'Head' else ('Along' if p['name'].endswith('Torso') and 'Along' in HM else 'Body')][0])
        hi = bpy.data.objects.new(p['name'] + '_hi', me); sc.collection.objects.link(hi)
        me.shade_smooth()
        off = (i * 6.0, 0, 0); hi.location = off
        lo = bpy.data.objects.new(p['name'], me.copy()); sc.collection.objects.link(lo); lo.location = off
        lo.data.materials.clear()
        bpy.context.view_layer.objects.active = lo
        tris = len(Q) * 2
        d = lo.modifiers.new('d', 'DECIMATE'); d.ratio = min(1, (p['tris'] * PET_TRIS) * DENSE / tris); d.use_collapse_triangulate = True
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
    bk = sc.render.bake; bk.use_selected_to_active = True; bk.cage_extrusion = .07 if WHO == "Pete" else .03; bk.max_ray_distance = .16 if WHO == "Pete" else .09; bk.margin = 2; bk.use_clear = False
    for kind in ('Head', 'Body'):
        idx = [i for i, l in enumerate(lows) if l and (l.name == 'Head') == (kind == 'Head')]
        bpy.ops.object.select_all(action='DESELECT')
        for i in idx: lows[i].select_set(True)
        bpy.context.view_layer.objects.active = lows[idx[0]]
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=math.radians(86 if WHO in ("Tomas", "Carla") else 62), island_margin=.002, area_weight=0.0)
        bpy.ops.uv.select_all(action='SELECT')
        bpy.ops.uv.average_islands_scale()
        bpy.ops.uv.pack_islands(margin=5 / (TEX if WHO in ('Tomas', 'Pete', 'Carla') else TEX // 2), margin_method='FRACTION', scale=True, rotate=True, shape_method='CONCAVE')
        bpy.ops.object.mode_set(mode='OBJECT')
        uv_a = world_a = 0
        for i in idx:
            me_ = lows[i].data; uv_ = me_.uv_layers.active.data
            for f_ in me_.polygons:
                q_ = [uv_[l_].uv for l_ in f_.loop_indices]
                uv_a += abs(sum(q_[k_][0] * q_[(k_ + 1) % len(q_)][1] - q_[(k_ + 1) % len(q_)][0] * q_[k_][1] for k_ in range(len(q_)))) / 2
                world_a += f_.area
        print('  lamina %s: %.0f%% usada, %.0f pixeles por stud' % (kind, uv_a * 100, math.sqrt(uv_a / world_a) * (TEX if WHO in ('Tomas', 'Pete', 'Carla') else TEX // 2)))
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
            if pas == 'rough': img.scale(size // 2, size // 2)      # el brillo no necesita tanta resolucion
            img.pack(); imgs[pas] = img
        m = lit_mat('%s_%s' % (WHO, kind), imgs['color'], imgs['normal'], imgs['rough'])
        for i in idx: lows[i].data.materials.clear(); lows[i].data.materials.append(m)
    for l in lows:
        if l: l.location = (0, 0, 0)
    by_name = {l.name: l for l in lows if l}
    for i, p in enumerate(PARTS):
        if lows[i] is None:
            src = by_name[twin(p['name'])]
            ob = bpy.data.objects.new(p['name'], src.data.copy()); ob.data.name = p['name']; sc.collection.objects.link(ob)
            for v_ in ob.data.vertices: v_.co.x = -v_.co.x
            ob.data.flip_normals()
            lows[i] = ob
    for h in highs:
        if h is None: continue
        md = h.data; bpy.data.objects.remove(h); bpy.data.meshes.remove(md)
    extra = []
    from mathutils.bvhtree import BVHTree
    from mathutils import Vector as Vec
    for g in GLOW:
        if 'paths' in g:       # a la superficie de la malla final, un pelo hacia afuera
            tree = BVHTree.FromObject(next(l for l in lows if l.name == g['parent']), bpy.context.evaluated_depsgraph_get())
            snapped = []
            for q, rs in g['paths']:
                out_ = []
                for x, _, z in q:
                    hit, nrm, _i, _d = tree.ray_cast(Vec((x, -4, z)), Vec((0, 1, 0)))
                    if hit is None or abs(nrm.y) < .12:
                        hit, nrm, _i, _d = tree.find_nearest(Vec((x, -.6, z)))
                    if nrm.y > 0: nrm = -nrm        # la malla reducida puede traer las normales hacia adentro
                    out_.append(tuple(hit + nrm * g['lift']))
                snapped.append((out_, rs))
            g['verts'], g['faces'] = tubes(snapped, g['sides'])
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
    'Dog': {'LeftUpperHind': (-24, 0, 0), 'LeftLowerHind': (46, 0, 0), 'LeftPawHind': (-22, 0, 0), 'RightUpperHind': (-14, 0, 0), 'RightLowerHind': (40, 0, 0), 'RightPawHind': (-26, 0, 0), 'LeftUpperFore': (16, 0, 0), 'LeftLowerFore': (-20, 0, 0), 'LeftPawFore': (4, 0, 0), 'RightUpperFore': (4, 0, 0), 'RightLowerFore': (-14, 0, 0), 'RightPawFore': (10, 0, 0), 'Tail1': (42, 0, 0), 'Tail2': (22, 0, 0), 'Head': (4, 0, 8)},
    'Carla': {'Head': (-6, 0, 10), 'LeftUpperArm': (-52, -100, 0), 'RightUpperArm': (-52, 100, 0), 'LeftLowerArm': (24, 118, 0), 'RightLowerArm': (24, -118, 0), 'LeftUpperMid': (0, -125, 0), 'RightUpperMid': (0, 125, 0), 'LeftLowerMid': (0, 128, 0), 'RightLowerMid': (0, -128, 0), 'LeftUpperLeg': (50, -120, 0), 'RightUpperLeg': (50, 120, 0), 'LeftLowerLeg': (-20, 128, 0), 'RightLowerLeg': (-20, -128, 0)},
}

def preview(info):
    from mathutils import Matrix, Euler, Vector
    sc = bpy.context.scene
    W = {}
    for name, parent, at, ob, color, neon in info:
        r = Euler([math.radians(a) for a in POSE.get('Dog' if WHO == 'Cat' else WHO, {}).get(name, (0, 0, 0))]).to_matrix().to_4x4()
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
             'Carla': [((6, -11, 5), (0, 0, 2.4), 36, 'cuerpo'), ((hp.x + .8, hp.y - 4.4, hp.z), (hp.x, hp.y, hp.z - .35), 50, 'cara')]}.get(WHO, [((3.4, -4.2, 2.6), (0, 0, 1.0), 45, 'cuerpo') if WHO == 'Dog' else ((2.3, -2.9, 1.8), (0, 0, .7), 45, 'cuerpo'), None])
    hw = W['Head']; ctr = hw @ Vector({'Tomas': (0, -.4, .1), 'Pete': (0, -.3, .8), 'Carla': (0, -.4, -.4)}.get(WHO, (0, -.2, .1))); frt = (hw.to_3x3() @ Vector((.22, -1, .05))).normalized()
    shots[1] = (tuple(ctr + frt * (2.1 if WHO == 'Dog' else 1.5 if WHO == 'Cat' else 4.4)), tuple(ctr), 50, 'cara')
    for loc, tgt, lens, tag in shots:
        co.location = loc; co.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); cam.lens = lens
        sc.render.resolution_x, sc.render.resolution_y = 620, 700
        sc.render.filepath = os.path.join(TMP, '%s_%s.png' % (WHO, tag)); bpy.ops.render.render(write_still=True)

info = build()
if PREVIEW: preview(info)
print('LISTO', WHO)
