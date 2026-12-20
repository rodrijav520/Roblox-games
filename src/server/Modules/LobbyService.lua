-- LobbyService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > LobbyService
-- Plaza de espera al aire libre (de noche, con nieve) con 4 aros de modo: SOLO, DUO, TRIO y SQUAD. Cuando un aro junta
-- su cantidad de jugadores y se quedan parados unos segundos, empieza una partida con ese modo.
-- Si el juego esta publicado, el grupo viaja a un servidor reservado (del mismo place o de Config.MatchPlaceId);
-- en Studio la partida se juega en este mismo servidor.
-- Todo se construye una sola vez, anclado y sin colisiones donde no hacen falta. Quien esta en cada aro se revisa
-- con un loop (no con Touched) y los letreros solo cambian de texto cuando hace falta.
-- El cliente (LobbyController) pone la nieve, el parpadeo del arbol, las diapositivas de la pantalla y oculta
-- los letreros cuando el jugador no esta en la plaza.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))

local LobbyService = {}

local LOBBY = Config.Lobby
local ORIGIN = LOBBY.Origin
local HALF_X = (LOBBY.Size and LOBBY.Size.X or 160) / 2
local HALF_Z = (LOBBY.Size and LOBBY.Size.Z or 120) / 2

-- Modos y sus aros (coordenadas relativas al centro de la plaza; -Z es el norte, donde esta la pantalla)
local MODES = {
	{Name = "SOLO", Color = Color3.fromRGB(120, 200, 255)},
	{Name = "DUO", Color = Color3.fromRGB(140, 255, 160)},
	{Name = "TRIO", Color = Color3.fromRGB(255, 210, 110)},
	{Name = "SQUAD", Color = Color3.fromRGB(255, 110, 110)},
}
local RING_X = {-48, -16, 16, 48}
local RING_Z = -28
local RING_R = 8
local TREE = Vector3.new(0, 0, 12)   -- el arbol esta al centro-sur; los jugadores aparecen alrededor
local TREE_HEIGHT = 30

-- Parkour: foso en la esquina suroeste de la plaza (coordenadas relativas al centro de la plaza).
-- El piso se corta en esa zona; el que se cae llega al fondo y vuelve a su ultimo checkpoint.
local PIT = {X0 = -65, X1 = -35, Z0 = 19, Z1 = 46, Depth = 6}
local PK_X = (PIT.X0 + PIT.X1) / 2 + 4        -- origen local del recorrido (x)
local PK_Z = (PIT.Z0 + PIT.Z1) / 2            -- origen local del recorrido (z)
local PK_FALL_Y = -3                          -- por debajo de esta altura (relativa al piso) dentro del foso = caida
local PK_REWARD = 10                          -- monedas por terminar, una vez por jugador y servidor

local STATE_COLORS = {
	Waiting = Color3.fromRGB(175, 185, 205),
	Ready = Color3.fromRGB(140, 255, 160),
	Countdown = Color3.fromRGB(255, 210, 110),
	Busy = Color3.fromRGB(255, 110, 110),
}

local SNOW = Color3.fromRGB(234, 240, 249)
local WARM = Color3.fromRGB(255, 214, 150)

local lobby = nil
local signs = {}          -- [mode] = {Players = TextLabel, State = TextLabel, PlayersText, StateText}
local spawnCounter = 0
local teleporting = {}    -- [player] = os.clock() hasta cuando se considera que ya viaja
local teleportHooked = false

---------------------------------------------------------------------
-- Ayudantes de construccion
---------------------------------------------------------------------
-- Pieza anclada. Por defecto no choca ni se puede consultar (decoracion); Solid = true la hace solida.
local function part(parent, name, size, cf, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.SmoothPlastic
	p.Size = size
	p.CFrame = cf
	p.Color = color
	local solid = false
	if props then
		for k, v in pairs(props) do
			if k == "Solid" then
				solid = v
			else
				p[k] = v
			end
		end
	end
	if solid then
		p.CanCollide = true
		p.CanQuery = true
	end
	if p.Material == Enum.Material.Neon or math.max(size.X, size.Y, size.Z) < 1.6 then
		p.CastShadow = false
	end
	p.Parent = parent
	return p
end

local function at(x, y, z)
	return CFrame.new(ORIGIN + Vector3.new(x, y, z))
end

-- Mira desde (x, z) hacia (tx, z2), a nivel del suelo. El frente de la pieza es el -Z local.
local function facing(x, z, tx, tz)
	local from = ORIGIN + Vector3.new(x, 0, z)
	return CFrame.lookAt(from, ORIGIN + Vector3.new(tx, 0, tz))
end

-- Cilindro de pie (en Roblox el eje del cilindro es X, por eso se gira)
local function disc(parent, name, radius, height, center, color, props)
	local p = part(parent, name, Vector3.new(height, radius * 2, radius * 2), center * CFrame.Angles(0, 0, math.pi / 2), color, props)
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, radius * 2, radius * 2)
	return p
end

local function ball(parent, name, diameter, cf, color, props)
	local p = part(parent, name, Vector3.new(diameter, diameter, diameter), cf, color, props)
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(diameter, diameter, diameter)
	return p
end

-- Luz puntual en una pieza invisible
local function lightAt(parent, name, worldPos, color, range, brightness, shadows)
	local a = part(parent, name, Vector3.new(0.4, 0.4, 0.4), CFrame.new(worldPos), color, {Transparency = 1})
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = shadows == true
	l.Parent = a
	return a, l
end

local function textGui(p, face, w, h, ppsOrCanvas)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.LightInfluence = 0
	sg.Brightness = 1.4
	if ppsOrCanvas then
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sg.CanvasSize = ppsOrCanvas
	else
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 40
	end
	sg.Parent = p
	return sg
end

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.TextScaled = true
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Size = UDim2.new(1, 0, 1, 0)
	for k, v in pairs(props or {}) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- Letrero con texto en la cara frontal de una pieza oscura
local function signPart(parent, name, size, cf, text, textColor, font)
	local p = part(parent, name, size, cf, Color3.fromRGB(14, 14, 18))
	local sg = textGui(p, Enum.NormalId.Front, size.X, size.Y)
	label(sg, {Text = text, TextColor3 = textColor, Font = font or Enum.Font.GothamBlack})
	return p
end

---------------------------------------------------------------------
-- Assets opcionales: ReplicatedStorage.Assets.Lobby.<Nombre>
---------------------------------------------------------------------
local function assetSource(name)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Lobby")
	local src = folder and folder:FindFirstChild(name)
	if src and (src:IsA("Model") or src:IsA("BasePart")) then
		return src
	end
	return nil
end

-- Clona el asset, lo escala a la altura pedida y lo apoya en el suelo, centrado en cf. cf puede traer giro.
-- opts.Solid = true deja que las piezas choquen; si no, ninguna choca. Devuelve el modelo o nil si el asset no existe.
local function spawnAsset(name, parent, cf, height, opts)
	local src = assetSource(name)
	if not src then
		return nil
	end
	local ok, model = pcall(function()
		local clone = src:Clone()
		if clone:IsA("BasePart") then
			local m = Instance.new("Model")
			m.Name = name
			clone.Parent = m
			clone = m
		end
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("LuaSourceContainer") then
				d:Destroy()
			end
		end
		-- Planos transparentes con calcomania (el truco barato de los arboles/arbustos gratis): se borran,
		-- porque varios cruzados se ordenan mal y parpadean al mover la camara
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency >= 0.9 and (d:FindFirstChildWhichIsA("Decal") or d:FindFirstChildWhichIsA("Texture")) then
				d:Destroy()
			end
		end
		-- Sin cambio de detalle (LOD) ni streaming por distancia: era una causa del parpadeo del arbol
		pcall(function()
			clone.LevelOfDetail = Enum.ModelLevelOfDetail.Disabled
		end)
		if opts and opts.Persistent then
			pcall(function()
				clone.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			end)
		end
		local _, size = clone:GetBoundingBox()
		if size.Y > 0.01 then
			pcall(function()
				clone:ScaleTo(height / size.Y)
			end)
		end
		clone:PivotTo(cf)
		local bbCF, bbSize = clone:GetBoundingBox()
		local delta = Vector3.new(cf.X - bbCF.X, cf.Y - (bbCF.Y - bbSize.Y / 2), cf.Z - bbCF.Z)
		clone:PivotTo(clone:GetPivot() + delta)
		local solid = opts and opts.Solid == true
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanTouch = false
				d.CanCollide = solid
				d.CanQuery = solid
				if d.Size.Magnitude < 3 then
					d.CastShadow = false
				end
				if d:IsA("MeshPart") then
					d.RenderFidelity = Enum.RenderFidelity.Precise
				end
			elseif d:IsA("Light") then
				d.Shadows = false
			end
		end
		clone.Name = name
		clone.Parent = parent
		return clone
	end)
	if ok then
		return model
	end
	warn("Asset del lobby con problemas (" .. name .. "): " .. tostring(model))
	return nil
end

-- Tamaño del asset ya escalado a una altura (para ponerlo en fila, como las cercas)
local function assetWidth(name, height)
	local src = assetSource(name)
	if not src then
		return nil
	end
	local ok, w = pcall(function()
		local c = src:Clone()
		local size
		if c:IsA("BasePart") then
			size = c.Size
		else
			_, size = c:GetBoundingBox()
		end
		c:Destroy()
		return math.max(size.X, size.Z) * (height / math.max(size.Y, 0.01))
	end)
	return ok and w or nil
end

