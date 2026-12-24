# Escribe en el juego los ids de los audios subidos. Uso:
#   python ids.py Sfx=123 Bucles=456 Musica=789 Voz4_en=... Voz5_en=... Voz6_en=... Voz4_es=...
# Los que no se nombran se quedan como estaban (guardados en ids.json).
import json, os, re, sys
D = os.path.dirname(os.path.abspath(__file__)); R = os.path.join(D, '..', '..'); J = os.path.join(D, 'ids.json')
ids = json.load(open(J)) if os.path.exists(J) else {}
ids.update(a.split('=') for a in sys.argv[1:]); json.dump(ids, open(J, 'w'), indent=1, sort_keys=True)
def block(path, name, body):
    s = open(path, encoding='utf8', newline='').read(); nl = '\r\n' if '\r\n' in s else '\n'; s = s.replace('\r\n', '\n')
    pat = re.compile(r'(-- BEGIN %s\n)(.*?)(-- END %s\n)' % (name, name), re.S); assert pat.search(s), (path, name)
    s = pat.sub(lambda m: m.group(1) + body + m.group(3), s); open(path, 'w', encoding='utf8', newline='').write(s.replace('\n', nl))
NAMES = ['Sfx', 'Bucles', 'Musica']
u = lambda k: '"rbxassetid://%s"' % ids[k]
AT = json.load(open(os.path.join(D, 'out', 'regiones.json')))
block(os.path.join(R, 'src/shared/Sounds.lua'), 'IDS', 'local ID = {%s}\nlocal AT = {\n' % ', '.join('%s = %s' % (k, u(k)) for k in NAMES if ids.get(k))
      + ''.join('\t%s = {"%s", %g, %g},\n' % (k, f, t, d) for k, (f, t, d) in AT.items()) + '}\n')
M = os.path.join(D, '..', 'voice', 'voice', 'manifest_nuevas.json')
if os.path.exists(M):
    man = json.load(open(M)); out = ''
    for lang in ('en', 'es'):
        # Un audio sin id (rechazado o sin subir) queda vacio: esas frases van mudas y las demas suenan
        for n in range(4, 1 + max([3] + [m[lang]['s'] for m in man.values() if lang in m])): out += 'VoiceLines.Sprites.%s[%d] = %s\n' % (lang, n, u('Voz%d_%s' % (n, lang)) if ids.get('Voz%d_%s' % (n, lang)) else '""')
    for k in sorted(man): out += 'VoiceLines.Lines.%s = {%s}\n' % (k, ', '.join('%s = {s = %d, t = %g, d = %g}' % (l, c['s'], c['t'], c['d']) for l, c in sorted(man[k].items())))
    block(os.path.join(R, 'src/shared/VoiceLines.lua'), 'NUEVAS', out)
print('faltan:', [k for k in NAMES + ['Voz%d_%s' % (n, l) for l in ('en', 'es') for n in (4, 5, 6)] if not ids.get(k)])
