# Patio trasero (Store.Yard) modelado por codigo, ya en las medidas y el lugar que ocupa en el juego.
#   blender -b -P tools/yard/yard.py -- ground|walls|bin|wall|junk|neon|kit [preview]
# ground y walls usan las texturas de tools/yard/surfaces.py (correrlo antes). bin, wall, junk y kit se hornean aqui.
# Deja docs/modelos/yard/<Grupo>.glb y .json (centro y tamano de cada pieza en coordenadas del mapa).
# Los puntos se escriben en ejes de Roblox (X derecha, Y arriba, Z hacia el fondo) y se pasan a Blender con B().
import bpy, bmesh, json, math, os, random, sys
import numpy as np
from mathutils import Vector, Matrix, noise

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "tools", "props"))
import props as P

OUT = P.OUT = os.path.join(HERE, "out")
P.DEST = os.path.join(ROOT, "docs", "modelos", "yard")
os.makedirs(P.DEST, exist_ok=True)
R = math.radians
rnd = random.Random(12)
X0, X1, Z0, Z1 = -4.0, 33.0, 21.5, 37.0


def B(p):
    return Vector((-p[0], p[2], p[1]))


# ---------------------------------------------------------------- piezas en ejes de Roblox
def Bx(piece, m, pos, size, bev=0.03, rot=(0, 0, 0), seg=1):
    return P.box(piece, m, B(pos), (size[0], size[2], size[1]), bev, seg, (-rot[0], rot[2], rot[1]))


def Cy(piece, m, pos, r, h, axis="Y", n=16, bev=0.0, r2=None):
    return P.cyl(piece, m, B(pos), r, h, {"Y": "Z", "Z": "Y", "X": "X"}[axis], n, bev, r2)


def Tu(piece, m, pts, r, sides=6, smooth=0, caps=True):
    path = P.spline([B(p) for p in pts], smooth) if smooth else [B(p) for p in pts]
    if isinstance(r, tuple):
        r = [r[0] + (r[1] - r[0]) * i / (len(path) - 1) for i in range(len(path))]
    return P.tube(piece, m, path, r, sides, caps)


def Dc(piece, m, pos, w, h, facing="+Z", uv=(0, 0, 1, 1)):
    """Pegatina plana. facing: hacia donde mira en Roblox."""
    n = {"+Z": (0, 0, 1), "-Z": (0, 0, -1), "+X": (1, 0, 0), "-X": (-1, 0, 0), "+Y": (0, 1, 0)}[facing]
    n = B(n)
    up = Vector((0, 0, 1)) if abs(n.z) < 0.5 else Vector((0, 1, 0))
    u, c = up.cross(n) * w / 2, B(pos)
    v = up * h / 2
    a, b, x, y = uv
    return P.obj(piece, [c - u - v, c + u - v, c + u + v, c - u + v], [(0, 1, 2, 3)], m, [[(a, b), (x, b), (x, y), (a, y)]], smooth=False)


