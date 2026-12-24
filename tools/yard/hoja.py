# python hoja.py salida.jpg columnas imagen... : junta varias imagenes en una hoja para revisarlas
import sys
from PIL import Image
c = int(sys.argv[2]); ims = [Image.open(f).convert("RGB") for f in sys.argv[3:]]
w = 1900 // c; hs = [int(m.size[1] * w / m.size[0]) for m in ims]; h = max(hs)
W = Image.new("RGB", (w * c, h * ((len(ims) + c - 1) // c)))
for i, m in enumerate(ims):
    W.paste(m.resize((w, hs[i])), ((i % c) * w, (i // c) * h))
W.save(sys.argv[1], quality=88)
