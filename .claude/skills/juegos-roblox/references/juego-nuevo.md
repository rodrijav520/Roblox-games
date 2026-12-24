# Juego nuevo, día uno

`BASE` = `C:\Users\HP\Juegos-Roblox\the-hollow-man` en esta PC (el primer juego; en otra PC, su clon). Todo se corre desde la raíz del repo nuevo.

## 1. Que lo haga una persona

Crear el place en Roblox, encender el MCP de Studio (Asistente, ajustes) y compartir la carpeta del repo (Asistente, Permisos de MCP, Acceso a archivos locales). Anotar `placeId`, `universeId` y el `userId` del dueño.

## 2. Carpetas

```
juego-nuevo/
  CLAUDE.md             reglas: público, tono, qué no se toca, turnos
  default.project.json  qué carpeta va a qué servicio (sync.js lo lee)
  .gitignore            copiar el de BASE
  .claude/skills/       vacía: la skill ya está enlazada en ~/.claude/skills. Si trabaja otra persona, copiarla aquí
  docs/ESTADO.md        qué se hizo, qué falta, decisiones, qué gustó y qué no
  docs/ASSETS.md        cada modelo con su id y de dónde salió
  src/shared  src/server  src/client
  map/BuildMap.lua      genera el mapa por código
  tools/                copiado de BASE/tools
```

Repo en GitHub antes de escribir el primer script.

## 3. Copiar y cambiar

| De `BASE/tools` | Qué cambiar |
|---|---|
| `studio-bridge/` | `PLACE_ID` en `sync.js`; `CREATOR` en `subir.js`. `sync.js` no acepta otro place a propósito: con `all` borra scripts |
| `monsters/` | En `monsters.py`, la criatura; en `unmapa.py`, su fila en `FUERZA`; en `armar.luau`, su color en `BASE` (obligatorio: sin él se ve blanca mientras carga) |
| `voice/` | Vaciar y reescribir `nuevas.py` (`CAST`, `LINES` y los bucles del final, que usan personajes de aquel juego). En `juntar.py`, quitar `A_R0..8`, la carta de reglas. `ids.py` escribe entre `-- BEGIN NUEVAS` y `-- END NUEVAS` de `src/shared/VoiceLines.lua`: llevar ese archivo vacío, con las marcas |
| `sound/` | `fuentes.json` y las recetas de `armar.py`; vaciar `ids.json` |
| `props/`, `yard/` | Sirven de ejemplo; son objetos de aquel juego |

De `BASE/src/shared` vale la pena llevarse `CreatureRig.lua`, `Voice.lua` y la forma de `Sounds.lua`; de `src/client`, `CameraGuard` y `UI/Notice.lua`.

## 4. Antes de la primera mecánica

1. `sync.js` funcionando con un script de prueba.
2. `DebugGame` (un `BindableFunction` que solo existe en Studio) para saltar a cualquier momento de la partida.
3. Una hoja de fotos con `jugar.js` y otra con el celular simulado.
4. `Config`, `Locale` y un solo sistema de avisos en pantalla.
5. Límites invisibles del mapa y guardia de cámara.

## Requisitos de la PC

Node, Python con Pillow y numpy, ffmpeg, git, Blender (modelos). Para voces: tarjeta NVIDIA de 4 GB y el entorno de `tools/voice/README.md`, con faster-whisper para elegir tomas.