def cut(o, n):
    """Mas vertices en una pieza para poder abollarla."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=n, use_grid_fill=True)
    bm.to_mesh(o.data)
    bm.free()
    return o


def dent(o, amp, scale, seed=0, keep=None):
    """Abolla: mueve cada punto con ruido. keep(v) -> 0..1 cuanto se mueve."""
    off = Vector((seed * 7.3, seed * 3.1, seed * 5.7))
    for v in o.data.vertices:
        k = keep(v.co) if keep else 1.0
        v.co += noise.noise_vector(v.co * scale + off) * amp * k
    o.data.update()
    return o


def move(since, M):
    """Coloca en su lugar todo lo creado desde PARTS[since] (M en ejes de Roblox)."""
    C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    T = C @ M @ C.inverted()
    for _, o in P.PARTS[since:]:
        o.data.transform(T)


def at(x, y, z, ry=0, rx=0, rz=0, s=1.0):
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(R(ry), 4, "Y") @ Matrix.Rotation(R(rx), 4, "X") @ Matrix.Rotation(R(rz), 4, "Z") @ Matrix.Scale(s, 4)


# ---------------------------------------------------------------- superficies (textura ya hecha)
def tex_material(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def img(tag, color):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(OUT, "%s_%s.jpg" % (name, tag)))
        t.image.colorspace_settings.name = "sRGB" if color else "Non-Color"
        return t
    nt.links.new(img("color", True).outputs[0], b.inputs["Base Color"])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(img("orm", False).outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(img("normal", False).outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], b.inputs["Normal"])
    return m


def sample(h, u, v):
    """Relieve promediado alrededor de (u, v) de la imagen (0..1, v hacia abajo)."""
    ny, nx = h.shape
    i, j = int(min(max(u, 0), 0.9999) * nx), int(min(max(v, 0), 0.9999) * ny)
    k = 5
    return float(h[max(0, j - k):j + k + 1, max(0, i - k):i + k + 1].mean())


def sheet(name, h, us, vs, pos, mat, u0=0.0, u1=1.0, skip=None):
    """Malla de una superficie. us/vs: cortes 0..1 dentro del tramo; pos(u, v, relieve) -> punto en Roblox."""
    verts, uv = [], []
    for v in vs:
        for u in us:
            verts.append(B(pos(u, v, sample(h, u0 + (u1 - u0) * u, v))))
            uv.append((u, 1 - v))
    n = len(us)
    faces, fuv = [], []
    for j in range(len(vs) - 1):
        for i in range(n - 1):
            if skip and skip((us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2):
                continue
            f = (j * n + i, (j + 1) * n + i, (j + 1) * n + i + 1, j * n + i + 1)
            faces.append(f)
            fuv.append([uv[k] for k in f])
    return P.obj(name, verts, faces, mat, fuv)


def ground():
    h = np.load(os.path.join(OUT, "ground_h.npy"))
    w = (X1 - X0) / 3
    lin = lambda n: [i / n for i in range(n + 1)]
    for i in range(3):
        sheet("Ground%d" % (i + 1), h, lin(66), lin(84), lambda u, v, y, i=i: (X0 + (i + u) * w, y - 0.02, Z0 + v * (Z1 - Z0)),
              tex_material("ground%d" % i), i / 3, (i + 1) / 3)


def walls():
    lin = lambda n: [i / n for i in range(n + 1)]
    h = np.load(os.path.join(OUT, "west_h.npy"))
    sheet("WallWest", h, lin(96), lin(60), lambda u, v, d: (X0 - 0.03 + d, 10 * (1 - v), 37.5 - 16 * u), tex_material("west"))
    h = np.load(os.path.join(OUT, "east_h.npy"))
    sheet("WallEast", h, lin(96), lin(60), lambda u, v, d: (X1 + 0.03 - d, 10 * (1 - v), 21.5 + 16 * u), tex_material("east"))
    h = np.load(os.path.join(OUT, "back_h.npy"))
    door = lambda x, y: 11.9 < x < 17.1 and y < 8.75
    for i in range(2):
        a = X0 + i * 18.5
        us = sorted(set(lin(50) + [(x - a) / 18.5 for x in (11.9, 17.1) if a < x < a + 18.5]))
        vs = sorted(set(lin(34) + [1 - 8.75 / 14]))
        sheet("WallBack%d" % (i + 1), h, us, vs, lambda u, v, d, a=a: (a + 18.5 * u, 14 * (1 - v), Z0 + 0.01 + d), tex_material("back%d" % i),
              i / 2, (i + 1) / 2, lambda u, v, a=a: door(a + 18.5 * u, 14 * (1 - v)))
    fence(tex_material("planks"))


def fence(m):
    """Tablones torcidos, rajados y con huecos; travesanos y postes con la misma madera."""
    r = random.Random(4)
    PW, PH = 1 / 12, 9.5

    def board(cx, y0, y1, z, wid, thick, strip, flip, lean=0.0, bow=0.0, top="saw", lying=False):
        rows = 9
        cols = 5
        jag = [r.uniform(-0.05, 0.03) for _ in range(cols + 1)]
        if top == "snap":
            jag = [r.uniform(-0.9, 0.5) for _ in range(cols + 1)]
        verts, faces, uvs = [], [], []

        def pt(i, j, front):
            s, t = i / cols - 0.5, j / rows
            y = y0 + (y1 - y0) * t + (jag[i] if j == rows else 0)
            x = cx + s * wid + lean * (t - 0.0) + math.sin(t * 5 + strip) * 0.015
            zz = z + bow * math.sin(math.pi * t) + s * s * 0.10 * (1 if strip % 2 else -1)
            p = (x, y, zz + (0 if front else thick))
            return (y, x, zz) if lying else p

        def tuv(i, j):
            s = i / cols
            s = 1 - s if flip else s
            y = y0 + (y1 - y0) * j / rows + (jag[i] if j == rows else 0)
            if lying:
                y = (y * 0.27 + strip) % 9.0
            return ((strip + 0.03 + 0.94 * s) * PW, min(0.999, max(0.001, y / PH)))
        base = {}
        for front in (True, False):
            for j in range(rows + 1):
                for i in range(cols + 1):
                    base[(i, j, front)] = len(verts)
                    verts.append(B(pt(i, j, front)))
        for front in (True, False):
            for j in range(rows):
                for i in range(cols):
                    q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                    if front != lying:
                        q.reverse()
                    # el frente mira al patio (-Z)
                    faces.append(tuple(base[(a, b, front)] for a, b in q))
                    uvs.append([tuv(a, b) for a, b in q])
        for j in range(rows):  # cantos
            for i, rev in ((0, False), (cols, True)):
                q = [(i, j, True), (i, j + 1, True), (i, j + 1, False), (i, j, False)]
                if rev != lying:
                    q.reverse()
                faces.append(tuple(base[k] for k in q))
                uvs.append([((strip + (0.05 if k[2] else 0.12)) * PW, tuv(k[0], k[1])[1]) for k in q])
        for i in range(cols):  # punta
            q = [(i, rows, True), (i + 1, rows, True), (i + 1, rows, False), (i, rows, False)]
            if lying:
                q.reverse()
            faces.append(tuple(base[k] for k in q))
            uvs.append([(tuv(k[0], k[1])[0], tuv(k[0], k[1])[1] - (0 if k[2] else 0.02)) for k in q])
        o = P.obj("Fence", verts, faces, m, uvs, smooth=False)
        return o
    for i in range(22):
        x = X0 + 0.75 + i * 1.5
        top = 8.75 + (i * 7 % 5) * 0.13
        kind = "saw"
        if i in (5, 14):  # dos tablones quebrados: por ahi se cuela la luz de la calle
            top, kind = (6.3 if i == 5 else 4.9), "snap"
        board(x, 0.02 + r.uniform(0, 0.08), top, Z1 + 0.03, 1.4 + r.uniform(-0.05, 0.03), 0.16, (i * 5) % 12, i % 3 == 0,
              r.uniform(-0.07, 0.07), r.uniform(-0.03, 0.04), kind)
    for y in (1.6, 7.2):
        for a, b in ((X0, 12.6), (12.5, 28.9)):
            board(y, a, b, Z1 - 0.12, 0.34, 0.16, 3 if y < 2 else 8, False, r.uniform(-0.05, 0.05), 0.02, "saw", True)
    for i, x in enumerate((X0 + 0.25, 4, 12.5, 21, 28.9)):
        board(x, 0, 9.45, Z1 - 0.42, 0.46, 0.44, (i * 2 + 1) % 12, False)


# ---------------------------------------------------------------- piezas horneadas
def arts():
    A = P.art
    Wh, Ye, Bk, Re, Gr = (226, 222, 206), (212, 172, 44), (22, 22, 22), (160, 40, 30), (40, 84, 62)
    return {
        "waste": A("waste", 768, 256, Wh, [("rect", 384, 128, 740, 232, Gr), ("text", 384, 166, 74, "GREENHILL", Wh, "bold", 680), ("text", 384, 78, 48, "WASTE & RECYCLING", Wh, "bold", 660)]),
        "caution": A("caution", 512, 256, Ye, [("rect", 256, 214, 512, 84, Bk), ("text", 256, 214, 56, "CAUTION", Ye, "bold", 440), ("text", 256, 126, 38, "KEEP LID CLOSED", Bk, "bold", 460), ("text", 256, 58, 38, "DO NOT CLIMB", Bk, "bold", 460)]),
        "volt": A("volt", 384, 512, Ye, [("rect", 192, 256, 352, 480, Bk), ("rect", 192, 256, 332, 460, Ye), ("poly", [(230, 440), (120, 270), (185, 270), (150, 130), (270, 310), (205, 310)], Bk), ("text", 192, 78, 46, "DANGER", Bk, "bold", 300)]),
        "dial": A("dial", 512, 512, Wh, [("disc", 256, 256, 250, (60, 62, 62)), ("disc", 256, 256, 232, Wh), ("rect", 256, 330, 260, 74, Bk), ("text", 256, 330, 60, "0 4 1 7 9", Wh, "mono", 240), ("text", 256, 222, 34, "KILOWATT HOURS", Bk, "bold", 300), ("rect", 256, 150, 300, 12, (120, 120, 118)), ("rect", 220, 150, 26, 34, Re)]),
        "gas": A("gas", 512, 384, Wh, [("text", 256, 292, 96, "PROPANE", Re, "tall", 470), ("rect", 256, 210, 470, 12, Re), ("text", 256, 140, 44, "FLAMMABLE GAS", Bk, "bold", 440), ("text", 256, 66, 40, "NO SMOKING", Bk, "bold", 420)]),
        "fragile": A("fragile", 512, 256, (164, 126, 84), [("text", 256, 176, 92, "FRAGILE", (120, 36, 28), "tall", 420), ("text", 256, 70, 46, "ALICE'S 24/7", (60, 44, 30), "bold", 420)]),
        "iced": A("iced", 384, 320, (30, 72, 140), [("rect", 192, 160, 356, 292, Wh), ("rect", 192, 160, 336, 272, (30, 72, 140)), ("text", 192, 188, 170, "ICE", Wh, "tall", 300), ("text", 192, 62, 40, "10 LB BAG", Wh, "bold", 280)]),
        "zing": A("zing", 512, 160, (150, 34, 30), [("text", 256, 80, 104, "FIZZ", Wh, "tall", 400)]),
        "paper": A("paper", 512, 640, (200, 194, 176), [("text", 256, 586, 62, "THE NIGHT POST", Bk, "bold", 470), ("rect", 256, 545, 480, 5, Bk), ("text", 256, 500, 44, "STILL MISSING", Bk, "bold", 440), ("rect", 140, 380, 210, 170, (96, 94, 88))]
                   + [("rect", 376, 455 - i * 22, 210, 8, (110, 106, 96)) for i in range(8)] + [("rect", 140, 270 - i * 22, 210, 8, (110, 106, 96)) for i in range(12)] + [("rect", 376, 270 - i * 22, 210, 8, (110, 106, 96)) for i in range(12)]),
    }


def mats(a):
    def M(name, color=(128, 128, 128), var=0.12, *more, **kw):
        return P.mat(name, color, var * 0.42, *more, **kw)  # manchas de tono suaves
    return {
        "green": M("green", (44, 78, 58), 0.22, 0.75, 0.9, (112, 62, 34), 0.35, rust=0.85, floor=0.7),
        "lid": M("lid", (34, 38, 36), 0.2, 0.6, 0.35, (92, 96, 92), 0.4),
        "dark": M("dark", (46, 48, 50), 0.2, 0.7, 0.6, (110, 104, 96), 0.2, rust=0.35),
        "iron": M("iron", (58, 54, 50), 0.25, 0.8, 0.8, (126, 72, 40), 0.1, rust=0.95),
        "rust": M("rust", (112, 62, 34), 0.35, 0.8, 0.5, (150, 96, 58), 0.2, rust=0.6),
        "steel": M("steel", (128, 130, 128), 0.2, 0.75, 0.5, (178, 178, 172), 0.35, rust=0.35),
        "wire": M("wire", (146, 150, 152), 0.15, 0.6, 0.3, (190, 190, 186), 0.0, rust=0.55),
        "cream": M("cream", (176, 172, 154), 0.25, 0.85, 0.7, (112, 74, 44), 0.35, rust=0.5),
        "grey": M("grey", (118, 122, 118), 0.2, 0.75, 0.7, (120, 82, 52), 0.35, rust=0.4),
        "red": M("red", (156, 34, 28), 0.15, 0.6, 0.7, (120, 116, 108), 0.2),
        "blue": M("blue", (38, 74, 122), 0.15, 0.7, 0.4, (110, 126, 142), 0.2),
        "yellow": M("yellow", (166, 134, 40), 0.15, 0.7, 0.4, (190, 170, 110), 0.2),
        "bag": M("bag", (24, 25, 28), 0.3, 0.4, 0.5, (96, 98, 104), 0.0),
        "bagw": M("bagw", (150, 150, 146), 0.25, 0.7, 0.2, (196, 196, 192), 0.0),
        "rubber": M("rubber", (28, 28, 29), 0.25, 0.7, 0.6, (74, 72, 68), 0.0, floor=0.6),
        "wood": M("wood", (134, 108, 78), 0.35, 0.8, 0.4, (170, 146, 112), 0.55, floor=0.6),
        "woodd": M("woodd", (92, 76, 58), 0.4, 0.85, 0.4, (140, 120, 94), 0.6, floor=0.4),
        "card": M("card", (160, 122, 82), 0.25, 0.6, 0.3, (186, 156, 116), 0.1, floor=0.8),
        "tape": M("tape", (186, 164, 118), 0.1, 0.3),
        "bark": M("bark", (74, 62, 52), 0.5, 0.95, 0.5, (118, 104, 90), 0.3, floor=0.3),
        "conc": M("conc", (132, 128, 118), 0.4, 0.8, 0.5, (164, 160, 150), 0.15, floor=0.5),
        "hole": M("hole", (10, 10, 11), 0.0, 0.0),
        "glass": M("glass", (52, 78, 60), 0.1, 0.4, 0.4, (130, 156, 136)),
        "brown": M("brown", (72, 42, 22), 0.1, 0.4, 0.4, (150, 104, 66)),
        "leaf": M("leaf", (98, 66, 34), 0.5, 0.2),
        "grass": M("grass", (72, 88, 40), 0.5, 0.4),
        "dry": M("dry", (134, 118, 66), 0.4, 0.4),
        "brick": M("brick", (120, 66, 50), 0.35, 0.7, 0.5, (160, 120, 100), floor=0.3),
        "enamel": M("enamel", (36, 62, 56), 0.15, 0.6, 0.9, (150, 148, 138), 0.2, rust=0.3),
        "ice": M("ice", (176, 204, 222), 0.5, 0.35, 0.8, (236, 244, 250)),
        "white": M("white", (206, 202, 188), 0.15, 0.6),
        **{k: M("a_" + k, image=v, var=0.14, dirt=0.4, scratch=0.35) for k, v in a.items()},
    }


def bag(piece, m, x, y, z, r, seed, squash=0.86):
    """Bolsa amarrada: los pliegues corren hacia el nudo y el plastico se aplasta contra el piso."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1)
    q = random.Random(seed)
    k = q.randint(9, 13)
    for v in bm.verts:
        p = v.co.normalized()
        up = max(0, p.z)
        th = math.atan2(p.y, p.x)
        wob = noise.noise(Vector((p.x * 1.4, p.y * 1.4, p.z + seed)))
        fold = math.sin(th * k + wob * 5) * (0.02 + 0.12 * up ** 2) + noise.noise(p * 4.5 + Vector((seed, 0, 0))) * 0.09 + wob * 0.16
        rad = 1 + fold
        c = p * rad
        c.z = c.z * squash
        neck = max(0, (up - 0.80) / 0.20)
        c.x *= 1 - 0.80 * neck ** 0.8
        c.y *= 1 - 0.80 * neck ** 0.8
        c.z += 0.30 * neck
        c.z = max(c.z, -0.62 + 0.04 * noise.noise(p * 6))
        v.co = c * r
    o = P.from_bm(piece, bm, m)
    o.data.transform(Matrix.Translation(B((x, y + 0.62 * r, z))) @ Matrix.Rotation(q.uniform(0, 6), 4, "Z") @ Matrix.Rotation(q.uniform(-0.25, 0.25), 4, "X"))
    # orejas del nudo
    top = y + r * (0.62 + squash + 0.28)
    for s in (-1, 1):
        a = q.uniform(0, 6)
        Tu(piece, m, [(x, top - 0.12 * r, z), (x + s * math.cos(a) * 0.16 * r, top + 0.12 * r, z + math.sin(a) * 0.16 * r), (x + s * math.cos(a) * 0.36 * r, top + 0.10 * r, z + s * math.sin(a) * 0.3 * r)], (0.05 * r, 0.11 * r), 5, 3)
    return o


