#!/usr/bin/env python3
"""Sincroniza el guion de voces (tools/voice/lines.json) con el codigo del juego.

Uso:
  python3 tools/voice/sync_lines.py                  escribe los bloques generados y revisa que todo cuadre
  python3 tools/voice/sync_lines.py --check          solo revisa (no escribe nada)
  python3 tools/voice/sync_lines.py --manifest m.json   ademas llena VoiceLines.Sprites y VoiceLines.Lines

lines.json es la fuente de todo. Este script reescribe, entre marcadores BEGIN/END:
  * src/shared/VoiceLines.lua        Speakers, SpeakerOf, Index (texto -> id) y, con --manifest, Sprites y Lines
  * src/server/Modules/CustomerService.lua   NEIGHBOR_LINES (lo que dice cada vecino, en ingles)
  * src/shared/Locale.lua            el espanol exacto de cada linea (el subtitulo dice lo mismo que la voz)
  * tools/locale_samples.txt         combinaciones de frases para tools/locale_check.py
Revisa tambien que los textos de la cinematica (Intro.lua), las notas (Config.lua) y las frases de Ms. Alice falsa
(GameManager) sean identicos a los del guion.

Formato del manifest (lo arma quien genera el audio con ElevenLabs y sube los sprites a Roblox):
  {"sprites": {"en": ["rbxassetid://1", ...], "es": [...]},
   "lines": {"N_Louie_1": {"en": {"s": 1, "t": 12.34, "d": 2.8}, "es": {"s": 1, "t": 3.2, "d": 3.1}}, ...}}
  s = numero de sprite (desde 1), t = segundo donde empieza, d = duracion en segundos.
"""
import io, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
P = lambda *a: os.path.join(ROOT, *a)

EN_VOICES = {"Aria", "Sarah", "Laura", "Charlie", "George", "Callum", "River", "Liam", "Charlotte", "Alice", "Matilda", "Will",
             "Jessica", "Eric", "Chris", "Brian", "Daniel", "Lily", "Bill", "Roger"}


def read(path):
    with io.open(path, encoding="utf8") as f:
        return f.read()


def write(path, text):
    with io.open(path, "w", encoding="utf8", newline="\n") as f:
        f.write(text)


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def text_key(text):
    """Hash del texto: djb2 de 32 bits sobre los bytes UTF-8 + el largo en bytes (igual que Voice.IdForText)."""
    h = 5381
    for b in text.encode("utf8"):
        h = (h * 33 + b) % 4294967296
    return "%d:%d" % (h, len(text.encode("utf8")))


def lua_key(k):
    return k if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", k) else "[" + lua_str(k) + "]"


def replace_block(text, name, body, path):
    """Reemplaza lo que hay entre '-- BEGIN <name>' y '-- END <name>' (cada marcador en su propia linea)."""
    pat = re.compile(r"(^[ \t]*-- BEGIN " + re.escape(name) + r"[^\n]*\n)(.*?)(^[ \t]*-- END " + re.escape(name) + r"[^\n]*$)",
                     re.S | re.M)
    m = pat.search(text)
    if not m:
        raise SystemExit("falta el marcador BEGIN/END %s en %s" % (name, path))
    return text[:m.start(2)] + body + text[m.start(3):]


problems = []


def problem(msg):
    problems.append(msg)
    print("PROBLEMA:", msg)


def load():
    data = json.loads(read(P("tools", "voice", "lines.json")))
    voices, lines = data["voices"], data["lines"]
    ids = set()
    for sid, v in voices.items():
        if v.get("en_voice") not in EN_VOICES:
            problem("voz '%s': en_voice '%s' no esta en la lista" % (sid, v.get("en_voice")))
        for k in ("desc", "pitch"):
            if k not in v:
                problem("voz '%s': falta %s" % (sid, k))
    for ln in lines:
        if ln["id"] in ids:
            problem("id repetido: " + ln["id"])
        ids.add(ln["id"])
        if ln["speaker"] not in voices:
            problem("%s: el hablante '%s' no esta en voices" % (ln["id"], ln["speaker"]))
        for lang in ("en", "es"):
            if not ln.get(lang, "").strip():
                problem("%s: falta el texto %s" % (ln["id"], lang))
        if ln["en"].count("\n") != ln["es"].count("\n"):
            problem("%s: en y es tienen distinta cantidad de lineas" % ln["id"])
    return data


