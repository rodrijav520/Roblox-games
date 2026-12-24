# Arma los audios del juego a partir de tools/sound/raw. Salida en tools/sound/out:
#   musica y bucles, uno por archivo, y todos los efectos cortos juntos en sfx.ogg (regiones.json dice donde esta cada uno;
#   asi se gasta una sola subida). Todo a -15 LUFS la musica y con el pico de cada efecto a -3 dB. Uso: python armar.py
import subprocess, json, os, glob, numpy as np
D = os.path.dirname(os.path.abspath(__file__)); RAW = os.path.join(D, 'raw'); OUT = os.path.join(D, 'out'); os.makedirs(OUT, exist_ok=True)
KIT = os.path.expanduser('~/claude-setup/sound-kit'); SR = 44100
def ff(*a, inp=None): return subprocess.run(['ffmpeg', '-v', 'error', '-y', *a], input=inp, capture_output=True, check=True).stdout
def src(n): return n if os.path.isabs(n) else glob.glob(os.path.join(RAW, n + '.*'))[0]
def cut(n, a=0, b=None, af='anull'):
    """Trozo mono de a a b segundos con un filtro de ffmpeg."""
    t = ['-ss', str(a)] + (['-t', str(b - a)] if b else [])
    return np.frombuffer(ff(*t, '-i', src(n), '-ac', '1', '-ar', str(SR), '-af', af, '-f', 'f32le', '-'), np.float32).copy()
def pitch(st): return 'asetrate=%d,aresample=%d' % (SR * 2 ** (st / 12), SR)      # baja o sube con el tiempo
def fade(x, i=.004, o=.06):
    a, b = int(i * SR), int(o * SR); x = x.copy(); x[:a] *= np.linspace(0, 1, a); x[-b:] *= np.linspace(1, 0, b) ** 1.5; return x
def peak(x, db=-3): return x / max(1e-6, np.abs(x).max()) * 10 ** (db / 20)
def place(total, *parts):
    y = np.zeros(int(total * SR), np.float32)
    for t, x in parts:
        i = int(t * SR); n = min(len(x), len(y) - i); y[i:i + n] += x[:n]
    return y