def tire(piece, m, hub, M, R0=1.08, W=0.66):
    """Llanta con dibujo: costado abombado y dos filas de tacos."""
    since = len(P.PARTS)
    n, prof = 30, [(0.60, -0.40), (0.66, -0.46), (0.82, -0.52), (0.95, -0.48), (1.0, -0.36), (1.0, 0.36), (0.95, 0.48), (0.82, 0.52), (0.66, 0.46), (0.60, 0.40)]
    verts, faces = [], []
    for i in range(n):
        a = 2 * math.pi * i / n
        for (r, w) in prof:
            verts.append(B((math.cos(a) * r * R0, w * W, math.sin(a) * r * R0)))
    k = len(prof)
    for i in range(n):
        for j in range(k):
            q = (i * k + j, i * k + (j + 1) % k, ((i + 1) % n) * k + (j + 1) % k, ((i + 1) % n) * k + j)
            faces.append(q)
    o = P.obj(piece, verts, faces, m)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    for i in range(26):
        for s in (-1, 1):
            a = 360 * (i + (0.5 if s > 0 else 0)) / 26
            start = len(P.PARTS)
            Bx(piece, m, (0, 0, 0), (0.09, 0.27 * W * 1.2, 0.17 * R0), 0.015, (s * 14, 0, 0))
            move(start, Matrix.Rotation(R(a), 4, "Y") @ Matrix.Translation((R0 * 1.0, s * 0.2 * W * 1.05, 0)))
    if hub:
        Cy(piece, hub, (0, 0.05, 0), 0.62 * R0, 0.10, "Y", 20, 0.02)
        Cy(piece, hub, (0, 0.13, 0), 0.24 * R0, 0.10, "Y", 14, 0.02)
        for i in range(5):
            a = i * 1.2566
            Cy(piece, hub, (math.cos(a) * 0.42 * R0, 0.12, math.sin(a) * 0.42 * R0), 0.05, 0.06, "Y", 6)
    move(since, M)


def g_bin(a):
    m = mats(a)
    G = "Dumpster"
    cx, cz = 23.0, 34.0
    keep = lambda v: 1.0
    # caja hueca: paneles abollados con costillas prensadas
    dent(cut(Bx(G, m["green"], (cx, 1.95, 32.6), (6, 3.0, 0.1), 0), 9), 0.10, 0.9, 1)
    dent(cut(Bx(G, m["green"], (cx, 2.1, 35.42), (6, 3.3, 0.1), 0), 6), 0.05, 0.9, 2)
    for s in (-1, 1):
        dent(cut(Bx(G, m["green"], (cx + s * 2.96, 2.02, cz), (0.1, 3.15, 2.8), 0), 7), 0.08, 1.1, 3 + s)
        Bx(G, m["green"], (cx + s * 3.05, 2.75, cz), (0.32, 0.62, 2.2), 0.04)          # bolsillo para el camion
        Bx(G, m["hole"], (cx + s * 3.06, 2.75, 32.89), (0.22, 0.44, 0.03), 0)
        Bx(G, m["green"], (cx + s * 3.03, 1.2, cz), (0.14, 0.2, 2.8), 0.03)
        for z in (32.95, 35.05):
            Bx(G, m["dark"], (cx + s * 2.5, 0.43, z), (0.34, 0.08, 0.34), 0.01)
            for q in (-0.13, 0.13):
                Bx(G, m["dark"], (cx + s * 2.5 + q, 0.28, z), (0.04, 0.32, 0.24), 0.01)
            Cy(G, m["rubber"], (cx + s * 2.5, 0.2, z), 0.2, 0.17, "X", 16, 0.03)
    Bx(G, m["green"], (cx, 0.5, cz), (6, 0.12, 2.9), 0.02)
    for i in range(6):
        Bx(G, m["green"], (cx - 2.5 + i, 1.95, 32.50), (0.2, 2.7, 0.14), 0.05, seg=2)
    Tu(G, m["dark"], [(cx - 3.05, 3.48, 32.55), (cx + 3.05, 3.48, 32.55)], 0.09, 8)
    for s in (-1, 1):
        Tu(G, m["dark"], [(cx + s * 3.0, 3.48, 32.55), (cx + s * 3.0, 3.62, 35.4)], 0.08, 8)
    Tu(G, m["steel"], [(cx - 3.0, 3.72, 35.52), (cx + 3.0, 3.72, 35.52)], 0.05, 8)
    for x in (-2.6, -0.3, 0.3, 2.6):
        Bx(G, m["dark"], (cx + x, 3.6, 35.5), (0.14, 0.36, 0.16), 0.02)
    Bx(G, m["dark"], (cx + 1.9, 0.9, 32.5), (0.42, 0.42, 0.06), 0.03)                    # tapon de desague
    Cy(G, m["steel"], (cx + 1.9, 0.9, 32.44), 0.12, 0.08, "Z", 10, 0.01)
    Dc(G, m["waste"], (cx - 1.0, 2.35, 32.415), 1.75, 0.6, "-Z")
    Dc(G, m["caution"], (cx + 1.5, 2.55, 32.415), 0.86, 0.43, "-Z")
    # tapa de plastico con nervaduras (gira sobre su orilla de atras: ChoreService)
    L = "Lid"
    for s in (-1, 1):
        dent(cut(Bx(L, m["lid"], (cx + s * 1.53, 3.66, cz), (3.0, 0.07, 3.0), 0.02), 5), 0.05, 0.8, 9 + s, lambda v: max(0, min(1, (35.4 - v.y) / 2)))
        for i in range(4):
            Bx(L, m["lid"], (cx + s * 1.53 - 1.05 + i * 0.7, 3.72, cz), (0.16, 0.08, 2.5), 0.03)
        Tu(L, m["lid"], [(cx + s * 1.53 - 0.4, 3.7, 32.56), (cx + s * 1.53 - 0.3, 3.76, 32.51), (cx + s * 1.53 + 0.3, 3.76, 32.51), (cx + s * 1.53 + 0.4, 3.7, 32.56)], 0.035, 6)
    # bolsas
    for i, (x, y, z, r, k) in enumerate(((19.15, 0, 34.9, 0.78, "bag"), (18.1, 0, 35.9, 0.7, "bag"), (18.95, 0.95, 35.65, 0.6, "bag"), (17.95, 0, 34.55, 0.46, "bagw"), (27.1, 0, 35.7, 0.74, "bag"), (27.0, 0.0, 34.55, 0.42, "bagw"))):
        bag("Bags", m[k], x, y, z, r, i + 3)
    # llantas
    for i in range(3):
        tire("Tires", m["rubber"], m["rust"] if i == 2 else None, at(-2.72 + i * 0.07, 0.36 + i * 0.68, 31.4 - i * 0.05, i * 37))
    tire("Tires", m["rubber"], None, at(-3.42, 1.06, 33.45, 6, 0, 78))
    # tarimas y cajas
    K = "Pallets"
    for lv in range(3):
        since = len(P.PARTS)
        for i in range(3):
            Bx(K, m["wood"], (0, 0.19, (i - 1) * 1.22), (3.0, 0.3, 0.16), 0.015)
        for i in range(7):
            if lv == 2 and i == 4:
                continue  # le falta una tabla
            Bx(K, m["wood"], (-1.36 + i * 0.453 + rnd.uniform(-0.02, 0.02), 0.385, rnd.uniform(-0.05, 0.05)), (0.34, 0.07, 2.62 + rnd.uniform(-0.08, 0.05)), 0.012, (rnd.uniform(-0.8, 0.8), rnd.uniform(-1.5, 1.5), 0))
        for x in (-1.3, 0, 1.3):
            Bx(K, m["wood"], (x, 0.03, 0), (0.36, 0.05, 2.6), 0.01)
        move(since, at(31.05, 0.02 + lv * 0.44, 32, lv * 8 - 7))

    def carton(x, y, z, s, ry, opened, seed):
        since = len(P.PARTS)
        w, h, d = s
        dent(cut(Bx(K, m["card"], (0, h / 2, 0), (w, h, d), 0.02), 5), 0.07, 1.6, seed, lambda v: 0.4 + v.z / max(h, 0.1) * 0.6)
        if opened:
            Bx(K, m["hole"], (0, h + 0.012, 0), (w * 0.86, 0.02, d * 0.86), 0)
            for (px, pz, rx, rz, fw, fd) in ((0, -d / 2, 38, 0, w, d * 0.45), (0, d / 2, -62, 0, w, d * 0.45), (-w / 2, 0, 0, 40, w * 0.45, d), (w / 2, 0, 0, -20, w * 0.45, d)):
                q = len(P.PARTS)
                Bx(K, m["card"], (math.copysign(fw / 2, px) if px else 0, 0, math.copysign(fd / 2, pz) if pz else 0), (fw * 0.96, 0.03, fd * 0.96), 0.005)
                move(q, Matrix.Translation((px, h, pz)) @ Matrix.Rotation(R(-rx), 4, "X") @ Matrix.Rotation(R(-rz), 4, "Z"))
        else:
            Bx(K, m["tape"], (0, h + 0.004, 0), (w * 1.0, 0.012, 0.16), 0)
            Dc(K, m["fragile"], (0, h * 0.55, -d / 2 - 0.03), w * 0.6, w * 0.3, "-Z")
            Dc(K, m["fragile"], (-w / 2 - 0.03, h * 0.55, 0), w * 0.6, w * 0.3, "-X")
        move(since, at(x, y, z, ry))
    carton(30.4, 1.36, 31.5, (1.5, 1.2, 1.3), 12, False, 21)
    carton(31.9, 1.36, 32.4, (1.2, 0.95, 1.2), -24, True, 22)
    carton(30.6, 2.56, 31.6, (1.05, 0.8, 0.95), 38, False, 23)
    return ["Dumpster", "Lid", "Bags", "Tires", "Pallets"]


