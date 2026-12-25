# Monta el video de la pagina con las tomas de peli.py y los sonidos del propio juego.
# uso: python montar.py <carpeta con v_<toma>.mp4> <salida.mp4>
# Reglas de Roblox para este video: juego real, 16:9, sin texto, sin interfaz, sin voz. Retoque de color leve.
import json, os, re, subprocess, sys

T, OUT = sys.argv[1], sys.argv[2]
SON = os.path.join(os.path.dirname(__file__), '..', 'sound', 'out')
REG = json.load(open(os.path.join(SON, 'regiones.json')))
LENTO, FPS = 4, 30

# toma, segundos que se usan, segundo de la accion en que empieza
CORTES = [('letrero', 2.1, 0.1), ('vecino', 4.1, 0.0), ('carla', 4.2, 0.1), ('pete', 4.1, 0.1), ('persecucion', 2.4, 0.15), ('embestida', 1.97, 0.0)]
COLA = 1.1  # negro del final

# (sonido, toma, segundo de la accion, volumen, velocidad)
GOLPES = [
    ('CarPass', 'letrero', 0.1, .25, .8), ('NeonHum', 'letrero', 0.1, .5, 1),
    ('ShopBell', 'vecino', 0.05, .35, .9), ('Riser', 'vecino', 0.0, .35, 1), ('TomasBreath', 'vecino', 1.6, .8, .85), ('Stinger1', 'vecino', 2.35, .8, .9),
    ('SpiderSteps', 'carla', 0.2, .9, .9), ('CarlaChatter', 'carla', 1.9, .8, .9), ('StingerLong', 'carla', 2.9, .55, .8),
    ('Zap', 'pete', 1.15, .8, 1), ('Zap', 'pete', 1.95, .8, .9), ('Zap', 'pete', 2.65, .9, .8), ('Stinger2', 'pete', 2.72, 1, 1), ('PeteLaugh', 'pete', 3.1, .7, .75),
    ('TomasRoar', 'persecucion', 0.15, 1, 1), ('PlayerBreath', 'persecucion', 0.15, .5, 1.2),
    ('HeavyStep1', 'persecucion', .3, .8, 1), ('HeavyStep2', 'persecucion', .7, .8, 1), ('HeavyStep3', 'persecucion', 1.05, .8, 1), ('HeavyStep1', 'persecucion', 1.4, .9, .9), ('HeavyStep2', 'persecucion', 1.75, .9, .9), ('HeavyStep3', 'persecucion', 2.1, 1, .9),
    ('TomasBreath', 'embestida', 0.1, .9, .8), ('Zap', 'embestida', 1.48, .9, .8), ('Scare', 'embestida', 1.58, 1.25, 1),
]


def ff(*a):
    r = subprocess.run(['ffmpeg', '-hide_banner', '-y', *a], capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stderr[-1500:])
    return r.stderr


def primer_negro(f):
    e = ff('-i', f, '-vf', 'blackdetect=d=0.05:pic_th=0.93:pix_th=0.12', '-an', '-f', 'null', '-')
    return [float(x) for x in re.findall(r'black_start:([\d.]+)', e)]


# La grabacion empieza un poco antes que la accion: se mide con los apagones, que caen en segundos conocidos
desfase = {}
neg = [x for x in primer_negro(f'{T}/v_embestida.mp4') if x > 5]
desfase['embestida'] = neg[0] - 1.5 * LENTO if neg else .8
base = min(max(desfase['embestida'], .2), 2.5)
for c, _, _ in CORTES:
    desfase.setdefault(c, base)
print('desfase', {k: round(v, 2) for k, v in desfase.items()})

ini, t = {}, 0
partes = []
for i, (c, seg, desde) in enumerate(CORTES):
    a = desfase[c] + desde * LENTO
    o = f'{T}/c{i}.mp4'
    ff('-ss', f'{a:.3f}', '-t', f'{seg * LENTO + .5:.3f}', '-i', f'{T}/v_{c}.mp4', '-an', '-vf',
       f'setpts=(PTS-STARTPTS)/{LENTO},fps={FPS},crop=ih*16/9:ih,scale=1920:1080:flags=lanczos,'
       'eq=contrast=1.1:brightness=-0.02:gamma=1.02:saturation=0.92,unsharp=5:5:0.5,vignette=PI/4.6',
       '-t', f'{seg:.3f}', '-c:v', 'libx264', '-crf', '14', '-pix_fmt', 'yuv420p', o)
    ini[c] = t - desde
    t += seg
    partes.append(o)
total = t + COLA
open(f'{T}/lista.txt', 'w').write(''.join(f"file '{os.path.basename(p)}'\n" for p in partes))
ff('-f', 'concat', '-safe', '0', '-i', f'{T}/lista.txt', '-vf', f'tpad=stop_mode=add:stop_duration={COLA}:color=black', '-r', str(FPS), '-c:v', 'libx264', '-preset', 'slow', '-crf', '17', '-pix_fmt', 'yuv420p', f'{T}/mudo.mp4')

ent, fil, n = [], [], 0
def capa(archivo, desde, dura, en, vol, vel=1.0, entra=0.02, sale=0.25):
    global n
    ent.extend(['-ss', f'{desde}', '-t', f'{dura}', '-i', f'{SON}/{archivo}.ogg'])
    d = dura / vel
    fil.append(f'[{n}:a]aformat=sample_rates=48000:channel_layouts=stereo,asetrate={int(48000 * vel)},aresample=48000,'
               f'afade=t=in:d={entra},afade=t=out:st={max(0, d - sale):.3f}:d={sale},volume={vol},adelay={int(max(0, en) * 1000)}:all=1[a{n}]')
    n += 1

# Camas: dron y lluvia del patio de principio a fin; suspenso hasta la persecucion y ahi entra su musica
capa('Drone', 5, total, 0, .55, entra=.5, sale=.6)
capa('YardWind', 1, ini['carla'], 0, .5, entra=.3, sale=.8)
capa('Lurk', 6, ini['persecucion'] - 1.5, 1.5, .75, entra=2.5, sale=.15)
capa('ChaseTomas', 20, CORTES[4][1], ini['persecucion'] + .15, .95, entra=.03, sale=.08)
for s, c, seg, vol, vel in GOLPES:
    f, a, d = REG[s]
    capa(f, a, d, ini[c] + seg, vol, vel)
fil.append(''.join(f'[a{i}]' for i in range(n)) + f'amix=inputs={n}:normalize=0,atrim=0:{total},alimiter=limit=0.85,loudnorm=I=-15:TP=-1.5:LRA=14,aresample=48000[m]')
ff(*ent, '-filter_complex', ';'.join(fil), '-map', '[m]', '-t', f'{total}', f'{T}/mezcla.wav')
ff('-i', f'{T}/mudo.mp4', '-i', f'{T}/mezcla.wav', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-shortest', '-movflags', '+faststart', OUT)
print('total', round(total, 2), {k: round(v, 2) for k, v in ini.items()})
