# Don't Trust the Neighbors

Terror suave cooperativo para Roblox, 1 a 4 jugadores. Turno de noche en una tienda de barrio.

Reglas de trabajo en `CLAUDE.md`. Qué está hecho y qué falta, en `docs/ESTADO.md`.

## Estructura

- `src/shared` → ReplicatedStorage > Shared (Config, textos, sonidos, modelos armados por código)
- `src/server` → ServerScriptService (GameManager y Modules)
- `src/client` → StarterPlayer > StarterPlayerScripts (interfaz y efectos; carpeta UI)
- `default.project.json` → árbol de Rojo y los RemoteEvents de ReplicatedStorage > Remotes
- `map/BuildMap.lua` → arma la tienda, la calle y la luz. Rojo no toca Workspace, así que esto se corre aparte
- `tools/studio-bridge/` → sincronizar y probar en Studio sin Rojo
- `tools/monsters/`, `tools/props/`, `tools/yard/` → modelos de Blender por código (monstruos, muebles y patio)
- `tools/voice/` → guion y generación de las voces
- `tools/video/`, `tools/insignias/` → video de la página e insignias
- `tools/locale_check.py` → busca textos sin traducir
- `legacy/` → instaladores viejos de Command Bar (ya no hacen falta)
- `docs/` → estado, modelos (`ASSETS.md`), tienda con Robux (`MONETIZATION.md`) y guías

## Cómo se sincroniza con Studio

Studio trae un MCP integrado (Asistente > … > Configuración > Servidores MCP > Habilitar Studio como servidor MCP). `tools/studio-bridge/` habla con él por `%LOCALAPPDATA%\Roblox\mcp.bat`. Hace falta Node.

Abre el place del juego (id `96932212060485`) y, desde `tools/studio-bridge/`:

- `node sync.js <sha> all --save` mete en Studio los scripts, los RemoteEvents y el mapa de ese commit, y borra los scripts que ya no existen.
- `node sync.js <sha> <ruta> ... --save` actualiza solo esos archivos (`map/BuildMap.lua` rehace el mapa).
- `node scenario.js pasos.json` le da Play, sigue los pasos (esperar, teclas, Luau en cliente o servidor, capturas, Output) y lo detiene.
- `node studio.js call <herramienta> args.json` llama cualquier herramienta del MCP.
- `ui.ps1` es el plan B: capturas y clics en pantalla.

`sync.js` necesita el sha completo (`git rev-parse HEAD`) y lee los archivos de ese commit: lo que no esté en un commit no llega a Studio. Usa el repo en el que está; si se copió fuera, busca un clon en `../roblox-games`. Antes de escribir comprueba que el Studio conectado tenga el place `96932212060485`; si no, no toca nada.

Guardar en Studio no publica.

## El mapa

`map/BuildMap.lua` borra y rehace `Workspace.Store` y `Workspace.Street`. Lo que se mueva a mano ahí se pierde: hay que llevarlo al script.

- Luz: `LightingStyle = Realistic` y `PrioritizeLightingQuality`. Cuatro luces con sombra dentro de la tienda, para que corra en celular.
- `Store.HeadBlocks`: bloques invisibles sobre los muebles altos para que nadie saque la cabeza por el techo.
- Modelos opcionales en `ServerStorage.Assets.Props` y `Assets.Products`. Si no están, se arman con piezas. En productos, `<Id>R9` manda sobre `<Id>`.
- Materiales opcionales: si en `MaterialService` hay un `MaterialVariant` llamado `R9Floor`, `R9Wall`, `R9Wood`, `R9Metal` o `R9Asphalt`, el mapa lo usa.

## Con Rojo (opcional)

1. Instalar Rojo 7.4.4 y su plugin de Studio.
2. `rojo serve` en esta carpeta y en Studio, plugin Rojo > Connect.
3. Pegar `map/BuildMap.lua` en la Command Bar una vez para el mapa.

El cuaderno se abre con Q y el reporte de anomalías con R.

## Place listo para abrir

`rojo build -o build/base.rbxl && lune run tools/build-place.luau` genera `build/DontTrustTheNeighbors.rbxl` con los scripts y el mapa juntos.