---------------------------------------------------------------------
-- Piezas de la plaza
---------------------------------------------------------------------
local function buildGround(root)
	local g = Instance.new("Folder")
	g.Name = "Ground"
	g.Parent = root
	-- El piso va en cuatro losas alrededor del foso del parkour (las losas no se montan entre si)
	local fx, fz = HALF_X + 4, HALF_Z + 4
	local function slab(name, x0, x1, z0, z1)
		part(g, name, Vector3.new(x1 - x0, 1, z1 - z0), at((x0 + x1) / 2, -0.5, (z0 + z1) / 2), SNOW, {Material = Enum.Material.Snow, Solid = true})
	end
	slab("FloorW", -fx, PIT.X0, -fz, fz)
	slab("FloorE", PIT.X1, fx, -fz, fz)
	slab("FloorN", PIT.X0, PIT.X1, -fz, PIT.Z0)
	slab("FloorS", PIT.X0, PIT.X1, PIT.Z1, fz)

	local pave = Color3.fromRGB(128, 128, 134)
	local cobble = Color3.fromRGB(108, 104, 104)
	-- Plaza redonda del arbol y caminos
	disc(g, "TreePlaza", 24, 0.24, at(TREE.X, 0, TREE.Z), cobble, {Material = Enum.Material.Cobblestone})
	part(g, "RoadEW", Vector3.new(HALF_X * 1.65, 0.16, 8), at(0, 0, TREE.Z), pave, {Material = Enum.Material.Pavement})
	part(g, "RoadSouth", Vector3.new(8, 0.2, HALF_Z - TREE.Z), at(0, 0, (HALF_Z + TREE.Z) / 2), pave, {Material = Enum.Material.Pavement})
	part(g, "RoadNorth", Vector3.new(HALF_X * 1.75, 0.18, 8), at(0, 0, -12), pave, {Material = Enum.Material.Pavement})
	for mode = 1, 4 do
		local x = RING_X[mode]
		part(g, "Connector" .. mode, Vector3.new(6, 0.14, 18), at(x, 0, -19), pave, {Material = Enum.Material.Pavement})
		disc(g, "RingPlaza" .. mode, RING_R + 3, 0.2, at(x, 0, RING_Z), cobble, {Material = Enum.Material.Cobblestone})
	end
end

-- Muros invisibles (no se sale ni se cae) y cerca visible
local function fenceLine(parent, ax, az, bx, bz)
	local a = ORIGIN + Vector3.new(ax, 0, az)
	local b = ORIGIN + Vector3.new(bx, 0, bz)
	local len = (b - a).Magnitude
	local dir = (b - a).Unit
	local assetW = assetWidth("Fence", 3.5)
	if assetW then
		local n = math.max(1, math.floor(len / assetW + 0.5))
		local made = 0
		for i = 1, n do
			local pos = a + dir * (len * (i - 0.5) / n)
			-- Se asume que el lado largo de la cerca esta en X; si no, el coordinador puede girarla en el asset
			local cf = CFrame.fromMatrix(pos, dir, Vector3.yAxis)
			if spawnAsset("Fence", parent, cf, 3.5) then
				made += 1
			end
		end
		if made > 0 then
			return
		end
	end
	local mid = (a + b) / 2
	local cf = CFrame.lookAt(mid, mid + dir)
	local wood = Color3.fromRGB(190, 176, 152)
	part(parent, "Rail", Vector3.new(0.25, 0.35, len), cf * CFrame.new(0, 1.0, 0), wood, {Material = Enum.Material.Wood})
	part(parent, "Rail", Vector3.new(0.25, 0.35, len), cf * CFrame.new(0, 2.5, 0), wood, {Material = Enum.Material.Wood})
	part(parent, "SnowOnRail", Vector3.new(0.4, 0.15, len), cf * CFrame.new(0, 2.75, 0), SNOW, {Material = Enum.Material.Snow})
	local count = math.max(2, math.floor(len / 7) + 1)
	for i = 0, count - 1 do
		local pos = a + dir * (len * i / (count - 1))
		part(parent, "Post", Vector3.new(0.6, 3.4, 0.6), CFrame.new(pos + Vector3.new(0, 1.7, 0)), wood, {Material = Enum.Material.Wood})
	end
end

local function buildBoundary(root)
	local f = Instance.new("Folder")
	f.Name = "Boundary"
	f.Parent = root
	local clear = {Transparency = 1, Solid = true}
	part(f, "WallN", Vector3.new(HALF_X * 2 + 12, 90, 4), at(0, 45, -HALF_Z - 1.5), Color3.new(), clear)
	part(f, "WallS", Vector3.new(HALF_X * 2 + 12, 90, 4), at(0, 45, HALF_Z + 1.5), Color3.new(), clear)
	part(f, "WallW", Vector3.new(4, 90, HALF_Z * 2 + 12), at(-HALF_X - 1.5, 45, 0), Color3.new(), clear)
	part(f, "WallE", Vector3.new(4, 90, HALF_Z * 2 + 12), at(HALF_X + 1.5, 45, 0), Color3.new(), clear)
	part(f, "Roof", Vector3.new(HALF_X * 2 + 12, 2, HALF_Z * 2 + 12), at(0, 91, 0), Color3.new(), clear)

	local fences = Instance.new("Folder")
	fences.Name = "Fences"
	fences.Parent = f
	local fx, fz = HALF_X - 1, HALF_Z - 1
	fenceLine(fences, -fx, -fz, fx, -fz)
	fenceLine(fences, -fx, fz, fx, fz)
	fenceLine(fences, -fx, -fz, -fx, fz)
	fenceLine(fences, fx, -fz, fx, fz)
end

-- Edificio bajo. frame = base del edificio, mirando hacia la plaza (el frente es el -Z local).
local function building(parent, name, frame, w, h, d, wall, opts)
	opts = opts or {}
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	if not opts.NoAsset then
		local pos = frame.Position
		if spawnAsset("Building", model, CFrame.new(pos) * (frame - frame.Position), h * 1.3, {Solid = true}) then
			return model
		end
	end
	part(model, "Body", Vector3.new(w, h, d), frame * CFrame.new(0, h / 2, 0), wall, {Material = Enum.Material.Brick, Solid = true})
	part(model, "RoofSnow", Vector3.new(w + 1, 0.9, d + 1), frame * CFrame.new(0, h + 0.45, 0), SNOW, {Material = Enum.Material.Snow, Solid = true})
	local front = -d / 2 - 0.1
	local cols = math.max(2, math.floor((w - 4) / 6))
	for i = 1, cols do
		local x = -w / 2 + w * (i - 0.5) / cols
		local lit = (i + #name) % 3 ~= 0
		part(model, "Window", Vector3.new(3, 3.2, 0.2), frame * CFrame.new(x, h * 0.62, front), if lit then WARM else Color3.fromRGB(40, 44, 56),
			{Material = if lit then Enum.Material.Neon else Enum.Material.Glass})
		part(model, "WindowFrame", Vector3.new(3.6, 3.8, 0.15), frame * CFrame.new(x, h * 0.62, front + 0.08), Color3.fromRGB(60, 50, 44))
	end
	part(model, "Door", Vector3.new(2.8, 4.6, 0.3), frame * CFrame.new(w * 0.3, 2.3, front), Color3.fromRGB(70, 44, 34), {Material = Enum.Material.Wood})
	if opts.Light then
		lightAt(model, "Glow", (frame * CFrame.new(0, h * 0.55, -d / 2 - 3)).Position, WARM, 16, 1.1, false)
	end
	if opts.Garland then
		local colors = {Color3.fromRGB(255, 80, 80), Color3.fromRGB(255, 205, 80), Color3.fromRGB(90, 160, 255), Color3.fromRGB(120, 255, 150)}
		local n = math.floor((w - 2) / 2.6)
		for i = 0, n do
			local x = -w / 2 + 1 + (w - 2) * i / n
			ball(model, "Bulb", 0.6, frame * CFrame.new(x, h - 0.3 + math.sin(i * 1.7) * 0.15, -d / 2 - 0.6), colors[i % 4 + 1], {Material = Enum.Material.Neon})
		end
	end
	return model
end

local function buildStoreFront(root)
	local frame = facing(-73, TREE.Z, 0, TREE.Z)
	local w, h, d = 36, 11, 14
	local model = building(root, "StoreFront", frame, w, h, d, Color3.fromRGB(92, 60, 52), {NoAsset = true, Garland = true})
	-- Ventanales grandes, puerta y letrero
	local front = -d / 2 - 0.2
	for _, x in ipairs({-9, 9}) do
		part(model, "BigWindow", Vector3.new(11, 5, 0.2), frame * CFrame.new(x, 3.8, front), Color3.fromRGB(255, 226, 170), {Material = Enum.Material.Neon, Transparency = 0.12})
		part(model, "BigWindowFrame", Vector3.new(11.8, 5.8, 0.2), frame * CFrame.new(x, 3.8, front + 0.08), Color3.fromRGB(40, 30, 26))
	end
	part(model, "StoreDoor", Vector3.new(3.4, 6.2, 0.3), frame * CFrame.new(0, 3.1, front), Color3.fromRGB(46, 70, 52), {Material = Enum.Material.Wood})
	signPart(model, "StoreSign", Vector3.new(22, 3, 0.4), frame * CFrame.new(0, h - 1.2, -d / 2 - 0.35), "ALICE'S CORNER STORE", Color3.fromRGB(255, 226, 150))
	signPart(model, "OpenSign", Vector3.new(3.4, 1.2, 0.2), frame * CFrame.new(5, 4.4, front - 0.1), "OPEN", Color3.fromRGB(255, 70, 70))
	-- Toldo a rayas
	for i = 1, 6 do
		local x = -15 + (i - 0.5) * 5
		part(model, "Awning", Vector3.new(5, 0.35, 4), frame * CFrame.new(x, 8.2, -d / 2 - 1.8) * CFrame.Angles(math.rad(-14), 0, 0),
			if i % 2 == 0 then Color3.fromRGB(235, 235, 235) else Color3.fromRGB(190, 40, 44), {Material = Enum.Material.Fabric})
	end
	lightAt(model, "StoreGlow", (frame * CFrame.new(0, 4, -d / 2 - 5)).Position, Color3.fromRGB(255, 205, 140), 28, 2, false)
end

local function buildBuildings(root)
	local f = Instance.new("Folder")
	f.Name = "Buildings"
	f.Parent = root
	buildStoreFront(f)
	-- x, z, ancho, fondo, alto, color
	local list = {
		{-74, -30, 22, 12, 9, Color3.fromRGB(112, 74, 62), true, false},
		{-74, 46, 22, 12, 10, Color3.fromRGB(78, 88, 104), false, true},
		{74, -30, 22, 12, 10, Color3.fromRGB(96, 82, 70), false, true},
		{74, 46, 22, 12, 9, Color3.fromRGB(120, 92, 70), true, false},
		{-52, 53, 20, 10, 8, Color3.fromRGB(84, 96, 88), false, false},
		{-28, 53, 20, 10, 10, Color3.fromRGB(116, 66, 60), true, true},
		{28, 53, 20, 10, 9, Color3.fromRGB(70, 82, 100), false, false},
		{52, 53, 20, 10, 8, Color3.fromRGB(104, 84, 76), true, true},
		{-70, -52, 16, 10, 8, Color3.fromRGB(90, 80, 96), false, false},
		{70, -52, 16, 10, 9, Color3.fromRGB(100, 76, 70), false, false},
	}
	for i, b in ipairs(list) do
		-- Los de los lados miran de frente al centro; los de abajo, hacia el arbol
		local frame = if math.abs(b[1]) > 60 then facing(b[1], b[2], 0, b[2]) else facing(b[1], b[2], 0, TREE.Z)
		building(f, "Building" .. i, frame, b[3], b[5], b[4], b[6], {Light = b[7], Garland = b[8]})
	end
end

---------------------------------------------------------------------
-- Arbol de Navidad, regalos, muñeco de nieve, faroles, bancos
---------------------------------------------------------------------
local BALL_COLORS = {
	Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 205, 80), Color3.fromRGB(90, 160, 255),
	Color3.fromRGB(255, 110, 200), Color3.fromRGB(110, 255, 220), Color3.fromRGB(255, 160, 60),
}

