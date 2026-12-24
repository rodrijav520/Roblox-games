# La carta de reglas (A_Note1) se grabo de corrido y con "pedido" en la regla 1, que ya no aplica: por eso dejo de sonar.
# Aqui se parte la MISMA grabacion en una frase por regla (A_R0 a A_R8), sin los numeros ni esa palabra, y un poco mas rapida
# (atempo conserva el tono). Las marcas salen de transcribirla con tiempos por palabra.
import subprocess, numpy as np, os
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'voice'); SR = 44100
CUTS = {
    'en': [[(0, 4.02)], [(5.50, 10.80), ('min', 11.45, 11.95, 13.20)], [(14.55, 18.75)], [(20.18, 22.33)], [(23.78, 29.34)], [(30.80, 36.36)], [(37.82, 41.01)], [(42.44, 44.40)], [(44.66, 46.45)]],
    'es': [[(0, 4.66)], [(5.97, 11.62), ('min', 12.30, 12.75, 13.97)], [(15.47, 19.60)], [(21.02, 23.91)], [(25.28, 31.87)], [(33.30, 39.68)], [(41.11, 44.47)], [(45.79, 48.26)], [(48.53, 51.0)]],
}
os.makedirs(os.path.join(D, 'nuevas'), exist_ok=True)
for lang, rules in CUTS.items():
    b = subprocess.run(['ffmpeg', '-v', 'error', '-i', os.path.join(D, 'raw', lang + '_Alice_A_Note1.mp3'), '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True, check=True).stdout
    x = np.frombuffer(b, np.float32)
    for i, parts in enumerate(rules):
        out = []
        for p in parts:
            if p[0] == 'min':       # empieza en el punto mas callado de la ventana
                a, z = int(p[1] * SR), int(p[2] * SR); w = 441
                e = [np.sqrt((x[k:k + w] ** 2).mean()) for k in range(a, z, w)]; s = a + int(np.argmin(e)) * w; t = int(p[3] * SR)
                print(lang, 'corte en', round(s / SR, 3), 'nivel', round(float(min(e)), 4))
            else: s, t = int(p[0] * SR), int(p[1] * SR)
            y = x[s:t].copy(); f = int(.012 * SR); y[:f] *= np.linspace(0, 1, f); y[-f:] *= np.linspace(1, 0, f)
            out += [y]
        y = np.concatenate(out)
        dst = os.path.join(D, 'nuevas', '%s_A_R%d.wav' % (lang, i))
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-af', 'atempo=1.12,loudnorm=I=-16:TP=-1.5:LRA=9', '-ar', str(SR), dst], input=y.tobytes(), check=True)
        print(lang, i, round(len(y) / SR / 1.12, 2), end=' | ')
    print()
