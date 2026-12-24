# Baja los audios de fuentes.json a tools/sound/raw (no se suben al repo). Uso: python bajar.py
import json, os, urllib.request
from concurrent.futures import ThreadPoolExecutor
D = os.path.dirname(os.path.abspath(__file__)); F = json.load(open(os.path.join(D, 'fuentes.json'), encoding='utf8'))
def get(kv):
    k, (u, _) = kv; p = os.path.join(D, 'raw', k + os.path.splitext(u)[1])
    if os.path.exists(p) and os.path.getsize(p) > 5000: return k, 'ya'
    try:
        b = urllib.request.urlopen(urllib.request.Request(u, headers={'User-Agent': 'Mozilla/5.0'}), timeout=50).read()
        open(p, 'wb').write(b); return k, len(b) // 1024
    except Exception as e: return k, 'ERROR %s' % e
os.makedirs(os.path.join(D, 'raw'), exist_ok=True)
with ThreadPoolExecutor(8) as ex:
    for k, r in ex.map(get, F.items()): print(k, r, end=' | ')
