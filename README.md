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

## Cómo trabajar

1. Instalar Rojo 7.4.4 (`aftman install`, o bajar el exe de los releases de rojo-rbx/rojo) y el plugin de Rojo en Studio.
2. En esta carpeta: `rojo serve`
3. En Studio, plugin Rojo > Connect. Los scripts aparecen y se actualizan solos al guardar.
4. La primera vez, pegar `map/BuildMap.lua` en View > Command Bar para crear el mapa. Luego guardar el place.
5. Play con 2 jugadores: Test > Clients and Servers.

El cuaderno se abre con Q.

## Place listo para abrir

`rojo build -o build/base.rbxl && lune run tools/build-place.luau` genera `build/DontTrustTheNeighbors.rbxl` con los scripts y el mapa juntos. Se abre con doble clic en Studio.