local function buildTree(root)
	local tree = Instance.new("Model")
	tree.Name = "Tree"
	-- Sin LOD ni streaming por distancia: si no, el arbol cambiaba de detalle (parpadeaba) al acercarse
	pcall(function()
		tree.LevelOfDetail = Enum.ModelLevelOfDetail.Disabled
		tree.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end)
	tree.Parent = root
	local lights = Instance.new("Folder")
	lights.Name = "TreeLights"
	lights.Parent = tree
	local glows = Instance.new("Folder")
	glows.Name = "TreeGlow"
	glows.Parent = tree
	local x, z = TREE.X, TREE.Z

	-- El asset ChristmasTree son 8 planos de calcomania transparente cruzados (parpadean al mover la camara):
	-- el arbol se arma siempre con piezas opacas, sin usar ese modelo.
	local usedAsset = nil
	if usedAsset then
		-- Solo el tronco choca, para que nadie quede atrapado dentro de las ramas
		disc(tree, "TrunkCollider", 2.5, 8, at(x, 4, z), Color3.new(), {Transparency = 1, Solid = true})
	else
		disc(tree, "Trunk", 1.9, 5, at(x, 2.5, z), Color3.fromRGB(88, 58, 36), {Material = Enum.Material.Wood, Solid = true})
		local tiers = 15
		for i = 0, tiers - 1 do
			local r = 9 * (1 - i / tiers) + 0.7
			local shade = if i % 2 == 0 then Color3.fromRGB(26, 88, 46) else Color3.fromRGB(34, 104, 54)
			disc(tree, "Tier" .. i, r, 2.1, at(x, 1.6 + i * 1.75, z), shade, {Material = Enum.Material.Grass, Solid = i < 3})
		end
		-- Bolitas de neon en espiral (el cliente las hace parpadear)
		local count = 54
		for k = 1, count do
			local y = 3 + (k / count) * 23
			local i = (y - 1.6) / 1.75
			local r = math.max(1.1, 9 * (1 - i / tiers) + 0.7 + 0.35)
			local a = k * 2.4
			local bc = BALL_COLORS[k % #BALL_COLORS + 1]
			local b = ball(lights, "Light", 0.75, at(x + math.cos(a) * r, y, z + math.sin(a) * r), bc, {Material = Enum.Material.Neon})
			b:SetAttribute("Group", k % 3)
			b:SetAttribute("Base", bc)   -- el cliente parte de este color, no del actual (que puede estar atenuado)
		end
	end

	-- Estrella
	local topY = TREE_HEIGHT - 0.5
	-- Las dos puntas de la estrella tienen grosor distinto: con el mismo grosor las caras coincidian
	-- (z-fighting) y la estrella parpadeaba al moverse la camara
	local star = part(tree, "Star", Vector3.new(2.6, 2.6, 0.7), at(x, topY, z) * CFrame.Angles(0, 0, math.rad(45)), Color3.fromRGB(255, 226, 120), {Material = Enum.Material.Neon})
	part(tree, "StarB", Vector3.new(2.6, 2.6, 0.5), at(x, topY, z), Color3.fromRGB(255, 226, 120), {Material = Enum.Material.Neon})
	local sl = Instance.new("PointLight")
	sl.Color = Color3.fromRGB(255, 226, 150)
	sl.Range = 26
	sl.Brightness = 1.6
	sl.Shadows = false
	sl.Parent = star

	-- Luces de colores que bañan el arbol, el suelo y los regalos (sin sombras). Son pocas a proposito:
	-- con muchas luces solapadas el motor las prioriza por distancia y las enciende y apaga al caminar.
	local glowDefs = {
		{Color3.fromRGB(255, 90, 90), 7, 5, 0.0},
		{Color3.fromRGB(100, 170, 255), 13, 4, 2.1},
		{Color3.fromRGB(255, 210, 120), 5, 0, 0},
	}
	for i, g in ipairs(glowDefs) do
		local a = g[4]
		local _, l = lightAt(glows, "Glow" .. i, ORIGIN + Vector3.new(x + math.cos(a) * g[3], g[2], z + math.sin(a) * g[3]), g[1], 22, 1.2, false)
		l:SetAttribute("Base", 1.2)
	end
end

local function buildGifts(root)
	local f = Instance.new("Folder")
	f.Name = "Gifts"
	f.Parent = root
	local rng = Random.new(1219)
	local colors = {
		{Color3.fromRGB(190, 40, 48), Color3.fromRGB(240, 220, 130)},
		{Color3.fromRGB(34, 110, 62), Color3.fromRGB(235, 235, 235)},
		{Color3.fromRGB(50, 90, 180), Color3.fromRGB(240, 220, 130)},
		{Color3.fromRGB(235, 235, 235), Color3.fromRGB(190, 40, 48)},
		{Color3.fromRGB(150, 70, 170), Color3.fromRGB(235, 235, 235)},
	}
	local count = 12
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + rng:NextNumber(-0.18, 0.18)
		local r = rng:NextNumber(10.8, 13.4)
		local s = rng:NextNumber(2, 3.2)
		local gx, gz = TREE.X + math.cos(a) * r, TREE.Z + math.sin(a) * r
		local cf = at(gx, 0, gz) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
		if not spawnAsset("Gift", f, cf, s, {Solid = true}) then
			local c = colors[i % #colors + 1]
			local h = s * rng:NextNumber(0.8, 1.1)
			part(f, "Box", Vector3.new(s, h, s), cf * CFrame.new(0, h / 2, 0), c[1], {Solid = true})
			part(f, "RibbonA", Vector3.new(s + 0.08, h + 0.08, 0.35), cf * CFrame.new(0, h / 2, 0), c[2])
			part(f, "RibbonB", Vector3.new(0.35, h + 0.08, s + 0.08), cf * CFrame.new(0, h / 2, 0), c[2])
			part(f, "Bow", Vector3.new(0.9, 0.6, 0.9), cf * CFrame.new(0, h + 0.3, 0), c[2])
		end
	end
end

local function buildSnowman(root, x, z)
	local m = Instance.new("Model")
	m.Name = "Snowman"
	m.Parent = root
	local face = facing(x, z, TREE.X, TREE.Z)
	if spawnAsset("Snowman", m, face, 7, {Solid = true}) then
		return
	end
	local mat = Enum.Material.Snow
	ball(m, "Base", 4.8, face * CFrame.new(0, 2.4, 0), SNOW, {Material = mat, Solid = true})
	ball(m, "Middle", 3.6, face * CFrame.new(0, 5.5, 0), SNOW, {Material = mat})
	ball(m, "Head", 2.6, face * CFrame.new(0, 8.0, 0), SNOW, {Material = mat})
	ball(m, "EyeL", 0.35, face * CFrame.new(-0.5, 8.3, -1.2), Color3.fromRGB(20, 20, 20))
	ball(m, "EyeR", 0.35, face * CFrame.new(0.5, 8.3, -1.2), Color3.fromRGB(20, 20, 20))
	part(m, "Nose", Vector3.new(0.35, 0.35, 1.3), face * CFrame.new(0, 7.95, -1.7), Color3.fromRGB(255, 130, 30))
	for i = 1, 3 do
		ball(m, "Button", 0.35, face * CFrame.new(0, 6.2 - i * 0.8, -1.75 + i * 0.05), Color3.fromRGB(20, 20, 20))
	end
	disc(m, "Scarf", 1.5, 0.5, face * CFrame.new(0, 6.7, 0), Color3.fromRGB(190, 40, 48), {Material = Enum.Material.Fabric})
	disc(m, "HatBrim", 1.7, 0.2, face * CFrame.new(0, 9.2, 0), Color3.fromRGB(24, 24, 28))
	disc(m, "Hat", 1.1, 1.5, face * CFrame.new(0, 10, 0), Color3.fromRGB(24, 24, 28))
	lightAt(m, "Glow", (face * CFrame.new(0, 5, -4)).Position, Color3.fromRGB(200, 220, 255), 14, 0.6, false)
end

local function buildLamps(root)
	local f = Instance.new("Folder")
	f.Name = "Lamps"
	f.Parent = root
	-- Ningun farol da sombras: las luces con sombra se encienden por distancia a la camara y,
	-- al caminar cerca del arbol, cambiaban de una a otra (parpadeo del arbol y del suelo)
	local spots = {
		{-30, 6}, {30, 6}, {-46, 6}, {46, 6}, {-62, 6}, {62, 6},
		{0, -21}, {-32, -21}, {32, -21}, {-64, -21}, {64, -21},
		{-9, 44}, {9, 44}, {-9, 56}, {9, 56},
	}
	local pole = Color3.fromRGB(34, 36, 40)
	for _, s in ipairs(spots) do
		local x, z = s[1], s[2]
		local m = Instance.new("Model")
		m.Name = "Lamp"
		m.Parent = f
		if spawnAsset("LampPost", m, at(x, 0, z), 12.5, {Solid = true}) then
			lightAt(m, "Light", ORIGIN + Vector3.new(x, 11, z), Color3.fromRGB(255, 200, 130), 24, 1.6, false)
		else
			part(m, "Base", Vector3.new(1.4, 0.8, 1.4), at(x, 0.4, z), pole, {Material = Enum.Material.Metal})
			part(m, "Pole", Vector3.new(0.5, 11.4, 0.5), at(x, 6, z), pole, {Material = Enum.Material.Metal, Solid = true})
			part(m, "Cap", Vector3.new(2.2, 0.4, 2.2), at(x, 12.8, z), pole, {Material = Enum.Material.Metal})
			part(m, "CapSnow", Vector3.new(1.9, 0.25, 1.9), at(x, 13.1, z), SNOW, {Material = Enum.Material.Snow})
			local head = part(m, "Lantern", Vector3.new(1.4, 1.7, 1.4), at(x, 11.9, z), Color3.fromRGB(255, 208, 140), {Material = Enum.Material.Neon})
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(255, 200, 130)
			l.Range = 24
			l.Brightness = 1.6
			l.Shadows = false
			l.Parent = head
		end
	end
end

local function buildBenches(root)
	local f = Instance.new("Folder")
	f.Name = "Benches"
	f.Parent = root
	local spots = {{-34, -4}, {34, -4}, {-24, 30}, {30, 28}, {-12, 46}, {12, 46}, {-58, -4}, {58, -4}}
	for _, s in ipairs(spots) do
		local face = facing(s[1], s[2], TREE.X, TREE.Z)
		local m = Instance.new("Model")
		m.Name = "Bench"
		m.Parent = f
		if not spawnAsset("Bench", m, face, 2.6, {Solid = true}) then
			local wood = Color3.fromRGB(116, 78, 48)
			local iron = Color3.fromRGB(32, 34, 38)
			part(m, "Seat", Vector3.new(4.6, 0.3, 1.5), face * CFrame.new(0, 1.5, 0), wood, {Material = Enum.Material.Wood, Solid = true})
			part(m, "Back", Vector3.new(4.6, 1.2, 0.25), face * CFrame.new(0, 2.3, 0.7) * CFrame.Angles(math.rad(-8), 0, 0), wood, {Material = Enum.Material.Wood})
			part(m, "LegL", Vector3.new(0.25, 1.5, 1.3), face * CFrame.new(-2.1, 0.75, 0), iron, {Material = Enum.Material.Metal})
			part(m, "LegR", Vector3.new(0.25, 1.5, 1.3), face * CFrame.new(2.1, 0.75, 0), iron, {Material = Enum.Material.Metal})
			part(m, "SnowSeat", Vector3.new(4.2, 0.12, 1.2), face * CFrame.new(0, 1.71, 0), SNOW, {Material = Enum.Material.Snow})
		end
	end
end

---------------------------------------------------------------------
-- Parkour navideño: foso en la esquina suroeste con un recorrido de plataformas (se sube hasta ~24 studs).
-- Alcanza para 5 o 6 jugadores a la vez (plataformas de 6x6 o mas). Los checkpoints, la caida y la meta se
-- revisan con un loop del servidor (no con Touched). Todo vive en workspace.Lobby.Parkour.
-- Coordenadas locales (X, Y = altura de la cara de arriba, Z) con origen en PK_X, PK_Z de la plaza.
-- Saltos: separacion horizontal entre bordes <= 4 studs y subida <= 1.5 (el salto normal llega a 8 y 6).
---------------------------------------------------------------------
local PK_THICK = 1.2
local PK_PLATFORMS = {
	{Id = "A1", Kind = "Gift", X = 7, Y = 1.5, Z = 9, SX = 6, SZ = 6},
	{Id = "A2", Kind = "Snow", X = -2.5, Y = 3, Z = 9, SX = 6, SZ = 6},
	{Id = "A3", Kind = "Gift", X = -12, Y = 4.5, Z = 9, SX = 6, SZ = 6},
	{Id = "CP1", Kind = "Check", Check = 1, X = -14.5, Y = 6, Z = 0.5, SX = 8, SZ = 8, Face = Vector3.new(0, 0, -1)},
	{Id = "B1", Kind = "Candy", X = -15, Y = 7.5, Z = -10, SX = 6, SZ = 6},
	{Id = "M1", Kind = "Ice", X = -5, Y = 9, Z = -10, SX = 7, SZ = 6, Move = {Axis = "X", To = 3, Time = 3.4}},
	{Id = "B2", Kind = "Snow", X = 12, Y = 10.5, Z = -10, SX = 6, SZ = 6},
	{Id = "B3", Kind = "Gift", X = 12, Y = 12, Z = -1.5, SX = 6, SZ = 6},
	{Id = "CP2", Kind = "Check", Check = 2, X = 2, Y = 13.5, Z = -1.5, SX = 7, SZ = 7, Face = Vector3.new(-1, 0, 0)},
	{Id = "SP", Kind = "Snow", X = -10.5, Y = 15, Z = 0, SX = 12, SZ = 12, Spinner = {Speed = 1.1}},
	{Id = "CV", Kind = "Conveyor", X = -9, Y = 16.5, Z = -10.5, SX = 12, SZ = 4.5, Flow = Vector3.new(-6, 0, 0)},
	{Id = "CP3", Kind = "Check", Check = 3, X = 3, Y = 18, Z = -10.5, SX = 6, SZ = 6, Face = Vector3.new(1, 0, 0)},
	{Id = "D2", Kind = "Ice", X = 12, Y = 19.5, Z = -10.5, SX = 6, SZ = 6},
	{Id = "D3", Kind = "Candy", X = 12, Y = 21, Z = -2, SX = 6, SZ = 6},
	{Id = "M2", Kind = "Gift", X = 12, Y = 22.5, Z = 6, SX = 6, SZ = 6, Move = {Axis = "Z", To = 11, Time = 3.2, Delay = 1}},
	{Id = "FIN", Kind = "Finish", X = 2, Y = 24, Z = 8, SX = 10, SZ = 10},
}
local PK_START = {X = 14.5, Z = 7}   -- tapete de salida, sobre el piso
local PK_GIFT_PAIRS = {
	{Color3.fromRGB(190, 40, 48), Color3.fromRGB(240, 220, 130)},
	{Color3.fromRGB(34, 110, 62), Color3.fromRGB(235, 235, 235)},
	{Color3.fromRGB(50, 90, 180), Color3.fromRGB(240, 220, 130)},
	{Color3.fromRGB(150, 70, 170), Color3.fromRGB(235, 235, 235)},
}
local PK_CHECKS = {}     -- [indice] = definicion de checkpoint
local PK_FINISH = nil
for _, d in ipairs(PK_PLATFORMS) do
	if d.Check then
		PK_CHECKS[d.Check] = d
	elseif d.Kind == "Finish" then
		PK_FINISH = d
	end
end

local pkChecks = {}      -- [player] = indice del ultimo checkpoint (nil = la salida)
local pkRewarded = {}    -- [player] = true si ya cobro las monedas en este servidor
local pkOnFinish = {}    -- [player] = true mientras sigue parado en la meta (para premiar una sola vez por llegada)
local pkFinishPart = nil

local function pk(x, y, z)
	return ORIGIN + Vector3.new(PK_X + x, y, PK_Z + z)
end

local function pkStartCF()
	local p = pk(PK_START.X, 3.4, PK_START.Z)
	return CFrame.lookAt(p, p + Vector3.new(-1, 0, 0))
end

-- Franjas de neon en el borde de arriba (solo adorno, no chocan)
local function edgeStrips(parent, d, color)
	local y = d.Y + 0.02
	local hx, hz = d.SX / 2 - 0.25, d.SZ / 2 - 0.25
	local nope = {Material = Enum.Material.Neon, CastShadow = false}
	for _, s in ipairs({-1, 1}) do
		part(parent, d.Id .. "EdgeZ", Vector3.new(d.SX - 0.5, 0.12, 0.3), CFrame.new(pk(d.X, y, d.Z + s * hz)), color, nope)
		part(parent, d.Id .. "EdgeX", Vector3.new(0.3, 0.12, d.SZ - 1.1), CFrame.new(pk(d.X + s * hx, y, d.Z)), color, nope)
	end
end

-- Borde dibujado en la cara de arriba (para las plataformas que se mueven: son una sola pieza)
local function topBorder(p, color)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.Parent = p
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, -12, 1, -12)
	f.Position = UDim2.new(0, 6, 0, 6)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Parent = sg
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Thickness = 5
	st.Parent = f
end

local function topText(p, text, color, d)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.Parent = p
	label(sg, {Text = text, TextColor3 = color, Font = Enum.Font.GothamBlack, Size = UDim2.new(0.8, 0, 0.3, 0), Position = UDim2.new(0.1, 0, 0.35, 0)})
end

local function candyPole(parent, name, wx, wz, height)
	local n = 8
	for i = 1, n do
		disc(parent, name, 0.35, height / n, CFrame.new(ORIGIN + Vector3.new(wx, (i - 0.5) * height / n, wz)),
			if i % 2 == 0 then Color3.fromRGB(235, 235, 235) else Color3.fromRGB(200, 40, 48))
	end
	ball(parent, name .. "Top", 0.9, CFrame.new(ORIGIN + Vector3.new(wx, height + 0.2, wz)), Color3.fromRGB(255, 226, 120), {Material = Enum.Material.Neon})
end

local function buildPlatform(parent, d, index)
	local cf = CFrame.new(pk(d.X, d.Y - PK_THICK / 2, d.Z))
	local size = Vector3.new(d.SX, PK_THICK, d.SZ)
	local kind = d.Kind
	local main
	local moving = d.Move ~= nil
	if kind == "Gift" then
		local c = PK_GIFT_PAIRS[index % #PK_GIFT_PAIRS + 1]
		main = part(parent, d.Id, size, cf, c[1], {Solid = true})
		if moving then
			topBorder(main, c[2])
		else
			part(parent, d.Id .. "RibbonA", Vector3.new(d.SX + 0.1, PK_THICK + 0.1, 0.9), cf, c[2], {CastShadow = false})
			part(parent, d.Id .. "RibbonB", Vector3.new(0.9, PK_THICK + 0.1, d.SZ + 0.1), cf, c[2], {CastShadow = false})
		end
	elseif kind == "Snow" then
		main = part(parent, d.Id, size, cf, SNOW, {Material = Enum.Material.Snow, Solid = true})
		if not moving then
			edgeStrips(parent, d, Color3.fromRGB(120, 210, 255))
		end
	elseif kind == "Ice" then
		main = part(parent, d.Id, size, cf, Color3.fromRGB(170, 215, 245), {Material = Enum.Material.Ice, Solid = true})
		if moving then
			topBorder(main, Color3.fromRGB(255, 255, 255))
		else
			edgeStrips(parent, d, Color3.fromRGB(210, 240, 255))
		end
	elseif kind == "Candy" then
		main = part(parent, d.Id, size, cf, Color3.fromRGB(240, 240, 240), {Solid = true})
		for i = -1, 1, 2 do
			part(parent, d.Id .. "Stripe", Vector3.new(d.SX / 6, PK_THICK + 0.1, d.SZ + 0.1), cf * CFrame.new(i * d.SX / 3, 0, 0),
				Color3.fromRGB(200, 40, 48), {CastShadow = false})
		end
		part(parent, d.Id .. "StripeC", Vector3.new(d.SX / 6, PK_THICK + 0.1, d.SZ + 0.1), cf, Color3.fromRGB(200, 40, 48), {CastShadow = false})
	elseif kind == "Conveyor" then
		main = part(parent, d.Id, size, cf, Color3.fromRGB(46, 54, 78), {Solid = true})
		main.AssemblyLinearVelocity = d.Flow
		local n = math.floor(d.SX / 2)
		for i = 1, n do
			part(parent, d.Id .. "Chevron", Vector3.new(0.5, 0.12, d.SZ - 0.8), CFrame.new(pk(d.X - d.SX / 2 + (i - 0.5) * d.SX / n, d.Y + 0.02, d.Z)),
				if i % 2 == 0 then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(255, 90, 90), {Material = Enum.Material.Neon, CastShadow = false})
		end
	elseif kind == "Check" then
		main = part(parent, d.Id, size, cf, Color3.fromRGB(28, 96, 58), {Solid = true})
		edgeStrips(parent, d, Color3.fromRGB(255, 226, 120))
		topText(main, "CHECKPOINT", Color3.fromRGB(255, 244, 200), d)
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(150, 255, 170)
		l.Range = 12
		l.Brightness = 0.9
		l.Shadows = false
		l.Parent = main
	elseif kind == "Finish" then
		main = part(parent, d.Id, size, cf, Color3.fromRGB(226, 184, 70), {Material = Enum.Material.Metal, Solid = true})
		edgeStrips(parent, d, Color3.fromRGB(255, 255, 255))
		topText(main, "FINISH", Color3.fromRGB(120, 24, 28), d)
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 226, 150)
		l.Range = 16
		l.Brightness = 1.2
		l.Shadows = false
		l.Parent = main
		-- Arbolito y campana de adorno en una esquina (no chocan)
		for t = 0, 2 do
			disc(parent, "FinishTree", 1.7 - t * 0.5, 1.2, CFrame.new(pk(d.X - 3.4, d.Y + 0.6 + t * 0.9, d.Z + 3.4)), Color3.fromRGB(26, 96, 50), {CastShadow = false})
		end
		ball(parent, "FinishStar", 0.7, CFrame.new(pk(d.X - 3.4, d.Y + 3.4, d.Z + 3.4)), Color3.fromRGB(255, 226, 120), {Material = Enum.Material.Neon})
		ball(parent, "Bell", 1.4, CFrame.new(pk(d.X + 3.2, d.Y + 1.7, d.Z + 3.2)), Color3.fromRGB(240, 200, 80), {Material = Enum.Material.Metal, CastShadow = false})
		pkFinishPart = main
	end
	main:SetAttribute("PkId", d.Id)

	-- Plataformas que van y vienen (suave, con TweenService). Los jugadores se suben a ellas.
	if moving then
		local offset = if d.Move.Axis == "X" then Vector3.new(d.Move.To - d.X, 0, 0) else Vector3.new(0, 0, d.Move.To - d.Z)
		local info = TweenInfo.new(d.Move.Time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, d.Move.Delay or 0)
		TweenService:Create(main, info, {CFrame = main.CFrame + offset}):Play()
	end
	return main
end

-- Barra giratoria sobre la plataforma grande: lenta y baja (se salta), para que en celular sea facil
local function buildSpinner(parent, d, spinners)
	local base = CFrame.new(pk(d.X, d.Y + 0.7, d.Z))
	local bar = part(parent, "SpinnerBar", Vector3.new(10.5, 1.2, 1.2), base, Color3.fromRGB(200, 40, 48), {Material = Enum.Material.SmoothPlastic, Solid = true})
	local stripe = Instance.new("SurfaceGui")
	stripe.Face = Enum.NormalId.Top
	stripe.LightInfluence = 0
	stripe.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	stripe.PixelsPerStud = 24
	stripe.Parent = bar
	for i = 0, 4 do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(245, 245, 245)
		f.Size = UDim2.new(0.1, 0, 1, 0)
		f.Position = UDim2.new(0.1 + i * 0.2, 0, 0, 0)
		f.Parent = stripe
	end
	disc(parent, "SpinnerHub", 1.1, 1.6, CFrame.new(pk(d.X, d.Y + 0.8, d.Z)), Color3.fromRGB(255, 226, 120), {Material = Enum.Material.Neon, CastShadow = false})
	table.insert(spinners, {Part = bar, Base = base, Speed = d.Spinner.Speed})
end

local function buildParkour(root)
	local m = Instance.new("Model")
	m.Name = "Parkour"
	m.Parent = root

	-- Foso (se ve una pared de nieve; el fondo es solo para que no se vea el vacio)
	local w = PIT.X1 - PIT.X0
	local h = PIT.Z1 - PIT.Z0
	local wall = Color3.fromRGB(196, 210, 232)
	part(m, "PitFloor", Vector3.new(w, 1, h), at((PIT.X0 + PIT.X1) / 2, -PIT.Depth - 0.5, (PIT.Z0 + PIT.Z1) / 2), Color3.fromRGB(150, 170, 205), {Material = Enum.Material.Snow, Solid = true})
	local cy = -PIT.Depth / 2
	local cx, cz = (PIT.X0 + PIT.X1) / 2, (PIT.Z0 + PIT.Z1) / 2
	part(m, "PitWallW", Vector3.new(1, PIT.Depth, h), at(PIT.X0 + 0.5, cy, cz), wall, {Material = Enum.Material.Snow, Solid = true})
	part(m, "PitWallE", Vector3.new(1, PIT.Depth, h), at(PIT.X1 - 0.5, cy, cz), wall, {Material = Enum.Material.Snow, Solid = true})
	part(m, "PitWallN", Vector3.new(w - 2, PIT.Depth, 1), at(cx, cy, PIT.Z0 + 0.5), wall, {Material = Enum.Material.Snow, Solid = true})
	part(m, "PitWallS", Vector3.new(w - 2, PIT.Depth, 1), at(cx, cy, PIT.Z1 - 0.5), wall, {Material = Enum.Material.Snow, Solid = true})
	-- Postes de bastón de caramelo en las cuatro esquinas del foso
	for _, c in ipairs({{PIT.X0 + 0.2, PIT.Z0 + 0.2}, {PIT.X1 - 0.2, PIT.Z0 + 0.2}, {PIT.X0 + 0.2, PIT.Z1 - 0.2}, {PIT.X1 - 0.2, PIT.Z1 - 0.2}}) do
		candyPole(m, "CornerPole", c[1], c[2], 7)
	end

	-- Entrada: tapete, letrero y postes, mirando hacia el arbol (este)
	local mx = PK_X + PK_START.X
	disc(m, "StartRing", 3.3, 0.14, at(mx, 0.06, PK_Z + PK_START.Z), Color3.fromRGB(255, 226, 120), {Material = Enum.Material.Neon, CastShadow = false})
	disc(m, "StartMat", 3, 0.2, at(mx, 0.1, PK_Z + PK_START.Z), Color3.fromRGB(190, 40, 48), {Material = Enum.Material.Fabric, CastShadow = false})
	local sx = PK_X + 15.5
	local face = CFrame.lookAt(ORIGIN + Vector3.new(sx, 9.6, PK_Z - 1), ORIGIN + Vector3.new(sx + 10, 9.6, PK_Z - 1))
	local board = signPart(m, "ParkourSign", Vector3.new(12, 3.6, 0.5), face, "PARKOUR", Color3.fromRGB(255, 226, 150))
	local back = textGui(board, Enum.NormalId.Back, 12, 3.6)
	label(back, {Text = "PARKOUR", TextColor3 = Color3.fromRGB(255, 226, 150), Font = Enum.Font.GothamBlack})
	signPart(m, "ParkourHint", Vector3.new(9, 1.5, 0.4),
		CFrame.lookAt(ORIGIN + Vector3.new(sx, 7.2, PK_Z - 1), ORIGIN + Vector3.new(sx + 10, 7.2, PK_Z - 1)), "Reach the top!", Color3.fromRGB(235, 240, 250))
	candyPole(m, "SignPole", sx, PK_Z - 7.4, 9)
	candyPole(m, "SignPole", sx, PK_Z + 5.4, 9)
	lightAt(m, "SignGlow", ORIGIN + Vector3.new(sx + 4, 8, PK_Z - 1), Color3.fromRGB(255, 214, 150), 18, 0.9, false)

	-- Plataformas
	local spinners = {}
	for i, d in ipairs(PK_PLATFORMS) do
		buildPlatform(m, d, i)
		if d.Spinner then
			buildSpinner(m, d, spinners)
		end
	end

	-- La barra gira en el servidor (30 veces por segundo) mientras la plaza exista
	if #spinners > 0 then
		local acc = 0
		local conn
		conn = RunService.Heartbeat:Connect(function(dt)
			if not m.Parent then
				conn:Disconnect()
				return
			end
			acc += dt
			if acc < 1 / 30 then
				return
			end
			acc = 0
			local t = os.clock()
			for _, s in ipairs(spinners) do
				s.Part.CFrame = s.Base * CFrame.Angles(0, t * s.Speed, 0)
			end
		end)
	end
	pcall(function()
		m.LevelOfDetail = Enum.ModelLevelOfDetail.Disabled
	end)
	return m
end

-- Manda al jugador a su ultimo checkpoint (o a la salida), sin daño y sin velocidad
local function pkSendBack(player, char, rootPart)
	local d = pkChecks[player] and PK_CHECKS[pkChecks[player]]
	local cf
	if d then
		-- Un pequeño reparto para que 5 o 6 jugadores no aparezcan encimados
		local ox = ((player.UserId % 5) - 2) * 0.8
		local oz = ((math.floor(player.UserId / 5) % 5) - 2) * 0.8
		local p = pk(d.X + ox, d.Y + 3.6, d.Z + oz)
		cf = CFrame.lookAt(p, p + d.Face)
	else
		cf = pkStartCF()
	end
	char:PivotTo(cf)
	rootPart.AssemblyLinearVelocity = Vector3.zero
	rootPart.AssemblyAngularVelocity = Vector3.zero
end

local function pkNotify(player, text)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local r = remotes and remotes:FindFirstChild("Notify")
	if r and player.Parent then
		r:FireClient(player, text)
	end
end

local playerServiceCache = false
local function getPlayerService()
	if playerServiceCache == false then
		playerServiceCache = nil
		local mod = script.Parent:FindFirstChild("PlayerService")
		if mod then
			local ok, res = pcall(require, mod)
			if ok then
				playerServiceCache = res
			end
		end
	end
	return playerServiceCache
end

local function pkFinish(player)
	pkChecks[player] = nil
	local coins = 0
	if not pkRewarded[player] then
		local ps = getPlayerService()
		if ps and ps.IsReady(player) then
			pkRewarded[player] = true
			coins = ps.AddCoins(player, PK_REWARD, true) or 0
		end
	end
	if pkFinishPart and pkFinishPart.Parent then
		Sounds.Play("CustomerBell", pkFinishPart, {Volume = 0.8})
		task.delay(0.4, function()
			if pkFinishPart and pkFinishPart.Parent then
				Sounds.Play("CustomerBell", pkFinishPart, {Volume = 0.7, PlaybackSpeed = 1.25})
			end
		end)
	end
	pkNotify(player, if coins > 0 then ("PARKOUR COMPLETE! +" .. coins .. " coins") else "PARKOUR COMPLETE! Nice run!")
end

local function pkOn(d, lx, lz, y)
	return math.abs(lx - d.X) <= d.SX / 2 + 0.3 and math.abs(lz - d.Z) <= d.SZ / 2 + 0.3 and y >= d.Y + 1 and y <= d.Y + 6.5
end

local function pkStep(player)
	local char = player.Character
	local rootPart = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not rootPart or not hum or hum.Health <= 0 then
		return
	end
	local rel = rootPart.Position - ORIGIN
	-- Fuera de la zona: se olvida el progreso (los que juegan una partida estan lejos y caen aqui)
	if rel.X < PIT.X0 - 2 or rel.X > PIT.X1 + 8 or rel.Z < PIT.Z0 - 2 or rel.Z > PIT.Z1 + 2 then
		pkChecks[player] = nil
		pkOnFinish[player] = nil
		return
	end
	-- Caida al foso
	if rel.Y < PK_FALL_Y and rel.X > PIT.X0 and rel.X < PIT.X1 and rel.Z > PIT.Z0 and rel.Z < PIT.Z1 then
		pkOnFinish[player] = nil
		pkSendBack(player, char, rootPart)
		return
	end
	if hum.FloorMaterial == Enum.Material.Air then
		return
	end
	local lx, lz = rel.X - PK_X, rel.Z - PK_Z
	for i, d in ipairs(PK_CHECKS) do
		if i > (pkChecks[player] or 0) and pkOn(d, lx, lz, rel.Y) then
			pkChecks[player] = i
			pkNotify(player, "Checkpoint saved!")
		end
	end
	if PK_FINISH and pkOn(PK_FINISH, lx, lz, rel.Y) then
		if not pkOnFinish[player] then
			pkOnFinish[player] = true
			pkFinish(player)
		end
	else
		pkOnFinish[player] = nil
	end
end

local function startParkourLoop(model)
	task.spawn(function()
		while model.Parent do
			for _, p in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(pkStep, p)
				if not ok then
					warn("Parkour: " .. tostring(err))
				end
			end
			task.wait(0.15)
		end
	end)
end

---------------------------------------------------------------------
-- Kiosco de la tienda (el boton abre la tienda de la interfaz)
---------------------------------------------------------------------
local function getOpenShopRemote()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		return nil
	end
	local r = remotes:FindFirstChild("OpenShop")
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = "OpenShop"
		r.Parent = remotes
	end
	return r
end

local function buildKiosk(root)
	local x, z = 60, 24
	local m = Instance.new("Model")
	m.Name = "Kiosk"
	m.Parent = root
	local frame = facing(x, z, 0, z)
	if not spawnAsset("Kiosk", m, frame, 9, {Solid = true}) then
		local wood = Color3.fromRGB(104, 70, 46)
		part(m, "Counter", Vector3.new(7, 3.4, 4), frame * CFrame.new(0, 1.7, 0), wood, {Material = Enum.Material.WoodPlanks, Solid = true})
		part(m, "Top", Vector3.new(7.6, 0.3, 4.6), frame * CFrame.new(0, 3.55, 0), Color3.fromRGB(200, 190, 170), {Solid = true})
		for _, px in ipairs({-3.3, 3.3}) do
			part(m, "Post", Vector3.new(0.4, 5.2, 0.4), frame * CFrame.new(px, 6.4, -1.8), wood, {Material = Enum.Material.Wood})
		end
		for i = 1, 6 do
			part(m, "Awning", Vector3.new(1.3, 0.3, 5.4), frame * CFrame.new(-3.25 + (i - 0.5) * 1.3, 9.2, -1.2) * CFrame.Angles(math.rad(-10), 0, 0),
				if i % 2 == 0 then Color3.fromRGB(240, 240, 240) else Color3.fromRGB(190, 40, 44), {Material = Enum.Material.Fabric})
		end
		signPart(m, "ShopSign", Vector3.new(5, 1.3, 0.3), frame * CFrame.new(0, 10.6, -3.6), "SHOP", Color3.fromRGB(255, 226, 150))
		local colors = {Color3.fromRGB(255, 80, 80), Color3.fromRGB(255, 205, 80), Color3.fromRGB(90, 160, 255), Color3.fromRGB(120, 255, 150)}
		for i = 0, 12 do
			local px = -3.6 + 7.2 * i / 12
			ball(m, "Bulb", 0.5, frame * CFrame.new(px, 8.7 + math.sin(i) * 0.12, -3.9), colors[i % 4 + 1], {Material = Enum.Material.Neon})
		end
		-- Algunos regalos sobre el mostrador
		part(m, "Gift", Vector3.new(1.2, 1.2, 1.2), frame * CFrame.new(-2, 4.3, 0), Color3.fromRGB(190, 40, 48))
		part(m, "Gift", Vector3.new(1, 1, 1), frame * CFrame.new(2.2, 4.2, 0.3), Color3.fromRGB(50, 90, 180))
	end
	lightAt(m, "KioskGlow", (frame * CFrame.new(0, 6, -4)).Position, Color3.fromRGB(255, 205, 140), 22, 1.6, false)

	local trigger = part(m, "KioskTrigger", Vector3.new(4, 4, 4), frame * CFrame.new(0, 2, -3), Color3.new(), {Transparency = 1})
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopKiosk"
	prompt.ActionText = "Open shop"
	prompt.ObjectText = "Shop"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = trigger
	prompt.Triggered:Connect(function(player)
		local r = getOpenShopRemote()
		if r and player and player.Parent then
			r:FireClient(player)
		end
	end)
end

---------------------------------------------------------------------
-- Pantalla gigante (el cliente cambia las diapositivas)
---------------------------------------------------------------------
local function buildScreen(root)
	local m = Instance.new("Model")
	m.Name = "Screen"
	m.Parent = root
	local cz = -55
	local face = facing(0, cz, 0, cz + 10)  -- el frente mira hacia la plaza (+Z)
	for _, px in ipairs({-22, 22}) do
		part(m, "Post", Vector3.new(1.6, 7, 1.6), at(px, 3.5, cz - 0.4), Color3.fromRGB(30, 32, 38), {Material = Enum.Material.Metal, Solid = true})
	end
	part(m, "Frame", Vector3.new(54.4, 28.4, 1.2), at(0, 20, cz - 0.5), Color3.fromRGB(26, 28, 34), {Material = Enum.Material.Metal, Solid = true})
	local board = part(m, "Board", Vector3.new(52, 27, 0.6), at(0, 20, cz + 0.2) * (face - face.Position), Color3.fromRGB(8, 10, 18))
	local sg = textGui(board, Enum.NormalId.Front, 52, 27, Vector2.new(1040, 540))
	sg.Name = "ScreenGui"
	sg.Brightness = 1.6

	local bg = Instance.new("Frame")
	bg.Size = UDim2.new(1, 0, 1, 0)
	bg.BackgroundColor3 = Color3.fromRGB(10, 14, 28)
	bg.BorderSizePixel = 0
	bg.Parent = sg
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new(Color3.fromRGB(26, 22, 46), Color3.fromRGB(8, 10, 20))
	grad.Parent = bg

	label(bg, {Name = "Title", Text = "DON'T TRUST THE NEIGHBORS", Font = Enum.Font.Creepster, TextColor3 = Color3.fromRGB(214, 46, 46),
		Size = UDim2.new(0.92, 0, 0.17, 0), Position = UDim2.new(0.04, 0, 0.03, 0)})

	local left = Instance.new("Frame")
	left.Name = "Story"
	left.BackgroundColor3 = Color3.fromRGB(18, 22, 40)
	left.BorderSizePixel = 0
	left.Size = UDim2.new(0.58, 0, 0.62, 0)
	left.Position = UDim2.new(0.04, 0, 0.25, 0)
	left.Parent = bg
	local lc = Instance.new("UICorner")
	lc.CornerRadius = UDim.new(0, 12)
	lc.Parent = left
	local slides = LOBBY.Slides or {{Title = "", Body = ""}}
	label(left, {Name = "SlideTitle", Text = slides[1].Title, Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(255, 214, 120),
		Size = UDim2.new(0.9, 0, 0.2, 0), Position = UDim2.new(0.05, 0, 0.07, 0), TextXAlignment = Enum.TextXAlignment.Left})
	label(left, {Name = "SlideBody", Text = slides[1].Body, Font = Enum.Font.SpecialElite, TextColor3 = Color3.fromRGB(232, 232, 238),
		Size = UDim2.new(0.9, 0, 0.5, 0), Position = UDim2.new(0.05, 0, 0.3, 0), TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true})
	local dots = Instance.new("Frame")
	dots.Name = "Dots"
	dots.BackgroundTransparency = 1
	dots.Size = UDim2.new(0.9, 0, 0.07, 0)
	dots.Position = UDim2.new(0.05, 0, 0.88, 0)
	dots.Parent = left
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 8)
	layout.Parent = dots
	for i = 1, #slides do
		local dot = Instance.new("Frame")
		dot.Name = "Dot" .. i
		dot.Size = UDim2.new(0, 14, 0, 14)
		dot.BackgroundColor3 = if i == 1 then Color3.fromRGB(255, 214, 120) else Color3.fromRGB(80, 84, 104)
		dot.BorderSizePixel = 0
		dot.Parent = dots
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = dot
	end

	local right = Instance.new("Frame")
	right.Name = "HowTo"
	right.BackgroundColor3 = Color3.fromRGB(34, 20, 26)
	right.BorderSizePixel = 0
	right.Size = UDim2.new(0.32, 0, 0.62, 0)
	right.Position = UDim2.new(0.64, 0, 0.25, 0)
	right.Parent = bg
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(0, 12)
	rc.Parent = right
	label(right, {Text = "HOW TO PLAY", Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(255, 120, 110),
		Size = UDim2.new(0.9, 0, 0.16, 0), Position = UDim2.new(0.05, 0, 0.05, 0)})
	local steps = LOBBY.HowTo or {}
	for i, text in ipairs(steps) do
		label(right, {Name = "Step" .. i, Text = i .. ".  " .. text, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(236, 236, 240),
			Size = UDim2.new(0.9, 0, 0.2, 0), Position = UDim2.new(0.05, 0, 0.25 + (i - 1) * 0.24, 0),
			TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true})
	end

	label(bg, {Name = "Hint", Text = "Stand on a ring with your group to start the night shift.", Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(170, 180, 210), Size = UDim2.new(0.92, 0, 0.065, 0), Position = UDim2.new(0.04, 0, 0.9, 0)})

	lightAt(m, "ScreenGlow", ORIGIN + Vector3.new(0, 18, cz + 14), Color3.fromRGB(150, 170, 255), 40, 0.9, false)
