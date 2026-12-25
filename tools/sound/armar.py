# Arma los audios del juego a partir de tools/sound/raw. Salida en tools/sound/out:
#   tres archivos: Sfx (efectos cortos), Bucles (ambientes) y Musica. regiones.json dice donde esta cada cosa. Asi se gastan
#   tres subidas y no treinta: Roblox limita cuantos audios se suben al mes. Todo a -15 LUFS la musica y con el pico de cada efecto a -3 dB. Uso: python armar.py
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
def save(name, x, ch=1, q='4'):
    ff('-f', 'f32le', '-ar', str(SR), '-ac', str(ch), '-i', '-', '-c:a', 'libvorbis', '-q:a', q, os.path.join(OUT, name + '.ogg'), inp=wav(x))
    print('%-10s %6.1f s %5d KB' % (name, len(x) / SR / ch, os.path.getsize(os.path.join(OUT, name + '.ogg')) // 1024))
def level(x, lufs):
    """Mismo volumen percibido, con una ganancia fija: loudnorm en vivo cambiaria el principio del bucle respecto del final."""
    ch = x.shape[1] if x.ndim > 1 else 1
    r = subprocess.run(['ffmpeg', '-hide_banner', '-nostats', '-f', 'f32le', '-ar', str(SR), '-ac', str(ch), '-i', '-', '-af', 'ebur128', '-f', 'null', '-'], input=wav(x.ravel()), capture_output=True).stderr.decode('utf8', 'ignore')
    now = float([l for l in r.splitlines() if l.strip().startswith('I:')][-1].split()[1]); g = 10 ** ((lufs - now) / 20)
    return x * min(g, .89 / max(1e-6, np.abs(x).max()))
R = {}
def join(name, tracks, ch, gap=.6, q='4'):
    y, t = [], 0.0
    for k, x in tracks:
        x = x if x.ndim > 1 or ch == 1 else np.repeat(x[:, None], 2, 1)
        R[k] = [name, round(t, 4), round(len(x) / SR, 4)]; z = np.zeros((int(gap * SR),) + x.shape[1:], np.float32); y += [x, z]; t += (len(x) + len(z)) / SR
    save(name, np.concatenate(y).ravel(), ch, q)
def stereo(n, a, b, af='anull'):
    return np.frombuffer(ff('-ss', str(a), '-t', str(b - a), '-i', src(n), '-ac', '2', '-ar', str(SR), '-af', af, '-f', 'f32le', '-'), np.float32).copy().reshape(-1, 2)
def loop(x, xf=.05):
    """Une el final con el principio: los ultimos xf segundos se funden sobre los primeros."""
    n = int(xf * SR); w = np.linspace(0, 1, n)[:, None] if x.ndim > 1 else np.linspace(0, 1, n)
    y = x[:-n].copy(); y[:n] = y[:n] * np.sqrt(w) + x[-n:] * np.sqrt(1 - w); return y

# ---------------- musica y bucles
import sys, terror
if __name__ == '__main__':
    join('Musica', terror.build(sys.modules[__name__]) + [
        ('IntroMusic', level(fade(cut('dark_intro', 0, 76), .01, 3), -16)),
        ('EndingMusic', level(fade(cut('end_of_hope', 1.8, 72), .01, 4), -17)),
    ], 2)
join('Bucles', [
    ('Drone', level(loop(cut('drone', 0, 118), 3), -20)),
    ('RoomTone', level(loop(cut('closed_store', 2, 32), 1.5), -24)),
    ('NeonHum', level(loop(cut('neon', 10, 22), .5), -22)),
    ('YardWind', level(loop(cut('wind_loop', 0, 23.8), .8), -20)),
], 1, q='4')

if '--musica' in sys.argv: sys.exit()

# ---------------- efectos cortos, todos en un archivo
S = {}
for i, (a, b) in enumerate(((.75, 2.9), (3.1, 5.0), (5.2, 7.2))): S['Stinger%d' % (i + 1)] = fade(cut('stinger4', a, b), .004, .4)
S['StingerLong'] = fade(cut('stinger4', 7.3, 10.2), .004, .6)
S['Scare'] = fade(cut('surprise', 0, 4.6), .002, 1.4)
one = fade(cut('wood_knock', .752, .99), .001, .08)
S['KnockOne'] = one
S['Knock3'] = place(2.0, (0, one), (.46, one * .92), (.95, one))
S['KnockDoor'] = fade(cut('wood_knock2', .455, 1.86), .001, .1)
S['PoundOne'] = fade(cut('wood_knock2', .455, .64), .001, .06)
S['MetalHit'] = fade(cut('metal_bang', .1, .36), .001, .1)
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
# Gritos y golpes de la ronda 14: cada monstruo tiene el suyo, y ninguno se repite en otro papel
S['TomasRoar'] = fade(cut('roar_deep', .05, 2.25, pitch(-2)), .01, .35)
S['TomasDodge'] = fade(cut('chase_grunts', 2.3, 3.4, pitch(-6)), .01, .15)
S['PeteScream'] = fade(cut('scream_mega', 0, 1.9), .005, .25)
S['CarlaShriek'] = fade(cut('scream_giddster', .2, 2.65, pitch(2)), .01, .4)
S['GhostScream'] = fade(cut('ghost_scream', .03, 2.1), .02, .5)
S['FarScream'] = fade(cut('far_screams', 16.8, 22, 'lowpass=f=1500,aecho=0.8:0.7:90|210|430:0.5|0.35|0.25'), .1, 1.2)
S['Riser'] = fade(cut('metal_riser', .3, 3.8), .05, .02)
S['MetalStinger'] = fade(cut('metal_stinger', 1.0, 6.0), .01, 1.5)
if __name__ == '__main__':
    x = cut('cassette'); e = np.abs(x[:len(x) // 441 * 441]).reshape(-1, 441).max(1); on = [i / 100 for i in range(1, len(e)) if e[i] > .25 * e.max() and e[max(0, i - 12):i].max() < .2 * e.max()]
    print('golpes del casete:', on)
    a = on[0] if on else 0; S['TapeIn'] = fade(cut('cassette', max(0, a - .02), a + .75), .002, .2)
    join('Sfx', [(k, peak(x)) for k, x in S.items()], 1, .25, '5')
    json.dump(R, open(os.path.join(OUT, 'regiones.json'), 'w'), indent=1)
