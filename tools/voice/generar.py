# Genera las voces de nuevas.py con Chatterbox Multilingual en la tarjeta grafica (cabe en 4 GB). Se corre con el Python de su
# propio entorno (ver README de tools/voice):
#   .venv/Scripts/python.exe generar.py <en|es> <carpeta de pesos> <carpeta de referencias> [ids...]
# Deja voice/bruto/<idioma>_<id>.wav; los que ya existen no se repiten. Si una frase no se entiende: TOMAS=4 generar.py es . . <id>
# hace cuatro tomas en voice/tomas/ y elegir.py se queda con la que mejor se entiende.
import sys, os, time, json, warnings; warnings.filterwarnings('ignore')
import torch, soundfile as sf
from pathlib import Path
from chatterbox.mtl_tts import ChatterboxMultilingualTTS as CB, Conditionals
from chatterbox.models.t3 import T3
from chatterbox.models.t3.modules.t3_config import T3Config
from chatterbox.models.s3gen import S3Gen
from chatterbox.models.voice_encoder import VoiceEncoder
from chatterbox.models.tokenizers import MTLTokenizer
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here)
from nuevas import CAST, LINES
lang, W, REF, only = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4:]
OUT = os.path.join(here, 'voice', 'bruto'); os.makedirs(OUT, exist_ok=True); dev = 'cuda'
TOMAS = int(os.environ.get('TOMAS', 0))
if TOMAS: OUT = os.path.join(here, 'voice', 'tomas'); os.makedirs(OUT, exist_ok=True)
name = lambda lid, k: '%s_%s%s.wav' % (lang, lid, '@%d' % k if TOMAS else '')
todo = [l for l in LINES if (not only or l[0] in only) and (not TOMAS or not os.path.exists(os.path.join(OUT, name(l[0], TOMAS - 1)))) and (TOMAS or not os.path.exists(os.path.join(OUT, name(l[0], 0))))]
todo.sort(key=lambda l: l[1])      # por hablante: la referencia se prepara una sola vez
if not todo: sys.exit(print('nada pendiente'))
t0 = time.time()
with torch.device(dev): t3 = T3(T3Config.multilingual())
t3.half(); own = t3.state_dict()
# Se lee pieza por pieza: abrir el archivo entero no cabe en la memoria de esta PC
KIND = {'F32': torch.float32, 'F16': torch.float16, 'BF16': torch.bfloat16, 'I64': torch.int64, 'I32': torch.int32, 'BOOL': torch.bool}
with open(W / ('t3_es_mx_latam.safetensors' if lang == 'es' else 't3_mtl23ls_v3.safetensors'), 'rb') as f:
    n = int.from_bytes(f.read(8), 'little'); head = json.loads(f.read(n)); head.pop('__metadata__', None)
    assert set(head) == set(own), sorted(set(head) ^ set(own))[:6]
    for k, h in sorted(head.items(), key=lambda kv: kv[1]['data_offsets'][0]):
        a, b = h['data_offsets']; f.seek(8 + n + a)
        own[k].copy_(torch.frombuffer(bytearray(f.read(b - a)), dtype=KIND[h['dtype']]).reshape(h['shape']))
t3.eval()
ve = VoiceEncoder(); ve.load_state_dict(torch.load(W / 've.pt', map_location=dev, weights_only=True)); ve.to(dev).eval()
with torch.device(dev): s3 = S3Gen()
falta = s3.load_state_dict(torch.load(W / 's3gen_v3.pt', map_location='cpu', weights_only=True), strict=False); s3.to(dev).eval()
assert not falta.unexpected_keys and all(k in ('tokenizer._mel_filters', 'tokenizer.window') for k in falta.missing_keys), falta      # esos dos se calculan solos
m = CB(t3, s3, ve, MTLTokenizer(str(W / 'grapheme_mtl_merged_expanded_v1.json')), dev, conds=None)
torch.cuda.empty_cache(); print('listo en %.0f s, %d MB en la tarjeta' % (time.time() - t0, torch.cuda.memory_allocated() // 2 ** 20), flush=True)
voz = None
for l in todo:
    lid, who, text = l[0], l[1], l[2 if lang == 'en' else 3]; c = CAST[who]; t1 = time.time()
    ex = l[4] if len(l) > 4 else c['ex']
    p = REF / (c[lang] + '_enhanced.wav')
    if not p.exists(): p = REF / (c[lang] + '.wav')
    if voz != who: m.prepare_conditionals(str(p), exaggeration=ex); voz = who
    for k in range(max(1, TOMAS)):
        t1 = time.time(); torch.manual_seed(7 + sum(map(ord, lid)) + 1000 * k)
        with torch.inference_mode(), torch.autocast('cuda', dtype=torch.float16):
            w = m.generate(text, language_id=lang, exaggeration=ex, cfg_weight=c['cfg'], temperature=.7 + .12 * k)
        x = w.squeeze().float().cpu().numpy(); sf.write(os.path.join(OUT, name(lid, k)), x, m.sr)
        print('%s %s %d %.1f s de voz en %.1f s' % (lang, lid, k, len(x) / m.sr, time.time() - t1), flush=True)
