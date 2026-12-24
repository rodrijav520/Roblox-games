# Limpia las voces nuevas (silencios de las puntas, tono y ritmo de cada hablante, volumen parejo) y las junta en audios
# largos para gastar pocas subidas. Escribe tools/sound/out/VozN_<idioma>.ogg (N = 4 en adelante: los tres primeros de cada
# idioma son las grabaciones de antes) y voice/manifest_nuevas.json. Despues de subirlos: python ids.py
#   python juntar.py
import subprocess, json, os, sys, numpy as np
D = os.path.dirname(os.path.abspath(__file__)); V = os.path.join(D, 'voice'); OUT = os.path.join(D, '..', 'sound', 'out'); SR = 44100
sys.path.insert(0, D)
from nuevas import CAST, LINES
GAP, MAX = .2, 415
def ff(*a, inp=None): return subprocess.run(['ffmpeg', '-v', 'error', '-y', *a], input=inp, capture_output=True, check=True).stdout
FX = {      # retoques: hueca (Copycats), muy grave (Tomas), cerca y con aire (susurros)
    'hollow': 'highpass=f=170,aecho=.8:.55:23|37:.32|.22',
    'deep': 'bass=g=5:f=110,aecho=.85:.5:41|67:.28|.18',
    'whisper': 'highpass=f=190,treble=g=3:f=5200,aecho=.85:.45:29|53:.25|.16',
}
def clean(src, st=0, sp=1.0, fx=None):
    """Voz lista: sin silencio en las puntas, con su tono (el ritmo no cambia al cambiar el tono) y a -16 LUFS."""
    k = 2 ** (st / 12); tempo = sp / k
    af = ['silenceremove=start_periods=1:start_threshold=-42dB:start_silence=0.03,areverse,silenceremove=start_periods=1:start_threshold=-42dB:start_silence=0.06,areverse']
    if st: af.append('aresample=%d,asetrate=%d,aresample=%d' % (SR, round(SR * k), SR))
    if abs(tempo - 1) > .005: af.append('atempo=%.4f' % tempo)
    if fx: af.append(FX[fx])
    af.append('loudnorm=I=-16:TP=-1.5:LRA=9')
    x = np.frombuffer(ff('-i', src, '-af', ','.join(af), '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'), np.float32).copy()
    n = int(.008 * SR); x[:n] *= np.linspace(0, 1, n); x[-n * 4:] *= np.linspace(1, 0, n * 4); return x
if __name__ == '__main__':
    man, faltan = {}, []
    for lang in ('en', 'es'):
        clips = [('A_R%d' % i, p, {}) for i in range(9) for p in [os.path.join(V, 'nuevas', '%s_A_R%d.wav' % (lang, i))] if os.path.exists(p)]
        if len(clips) < 9: faltan.append(lang + ' carta de reglas')
        for l in LINES:
            c = CAST[l[1]]; p = os.path.join(V, 'bruto', '%s_%s.wav' % (lang, l[0]))
            if os.path.exists(p): clips.append((l[0], p, dict(st=c['st'][0 if lang == 'en' else 1], sp=c['sp'], fx=c.get('fx'))))
            else: faltan.append(lang + ' ' + l[0])
        # Las grabaciones no estan en el repo: en otra PC faltarian, y ids.py las borraria del juego sin avisar
        if faltan and '--sin' not in sys.argv: sys.exit('Faltan grabaciones (para seguir sin ellas: --sin): ' + ', '.join(faltan))
        n, t, buf = 4, 0.0, []
        def flush():
            x = np.concatenate(buf); f = os.path.join(OUT, 'Voz%d_%s.ogg' % (n, lang))
            ff('-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-q:a', '5', f, inp=x.astype(np.float32).tobytes()); print(os.path.basename(f), round(len(x) / SR), 's', os.path.getsize(f) // 1024, 'KB')
        # Tres audios por idioma (carta y narracion, vecinos, Copycats): si Roblox rechaza uno, los otros siguen sonando
        kind = lambda lid: {'N': 1, 'C': 2}.get(lid[0], 0)
        clips.sort(key=lambda c: kind(c[0])); last = 0
        for lid, p, o in clips:
            x = clean(p, **o)
            if kind(lid) != last or t + len(x) / SR > MAX: flush(); n += 1; t, buf = 0.0, []
            last = kind(lid)
            man.setdefault(lid, {})[lang] = {'s': n, 't': round(t, 3), 'd': round(len(x) / SR, 3)}
            g = np.zeros(int(GAP * SR), np.float32); buf += [x, g]; t += (len(x) + len(g)) / SR
        flush()
    json.dump(man, open(os.path.join(V, 'manifest_nuevas.json'), 'w'), indent=0)
    print(len(man), 'frases;', 'faltan ' + ', '.join(faltan) if faltan else 'no falta ninguna')