def g_wall(a):
    m = mats(a)
    W = Z0 + 0.06
    # aire acondicionado con rejilla de aros, aspas y tuberia
    A = "AirConditioner"
    x, y = 9.5, 7.2
    Bx(A, m["cream"], (x, y, W + 0.8), (3.4, 2.2, 1.5), 0.06, seg=2)
    Bx(A, m["cream"], (x, y + 1.12, W + 0.82), (3.5, 0.08, 1.6), 0.02)
    f = W + 1.56
    Cy(A, m["hole"], (x - 0.6, y, f), 0.94, 0.03, "Z", 28)
    for i in range(4):
        since = len(P.PARTS)
        dent(cut(Bx(A, m["dark"], (0, 0.46, 0), (0.46, 0.8, 0.04), 0.01, (0, 24, 0)), 2), 0.02, 2, i)
        move(since, at(x - 0.6, y, f + 0.05, 0, 0, i * 90 + 20))
    Cy(A, m["dark"], (x - 0.6, y, f + 0.08), 0.17, 0.12, "Z", 14, 0.02)
    for r in (0.24, 0.42, 0.6, 0.78, 0.96):
        Tu(A, m["dark"], [(x - 0.6 + math.cos(t * math.pi / 12) * r, y + math.sin(t * math.pi / 12) * r, f + 0.15) for t in range(25)], 0.022, 4, 0, False)
    for i in range(8):
        t = i * math.pi / 4
        Tu(A, m["dark"], [(x - 0.6 + math.cos(t) * 0.1, y + math.sin(t) * 0.1, f + 0.16), (x - 0.6 + math.cos(t) * 0.99, y + math.sin(t) * 0.99, f + 0.13)], 0.022, 4)
    for i in range(11):
        Bx(A, m["cream"], (x + 1.08, y - 0.84 + i * 0.168, f + 0.02), (0.92, 0.05, 0.07), 0.01, (35, 0, 0))
    Bx(A, m["hole"], (x + 1.08, y, f - 0.005), (0.94, 1.8, 0.02), 0)
    for s in (-1.25, 1.25):
        Bx(A, m["iron"], (x + s, y - 1.16, W + 0.75), (0.12, 0.1, 1.5), 0.01)
        Tu(A, m["iron"], [(x + s, y - 1.16, W + 1.4), (x + s, y - 2.3, W + 0.05)], 0.05, 5)
        Bx(A, m["iron"], (x + s, y - 1.75, W + 0.04), (0.2, 1.3, 0.06), 0.01)
    Tu(A, m["white"], [(x + 1.6, y - 0.6, W + 0.9), (x + 2.0, y - 0.8, W + 0.6), (x + 1.95, y - 1.6, W + 0.14), (x + 1.95, y - 4, W + 0.12), (x + 1.95, y - 6.9, W + 0.12)], 0.09, 7, 5)
    Tu(A, m["dark"], [(x - 1.5, y - 1.08, W + 0.7), (x - 1.55, y - 1.7, W + 0.5), (x - 1.5, y - 2.4, W + 0.1)], 0.04, 5, 4)

    # medidor con caratula de vidrio, puerta, tubos y palanca aparte
    T = "Meter"
    mx = 20.6
    Bx(T, m["grey"], (mx, 4.4, W + 0.24), (1.8, 2.4, 0.48), 0.04, seg=2)
    Bx(T, m["grey"], (mx - 0.42, 4.08, W + 0.5), (0.8, 1.5, 0.06), 0.02)
    for yy in (3.55, 4.6):
        Cy(T, m["steel"], (mx - 0.85, yy, W + 0.53), 0.04, 0.22, "Y", 8)
    Cy(T, m["steel"], (mx - 0.1, 4.05, W + 0.56), 0.06, 0.06, "Z", 10, 0.01)
    Cy(T, m["steel"], (mx + 0.45, 4.95, W + 0.54), 0.44, 0.14, "Z", 24, 0.03)
    ring_ = [(math.cos(t * math.pi / 12), math.sin(t * math.pi / 12)) for t in range(24)]  # caratula redonda
    P.obj(T, [B((mx + 0.45 + c * 0.39, 4.95 + s_ * 0.39, W + 0.625)) for c, s_ in ring_], [tuple(range(24))], m["dial"],
          [[(0.5 + c * 0.49, 0.5 + s_ * 0.49) for c, s_ in ring_]], smooth=False)
    Tu(T, m["steel"], [(mx + 0.45 + math.cos(t * math.pi / 14) * 0.4, 4.95 + math.sin(t * math.pi / 14) * 0.4, W + 0.63) for t in range(29)], 0.035, 5, 0, False)
    Dc(T, m["volt"], (mx - 0.42, 4.36, W + 0.54), 0.42, 0.56, "+Z")
    for xx in (mx - 0.45, mx + 0.35):
        Tu(T, m["steel"], [(xx, 5.6, W + 0.2), (xx, 12.2, W + 0.2)], 0.11, 8)
        Tu(T, m["steel"], [(xx, 3.2, W + 0.2), (xx, 0.0, W + 0.2)], 0.11, 8)
        for yy in (5.7, 8.2, 3.1, 1.2):
            Cy(T, m["steel"], (xx, yy, W + 0.2), 0.15, 0.2, "Y", 8, 0.02)
    for yy in (1.7, 7.2, 10.4):
        Bx(T, m["iron"], (mx - 0.05, yy, W + 0.16), (1.3, 0.12, 0.34), 0.02)
    Bx(T, m["dark"], (21.72, 4.15, W + 0.28), (0.44, 0.5, 0.5), 0.04)
    Cy(T, m["steel"], (21.72, 4.15, W + 0.56), 0.13, 0.1, "Z", 12, 0.01)
    V = "Lever"
    Bx(V, m["steel"], (21.72, 4.45, W + 0.62), (0.1, 0.6, 0.06), 0.015)
    Cy(V, m["red"], (21.72, 4.86, W + 0.62), 0.09, 0.4, "Y", 12, 0.04)

    # canaleta y bajante
    D = "Downpipe"
    gy, gz = 11.75, W + 0.36
    prof = [(-0.28, 0.24), (-0.28, -0.12), (-0.16, -0.24), (0.12, -0.24), (0.28, -0.08), (0.28, 0.24), (0.22, 0.24), (0.22, -0.05), (0.1, -0.18), (-0.14, -0.18), (-0.22, -0.1), (-0.22, 0.24)]
    segs = 26
    v_, f_ = [], []
    for i in range(segs + 1):
        xx = X0 + 0.05 + i * (X1 - X0 - 0.1) / segs
        sag = 0.05 * math.sin(i * 1.3) - (0.16 if 16 <= i <= 18 else 0)
        for (pz, py) in prof:
            v_.append(B((xx, gy + py + sag, gz + pz)))
    k = len(prof)
    for i in range(segs):
        for j in range(k):
            f_.append((i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j))
    o = P.obj(D, v_, f_, m["steel"])
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free()
    for i in range(13):
        Bx(D, m["iron"], (X0 + 1.2 + i * 2.9, gy + 0.2, gz), (0.1, 0.06, 0.66), 0.01)
    px = -2.6
    Tu(D, m["steel"], [(px, gy - 0.2, gz), (px, gy - 0.7, gz), (px, gy - 1.2, W + 0.28), (px, 8, W + 0.28), (px, 4, W + 0.28), (px, 1.0, W + 0.28), (px, 0.45, W + 0.45), (px, 0.25, W + 0.95)], 0.22, 10, 4)
    for yy in (2.4, 5.2, 8.0, 10.0):
        Cy(D, m["steel"], (px, yy, W + 0.28), 0.26, 0.14, "Y", 12, 0.02)
        Bx(D, m["iron"], (px, yy + 0.3, W + 0.2), (0.74, 0.1, 0.42), 0.02)
    Bx(D, m["conc"], (px, 0.08, W + 1.1), (0.9, 0.16, 1.5), 0.04)

    # escalera de incendios con piso de rejilla
    E = "FireEscape"
    for i in range(19):
        Bx(E, m["iron"], (2.5, 8.72, W + 0.1 + i * 0.088), (6, 0.1, 0.03), 0)
    for xx in (-0.45, 1.0, 2.5, 4.0, 5.45):
        Bx(E, m["iron"], (xx, 8.66, W + 0.9), (0.1, 0.18, 1.72), 0.01)
    Bx(E, m["iron"], (2.5, 8.72, W + 1.76), (6.1, 0.24, 0.08), 0.01)
    for yy in (9.7, 10.7):
        Tu(E, m["iron"], [(-0.5, yy, W + 0.05), (-0.5, yy, W + 1.76), (5.5, yy, W + 1.76), (5.5, yy, W + 0.05)], 0.05, 6)
    for i in range(16):
        Bx(E, m["iron"], (-0.5 + i * 0.4, 9.72, W + 1.76), (0.05, 1.95, 0.05), 0)
    for s in (3.9, 5.1):
        Tu(E, m["rust"], [(s, 10.4, W + 1.9), (s, 5.6, W + 1.9)], 0.06, 6)
    for i in range(6):
        Tu(E, m["rust"], [(3.9, 5.85 + i * 0.62, W + 1.9), (5.1, 5.85 + i * 0.62, W + 1.9)], 0.04, 5)
    for xx in (-0.3, 5.3):
        Tu(E, m["iron"], [(xx, 8.6, W + 1.6), (xx, 6.9, W + 0.05)], 0.07, 6)
        Bx(E, m["iron"], (xx, 7.6, W + 0.03), (0.3, 1.8, 0.06), 0.02)

    # remate de concreto de los dos muros y umbral de la puerta
    C = "Copings"
    for xx in (X0 - 0.45, X1 + 0.45):
        for i in range(8):
            dent(cut(Bx(C, m["conc"], (xx + rnd.uniform(-0.03, 0.03), 10.16 + rnd.uniform(-0.02, 0.02), 22.5 + i * 2.0), (1.35, 0.32, 1.96), 0.05, (0, rnd.uniform(-1.2, 1.2), rnd.uniform(-1, 1))), 2), 0.05, 1.5, i)
    dent(cut(Bx(C, m["conc"], (14.5, 0.0, 22.15), (5.6, 0.32, 1.35), 0.05), 5), 0.05, 1.4, 4)

    # brazo de la lampara (fijo) y pantalla esmaltada (se mece)
    Tu("LampArm", m["iron"], [(14.5, 10.4, W), (14.5, 11.3, W + 0.35), (14.5, 11.65, W + 1.0), (14.5, 11.5, W + 1.62), (14.5, 11.28, W + 1.7)], 0.07, 8, 5)
    Cy("LampArm", m["iron"], (14.5, 10.4, W + 0.04), 0.26, 0.1, "Z", 14, 0.03)
    Tu("LampArm", m["iron"], [(14.5, 10.9, W + 0.05), (14.5, 11.55, W + 0.8)], 0.035, 5)
    prof = [(0.0, 0.62), (0.09, 0.62), (0.11, 0.36), (0.2, 0.30), (0.3, 0.12), (0.62, -0.10), (0.70, -0.20), (0.67, -0.20), (0.58, -0.12), (0.27, 0.06), (0.16, 0.2), (0.0, 0.22)]
    v_, f_, n = [], [], 22
    for i in range(n):
        t = 2 * math.pi * i / n
        for (r, yy) in prof:
            v_.append(B((14.5 + math.cos(t) * r, 10.62 + yy, W + 1.7 + math.sin(t) * r)))
    k = len(prof)
    for i in range(n):
        for j in range(k - 1):
            f_.append((i * k + j, i * k + j + 1, ((i + 1) % n) * k + j + 1, ((i + 1) % n) * k + j))
    o = P.obj("LampShade", v_, f_, m["enamel"])
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free()

    # poste viejo del fondo
    S = "LampPost"
    dent(cut(Cy(S, m["woodd"], (16, 4.3, 36.45), 0.2, 8.6, "Y", 10, 0, 0.16), 6), 0.05, 1.0, 2)
    Tu(S, m["iron"], [(16, 8.2, 36.4), (16, 8.75, 36.1), (16, 8.72, 35.6)], 0.05, 6, 5)
    Cy(S, m["enamel"], (16, 8.62, 35.55), 0.42, 0.36, "Y", 16, 0, 0.1)
    # base del letrero: placa, soportes, transformador y cable
    N = "NeonFrame"
    for yy in (7.55, 9.95):
        Tu(N, m["iron"], [(22.5, yy, W + 0.12), (30.5, yy, W + 0.12)], 0.05, 6)
    for xx in (22.7, 25.2, 27.8, 30.3):
        Bx(N, m["iron"], (xx, 8.75, W + 0.08), (0.12, 2.9, 0.08), 0.01)
    Bx(N, m["dark"], (31.6, 8.9, W + 0.22), (0.8, 1.1, 0.42), 0.04)
    Tu(N, m["hole"], [(31.2, 8.7, W + 0.3), (30.7, 8.2, W + 0.3), (30.4, 8.5, W + 0.2)], 0.04, 5, 4)
    Tu(N, m["hole"], [(31.9, 9.4, W + 0.2), (32.0, 10.6, W + 0.14), (32.0, 12.4, W + 0.12)], 0.05, 5, 3)
    return ["AirConditioner", "Meter", "Lever", "Downpipe", "FireEscape", "Copings", "LampArm", "LampShade", "LampPost", "NeonFrame"]


