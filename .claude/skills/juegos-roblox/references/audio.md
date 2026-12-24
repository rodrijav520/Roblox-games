# Voces, efectos y música

Claude no oye. Puede medir y transcribir, y eso atrapa mucho, pero **una persona tiene que escuchar antes de dar el audio por bueno**. Decirlo siempre.

## Voces gratis y naturales

Chatterbox Multilingual en la PC (licencia MIT, 4 GB de video) con voces de referencia donadas CC0. Pasos en `tools/voice/README.md`.

- La voz de robot casi siempre es entonación plana. Medir cuánto sube y baja el tono: 2.8 semitonos sonaba plano; las grabaciones buenas andaban en 4.4.
- Se corrige en `nuevas.py`: `ex` (emoción) de 0.75 a 1.05 y `cfg` cerca de 0.3. Luego varias tomas y que `elegir.py` se quede con la más viva entre las que se entienden (mide el tono y transcribe con faster-whisper):

```bash
# con Studio cerrado. Dos entornos: el de generar tiene chatterbox; el de elegir, faster-whisper
V=~/claude-setup/voces
# al repetir una frase, borrar antes sus tomas: tools/voice/voice/tomas/<idioma>_<id>@*.wav (si existen, no las rehace)
TOMAS=3 $V/.venv/Scripts/python.exe tools/voice/generar.py es $V/pesos $V/ref [ids...]
~/claude-setup/video-venv/Scripts/python.exe tools/voice/elegir.py   # imprime comprensión y variación en semitonos
python tools/voice/juntar.py        # tools/sound/out/VozN_<idioma>.ogg; se detiene si falta alguna grabación
# con Studio abierto
node tools/studio-bridge/subir.js Voz5_es=tools/sound/out/Voz5_es.ogg
python tools/sound/ids.py Voz5_es=<id>      # escribe ids y tiempos; después commit y sync
```

- Las grabaciones (`tools/voice/voice/`) no están en el repo: solo existen en la PC que las hizo. Respaldarlas; sin ellas no se puede volver a juntar.
- Correr `ids.py` siempre que se vuelva a juntar: los tiempos cambian aunque el id sea el mismo. Las frases de dos palabras son las que más fallan.
- Escribir como se habla: frases cortas, pausas, puntuación que dirija.
- No clonar voces ajenas ni las de otro servicio. No regrabar ni ponerle otra voz a un personaje que ya tiene una.
- Cada frase con su id. Buscar por texto exacto se rompe en silencio.

## Subir

- Pocos archivos largos con una tabla de tiempos (inicio y duración), no un archivo por frase: hay límite de subidas al mes.
- Repartidos en tres por idioma: si moderación rechaza uno, no se calla todo.
- Rechazos por texto: pedir que salgan, preguntar si están solos, baño, hora de dormir. Cambiar la frase, no reintentar.
- Un sonido sin id queda mudo pero no rompe el juego: comprobarlo a propósito.

## Efectos y música

- Grabaciones reales CC0, con autor y licencia en `fuentes.json`. CC BY obliga a mostrar el crédito dentro del juego.
- Un sonido, un papel. Si la misma respiración sirve para tres cosas, ninguna se reconoce.
- Música a -15 LUFS y picos de efectos a -3 dB; `PlaybackLoudness` para comparar antes de poner volumen.
- Cada monstruo con su tema y sus pasos: el jugador lo reconoce sin verlo.
- Todo trozo de un audio largo se corta al terminar, o suena el siguiente.