# ---------------------------------------------------------------------------
# VoiceLines.lua
# ---------------------------------------------------------------------------
VOICELINES_TEMPLATE = '''-- VoiceLines (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > VoiceLines
-- Datos de las voces: donde esta cada frase dentro de los audios largos ("sprites") de cada idioma.
-- Lo lee Shared/Voice.lua. Con los datos vacios no suena nada y nada da error.
--
--   Sprites.en[1] = "rbxassetid://..."          audios largos subidos a Roblox (uno o varios por idioma)
--   Lines["N_Louie_1"] = {en = {s = 1, t = 12.34, d = 2.8}, es = {s = 1, t = 3.2, d = 3.1}}
--       s = numero de sprite, t = segundo donde empieza la frase, d = lo que dura
--
-- Los bloques DATA y GENERATED los escribe tools/voice/sync_lines.py (DATA solo si se le pasa --manifest).
-- Guion completo: tools/voice/lines.json.

local VoiceLines = {}

-- BEGIN DATA
VoiceLines.Sprites = {en = {}, es = {}}
VoiceLines.Lines = {}
-- END DATA

-- BEGIN GENERATED (tools/voice/sync_lines.py, no editar a mano)
-- END GENERATED

return VoiceLines
'''


def gen_voicelines(data, manifest):
    path = P("src", "shared", "VoiceLines.lua")
    text = read(path) if os.path.exists(path) else VOICELINES_TEMPLATE
    out = []
    out.append("VoiceLines.Speakers = {")
    for sid, v in data["voices"].items():
        out.append("\t%s = {Pitch = %s}," % (lua_key(sid), repr(float(v["pitch"]))))
    out.append("}")
    out.append("")
    out.append("-- texto de la frase (en ingles o en espanol) -> id. La clave es un hash del texto (\"djb2:largo\"), no el texto,")
    out.append("-- para no duplicar el guion en el juego. Voice.IdForText calcula el mismo hash.")
    out.append("VoiceLines.Index = {")
    seen = {}
    for ln in data["lines"]:
        for lang in ("en", "es"):
            k = text_key(ln[lang])
            if k in seen and seen[k] != ln["id"]:
                problem("texto repetido o hash repetido: %s (%s y %s)" % (ln[lang][:40], seen[k], ln["id"]))
            seen[k] = ln["id"]
            out.append("\t[%s] = %s, -- %s %s" % (lua_str(k), lua_str(ln["id"]), ln["id"], lang))
    out.append("}")
    out.append("")
    body = "\n".join(out)
    text = replace_block(text, "GENERATED", body + "\n", path)
    if manifest:
        d = []
        d.append("VoiceLines.Sprites = {")
        for lang in ("en", "es"):
            urls = manifest.get("sprites", {}).get(lang, [])
            d.append("\t%s = {%s}," % (lang, ", ".join(lua_str(u) for u in urls)))
        d.append("}")
        d.append("VoiceLines.Lines = {")
        for ln in data["lines"]:
            m = manifest.get("lines", {}).get(ln["id"])
            if not m:
                continue
            parts = []
            for lang in ("en", "es"):
                c = m.get(lang)
                if c:
                    parts.append("%s = {s = %d, t = %s, d = %s}" % (lang, int(c["s"]), round(float(c["t"]), 3), round(float(c["d"]), 3)))
            d.append("\t%s = {%s}," % (lua_key(ln["id"]), ", ".join(parts)))
        d.append("}")
        text = replace_block(text, "DATA", "\n".join(d) + "\n", path)
    return path, text


# ---------------------------------------------------------------------------
# CustomerService.lua
# ---------------------------------------------------------------------------
def gen_customer(data):
    path = P("src", "server", "Modules", "CustomerService.lua")
    text = read(path)
    by_id = {ln["id"]: ln for ln in data["lines"]}
    neighbors = []
    for ln in data["lines"]:
        m = re.fullmatch(r"N_(\w+)_1", ln["id"])
        if m:
            neighbors.append(m.group(1))
    out = []
    for nid in neighbors:
        g = [by_id["N_%s_%d" % (nid, i)]["en"] for i in (1, 2, 3)]
        out.append("\t%s = {" % lua_key(nid))
        out.append("\t\tGreet = {%s}," % ", ".join(lua_str(x) for x in g))
        out.append("\t\tThanks = %s," % lua_str(by_id["N_%s_T" % nid]["en"]))
        out.append("\t\tHuh = %s," % lua_str(by_id["N_%s_H" % nid]["en"]))
        out.append("\t},")
    body = "local NEIGHBOR_LINES = {\n" + "\n".join(out) + "\n}\n"
    return path, replace_block(text, "NEIGHBOR LINES", body, path), neighbors


# ---------------------------------------------------------------------------
# Locale.lua
# ---------------------------------------------------------------------------
ENTRY = re.compile(r'^\s*\["((?:[^"\\]|\\.)*)"\]\s*=\s*"((?:[^"\\]|\\.)*)",\s*$')


def lua_unesc(s):
    return re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), s)


