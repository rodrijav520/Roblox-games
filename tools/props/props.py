# Muebles de la tienda modelados por codigo. Uno por corrida:
#   blender -b -P tools/props/props.py -- Phone|ATM|IceFreezer|FuseBox|DrinksFridge|Broom|TrashCan [preview]
# preview: solo renders de la forma (sin hornear ni exportar).
# Sin preview: hornea el color en una lamina, exporta docs/modelos/props/<Nombre>.glb/.png/.json
# y saca renders del GLB ya exportado en tools/props/out/.
# Unidades = studs. Frente hacia -y, z arriba. Origen: centro de la base, o centro de la cara
# trasera de la placa en los de pared (Phone, FuseBox).
# El GLB sale con las coordenadas de Roblox: (x, y, z) = (-x, z, y) de Blender.
import bpy, bmesh, math, os, sys, json, random
from mathutils import Vector, Matrix, noise

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(HERE, "out")
DEST = os.path.join(ROOT, "docs", "modelos", "props")
os.makedirs(OUT, exist_ok=True)
os.makedirs(DEST, exist_ok=True)
R = math.radians
FONTS = {"bold": "C:/Windows/Fonts/arialbd.ttf", "tall": "C:/Windows/Fonts/impact.ttf",
         "mono": "C:/Windows/Fonts/consolab.ttf"}


def lin(c):
    def f(x):
        x /= 255.0
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    return (f(c[0]), f(c[1]), f(c[2]), 1.0)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.view_settings.view_transform = "Standard"
    return s


def link(o):
    bpy.context.scene.collection.objects.link(o)
    return o


# ---------------------------------------------------------------- laminas de arte (rotulos y teclas)
def emission(name, color):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    e = nt.nodes.new("ShaderNodeEmission")
    e.inputs["Color"].default_value = lin(color)
    o = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(e.outputs[0], o.inputs["Surface"])
    return m


def art(name, w, h, bg, items):
    """Dibuja una lamina plana (pixeles, origen abajo a la izquierda) y la guarda en out/art_<name>.png.
    items: ('rect',x,y,w,h,color) centrado | ('disc',x,y,r,color) | ('text',x,y,alto,texto,color,fuente,maxAncho)
           | ('line',x0,y0,x1,y1,grosor,color) | ('poly',[(x,y)...],color)"""
    s = reset()
    s.cycles.samples = 8
    s.cycles.use_denoising = False
    s.cycles.filter_width = 1.2
    s.render.resolution_x, s.render.resolution_y = w, h
    s.render.film_transparent = False
    fonts = {}
    mats = {}

    def m(c):
        if c not in mats:
            mats[c] = emission("c%d" % len(mats), c)
        return mats[c]

    def mesh(verts, color, z):
        me = bpy.data.meshes.new("p")
        me.from_pydata([(x, y, z) for x, y in verts], [], [list(range(len(verts)))])
        me.materials.append(m(color))
        link(bpy.data.objects.new("p", me))

    def rect(cx, cy, rw, rh, color, z):
        mesh([(cx - rw / 2, cy - rh / 2), (cx + rw / 2, cy - rh / 2), (cx + rw / 2, cy + rh / 2), (cx - rw / 2, cy + rh / 2)], color, z)

    rect(w / 2, h / 2, w * 1.1, h * 1.1, bg, 0)
    for i, it in enumerate(items):
        z = 0.01 * (i + 1)
        k = it[0]
        if k == "rect":
            rect(it[1], it[2], it[3], it[4], it[5], z)
        elif k == "disc":
            mesh([(it[1] + it[3] * math.cos(a * math.pi / 16), it[2] + it[3] * math.sin(a * math.pi / 16)) for a in range(32)], it[4], z)
        elif k == "poly":
            mesh(it[1], it[2], z)
        elif k == "line":
            _, x0, y0, x1, y1, t, color = it
            d = Vector((x1 - x0, y1 - y0))
            n = Vector((-d.y, d.x)).normalized() * t / 2
            mesh([(x0 + n.x, y0 + n.y), (x0 - n.x, y0 - n.y), (x1 - n.x, y1 - n.y), (x1 + n.x, y1 + n.y)], color, z)
        elif k == "text":
            _, x, y, size, text, color, font, maxw = it
            cu = bpy.data.curves.new("t", "FONT")
            cu.body = text
            cu.size = size
            cu.align_x, cu.align_y = "CENTER", "CENTER"
            path = FONTS[font]
            if os.path.exists(path):
                if path not in fonts:
                    fonts[path] = bpy.data.fonts.load(path)
                cu.font = fonts[path]
            o = link(bpy.data.objects.new("t", cu))
            o.location = (x, y, z)
            o.data.materials.append(m(color))
            bpy.context.view_layer.update()
            if maxw and o.dimensions.x > maxw:
                o.scale.x = maxw / o.dimensions.x
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    cam.ortho_scale = max(w, h)
    co = link(bpy.data.objects.new("c", cam))
    co.location = (w / 2, h / 2, 5000)
    cam.clip_end = 20000
    s.camera = co
    path = os.path.join(OUT, "art_%s.png" % name)
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


# ---------------------------------------------------------------- materiales (color -> emision para hornear)
class N:
    def __init__(self, nt):
        self.nt = nt

    def node(self, kind, **inputs):
        n = self.nt.nodes.new(kind)
        for k, v in inputs.items():
            n.inputs[k].default_value = v
        return n

    def link(self, a, b):
        self.nt.links.new(a, b)

    def math(self, op, a, b=None, clamp=False):
        n = self.nt.nodes.new("ShaderNodeMath")
        n.operation = op
        n.use_clamp = clamp
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                self.link(v, n.inputs[i])
        return n.outputs[0]

    def mix(self, fac, a, b, blend="MIX"):
        n = self.nt.nodes.new("ShaderNodeMix")
        n.data_type = "RGBA"
        n.blend_type = blend
        sock = [s for s in n.inputs if s.type == "RGBA"]
        if isinstance(fac, (int, float)):
            n.inputs[0].default_value = fac
        else:
            self.link(fac, n.inputs[0])
        for s, v in zip(sock, (a, b)):
            if isinstance(v, tuple):
                s.default_value = v
            else:
                self.link(v, s)
        return [s for s in n.outputs if s.type == "RGBA"][0]

    def ramp(self, value, lo, hi):
        n = self.nt.nodes.new("ShaderNodeMapRange")
        n.clamp = True
        self.link(value, n.inputs[0])
        n.inputs[1].default_value = lo
        n.inputs[2].default_value = hi
        return n.outputs[0]

    def noise(self, scale, stretch=(1, 1, 1), detail=5):
        co = self.nt.nodes.new("ShaderNodeTexCoord")
        mp = self.nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        self.link(co.outputs["Object"], mp.inputs["Vector"])
        t = self.node("ShaderNodeTexNoise", Scale=scale, Detail=detail, Roughness=0.62)
        self.link(mp.outputs[0], t.inputs["Vector"])
        return t.outputs[0]


def mat(name, color=(128, 128, 128), var=0.12, dirt=0.55, wear=0.0, wearc=(150, 148, 140), scratch=0.0,
        rough=0.55, metal=0.0, image=None, rust=0.0, floor=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    g = N(nt)
    if image:
        uv = nt.nodes.new("ShaderNodeUVMap")
        uv.uv_map = "art"
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(image)
        tex.extension = "EXTEND"
        g.link(uv.outputs[0], tex.inputs["Vector"])
        col = tex.outputs["Color"]
    else:
        col = g.mix(0.0, lin(color), lin(color))
    if var:  # manchas suaves de tono
        col = g.mix(g.math("MULTIPLY", g.ramp(g.noise(1.7), 0.38, 0.68), var * 2.2, True), col, (0.02, 0.016, 0.012, 1))
        col = g.mix(g.math("MULTIPLY", g.ramp(g.noise(9), 0.5, 0.75), var, True), col, (0.75, 0.72, 0.65, 1))
    if scratch:  # rayones finos inclinados
        for k, st in enumerate(((1.0, 1.0, 14.0), (9.0, 9.0, 1.2))):
            line = g.ramp(g.noise(2.6 + k, st, 2), 0.66, 0.70)
            zone = g.ramp(g.noise(1.1 + k * 0.4), 0.48, 0.62)
            col = g.mix(g.math("MULTIPLY", g.math("MULTIPLY", line, zone), scratch, True), col, lin(wearc))
    if rust:
        r = g.math("MULTIPLY", g.ramp(g.noise(2.3, detail=10), 0.56, 0.66), rust, True)
        col = g.mix(r, col, lin((112, 62, 30)))
    if wear:  # pintura saltada en las aristas
        bev = g.node("ShaderNodeBevel", Radius=0.045)
        bev.samples = 6
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        dot = nt.nodes.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        g.link(bev.outputs[0], dot.inputs[0])
        g.link(geo.outputs["True Normal"], dot.inputs[1])
        edge = g.ramp(g.math("SUBTRACT", 1.0, dot.outputs["Value"]), 0.015, 0.14)
        edge = g.math("MULTIPLY", edge, g.ramp(g.noise(7), 0.40, 0.62))
        col = g.mix(g.math("MULTIPLY", edge, wear, True), col, lin(wearc))
    if dirt:  # mugre en rincones
        ao = g.node("ShaderNodeAmbientOcclusion", Distance=0.32)
        ao.samples = 12
        occ = g.ramp(g.math("SUBTRACT", 1.0, ao.outputs["AO"]), 0.08, 0.75)
        occ = g.math("MULTIPLY", occ, g.math("ADD", 0.55, g.ramp(g.noise(5), 0.35, 0.7)), True)
        col = g.mix(g.math("MULTIPLY", occ, dirt, True), col, (0.012, 0.009, 0.006, 1))
    if floor:  # suciedad que sube desde el piso
        co = nt.nodes.new("ShaderNodeTexCoord")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        g.link(co.outputs["Object"], sep.inputs[0])
        h = g.math("ADD", sep.outputs["Z"], g.math("MULTIPLY", g.noise(4), 0.9))
        low = g.math("SUBTRACT", 1.0, g.ramp(h, 0.4, 1.5))
        col = g.mix(g.math("MULTIPLY", low, floor, True), col, lin((52, 42, 30)))
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    g.link(col, bsdf.inputs["Base Color"])
    g.link(bsdf.outputs[0], out.inputs["Surface"])
    em = nt.nodes.new("ShaderNodeEmission")
    g.link(col, em.inputs["Color"])
    m["em"] = em.name
    m["out"] = out.name
    m["decal"] = 1 if image else 0
    return m


# ---------------------------------------------------------------- geometria
PARTS = []  # (pieza, objeto)


def obj(piece, verts, faces, m, uvs=None, smooth=True):
    me = bpy.data.meshes.new(piece)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.materials.append(m)
    layer = me.uv_layers.new(name="art")
    if uvs:
        i = 0
        for f in uvs:
            for uv in f:
                layer.data[i].uv = uv
                i += 1
    o = link(bpy.data.objects.new(piece, me))
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=R(38))
    PARTS.append((piece, o))
    return o


