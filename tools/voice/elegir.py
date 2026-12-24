# De las tomas de voice/tomas/ deja en voice/bruto/ la mas viva entre las que se entienden: transcribe cada una y la compara con el
# texto, y mide cuanto sube y baja la voz (una voz plana suena a robot). Las grabaciones de antes andan en 4.4 semitonos.
# Necesita faster-whisper:  python elegir.py
import sys, os, re, glob, shutil, difflib, unicodedata, subprocess
import numpy as np
sys.stdout.reconfigure(encoding='utf8', line_buffering=True)
D = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, D)
from nuevas import LINES
from faster_whisper import WhisperModel
m = WhisperModel('base', device='cpu', compute_type='int8', cpu_threads=4)
norm = lambda s: re.sub(r'[^a-z0-9]', '', ''.join(c for c in unicodedata.normalize('NFD', re.sub(r'\[.*?\]', '', s).lower()) if not unicodedata.combining(c)))
def score(f, lang, text):
    h = ' '.join(x.text.strip() for x in m.transcribe(f, language=lang, beam_size=3)[0]); return difflib.SequenceMatcher(None, norm(text), norm(h)).ratio(), h
def alive(f):
    """Variacion del tono en semitonos (autocorrelacion por ventanas de 40 ms) y duracion."""
    x = np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-i', f, '-ac', '1', '-ar', '16000', '-f', 'f32le', '-'], capture_output=True, check=True).stdout, np.float32)
    f0, top = [], np.sqrt(np.mean(x ** 2)) * .5
    for i in range(0, len(x) - 1024, 256):
        w = x[i:i + 1024] * np.hanning(1024)
        if np.sqrt(np.mean(w ** 2)) < top * .6: continue
        a = np.fft.irfft(np.abs(np.fft.rfft(w, 2048)) ** 2)[:1024]; lo, hi = 16000 // 440, 16000 // 70; k = lo + int(np.argmax(a[lo:hi]))
        if a[k] > .45 * a[0]: f0.append(16000 / k)
    if len(f0) < 8: return 0, len(x) / 16000
    s = 12 * np.log2(np.array(f0) / np.median(f0)); s = s[np.abs(s) < 11]; return float(np.std(s)), len(x) / 16000
groups = {}
for f in sorted(glob.glob(os.path.join(D, 'voice', 'tomas', '*@*.wav'))):
    lang, lid = os.path.basename(f).split('@')[0].split('_', 1); groups.setdefault((lang, lid), []).append(f)
tot = {}
for (lang, lid), files in groups.items():
    line = next(l for l in LINES if l[0] == lid); text = line[2 if lang == 'en' else 3]; words = len(text.split())
    rows = []
    for f in files:
        r, h = score(f, lang, text); v, d = alive(f)
        if d > 1.2 + words * .75: r *= .5       # se alargo: repite o divaga
        rows.append((r, v, f, h))
    best = max(r for r, *_ in rows); good = [x for x in rows if x[0] >= min(.9, best - .04)]
    pick = max(good, key=lambda x: x[0] * 1.5 + min(x[1], 5.0) * .28)
    shutil.copy(pick[2], os.path.join(D, 'voice', 'bruto', '%s_%s.wav' % (lang, lid))); tot.setdefault(lang, []).append(pick[:2])
    if pick[0] < .8: print('REVISAR %s %s %.2f | %s | %s' % (lang, lid, pick[0], text, pick[3]))
for l, v in tot.items(): v = np.array(v); print(l, len(v), 'frases: se entienden %.2f, variacion %.2f semitonos' % tuple(v.mean(0)))