def gen_locale(data):
    path = P("src", "shared", "Locale.lua")
    text = read(path)
    pairs = {}
    for ln in data["lines"]:
        pairs[ln["en"]] = ln["es"]
        en_l, es_l = ln["en"].split("\n"), ln["es"].split("\n")
        if len(en_l) == len(es_l) and len(en_l) > 1:
            for a, b in zip(en_l, es_l):
                if a.strip() and b.strip():
                    if a in pairs and pairs[a] != b:
                        problem("dos traducciones distintas para: " + a[:50])
                    pairs[a] = b
    # Quita del diccionario las entradas viejas (de una sola linea) que ahora salen del guion
    m = re.search(r"[ \t]*-- BEGIN VOICE LINES[^\n]*\n.*?-- END VOICE LINES[^\n]*\n", text, re.S)
    if not m:
        raise SystemExit("falta el marcador BEGIN/END VOICE LINES en " + path)
    removed = 0

    def clean(chunk):
        nonlocal removed
        kept = []
        for raw in chunk.split("\n"):
            mm = ENTRY.match(raw)
            if mm and lua_unesc(mm.group(1)) in pairs:
                removed += 1
                continue
            kept.append(raw)
        return "\n".join(kept)

    text = clean(text[:m.start()]) + text[m.start():m.end()] + clean(text[m.end():])
    out = []
    for en, es in pairs.items():
        out.append("\t[%s] = %s," % (lua_str(en), lua_str(es)))
    text = replace_block(text, "VOICE LINES", "\n".join(out) + "\n", path)
    return path, text, removed


# ---------------------------------------------------------------------------
# Muestras para locale_check
# ---------------------------------------------------------------------------
def block_names(src, header):
    i = src.find(header)
    if i < 0:
        return []
    j = src.find("\n}", i)
    return re.findall(r'Name = "([^"]+)"', src[i:j])


def gen_samples(data, neighbors_cfg=None):
    path = P("tools", "locale_samples.txt")
    text = read(path)
    cfg = read(P("src", "shared", "Config.lua"))
    products = block_names(cfg, "Config.Products = {")
    anomalies = block_names(cfg, "Config.Anomalies = {")
    people = block_names(cfg, "Config.Neighbors = {")
    i = cfg.find("Config.FakeProducts = {")
    hdr = "Config.FakeProducts = {"
    fakes = re.findall(r'"([^"]+)"', cfg[i + len(hdr):cfg.find("}", i)]) if i >= 0 else []
    players = ["womp_womp23", "Bob", "xX_Cool_Xx"]
    out = []
    add = out.append
    for p in players:
        for a in anomalies:
            add("%s reported: %s." % (p, a))
        add("%s was taken by The Hollow Man!" % p)
        add("%s was taken by The Smiler!" % p)
        add("%s is restoring the power. Keep your eyes on it!" % p)
        add("%s has the tab book. Ask them to check it!" % p)
        add("%s was already revived tonight." % p)
        add("%s brought you back!" % p)
        add("You revived %s." % p)
        add("Revive %s (2 left)" % p)
        add("Revive %s  R$ 49" % p)
        add("Revive %s" % p)
        add("The Hollow Man got you. Watching %s" % p)
        for prod in products[:3] + [products[-1]]:
            add("%s handed over part of the order. Still missing: %s." % (p, prod))
        add("%s handed over part of the order. Still missing: %s and %s." % (p, products[0], products[1]))
    for n in people:
        add("Sold to %s." % n)
        add("Oops. That was the real %s." % n)
        add("%s got tired of waiting." % n)
        add("That was not %s! Something got in..." % n)
        add("Camera: %s is at the gate." % n)
        add("Find %s in the book and compare everything: shirt, pants, glasses, hat, pet, what they ask for and what they owe. Press Next when you are done." % n)
    for prod in products:
        add("%s  $1.50" % prod)
    for prod in products + fakes:
        add("Your hands are full. You put back %s." % prod)
        add("We don't sell %s..." % prod)
        add("Grab %s from the shelf first." % prod)
        add("Thanks! I still need %s." % prod)
        add("Holding: %s" % prod)
    for a in products:
        for b in products:
            if a != b:
                add("This order needs %s and %s. Grab them first." % (a, b))
                add("Thanks! I still need %s and %s." % (a, b))
                add("Holding: %s, %s" % (a, b))
    for loc in ("Cooler", "Storeroom", "Shelf", "Cooler + Storeroom", "Cooler + Shelf", "Storeroom + Shelf"):
        add("Find it: %s" % loc)
        add("Grab what they asked for. Find it: %s. Press E when you are close." % loc)
        add("Grab what they asked for. Find it: %s. Tap the grab button when you are close." % loc)
    for area in ("by the window", "on the left wall", "on the right wall", "on the back wall", "near the fridge", "up on the ceiling",
                 "around the shelves", "in a corner", "on the floor", "near the counter", "somewhere in the store"):
        add("Your dog is growling... something changed %s." % area)
        add("Something changed %s." % area)
    for owes in range(5, 55, 5):
        add("I owe you $%d." % owes)
    add("I don't owe anything.")
    for k in ("Pro Flashlight", "Guard Dog", "Gate Camera"):
        add("%s unlocked!" % k)
    add("")
    body = "\n".join(out) + "\n"
    begin, end = "# BEGIN GENERADO (tools/voice/sync_lines.py)\n", "# END GENERADO\n"
    if begin in text:
        a = text.index(begin)
        b = text.index(end) + len(end)
        text = text[:a] + begin + body + end + text[b:]
    else:
        text = text.rstrip("\n") + "\n" + begin + body + end
    return path, text


