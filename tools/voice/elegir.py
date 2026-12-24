# De las tomas de voice/tomas/ deja en voice/bruto/ la que mejor se entiende (transcribe cada una y la compara con el texto).
# Necesita faster-whisper:  python elegir.py
import sys, os, re, glob, shutil, difflib, unicodedata
sys.stdout.reconfigure(encoding='utf8', line_buffering=True)
D = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, D)
from nuevas import LINES
from faster_whisper import WhisperModel
m = WhisperModel('base', device='cpu', compute_type='int8', cpu_threads=4)
norm = lambda s: re.sub(r'[^a-z0-9]', '', ''.join(c for c in unicodedata.normalize('NFD', re.sub(r'\[.*?\]', '', s).lower()) if not unicodedata.combining(c)))
def score(f, lang, text):
    h = ' '.join(x.text.strip() for x in m.transcribe(f, language=lang, beam_size=5)[0]); return difflib.SequenceMatcher(None, norm(text), norm(h)).ratio(), h
best = {}
for f in sorted(glob.glob(os.path.join(D, 'voice', 'tomas', '*@*.wav'))):
    lang, lid = os.path.basename(f).split('@')[0].split('_', 1); text = next(l for l in LINES if l[0] == lid)[2 if lang == 'en' else 3]
    r, h = score(f, lang, text); key = (lang, lid, text); best[key] = max(best.get(key, (0, '', '')), (r, h, f))
for (lang, lid, text), (r, h, f) in best.items():
    cur = os.path.join(D, 'voice', 'bruto', '%s_%s.wav' % (lang, lid)); r0, h0 = score(cur, lang, text)
    if r > r0: shutil.copy(f, cur)
    print('%s %s  antes %.2f (%s)  ->  %s %.2f (%s)' % (lang, lid, r0, h0, 'cambia' if r > r0 else 'se queda', r, h))