end

---------------------------------------------------------------------
-- Aros de modo
---------------------------------------------------------------------
local function buildRings(root)
	local rings = Instance.new("Folder")
	rings.Name = "Rings"
	rings.Parent = root
	local signFolder = Instance.new("Folder")
	signFolder.Name = "Signs"
	signFolder.Parent = root

	for mode = 1, 4 do
		local def = MODES[mode]
		local x = RING_X[mode]
		local color = def.Color
		disc(rings, "RingOuter" .. mode, RING_R, 0.3, at(x, 0.16, RING_Z), color, {Material = Enum.Material.Neon})
		disc(rings, "RingInner" .. mode, RING_R - 0.8, 0.34, at(x, 0.18, RING_Z), Color3.fromRGB(26, 28, 38), {Material = Enum.Material.Metal})
		disc(rings, "Beam" .. mode, RING_R - 0.9, 13, at(x, 6.8, RING_Z), color, {Material = Enum.Material.Neon, Transparency = 0.9})
		lightAt(rings, "RingLight" .. mode, ORIGIN + Vector3.new(x, 6, RING_Z), color, 22, 1.5, false)

		local anchor = part(signFolder, "Sign" .. mode, Vector3.new(0.5, 0.5, 0.5), at(x, 12, RING_Z), color, {Transparency = 1})
		local bb = Instance.new("BillboardGui")
		bb.Name = "ModeSign"
		bb.Size = UDim2.fromScale(15, 8)
		bb.StudsOffset = Vector3.new(0, 0, 0)
		bb.AlwaysOnTop = false
		bb.MaxDistance = 70
		bb.LightInfluence = 0
		bb.Active = false
		bb.Adornee = anchor
		bb.Parent = anchor
		label(bb, {Name = "Mode", Text = def.Name, Font = Enum.Font.GothamBlack, TextColor3 = color, TextStrokeTransparency = 0.3,
			Size = UDim2.new(1, 0, 0.42, 0)})
		local playersLabel = label(bb, {Name = "Players", Text = "Players: 0/" .. mode, Font = Enum.Font.GothamBold,
			TextColor3 = Color3.fromRGB(240, 240, 244), TextStrokeTransparency = 0.3, Size = UDim2.new(1, 0, 0.28, 0), Position = UDim2.new(0, 0, 0.42, 0)})
		local stateLabel = label(bb, {Name = "State", Text = "WAITING", Font = Enum.Font.GothamBold,
			TextColor3 = STATE_COLORS.Waiting, TextStrokeTransparency = 0.3, Size = UDim2.new(1, 0, 0.28, 0), Position = UDim2.new(0, 0, 0.7, 0)})
		signs[mode] = {Players = playersLabel, State = stateLabel, PlayersText = playersLabel.Text, StateText = stateLabel.Text}
	end
