#!/usr/bin/env python3
"""Revisa que los textos en ingles del repo tengan traduccion en src/shared/Locale.lua.

Uso:  python3 tools/locale_check.py [ruta/a/lune]
  - Saca los literales de texto de src/ y map/ (Lua), mas los ejemplos de tools/locale_samples.txt
    (frases armadas pegando palabras, una por linea; \\n = salto de linea).
  - Los pasa por Locale.Translate con lune y lista los que quedan sin traducir.
  - tools/locale_ignore.txt: literales que no son texto visible (una por linea, tal cual).
Necesita lune (https://github.com/lune-org/lune).
"""
import glob, os, re, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LUNE = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("LUNE", "lune")
STR = re.compile(r'"((?:[^"\\\n]|\\.)*)"|\'((?:[^\'\\\n]|\\.)*)\'')
SKIP_LINE = re.compile(r'WaitForChild|FindFirstChild|GetService|require\(|GetAttribute|SetAttribute|^\s*(print|warn|error|assert)\b|'
                       r'Instance\.new|\bName\s*=|:IsA\(|ClassName|Enum\.|Sounds?\.Play|Remotes|FireServer|FireClient|FireAllClients|'
                       r'CollectionService|DataStore|:Invoke|\bkind\s*==|\.Phase|Phase\s*=|Debug|ReserveServer|Teleport|retry\(')
UNESC = {"n": "\n", "t": "\t", '"': '"', "'": "'", "\\": "\\"}


def unescape(s):
    return re.sub(r'\\(.)', lambda m: UNESC.get(m.group(1), m.group(1)), s)


def read_list(path):
    if not os.path.exists(path):
        return []
    return [l.rstrip("\n") for l in open(path, encoding="utf8") if l.strip() and not l.startswith("#")]


def texty(s, code=""):
    t = s.strip()
    if re.match(r"[.,!?;:)]", t) or re.search(r"=\w|\bMilk\b.*=", t):  # pedazo de frase armada o de formato de depuracion
        return False
    single = " " not in t and "\n" not in t
    if single and not t.isupper() and not re.search(r"Text\s*=|\.Text|Title\s*=|Caption\s*=|[bB]utton\(|label\(|Label\s*=|Desc\s*=|Label\b", code):
        return False
    if not re.search(r"[A-Za-z]{2,}", t) or s != s.strip():  # con espacio al borde: pedazo de una frase armada
        return False
    if re.fullmatch(r"[a-z][A-Za-z0-9_.]*", t):  # identificador
        return False
    if re.fullmatch(r"[A-Za-z]+\d*", t) and not t[0].isupper():
        return False
    return " " in t or t.isupper() or re.fullmatch(r"[A-Z][a-z]+", t) is not None or "\n" in t


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def main():
    ignore = {l.replace("\\n", "\n") for l in read_list(os.path.join(ROOT, "tools", "locale_ignore.txt"))}
    found = {}
    files = glob.glob(os.path.join(ROOT, "src", "**", "*.lua"), recursive=True) + glob.glob(os.path.join(ROOT, "map", "*.lua"))
    for f in sorted(files):
        if f.endswith("Locale.lua"):
            continue
        rel = os.path.relpath(f, ROOT)
        for i, line in enumerate(open(f, encoding="utf8"), 1):
            if line.strip().startswith("--"):
                continue
            code = re.sub(r"\s--\s.*$", "", line)
            if SKIP_LINE.search(code) and not re.search(r"Text|Title|Body|Desc|Notify|notify|Say\(|Line|Hint|Label|Caption", code):
                continue
            for m in STR.finditer(code):
                raw = m.group(1) if m.group(1) is not None else m.group(2)
                s = unescape(raw)
                # Los formatos se prueban con valores de ejemplo
                s = re.sub(r"%[-0-9.]*d", "5", s)
                s = re.sub(r"%[-0-9.]*f", "1.5", s)
                s = s.replace("%s", "Milk").replace("%%", "%")
                if texty(s, code) and s not in ignore:
                    found.setdefault(s, f"{rel}:{i}")
    for s in read_list(os.path.join(ROOT, "tools", "locale_samples.txt")):
        found.setdefault(s.replace("\\n", "\n"), "locale_samples.txt")

    tmp = tempfile.mkdtemp()
    probe = os.path.join(tmp, "probe.luau")
    with open(probe, "w", encoding="utf8") as fh:
        fh.write('local Locale = require("%s")\nlocal list = {\n' % os.path.join(ROOT, "src", "shared", "Locale").replace("\\", "/"))
        for s in found:
            fh.write("\t" + lua_str(s) + ",\n")
        fh.write('}\nlocal bad = 0\nfor _, s in list do\n\tif not Locale.IsKnown(s) then\n\t\tbad += 1\n\t\tprint("MISSING\\t" .. string.gsub(s, "\\n", "\\\\n"))\n\tend\nend\nprint("TOTAL\\t" .. #list .. "\\t" .. bad)\n')
    out = subprocess.run([LUNE, "run", probe], capture_output=True, text=True)
    if out.returncode != 0:
        print(out.stdout, out.stderr)
        sys.exit(1)
    total = bad = 0
    for l in out.stdout.splitlines():
        if l.startswith("MISSING\t"):
            text = l.split("\t", 1)[1]
            where = found.get(text.replace("\\n", "\n"), "?")
            print(f"{where}\t{text}")
        elif l.startswith("TOTAL"):
            _, total, bad = l.split("\t")
    print(f"\n{total} textos revisados, {bad} sin traduccion.")


main()
