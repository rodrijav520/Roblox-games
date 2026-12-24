# Voces

Hay dos familias. **No se mezclan ni se regraban las primeras.**

1. **Las de siempre** (`lines.json`, `jobs.json`, `manifest.json`, `sync_lines.py`, `voicebuild.js`): narrador, Ms. Alice, los 20 vecinos y los susurros. Van en los audios 1 a 3 de cada idioma. `node voicebuild.js fetch jobs.json` vuelve a bajar las grabaciones originales.
2. **Las de la ronda 13** (`nuevas.py`): Frank, Kim, Rico, Dolores, los Copycats, el teléfono y las dos cinemáticas. Van del audio 4 en adelante.

## Si una voz deja de sonar

Las voces de las cartas se buscan por el **texto exacto**. Al cambiar una palabra en `Config.Notes`, la grabación ya no coincide y se queda callada sin dar error. Así se perdió la carta de reglas en la ronda 11. Ahora esa carta usa ids (`A_R0` a `A_R8`, ver `Config.RuleCards`) y salió de cortar la grabación original con `carta.py`.

## Generar voces nuevas (gratis, en la PC)

Chatterbox Multilingual de Resemble AI (código y pesos MIT), con su paquete para español de México y Latinoamérica. Las voces de referencia son donadas con licencia CC0 (`kyutai/tts-voices`, carpetas `voice-donations` y `voice-zero`). No se clonan voces de otros servicios.

- Necesita tarjeta NVIDIA de 4 GB, unos 9 GB libres entre memoria y archivo de paginación (**cerrar Studio**) y 8 GB de disco.
- Entorno en `C:\Users\<tú>\claude-setup\voces`: `uv venv .venv -p 3.11`, PyTorch 2.6 con CUDA 12.4 y `git+https://github.com/resemble-ai/chatterbox.git`. Pesos en `pesos/`, referencias en `ref/`.

Pasos:

1. Escribir la frase en `nuevas.py`: id, hablante, inglés, español y, si hace falta, la emoción.
2. `.venv/Scripts/python.exe generar.py es pesos ref` y lo mismo con `en`. Unos 8 s por frase. Para otra toma, borrar su archivo en `voice/bruto`.
3. `python juntar.py` limpia, ajusta tono y volumen, y deja `tools/sound/out/VozN_<idioma>.ogg`.
4. Subirlas con Studio abierto: `node tools/studio-bridge/subir.js Voz4_es=tools/sound/out/Voz4_es.ogg ...`
5. `python tools/sound/ids.py Voz4_es=<id> ...` escribe los ids y los tiempos en el juego.
