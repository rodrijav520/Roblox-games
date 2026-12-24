# Baja el tamano de las texturas de un GLB ya convertido (unmapa.py). Las caras de los monstruos y el piso se quedan en 2048: se
# ven de cerca. Lo demas a 1024: la memoria de texturas es lo que mas ahoga a un celular.   python achicar.py Tomas yard/YardWalls ...
import io, json, os, struct, sys
from PIL import Image
D = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'docs', 'modelos'))
MAX = lambda n: 2048 if (n.endswith('_Head_color') or 'ground' in n.lower()) else 1024
for name in sys.argv[1:]:
    p = os.path.join(D, name + '.glb'); b = open(p, 'rb').read(); jl = struct.unpack('<I', b[12:16])[0]
    g = json.loads(b[20:20 + jl]); bin_ = b[28 + jl:]; V = g['bufferViews']
    data = [bin_[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']] for v in V]; log = []
    for im in g['images']:
        i = Image.open(io.BytesIO(data[im['bufferView']])); m = MAX(im.get('name', '')); s = i.size
        if max(s) > m:
            i = i.convert('RGB').resize((s[0] * m // max(s), s[1] * m // max(s)), Image.LANCZOS); f = io.BytesIO(); i.save(f, 'JPEG', quality=93, subsampling=0); data[im['bufferView']] = f.getvalue()
        log.append('%s %d->%d' % (im.get('name'), s[0], i.size[0]))
    off, blob = 0, b''
    for v, d in zip(V, data): v['byteOffset'], v['byteLength'] = off, len(d); d += b'\0' * (-len(d) % 4); blob += d; off += len(d)
    g['buffers'][0]['byteLength'] = len(blob); j = json.dumps(g, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
    open(p, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(j) + len(blob)) + struct.pack('<I4s', len(j), b'JSON') + j + struct.pack('<I4s', len(blob), b'BIN\0') + blob)
    print(name, '|'.join(log), len(b) // 1024, '->', os.path.getsize(p) // 1024, 'KB')
