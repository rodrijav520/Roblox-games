-- SpillArt (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > SpillArt
-- Dibuja manchas en el piso (derrame de soda, agua que gotea del techo, pisadas de lodo): ovalos deformados y
-- superpuestos con borde mas oscuro, brillo y gotas. Si Config.Textures trae la imagen, usa una sola lamina con Decal.
--
-- No crea piezas por su cuenta: recibe make(name, size, cframe, color, props, parent), asi cada servicio decide si se
-- pueden clicar, donde cuelgan y como se borran. num(a, b) es su generador de azar.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local SpillArt = {}

-- Ovalo plano: una esfera aplastada (un Cylinder de Roblox siempre sale redondo)
local function oval(make, parent, name, w, l, position, turn, color, props)
	local p = make(name, Vector3.new(w, 0.05, l), CFrame.new(position) * CFrame.Angles(0, turn, 0), color, props, parent)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1, 0.5, 1)
	mesh.Parent = p
	return p
end

-- Lamina con la imagen propia (nil si todavia no se ha subido)
local function sheet(make, parent, name, key, w, l, cf)
	local id = Config.Textures and Config.Textures[key]
	if not id or id == "" then
		return nil
	end
	local p = make(name, Vector3.new(w, 0.05, l), cf, Color3.new(1, 1, 1), {Transparency = 1}, parent)
	local decal = Instance.new("Decal")
	decal.Texture = id
	decal.Face = Enum.NormalId.Top
	decal.Parent = p
	return p
end

-- Pisada: suela, talon y tres marcas de la punta. cf mira hacia donde camina. Devuelve la suela y todas las piezas.
function SpillArt.Footprint(make, parent, cf, color, scale, transparency)
	scale = scale or 1
	local props = {Transparency = transparency or 0.1, Reflectance = 0.08}
	local art = sheet(make, parent, "Footprint", "Footprint", 0.9 * scale, 1.8 * scale, cf)
	if art then
		return art, {art}
	end
	local function piece(w, l, x, z, turn)
		local p = oval(make, parent, "Footprint", w * scale, l * scale, cf:PointToWorldSpace(Vector3.new(x * scale, 0, z * scale)), 0, color, props)
		p.CFrame = cf * CFrame.new(x * scale, 0, z * scale) * CFrame.Angles(0, turn or 0, 0)
		return p
	end
	local sole = piece(0.72, 1, 0, -0.3)
	local list = {sole, piece(0.5, 0.55, 0, 0.6)}
	for i = -1, 1 do
		table.insert(list, piece(0.18, 0.26, i * 0.22, -0.9 + math.abs(i) * 0.08, i * 0.25))
	end
	return sole, list
end

