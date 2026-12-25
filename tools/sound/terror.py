# Musica de la ronda 14: persecuciones de terror armadas por capas con grabaciones CC0 (metal, zumbidos, latidos, gritos).
# Regla: ninguna melodia. La de antes tenia notas que subian y bajaban, y sonaba a pelicula de detectives.
# Lo usa armar.py. Probar solo la musica: python terror.py
import numpy as np
SR = 44100
def build(A):
    cut, fade, peak, stereo, loop, level = A.cut, A.fade, A.peak, A.stereo, A.loop, A.level
    ratio = lambda st: 2 ** (st / 12)
    def st(n, a, b, semis=0, af='anull'):
        """Trozo mono de b-a segundos YA con el tono cambiado."""
        k = ratio(semis); f = 'asetrate=%d,aresample=%d' % (SR * k, SR); return cut(n, a, a + (b - a) * k, f + ',' + af)
    norm = lambda x: x / max(1e-6, np.sqrt(np.mean(x ** 2)))                     # volumen parejo antes de mezclar
    def bed(total, x):
        """Repite x con fundidos largos hasta llenar total segundos (sin costura)."""
        n, f = int(total * SR), int(min(3, len(x) / SR / 4) * SR); w = np.linspace(0, 1, f); y = np.zeros(n + len(x), np.float32); i = 0
        while i < n + f:
            e = x.copy(); e[-f:] *= np.sqrt(1 - w)
            if i > 0: e[:f] *= np.sqrt(w)
            m = min(len(e), len(y) - i); y[i:i + m] += e[:m]; i += len(x) - f
        # el final se funde con lo que sigue, que es lo mismo que suena al principio
        out = y[:n].copy(); out[:f] = out[:f] * np.sqrt(w) + y[n:n + f] * np.sqrt(1 - w); return norm(out)
    def put(y, t, x, g=1.0, pan=0.0):
        """Coloca x dando la vuelta al final: la cola cae sobre el principio y el bucle no se nota."""
        i = np.arange(len(x)) + int(t * SR); i %= len(y); y[i, 0] += x * g * np.sqrt((1 - pan) / 2) * 1.414; y[i, 1] += x * g * np.sqrt((1 + pan) / 2) * 1.414
    wide = lambda x: np.stack([x, np.roll(x, int(.013 * SR))], 1)
    def swell(x, seconds):
        """Al reves y creciendo: aspira hacia el golpe."""
        x = x[::-1][:int(seconds * SR)].copy() if len(x) > seconds * SR else x[::-1].copy(); return peak(fade(x * np.linspace(.05, 1, len(x)) ** 2, .01, .02), -1)
    drive = lambda x, g: np.tanh(x * g) / np.tanh(g)
    rng = np.random.default_rng(14)
    # materiales
    bang = peak(fade(cut('metal_bang', .1, 1.6, 'asetrate=%d,aresample=%d,lowpass=f=2600' % (SR * ratio(-9), SR)), .001, .7), -1)
    clank = peak(fade(cut('metal_bang', .1, .7, 'highpass=f=300'), .001, .3), -1); tick = peak(fade(cut('metal_bang', .1, .19, 'highpass=f=1800'), .0005, .05), -1)
    boom = peak(fade(cut('heavy_steps', 1.27, 2.3, 'asetrate=%d,aresample=%d,lowpass=f=240' % (SR * ratio(-5), SR)), .001, .5), -1)
    beat = peak(fade(cut('one_beat', 0, .6, 'lowpass=f=300'), .002, .15), -1); roar = peak(fade(cut('roar_deep', .1, 2.2), .02, .3), -1)
    shriek = peak(fade(cut('scream_giddster', .2, 2.6), .02, .4), -1); ghost = peak(fade(cut('ghost_scream', .05, 2.05), .05, .5), -1)
    riser = peak(fade(cut('metal_riser', .3, 3.78), .05, .01), -1); grunt = peak(fade(cut('chase_grunts', .03, 3.4, 'asetrate=%d,aresample=%d' % (SR * ratio(-4), SR)), .01, .1), -1)
    bug = peak(fade(cut('bug_crawl', .08, 2.15), .02, .1), -1); laugh = peak(fade(cut('gremlin', .5, 1.75, 'asetrate=%d,aresample=%d' % (SR * ratio(-7), SR)), .01, .15), -1)
    rumble = st('rumble_drone', 5, 45); machine = st('machine_drone', 5, 45, -2); metal = st('horror_chase', 0, 38, -5); dread = lambda s, a=8, b=36: st('dread_drone', a, b, s)
    # racimo: el mismo zumbido a distancias que chocan (medio tono, tritono). Es lo que pone los pelos de punta, y no es una melodia
    def cluster(total, steps, hp=0):
        y = sum(bed(total, dread(s)) for s in steps); return norm(y)
    slow = lambda n, period, lo=.25, ph=0: lo + (1 - lo) * (.5 - .5 * np.cos(2 * np.pi * (np.arange(n) / SR / period + ph)))

    def tomas():
        b = 60 / 150; T = 128 * b; n = int(T * SR)                               # 51.2 s, 150 golpes por minuto
        y = wide(bed(T, rumble) * .30 + bed(T, metal) * .16 * slow(n, T / 4) + cluster(T, (-12, -11)) * .10 * slow(n, T / 2, .15, .5))
        for bar in range(32):
            t = bar * 4 * b; hot = bar % 8 >= 4
            for q, g in ((0, 1), (1.5, .62), (2, .9), (3.5, .55)) + (((2.75, .5), (3, .7)) if hot else ()): put(y, t + q * b, boom, .85 * g)
            put(y, t, bang, .55 if bar % 2 == 0 else .3, rng.uniform(-.4, .4))
            if hot: put(y, t + 2 * b, clank, .22, rng.uniform(-.8, .8)); put(y, t + 3.5 * b, clank, .15, rng.uniform(-.8, .8))
            if bar % 8 == 7: put(y, t + 4 * b - len(riser) / SR, riser, .42)
            if bar % 8 == 0: put(y, t, roar, .55, rng.uniform(-.3, .3))
            if bar % 8 == 5: put(y, t + b, grunt, .4, rng.uniform(-.6, .6))
        return y
    def pete():
        b = 60 / 168; T = 128 * b; n = int(T * SR); s = swell(ghost, 2.0)          # 45.7 s, reloj descompuesto
        y = wide(bed(T, machine) * .26 + cluster(T, (-7, -6, -1)) * .13 * slow(n, T / 4, .1) + bed(T, st('nurse_chase', 0, 29, -9, 'lowpass=f=1500')) * .07 * slow(n, T / 2, .0, .5))
        for i in range(128):
            t = i * b; bar, q = divmod(i, 4)
            if (bar % 4 == 3) and q >= 2: continue                                # se calla de golpe: ahi es cuando uno voltea
            for k in range(4): put(y, t + k * b / 4 * (1 + .03 * rng.normal()), tick, (.20 if k == 0 else .09) * (1 if bar % 8 >= 4 or k % 2 == 0 else 0), (-.7, .7)[k % 2])
            put(y, t, beat, .75 if q % 2 == 0 else .5); put(y, t + .3 * b, beat, .4)
            if q == 0: put(y, t, boom, .8)
        for bar in range(3, 32, 4): put(y, (bar * 4 + 4) * b - len(s) / SR, s, .5); put(y, (bar * 4 + 4) * b, bang, .6)
        for bar in (6, 17, 26): put(y, bar * 4 * b, laugh, .30, rng.uniform(-.9, .9))
        return y
    def carla():
        b = 60 / 184; T = 144 * b; n = int(T * SR)                                # 47 s, patas por todos lados
        pulse = bed(T, st('escape_killer', 0, 29.9, -3)); y = wide(pulse * .20 + bed(T, rumble) * .18 + cluster(T, (0, 1, 6)) * .12 * slow(n, T / 3, .1))
        for i in range(0, 144, 3):
            t = i * b; put(y, t, boom, .8); put(y, t + b, boom, .4); put(y, t + 2 * b, boom, .55)
            if i % 12 == 9: put(y, t, bang, .35, rng.uniform(-.7, .7))
        for i in range(18): put(y, (i * 8 + rng.integers(0, 4)) * b, bug, rng.uniform(.25, .5), rng.uniform(-1, 1))
        for i, bar in enumerate((23, 71, 119)): x = swell(shriek, 2.2); put(y, bar * b - len(x) / SR, x, .45); put(y, bar * b, bang, .6); put(y, bar * b, shriek, .22, (-.6, .6, 0)[i])
        return y
    def panic():
        T = 24.0; n = int(T * SR); b = T / 64; trem = .55 + .45 * np.sign(np.sin(2 * np.pi * np.arange(n) / SR * 11)) ; trem = np.convolve(trem, np.ones(200) / 200, 'same')
        y = wide(cluster(T, (5, 6, 11)) * .16 * trem + bed(T, metal) * .10)
        for i in range(64): put(y, i * b, beat, 1.0); put(y, i * b + .28 * b, beat, .65)
        x = swell(shriek, 2.2); put(y, 12 - len(x) / SR, x, .3); put(y, 24 - len(x) / SR, swell(ghost, 2.0), .3); return y
    def yard():
        T = 48.0; n = int(T * SR); y = wide(bed(T, rumble) * .24 + cluster(T, (-12, -11, -6)) * .05 * slow(n, 24, .0))
        far = lambda a, z: peak(fade(cut('far_screams', a, z, 'asetrate=%d,aresample=%d,lowpass=f=1100,aecho=0.8:0.7:90|210|430:0.5|0.35|0.25' % (SR * ratio(-4), SR)), .3, 1.2), -1)
        put(y, 14, far(3.5, 5.6), .10, -.7); put(y, 33, far(16.8, 21), .13, .8); return y
    lim = lambda y, g=1.25: drive(y / max(1e-6, np.percentile(np.abs(y), 99.7)) * .8, g)
    lurk = loop(stereo('horror_atmos', 0, 47.5), 1.5)
    return [('ChaseTomas', level(lim(tomas(), 1.6), -14)), ('ChasePete', level(lim(pete(), 1.5), -14)), ('ChaseCarla', level(lim(carla(), 1.5), -14)),
            ('Panic', level(lim(panic()), -15)), ('Lurk', level(lurk, -18)), ('YardDread', level(lim(yard()), -20))]
