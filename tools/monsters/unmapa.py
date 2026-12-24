# Deja cada criatura con un solo mapa: pinta el relieve (cavidades y filos del mapa de normales) dentro del color y quita los
# otros dos. Con tres mapas Roblox depende de armar un paquete que a veces no llega, y el monstruo salia blanco. Ademas pesa la
# tercera parte en memoria.   python unmapa.py Tomas Pete Carla Dog Cat yard/YardGround yard/YardWalls     (despues de monsters.py y antes de subir)
import io, json, os, struct, sys
import numpy as np
from PIL import Image
D = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'docs', 'modelos'))
FUERZA = {'Tomas': (1.15, .8), 'Pete': (1.1, 1.0), 'Carla': (1.3, 1.1), 'Dog': (.7, 1.0), 'Cat': (.7, 1.0),
          'YardGround': (.9, 1.0), 'YardWalls': (.9, 1.0)}     # relieve, brillo general

def blur(a, r):
    if not r: return a
    t = np.arange(-3 * r, 3 * r + 1); k = np.exp(-t * t / (2.0 * r * r)); k /= k.sum()
    for ax in (0, 1):
        b = np.pad(a, [(3 * r, 3 * r) if x == ax else (0, 0) for x in (0, 1)], 'edge'); out = np.zeros_like(a)
        for i, w in enumerate(k): out += w * (b[i:i + a.shape[0]] if ax == 0 else b[:, i:i + a.shape[1]])
        a = out
    return a

def pintar(color, normal, k, luz):
    c = (np.asarray(color.convert('RGB'), np.float32) / 255) ** 2.2
    n = np.asarray(normal.convert('RGB').resize(color.size), np.float32) / 127.5 - 1
    rel = np.zeros(n.shape[:2], np.float32)
    for r, w in ((0, .35), (2, .8), (6, 1.6)):       # poros, arrugas y musculos
        x, y = blur(n[..., 0], r), blur(n[..., 1], r)
        rel += w * (np.gradient(x, axis=1) - np.gradient(y, axis=0))
    rel /= max(1e-6, np.percentile(np.abs(rel), 97))
    rel = np.clip(rel, -1.4, 1.4) * k
    f = np.where(rel < 0, np.exp(rel * .9), 1 + rel * .75)[..., None]
    out = c * f * luz + np.clip(rel, 0, None)[..., None] * .012        # filos apenas claros: se leen aun en negro
    return Image.fromarray((np.clip(out, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8))

for name in sys.argv[1:]:
    p = os.path.join(D, name + '.glb'); b = open(p, 'rb').read(); jl = struct.unpack('<I', b[12:16])[0]
    g = json.loads(b[20:20 + jl]); bin_ = b[28 + jl:]; views = g['bufferViews']
    if not any('normalTexture' in m for m in g['materials']): print(name, 'ya tiene un solo mapa'); continue
    data = [bin_[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']] for v in views]
    img = lambda tex: g['images'][g['textures'][tex['index']]['source']]
    drop = set()
    for m in g['materials']:
        if 'normalTexture' not in m: continue
        pb = m['pbrMetallicRoughness']; ci, ni = img(pb['baseColorTexture']), img(m['normalTexture'])
        out = pintar(Image.open(io.BytesIO(data[ci['bufferView']])), Image.open(io.BytesIO(data[ni['bufferView']])), *FUERZA[os.path.basename(name)])
        f = io.BytesIO(); out.save(f, 'JPEG', quality=92, subsampling=0); data[ci['bufferView']] = f.getvalue()
        drop |= {ni['bufferView'], img(pb['metallicRoughnessTexture'])['bufferView']}
        m.pop('normalTexture'); pb.pop('metallicRoughnessTexture'); pb['metallicFactor'] = 0; pb['roughnessFactor'] = .7
        out.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out', '%s_%s_un.jpg' % (os.path.basename(name), m['name'].split('_')[-1])))
    keep = [i for i, im in enumerate(g['images']) if im['bufferView'] not in drop]; tk = [i for i, t in enumerate(g['textures']) if t['source'] in keep]
    g['images'] = [g['images'][i] for i in keep]; g['textures'] = [dict(g['textures'][i], source=keep.index(g['textures'][i]['source'])) for i in tk]
    for m in g['materials']:
        t = m.get('pbrMetallicRoughness', {}).get('baseColorTexture')
        if t: t['index'] = tk.index(t['index'])
    order = [i for i in range(len(views)) if i not in drop]; new, off, blob = [], 0, b''
    for i in order:
        d = data[i]; new.append(dict(views[i], byteOffset=off, byteLength=len(d))); d += b'\0' * (-len(d) % 4); blob += d; off += len(d)
    for a in g['accessors']: a['bufferView'] = order.index(a['bufferView'])
    for im in g['images']: im['bufferView'] = order.index(im['bufferView'])
    g['bufferViews'] = new; g['buffers'][0]['byteLength'] = len(blob)
    j = json.dumps(g, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
    open(p, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(j) + len(blob)) + struct.pack('<I4s', len(j), b'JSON') + j + struct.pack('<I4s', len(blob), b'BIN\0') + blob)
    print(name, len(b) // 1024, 'KB ->', os.path.getsize(p) // 1024, 'KB', len(g['images']), 'mapas')