# ---------------------------------------------------------------------------
# Revisiones: los textos del juego deben ser iguales a los del guion
# ---------------------------------------------------------------------------
def check_sources(data):
    intro = read(P("src", "client", "UI", "Intro.lua"))
    cfg = read(P("src", "shared", "Config.lua"))
    gm = read(P("src", "server", "GameManager.server.lua"))
    for ln in data["lines"]:
        i, en = ln["id"], ln["en"]
        if i.startswith("NAR_"):
            if "Text = " + lua_str(en) not in intro:
                problem("%s: el subtitulo de Intro.lua no es identico al guion: %s" % (i, en))
        elif re.fullmatch(r"A_Note\d", i) or re.fullmatch(r"A_\w+_(Line|Impatient|Clue|End)", i):
            if lua_str(en) not in cfg:
                problem("%s: el texto de Config.lua no es identico al guion: %s" % (i, en[:60]))
        elif i in ("A_Fake_Thanks", "A_Fake_Wait"):
            if lua_str(en) not in gm:
                problem("%s: GameManager no dice exactamente: %s" % (i, en))
        if ln["speaker"] not in ("Narrator", "Alice", "Smiler") and not i.endswith(("_T", "_H")):
            words = len(en.split())
            if words > 13 or len(en) > 66:
                problem("%s: saludo largo para el globo (%d palabras, %d letras): %s" % (i, words, len(en), en))
            if len(ln["es"]) > 76:
                problem("%s: saludo en espanol largo para el globo (%d letras)" % (i, len(ln["es"])))


def verify_locale(data):
    """Con lune: Locale.Translate(en) debe dar exactamente el es del guion (el subtitulo dice lo mismo que la voz)."""
    import subprocess, tempfile
    probe = os.path.join(tempfile.mkdtemp(), "probe.luau")
    with io.open(probe, "w", encoding="utf8") as fh:
        fh.write('local Locale = require("%s")\n' % P("src", "shared", "Locale").replace("\\", "/"))
        fh.write("local bad = 0\n")
        for ln in data["lines"]:
            fh.write("if Locale.Translate(%s) ~= %s then bad += 1 print(\"DIFF\", %s) end\n" % (lua_str(ln["en"]), lua_str(ln["es"]), lua_str(ln["id"])))
        fh.write('print("DONE", bad)\n')
    try:
        out = subprocess.run([os.environ.get("LUNE", "lune"), "run", probe], capture_output=True, text=True)
    except FileNotFoundError:
        print("(sin lune: no se verifico la traduccion)")
        return
    for l in out.stdout.splitlines():
        if l.startswith("DIFF"):
            problem("Locale no da el espanol del guion para " + l.split("\t", 1)[-1])
    if out.returncode != 0:
        problem("lune fallo: " + out.stderr[:300])


def main():
    check_only = "--check" in sys.argv
    manifest = None
    if "--manifest" in sys.argv:
        manifest = json.loads(read(sys.argv[sys.argv.index("--manifest") + 1]))
    data = load()
    results = []
    p, t = gen_voicelines(data, manifest)
    results.append((p, t))
    p, t, neighbors = gen_customer(data)
    results.append((p, t))
    p, t, removed = gen_locale(data)
    results.append((p, t))
    p, t = gen_samples(data)
    results.append((p, t))
    # los vecinos del guion deben ser los de Config
    cfg = read(P("src", "shared", "Config.lua"))
    cfg_ids = re.findall(r'\{Id = "(\w+)", Name = "[^"]+", Skin', cfg)
    for cid in cfg_ids:
        if cid not in neighbors:
            problem("el vecino %s de Config no tiene lineas en el guion" % cid)
    for nid in neighbors:
        if nid not in cfg_ids:
            problem("el guion tiene lineas para %s, que ya no esta en Config.Neighbors" % nid)
    check_sources(data)
    if not check_only:
        for p, t in results:
            write(p, t)
        print("escrito: VoiceLines.lua, CustomerService.lua, Locale.lua (%d entradas viejas quitadas), locale_samples.txt" % removed)
        verify_locale(data)
    print("%d lineas, %d voces, %d problemas" % (len(data["lines"]), len(data["voices"]), len(problems)))
    sys.exit(1 if problems else 0)


main()