end

-- Cambia el texto de un letrero solo si cambio
local function setSign(mode, count, state, color)
	local s = signs[mode]
	if not s then
		return
	end
	local ptext = "Players: " .. math.min(count, mode) .. "/" .. mode
	if s.PlayersText ~= ptext then
		s.PlayersText = ptext
		s.Players.Text = ptext
	end
	if s.StateText ~= state then
		s.StateText = state
		s.State.Text = state
		s.State.TextColor3 = color
	end
end

---------------------------------------------------------------------
-- Construccion
---------------------------------------------------------------------
-- Construye la plaza si no existe (se puede llamar varias veces)
function LobbyService.Build()
	if lobby and lobby.Parent then
		return lobby
	end
	local old = workspace:FindFirstChild("Lobby")
	if old then
		old:Destroy()
	end
	table.clear(signs)
	lobby = Instance.new("Model")
	lobby.Name = "Lobby"

	buildGround(lobby)
	buildBoundary(lobby)
	buildBuildings(lobby)
	buildTree(lobby)
	buildGifts(lobby)
	buildSnowman(lobby, -22, 40)
	buildLamps(lobby)
	buildBenches(lobby)
	buildKiosk(lobby)
	buildParkour(lobby)
	buildScreen(lobby)
	buildRings(lobby)
	getOpenShopRemote()

	-- Toda la plaza se manda completa y sin LOD: sin esto, con StreamingEnabled el arbol (y lo demas)
	-- aparecia y desaparecia o cambiaba de detalle al acercarse
	pcall(function()
		lobby.LevelOfDetail = Enum.ModelLevelOfDetail.Disabled
		lobby.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end)
	lobby.Parent = workspace
	startParkourLoop(lobby)

	if not teleportHooked then
		teleportHooked = true
		TeleportService.TeleportInitFailed:Connect(function(player)
			teleporting[player] = nil
		end)
		Players.PlayerRemoving:Connect(function(player)
			teleporting[player] = nil
			pkChecks[player] = nil
			pkRewarded[player] = nil
			pkOnFinish[player] = nil
		end)
	end
	return lobby
