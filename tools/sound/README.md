# Sonidos y música

- `fuentes.json`: de dónde salió cada audio, su autor y su licencia. Todo es CC0, salvo la música de persecución, de Kevin MacLeod (CC BY 4.0). Esa licencia pide decir su nombre: sale debajo del menú de modos.
- `bajar.py`: baja los originales a `raw/` (no se suben al repo).
- `armar.py`: recorta, empareja el volumen y une los bucles. Salen tres archivos para gastar tres subidas: `Sfx.ogg` (efectos cortos), `Bucles.ogg` (ambientes) y `Musica.ogg`.
- `ids.py`: escribe los ids en `src/shared/Sounds.lua` y `src/shared/VoiceLines.lua`.

Regla: cada sonido hace un solo papel. Antes la respiración de la bolsa servía para Tomas, Carla, la puerta y el jugador, y nada sonaba a lo que era.

Para subir, la carpeta `tools/sound/out` tiene que estar compartida en Studio (Assistant Settings, MCP Permissions, Local file access).

Mientras los ids estén vacíos en `Sounds.lua`, el juego usa los sonidos anteriores de Roblox (`Id`, `OldSpeed`, `OldStart`, `OldVolume` de cada ficha). Al correr `ids.py` cambian solos.