def tree(piece, m, x, z, height, seed):
    """Arbol seco: tronco torcido con raices y ramas que se van partiendo."""
    q = random.Random(seed)

    def grow(p, d, length, r, depth):
        n = 5 if depth < 2 else 3
        pts, rad = [Vector(p)], [r]
        for i in range(n):
            d = (d + Vector((q.uniform(-1, 1), q.uniform(-0.3, 0.5), q.uniform(-1, 1))) * (0.09 if depth == 0 else 0.20 + depth * 0.09)).normalized()
            pts.append(pts[-1] + d * length / n)
            rad.append(r * (1 - (0.86 if depth == 0 else 0.62) * (i + 1) / n))
        o = P.tube(piece, m, [B(v) for v in pts], rad, (10, 6, 5, 3)[depth], True)
        if depth < 3:
            for i in range((5, 3, 2)[depth]):
                k = q.uniform(0.42, 0.98) if depth == 0 else q.uniform(0.3, 1)
                j = min(n - 1, int(k * n))
                b = pts[j].lerp(pts[j + 1], k * n - j)
                a = q.uniform(0, 6.283)
                nd = (d * 0.35 + Vector((math.cos(a), q.uniform(0.1, 0.9), math.sin(a)))).normalized()
                grow(b, nd, length * q.uniform(0.34, 0.5) if depth == 0 else length * q.uniform(0.5, 0.75), rad[j] * 0.55, depth + 1)
        return o
    o = grow((x, -0.1, z), Vector((0.06, 1, 0.02)), height, 0.46, 0)
    dent(P.PARTS[-1][1], 0.0, 1)
    for i in range(6):
        a = i * 1.05 + 0.3
        Tu(piece, m, [(x + math.cos(a) * 0.15, 0.75, z + math.sin(a) * 0.15), (x + math.cos(a) * 0.5, 0.18, z + math.sin(a) * 0.5), (x + math.cos(a) * 1.05, -0.06, z + math.sin(a) * 1.0)], (0.24, 0.05), 6, 3)