def from_bm(piece, bm, m):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(piece)
    bm.to_mesh(me)
    bm.free()
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="art")
    me.materials.append(m)
    o = link(bpy.data.objects.new(piece, me))
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=R(38))
    PARTS.append((piece, o))
    return o


def box(piece, m, loc, size, bev=0.03, seg=1, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    if bev:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bev, min(size) * 0.45), segments=seg, affect="EDGES", profile=0.5)
    M = Matrix.Translation(loc) @ Matrix.Rotation(R(rot[2]), 4, "Z") @ Matrix.Rotation(R(rot[1]), 4, "Y") @ Matrix.Rotation(R(rot[0]), 4, "X")
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
    return from_bm(piece, bm, m)


def prism(piece, m, profile, x0, x1, bev=0.03, seg=1):
    """Perfil (y, z) antihorario visto desde +x, extruido de x0 a x1."""
    bm = bmesh.new()
    a = [bm.verts.new((x0, y, z)) for y, z in profile]
    b = [bm.verts.new((x1, y, z)) for y, z in profile]
    n = len(profile)
    bm.faces.new(list(reversed(a)))
    bm.faces.new(b)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bev:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bev, segments=seg, affect="EDGES", profile=0.5)
    return from_bm(piece, bm, m)


def cyl(piece, m, loc, r, h, axis="Z", n=16, bev=0.0, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=h)
    if bev:
        caps = [e for e in bm.edges if len(e.link_faces) == 2 and any(len(f.verts) > 4 for f in e.link_faces)]
        bmesh.ops.bevel(bm, geom=caps, offset=bev, segments=1, affect="EDGES", profile=0.5)
    M = Matrix.Identity(4)
    if axis == "Y":
        M = Matrix.Rotation(R(90), 4, "X")  # el +z del cilindro queda hacia -y
    elif axis == "X":
        M = Matrix.Rotation(R(90), 4, "Y")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(loc) @ M, verts=bm.verts)
    return from_bm(piece, bm, m)


def spline(pts, step=6):
    P = [Vector(p) for p in pts]
    out = []
    for i in range(len(P) - 1):
        a, b, c, d = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
        for k in range(step):
            t = k / step
            out.append(0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3))
    out.append(P[-1])
    return out


