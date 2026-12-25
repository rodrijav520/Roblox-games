# Espectrograma y "melodia" de varios audios de raw/. melodia = parte de la energia media en picos con nota clara que ademas cambia de nota.
# Uso: python ver.py salida.png nombre [nombre ...]
import sys, glob, os, subprocess, numpy as np, matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
D = os.path.dirname(os.path.abspath(__file__)); SR = 22050; names = sys.argv[2:]
fig, ax = plt.subplots(len(names), 1, figsize=(16, 2.1 * len(names)), squeeze=False)
for a, n in zip(ax[:, 0], names):
    f = n if os.path.exists(n) else glob.glob(os.path.join(D, 'raw', n + '.*'))[0]
    x = np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-t', '90', '-i', f, '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True).stdout, np.float32)
    N, H = 4096, 1024; w = np.hanning(N); k = max(1, (len(x) - N) // H); S = np.abs(np.stack([np.fft.rfft(x[i * H:i * H + N] * w) for i in range(k)]))
    fr = np.fft.rfftfreq(N, 1 / SR); b = (fr > 200) & (fr < 2500); B = S[:, b]; peak = B.max(1) / (B.mean(1) + 1e-9); note = np.round(12 * np.log2(fr[b][B.argmax(1)] / 440)); chg = np.mean(np.abs(np.diff(note)) > .5)
    rms = np.sqrt((S ** 2).mean(1)); low = (S[:, fr < 120] ** 2).sum() / (S ** 2).sum(); on = np.maximum(0, np.diff(S, axis=0)).sum(1); ac = np.correlate(on - on.mean(), on - on.mean(), 'full')[len(on) - 1:]; L = int(.25 * SR / H), int(1.2 * SR / H); q = L[0] + ac[L[0]:L[1]].argmax()
    a.specgram(x + 1e-9, 2048, SR, noverlap=1024, cmap='magma', vmin=-120); a.set_ylim(0, 6000)
    a.set_title('%s  %.1f s | nota clara %.1f | cambia %.2f | graves %.2f | pulso %.0f bpm (%.2f) | din %.1f dB' % (os.path.basename(n), len(x) / SR, np.median(peak), chg, low, 60 * SR / H / q, ac[q] / ac[0], 20 * np.log10(np.percentile(rms, 95) / (np.percentile(rms, 10) + 1e-9))), fontsize=9)
plt.tight_layout(); plt.savefig(sys.argv[1], dpi=70)
