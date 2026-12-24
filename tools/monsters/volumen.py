# Dice si alguna pieza de un GLB tiene las caras hacia adentro (se ve hueca en Roblox, y casi parece normal).
#   python tools/monsters/volumen.py docs/modelos/Pete.glb ...      sale con error si encuentra una al reves
import json, struct, sys
import numpy as np
KIND = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
bad = 0
for p in sys.argv[1:]:
    b = open(p, 'rb').read(); n = struct.unpack('<I', b[12:16])[0]; g = json.loads(b[20:20 + n]); data = b[28 + n:]
    def acc(i, w):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; t = np.dtype(KIND[a['componentType']]); o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        step = v.get('byteStride') or t.itemsize * w; raw = np.frombuffer(data, np.uint8, step * (a['count'] - 1) + t.itemsize * w, o)
        return np.stack([raw[k * step:k * step + t.itemsize * w] for k in range(a['count'])]).copy().view(t).reshape(-1, w)
    rows = []
    for m in g['meshes']:
        vol = area = 0.0; edges = {}
        for q in m['primitives']:
            v = acc(q['attributes']['POSITION'], 3).astype(float); f = acc(q['indices'], 1).reshape(-1, 3); a, c, d = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
            x = np.cross(c - a, d - a); vol += float((a * np.cross(c, d)).sum() / 6); area += float(np.linalg.norm(x, axis=1).sum() / 2)
            _, w = np.unique(np.round(v, 4), axis=0, return_inverse=True); w = w.reshape(-1)[f]      # une los vertices partidos por la textura
            for i, j in ((0, 1), (1, 2), (2, 0)):
                for e in np.sort(w[:, [i, j]], axis=1).tolist(): edges[tuple(e)] = edges.get(tuple(e), 0) + 1
        rows.append((m.get('name', '?'), vol, area, sum(c == 1 for c in edges.values()) / max(1, len(edges))))
    # solo tiene volumen lo que esta cerrado: a tiras y laminas abiertas (pelo, bigotes) no se les puede medir asi
    out = [r for r in rows if r[3] < .05 and r[1] < 0]; thin = [r[0] for r in rows if r[3] >= .05]
    bad += len(out); print(p, len(rows), 'piezas,', 'AL REVES: ' + ', '.join('%s %.3f' % r[:2] for r in out) if out else 'bien', '| abiertas, sin medir: ' + ', '.join(thin) if thin else '')
sys.exit(1 if bad else 0)
