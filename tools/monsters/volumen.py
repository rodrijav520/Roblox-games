# Dice si algo de un GLB tiene las caras hacia adentro (se ve hueco en Roblox, y casi parece normal).
#   python tools/monsters/volumen.py docs/modelos/Pete.glb ...      sale con error si encuentra algo al reves
# Cada pieza se separa en sus partes sueltas. A una parte cerrada se le mide el volumen con signo. Una lamina o un tubo abierto
# no tiene volumen: se avisa y esa se mira a ojo.
import json, struct, sys
import numpy as np
KIND = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
def parts(n, f):
    """Numero de parte suelta de cada triangulo."""
    tag = np.arange(n)
    while True:
        low = tag[f].min(1); new = tag.copy()
        for k in range(3): np.minimum.at(new, f[:, k], low)
        new = new[new]
        if (new == tag).all(): return tag[f[:, 0]]
        tag = new
bad = 0
for p in [a for a in sys.argv[1:] if a != '-v'] or sys.exit('Uso: python volumen.py archivo.glb ...'):
    b = open(p, 'rb').read(); n = struct.unpack('<I', b[12:16])[0]; g = json.loads(b[20:20 + n]); data = b[28 + n:]
    def acc(i, w):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; t = np.dtype(KIND[a['componentType']]); o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        step = v.get('byteStride') or t.itemsize * w; raw = np.frombuffer(data, np.uint8, step * (a['count'] - 1) + t.itemsize * w, o)
        return raw[np.arange(a['count'])[:, None] * step + np.arange(t.itemsize * w)].copy().view(t).reshape(-1, w)
    out, loose = [], []
    for m in g['meshes']:
        V, F, base = [], [], 0
        for q in m['primitives']:
            v = acc(q['attributes']['POSITION'], 3).astype(float); V.append(v); F.append(acc(q['indices'], 1).reshape(-1, 3).astype(int) + base); base += len(v)
        u, w = np.unique(np.round(np.concatenate(V), 4), axis=0, return_inverse=True); f = w.reshape(-1)[np.concatenate(F)]      # une los vertices partidos por la textura
        f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]; tag = parts(len(u), f); wrong = opened = total = 0; worst = 0.0; box = float(np.prod(np.ptp(u, axis=0) + 1e-6))
        for k in np.unique(tag):
            t = f[tag == k]; e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1); c = np.unique(e, axis=0, return_counts=True)[1]; total += 1
            if (c == 1).any(): opened += 1; continue
            x = u[t] - u[t[0, 0]]; vol = np.einsum('ij,ij->i', x[:, 0], np.cross(x[:, 1], x[:, 2])).sum() / 6
            if vol < 0: wrong += 1; worst = max(worst, -vol / box)
        if worst > .002: out.append('%s (%d de %d partes, %.1f%% de su caja)' % (m.get('name', '?'), wrong, total, worst * 100))      # menos que eso es un hueco interior o una esquirla
        if wrong and '-v' in sys.argv: print('   ', m.get('name'), wrong, 'partes negativas, la mayor %.5f%% de su caja' % (worst * 100))
        if opened: loose.append('%s (%d de %d)' % (m.get('name', '?'), opened, total))
    bad += len(out); print(p, len(g['meshes']), 'piezas:', 'AL REVES ' + ', '.join(out) if out else 'nada al reves', '| abiertas, mirarlas a ojo: ' + ', '.join(loose) if loose else '')
sys.exit(1 if bad else 0)
