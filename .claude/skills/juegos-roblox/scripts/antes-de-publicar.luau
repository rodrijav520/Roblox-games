-- Se corre en modo edicion antes de publicar: node luau.js antes-de-publicar.luau . Solo lee.
local out = {}
local function add(...) table.insert(out, table.concat({...}, " ")) end
for _, s in {workspace, game.ReplicatedStorage, game.ServerStorage, game.StarterGui} do
	local names = {}
	for _, c in s:GetChildren() do table.insert(names, c.Name) end
	add(s.Name .. ":", table.concat(names, ", "))
end
for _, c in workspace:GetChildren() do
	if c.Name:match("^Import_") then add("RESTO DE IMPORTACION:", c.Name, "(cuesta memoria en cada celular; borrar si ya se armo el definitivo)") end
end
local three, scripts, meshes, textures = {}, 0, {}, {}
for _, root in {workspace, game.ReplicatedStorage} do
	for _, d in root:GetDescendants() do
		if d:IsA("SurfaceAppearance") and d.ColorMap ~= "" and d.NormalMap ~= "" then
			local m = d:FindFirstAncestorOfClass("Model")
			three[m and m:GetFullName() or d:GetFullName()] = true
		elseif d:IsA("LuaSourceContainer") and root == workspace then
			scripts += 1
			add("SCRIPT EN EL MAPA:", d:GetFullName())
		elseif d:IsA("MeshPart") then
			meshes[d.MeshId] = true
			if d.TextureID ~= "" then textures[d.TextureID] = true end
		end
	end
end
local function count(t) local n = 0 for _ in t do n += 1 end return n end
add("Mallas distintas", tostring(count(meshes)), "| texturas en mallas", tostring(count(textures)), "| scripts en el mapa", tostring(scripts))
local n = 0
for name in three do n += 1 if n <= 15 then add("SurfaceAppearance con varios mapas (puede salir blanca):", name) end end
if n > 15 then add("... y", tostring(n - 15), "mas") end
return table.concat(out, "\n")