def g_junk(a):
    m = mats(a)
    # tanque de gas
    G = "GasTank"
    x, z = -2.85, 23.6
    prof = [(0, 0.24), (0.5, 0.26), (0.68, 0.42), (0.74, 0.7), (0.74, 2.9), (0.68, 3.2), (0.5, 3.44), (0.2, 3.56), (0, 3.58)]
    v_, f_, n = [], [], 24
    for i in range(n):
        t = 2 * math.pi * i / n
        for (r, yy) in prof:
            v_.append(B((x + math.cos(t) * r, yy, z + math.sin(t) * r)))
    k = len(prof)
    for i in range(n):
        for j in range(k - 1):
            f_.append((i * k + j, i * k + j + 1, ((i + 1) % n) * k + j + 1, ((i + 1) % n) * k + j))
    o = P.obj(G, v_, f_, m["cream"])
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free()
    Cy(G, m["iron"], (x, 0.14, z), 0.62, 0.28, "Y", 20, 0.02)
    Cy(G, m["cream"], (x, 1.8, z), 0.755, 0.07, "Y", 24, 0.02)
    for i in range(3):  # aro protector de la valvula
        t0 = i * 2.094
        Tu(G, m["cream"], [(x + math.cos(t0 + s * 0.28) * 0.36, 3.95, z + math.sin(t0 + s * 0.28) * 0.36) for s in range(6)], 0.07, 6)
        Bx(G, m["cream"], (x + math.cos(t0 + 0.7) * 0.36, 3.7, z + math.sin(t0 + 0.7) * 0.36), (0.1, 0.5, 0.1), 0.02)
    Cy(G, m["yellow"], (x, 3.72, z), 0.1, 0.36, "Y", 10, 0.02)
    Cy(G, m["red"], (x, 3.95, z), 0.17, 0.07, "Y", 10, 0.02)
    Tu(G, m["hole"], [(x + 0.1, 3.75, z), (x + 0.7, 3.8, z - 0.5), (x + 0.75, 2.6, z - 1.2), (x + 0.5, 1.4, z - 1.75), (x + 0.5, 1.2, z - 2.0)], 0.05, 6, 6)
    v2 = [(x + math.cos(t) * 0.752, z + math.sin(t) * 0.752) for t in [R(12 + i * 10) for i in range(7)]]
    for i in range(6):  # etiqueta que sigue la curva
        q = [B((v2[i][0], 2.0, v2[i][1])), B((v2[i][0], 2.8, v2[i][1])), B((v2[i + 1][0], 2.8, v2[i + 1][1])), B((v2[i + 1][0], 2.0, v2[i + 1][1]))]
        P.obj(G, q, [(0, 1, 2, 3)], m["gas"], [[(1 - i / 6, 0), (1 - i / 6, 1), (1 - (i + 1) / 6, 1), (1 - (i + 1) / 6, 0)]], smooth=False)
    Tu(G, m["steel"], [(X0 + 0.05, 2.35, z - 0.7), (x, 2.3, z - 0.8), (x + 0.8, 2.25, z), (x, 2.3, z + 0.8), (X0 + 0.05, 2.35, z + 0.7)], 0.04, 5, 5)

    # cajas de refresco con botellas
    S = "SodaCrates"
    for i, (cx, cy, cz, c, ry) in enumerate(((-2.8, 0, 27.0, "red", -7), (-2.72, 0.94, 27.08, "blue", 6), (-2.65, 0, 28.7, "yellow", 14))):
        since = len(P.PARTS)
        for s in (-1, 1):
            for yy in (0.1, 0.46, 0.82):
                Bx(S, m[c], (0, yy, s * 0.66), (1.6, 0.16, 0.07), 0.015)
                Bx(S, m[c], (s * 0.78, yy, 0), (0.07, 0.16, 1.38), 0.015)
            for sx in (-1, 1):
                Bx(S, m[c], (sx * 0.76, 0.46, s * 0.64), (0.12, 0.9, 0.12), 0.02)
        Bx(S, m[c], (0, 0.04, 0), (1.54, 0.06, 1.34), 0)
        Dc(S, m["zing"], (0, 0.46, -0.705), 0.9, 0.28, "-Z")
        Dc(S, m["zing"], (0.822, 0.46, 0), 0.9, 0.28, "+X")
        for bx_ in range(4):
            for bz_ in range(3):
                if rnd.random() < 0.3:
                    continue
                px, pz = -0.54 + bx_ * 0.36, -0.4 + bz_ * 0.4
                mt = m["glass"] if (bx_ + bz_) % 3 else m["brown"]
                Cy(S, mt, (px, 0.42, pz), 0.14, 0.66, "Y", 9, 0.02)
                Cy(S, mt, (px, 0.88, pz), 0.13, 0.28, "Y", 9, 0, 0.055)
                Cy(S, mt, (px, 1.08, pz), 0.055, 0.14, "Y", 8)
        move(since, at(cx, cy, cz, ry))

    # carrito volcado
    C = "ShoppingCart"
    since = len(P.PARTS)
    W_ = m["wire"]

    def ring(yy, gx, gz, off, r):
        Tu(C, W_, [(-gx + off, yy, -gz), (gx + off, yy, -gz * 0.86), (gx + off, yy, gz * 0.86), (-gx + off, yy, gz), (-gx + off, yy, -gz)], r, 5)
    ring(0.95, 1.45, 0.86, 0.0, 0.045)
    ring(-0.35, 1.05, 0.62, 0.12, 0.04)
    ring(0.52, 1.32, 0.78, 0.04, 0.022)
    ring(0.1, 1.18, 0.7, 0.08, 0.022)
    lo = lambda t, s: (0.12 - 1.05 + 2.1 * t, -0.35, s * (0.62 - 0.087 * t))
    hi = lambda t, s: (-1.45 + 2.9 * t, 0.95, s * (0.86 - 0.12 * t))
    for i in range(13):
        for s in (-1, 1):
            Tu(C, W_, [lo(i / 12, s), hi(i / 12, s)], 0.018, 4)
        Tu(C, W_, [lo(i / 12, -1), lo(i / 12, 1)], 0.018, 4)
    for i in range(7):
        t = -1 + i / 3
        Tu(C, W_, [(1.17, -0.35, t * 0.53), (1.45, 0.95, t * 0.74)], 0.018, 4)
        Tu(C, W_, [(-0.93, -0.35, t * 0.62), (-1.45, 0.95, t * 0.86)], 0.018, 4)
        Tu(C, W_, [(-0.93, -0.35, t * 0.6), (1.17, -0.35, t * 0.53)], 0.018, 4)
    Tu(C, m["steel"], [(1.3, -1.0, 0.5), (-1.0, -0.9, 0.62), (-1.25, -0.35, 0.72), (-1.62, 1.05, 0.8)], 0.05, 6, 3)
    Tu(C, m["steel"], [(1.3, -1.0, -0.5), (-1.0, -0.9, -0.62), (-1.25, -0.35, -0.72), (-1.62, 1.05, -0.8)], 0.05, 6, 3)
    Tu(C, m["red"], [(-1.62, 1.05, -0.84), (-1.62, 1.05, 0.84)], 0.09, 8)
    for px, pz in ((1.25, 0.5), (1.25, -0.5), (-0.95, 0.62), (-0.95, -0.62)):
        Bx(C, m["steel"], (px, -1.05, pz), (0.12, 0.24, 0.12), 0.01)
        Cy(C, m["rubber"], (px, -1.2, pz), 0.17, 0.1, "Z", 14, 0.02)
    move(since, at(3.6, 0.86, 32.6, 32, 0, 0) @ Matrix.Rotation(R(86), 4, "X"))

    tree("Tree", m["bark"], 7.5, 35.6, 9.5, 5)

    # porton de lamina con cadena, y sus postes
    # La hoja va aparte y cerrada: en el juego gira sobre su bisagra (29.1, Z1) y se queda entreabierta
    since = len(P.PARTS)
    v_, f_, n = [], [], 60
    for i in range(n + 1):
        px = i / n * 2.6
        for yy in (0.25, 3, 6, 8.5):
            v_.append(B((px, yy + 0.05 * math.sin(px * 3), math.sin(px * 20) * 0.045 + noise.noise(Vector((px, yy * 0.6, 0))) * 0.12)))
    for i in range(n):
        for j in range(3):
            q = (i * 4 + j, i * 4 + j + 1, (i + 1) * 4 + j + 1, (i + 1) * 4 + j)
            f_ += [q, tuple(reversed(q))]
    P.obj("GateLeaf", v_, f_, m["iron"], smooth=False)
    for yy in (0.6, 4.3, 8.1):
        Bx("GateLeaf", m["dark"], (1.3, yy, -0.1), (2.6, 0.18, 0.1), 0.01)
    Tu("GateLeaf", m["dark"], [(0.1, 0.65, -0.12), (2.5, 4.25, -0.12)], 0.06, 4)
    Tu("GateLeaf", m["dark"], [(0.1, 4.35, -0.12), (2.5, 8.05, -0.12)], 0.06, 4)
    Tu("GateLeaf", m["steel"], [(2.45, 4.5, -0.15), (2.66, 4.3, -0.25), (2.58, 3.8, -0.2), (2.62, 3.3, -0.24)], 0.05, 5, 4)
    Bx("GateLeaf", m["yellow"], (2.62, 3.12, -0.24), (0.26, 0.28, 0.12), 0.03)
    move(since, at(29.1, 0, Z1))
    K = "Gate"
    for px in (29.0, 32.8):
        Bx(K, m["dark"], (px, 4.7, Z1), (0.34, 9.4, 0.34), 0.03)
        Bx(K, m["conc"], (px, 0.1, Z1), (0.8, 0.3, 0.8), 0.06)
    Bx(K, m["dark"], (30.9, 9.3, Z1), (4.2, 0.28, 0.28), 0.02)
    for i in range(3):
        Tu(K, m["wire"], [(28.8 + j * 0.42, 9.6 + i * 0.22 + 0.05 * math.sin(j * 2 + i), Z1 + 0.05 * math.cos(j * 2.3)) for j in range(11)], 0.02, 4)

    # rejas de piso
    D = "Drain"
    for (cx, cz, s) in ((12, 31.5, 0.88), (16.5, 34.5, 0.72)):
        for q in (-1, 1):
            Bx(D, m["iron"], (cx + q * s, 0.0, cz), (0.14, 0.12, 2 * s + 0.14), 0.02)
            Bx(D, m["iron"], (cx, 0.0, cz + q * s), (2 * s + 0.14, 0.12, 0.14), 0.02)
        for i in range(7):
            Bx(D, m["iron"], (cx - s + (i + 1) * 2 * s / 8, 0.0, cz), (0.09, 0.1, 2 * s), 0.015)
        Bx(D, m["iron"], (cx, 0.01, cz), (2 * s, 0.1, 0.1), 0.015)
        if s < 0.8:
            Bx(D, m["hole"], (cx, -0.03, cz), (2 * s, 0.02, 2 * s), 0)

    # maleza, hojas sueltas, latas, botellas, ladrillos caidos y periodico
    Q = "Debris"

    def blade(px, pz, h, lean, ang, wid, mt):
        pts = [(0, 0), (0.35, 0.45), (0.8, 0.85), (1.3, 1.0)]
        vs, u = [], Vector((math.cos(ang), 0, math.sin(ang)))
        s = Vector((-u.z, 0, u.x))
        for i, (o_, yy) in enumerate(pts):
            c = Vector((px, 0, pz)) + u * o_ * lean + Vector((0, yy * h, 0))
            w = wid * (1 - i / 3.2)
            vs += [B(c - s * w), B(c + s * w)]
        fs = []
        for i in range(3):
            q = (i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2)
            fs += [q, tuple(reversed(q))]
        P.obj(Q, vs, fs, mt, smooth=False)
    spots = [(-3.7, 25.2), (-3.75, 29.9), (-3.6, 35.4), (-2.2, 36.7), (3, 36.7), (5.6, 36.6), (10.4, 36.7), (13.6, 36.7), (17.6, 36.6), (20.8, 36.7), (24.6, 36.7), (28.2, 36.6), (32.7, 29.6), (32.6, 34.8), (32.6, 22.4), (24.8, 21.9), (28.4, 21.9), (6.6, 21.95), (1.8, 21.95), (8.4, 35.0), (6.8, 36.2)]
    for (px, pz) in spots:
        for i in range(rnd.randint(5, 9)):
            blade(px + rnd.uniform(-0.25, 0.25), pz + rnd.uniform(-0.15, 0.15), rnd.uniform(0.35, 1.15), rnd.uniform(0.1, 0.5), rnd.uniform(0, 6.28), rnd.uniform(0.02, 0.045), m["grass"] if rnd.random() < 0.6 else m["dry"])
    for i in range(150):  # hojas que se levantan del piso
        edge = rnd.random()
        px, pz = (rnd.choice((-3.6, 32.6)) + rnd.gauss(0, 0.35), rnd.uniform(22, 36.6)) if edge < 0.45 else (rnd.uniform(-3.5, 32.5), 36.4 + rnd.gauss(0, 0.35)) if edge < 0.85 else (rnd.uniform(-3, 32), rnd.uniform(23, 36))
        px, pz = min(32.8, max(-3.85, px)), min(36.85, max(21.9, pz))
        L, ang, t1 = rnd.uniform(0.13, 0.24), rnd.uniform(0, 6.28), rnd.uniform(0.02, 0.14)
        u, s = Vector((math.cos(ang), 0, math.sin(ang))), Vector((-math.sin(ang), 0, math.cos(ang)))
        c = Vector((px, 0.05 + rnd.uniform(0, 0.07), pz))
        vs = [B(c - u * L), B(c + s * L * 0.5 + Vector((0, t1, 0))), B(c + u * L + Vector((0, t1 * 0.6, 0))), B(c - s * L * 0.5 + Vector((0, t1 * 0.8, 0)))]
        P.obj(Q, vs, [(0, 1, 2), (0, 2, 3), (2, 1, 0), (3, 2, 0)], m["leaf"], smooth=False)
    for i, (px, pz, c) in enumerate(((17.0, 33.2, "red"), (20.4, 31.9, "blue"), (5.3, 23.4, "steel"), (27.6, 32.4, "red"), (-1.6, 30.0, "yellow"), (18.4, 22.6, "steel"), (25.2, 23.0, "blue"))):
        since = len(P.PARTS)
        dent(cut(Cy(Q, m[c], (0, 0, 0), 0.15, 0.5, "X", 12, 0.02), 1), 0.10, 5, i)
        move(since, at(px, 0.15, pz, i * 53))
    for i, (px, pz) in enumerate(((26.9, 33.3), (-1.4, 27.6), (9.8, 36.2))):
        since = len(P.PARTS)
        mt = m["glass"] if i % 2 else m["brown"]
        Cy(Q, mt, (0, 0, 0), 0.15, 0.7, "X", 12, 0.03)
        Cy(Q, mt, (0.48, 0, 0), 0.15, 0.28, "X", 12, 0, 0.06)
        Cy(Q, mt, (0.68, 0, 0), 0.06, 0.18, "X", 8)
        move(since, at(px, 0.15, pz, i * 77 + 20))
    for i in range(9):  # ladrillos que se cayeron de los huecos del muro
        side = i < 5
        px, pz = (X0 + rnd.uniform(0.5, 1.5), rnd.uniform(24.9, 26.0)) if side else (X1 - rnd.uniform(0.5, 1.6), rnd.uniform(35.2, 36.2))
        since = len(P.PARTS)
        dent(cut(Bx(Q, m["brick"], (0, 0, 0), (0.86 * rnd.choice((1, 1, 0.55)), 0.3, 0.42), 0.03), 2), 0.05, 3, i)
        move(since, at(px, 0.16 + (0.28 if i in (2, 7) else 0), pz, rnd.uniform(0, 180), rnd.uniform(-9, 9), rnd.uniform(-9, 9)))
    for i, (px, pz, ry) in enumerate(((11.0, 23.6, 24), (22.2, 30.2, -38))):  # periodico mojado pegado al piso
        nn = 8
        vs, fs, uv = [], [], []
        for j in range(nn + 1):
            for k in range(nn + 1):
                a_, b_ = j / nn - 0.5, k / nn - 0.5
                vs.append(Vector((a_ * 1.1, 0.05 + 0.05 * abs(noise.noise(Vector((a_ * 4, b_ * 4, i)))) + (0.16 * max(0, a_ + b_ - 0.55)), b_ * 1.4)))
        M_ = at(px, 0, pz, ry)
        for j in range(nn):
            for k in range(nn):
                q = [j * (nn + 1) + k, j * (nn + 1) + k + 1, (j + 1) * (nn + 1) + k + 1, (j + 1) * (nn + 1) + k]
                fs.append(q)
                uv.append([((t // (nn + 1)) / nn, 1 - (t % (nn + 1)) / nn) for t in q])
        P.obj(Q, [B(M_ @ v) for v in vs], fs, m["paper"], uv)
    return ["GasTank", "SodaCrates", "ShoppingCart", "Tree", "Gate", "GateLeaf", "Drain", "Debris"]


def g_kit(a):
    """Lo que se carga en las manos (ChoreService): bolsa de basura, caja del pedido y bolsa de hielo. Centradas en el origen."""
    m = mats(a)
    bag("TrashBag", m["bag"], 0, -0.62, 0, 0.72, 31)
    dent(cut(Bx("Parcel", m["card"], (6, 0, 0), (1.6, 1.15, 1.3), 0.03), 5), 0.05, 1.6, 41)
    Bx("Parcel", m["tape"], (6, 0.585, 0), (1.62, 0.014, 0.2), 0)
    for s in (-1, 1):
        Bx("Parcel", m["tape"], (6 + s * 0.812, 0.42, 0), (0.014, 0.34, 0.2), 0)
    Dc("Parcel", m["fragile"], (6, 0.02, -0.69), 0.95, 0.475, "-Z")
    Dc("Parcel", m["fragile"], (6, 0.02, 0.69), 0.95, 0.475, "+Z")
    # bolsa de hielo: cojin con bultos de cubitos, cuello amarrado y etiqueta
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1)
    for v in bm.verts:
        p = v.co.normalized()
        q = Vector([math.copysign(abs(c) ** 0.55, c) for c in p])
        cube = noise.cell(p * 3.4 + Vector((9, 9, 9))) * 0.07
        neck = max(0, (p.z - 0.86) / 0.14)
        v.co = Vector((q.x * (0.44 + cube) * (1 - 0.72 * neck), q.y * (0.30 + cube) * (1 - 0.62 * neck), q.z * 0.52 + 0.24 * neck))
    o = P.from_bm("IceBag", bm, m["ice"])
    o.data.transform(Matrix.Translation(B((12, 0, 0))))
    Tu("IceBag", m["blue"], [(12 + math.cos(t * 0.5236) * 0.15, 0.62, math.sin(t * 0.5236) * 0.13) for t in range(13)], 0.03, 5, 0, False)
    for s, f in ((-1, "-Z"), (1, "+Z")):
        Dc("IceBag", m["iced"], (12, 0.02, s * 0.375), 0.62, 0.5, f)
    return ["TrashBag", "Parcel", "IceBag"]


GLYPH = {  # trazos de cada letra en una caja de 1 x 1 (x derecha, y arriba)
    "A": [[(0.0, 0), (0.42, 1.0), (0.58, 1.0), (1.0, 0)], [(0.2, 0.36), (0.8, 0.36)]],
    "L": [[(0.12, 1), (0.12, 0.0), (0.9, 0.0)]],
    "I": [[(0.5, 1), (0.5, 0)]],
    "C": [[(0.95, 0.80), (0.8, 0.96), (0.5, 1.0), (0.18, 0.86), (0.05, 0.5), (0.18, 0.14), (0.5, 0.0), (0.8, 0.04), (0.95, 0.20)]],
    "E": [[(0.92, 1), (0.1, 1), (0.1, 0), (0.92, 0)], [(0.1, 0.52), (0.75, 0.52)]],
    "'": [[(0.5, 1.0), (0.42, 0.72)]],
    "S": [[(0.92, 0.84), (0.74, 0.98), (0.4, 1.0), (0.12, 0.86), (0.14, 0.62), (0.5, 0.5), (0.86, 0.38), (0.9, 0.14), (0.62, 0.0), (0.28, 0.02), (0.06, 0.18)]],
    "2": [[(0.08, 0.76), (0.22, 0.96), (0.6, 1.0), (0.88, 0.8), (0.76, 0.5), (0.06, 0.0), (0.94, 0.0)]],
    "4": [[(0.7, 0), (0.7, 1.0), (0.04, 0.32), (0.98, 0.32)]],
    "/": [[(0.1, -0.05), (0.9, 1.05)]],
    "7": [[(0.06, 1), (0.94, 1), (0.36, 0)]],
}


def neon():
    """Tubos del letrero, cada letra por separado (sin textura: en el juego son material Neon)."""
    m = P.mat("tube", (255, 90, 120), 0, 0)
    zf = Z0 + 0.42

    def letter(piece, ch, x, y, w, h, r):
        for stroke in GLYPH[ch]:
            curved = ch in "CS2" or ch == "'"
            Tu(piece, m, [(x + a * w, y + b * h, zf) for a, b in stroke], r, 8, 5 if curved else 0)
            for a, b in (stroke[0], stroke[-1]):  # patitas que entran a la pared
                Tu(piece, m, [(x + a * w, y + b * h, zf), (x + a * w, y + b * h, Z0 + 0.12)], r * 0.8, 6)
    y, h, x = 8.15, 1.65, 22.7
    for ch, w, gap in (("A", 1.25, 0.24), ("L", 0.85, 0.16), ("I", 0.4, 0.2), ("C", 1.15, 0.24), ("E", 0.95, 0.06), ("S", 1.05, 0)):
        if ch == "S":
            letter("NeonS", "'", x, y, 0.3, h, 0.075)
            x += 0.4
        letter("Neon" + ch, ch, x, y, w, h, 0.075)
        x += w + gap
    x = 24.6
    for ch, w in (("2", 0.55), ("4", 0.58), ("/", 0.42), ("7", 0.55)):
        letter("Neon24", ch, x, 6.55, w, 0.95, 0.055)
        x += w + 0.2
    Tu("Neon24", m, [(23.0, 7.0, zf), (24.2, 7.0, zf)], 0.05, 8)
    Tu("Neon24", m, [(27.5, 7.0, zf), (30.2, 7.0, zf)], 0.05, 8)
    return ["NeonA", "NeonL", "NeonI", "NeonC", "NeonE", "NeonS", "Neon24"]


GROUPS = {"ground": "YardGround", "walls": "YardWalls", "bin": "YardBin", "wall": "YardWall", "junk": "YardJunk", "neon": "YardNeon", "kit": "YardKit"}


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    kind, preview = args[0], "preview" in args
    name = GROUPS[kind]
    baked = kind in ("bin", "wall", "junk", "kit")
    a = arts() if baked else None
    P.reset()
    if kind == "ground":
        ground()
        P.ORDER = ["Ground1", "Ground2", "Ground3"]
    elif kind == "walls":
        walls()
        P.ORDER = ["WallWest", "WallEast", "WallBack1", "WallBack2", "Fence"]
    elif kind == "neon":
        P.ORDER = neon()
    else:
        P.ORDER = {"bin": g_bin, "wall": g_wall, "junk": g_junk, "kit": g_kit}[kind](a)
        P.fix_label_uv()
    pieces = P.join_pieces()
    objs = list(pieces.values())
    bad = [n for n, o in pieces.items() if P.tris(o) > 19900]
    for n, o in pieces.items():
        print("TRIS", n, P.tris(o), [round(v, 2) for v in P.rblx(*P.bounds([o]))["Size"]])
    if bad:
        raise SystemExit("MAL: pasa de 20 mil triangulos: " + ", ".join(bad))
    views = [("34", 200, 24)]
    if preview:
        for n, o in pieces.items():
            for x in objs:
                x.hide_render = x is not o
            yaw = 25 if o.name in ("Dumpster", "Lid", "Bags", "Pallets", "Gate", "GateLeaf") else 205
            P.shoot([o], n, [("ver", yaw, 20)])
            for x in [x for x in bpy.data.objects if x.type in ("LIGHT", "CAMERA")]:
                bpy.data.objects.remove(x)
        print("LISTO")
        return
    if baked:
        res = 1024 if kind == "kit" else 2048
        P.unwrap(objs, res)
        img = P.bake(objs, name, res)
        P.final_material(objs, name, img)
    info = {"Pieces": {n: dict(Triangles=P.tris(o), **P.rblx(*P.bounds([o]))) for n, o in pieces.items()}}
    with open(os.path.join(P.DEST, name + ".json"), "w", newline="\n") as f:
        json.dump(info, f, indent=1)
    turn = Matrix.Rotation(R(180), 4, "Z")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.data.transform(turn)
        if "art" in o.data.uv_layers and baked:
            o.data.uv_layers.remove(o.data.uv_layers["art"])
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(P.DEST, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_image_format="JPEG", export_image_quality=90)
    print("LISTO", name, round(os.path.getsize(os.path.join(P.DEST, name + ".glb")) / 1e6, 1), "MB")


main()