-- Derrame de soda con centro en pos (piso). Devuelve las manchas (lo que se trapea), ordenadas de un lado al otro.
function SpillArt.Spill(make, parent, pos, num)
	local list = {}
	local function add(p)
		table.insert(list, p)
		return p
	end
	local EDGE = Color3.fromRGB(88, 42, 16)
	local SODA = Color3.fromRGB(146, 80, 32)
	local art = sheet(make, parent, "SpillSheet", "Spill", 5.4, 5.4, CFrame.new(pos + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, num(0, 6.28), 0))
	if art then
		return {art}
	end
	-- Cada lobulo: borde oscuro y encima el liquido un poco mas chico, a otra altura para que no parpadeen
	local lobes = {{0, 0, 2.5, 2}, {0.8, 0.45, 1.7, 1.3}, {-0.85, 0.3, 1.5, 1.8}, {0.25, -0.85, 1.9, 1.1}, {-0.5, -0.6, 1, 1.4}}
	for i, l in ipairs(lobes) do
		local at = pos + Vector3.new(l[1] + num(-0.2, 0.2), 0, l[2] + num(-0.2, 0.2))
		local turn = num(0, 3.14)
		add(oval(make, parent, "SpillEdge", l[3], l[4], at + Vector3.new(0, 0.02 + i * 0.001, 0), turn, EDGE, {Transparency = 0.15, Reflectance = 0.1}))
		add(oval(make, parent, "SpillSoda", l[3] * 0.82, l[4] * 0.8, at + Vector3.new(0, 0.034 + i * 0.001, 0), turn, SODA, {Transparency = 0.3, Reflectance = 0.18}))
	end
	for _ = 1, 3 do
		add(oval(make, parent, "SpillShine", num(0.3, 0.7), num(0.08, 0.16), pos + Vector3.new(num(-0.8, 0.8), 0.055, num(-0.7, 0.7)), num(-0.3, 0.3),
			Color3.fromRGB(255, 232, 196), {Material = Enum.Material.Glass, Transparency = 0.55}))
	end
	-- Gotas y salpicaduras alargadas hacia afuera
	for i = 1, 14 do
		local a = num(0, 6.28)
		local r = num(1.5, 2.8)
		local size = num(0.08, 0.34)
		add(oval(make, parent, "SpillDrop", size, size * (if i <= 4 then 3 else num(0.8, 1.3)),
			pos + Vector3.new(math.cos(a) * r, 0.028, math.sin(a) * r), math.pi / 2 - a, if size > 0.2 then SODA else EDGE, {Transparency = 0.2, Reflectance = 0.14}))
	end
	-- Huellas pegajosas saliendo del charco
	local way = num(0, 6.28)
	local dir = Vector3.new(math.cos(way), 0, math.sin(way))
	local side = Vector3.new(-dir.Z, 0, dir.X)
	for i = 0, 3 do
		local at = pos + dir * (1.9 + i * 0.85) + side * (if i % 2 == 0 then 0.32 else -0.32) + Vector3.new(0, 0.024, 0)
		local _, parts = SpillArt.Footprint(make, parent, CFrame.lookAt(at, at + dir), SODA, 0.6, 0.45 + i * 0.12)
		for _, p in ipairs(parts) do
			add(p)
		end
	end
	table.sort(list, function(a, b)
		return a.Position.X < b.Position.X
	end)
	return list
end

-- Agua oscura que cae del techo
function SpillArt.Puddle(make, parent, pos, num)
	local art = sheet(make, parent, "Puddle", "Puddle", 7, 7, CFrame.new(pos + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, num(0, 6.28), 0))
	if art then
		return art
	end
	local WATER = Color3.fromRGB(14, 17, 22)
	local first = nil
	for i, l in ipairs({{0, 0, 4.4, 3.6}, {1.6, 0.9, 2.8, 2}, {-1.5, 0.7, 2.4, 3}, {0.4, -1.6, 3, 1.8}, {-1.1, -1.2, 1.6, 2.2}}) do
		local at = pos + Vector3.new(l[1] + num(-0.3, 0.3), 0, l[2] + num(-0.3, 0.3))
		local turn = num(0, 3.14)
		local rim = oval(make, parent, "Puddle", l[3] * 1.12, l[4] * 1.14, at + Vector3.new(0, 0.018 + i * 0.001, 0), turn, Color3.fromRGB(36, 38, 40), {Transparency = 0.5})
		oval(make, parent, "Puddle", l[3], l[4], at + Vector3.new(0, 0.032 + i * 0.001, 0), turn, WATER, {Transparency = 0.12, Reflectance = 0.28})
		first = first or rim
	end
	for i = 1, 3 do
		oval(make, parent, "PuddleRipple", 0.5 + i * 0.35, 0.5 + i * 0.35, pos + Vector3.new(0.2, 0.05 - i * 0.002, 0.1), 0,
			Color3.fromRGB(96, 108, 122), {Transparency = 0.7 + i * 0.07, Reflectance = 0.2})
		oval(make, parent, "PuddleShine", num(0.6, 1.4), num(0.06, 0.14), pos + Vector3.new(num(-1.4, 1.4), 0.056, num(-1.2, 1.2)), num(-0.4, 0.4),
			Color3.fromRGB(170, 190, 210), {Material = Enum.Material.Glass, Transparency = 0.6})
	end
	for _ = 1, 10 do
		local a, r, size = num(0, 6.28), num(2.4, 3.6), num(0.1, 0.45)
		oval(make, parent, "PuddleDrop", size, size * num(0.8, 1.6), pos + Vector3.new(math.cos(a) * r, 0.028, math.sin(a) * r), a, WATER, {Transparency = 0.2, Reflectance = 0.2})
	end
	return first
end

return SpillArt