end

-- Mientras hay un turno jugandose en este servidor, los aros lo avisan
function LobbyService.SetBusy(on)
	for mode = 1, 4 do
		if on then
			setSign(mode, 0, "IN PROGRESS", STATE_COLORS.Busy)
		else
			setSign(mode, 0, "WAITING", STATE_COLORS.Waiting)
		end
	end
end

---------------------------------------------------------------------
-- Donde aparece un jugador: repartidos alrededor del arbol, mirando hacia los aros
---------------------------------------------------------------------
local function spotFree(pos)
	local half = Vector3.new(HALF_X - 6, 0, HALF_Z - 6)
	local rel = pos - ORIGIN
	if math.abs(rel.X) > half.X or math.abs(rel.Z) > half.Z then
		return false
	end
	if not (lobby and lobby.Parent) then
		return true
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = {lobby}
	-- Con el centro a 3.2 studs el piso no cuenta; cualquier pieza solida cerca es un estorbo
	local hits = workspace:GetPartBoundsInRadius(pos, 2.6, params)
	for _, p in ipairs(hits) do
		if p.CanCollide then
			return false
		end
	end
	return true
end

function LobbyService.SpawnCFrame()
	spawnCounter += 1
	local target = ORIGIN + Vector3.new(0, 3.2, RING_Z)
	local base = spawnCounter * 2.399963 + math.random() * 0.5   -- angulo dorado: reparte bien aunque entren muchos
	for attempt = 0, 7 do
		local a = base + attempt * 0.8
		local r = 17.5 + math.random() * 3.5
		local pos = ORIGIN + Vector3.new(TREE.X + math.cos(a) * r, 3.2, TREE.Z + math.sin(a) * r)
		if spotFree(pos) then
			return CFrame.lookAt(pos, Vector3.new(target.X, pos.Y, target.Z))
		end
	end
	local pos = ORIGIN + Vector3.new(0, 3.2, TREE.Z + 20)
	return CFrame.lookAt(pos, Vector3.new(target.X, pos.Y, target.Z))
