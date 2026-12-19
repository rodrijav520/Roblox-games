-- Arma build/DontTrustTheNeighbors.rbxl: scripts (via rojo build) + mapa (map/BuildMap.lua).
-- Uso: rojo build -o build/base.rbxl && lune run tools/build-place.luau
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local game = roblox.deserializePlace(fs.readFile("build/base.rbxl"))
local env = {
	game = game,
	workspace = game:GetService("Workspace"),
}
for k, v in roblox do
	env[k] = v
end

local chunk = luau.load(fs.readFile("map/BuildMap.lua"), {
	debugName = "BuildMap",
	environment = env,
})
chunk()

fs.writeFile("build/DontTrustTheNeighbors.rbxl", roblox.serializePlace(game))
print("Listo: build/DontTrustTheNeighbors.rbxl")
