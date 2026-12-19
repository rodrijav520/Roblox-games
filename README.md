# Don't Trust the Neighbors (Tiendita de Noche)

Terror suave cooperativo para Roblox, 1 a 4 jugadores. Turno de noche en una tienda de barrio.

## Estructura

- `src/shared` → ReplicatedStorage > Shared (Config)
- `src/server` → ServerScriptService (GameManager y Modules)
- `src/client` → StarterPlayer > StarterPlayerScripts (UIController)
- `default.project.json` → también crea ReplicatedStorage > Remotes con los 5 RemoteEvents
- `map/BuildMap.lua` → arma la tienda, la calle y la luz. Rojo no toca Workspace, así que esto se corre aparte
- `legacy/` → instaladores viejos de Command Bar (ya no hacen falta con Rojo)
- `docs/` → guía del prototipo y explicación del juego

## Cómo se sincroniza con Studio

Studio trae un MCP integrado (Asistente > … > Configuración > Servidores MCP > Habilitar Studio como servidor MCP). En la PC, `tools/studio-bridge/` habla con él por `%LOCALAPPDATA%\Roblox\mcp.bat`:

- `node sync.js <sha> all --save` mete en Studio los scripts, los RemoteEvents y el mapa de ese commit, leyéndolos del repo con `git show` (el repo va clonado en `../roblox-games`, puede ser sin checkout).
- `node sync.js <sha> <ruta> ... --save` actualiza solo esos archivos.
- `node scenario.js pasos.json` le da Play, sigue los pasos (esperar, teclas, Luau en cliente o servidor, capturas, Output) y lo detiene.
- `node studio.js call <herramienta> args.json` llama cualquier herramienta del MCP.
- `ui.ps1` es el plan B: capturas y clics en pantalla.

El place vive en `DontTrustTheNeighbors.rbxlx`, junto a esos scripts en la PC.

## Con Rojo (opcional)

1. Instalar Rojo 7.4.4 y su plugin de Studio.
2. `rojo serve` en esta carpeta y en Studio, plugin Rojo > Connect.
3. Pegar `map/BuildMap.lua` en la Command Bar una vez para el mapa.

El cuaderno se abre con Q y el reporte de anomalías con R.

## Place listo para abrir

`rojo build -o build/base.rbxl && lune run tools/build-place.luau` genera `build/DontTrustTheNeighbors.rbxl` con los scripts y el mapa juntos.