end

---------------------------------------------------------------------
-- Quien esta en cada aro
---------------------------------------------------------------------
local function ringOf(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health <= 0 then
		return nil
	end
	local pos = root.Position - ORIGIN
	if math.abs(pos.Y) > 9 then
		return nil
	end
	local limit = (RING_R - 0.6) ^ 2
	for mode = 1, 4 do
		local dx = pos.X - RING_X[mode]
		local dz = pos.Z - RING_Z
		if dx * dx + dz * dz <= limit then
			return mode
		end
	end
	return nil
end

local function isTeleporting(player)
	local t = teleporting[player]
	return t ~= nil and os.clock() < t
end

-- Espera hasta que un aro se llena y aguanta la cuenta regresiva. Devuelve el modo y los jugadores.
-- eligible(player) dice quien puede entrar (por ejemplo, los que no estan jugando ya). busy() pausa la sala.
function LobbyService.WaitForMatch(eligible, busy, forcedMode)
	LobbyService.Build()
	local countdown = {} -- [mode] = segundos restantes
	local last = os.clock()
	while true do
		local now = os.clock()
		local dt = now - last
		last = now
		if forcedMode and forcedMode() then
			local mode = forcedMode()
			local group = {}
			for _, p in ipairs(Players:GetPlayers()) do
				if eligible(p) and #group < mode then
					table.insert(group, p)
				end
			end
			if #group > 0 then
				return mode, group
			end
		end
		local isBusy = busy and busy()
		local groups = {{}, {}, {}, {}}
		if not isBusy then
			-- Una sola pasada por todos los jugadores, sin importar cuantos haya
			for _, p in ipairs(Players:GetPlayers()) do
				if not isTeleporting(p) and eligible(p) then
					local mode = ringOf(p)
					if mode then
						table.insert(groups[mode], p)
					end
				end
			end
		end
		for mode = 1, 4 do
			local group = groups[mode]
			if isBusy then
				countdown[mode] = nil
				setSign(mode, 0, "IN PROGRESS", STATE_COLORS.Busy)
			elseif #group >= mode then
				local left = (countdown[mode] or Config.MatchCountdown) - dt
				countdown[mode] = left
				if left <= 0 then
					setSign(mode, #group, "READY", STATE_COLORS.Ready)
					local chosen = {}
					for i = 1, mode do
						chosen[i] = group[i]
					end
					for m = 1, 4 do
						setSign(m, 0, "WAITING", STATE_COLORS.Waiting)
					end
					return mode, chosen
				end
				setSign(mode, #group, "Next shift in " .. math.max(1, math.ceil(left)), STATE_COLORS.Countdown)
			else
				countdown[mode] = nil
				setSign(mode, #group, "WAITING", STATE_COLORS.Waiting)
			end
		end
		task.wait(0.3)
	end
end

---------------------------------------------------------------------
-- Places: sala y partida (pueden ser el mismo place o dos places del mismo experience)
---------------------------------------------------------------------
local function isReservedServer()
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
end

local function matchPlaceId()
	local id = tonumber(Config.MatchPlaceId) or 0
	return if id ~= 0 then id else game.PlaceId
end

local function lobbyPlaceId()
	local id = tonumber(Config.LobbyPlaceId) or 0
	return if id ~= 0 then id else game.PlaceId
end

-- Intenta varias veces una llamada que puede fallar (servicios web). Devuelve ok, resultado
local function retry(label, tries, fn)
	local lastErr = nil
	for i = 1, tries do
		local ok, res = pcall(fn)
		if ok then
			return true, res
		end
		lastErr = res
		warn(label .. " fallo (" .. i .. "/" .. tries .. "): " .. tostring(res))
		if i < tries then
			task.wait(1.5 * i)
		end
	end
	return false, lastErr
end

local function stillHere(group)
	local list = {}
	for _, p in ipairs(group) do
		if p.Parent == Players then
			table.insert(list, p)
		end
	end
	return list
end

-- Que papel juega este servidor?
--   "Lobby"  = la sala (servidor publico)
--   "Match"  = una partida (servidor reservado)
--   "Orphan" = alguien entro directo al place de partida, sin pasar por la sala
function LobbyService.GetRole()
	if isReservedServer() then
		return "Match"
	end
	local matchId = tonumber(Config.MatchPlaceId) or 0
	if matchId ~= 0 and game.PlaceId == matchId and not RunService:IsStudio() then
		return "Orphan"
	end
	return "Lobby"
end

-- Esta partida corre en un servidor que no es la sala? (reservado, o place de partida sin sala)
function LobbyService.IsMatchServer()
	return LobbyService.GetRole() ~= "Lobby"
end

function LobbyService.CanTeleport()
	return game.PlaceId ~= 0 and not RunService:IsStudio()
end

-- Si alguien entra directo al place de partida y hay un place de sala, lo manda para alla.
-- Devuelve true si se encarga de mandarlos (entonces aqui no se juega).
function LobbyService.RedirectOrphans()
	local id = tonumber(Config.LobbyPlaceId) or 0
	if id == 0 or id == game.PlaceId or not LobbyService.CanTeleport() then
		return false
	end
	local function send(player)
		task.spawn(function()
			local ok = retry("Mandar a la sala", 4, function()
				TeleportService:TeleportAsync(id, {player})
			end)
			if not ok then
				warn("No se pudo mandar a " .. player.Name .. " a la sala")
			end
		end)
	end
	Players.PlayerAdded:Connect(send)
	for _, p in ipairs(Players:GetPlayers()) do
		send(p)
	end
	return true
end

-- Manda al grupo a un servidor reservado con el modo elegido. Devuelve true si el viaje empezo.
function LobbyService.TeleportToMatch(group, mode)
	if not LobbyService.CanTeleport() then
		return false
	end
	local target = matchPlaceId()
	local okCode, code = retry("ReserveServer", 3, function()
		return TeleportService:ReserveServer(target)
	end)
	if not okCode then
		warn("No se pudo crear la partida privada, se juega aqui")
		return false
	end
	local members = stillHere(group)
	if #members == 0 then
		return false
	end
	local ok = retry("TeleportAsync", 3, function()
		local options = Instance.new("TeleportOptions")
		options.ReservedServerAccessCode = code
		options:SetTeleportData({Mode = mode})
		TeleportService:TeleportAsync(target, members, options)
	end)
	if not ok then
		-- Camino viejo, por si TeleportAsync con opciones no esta disponible
		ok = retry("TeleportToPrivateServer", 2, function()
			TeleportService:TeleportToPrivateServer(target, code, stillHere(group), nil, {Mode = mode})
		end)
	end
	if ok then
		-- Mientras viajan siguen parados en el aro: no se arma otra partida con ellos
		for _, p in ipairs(members) do
			teleporting[p] = os.clock() + 25
		end
	else
		warn("No se pudo viajar a la partida, se juega aqui")
	end
	return ok
end

-- En un servidor de partida: el modo que traen los jugadores. Si no viene, fallbackMode (o la cantidad de jugadores)
function LobbyService.IncomingMode(timeout, fallbackMode)
	local deadline = os.clock() + (timeout or 20)
	while #Players:GetPlayers() == 0 and os.clock() < deadline do
		task.wait(0.5)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local ok, data = pcall(function()
			return p:GetJoinData().TeleportData
		end)
		if ok and type(data) == "table" and tonumber(data.Mode) then
			return math.clamp(math.floor(tonumber(data.Mode)), 1, Config.MaxPlayers)
		end
	end
	if fallbackMode then
		return math.clamp(fallbackMode, 1, Config.MaxPlayers)
	end
	return math.clamp(#Players:GetPlayers(), 1, Config.MaxPlayers)
end

-- Al terminar una partida, todos vuelven a la sala
function LobbyService.ReturnToLobby(group)
	if not LobbyService.CanTeleport() then
		return false
	end
	local members = stillHere(group)
	if #members == 0 then
		return true
	end
	local target = lobbyPlaceId()
	local ok = retry("Volver a la sala", 3, function()
		TeleportService:TeleportAsync(target, members)
	end)
	if not ok then
		warn("No se pudo volver a la sala")
	end
	return ok
end

return LobbyService