wav = lambda x: x.astype(np.float32).tobytes()
def save(name, x, lufs=None, ch=1, q='4'):
    af = ['-af', 'loudnorm=I=%s:TP=-1.5:LRA=11,aresample=%d' % (lufs, SR)] if lufs else []
    ff('-f', 'f32le', '-ar', str(SR), '-ac', str(ch), '-i', '-', *af, '-c:a', 'libvorbis', '-q:a', q, os.path.join(OUT, name + '.ogg'), inp=wav(x))
    print('%-14s %6.1f s %5d KB' % (name, len(x) / SR / ch, os.path.getsize(os.path.join(OUT, name + '.ogg')) // 1024))
def stereo(n, a, b, af='anull'):
    return np.frombuffer(ff('-ss', str(a), '-t', str(b - a), '-i', src(n), '-ac', '2', '-ar', str(SR), '-af', af, '-f', 'f32le', '-'), np.float32).copy().reshape(-1, 2)
def loop(x, xf=.05):
    """Une el final con el principio: los ultimos xf segundos se funden sobre los primeros."""
    n = int(xf * SR); w = np.linspace(0, 1, n)[:, None] if x.ndim > 1 else np.linspace(0, 1, n)
    y = x[:-n].copy(); y[:n] = y[:n] * np.sqrt(w) + x[-n:] * np.sqrt(1 - w); return y

# ---------------- musica y bucles (python armar.py sfx se los salta)
import sys
if 'sfx' in sys.argv: save = lambda n, *a, _s=save, **k: _s(n, *a, **k) if n == 'Sfx' else None
bar = lambda bpm: 240 / bpm
save('ChaseTomas', loop(stereo('chase_pulse_faster', 0, 60 * bar(165) + .05)).ravel(), -15, 2)
dr = stereo('drone', 20, 20 + 60 * bar(168) * 2 ** (2 / 12) + .5)
wz = stereo('scheming_weasel', 0, 60 * bar(168), 'asetrate=%d,aresample=%d' % (SR * 2 ** (-2 / 12), SR))[:]   # dos semitonos mas grave: menos caricatura
n = min(len(wz), len(dr)); wz, dr = wz[:n], dr[:n]
save('ChasePete', loop(wz / np.abs(wz).max() * .75 + dr / np.abs(dr).max() * .30, .02).ravel(), -15, 2)
save('ChaseCarla', loop(stereo('malicious', 64 * bar(140), 96 * bar(140) + .05)).ravel(), -15, 2)
save('Lurk', loop(stereo('creepyloop', 0, 58.8), .4).ravel(), -17, 2)
save('IntroMusic', fade(cut('dark_intro', 0, 78), .01, 3), -16)
save('EndingMusic', fade(cut('end_of_hope', 1.8, 84), .01, 4), -17)
save('Drone', loop(cut('drone', 0, 118), 3), -20, q='3')
save('RoomTone', loop(cut('closed_store', 2, 32), 1.5), -24, q='3')
save('NeonHum', loop(cut('neon', 10, 22), .5), -22, q='3')
save('YardWind', loop(cut('wind_loop', 0, 23.8), .8), -20, q='3')

# ---------------- efectos cortos, todos en un archivo
S = {}
for i, (a, b) in enumerate(((.75, 2.9), (3.1, 5.0), (5.2, 7.2))): S['Stinger%d' % (i + 1)] = fade(cut('stinger4', a, b), .004, .4)
S['StingerLong'] = fade(cut('stinger4', 7.3, 10.2), .004, .6)
S['Scare'] = fade(cut('surprise', 0, 4.6), .002, 1.4)
one = fade(cut('wood_knock', .752, .99), .001, .08)
S['Knock3'] = place(2.0, (0, one), (.46, one * .92), (.95, one))
S['KnockDoor'] = fade(cut('wood_knock2', .455, 1.86), .001, .1)
S['MetalKnock'] = fade(cut('metal_bang', .1, 1.35), .001, .35)
S['MetalPound'] = fade(cut('metal_bang', .1, 3.95), .001, .2)
S['ShutterSlide'] = fade(cut('shutter_short', .45, 2.6), .03, .2)
S['GlassTap'] = fade(cut('glass_tap', 0, 1.3), .001, .1)
S['GlassShatter'] = fade(cut('glass_break', .325, 1.4), .001, .3)
S['TomasBreath'] = fade(cut('breath_2', .5, 5.2, pitch(-4)), .15, .5)
S['PlayerBreath'] = fade(cut('breath_heavy', 7.0, 12.25), .02, .15)
S['CarlaChatter'] = fade(cut('spider_chatter', .2, 5.8, 'highpass=f=250'), .02, .3)
bug = fade(cut('bug_crawl', .08, 2.15), .02, .1); S['SpiderSteps'] = place(4.1, (0, bug), (1.98, bug * .95))
S['PeteLaugh'] = fade(cut('gremlin', .5, 1.75, pitch(-3)), .01, .15)
S['BagMove'] = fade(cut('bag', 1.0, 3.1), .02, .25)
S['BinOpen'] = fade(cut('bin_lid', 1.97, 3.2), .002, .4); S['BinClose'] = fade(cut('bin_lid', 3.66, 4.05), .002, .1)
S['PaperTear'] = fade(cut('paper', .35, 2.35), .02, .2)
S['ShopBell'] = fade(cut('shop_bell', .28, 2.1), .001, .6)
S['CarPass'] = fade(cut('car_pass', 0, 5.6), .2, .5)
S['WhisperNear'] = fade(cut('whisper', .55, 3.75), .1, .3)
S['TapeIn'] = None
S['CanRoll'] = fade(cut('can_roll', 0, 3.8), .01, .3)
for i in range(3): S['Step%d' % (i + 1)] = fade(cut(os.path.join(RAW, 'kenney', 'footstep_concrete_00%d.ogg' % i)), .001, .03)
hs = lambda a: fade(cut('heavy_steps', a, a + 1.0, 'highpass=f=30,lowpass=f=900'), .003, .55)
for i, a in enumerate((1.27, 3.92, 7.85)): S['HeavyStep%d' % (i + 1)] = hs(a)
S['Zap'] = fade(cut(glob.glob(os.path.join(KIT, 'glitch/fs-347698*.wav'))[0], 0, 1.2), .001, .1)
if __name__ == '__main__':
    x = cut('cassette'); e = np.abs(x[:len(x) // 441 * 441]).reshape(-1, 441).max(1); on = [i / 100 for i in range(1, len(e)) if e[i] > .25 * e.max() and e[max(0, i - 12):i].max() < .2 * e.max()]
    print('golpes del casete:', on)
    a = on[0] if on else 0; S['TapeIn'] = fade(cut('cassette', max(0, a - .02), a + .75), .002, .2)
    y, R, t = [], {}, 0
    for k, x in S.items():
        x = peak(x); R[k] = [round(t, 3), round(len(x) / SR, 3)]; y += [x, np.zeros(int(.25 * SR), np.float32)]; t += len(x) / SR + int(.25 * SR) / SR
    save('Sfx', np.concatenate(y), q='5'); json.dump(R, open(os.path.join(OUT, 'regiones.json'), 'w'), indent=1); print(R)