def tube(piece, m, path, radius, sides=6, caps=True, flat=1.0):
    """Barre un circulo por la lista de puntos. radius: numero o lista. flat aplasta en el segundo eje."""
    n = len(path)
    rad = radius if isinstance(radius, list) else [radius] * n
    verts, faces = [], []
    prev = None
    for i, p in enumerate(path):
        t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        if prev is None:
            ref = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
            u = (ref - t * ref.dot(t)).normalized()
        else:
            u = (prev - t * prev.dot(t)).normalized()
        prev = u
        v = t.cross(u)
        for k in range(sides):
            a = 2 * math.pi * k / sides
            verts.append(p + (u * math.cos(a) + v * math.sin(a) * flat) * rad[i])
    for i in range(n - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    if caps:
        faces.append(tuple(reversed(range(sides))))
        faces.append(tuple(range((n - 1) * sides, n * sides)))
    return obj(piece, verts, faces, m)


def decal(piece, m, center, w, h, tilt=0.0, facing="-y", uv=(0, 0, 1, 1)):
    """Placa plana con arte. facing -y, +x, -x o +z. tilt: grados que la cara mira hacia arriba (solo -y)."""
    c = Vector(center)
    if facing == "-y":
        u = Vector((1, 0, 0))
        v = Vector((0, math.sin(R(tilt)), math.cos(R(tilt))))
    elif facing == "+x":
        u, v = Vector((0, 1, 0)), Vector((0, 0, 1))
    elif facing == "-x":
        u, v = Vector((0, -1, 0)), Vector((0, 0, 1))
    else:
        u, v = Vector((1, 0, 0)), Vector((0, 1, 0))
    u, v = u * w / 2, v * h / 2
    x0, y0, x1, y1 = uv
    return obj(piece, [c - u - v, c + u - v, c + u + v, c - u + v], [(0, 1, 2, 3)], m,
               [[(x0, y0), (x1, y0), (x1, y1), (x0, y1)]], smooth=False)


def lathe(piece, profile, n, sx=1.0, sy=1.0):
    """profile: lista de (radio, z, material, uv_v0, uv_v1) por anillo. Cada tramo usa el material del anillo inferior."""
    out = []
    for i in range(len(profile) - 1):
        r0, z0, m, v0, v1 = profile[i]
        r1, z1 = profile[i + 1][0], profile[i + 1][1]
        verts, faces, uvs = [], [], []
        for k in range(n):
            a = -math.pi / 2 - math.pi + 2 * math.pi * k / n  # la costura queda atras
            verts.append((r0 * math.cos(a) * sx, r0 * math.sin(a) * sy, z0))
        for k in range(n):
            a = -math.pi / 2 - math.pi + 2 * math.pi * k / n
            verts.append((r1 * math.cos(a) * sx, r1 * math.sin(a) * sy, z1))
        for k in range(n):
            j = (k + 1) % n
            faces.append((k, j, n + j, n + k))
            uvs.append([(k / n, v0), ((k + 1) / n, v0), ((k + 1) / n, v1), (k / n, v1)])
        out.append(obj(piece, verts, faces, m, uvs))
    return out


# ---------------------------------------------------------------- Phone
def art_phone():
    keys = []
    for i, (d, sub) in enumerate((("1", ""), ("2", "ABC"), ("3", "DEF"), ("4", "GHI"), ("5", "JKL"), ("6", "MNO"),
                                  ("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ"), ("*", ""), ("0", "OPER"), ("#", ""))):
        x, y = 100 + (i % 3) * 100, 350 - (i // 3) * 100
        keys.append((d, sub, x, y))
    items = []
    for d, sub, x, y in keys:
        items += [("rect", x, y, 96, 96, (60, 62, 66)), ("rect", x, y, 86, 86, (222, 224, 222)),
                  ("text", x, y + (8 if sub else 0), 62, d, (16, 18, 22), "bold", 70)]
        if sub:
            items.append(("text", x, y - 28, 20, sub, (40, 44, 52), "bold", 76))
    plate = [("rect", 256, 236, 492, 6, (70, 70, 70)), ("text", 256, 196, 72, "PAY PHONE", (22, 22, 24), "tall", 460),
             ("text", 256, 112, 40, "LOCAL CALLS  25\u00a2", (30, 30, 34), "bold", 470),
             ("text", 256, 52, 34, "EMERGENCY  911", (150, 24, 20), "bold", 440)]
    return {"keys": art("phone_keys", 400, 440, (150, 154, 160), [(k[0],) + k[1:] for k in items]),
            "plate": art("phone_plate", 512, 256, (192, 190, 180), plate),
            "coin": art("phone_coin", 128, 200, (178, 180, 182), [("text", 64, 168, 24, "COINS", (20, 20, 22), "bold", 110),
                        ("rect", 64, 92, 26, 100, (110, 112, 116)), ("rect", 64, 92, 9, 84, (8, 8, 9)),
                        ("text", 64, 20, 26, "25\u00a2", (20, 20, 22), "bold", 100)])}


def Phone(a):
    body = mat("body", (44, 74, 92), var=0.14, wear=0.9, wearc=(160, 156, 144), scratch=0.5, rough=0.4, rust=0.5)
    dark = mat("dark", (26, 27, 30), var=0.08, wear=0.5, wearc=(90, 90, 92), rough=0.35)
    steel = mat("steel", (170, 174, 178), var=0.16, wear=0.4, wearc=(225, 225, 220), scratch=0.4, metal=1, rough=0.3)
    black = mat("black", (14, 14, 15), var=0, dirt=0.2)
    keys = mat("keys", image=a["keys"], var=0.06, dirt=0.25)
    plate = mat("plate", image=a["plate"], var=0.1, dirt=0.35)
    coin = mat("coin", image=a["coin"], var=0.1, dirt=0.3)
    # placa de pared y carcasa (la cara trasera de la placa esta en y = 0)
    box("Body", steel, (0, -0.04, 1.25 - 1.25), (1.5, 0.08, 2.5), bev=0.025)
    box("Body", body, (0.1, -0.33, 0), (1.22, 0.52, 2.36), bev=0.11, seg=2)
    box("Body", body, (0.1, -0.36, 1.16), (1.3, 0.62, 0.18), bev=0.06, seg=2)
    for x in (-0.66, 0.66):
        for z in (-1.16, 1.16):
            cyl("Body", steel, (x, -0.1, z), 0.05, 0.05, "Y", 8)
    box("Body", steel, (0.23, -0.595, 0.78), (0.9, 0.03, 0.49), bev=0.01)
    decal("Body", plate, (0.23, -0.612, 0.78), 0.82, 0.41)
    # ranura de monedas
    box("Body", steel, (0.6, -0.6, -0.84), (0.2, 0.06, 0.34), bev=0.02)
    decal("Body", coin, (0.6, -0.632, -0.84), 0.19, 0.3)
    # teclado: placa y 12 teclas en relieve
    box("Body", steel, (0.23, -0.6, -0.04), (0.82, 0.06, 0.96), bev=0.02)
    for i in range(12):
        col, row = i % 3, i // 3
        x, z = 0.23 + (col - 1) * 0.235, -0.04 + (1.5 - row) * 0.225
        box("Body", steel, (x, -0.655, z), (0.195, 0.055, 0.185), bev=0.022)
        u0, v1 = (50 + col * 100) / 400, (400 - row * 100) / 440
        decal("Body", keys, (x, -0.684, z), 0.17, 0.165, uv=(u0 + 0.01, v1 - 0.215, u0 + 0.24, v1 - 0.012))
    # devolucion de monedas y cerradura
    box("Body", steel, (0.23, -0.6, -0.82), (0.5, 0.08, 0.36), bev=0.03)
    box("Body", black, (0.23, -0.645, -0.82), (0.36, 0.015, 0.22), bev=0.005)
    box("Body", steel, (0.23, -0.67, -0.91), (0.36, 0.09, 0.05), bev=0.012)
    cyl("Body", steel, (0.56, -0.6, -0.54), 0.075, 0.07, "Y", 12, bev=0.012)
    box("Body", black, (0.56, -0.637, -0.54), (0.016, 0.01, 0.075), bev=0)
    # gancho
    for z in (0.5,):
        box("Body", steel, (-0.45, -0.63, z), (0.16, 0.16, 0.09), bev=0.02)
        box("Body", steel, (-0.45, -0.7, z + 0.07), (0.16, 0.05, 0.12), bev=0.012)
    # auricular curvo, colgado a la izquierda (pieza aparte)
    path = spline([(-0.46, -0.72, 0.9), (-0.47, -0.8, 0.72), (-0.47, -0.83, 0.2), (-0.47, -0.8, -0.3), (-0.46, -0.72, -0.48)], 4)
    tube("Receiver", dark, path, 0.095, sides=10, flat=0.85)
    for z, s in ((0.9, 1), (-0.48, -1)):
        cyl("Receiver", dark, (-0.46, -0.7, z), 0.19, 0.2, "Y", 18, bev=0.04)
        cyl("Receiver", dark, (-0.46, -0.83, z), 0.13, 0.09, "Y", 16, bev=0.035)
    # cable en espiral: del auricular hacia abajo y de vuelta a la carcasa
    guide = spline([(-0.46, -0.72, -0.58), (-0.5, -0.72, -0.95), (-0.3, -0.7, -1.2), (-0.08, -0.66, -1.12), (-0.02, -0.6, -0.9)], 8)
    lengths = [0.0]
    for i in range(1, len(guide)):
        lengths.append(lengths[-1] + (guide[i] - guide[i - 1]).length)
    turns, per = 19, 8
    coil = []
    for k in range(turns * per + 1):
        s = lengths[-1] * k / (turns * per)
        i = next(i for i in range(1, len(guide)) if lengths[i] >= s - 1e-6)
        f = (s - lengths[i - 1]) / max(lengths[i] - lengths[i - 1], 1e-6)
        p = guide[i - 1].lerp(guide[i], f)
        t = (guide[i] - guide[i - 1]).normalized()
        u = Vector((0, 1, 0))
        u = (u - t * u.dot(t)).normalized()
        v = t.cross(u)
        ang = 2 * math.pi * k / per
        coil.append(p + (u * math.cos(ang) + v * math.sin(ang)) * 0.062)
    tube("Cord", dark, coil, 0.019, sides=4)  # aparte: la anomalia del telefono lo esconde


# ---------------------------------------------------------------- ATM
def art_atm():
    head = [("rect", 384, 100, 756, 188, (22, 62, 118)), ("rect", 384, 24, 700, 8, (236, 190, 60)),
            ("text", 384, 118, 150, "ATM", (244, 246, 250), "tall", 400),
            ("text", 120, 112, 34, "24 HOURS", (170, 205, 245), "bold", 180), ("text", 650, 112, 34, "CASH", (170, 205, 245), "bold", 180)]
    scr = [("rect", 256, 352, 512, 64, (42, 130, 164)), ("text", 256, 352, 36, "WELCOME", (225, 250, 245), "mono", 420),
           ("text", 256, 252, 60, "INSERT CARD", (150, 255, 205), "mono", 440),
           ("text", 256, 180, 26, "FEE $2.50", (110, 190, 170), "mono", 400)]
    for i, (l, r) in enumerate((("BALANCE", "$20"), ("RECEIPT", "$40"))):
        y = 96 - i * 56
        scr += [("text", 104, y, 30, "< " + l, (200, 230, 235), "mono", 190), ("text", 440, y, 30, r + " >", (200, 230, 235), "mono", 120)]
    pad = []
    labels = ["1", "2", "3", "CANCEL", "4", "5", "6", "CLEAR", "7", "8", "9", "ENTER", "*", "0", "#", ""]
    for i, t in enumerate(labels):
        x, y = 70 + (i % 4) * 124 + (16 if i % 4 == 3 else 0), 330 - (i // 4) * 94
        c = {3: (176, 40, 32), 7: (222, 176, 34), 11: (48, 130, 62)}.get(i, (206, 208, 206))
        pad += [("rect", x, y, 108, 82, (38, 40, 44)), ("rect", x, y + 3, 100, 72, c)]
        if t:
            pad.append(("text", x, y + 3, 48 if len(t) == 1 else 26, t, (14, 14, 16) if i not in (3, 11) else (250, 250, 250), "bold", 90))
    slots = [("text", 128, 100, 34, "INSERT CARD", (226, 230, 234), "bold", 236),
             ("poly", [(100, 58), (156, 58), (128, 24)], (120, 230, 140))]
    cash = [("text", 256, 40, 40, "CASH  \u2022  TAKE YOUR MONEY", (226, 230, 234), "bold", 470)]
    side = [("rect", 256, 330, 440, 300, (30, 70, 126)), ("text", 256, 405, 96, "ATM", (240, 243, 248), "tall", 380),
            ("text", 256, 300, 40, "CASH HERE", (240, 243, 248), "bold", 380), ("text", 256, 230, 26, "ALL CARDS WELCOME", (190, 214, 245), "bold", 380)]
    return {"head": art("atm_head", 768, 200, (14, 34, 66), head), "screen": art("atm_screen", 512, 384, (14, 62, 86), scr),
            "pad": art("atm_pad", 520, 380, (120, 124, 130), pad), "card": art("atm_card", 256, 128, (30, 32, 36), slots),
            "cash": art("atm_cash", 512, 80, (30, 32, 36), cash), "side": art("atm_side", 512, 512, (214, 212, 202), side)}


def ATM(a):
    body = mat("body", (168, 170, 168), var=0.14, wear=0.9, wearc=(66, 60, 52), scratch=0.95, rough=0.45, floor=0.8, rust=0.25)
    blue = mat("blue", (24, 66, 124), var=0.12, wear=0.8, wearc=(190, 192, 190), scratch=0.6, rough=0.4, floor=0.5)
    dark = mat("dark", (40, 43, 48), var=0.1, wear=0.55, wearc=(120, 122, 124), scratch=0.3, rough=0.4, floor=0.4)
    steel = mat("steel", (172, 176, 180), var=0.14, wear=0.3, wearc=(225, 225, 222), scratch=0.45, metal=1, rough=0.3)
    black = mat("black", (10, 11, 12), var=0, dirt=0.2)
    green = mat("green", (90, 220, 120), var=0, dirt=0.3)
    art_ = {k: mat(k, image=v, var=0.0 if k == "screen" else 0.09, dirt=0.12 if k in ("screen", "pad") else 0.3, scratch=0.25 if k == "side" else 0) for k, v in a.items()}
    # zocalo
    box("Body", dark, (0, 0.05, 0.16), (2.66, 2.06, 0.32), bev=0.04)
    # gabinete inferior (boveda) con puerta
    box("Body", body, (0, 0.14, 1.53), (2.5, 1.84, 2.46), bev=0.07, seg=2)
    box("Body", body, (0, -0.8, 1.45), (1.96, 0.08, 2.0), bev=0.035)
    cyl("Body", steel, (0.68, -0.87, 1.8), 0.1, 0.09, "Y", 14, bev=0.02)
    box("Body", black, (0.68, -0.92, 1.8), (0.022, 0.012, 0.1), bev=0)
    for z in (0.62, 0.76, 0.9):
        box("Body", black, (0, -0.845, z), (1.3, 0.012, 0.05), bev=0)
    # repisa del teclado (cuna) y teclado
    prism("Body", dark, [(-1.1, 2.76), (-0.3, 2.76), (-0.3, 3.45), (-0.55, 3.45), (-1.1, 3.12)], -1.27, 1.27, bev=0.045)
    ang = math.degrees(math.atan2(3.45 - 3.12, 0.55))  # pendiente de la repisa
    ny, nz = -math.sin(R(ang)), math.cos(R(ang))
    cy, cz = -0.825, 3.285

    def on_slope(x, t, lift):  # t: a lo largo de la pendiente
        return (x, cy + t * math.cos(R(ang)) + ny * lift, cz + t * math.sin(R(ang)) + nz * lift)

    box("Body", steel, on_slope(-0.27, 0, 0.02), (1.4, 0.66, 0.05), bev=0.012, rot=(ang, 0, 0))
    p = on_slope(-0.27, 0, 0.052)
    decal("Body", art_["pad"], p, 1.34, 0.62, tilt=90 - ang)
    # visera lateral del teclado
    for x in (-1.04, 0.5):
        box("Body", dark, on_slope(x, 0.02, 0.1), (0.07, 0.62, 0.14), bev=0.02, rot=(ang, 0, 0))
    box("Body", steel, on_slope(0.88, 0, 0.03), (0.52, 0.4, 0.07), bev=0.02, rot=(ang, 0, 0))
    box("Body", black, on_slope(0.88, 0, 0.07), (0.38, 0.05, 0.015), bev=0, rot=(ang, 0, 0))
    # cuerpo alto
    box("Body", body, (0, 0.34, 4.02), (2.5, 1.44, 2.55), bev=0.07, seg=2)
    # costados del nicho de la pantalla
    for x in (-1.14, 1.14):
        prism("Body", blue, [(-0.85, 3.4), (-0.36, 3.4), (-0.36, 5.2), (-0.62, 5.2)], x - 0.11, x + 0.11, bev=0.03)
    # pantalla inclinada con marco
    tilt = 14
    sc = Vector((0, -0.53, 4.62))
    box("Body", dark, sc + Vector((0, 0.05, 0)), (1.92, 0.1, 1.36), bev=0.035, rot=(-tilt, 0, 0))
    nrm = Vector((0, -math.cos(R(tilt)), math.sin(R(tilt))))
    decal("Body", art_["screen"], sc + nrm * 0.008, 1.6, 1.1, tilt=tilt)
    for sx in (-1, 1):
        for dz in (-0.28, -0.46):
            upv = Vector((0, math.sin(R(tilt)), math.cos(R(tilt))))
            box("Body", steel, sc + nrm * 0.03 + upv * dz + Vector((sx * 0.88, 0, 0)), (0.13, 0.05, 0.11), bev=0.015, rot=(-tilt, 0, 0))
    # panel de ranuras: tarjeta, recibo y billetes
    box("Body", dark, (-0.62, -0.42, 3.68), (0.8, 0.12, 0.42), bev=0.03)
    decal("Body", art_["card"], (-0.62, -0.482, 3.73), 0.7, 0.32)
    box("Body", steel, (-0.62, -0.5, 3.52), (0.62, 0.07, 0.085), bev=0.018)
    box("Body", black, (-0.62, -0.54, 3.52), (0.48, 0.012, 0.024), bev=0)
    box("Body", green, (-0.94, -0.54, 3.52), (0.05, 0.02, 0.05), bev=0)
    box("Body", steel, (0.62, -0.42, 3.68), (0.6, 0.1, 0.3), bev=0.03)
    box("Body", black, (0.62, -0.477, 3.68), (0.44, 0.012, 0.035), bev=0)
    # ranura de billetes en el frente del gabinete
    box("Body", dark, (-0.1, -0.86, 2.47), (1.75, 0.16, 0.44), bev=0.04)
    decal("Body", art_["cash"], (-0.1, -0.943, 2.6), 1.5, 0.15)
    box("Body", steel, (-0.1, -0.945, 2.42), (1.5, 0.07, 0.17), bev=0.025)
    box("Body", black, (-0.1, -0.985, 2.42), (1.3, 0.012, 0.05), bev=0)
    # marquesina
    box("Body", blue, (0, 0.06, 5.64), (2.7, 1.98, 0.72), bev=0.08, seg=2)
    box("Body", steel, (0, -0.945, 5.64), (2.46, 0.05, 0.66), bev=0.015)
    decal("Body", art_["head"], (0, -0.974, 5.64), 2.34, 0.6)
    box("Body", dark, (0, -0.55, 5.25), (2.3, 0.7, 0.08), bev=0.02)
    # costados: calcomania y ventilas
    for sx, f in ((-1, "-x"), (1, "+x")):
        decal("Body", art_["side"], (sx * 1.254, 0.34, 4.05), 1.2, 1.2, facing=f)
        for i in range(5):
            box("Body", black, (sx * 1.252, 0.4, 0.75 + i * 0.13), (0.012, 0.9, 0.05), bev=0)


# ---------------------------------------------------------------- IceFreezer
def snow(x, y, r, c, t):
    items = []
    for i in range(3):
        a = i * math.pi / 3 + math.pi / 2
        dx, dy = math.cos(a) * r, math.sin(a) * r
        items.append(("line", x - dx, y - dy, x + dx, y + dy, t, c))
        for s in (-1, 1):
            px, py = x + s * dx * 0.55, y + s * dy * 0.55
            for q in (-1, 1):
                b = a + (0 if s > 0 else math.pi) + q * math.pi / 4
                items.append(("line", px, py, px + math.cos(b) * r * 0.36, py + math.sin(b) * r * 0.36, t * 0.75, c))
    return items


def art_ice():
    white = (244, 250, 255)
    sign = [("rect", 384, 170, 744, 316, (20, 70, 140)), ("rect", 384, 40, 744, 40, (120, 196, 236))]
    for i in range(14):
        x = 40 + i * 54
        sign.append(("poly", [(x - 24, 330), (x + 24, 330), (x, 270 - (i * 37) % 40)], (214, 238, 252)))
    sign += [("text", 388, 148, 238, "ICE", (10, 36, 80), "tall", 420), ("text", 384, 156, 238, "ICE", white, "tall", 420)]
    sign += snow(100, 180, 62, white, 9) + snow(668, 180, 62, white, 9) + snow(178, 92, 26, (170, 215, 245), 5) + snow(590, 262, 24, (170, 215, 245), 5)
    # ventanita: bolsas apiladas vistas a traves del vaho (contraste bajo, escarcha en las orillas y chorros)
    random.seed(7)
    win = []
    for x, y, w, h in ((138, 100, 226, 180), (376, 92, 218, 168), (262, 244, 230, 150)):
        win.append(("poly", [(x + w * px, y + h * py) for px, py in ((-.38, -.5), (.38, -.5), (.5, -.3), (.46, .2), (.3, .46), (.08, .38), (-.1, .52), (-.34, .42), (-.47, .16), (-.5, -.3))], (168, 192, 210)))
        win.append(("poly", [(x + w * px, y + h * py) for px, py in ((-.45, -.2), (.45, -.24), (.43, .2), (-.43, .23))], (92, 130, 172)))
        win.append(("text", x, y, h * 0.38, "ICE", (205, 222, 236), "tall", w * 0.7))
    for _ in range(2200):
        x, y = random.uniform(0, 512), random.uniform(0, 340)
        edge = max(abs(x - 256) / 256, abs(y - 170) / 170)
        if random.random() < edge ** 5:
            v = random.randint(188, 222)
            win.append(("disc", x, y, random.uniform(5, 14) * edge, (v - 12, v, v + 12)))
    for x in (60, 196, 318, 452):
        low = random.randint(60, 180)
        win.append(("line", x, 330, x + 7, low, 4, (96, 122, 148)))
        win.append(("disc", x + 7, low, 6, (96, 122, 148)))
    bag = [("rect", 256, 400, 512, 60, (24, 82, 160)), ("text", 256, 258, 150, "ICE", (24, 82, 160), "tall", 380),
           ("text", 256, 150, 46, "PURE CUBES", (40, 110, 190), "bold", 400), ("text", 256, 90, 36, "7 LB", (40, 60, 90), "bold", 200)]
    bag += snow(80, 320, 34, (90, 160, 225), 7) + snow(432, 320, 34, (90, 160, 225), 7)
    random.seed(3)
    for _ in range(38):
        x, y = random.uniform(10, 500), random.choice((random.uniform(4, 60), random.uniform(440, 505)))
        bag.append(("poly", [(x, y), (x + 38, y + 6), (x + 32, y + 40), (x - 6, y + 32)], random.choice(((206, 232, 246), (170, 208, 232), (236, 246, 252)))))
    info = [("text", 256, 100, 52, "BAGGED ICE  $2.99", (20, 60, 120), "bold", 480), ("text", 256, 36, 34, "PLEASE KEEP DOOR CLOSED", (150, 30, 25), "bold", 480)]
    return {"sign": art("ice_sign", 768, 340, (214, 232, 244), sign), "win": art("ice_win", 512, 340, (132, 164, 190), win),
            "bag": art("ice_bag", 512, 512, (226, 238, 246), bag), "info": art("ice_info", 512, 140, (234, 232, 222), info)}


def IceFreezer(a):
    shell = mat("shell", (190, 196, 200), var=0.13, wear=0.85, wearc=(88, 80, 70), scratch=0.8, rough=0.4, rust=0.5, floor=0.95)
    door = mat("door", (170, 178, 186), var=0.16, wear=0.6, wearc=(228, 228, 224), scratch=0.6, rough=0.3, metal=1, floor=0.55)
    steel = mat("steel", (150, 154, 160), var=0.14, wear=0.4, wearc=(228, 228, 224), scratch=0.4, metal=1, rough=0.3)
    dark = mat("dark", (34, 37, 42), var=0.1, wear=0.5, wearc=(110, 112, 114), rough=0.45, floor=0.4)
    blue = mat("blue", (22, 68, 132), var=0.12, wear=0.7, wearc=(196, 198, 198), scratch=0.4, floor=0.4)
    black = mat("black", (9, 10, 11), var=0, dirt=0.2)
    sign = mat("sign", image=a["sign"], var=0.07, dirt=0.25, scratch=0.2)
    win = mat("win", image=a["win"], var=0.05, dirt=0.2)
    info = mat("info", image=a["info"], var=0.1, dirt=0.3)
    bag = mat("bag", image=a["bag"], var=0.05, dirt=0.3)
    bagp = mat("bagplain", (214, 230, 240), var=0.1, dirt=0.4)
    # patas y gabinete (fondo de y = -0.8 a 1.4; el escalon de las bolsas llega a -1.4)
    for x in (-1.45, 1.45):
        for y in (-1.15, 1.15):
            cyl("Body", dark, (x, y, 0.09), 0.14, 0.18, "Z", 10)
    box("Body", shell, (0, 0.3, 3.56), (3.34, 2.2, 6.76), bev=0.11, seg=2)
    box("Body", blue, (0, 0.3, 6.9), (3.4, 2.28, 0.2), bev=0.05)
    # copete con el rotulo
    box("Body", blue, (0, -0.84, 5.96), (3.22, 0.14, 1.54), bev=0.035)
    decal("Body", sign, (0, -0.916, 5.96), 3.08, 1.36)
    # puerta (pieza aparte): marco, lamina, ventanita empanada, manija y bisagras
    box("Body", black, (0, -0.805, 3.3), (3.06, 0.02, 3.66), bev=0)
    box("Door", door, (0, -0.91, 3.3), (2.96, 0.18, 3.56), bev=0.06, seg=2)
    box("Door", steel, (0, -1.02, 3.92), (2.06, 0.08, 1.52), bev=0.035)
    decal("Door", win, (0, -1.064, 3.92), 1.82, 1.28)
    for x in (-0.95, 0.95):
        box("Door", steel, (x, -1.07, 3.92), (0.08, 0.05, 1.4), bev=0.015)
    for z in (3.25, 4.59):
        box("Door", steel, (0, -1.07, z), (1.98, 0.05, 0.08), bev=0.015)
    decal("Door", info, (-0.15, -1.004, 2.55), 1.8, 0.49)
    box("Door", steel, (1.18, -1.05, 2.9), (0.3, 0.1, 0.9), bev=0.035)
    tube("Door", steel, spline([(1.18, -1.08, 2.52), (1.18, -1.3, 2.62), (1.18, -1.33, 3.0), (1.18, -1.3, 3.38), (1.18, -1.08, 3.48)], 4), 0.07, sides=8)
    for z in (1.95, 4.65):
        box("Door", steel, (-1.47, -1.02, z), (0.18, 0.1, 0.42), bev=0.02)
        cyl("Door", steel, (-1.55, -1.04, z), 0.06, 0.5, "Z", 8)
    # rejilla del compresor
    box("Body", dark, (0, -0.84, 0.82), (2.96, 0.1, 0.92), bev=0.03)
    for i in range(6):
        box("Body", steel, (0, -0.91, 0.5 + i * 0.128), (2.7, 0.07, 0.04), bev=0, rot=(-28, 0, 0))
    for x in (-0.68, 0.68):
        box("Body", steel, (x, -0.93, 0.82), (0.06, 0.05, 0.8), bev=0)
    # escalon y bolsas de hielo
    box("Body", steel, (0, -1.1, 0.22), (3.1, 0.6, 0.09), bev=0.015)
    for x in (-1.52, 1.52):
        box("Body", steel, (x, -1.36, 0.38), (0.06, 0.07, 0.4), bev=0)
    box("Body", steel, (0, -1.37, 0.55), (3.1, 0.06, 0.06), bev=0)
    ice_bag(bag, bagp, (-0.86, -1.1, 0.27), 0.98, 0.95, 0.5, -7, 1)
    ice_bag(bag, bagp, (0.16, -1.11, 0.27), 0.94, 1.02, 0.48, 4, 2)
    ice_bag(bag, bagp, (1.08, -1.09, 0.27), 0.86, 0.86, 0.46, 10, 3)


def ice_bag(front, plain, base, w, h, d, rz, seed):
    """Bolsa abultada con cubos: caja subdividida, deformada y amarrada arriba."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2)
    bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=4, use_grid_fill=True)
    for v in bm.verts:
        x, y, z = v.co
        k = 1.0 - 0.16 * (x * x * z * z) - (0.55 * max(z - 0.35, 0) / 0.65)
        belly = 1.0 - 0.3 * x * x - 0.18 * z * z
        n = noise.noise(Vector((x * 2.6 + seed * 7, y * 2.6, z * 2.6))) * 0.09
        v.co = (x * (w / 2) * k * (1 + n), y * (d / 2) * belly * (1.0 - 0.45 * max(z - 0.4, 0)) * (1 + n * 1.6), (z + 1) * h * 0.43 + n * 0.08)
    M = Matrix.Translation(base) @ Matrix.Rotation(R(rz), 4, "Z")
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
    o = from_bm("Body", bm, plain)
    me = o.data
    me.materials.append(front)
    inv = M.inverted()
    layer = me.uv_layers["art"]
    for p in me.polygons:
        if (inv.to_3x3() @ p.normal).y < -0.55:
            p.material_index = 1
            for li in p.loop_indices:
                q = inv @ me.vertices[me.loops[li].vertex_index].co
                layer.data[li].uv = (q.x / w + 0.5, q.z / (h * 0.86))
    top = M @ Vector((0, 0, h * 0.86))
    cyl("Body", plain, top + Vector((0, 0, 0.02)), 0.08, 0.1, "Z", 8)
    cyl("Body", plain, top + Vector((0, 0, 0.12)), 0.08, 0.13, "Z", 8, r2=0.19)


# ---------------------------------------------------------------- FuseBox
def art_fuse():
    warn = [("rect", 256, 236, 500, 8, (20, 20, 20)), ("poly", [(34, 148), (156, 148), (95, 250)], (20, 20, 20)),
            ("poly", [(50, 158), (140, 158), (95, 234)], (240, 200, 30)),
            ("poly", [(102, 222), (80, 190), (94, 190), (84, 164), (114, 200), (98, 200)], (20, 20, 20)),
            ("text", 336, 206, 88, "DANGER", (20, 20, 20), "tall", 310),
            ("text", 256, 108, 52, "HIGH VOLTAGE", (170, 30, 24), "bold", 480),
            ("text", 256, 42, 34, "AUTHORIZED STAFF ONLY", (20, 20, 20), "bold", 480)]
    names = ["LIGHTS", "FRIDGE", "FREEZER", "REGISTER", "SIGN", "COOLER", "OFFICE", "SPARE"]
    card = [("text", 128, 372, 34, "PANEL A", (30, 30, 34), "bold", 230)]
    for i, t in enumerate(names):
        y = 326 - i * 40
        card += [("line", 10, y - 20, 246, y - 20, 2, (130, 126, 112)), ("text", 34, y, 24, str(i + 1), (40, 40, 40), "mono", 40),
                 ("text", 150, y, 24, t, (30, 40, 90), "mono", 170)]
    main = [("text", 64, 236, 34, "ON", (30, 120, 50), "bold", 110), ("text", 64, 24, 34, "OFF", (170, 30, 24), "bold", 110),
            ("text", 64, 70, 24, "MAIN", (30, 30, 34), "bold", 110)]
    return {"warn": art("fuse_warn", 512, 260, (240, 196, 28), warn), "card": art("fuse_card", 256, 400, (228, 222, 200), card),
            "main": art("fuse_main", 128, 260, (192, 190, 180), main)}


def FuseBox(a):
    enamel = mat("enamel", (104, 114, 108), var=0.17, wear=0.9, wearc=(160, 154, 140), scratch=0.45, rust=0.75, rough=0.45)
    inner = mat("inner", (150, 152, 146), var=0.16, wear=0.3, rust=0.3, dirt=0.7)
    black = mat("black", (22, 22, 24), var=0.06, dirt=0.3, wear=0.4, wearc=(80, 80, 80))
    steel = mat("steel", (160, 162, 160), var=0.18, wear=0.4, scratch=0.3, rust=0.3, metal=1, rough=0.35)
    red = mat("red", (176, 30, 24), var=0.1, wear=0.7, wearc=(200, 196, 184), scratch=0.2)
    white = mat("white", (224, 222, 212), var=0.08, dirt=0.4)
    lampm = mat("lamp", (255, 46, 36), var=0, dirt=0.15)
    warn = mat("warn", image=a["warn"], var=0.1, dirt=0.35, scratch=0.3)
    card = mat("card", image=a["card"], var=0.1, dirt=0.3)
    main = mat("main", image=a["main"], var=0.08, dirt=0.3)
    # caja: 1.8 de ancho (x de -0.6 a 1.2 para que la puerta abierta quepa a la izquierda)
    cx, w, h, cz = 0.3, 1.8, 2.6, -0.25
    top, bot = cz + h / 2, cz - h / 2
    box("Body", enamel, (cx, -0.04, cz), (w, 0.08, h), bev=0.015)
    for x in (cx - w / 2 + 0.05, cx + w / 2 - 0.05):
        box("Body", enamel, (x, -0.33, cz), (0.1, 0.6, h), bev=0.025)
    for z in (top - 0.05, bot + 0.05):
        box("Body", enamel, (cx, -0.33, z), (w - 0.16, 0.6, 0.1), bev=0.025)
    box("Body", inner, (cx, -0.1, cz), (w - 0.18, 0.04, h - 0.18), bev=0)
    # dos filas de interruptores
    for r, z in enumerate((0.55, -0.1)):
        box("Body", black, (cx - 0.18, -0.19, z), (1.12, 0.14, 0.5), bev=0.02)
        for i in range(7):
            x = cx - 0.18 - 0.465 + i * 0.155
            off = (r == 0 and i == 4) or (r == 1 and i == 1)
            box("Body", black, (x, -0.29, z), (0.13, 0.08, 0.36), bev=0.015)
            box("Body", red if off else white, (x, -0.37, z + (-0.06 if off else 0.06)), (0.075, 0.12, 0.11), bev=0.018, rot=(22 if off else -22, 0, 0))
        box("Body", steel, (cx - 0.18, -0.16, z + 0.3), (1.2, 0.04, 0.05), bev=0)
    # etiqueta y cables abajo
    decal("Body", warn, (cx - 0.22, -0.125, -0.82), 0.98, 0.5)
    for i, (x0, x1, c) in enumerate(((-0.45, -0.2, red), (-0.05, 0.05, black), (0.4, 0.2, white), (0.7, 0.45, black))):
        tube("Body", c, spline([(x0, -0.17, -1.1), ((x0 + x1) / 2, -0.3 - 0.03 * i, -1.24), (x1, -0.14, -1.45)], 5), 0.032, sides=5)
    # palanca grande (pieza aparte), a la derecha
    box("Body", main, (cx + 0.62, -0.135, 0.1), (0.36, 0.03, 1.32), bev=0)
    decal("Body", main, (cx + 0.62, -0.153, 0.1), 0.36, 1.28)
    box("Body", steel, (cx + 0.62, -0.24, 0.05), (0.3, 0.18, 0.28), bev=0.035)
    cyl("Lever", steel, (cx + 0.62, -0.34, 0.05), 0.085, 0.44, "X", 12, bev=0.015)
    for dx in (-0.15, 0.15):
        tube("Lever", steel, [Vector((cx + 0.62 + dx, -0.34, 0.05)), Vector((cx + 0.62 + dx, -0.66, 0.5))], 0.045, sides=8)
    cyl("Lever", red, (cx + 0.62, -0.66, 0.5), 0.085, 0.46, "X", 14, bev=0.025)
    # bisagras y puerta abierta (pieza aparte)
    hx, hy = cx - w / 2, -0.63
    for z in (top - 0.45, bot + 0.45):
        cyl("Body", steel, (hx, hy, z), 0.055, 0.34, "Z", 10, bev=0.01)
    swing = 108
    M = Matrix.Translation((hx, hy, 0)) @ Matrix.Rotation(R(-swing), 4, "Z") @ Matrix.Translation((-hx, -hy, 0))
    before = len(PARTS)
    box("Door", enamel, (cx, -0.675, cz), (w, 0.08, h), bev=0.022)
    box("Door", enamel, (cx, -0.725, cz), (w - 0.3, 0.03, h - 0.3), bev=0.012)
    decal("Door", warn, (cx, -0.742, 0.45), 1.3, 0.66)
    box("Door", black, (cx + 0.72, -0.76, cz), (0.1, 0.07, 0.34), bev=0.02)
    cyl("Door", steel, (cx + 0.72, -0.8, cz + 0.08), 0.035, 0.04, "Y", 8)
    for z in (top - 0.07, bot + 0.07):
        box("Door", enamel, (cx, -0.62, z), (w - 0.1, 0.06, 0.06), bev=0.01)
    # cara interior con la tarjeta de circuitos (mira hacia +y)
    d = decal("Door", card, (cx, -0.63, cz + 0.1), 0.9, 1.4)
    d.data.transform(Matrix.Translation((cx, -0.63, 0)) @ Matrix.Rotation(R(180), 4, "Z") @ Matrix.Translation((-cx, 0.63, 0)))
    for _, o in PARTS[before:]:
        o.data.transform(M)
    # conduit hacia arriba (hasta z = 1.7) con abrazaderas
    for x, r in ((cx - 0.45, 0.11), (cx + 0.35, 0.085)):
        cyl("Body", steel, (x, -0.27, (top + 1.85) / 2), r, 1.85 - top, "Z", 12)
        cyl("Body", steel, (x, -0.27, top + 0.05), r + 0.05, 0.1, "Z", 12, bev=0.012)
        box("Body", steel, (x, -0.15, 1.55), (r * 2 + 0.08, 0.3, 0.06), bev=0.012)
    # lucecita (pieza aparte)
    cyl("Body", steel, (cx + 0.72, -0.4, top + 0.035), 0.12, 0.07, "Z", 12)
    cyl("Lamp", lampm, (cx + 0.72, -0.4, top + 0.13), 0.085, 0.14, "Z", 12, bev=0.035)


# ---------------------------------------------------------------- bebidas
def art_drinks():
    def wrap(name, bg, band, big, sub, fg, subfg, deco):
        items = [("rect", 256, 14, 512, 16, band), ("rect", 256, 178, 512, 16, band)]
        items += deco
        items += [("text", 256, 112, 86, big, fg, "tall", 190), ("text", 256, 46, 27, sub, subfg, "bold", 180),
                  ("text", 44, 96, 26, "12 FL OZ", subfg, "bold", 74), ("text", 468, 96, 26, "12 FL OZ", subfg, "bold", 74)]
        return art(name, 512, 192, bg, items)
    cola = wrap("lbl_cola", (176, 22, 26), (240, 232, 214), "FIZZ UP", "CLASSIC COLA", (255, 244, 224), (255, 222, 200),
                [("poly", [(0, 52), (170, 40), (340, 74), (512, 58), (512, 70), (340, 90), (170, 58), (0, 68)], (232, 130, 40))])
    can = wrap("lbl_can", (38, 128, 66), (236, 220, 80), "ZING", "LEMON LIME", (250, 252, 232), (236, 240, 120),
               [("disc", 150, 120, 30, (236, 220, 80)), ("disc", 362, 120, 30, (180, 220, 70)), ("disc", 392, 80, 14, (236, 220, 80))])
    water = wrap("lbl_water", (232, 242, 250), (28, 92, 172), "GLACIER", "SPRING WATER", (20, 66, 140), (50, 110, 176),
                 [("poly", [(0, 22), (70, 74), (130, 34), (200, 82), (256, 30), (330, 88), (400, 36), (460, 72), (512, 24), (512, 22)], (150, 196, 232))])
    juice = [("rect", 128, 34, 256, 68, (244, 140, 24)), ("text", 128, 392, 66, "SUNNY", (228, 96, 14), "tall", 210),
             ("text", 128, 330, 66, "GROVE", (60, 122, 44), "tall", 210), ("disc", 128, 196, 78, (244, 140, 24)),
             ("disc", 128, 196, 62, (252, 184, 60)), ("poly", [(128, 270), (176, 296), (200, 268), (160, 252)], (60, 132, 44)),
             ("text", 128, 100, 38, "ORANGE", (160, 62, 8), "bold", 210), ("text", 128, 36, 32, "100% JUICE", (255, 250, 236), "bold", 220)]
    for i in range(6):
        a = i * math.pi / 3
        juice.append(("line", 128, 196, 128 + 56 * math.cos(a), 196 + 56 * math.sin(a), 4, (255, 232, 160)))
    return {"cola": cola, "can": can, "water": water, "juice": art("lbl_juice", 256, 440, (253, 244, 214), juice)}


def DrinksFridge(a):
    flat = dict(var=0.0, dirt=0.18)
    liquid = mat("liquid", (84, 34, 14), var=0.16, dirt=0.2)
    pet = mat("pet", (126, 74, 44), **flat)
    shine = mat("shine", (190, 150, 120), **flat)
    red = mat("redcap", (206, 30, 28), **flat)
    alu = mat("alu", (196, 200, 204), var=0.08, dirt=0.35, metal=1)
    green = mat("cang", (38, 128, 66), **flat)
    bluew = mat("waterb", (150, 200, 236), var=0.06, dirt=0.18)
    deep = mat("waterd", (108, 166, 216), **flat)
    bcap = mat("bluecap", (24, 78, 176), **flat)
    cream = mat("carton", (253, 244, 214), var=0.03, dirt=0.25)
    orange = mat("orcap", (236, 110, 20), **flat)
    lab = {k: mat("l_" + k, image=v, var=0.0, dirt=0.12) for k, v in a.items()}

    def seg(rows, sx=1.0):
        return [(r, z, m, v0, v1) for r, z, m, v0, v1 in rows]

    # Bottle: refresco, 1.2 de alto y 0.42 de diametro
    lathe("Bottle", seg([(0.14, 0.0, liquid, 0, 0), (0.205, 0.05, liquid, 0, 0), (0.19, 0.11, liquid, 0, 0),
                         (0.205, 0.17, liquid, 0, 0), (0.205, 0.33, lab["cola"], 0, 1), (0.21, 0.335, lab["cola"], 0, 1),
                         (0.21, 0.68, liquid, 0, 0), (0.205, 0.7, liquid, 0, 0), (0.19, 0.8, pet, 0, 0),
                         (0.13, 0.93, shine, 0, 0), (0.075, 1.04, shine, 0, 0), (0.072, 1.09, red, 0, 0),
                         (0.092, 1.095, red, 0, 0), (0.092, 1.19, red, 0, 0), (0.07, 1.2, red, 0, 0), (0.0, 1.2, red, 0, 0)]), 18)
    # la etiqueta ocupa todo el alto de la lamina: se reparte entre sus dos anillos
    cyl("Bottle", liquid, (0, 0, 0.004), 0.14, 0.008, "Z", 18)
    # Can: lata de 330, 0.62 de alto y 0.36 de diametro
    lathe("Can", seg([(0.145, 0.0, alu, 0, 0), (0.18, 0.05, green, 0, 0), (0.18, 0.07, lab["can"], 0, 1),
                      (0.18, 0.54, green, 0, 0), (0.18, 0.56, alu, 0, 0), (0.15, 0.605, alu, 0, 0),
                      (0.158, 0.62, alu, 0, 0), (0.14, 0.62, alu, 0, 0), (0.132, 0.6, alu, 0, 0), (0.0, 0.6, alu, 0, 0)]), 22)
    box("Can", alu, (0, -0.04, 0.607), (0.07, 0.11, 0.012), bev=0.004)
    cyl("Can", alu, (0, 0, 0.004), 0.145, 0.008, "Z", 22)
    # Water: 1.12 de alto y 0.36 de diametro, con costillas
    lathe("Water", seg([(0.13, 0.0, deep, 0, 0), (0.175, 0.05, bluew, 0, 0), (0.18, 0.14, deep, 0, 0), (0.163, 0.17, bluew, 0, 0),
                        (0.18, 0.2, bluew, 0, 0), (0.18, 0.34, lab["water"], 0, 1), (0.183, 0.345, lab["water"], 0, 1),
                        (0.183, 0.64, bluew, 0, 0), (0.18, 0.67, deep, 0, 0), (0.163, 0.7, bluew, 0, 0), (0.18, 0.73, bluew, 0, 0),
                        (0.168, 0.82, bluew, 0, 0), (0.1, 0.94, bluew, 0, 0), (0.066, 1.0, deep, 0, 0), (0.066, 1.035, bcap, 0, 0),
                        (0.082, 1.04, bcap, 0, 0), (0.082, 1.11, bcap, 0, 0), (0.06, 1.12, bcap, 0, 0), (0.0, 1.12, bcap, 0, 0)]), 18)
    cyl("Water", deep, (0, 0, 0.004), 0.13, 0.008, "Z", 18)
    # Juice: cartoncito de 0.4 x 0.34 x 0.86 con techo a dos aguas
    box("Juice", cream, (0, 0, 0.33), (0.4, 0.34, 0.66), bev=0.02)
    prism("Juice", cream, [(-0.168, 0.655), (0.168, 0.655), (0.012, 0.79), (-0.012, 0.79)], -0.192, 0.192, bev=0)
    box("Juice", cream, (0, 0, 0.82), (0.39, 0.025, 0.08), bev=0.006)
    decal("Juice", lab["juice"], (0, -0.1715, 0.33), 0.36, 0.62)
    decal("Juice", lab["juice"], (0.2015, 0, 0.33), 0.3, 0.62, facing="+x")
    decal("Juice", lab["juice"], (-0.2015, 0, 0.33), 0.3, 0.62, facing="-x")
    n = Vector((0, -0.655, 0.755))
    c = Vector((0, -0.09, 0.7225)) + n * 0.03
    cyl("Juice", orange, (0, -0.105, 0.75), 0.062, 0.06, "Z", 10, bev=0.01)


# ---------------------------------------------------------------- Broom (recargada: la punta del palo toca la pared en y = 0)
def Broom(a):
    rng = random.Random(7)
    wood = mat("wood", (150, 104, 58), var=0.24, wear=0.8, wearc=(206, 170, 118), scratch=0.6, dirt=0.35)
    grip = mat("grip", (122, 24, 22), var=0.18, wear=0.9, wearc=(168, 128, 84), scratch=0.4)
    wire = mat("wire", (120, 122, 126), var=0.2, rust=0.7, metal=1, rough=0.35)
    twine = mat("twine", (134, 26, 22), var=0.2, dirt=0.4)
    straw = [mat("straw%d" % i, c, var=0.3, dirt=0.6, floor=0.75) for i, c in enumerate(((186, 148, 74), (160, 120, 56), (206, 172, 96)))]
    lean = R(9)
    H = 6.7

    def at(x, y, z):  # de la escoba parada a la recargada
        yy = y * math.cos(lean) + z * math.sin(lean)
        return Vector((x, yy - (H * math.sin(lean) + 0.1), z * math.cos(lean) - y * math.sin(lean) + 0.03))

    # palo con leves ondas, mango pintado y argolla
    path = [at(0.012 * math.sin(z * 2.1), 0.012 * math.cos(z * 1.7), z) for z in [1.75 + i * (H - 1.75) / 9 for i in range(10)]]
    tube("Body", wood, path, [0.1] * 9 + [0.09], 10)
    tube("Body", grip, [at(0, 0, 5.5), at(0, 0, H - 0.05), at(0, 0, H)], [0.115, 0.115, 0.07], 10)
    ring = [at(0.13 * math.sin(2 * math.pi * k / 10), 0, H + 0.1 + 0.13 * math.cos(2 * math.pi * k / 10)) for k in range(11)]
    tube("Body", twine, ring, 0.022, 5)
    # cuello amarrado con alambre
    neck = [(0.13, 2.3), (0.21, 2.12), (0.27, 1.95), (0.36, 1.75)]
    tube("Body", straw[1], [at(0, 0, z) for _, z in neck], [r for r, _ in neck], 14, flat=0.7)
    for k in range(7):
        z = 2.24 - k * 0.058
        r = 0.165 + k * 0.022
        tube("Body", wire, [at(r * math.cos(t), r * 0.74 * math.sin(t), z) for t in [2 * math.pi * j / 14 for j in range(15)]], 0.026, 4, caps=False)

    # paja: abanico aplastado, mas ancho abajo y con la punta gastada en diagonal
    def half(z):
        t = max(0.0, (1.85 - z) / 1.85)
        return 0.3 + 0.72 * t ** 0.8
    core = []
    for z in (1.85, 1.4, 0.9, 0.35):
        core.append((half(z) * 0.94, 0.2 + 0.05 * (1.85 - z), z))
    n = 20
    verts, faces = [], []
    for w, d, z in core:
        for k in range(n):
            t = 2 * math.pi * k / n
            verts.append(at(w * math.cos(t), d * math.sin(t), z))
    for i in range(len(core) - 1):
        for k in range(n):
            j = (k + 1) % n
            faces.append((i * n + k, (i + 1) * n + k, (i + 1) * n + j, i * n + j))
    faces.append(tuple(range((len(core) - 1) * n, len(core) * n)))
    obj("Body", verts, faces, straw[1])
    for i in range(150):
        t = 2 * math.pi * (i + rng.random() * 0.8) / 150
        c, q = math.cos(t), math.sin(t)
        layer = 1.0 if i % 3 else 0.55
        z0, z1 = 1.82 + rng.random() * 0.1, 0.02 + rng.random() * 0.16 + 0.12 * (c + 1) / 2
        pts = []
        for f in (0, 0.33, 0.68, 1):
            z = z0 + (z1 - z0) * f
            j = f * 0.05
            pts.append(at(half(z) * c * layer * 1.0 + rng.uniform(-j, j), (0.21 + 0.07 * (1.85 - z)) * q * (1 if layer == 1 else 0.6) + rng.uniform(-j, j), z))
        tube("Body", straw[i % 3], pts, [0.04, 0.046, 0.042, 0.02], 3, caps=False)
    # costuras rojas
    for z in (1.42, 1.18, 0.94):
        w, d = half(z) * 1.03, 0.235 + 0.07 * (1.85 - z)
        tube("Body", twine, [at(w * math.cos(t), d * math.sin(t), z + 0.012 * math.sin(t * 12)) for t in [2 * math.pi * j / 28 for j in range(29)]], 0.03, 4, caps=False)


# ---------------------------------------------------------------- TrashCan
def crumple(m, loc, r, seed, sub=2, squash=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
    for v in bm.verts:
        k = 1 + 0.42 * noise.noise(v.co * (2.6 / r) * 0.5 + Vector((seed, seed * 2, 0)))
        v.co = Vector((v.co.x * k * squash[0], v.co.y * k * squash[1], v.co.z * k * squash[2])) + Vector(loc)
    o = from_bm("Body", bm, m)
    for p in o.data.polygons:
        p.use_smooth = False
    return o


def art_trash():
    return {"cup": art("trash_cup", 256, 128, (236, 232, 222), [("rect", 128, 64, 256, 52, (150, 40, 30)), ("text", 64, 64, 30, "COFFEE", (245, 238, 220), "bold", 110),
                       ("text", 192, 64, 30, "COFFEE", (245, 238, 220), "bold", 110)]),
            "bag": art("trash_bag", 256, 256, (196, 118, 24), [("rect", 128, 200, 256, 40, (120, 30, 22)), ("text", 128, 128, 84, "CHIPS", (250, 236, 196), "tall", 220),
                       ("rect", 128, 52, 256, 22, (120, 30, 22))])}


def TrashCan(a):
    metal = mat("metal", (62, 78, 70), var=0.09, wear=0.9, wearc=(150, 150, 142), scratch=0.55, rust=0.7, floor=0.7, rough=0.45)
    rim = mat("rim", (120, 124, 124), var=0.2, wear=0.4, wearc=(200, 200, 196), rust=0.6, metal=1, rough=0.35)
    plastic = mat("plastic", (24, 25, 29), var=0.03, wear=0.3, wearc=(74, 78, 86), dirt=0.3, rough=0.25)
    paper = mat("paper", (214, 208, 192), var=0.22, dirt=0.75)
    kraft = mat("kraft", (150, 112, 70), var=0.22, dirt=0.7)
    red = mat("red", (168, 34, 30), var=0.12, wear=0.8, wearc=(196, 196, 196), scratch=0.5, metal=1, rough=0.3)
    white = mat("white", (226, 226, 220), var=0.1, dirt=0.4)
    cup = mat("cup", image=a["cup"], var=0.1, dirt=0.35)
    chips = mat("chips", image=a["bag"], var=0.08, dirt=0.45)
    # cuerpo acanalado, mas angosto abajo
    n, H = 56, 2.55
    rings = [(0.80, 0.0), (0.84, 0.07), (0.80, 0.14), (0.90, 1.0), (0.985, 1.95), (1.0, 2.2), (1.03, 2.28), (1.03, H)]
    verts, faces = [], []
    for i, (r, z) in enumerate(rings):
        ribbed = 2 <= i <= 4
        for k in range(n):
            t = 2 * math.pi * k / n
            q = r - (0.05 if ribbed and k % 4 in (0, 1) else 0)
            verts.append(Vector((q * math.cos(t), q * math.sin(t), z)))
    for i in range(len(rings) - 1):
        for k in range(n):
            j = (k + 1) % n
            faces.append((i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k))
    faces.append(tuple(reversed(range(n))))
    obj("Body", verts, faces, metal)
    for z, r in ((2.24, 1.03), (0.07, 0.85)):
        tube("Body", rim, [Vector((r * math.cos(t), r * math.sin(t), z)) for t in [2 * math.pi * j / 28 for j in range(29)]], 0.035, 5, caps=False)
    # asas
    for sx in (-1, 1):
        tube("Body", rim, spline([(sx * 0.97, -0.26, 1.78), (sx * 1.13, -0.22, 1.74), (sx * 1.16, 0, 1.72), (sx * 1.13, 0.22, 1.74), (sx * 0.97, 0.26, 1.78)], 3), 0.04, 6)
    # bolsa negra doblada sobre el borde, con pliegues
    m = 60
    prof = [(1.075, 1.92, 0.05), (1.10, 2.2, 0.035), (1.085, 2.52, 0.02), (1.03, 2.62, 0.012), (0.96, 2.56, 0.02), (0.90, 2.3, 0.05), (0.80, 2.12, 0.06)]
    verts, faces = [], []
    for i, (r, z, w) in enumerate(prof):
        for k in range(m):
            t = 2 * math.pi * k / m
            d = Vector((math.cos(t), math.sin(t), 0))
            fold = noise.noise(Vector((d.x * 7, d.y * 7, i * 0.25))) * 1.5 + math.sin(t * 17 + i * 0.3) * 0.35
            zz = z + (0.16 * noise.noise(Vector((d.x * 2.4, d.y * 2.4, 5))) if i == 0 else 0)
            verts.append(d * (r + w * fold) + Vector((0, 0, zz)))
    for i in range(len(prof) - 1):
        for k in range(m):
            j = (k + 1) % m
            faces.append((i * m + k, i * m + j, (i + 1) * m + j, (i + 1) * m + k))
    faces.append(tuple(range((len(prof) - 1) * m, len(prof) * m)))
    o = obj("Body", verts, faces, plastic)
    # basura que rebalsa
    crumple(paper, (-0.38, -0.34, 2.56), 0.33, 1.3)
    crumple(kraft, (0.12, 0.42, 2.5), 0.42, 4.1, squash=(1.1, 0.8, 0.9))
    crumple(paper, (0.5, 0.1, 2.52), 0.27, 7.7)
    crumple(plastic, (-0.45, 0.35, 2.42), 0.4, 9.2, squash=(1, 1, 0.8))
    crumple(kraft, (0.15, -0.5, 2.42), 0.3, 12.0, squash=(1.2, 0.8, 0.8))

    def place(start, M):
        for _, o in PARTS[start:]:
            o.data.transform(M)
    k = len(PARTS)  # vaso de cafe
    lathe("Body", [(0.15, 0, cup, 0, 1), (0.21, 0.62, white, 0, 1), (0.235, 0.63, white, 0, 1), (0.235, 0.7, white, 0, 1), (0.17, 0.74, white, 0, 1), (0.0, 0.74, white, 0, 1)], 16)
    place(k, Matrix.Translation((0.2, -0.24, 2.46)) @ Matrix.Rotation(R(26), 4, "X") @ Matrix.Rotation(R(20), 4, "Y"))
    k = len(PARTS)  # lata aplastada
    lathe("Body", [(0.0, 0, white, 0, 1), (0.13, 0, white, 0, 1), (0.155, 0.05, red, 0, 1), (0.10, 0.2, red, 0, 1), (0.15, 0.34, red, 0, 1), (0.155, 0.42, white, 0, 1), (0.12, 0.46, white, 0, 1), (0.0, 0.45, white, 0, 1)], 14)
    place(k, Matrix.Translation((-0.1, 0.05, 2.72)) @ Matrix.Rotation(R(74), 4, "Y") @ Matrix.Rotation(R(30), 4, "X"))
    # bolsa de frituras: dos caras infladas
    k = len(PARTS)
    g = 7
    for side in (-1, 1):
        vs, fs, us = [], [], []
        for i in range(g):
            for j in range(g):
                u, v = i / (g - 1), j / (g - 1)
                puff = (math.sin(math.pi * u) * math.sin(math.pi * v)) ** 0.6 * 0.13
                w = 0.04 * noise.noise(Vector((u * 5, v * 5, side)))
                vs.append(Vector(((u - 0.5) * 0.62, side * (puff + 0.004) + w, (v - 0.5) * 0.8)))
        for i in range(g - 1):
            for j in range(g - 1):
                q = (i * g + j, (i + 1) * g + j, (i + 1) * g + j + 1, i * g + j + 1)
                uv = [(x // g / (g - 1), x % g / (g - 1)) for x in q]
                if side == 1:
                    q, uv = tuple(reversed(q)), [(1 - x, y) for x, y in reversed(uv)]
                fs.append(q)
                us.append(uv)
        obj("Body", vs, fs, chips, us)
    place(k, Matrix.Translation((-0.62, -0.02, 2.78)) @ Matrix.Rotation(R(-38), 4, "Y") @ Matrix.Rotation(R(-18), 4, "X"))


def fix_label_uv():
    """Las etiquetas de dos anillos (un bisel y el cuerpo) usan v de 0 a 1 segun la altura real."""
    groups = {}
    for piece, o in PARTS:
        me = o.data
        if me.materials and me.materials[0].name.startswith("l_") and len(me.polygons) > 4:
            groups.setdefault((piece, me.materials[0].name), []).append(o)
    for objs in groups.values():
        zs = [v.co.z for o in objs for v in o.data.vertices]
        lo, hi = min(zs), max(zs)
        for o in objs:
            layer = o.data.uv_layers["art"]
            for loop in o.data.loops:
                uv = layer.data[loop.index].uv
                uv.y = (o.data.vertices[loop.vertex_index].co.z - lo) / (hi - lo)


PROPS = {"Broom": (dict, Broom, 1024, 7000), "TrashCan": (art_trash, TrashCan, 1024, 6000),
         "Phone": (art_phone, Phone, 1024, 6000), "ATM": (art_atm, ATM, 1024, 6000),
         "IceFreezer": (art_ice, IceFreezer, 1024, 6000), "FuseBox": (art_fuse, FuseBox, 1024, 6000),
         "DrinksFridge": (art_drinks, DrinksFridge, 512, 900)}
ORDER = ["Body", "Door", "Lever", "Lamp", "Receiver", "Cord", "Bottle", "Can", "Water", "Juice"]


# ---------------------------------------------------------------- juntar, hornear, exportar, mirar
def join_pieces():
    out = {}
    for name in ORDER:
        objs = [o for p, o in PARTS if p == name]
        if not objs:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        o.name = name
        o.data.name = name
        out[name] = o
    return out


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def bounds(objs):
    pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def uv_islands(me):
    """Caras unidas por vertice y UV iguales -> lista de (es_rotulo, [loops])."""
    layer = me.uv_layers["atlas"]
    parent = {}

    def find(i):
        while parent.setdefault(i, i) != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    seen = {}
    for p in me.polygons:
        for li in p.loop_indices:
            uv = layer.data[li].uv
            key = (me.loops[li].vertex_index, round(uv.x, 4), round(uv.y, 4))
            parent[find(p.index)] = find(seen.setdefault(key, p.index))
    out = {}
    for p in me.polygons:
        e = out.setdefault(find(p.index), [False, []])
        e[0] = e[0] or bool(me.materials[p.material_index]["decal"])
        e[1].extend(p.loop_indices)
    return list(out.values())


def pack(objs, size):
    """Empaque propio por filas (cajas sin encimarse). Los rotulos reciben 2.2 veces mas pixeles."""
    boxes = []
    for o in objs:
        layer = o.data.uv_layers["atlas"]
        for is_decal, loops in uv_islands(o.data):
            pts = [Vector(layer.data[i].uv) for i in loops]
            lo = Vector((min(p.x for p in pts), min(p.y for p in pts)))
            hi = Vector((max(p.x for p in pts), max(p.y for p in pts)))
            k = 2.2 if is_decal else 1.0
            w, h = (hi - lo) * k
            turn = h > w
            boxes.append((min(w, h) if turn else h, max(w, h) if turn else w, layer, loops, lo, k, turn, h))
    boxes.sort(key=lambda b: -b[0])
    gap = 7.0 / size  # mas del doble del margen del horneado: una pieza no pinta sobre otra

    def place(scale):
        x = y = row = 0.0
        spots = []
        for b in boxes:
            h, w = b[0] * scale + gap, b[1] * scale + gap
            if x + w > 1.0:
                x, y, row = 0.0, y + row, 0.0
            if w > 1.0 or y + h > 1.0:
                return None
            spots.append((x + gap / 2, y + gap / 2))
            x, row = x + w, max(row, h)
        return spots

    lo_s, hi_s = 0.0, 40.0
    for _ in range(40):
        mid = (lo_s + hi_s) / 2
        lo_s, hi_s = (mid, hi_s) if place(mid) else (lo_s, mid)
    for (bh, bw, layer, loops, lo, k, turn, h0), (x, y) in zip(boxes, place(lo_s)):
        for i in loops:
            q = (Vector(layer.data[i].uv) - lo) * k
            if turn:
                q = Vector((h0 - q.y, q.x))
            layer.data[i].uv = Vector((x, y)) + q * lo_s
    print("UV escala", round(lo_s, 4), "islas", len(boxes))


def unwrap(objs, size):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        layer = o.data.uv_layers.new(name="atlas")
        o.data.uv_layers.active = layer
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=R(62), island_margin=0.002)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    pack(objs, size)


def bake(objs, name, size):
    s = bpy.context.scene
    s.cycles.samples = 6
    s.cycles.use_denoising = False
    img = bpy.data.images.new(name, size, size, alpha=False)
    mats = {m for o in objs for m in o.data.materials}
    for m in mats:
        nt = m.node_tree
        out = nt.nodes[m["out"]]
        nt.links.new(nt.nodes[m["em"]].outputs[0], out.inputs["Surface"])
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        nt.nodes.active = t
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.bake(type="EMIT", margin=3, use_clear=True)
    path = os.path.join(DEST, name + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def final_material(objs, name, img):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Roughness"].default_value = 0.65
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    for o in objs:
        me = o.data
        me.uv_layers.remove(me.uv_layers["art"])
        me.materials.clear()
        me.materials.append(m)
        for p in me.polygons:
            p.material_index = 0


def rblx(lo, hi):
    """Caja de Blender -> Center y Size en ejes de Roblox (-x, z, y)."""
    c, s = (lo + hi) / 2, hi - lo
    r = lambda *v: [round(x, 4) + 0.0 for x in v]
    return {"Center": r(-c.x, c.z, c.y), "Size": r(s.x, s.z, s.y)}


def export(pieces, name):
    info = {"Pieces": [dict(Name=n, Triangles=tris(o), **rblx(*bounds([o]))) for n, o in pieces.items()]}
    info["Bounds"] = rblx(*bounds(list(pieces.values())))
    with open(os.path.join(DEST, name + ".json"), "w", newline="\n") as f:
        json.dump(info, f, indent=1)
    turn = Matrix.Rotation(R(180), 4, "Z")  # glTF (x, z, -y) queda igual a Roblox (-x, z, y)
    for o in pieces.values():
        o.data.transform(turn)
    bpy.ops.object.select_all(action="DESELECT")
    for o in pieces.values():
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(DEST, name + ".glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_apply=True)


def shoot(objs, name, views):
    s = bpy.context.scene
    s.cycles.samples = 24
    s.cycles.use_denoising = True
    s.render.resolution_x = s.render.resolution_y = 500
    w = bpy.data.worlds.new("w")
    s.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.16, 0.16, 0.18, 1)
    bg.inputs[1].default_value = 1.0
    lo, hi = bounds(objs)
    c = (lo + hi) / 2
    big = max(hi - lo)
    for loc, e, col in (((-0.9, -1.3, 1.0), 62, (1, 0.95, 0.86)), ((1.4, -0.7, 0.3), 20, (0.82, 0.9, 1)), ((0.3, 0.9, 1.2), 30, (1, 0.9, 0.75))):
        l = bpy.data.lights.new("a", "AREA")
        l.energy = e * big * big
        l.size = big * 0.7
        l.color = col
        o = link(bpy.data.objects.new("a", l))
        o.location = c + Vector(loc) * big * 1.25
        o.rotation_euler = (c - o.location).to_track_quat("-Z", "Y").to_euler()
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    co = link(bpy.data.objects.new("c", cam))
    s.camera = co
    pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    for tag, yaw, tilt in views:
        d = Vector((math.sin(R(yaw)) * math.cos(R(tilt)), -math.cos(R(yaw)) * math.cos(R(tilt)), math.sin(R(tilt))))
        q = (-d).to_track_quat("-Z", "Y")
        inv = q.to_matrix().transposed()
        L = [inv @ p for p in pts]
        a = [min(p[i] for p in L) for i in range(3)]
        b = [max(p[i] for p in L) for i in range(3)]
        cc = q.to_matrix() @ Vector(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2))
        cam.ortho_scale = max(b[0] - a[0], b[1] - a[1]) * 1.08
        co.location = cc + d * 40
        co.rotation_euler = q.to_euler()
        s.render.filepath = os.path.join(OUT, "%s_%s.png" % (name, tag))
        bpy.ops.render.render(write_still=True)


def spread(pieces):
    for i, o in enumerate(pieces.values()):
        o.data.transform(Matrix.Translation(((i - 1.5) * 0.75, 0, 0)))


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not args or args[0] not in PROPS:
        raise SystemExit("uso: -- " + "|".join(PROPS) + " [preview]")
    name, preview = args[0], "preview" in args[1:]
    mkart, build, size, limit = PROPS[name]
    arts = mkart()
    reset()
    build(arts)
    fix_label_uv()
    pieces = join_pieces()
    total = 0
    for n, o in pieces.items():
        total += tris(o)
        print("TRIS", n, tris(o))
    print("TRIS total", total)
    if name == "DrinksFridge":
        over = [n for n, o in pieces.items() if tris(o) > limit]
        spread(pieces)
    else:
        over = [name] if total > limit else []
    if over:
        raise SystemExit("MAL: pasa el limite de triangulos: " + ", ".join(over))
    lo, hi = bounds(list(pieces.values()))
    print("BOUNDS", tuple(round(v, 3) for v in lo), tuple(round(v, 3) for v in hi))
    views = [("34", 30, 14), ("front", 0, 4)]
    if preview:
        shoot(list(pieces.values()), name + "_preview", views)
        return
    objs = list(pieces.values())
    unwrap(objs, size)
    img = bake(objs, name, size)
    final_material(objs, name, img)
    export(pieces, name)
    # la prueba de verdad: volver a abrir el GLB y mirarlo
    reset()
    bpy.ops.import_scene.gltf(filepath=os.path.join(DEST, name + ".glb"))
    got = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.context.view_layer.update()
    for o in got:
        o.data.transform(Matrix.Rotation(R(180), 4, "Z") @ o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
    print("GLB", sorted(o.name for o in got))
    shoot(got, name, views)
    print("OK", name)


if __name__ == "__main__":
    main()
