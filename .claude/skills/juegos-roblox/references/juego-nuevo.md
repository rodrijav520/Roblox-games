# Juego nuevo, día uno

`BASE` = `C:\Users\HP\Juegos-Roblox\the-hollow-man` en esta PC (el primer juego; en otra PC, su clon). Todo se corre desde la raíz del repo nuevo.

## 1. Que lo haga una persona

Hace falta hasta la fase 3; la documentación y el guion no lo necesitan. Crear el place en Roblox, encender el MCP de Studio (Asistente, ajustes) y compartir la carpeta del repo (Asistente, Permisos de MCP, Acceso a archivos locales). Anotar `placeId`, `universeId` y el `userId` del dueño.

## 2. Carpetas

```
juego-nuevo/
  CLAUDE.md             reglas: público, tono, qué no se toca, turnos
  default.project.json  qué carpeta va a qué servicio (sync.js lo lee)
  .gitignore            copiar el de BASE
  .claude/skills/       vacía: la skill ya está enlazada en ~/.claude/skills. Si trabaja otra persona, copiarla aquí
  docs/GUION.md         fase 1, aprobado por el dueño
  docs/PLAN.md          requisitos de la documentación y entregas
  docs/ESTADO.md        qué se hizo, qué falta, decisiones, qué gustó y qué no
  docs/ASSETS.md        cada modelo con su id y de dónde salió
  src/shared  src/server  src/client
  map/BuildMap.lua      genera el mapa por código
  tools/                solo lo versionado de BASE (ver abajo)
```

Repo en GitHub el primer día, antes de la fase 0.

`default.project.json` mínimo (los `RemoteEvent` del juego se agregan dentro de `Remotes`):

```json
{"name": "JuegoNuevo", "tree": {"$className": "DataModel",
  "ReplicatedStorage": {"Shared": {"$path": "src/shared"}, "Remotes": {"$className": "Folder"}},
  "ServerScriptService": {"$path": "src/server"},
  "StarterPlayer": {"StarterPlayerScripts": {"$path": "src/client"}}}}
```

Compararlo con el de BASE antes de usarlo: `sync.js` lee ese archivo y solo entiende las formas que aparecen ahí.

## 3. Copiar y cambiar

Copiar solo lo versionado. La carpeta en disco arrastra grabaciones y audios del primer juego, y `generar.py` se salta toda frase cuyo id ya tenga grabación: sonaría la voz vieja.

```bash
git -C "$BASE" archive HEAD tools .gitignore | tar -x
```

| De `BASE/tools` | Qué cambiar |
|---|---|
| `studio-bridge/` | `PLACE_ID` en `sync.js`; `CREATOR` en `subir.js`. `sync.js` no acepta otro place a propósito: con `all` borra scripts |
| `monsters/` | En `monsters.py`, la criatura; en `unmapa.py`, su fila en `FUERZA`; en `armar.luau`, su color en `BASE` (obligatorio: sin él se ve blanca mientras carga) |
| `voice/` | Vaciar y reescribir `nuevas.py` (`CAST`, `LINES` y los bucles del final, que usan personajes de aquel juego). En `juntar.py`, quitar `A_R0..8`, la carta de reglas. `ids.py` escribe entre `-- BEGIN NUEVAS` y `-- END NUEVAS` de `src/shared/VoiceLines.lua`: el archivo tiene que existir con `local VoiceLines = {}`, `VoiceLines.Sprites = {en = {}, es = {}}`, las marcas y `return VoiceLines`; copiar de BASE la forma de las demás tablas que use `Voice.lua` |
| `sound/` | `fuentes.json`, las recetas de `armar.py` y `terror.py` (la música de cada monstruo de aquel juego); vaciar `ids.json`. Orden: `bajar.py`, `armar.py`, `subir.js`, `ids.py`. `Sounds.lua` necesita las marcas `-- BEGIN IDS` y `-- END IDS` |
| `props/`, `yard/` | Sirven de ejemplo; son objetos de aquel juego |

De `BASE/src/shared` vale la pena llevarse `CreatureRig.lua`, `Voice.lua` y la forma de `Sounds.lua`; de `src/client`, `CameraGuard` y `UI/Notice.lua`. No vienen solos: `Notice` pide `UI/Common.lua`, que pide `BookArt.lua` (quitar esa parte); `Voice` pide `VoiceLines` y `Locale`; `CameraGuard` espera `workspace.Store` y trae el techo y los cuartos de aquella tienda (`CEILING`, `INDOORS`): cambiarlos o se queda esperando para siempre.

## 4. Antes de la primera mecánica

1. `sync.js` funcionando con un script de prueba.
2. `DebugGame` (un `BindableFunction` que solo existe en Studio) para saltar a cualquier momento de la partida.
3. Una hoja de fotos con `jugar.js` y otra con el celular simulado.
4. `Config`, `Locale` y un solo sistema de avisos en pantalla.
5. Límites invisibles del mapa y guardia de cámara.

## Requisitos de la PC

Para el sonido, `~/claude-setup/sound-kit` (biblioteca CC0; la arma la skill `sound-layer`). Node, Python con Pillow y numpy, ffmpeg, git, Blender (modelos). Para voces: tarjeta NVIDIA de 4 GB y el entorno de `tools/voice/README.md`, con faster-whisper para elegir tomas.
