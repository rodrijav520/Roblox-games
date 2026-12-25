-- LobbyService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > LobbyService
-- Plaza de espera al aire libre (de noche, con nieve) con dos grupos de aros: SOLO, DUO, TRIO y SQUAD a la izquierda y a
-- la derecha. Cada aro lleva su propia cuenta: cuando junta su cantidad, el grupo vota el modo (ModeVote) y arranca.
-- Si el juego esta publicado, el grupo viaja a un servidor reservado (del mismo place o de Config.MatchPlaceId);
-- en Studio la partida se juega en este mismo servidor.
-- Todo se construye una sola vez, anclado y sin colisiones donde no hacen falta. Quien esta en cada aro se revisa
-- con un loop (no con Touched) y los letreros solo cambian de texto cuando hace falta.
-- El parkour vive en ParkourCourse. El cliente (LobbyController) pone la nieve, el parpadeo del arbol, las
-- diapositivas, mueve las plataformas y desvanece los letreros de cerca.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ParkourCourse = require(script.Parent:WaitForChild("ParkourCourse"))

local LobbyService = {}

local LOBBY = Config.Lobby
local ORIGIN = LOBBY.Origin
-- La plaza necesita al menos 200x150 (parkour, ocho aros); si Config es mas grande, se usa ese tamano
local HALF_X = math.max(LOBBY.Size and LOBBY.Size.X or 0, 200) / 2
local HALF_Z = math.max(LOBBY.Size and LOBBY.Size.Z or 0, 150) / 2
local WALL_HEIGHT = 140          -- limite invisible: por encima de la cima del parkour

-- Aros (coordenadas relativas al centro de la plaza; -Z es el norte, donde esta la pantalla)
local MODES = {
	{Name = "SOLO", Color = Color3.fromRGB(120, 200, 255)},
	{Name = "DUO", Color = Color3.fromRGB(140, 255, 160)},
	{Name = "TRIO", Color = Color3.fromRGB(255, 210, 110)},
	{Name = "SQUAD", Color = Color3.fromRGB(255, 110, 110)},
}
local RING_X = {15, 32, 49, 66}   -- distancia al centro; se repite a la izquierda (-) y a la derecha (+)
local RING_Z = -28
local RING_R = 6.5
local SETTLE_TIME = 1            -- cruzar un aro caminando no abre la votacion
local START_TIME = 3             -- despues de elegir el modo, para ver que salio
local TREE = Vector3.new(0, 0, 12)   -- el arbol esta al centro; los jugadores aparecen alrededor
local TREE_HEIGHT = 30

local STATE_COLORS = {
	Waiting = Color3.fromRGB(175, 185, 205),
	Ready = Color3.fromRGB(140, 255, 160),
	Countdown = Color3.fromRGB(255, 210, 110),
	Busy = Color3.fromRGB(255, 110, 110),
}

local SNOW = Color3.fromRGB(234, 240, 249)
local WARM = Color3.fromRGB(255, 204, 130)
local BULBS = {Color3.fromRGB(255, 80, 80), Color3.fromRGB(255, 205, 80), Color3.fromRGB(90, 160, 255), Color3.fromRGB(120, 255, 150)}

local lobby = nil
local pads = {}           -- los 8 aros con su estado (ver buildRings)
local queue = {}          -- grupos listos que WaitForMatch todavia no recoge: {Group, GameMode}
local taken = {}          -- [player] = os.clock() hasta cuando ya esta en un grupo o viajando
local voteLimit = {}      -- [player] = os.clock() del ultimo voto (respaldo si PlayerService no tiene Allow)
local eligibleFn = nil    -- quien puede usar los aros (lo pasa GameManager)
local busyFn = nil
local busyFlag = false
local spawnCounter = 0
local hooked = false

---------------------------------------------------------------------
-- Ayudantes de construccion
---------------------------------------------------------------------
-- Pieza anclada. Por defecto no choca ni se puede consultar (decoracion); Solid = true la hace solida.
local function part(parent, name, size, cf, color, props, className)
	local p = Instance.new(className or "Part")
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

local function wedge(parent, name, size, cf, color, props)
	return part(parent, name, size, cf, color, props, "WedgePart")
end

local function at(x, y, z)
	return CFrame.new(ORIGIN + Vector3.new(x, y, z))
end

-- Mira desde (x, z) hacia (tx, tz), a nivel del suelo. El frente de la pieza es el -Z local.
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

local function pointLight(parent, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
	return l
end

-- Luz puntual en una pieza invisible
local function lightAt(parent, name, worldPos, color, range, brightness)
	local a = part(parent, name, Vector3.new(0.4, 0.4, 0.4), CFrame.new(worldPos), color, {Transparency = 1})
	return a, pointLight(a, color, range, brightness)
end

local function textGui(p, face, canvas)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.LightInfluence = 0
	sg.Brightness = 1.4
	if canvas then
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sg.CanvasSize = canvas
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
	local sg = textGui(p, Enum.NormalId.Front)
	label(sg, {Text = text, TextColor3 = textColor, Font = font or Enum.Font.GothamBlack})
	return p
end

local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

---------------------------------------------------------------------
-- Assets opcionales: ReplicatedStorage.Assets.Lobby.<Nombre>
---------------------------------------------------------------------
local function assetSource(name)
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Lobby")
	local src = folder and folder:FindFirstChild(name)
	if src and (src:IsA("Model") or src:IsA("BasePart")) then
		return src
	end
	return nil
end

-- Clona el asset, lo escala a la altura pedida y lo apoya en el suelo, centrado en cf. cf puede traer giro.
-- solid = true deja que las piezas choquen. Devuelve el modelo o nil si el asset no existe.
local function spawnAsset(name, parent, cf, height, solid)
	local src = assetSource(name)
	if not src then
		return nil
	end
	local ok, result = pcall(function()
		local clone = src:Clone()
		if clone:IsA("BasePart") then
			local m = Instance.new("Model")
			clone.Parent = m
			clone = m
		end
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("PostEffect") or d:IsA("Camera") then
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
		local _, size = clone:GetBoundingBox()
		if size.Y > 0.01 then
			-- ScaleTo es absoluto: hay que partir de la escala que ya trae el modelo
			clone:ScaleTo(clone:GetScale() * height / size.Y)
		end
		clone:PivotTo(cf)
		local bbCF, bbSize = clone:GetBoundingBox()
		local delta = Vector3.new(cf.X - bbCF.X, cf.Y - (bbCF.Y - bbSize.Y / 2), cf.Z - bbCF.Z)
		clone:PivotTo(clone:GetPivot() + delta)
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanTouch = false
				d.CanCollide = solid == true
				d.CanQuery = solid == true
				if d.Size.Magnitude < 3 then
					d.CastShadow = false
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
		return result
	end
	warn("Asset del lobby con problemas (" .. name .. "): " .. tostring(result))
	return nil
end

---------------------------------------------------------------------
-- Suelo, caminos y limite
---------------------------------------------------------------------
local function buildGround(root)
	local g = Instance.new("Folder")
	g.Name = "Ground"
	g.Parent = root
	-- El piso va en cuatro losas alrededor del foso del parkour; sigue por fuera del limite para los edificios
	local fx, fz = HALF_X + 30, HALF_Z + 30
	local pit = ParkourCourse.Pit
	local function slab(name, x0, x1, z0, z1)
		part(g, name, Vector3.new(x1 - x0, 1, z1 - z0), at((x0 + x1) / 2, -0.5, (z0 + z1) / 2), SNOW, {Material = Enum.Material.Snow, Solid = true})
	end
	slab("FloorW", -fx, pit.X0, -fz, fz)
	slab("FloorE", pit.X1, fx, -fz, fz)
	slab("FloorN", pit.X0, pit.X1, -fz, pit.Z0)
	slab("FloorS", pit.X0, pit.X1, pit.Z1, fz)

	local pave = Color3.fromRGB(128, 128, 134)
	local cobble = Color3.fromRGB(108, 104, 104)
	-- Plaza redonda del arbol y caminos
	disc(g, "TreePlaza", 20, 0.24, at(TREE.X, 0, TREE.Z), cobble, {Material = Enum.Material.Cobblestone})
	part(g, "RoadEW", Vector3.new(HALF_X * 1.7, 0.16, 8), at(0, 0, TREE.Z), pave, {Material = Enum.Material.Pavement})
	part(g, "RoadSouth", Vector3.new(8, 0.2, HALF_Z - TREE.Z), at(0, 0, (HALF_Z + TREE.Z) / 2), pave, {Material = Enum.Material.Pavement})
	part(g, "RoadNorth", Vector3.new(HALF_X * 1.7, 0.18, 7), at(0, 0, -13), pave, {Material = Enum.Material.Pavement})
	part(g, "RoadScreen", Vector3.new(8, 0.22, 46), at(0, 0, -32), pave, {Material = Enum.Material.Pavement})
	for _, side in ipairs({-1, 1}) do
		for mode = 1, 4 do
			local x = side * RING_X[mode]
			part(g, "Connector", Vector3.new(5, 0.14, 10), at(x, 0, -19), pave, {Material = Enum.Material.Pavement})
			disc(g, "RingPlaza", RING_R + 1.6, 0.2, at(x, 0, RING_Z), cobble, {Material = Enum.Material.Cobblestone})
		end
	end
end

-- Cerca visible a lo largo de una linea
local function fenceLine(parent, ax, az, bx, bz)
	local a = ORIGIN + Vector3.new(ax, 0, az)
	local b = ORIGIN + Vector3.new(bx, 0, bz)
	local len = (b - a).Magnitude
	local dir = (b - a).Unit
	local src = assetSource("Fence")
	if src then
		local size
		if src:IsA("BasePart") then
			size = src.Size
		else
			local _, s = src:GetBoundingBox()
			size = s
		end
		local longZ = size.Z > size.X
		local width = math.max(size.X, size.Z) * (3.5 / math.max(size.Y, 0.01))
		local n = math.max(1, math.floor(len / width + 0.5))
		for i = 1, n do
			local pos = a + dir * (len * (i - 0.5) / n)
			local cf = CFrame.fromMatrix(pos, dir, Vector3.yAxis)
			if longZ then
				cf *= CFrame.Angles(0, math.pi / 2, 0)
			end
			spawnAsset("Fence", parent, cf, 3.5)
		end
		return
	end
	local cf = CFrame.lookAt((a + b) / 2, (a + b) / 2 + dir)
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

-- Muros invisibles (no se sale ni se cae) y cerca visible
local function buildBoundary(root)
	local f = Instance.new("Folder")
	f.Name = "Boundary"
	f.Parent = root
	local clear = {Transparency = 1, Solid = true, CastShadow = false}
	local h = WALL_HEIGHT
	part(f, "WallN", Vector3.new(HALF_X * 2 + 12, h, 4), at(0, h / 2, -HALF_Z - 1.5), Color3.new(), clear)
	part(f, "WallS", Vector3.new(HALF_X * 2 + 12, h, 4), at(0, h / 2, HALF_Z + 1.5), Color3.new(), clear)
	part(f, "WallW", Vector3.new(4, h, HALF_Z * 2 + 12), at(-HALF_X - 1.5, h / 2, 0), Color3.new(), clear)
	part(f, "WallE", Vector3.new(4, h, HALF_Z * 2 + 12), at(HALF_X + 1.5, h / 2, 0), Color3.new(), clear)
	part(f, "Roof", Vector3.new(HALF_X * 2 + 12, 2, HALF_Z * 2 + 12), at(0, h + 1, 0), Color3.new(), clear)

	local fences = Instance.new("Folder")
	fences.Name = "Fences"
	fences.Parent = f
	local fx, fz = HALF_X - 1, HALF_Z - 1
	fenceLine(fences, -fx, -fz, fx, -fz)
	fenceLine(fences, -fx, fz, fx, fz)
	fenceLine(fences, -fx, -fz, -fx, fz)
	fenceLine(fences, fx, -fz, fx, fz)
end

---------------------------------------------------------------------
-- Edificios de fondo (por fuera del limite: son solo vista, no chocan)
---------------------------------------------------------------------
local DETAIL = {CastShadow = false}

local function windowAt(m, frame, x, y, front, w, h, lit, trim)
	part(m, "WindowFrame", Vector3.new(w + 0.5, h + 0.5, 0.25), frame * CFrame.new(x, y, front), trim, DETAIL)
	part(m, "Pane", Vector3.new(w, h, 0.2), frame * CFrame.new(x, y, front - 0.1), if lit then WARM else Color3.fromRGB(38, 46, 66),
		{Material = if lit then Enum.Material.Neon else Enum.Material.Glass, CastShadow = false})
	part(m, "MullionV", Vector3.new(0.18, h, 0.1), frame * CFrame.new(x, y, front - 0.22), trim, DETAIL)
	part(m, "MullionH", Vector3.new(w, 0.18, 0.1), frame * CFrame.new(x, y + h * 0.12, front - 0.22), trim, DETAIL)
	part(m, "Sill", Vector3.new(w + 0.9, 0.3, 0.8), frame * CFrame.new(x, y - h / 2 - 0.3, front - 0.2), SNOW, {Material = Enum.Material.Snow, CastShadow = false})
end

local function awning(m, frame, x, y, front, width, color)
	local strips = math.max(3, math.floor(width / 1.6))
	local sw = width / strips
	for i = 1, strips do
		part(m, "Awning", Vector3.new(sw, 0.25, 2.2), frame * CFrame.new(x - width / 2 + (i - 0.5) * sw, y, front - 1) * CFrame.Angles(math.rad(-18), 0, 0),
			if i % 2 == 0 then Color3.fromRGB(235, 232, 224) else color, {Material = Enum.Material.Fabric, CastShadow = false})
	end
end

local function garland(m, frame, w, y, front)
	local n = math.floor((w - 2) / 2.8)
	for i = 0, n do
		local x = -w / 2 + 1 + (w - 2) * i / math.max(n, 1)
		ball(m, "Bulb", 0.55, frame * CFrame.new(x, y + math.sin(i * 1.7) * 0.2, front), BULBS[i % 4 + 1], {Material = Enum.Material.Neon})
	end
end

-- frame = base del edificio mirando hacia la plaza (el frente es el -Z local).
-- spec: {W, H, D, Wall, Material, Gable, Trim, Awning, Chimney, Garland, Light}
local function building(parent, frame, spec, seed)
	local m = model(parent, "House")
	local rng = Random.new(seed)
	local w, h, d = spec.W, spec.H, spec.D
	local trim = spec.Trim or Color3.fromRGB(224, 214, 196)
	local front = -d / 2
	part(m, "Body", Vector3.new(w, h, d), frame * CFrame.new(0, h / 2, 0), spec.Wall, {Material = spec.Material or Enum.Material.Brick})
	part(m, "Plinth", Vector3.new(w + 0.4, 1.1, d + 0.4), frame * CFrame.new(0, 0.55, 0), Color3.fromRGB(96, 94, 98), {Material = Enum.Material.Cobblestone, CastShadow = false})
	part(m, "Cornice", Vector3.new(w + 0.9, 0.55, d + 0.9), frame * CFrame.new(0, h, 0), trim, {Material = Enum.Material.Wood, CastShadow = false})
	if spec.Gable then
		local rh = d * 0.3
		local props = {Material = Enum.Material.Snow}
		wedge(m, "RoofFront", Vector3.new(w + 1.2, rh, d / 2 + 0.6), frame * CFrame.new(0, h + 0.27 + rh / 2, -(d / 4 + 0.3)), SNOW, props)
		wedge(m, "RoofBack", Vector3.new(w + 1.2, rh, d / 2 + 0.6), frame * CFrame.new(0, h + 0.27 + rh / 2, d / 4 + 0.3) * CFrame.Angles(0, math.pi, 0), SNOW, props)
		part(m, "Eave", Vector3.new(w + 1.4, 0.3, 0.35), frame * CFrame.new(0, h + 0.3, front - 0.6), Color3.fromRGB(62, 44, 38), {Material = Enum.Material.Wood, CastShadow = false})
	else
		part(m, "Parapet", Vector3.new(w + 0.2, 1.3, 0.6), frame * CFrame.new(0, h + 0.9, front + 0.3), spec.Wall, {Material = spec.Material or Enum.Material.Brick, CastShadow = false})
		part(m, "ParapetSnow", Vector3.new(w + 0.6, 0.35, 0.9), frame * CFrame.new(0, h + 1.7, front + 0.3), SNOW, {Material = Enum.Material.Snow, CastShadow = false})
		part(m, "RoofSnow", Vector3.new(w - 0.4, 0.5, d - 0.6), frame * CFrame.new(0, h + 0.5, 0.2), SNOW, {Material = Enum.Material.Snow, CastShadow = false})
	end
	if spec.Chimney then
		local cx = rng:NextNumber(-w * 0.3, w * 0.3)
		local top = h + (if spec.Gable then d * 0.3 else 1) + 1.4
		part(m, "Chimney", Vector3.new(1.8, top - h, 1.8), frame * CFrame.new(cx, (h + top) / 2, d * 0.2), Color3.fromRGB(128, 70, 58), {Material = Enum.Material.Brick, CastShadow = false})
		part(m, "ChimneyCap", Vector3.new(2.3, 0.35, 2.3), frame * CFrame.new(cx, top + 0.17, d * 0.2), trim, DETAIL)
		part(m, "ChimneySnow", Vector3.new(2, 0.25, 2), frame * CFrame.new(cx, top + 0.45, d * 0.2), SNOW, {Material = Enum.Material.Snow, CastShadow = false})
	end
	-- Puerta con marco, perilla, escalon y alero
	local dx = w * (if rng:NextInteger(0, 1) == 0 then -0.3 else 0.3)
	local door = ({Color3.fromRGB(112, 40, 38), Color3.fromRGB(44, 78, 58), Color3.fromRGB(48, 58, 92), Color3.fromRGB(92, 60, 40)})[rng:NextInteger(1, 4)]
	part(m, "DoorFrame", Vector3.new(3.4, 5.4, 0.25), frame * CFrame.new(dx, 2.9, front - 0.05), trim, DETAIL)
	part(m, "Door", Vector3.new(2.7, 4.9, 0.25), frame * CFrame.new(dx, 2.65, front - 0.18), door, {Material = Enum.Material.Wood, CastShadow = false})
	ball(m, "Knob", 0.3, frame * CFrame.new(dx + 0.85, 2.5, front - 0.42), Color3.fromRGB(226, 190, 96), {Material = Enum.Material.Metal})
	part(m, "Step", Vector3.new(3.8, 0.4, 1.4), frame * CFrame.new(dx, 0.2, front - 0.7), Color3.fromRGB(120, 118, 122), {Material = Enum.Material.Concrete, CastShadow = false})
	part(m, "DoorHood", Vector3.new(3.8, 0.35, 1.3), frame * CFrame.new(dx, 5.9, front - 0.6) * CFrame.Angles(math.rad(-12), 0, 0), SNOW, {Material = Enum.Material.Snow, CastShadow = false})
	-- Ventana de abajo al otro lado, con o sin toldo
	local wx = -dx * 0.8
	local ww = math.min(5.5, w * 0.3)
	windowAt(m, frame, wx, 3.4, front - 0.05, ww, 3, rng:NextNumber() < 0.65, trim)
	if spec.Awning then
		awning(m, frame, wx, 5.6, front, ww + 1.4, spec.Awning)
	end
	-- Piso de arriba
	if h >= 11 then
		local cols = math.max(2, math.floor(w / 7))
		for i = 1, cols do
			local x = -w / 2 + w * (i - 0.5) / cols
			windowAt(m, frame, x, h - 2.8, front - 0.05, 2.4, 2.8, rng:NextNumber() < 0.4, trim)
		end
	end
	if spec.Garland then
		garland(m, frame, w, h - 0.6, front - 0.6)
	end
	if spec.Light then
		lightAt(m, "Glow", (frame * CFrame.new(0, 5, front - 3)).Position, WARM, 16, 0.9)
	end
	return m
end

local function buildStoreFront(parent)
	local x, z = -HALF_X - 9, -10
	local frame = facing(x, z, 0, z)
	local w, h, d = 36, 12, 12
	local m = model(parent, "StoreFront")
	local front = -d / 2 - 0.2
	local trim = Color3.fromRGB(232, 222, 200)
	part(m, "Body", Vector3.new(w, h, d), frame * CFrame.new(0, h / 2, 0), Color3.fromRGB(112, 62, 52), {Material = Enum.Material.Brick})
	part(m, "Cornice", Vector3.new(w + 1, 0.7, d + 1), frame * CFrame.new(0, h, 0), trim, {Material = Enum.Material.Wood})
	part(m, "RoofSnow", Vector3.new(w + 0.4, 0.8, d + 0.4), frame * CFrame.new(0, h + 0.75, 0), SNOW, {Material = Enum.Material.Snow})
	for _, wx in ipairs({-10, 10}) do
		windowAt(m, frame, wx, 3.9, front + 0.1, 10, 4.6, true, Color3.fromRGB(52, 38, 32))
		awning(m, frame, wx, 7.6, front + 0.2, 12, Color3.fromRGB(190, 40, 44))
	end
	part(m, "StoreDoorFrame", Vector3.new(4.2, 7, 0.25), frame * CFrame.new(0, 3.5, front + 0.15), trim, DETAIL)
	part(m, "StoreDoor", Vector3.new(3.4, 6.4, 0.25), frame * CFrame.new(0, 3.2, front), Color3.fromRGB(46, 78, 56), {Material = Enum.Material.Wood})
	part(m, "StoreDoorGlass", Vector3.new(2.4, 2.6, 0.1), frame * CFrame.new(0, 4.4, front - 0.15), WARM, {Material = Enum.Material.Neon, Transparency = 0.15})
	signPart(m, "StoreSign", Vector3.new(22, 2.8, 0.4), frame * CFrame.new(0, h - 1.9, front - 0.1), "ALICE'S 24/7", Color3.fromRGB(255, 226, 150))
	signPart(m, "OpenSign", Vector3.new(2.2, 0.9, 0.2), frame * CFrame.new(0, 2.6, front - 0.3), "OPEN", Color3.fromRGB(255, 70, 70))
	garland(m, frame, w, h - 0.2, front - 0.5)
	lightAt(m, "StoreGlow", (frame * CFrame.new(0, 5, front - 5)).Position, WARM, 28, 1.6)
end

local function buildBuildings(root)
	local f = Instance.new("Folder")
	f.Name = "Buildings"
	f.Parent = root
	buildStoreFront(f)
	local siding, stucco = Enum.Material.WoodPlanks, Enum.Material.Concrete
	local red, green = Color3.fromRGB(176, 44, 48), Color3.fromRGB(44, 112, 72)
	local ex, sz, nz = HALF_X + 9, HALF_Z + 9, -HALF_Z - 9
	-- {x, z, datos}. Los de los lados miran de frente; los de arriba y abajo, hacia dentro de la plaza
	local list = {
		{-ex, -55, {W = 22, H = 9, D = 11, Wall = Color3.fromRGB(96, 110, 132), Material = siding, Gable = true, Chimney = true}},
		{-ex, 26, {W = 24, H = 13, D = 11, Wall = Color3.fromRGB(150, 118, 86), Material = stucco, Awning = green, Garland = true}},
		{-ex, 56, {W = 22, H = 10, D = 11, Wall = Color3.fromRGB(124, 66, 58), Gable = true, Chimney = true}},
		{ex, -52, {W = 24, H = 12, D = 11, Wall = Color3.fromRGB(128, 72, 60), Garland = true, Chimney = true}},
		{ex, -20, {W = 22, H = 9, D = 11, Wall = Color3.fromRGB(84, 108, 96), Material = siding, Gable = true, Light = true}},
		{ex, 14, {W = 26, H = 14, D = 11, Wall = Color3.fromRGB(162, 134, 104), Material = stucco, Awning = red}},
		{ex, 49, {W = 24, H = 10, D = 11, Wall = Color3.fromRGB(100, 84, 116), Material = siding, Gable = true, Chimney = true}},
		{-72, sz, {W = 24, H = 10, D = 11, Wall = Color3.fromRGB(88, 98, 118), Material = siding, Gable = true}},
		{-38, sz, {W = 26, H = 13, D = 11, Wall = Color3.fromRGB(132, 74, 60), Garland = true, Chimney = true}},
		{-6, sz, {W = 22, H = 9, D = 11, Wall = Color3.fromRGB(148, 126, 90), Material = stucco, Awning = green, Light = true}},
		{28, sz, {W = 26, H = 11, D = 11, Wall = Color3.fromRGB(76, 112, 116), Material = siding, Gable = true, Chimney = true}},
		{66, sz, {W = 28, H = 12, D = 11, Wall = Color3.fromRGB(120, 60, 62), Awning = red, Garland = true}},
		{-76, nz, {W = 24, H = 11, D = 11, Wall = Color3.fromRGB(128, 96, 80), Gable = true, Chimney = true, Light = true}},
		{-46, nz, {W = 22, H = 14, D = 11, Wall = Color3.fromRGB(90, 92, 122), Material = stucco}},
		{46, nz, {W = 22, H = 13, D = 11, Wall = Color3.fromRGB(122, 70, 54), Garland = true}},
		{76, nz, {W = 24, H = 10, D = 11, Wall = Color3.fromRGB(86, 116, 90), Material = siding, Gable = true, Chimney = true}},
	}
	for i, b in ipairs(list) do
		local x, z = b[1], b[2]
		local frame = if math.abs(x) >= ex then facing(x, z, 0, z) else facing(x, z, x, 0)
		building(f, frame, b[3], 700 + i)
	end
end

---------------------------------------------------------------------
-- Arbol de Navidad, regalos, muneco de nieve, faroles, bancos
---------------------------------------------------------------------
local BALL_COLORS = {
	Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 205, 80), Color3.fromRGB(90, 160, 255),
	Color3.fromRGB(255, 110, 200), Color3.fromRGB(110, 255, 220), Color3.fromRGB(255, 160, 60),
}

-- Una rama plana y puntiaguda (dos cunas en espejo) que sale del tronco y cae un poco
local function frond(parent, base, angle, length, width, color)
	local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local dir = (out - Vector3.new(0, 0.32, 0)).Unit
	local across = Vector3.new(-out.Z, 0, out.X)
	local mid = base + dir * (length / 2)
	for _, s in ipairs({-1, 1}) do
		local y = across * s
		wedge(parent, "Branch", Vector3.new(0.45, width / 2, length), CFrame.fromMatrix(mid + y * (width / 4), y:Cross(-dir), y, -dir), color,
			{Material = Enum.Material.Grass, CastShadow = false})
	end
end

local function buildStar(tree, pos)
	local gold = Color3.fromRGB(255, 226, 120)
	local cf = CFrame.new(pos)
	-- Las dos capas tienen grosor distinto: con el mismo grosor las caras coincidian y la estrella parpadeaba
	local star = part(tree, "Star", Vector3.new(2.4, 2.4, 0.7), cf * CFrame.Angles(0, 0, math.rad(45)), gold, {Material = Enum.Material.Neon})
	part(tree, "StarB", Vector3.new(2.4, 2.4, 0.5), cf, gold, {Material = Enum.Material.Neon})
	pointLight(star, gold, 24, 1.4)
end

-- Bolitas de neon en espiral sobre un cono (el cliente las hace parpadear)
local function treeBulbs(lights, fromY, toY, radiusLow, radiusHigh)
	local total = 42
	for k = 1, total do
		local f = k / total
		local y = fromY + (toY - fromY) * f
		local r = radiusLow + (radiusHigh - radiusLow) * f
		local a = k * 2.4
		local color = BALL_COLORS[k % #BALL_COLORS + 1]
		local b = ball(lights, "Light", 0.75, at(TREE.X + math.cos(a) * r, y, TREE.Z + math.sin(a) * r), color, {Material = Enum.Material.Neon})
		b:SetAttribute("Group", k % 3)
		b:SetAttribute("Base", color)   -- el cliente parte de este color, no del actual (que puede estar atenuado)
	end
end

local function buildTree(root)
	local tree = model(root, "Tree")
	local lights = Instance.new("Folder")
	lights.Name = "TreeLights"
	lights.Parent = tree
	local glows = Instance.new("Folder")
	glows.Name = "TreeGlow"
	glows.Parent = tree
	local x, z = TREE.X, TREE.Z

	-- Jardinera de piedra
	disc(tree, "Planter", 5.2, 1.4, at(x, 0.7, z), Color3.fromRGB(118, 110, 108), {Material = Enum.Material.Cobblestone, Solid = true})
	disc(tree, "PlanterSnow", 4.8, 0.3, at(x, 1.5, z), SNOW, {Material = Enum.Material.Snow})

	local asset = spawnAsset("TreeR9", tree, at(x, 1.4, z), TREE_HEIGHT - 1.4)
	if asset then
		-- Solo el tronco choca, para que nadie quede atrapado dentro de las ramas
		disc(tree, "TrunkCollider", 2, 6, at(x, 4.4, z), Color3.new(), {Transparency = 1, Solid = true})
		local _, size = asset:GetBoundingBox()
		local half = (size.X + size.Z) / 4
		treeBulbs(lights, 1.4 + size.Y * 0.14, 1.4 + size.Y * 0.88, half * 0.9, half * 0.18)
		buildStar(tree, ORIGIN + Vector3.new(x, 1.4 + size.Y + 0.9, z))
	else
		disc(tree, "Trunk", 1.4, TREE_HEIGHT - 6, at(x, (TREE_HEIGHT - 6) / 2, z), Color3.fromRGB(88, 58, 36), {Material = Enum.Material.Wood, Solid = true})
		local tiers = 9
		for i = 0, tiers - 1 do
			local k = i / (tiers - 1)
			local y = 5.5 + i * 2.65
			local r = 10 - 7.6 * k
			local count = 11 - math.floor(i / 2)
			local shade = if i % 2 == 0 then Color3.fromRGB(28, 92, 50) else Color3.fromRGB(38, 110, 60)
			disc(tree, "Core", r * 0.45, 2.2, at(x, y - 0.3, z), Color3.fromRGB(22, 70, 40), {Material = Enum.Material.Grass, CastShadow = i < 3})
			local base = ORIGIN + Vector3.new(x, y + 0.9, z)
			for n = 1, count do
				local a = (n / count) * math.pi * 2 + i * 0.55
				frond(tree, base, a, r, math.min(r * 0.85, 2 * math.pi * r / count * 1.1), shade)
				if n % 3 == 0 then
					local tip = base + Vector3.new(math.cos(a), -0.32, math.sin(a)).Unit * (r * 0.72)
					ball(tree, "SnowTuft", 0.9, CFrame.new(tip + Vector3.new(0, 0.25, 0)), SNOW, {Material = Enum.Material.Snow})
				end
			end
		end
		treeBulbs(lights, 4.5, 25, 9, 2)
		buildStar(tree, ORIGIN + Vector3.new(x, TREE_HEIGHT - 0.2, z))
	end

	-- Dos luces de color que banan el arbol y los regalos (pocas: en celular se priorizan por distancia)
	for i, g in ipairs({{Color3.fromRGB(255, 110, 100), 0}, {Color3.fromRGB(110, 170, 255), math.pi}}) do
		local _, l = lightAt(glows, "Glow" .. i, ORIGIN + Vector3.new(x + math.cos(g[2]) * 11, 8, z + math.sin(g[2]) * 11), g[1], 20, 1)
		l:SetAttribute("Base", 1)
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
	local count = 11
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + rng:NextNumber(-0.18, 0.18)
		local r = rng:NextNumber(9.5, 12.5)
		local s = rng:NextNumber(1.6, 2.8)
		local gx, gz = TREE.X + math.cos(a) * r, TREE.Z + math.sin(a) * r
		local cf = at(gx, 0.2, gz) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
		if not spawnAsset("GiftR9", f, cf, s * 1.15, true) then
			local m = model(f, "Gift")
			local c = colors[i % #colors + 1]
			local h = s * rng:NextNumber(0.75, 1.15)
			local ribbon = {Material = Enum.Material.Fabric}
			part(m, "Box", Vector3.new(s, h, s), cf * CFrame.new(0, h / 2, 0), c[1], {Solid = true})
			part(m, "Lid", Vector3.new(s + 0.25, 0.4, s + 0.25), cf * CFrame.new(0, h, 0), c[1]:Lerp(Color3.new(1, 1, 1), 0.12))
			part(m, "RibbonA", Vector3.new(s + 0.3, h + 0.28, 0.32), cf * CFrame.new(0, h / 2 + 0.08, 0), c[2], ribbon)
			part(m, "RibbonB", Vector3.new(0.32, h + 0.3, s + 0.3), cf * CFrame.new(0, h / 2 + 0.08, 0), c[2], ribbon)
			for _, side in ipairs({-1, 1}) do
				part(m, "Loop", Vector3.new(0.85, 0.18, 0.5), cf * CFrame.new(side * 0.38, h + 0.55, 0) * CFrame.Angles(0, 0, side * math.rad(32)), c[2], ribbon)
			end
			ball(m, "Knot", 0.42, cf * CFrame.new(0, h + 0.4, 0), c[2], ribbon)
		end
	end
end

local function buildSnowman(root, x, z)
	local m = model(root, "Snowman")
	local face = facing(x, z, TREE.X, TREE.Z)
	if spawnAsset("Snowman", m, face, 7, true) then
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
end

local function buildLamps(root)
	local f = Instance.new("Folder")
	f.Name = "Lamps"
	f.Parent = root
	local spots = {
		{-74, -17}, {-40.5, -17}, {-7, -17}, {7, -17}, {40.5, -17}, {74, -17},
		{-58, 6}, {-30, 6}, {30, 6}, {58, 6}, {86, 6},
		{-9, 42}, {9, 42}, {-9, 66}, {9, 66},
	}
	local iron = Color3.fromRGB(30, 34, 40)
	local brass = Color3.fromRGB(176, 140, 76)
	local metal = {Material = Enum.Material.Metal, CastShadow = false}
	for i, s in ipairs(spots) do
		local x, z = s[1], s[2]
		local m = model(f, "Lamp")
		disc(m, "Plinth", 0.95, 0.5, at(x, 0.25, z), iron, metal)
		disc(m, "Foot", 0.6, 1.3, at(x, 1.1, z), iron, metal)
		disc(m, "Ring", 0.72, 0.2, at(x, 1.8, z), brass, metal)
		disc(m, "Pole", 0.3, 8.6, at(x, 6, z), iron, {Material = Enum.Material.Metal, Solid = true})
		disc(m, "Collar", 0.5, 0.3, at(x, 10.3, z), brass, metal)
		part(m, "Cradle", Vector3.new(1.5, 0.22, 1.5), at(x, 10.55, z), iron, metal)
		local glass = part(m, "Lantern", Vector3.new(1.05, 1.4, 1.05), at(x, 11.35, z), Color3.fromRGB(255, 202, 128), {Material = Enum.Material.Neon})
		for _, c in ipairs({{-1, -1}, {-1, 1}, {1, -1}, {1, 1}}) do
			part(m, "Frame", Vector3.new(0.14, 1.5, 0.14), at(x + c[1] * 0.6, 11.35, z + c[2] * 0.6), iron, metal)
		end
		part(m, "Cap", Vector3.new(1.8, 0.25, 1.8), at(x, 12.18, z), iron, metal)
		part(m, "CapTop", Vector3.new(1.1, 0.4, 1.1), at(x, 12.5, z), iron, metal)
		ball(m, "CapSnow", 0.9, at(x, 12.75, z), SNOW, {Material = Enum.Material.Snow})
		-- Luz solo en uno de cada dos: el brillo del farol ya se ve y en celular pesan las luces solapadas
		if i % 2 == 1 then
			pointLight(glass, Color3.fromRGB(255, 200, 130), 28, 1.6)
		end
	end
end

local function buildBenches(root)
	local f = Instance.new("Folder")
	f.Name = "Benches"
	f.Parent = root
	local spots = {{-40, -4}, {-22, -3}, {22, -3}, {40, -4}, {26, 34}, {46, 44}, {-14, 56}, {14, 56}}
	local wood = Color3.fromRGB(132, 88, 52)
	local iron = Color3.fromRGB(34, 40, 44)
	local plank = {Material = Enum.Material.Wood}
	local cast = {Material = Enum.Material.Metal, CastShadow = false}
	for _, s in ipairs(spots) do
		local face = facing(s[1], s[2], TREE.X, TREE.Z)
		local m = model(f, "Bench")
		-- El frente del banco es -Z: el respaldo va en +Z
		for _, side in ipairs({-2.35, 2.35}) do
			part(m, "LegFront", Vector3.new(0.28, 1.5, 0.28), face * CFrame.new(side, 0.75, -0.65), iron, cast)
			part(m, "LegBack", Vector3.new(0.28, 3.2, 0.28), face * CFrame.new(side, 1.55, 0.72) * CFrame.Angles(math.rad(8), 0, 0), iron, cast)
			part(m, "SideBar", Vector3.new(0.28, 0.24, 1.5), face * CFrame.new(side, 1.32, 0), iron, cast)
			part(m, "Arm", Vector3.new(0.4, 0.2, 1.5), face * CFrame.new(side, 2.3, -0.05), iron, cast)
			part(m, "ArmPost", Vector3.new(0.22, 0.85, 0.22), face * CFrame.new(side, 1.85, -0.65), iron, cast)
		end
		for i = -1, 1 do
			part(m, "SeatSlat", Vector3.new(4.9, 0.2, 0.46), face * CFrame.new(0, 1.55, i * 0.52), wood, plank)
		end
		for i = 0, 1 do
			part(m, "BackSlat", Vector3.new(4.9, 0.48, 0.18), face * CFrame.new(0, 2.25 + i * 0.66, 0.7 + i * 0.09) * CFrame.Angles(math.rad(8), 0, 0), wood, plank)
		end
		part(m, "Snow", Vector3.new(4.6, 0.16, 0.3), face * CFrame.new(0, 3.24, 0.85), SNOW, {Material = Enum.Material.Snow})
		part(m, "SeatCollider", Vector3.new(4.9, 1.6, 1.6), face * CFrame.new(0, 0.8, 0), Color3.new(), {Transparency = 1, Solid = true, CastShadow = false})
	end
end

---------------------------------------------------------------------
-- Kiosco de la tienda (el boton abre la tienda de la interfaz)
---------------------------------------------------------------------
local function getRemote(name)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		warn("Falta la carpeta Remotes (" .. name .. ")")
		return nil
	end
	local r = remotes:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = remotes
	end
	return r
end

local function buildKiosk(root)
	local x, z = HALF_X - 28, 28
	local m = model(root, "Kiosk")
	local frame = facing(x, z, 0, z)
	if not spawnAsset("Kiosk", m, frame, 9, true) then
		local wood = Color3.fromRGB(104, 70, 46)
		part(m, "Counter", Vector3.new(7, 3.4, 4), frame * CFrame.new(0, 1.7, 0), wood, {Material = Enum.Material.WoodPlanks, Solid = true})
		part(m, "Top", Vector3.new(7.6, 0.3, 4.6), frame * CFrame.new(0, 3.55, 0), Color3.fromRGB(200, 190, 170), {Solid = true})
		for _, px in ipairs({-3.3, 3.3}) do
			part(m, "Post", Vector3.new(0.4, 5.2, 0.4), frame * CFrame.new(px, 6.4, -1.8), wood, {Material = Enum.Material.Wood})
		end
		awning(m, frame, 0, 9, -0.4, 8, Color3.fromRGB(190, 40, 44))
	end
	signPart(m, "ShopSign", Vector3.new(5, 1.3, 0.3), frame * CFrame.new(0, 10.6, -3.6), "SHOP", Color3.fromRGB(255, 226, 150))
	garland(m, frame, 9, 8.6, -3.9)
	lightAt(m, "KioskGlow", (frame * CFrame.new(0, 6, -4)).Position, WARM, 22, 1.4)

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
		local r = getRemote("OpenShop")
		if r and player and player.Parent then
			r:FireClient(player)
		end
	end)
end

---------------------------------------------------------------------
-- Pantalla gigante (el cliente cambia las diapositivas)
---------------------------------------------------------------------
local function buildScreen(root)
	local m = model(root, "Screen")
	local cz = -HALF_Z + 20
	local face = facing(0, cz, 0, cz + 10)  -- el frente mira hacia la plaza (+Z)
	for _, px in ipairs({-22, 22}) do
		part(m, "Post", Vector3.new(1.6, 7, 1.6), at(px, 3.5, cz - 0.4), Color3.fromRGB(30, 32, 38), {Material = Enum.Material.Metal, Solid = true})
	end
	part(m, "Frame", Vector3.new(54.4, 28.4, 1.2), at(0, 20, cz - 0.5), Color3.fromRGB(26, 28, 34), {Material = Enum.Material.Metal, Solid = true})
	local board = part(m, "Board", Vector3.new(52, 27, 0.6), at(0, 20, cz + 0.2) * (face - face.Position), Color3.fromRGB(8, 10, 18))
	local sg = textGui(board, Enum.NormalId.Front, Vector2.new(1040, 540))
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

	local function panel(name, color, size, position)
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BackgroundColor3 = color
		frame.BorderSizePixel = 0
		frame.Size = size
		frame.Position = position
		frame.Parent = bg
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 12)
		corner.Parent = frame
		return frame
	end

	local left = panel("Story", Color3.fromRGB(18, 22, 40), UDim2.new(0.58, 0, 0.62, 0), UDim2.new(0.04, 0, 0.25, 0))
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

	local right = panel("HowTo", Color3.fromRGB(34, 20, 26), UDim2.new(0.32, 0, 0.62, 0), UDim2.new(0.64, 0, 0.25, 0))
	label(right, {Text = "HOW TO PLAY", Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(255, 120, 110),
		Size = UDim2.new(0.9, 0, 0.16, 0), Position = UDim2.new(0.05, 0, 0.05, 0)})
	for i, text in ipairs(LOBBY.HowTo or {}) do
		label(right, {Name = "Step" .. i, Text = i .. ".  " .. text, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(236, 236, 240),
			Size = UDim2.new(0.9, 0, 0.2, 0), Position = UDim2.new(0.05, 0, 0.25 + (i - 1) * 0.24, 0),
			TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true})
	end

	label(bg, {Name = "Hint", Text = "Stand on a ring with your group to start the night shift.", Font = Enum.Font.GothamMedium,
		TextColor3 = Color3.fromRGB(170, 180, 210), Size = UDim2.new(0.92, 0, 0.065, 0), Position = UDim2.new(0.04, 0, 0.9, 0)})

	lightAt(m, "ScreenGlow", ORIGIN + Vector3.new(0, 18, cz + 14), Color3.fromRGB(150, 170, 255), 40, 0.9)
end

---------------------------------------------------------------------
-- Aros: letrero chico y alto (se desvanece de cerca) y placa en el piso, que se lee parado en el aro
---------------------------------------------------------------------
local function signLabels(parent, mode, color, stroke)
	label(parent, {Name = "Mode", Text = MODES[mode].Name, Font = Enum.Font.GothamBlack, TextColor3 = color, TextStrokeTransparency = stroke,
		Size = UDim2.new(1, 0, 0.44, 0)})
	local count = label(parent, {Name = "Players", Text = "Players: 0/" .. mode, TextColor3 = Color3.fromRGB(240, 240, 244),
		TextStrokeTransparency = stroke, Size = UDim2.new(1, 0, 0.28, 0), Position = UDim2.new(0, 0, 0.44, 0)})
	local state = label(parent, {Name = "State", Text = "STAND HERE", TextColor3 = STATE_COLORS.Waiting,
		TextStrokeTransparency = stroke, Size = UDim2.new(1, 0, 0.28, 0), Position = UDim2.new(0, 0, 0.72, 0)})
	return {Players = count, State = state}
end

local function buildRings(root)
	local rings = Instance.new("Folder")
	rings.Name = "Rings"
	rings.Parent = root
	local signFolder = Instance.new("Folder")
	signFolder.Name = "Signs"
	signFolder.Parent = root

	table.clear(pads)
	for _, side in ipairs({-1, 1}) do
		for mode = 1, 4 do
			local x = side * RING_X[mode]
			local color = MODES[mode].Color
			disc(rings, "RingOuter", RING_R, 0.3, at(x, 0.16, RING_Z), color, {Material = Enum.Material.Neon})
			disc(rings, "RingInner", RING_R - 0.7, 0.34, at(x, 0.18, RING_Z), Color3.fromRGB(26, 28, 38), {Material = Enum.Material.Metal})
			disc(rings, "Beam", RING_R - 0.8, 9, at(x, 4.8, RING_Z), color, {Material = Enum.Material.Neon, Transparency = 0.93})
			-- Puntos en el borde: cuantos jugadores pide el aro, sin leer
			for i = 1, mode do
				local px = x + (i - (mode + 1) / 2) * 1.5
				disc(rings, "Seat", 0.55, 0.12, at(px, 0.4, RING_Z - RING_R + 1.6), color, {Material = Enum.Material.Neon})
			end

			-- Placa inclinada en el borde sur, mirando hacia arriba y hacia quien llega
			local pos = ORIGIN + Vector3.new(x, 1.15, RING_Z + RING_R - 0.9)
			local plaque = part(rings, "Plaque", Vector3.new(7.6, 3, 0.2),
				CFrame.lookAt(pos, pos + Vector3.new(0, math.sin(math.rad(62)), math.cos(math.rad(62)))), Color3.fromRGB(14, 14, 20))
			local onFloor = signLabels(textGui(plaque, Enum.NormalId.Front, Vector2.new(380, 150)), mode, color, 1)

			local anchor = part(signFolder, "Sign", Vector3.new(0.4, 0.4, 0.4), at(x, 13.5, RING_Z), color, {Transparency = 1})
			local bb = Instance.new("BillboardGui")
			bb.Name = "ModeSign"
			bb.Size = UDim2.fromScale(9, 4)
			bb.AlwaysOnTop = false
			bb.MaxDistance = 130
			bb.LightInfluence = 0
			bb.Active = false
			bb.Adornee = anchor
			bb.Parent = anchor
			local high = signLabels(bb, mode, color, 0.3)

			table.insert(pads, {Mode = mode, Center = Vector3.new(x, 0, RING_Z), Phase = "Idle", Until = 0,
				Order = {}, Members = {}, Votes = {}, Labels = {onFloor, high}})
		end
	end
end

local function setSign(pad, count, state, color)
	local text = "Players: " .. math.min(count, pad.Mode) .. "/" .. pad.Mode
	for _, s in ipairs(pad.Labels) do
		if s.Players.Text ~= text then
			s.Players.Text = text
		end
		if s.State.Text ~= state then
			s.State.Text = state
			s.State.TextColor3 = color
		end
	end
end

---------------------------------------------------------------------
-- Estado de los aros y voto del modo
---------------------------------------------------------------------
local function sendVote(player, data)
	local r = getRemote("ModeVote")
	if r and player.Parent then
		r:FireClient(player, data)
	end
end

local function tally(pad)
	local counts = {}
	for id in pairs(Config.GameModes) do
		counts[id] = 0
	end
	for _, choice in pairs(pad.Votes) do
		counts[choice] += 1
	end
	return counts
end

-- Gana la mayoria; empate o nadie voto = modo por defecto
local function winner(pad)
	local counts = tally(pad)
	local best, bestCount, tie = Config.DefaultGameMode, 0, true
	for id, n in pairs(counts) do
		if n > bestCount then
			best, bestCount, tie = id, n, false
		elseif n == bestCount then
			tie = true
		end
	end
	return if tie then Config.DefaultGameMode else best
end

local function broadcastVotes(pad)
	local counts = tally(pad)
	for _, p in ipairs(pad.Members) do
		sendVote(p, {Votes = counts})
	end
end

-- El aro se quedo sin el grupo completo (o se cerro): se cancela su voto
local function resetPad(pad)
	if pad.Phase == "Vote" or pad.Phase == "Start" then
		for _, p in ipairs(pad.Members) do
			sendVote(p, {Open = false})
		end
	end
	pad.Phase = "Idle"
	pad.Members = {}
	table.clear(pad.Votes)
	pad.Choice = nil
end

local function stepPad(pad, here, now)
	-- Se respeta el orden de llegada: los primeros son el grupo, los demas esperan
	for i = #pad.Order, 1, -1 do
		if not table.find(here, pad.Order[i]) then
			table.remove(pad.Order, i)
		end
	end
	for _, p in ipairs(here) do
		if not table.find(pad.Order, p) then
			table.insert(pad.Order, p)
		end
	end
	local count = #pad.Order
	if count < pad.Mode then
		resetPad(pad)
		setSign(pad, count, if count == 0 then "STAND HERE" else ("NEED " .. (pad.Mode - count) .. " MORE"), STATE_COLORS.Waiting)
		return
	end

	local members = table.move(pad.Order, 1, pad.Mode, 1, {})
	local previous = pad.Members
	pad.Members = members
	local changed = false
	for _, p in ipairs(previous) do
		if not table.find(members, p) then
			changed = true
			pad.Votes[p] = nil
			sendVote(p, {Open = false})
		end
	end

	if pad.Phase == "Idle" then
		pad.Phase = "Settle"
		pad.Until = now + SETTLE_TIME
	end
	if pad.Phase == "Settle" then
		setSign(pad, count, "GET READY", STATE_COLORS.Ready)
		if now >= pad.Until then
			pad.Phase = "Vote"
			pad.Until = now + Config.ModeVoteTime
			table.clear(pad.Votes)
			for _, p in ipairs(members) do
				sendVote(p, {Open = true, Seconds = Config.ModeVoteTime, Count = pad.Mode})
			end
		end
	elseif pad.Phase == "Vote" then
		for _, p in ipairs(members) do
			if not table.find(previous, p) then
				changed = true
				sendVote(p, {Open = true, Seconds = math.max(1, math.ceil(pad.Until - now)), Count = pad.Mode})
			end
		end
		if changed then
			broadcastVotes(pad)
		end
		local all = true
		for _, p in ipairs(members) do
			if not pad.Votes[p] then
				all = false
				break
			end
		end
		if all or now >= pad.Until then
			pad.Choice = winner(pad)
			pad.Phase = "Start"
			pad.Until = now + START_TIME
			for _, p in ipairs(members) do
				sendVote(p, {Open = false, Choice = pad.Choice})
			end
		else
			setSign(pad, count, "VOTING " .. math.max(1, math.ceil(pad.Until - now)), STATE_COLORS.Countdown)
		end
	elseif pad.Phase == "Start" then
		for _, p in ipairs(members) do
			if not table.find(previous, p) then
				sendVote(p, {Open = false, Choice = pad.Choice})
			end
		end
		if now >= pad.Until then
			-- Quedan apartados desde ya: el viaje puede tardar varios segundos en empezar
			for _, p in ipairs(members) do
				taken[p] = now + 30
			end
			table.insert(queue, {Group = members, GameMode = pad.Choice})
			setSign(pad, count, "READY", STATE_COLORS.Ready)
			pad.Phase = "Idle"
			pad.Members = {}
			pad.Order = {}
			table.clear(pad.Votes)
			pad.Choice = nil
		else
			setSign(pad, count, "Next shift in " .. math.max(1, math.ceil(pad.Until - now)), STATE_COLORS.Countdown)
		end
	end
end

local function padOf(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or (hum and hum.Health <= 0) then
		return nil
	end
	local pos = root.Position - ORIGIN
	if math.abs(pos.Y) > 9 then
		return nil
	end
	local limit = (RING_R - 0.3) ^ 2
	for i, pad in ipairs(pads) do
		local dx, dz = pos.X - pad.Center.X, pos.Z - pad.Center.Z
		if dx * dx + dz * dz <= limit then
			return i
		end
	end
	return nil
end

local function isBusy()
	return busyFlag or (busyFn ~= nil and busyFn() == true)
end

local function tick()
	if isBusy() then
		for _, pad in ipairs(pads) do
			resetPad(pad)
			table.clear(pad.Order)
			setSign(pad, 0, "IN PROGRESS", STATE_COLORS.Busy)
		end
		return
	end
	if not eligibleFn then
		return
	end
	local now = os.clock()
	-- Una sola pasada por todos los jugadores
	local here = {}
	for i = 1, #pads do
		here[i] = {}
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if not (taken[p] and now < taken[p]) and eligibleFn(p) then
			local i = padOf(p)
			if i then
				table.insert(here[i], p)
			end
		end
	end
	for i, pad in ipairs(pads) do
		stepPad(pad, here[i], now)
	end
end

local function allowVote(player)
	local module = script.Parent:FindFirstChild("PlayerService")
	local playerService = module and require(module)
	if playerService and playerService.Allow then
		return playerService.Allow(player, "ModeVote", 0.25)
	end
	local now = os.clock()
	if now - (voteLimit[player] or 0) < 0.25 then
		return false
	end
	voteLimit[player] = now
	return true
end

local function onVote(player, choice)
	if type(choice) ~= "string" or not Config.GameModes[choice] then
		return
	end
	for _, pad in ipairs(pads) do
		if pad.Phase == "Vote" and table.find(pad.Members, player) then
			if pad.Votes[player] ~= choice and allowVote(player) then
				pad.Votes[player] = choice
				broadcastVotes(pad)
			end
			return
		end
	end
end

local function hookEvents()
	if hooked then
		return
	end
	hooked = true
	local vote = getRemote("ModeVote")
	if vote then
		vote.OnServerEvent:Connect(onVote)
	end
	-- A uno le fallo el viaje cuando los demas ya iban: se reintenta con las mismas opciones (el mismo servidor)
	local failures = {}
	TeleportService.TeleportInitFailed:Connect(function(player, result, _, placeId, options)
		if result == Enum.TeleportResult.IsTeleporting then
			return
		end
		failures[player] = (failures[player] or 0) + 1
		if failures[player] <= 3 and options and taken[player] then
			taken[player] = os.clock() + 40
			task.wait(2 * failures[player])
			if player.Parent and pcall(function()
				TeleportService:TeleportAsync(placeId, {player}, options)
			end) then
				return
			end
		end
		failures[player] = nil
		taken[player] = nil
		local note = getRemote("Notify")
		if note and player.Parent then
			note:FireClient(player, "The trip to the store failed. Step on a pad to try again.")
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		failures[player] = nil
		taken[player] = nil
		voteLimit[player] = nil
	end)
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
	lobby = Instance.new("Model")
	lobby.Name = "Lobby"
	-- Toda la plaza se manda completa, por si algun dia se activa el streaming
	lobby.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	buildGround(lobby)
	buildBoundary(lobby)
	buildBuildings(lobby)
	buildTree(lobby)
	buildGifts(lobby)
	buildSnowman(lobby, 22, 44)
	buildLamps(lobby)
	buildBenches(lobby)
	buildKiosk(lobby)
	ParkourCourse.Build(lobby, {part = part, disc = disc, ball = ball, label = label, signPart = signPart, lightAt = lightAt})
	buildScreen(lobby)
	buildRings(lobby)
	getRemote("OpenShop")
	hookEvents()

	lobby.Parent = workspace

	local built = lobby
	task.spawn(function()
		while built.Parent do
			local ok, err = pcall(tick)
			if not ok then
				warn("Aros del lobby: " .. tostring(err))
			end
			task.wait(0.2)
		end
	end)
	return lobby
end

-- Mientras hay un turno jugandose en este servidor, los aros lo avisan
function LobbyService.SetBusy(on)
	busyFlag = on == true
	if busyFlag then
		for _, entry in ipairs(queue) do
			for _, p in ipairs(entry.Group) do
				taken[p] = nil
			end
		end
		table.clear(queue)
	end
end

---------------------------------------------------------------------
-- Donde aparece un jugador: repartidos alrededor del arbol, mirando hacia los aros
---------------------------------------------------------------------
local function spotFree(pos)
	local rel = pos - ORIGIN
	if math.abs(rel.X) > HALF_X - 6 or math.abs(rel.Z) > HALF_Z - 6 then
		return false
	end
	if not (lobby and lobby.Parent) then
		return true
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = {lobby}
	-- Con el centro a 3.2 studs el piso no cuenta; cualquier pieza solida cerca es un estorbo
	for _, p in ipairs(workspace:GetPartBoundsInRadius(pos, 2.6, params)) do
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
		local r = 14 + math.random() * 4
		local pos = ORIGIN + Vector3.new(TREE.X + math.cos(a) * r, 3.2, TREE.Z + math.sin(a) * r)
		if spotFree(pos) then
			return CFrame.lookAt(pos, Vector3.new(target.X, pos.Y, target.Z))
		end
	end
	local pos = ORIGIN + Vector3.new(0, 3.2, TREE.Z + 20)
	return CFrame.lookAt(pos, Vector3.new(target.X, pos.Y, target.Z))
end

---------------------------------------------------------------------
-- Grupos listos
---------------------------------------------------------------------
local function stillHere(group)
	local list = {}
	for _, p in ipairs(group) do
		if p.Parent == Players then
			table.insert(list, p)
		end
	end
	return list
end

-- Espera hasta que un aro junte su grupo y vote. Devuelve cantidad de jugadores, jugadores y modo de juego.
-- eligible(player) dice quien puede entrar (por ejemplo, los que no estan jugando ya). busy() pausa la sala.
-- forcedMode() (pruebas en Studio) arranca de una con esa cantidad y el modo por defecto.
function LobbyService.WaitForMatch(eligible, busy, forcedMode)
	eligibleFn = eligible
	busyFn = busy
	LobbyService.Build()
	while true do
		local forced = forcedMode and forcedMode()
		if forced then
			local group = {}
			for _, p in ipairs(Players:GetPlayers()) do
				if eligible(p) and #group < forced then
					table.insert(group, p)
				end
			end
			if #group > 0 then
				for _, pad in ipairs(pads) do
					resetPad(pad)
				end
				return forced, group, Config.DefaultGameMode
			end
		end
		if not isBusy() then
			while #queue > 0 do
				local entry = table.remove(queue, 1)
				local group = {}
				for _, p in ipairs(stillHere(entry.Group)) do
					if eligible(p) then
						table.insert(group, p)
					end
				end
				if #group > 0 then
					return #group, group, entry.GameMode
				end
			end
		end
		task.wait(0.2)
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
local function retry(what, tries, fn)
	local lastErr = nil
	for i = 1, tries do
		local ok, res = pcall(fn)
		if ok then
			return true, res
		end
		lastErr = res
		warn(what .. " fallo (" .. i .. "/" .. tries .. "): " .. tostring(res))
		if i < tries then
			task.wait(1.5 * i)
		end
	end
	return false, lastErr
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

-- Manda al grupo a un servidor reservado. Devuelve true si el viaje empezo.
function LobbyService.TeleportToMatch(group, players, gameMode)
	local members = stillHere(group)
	local function release()
		for _, p in ipairs(members) do
			taken[p] = nil
		end
	end
	if not LobbyService.CanTeleport() then
		release()
		return false
	end
	if #members == 0 then
		return true
	end
	local ok = retry("TeleportAsync", 3, function()
		-- Si alguien se fue entre intentos, se viaja sin esa persona
		members = stillHere(members)
		if #members == 0 then
			return
		end
		local ids = {}
		for _, p in ipairs(members) do
			table.insert(ids, p.UserId)
		end
		local options = Instance.new("TeleportOptions")
		options.ReservedServerId = HttpService:GenerateGUID(false)
		options:SetTeleportData({Mode = players, GameMode = gameMode, UserIds = ids})
		TeleportService:TeleportAsync(matchPlaceId(), members, options)
	end)
	if ok then
		-- Mientras viajan siguen parados en el aro: no se arma otra partida con ellos
		for _, p in ipairs(members) do
			taken[p] = os.clock() + 25
		end
	else
		release()
		warn("No se pudo viajar a la partida")
	end
	return ok
end

-- En un servidor de partida: lo que traen los jugadores. Devuelve {Mode, GameMode, UserIds}.
-- fallback (cantidad de jugadores, o una tabla con Mode y GameMode) se usa si no traen nada.
function LobbyService.IncomingMatch(timeout, fallback)
	local deadline = os.clock() + (timeout or 20)
	while #Players:GetPlayers() == 0 and os.clock() < deadline do
		task.wait(0.5)
	end
	local function clampMode(n)
		return math.clamp(math.floor(n), 1, Config.MaxPlayers)
	end
	local function gameModeOf(id)
		return if type(id) == "string" and Config.GameModes[id] then id else Config.DefaultGameMode
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local data = p:GetJoinData().TeleportData
		if type(data) == "table" and tonumber(data.Mode) then
			-- Los datos pasan por el cliente: se revisan antes de usarlos
			local ids = {}
			if type(data.UserIds) == "table" then
				for _, id in ipairs(data.UserIds) do
					if type(id) == "number" and #ids < Config.MaxPlayers then
						table.insert(ids, id)
					end
				end
			end
			return {Mode = clampMode(tonumber(data.Mode)), GameMode = gameModeOf(data.GameMode), UserIds = ids}
		end
	end
	local ids = {}
	for _, p in ipairs(Players:GetPlayers()) do
		table.insert(ids, p.UserId)
	end
	local extra = if type(fallback) == "table" then fallback else {Mode = fallback}
	return {Mode = clampMode(tonumber(extra.Mode) or math.max(1, #ids)), GameMode = gameModeOf(extra.GameMode), UserIds = ids}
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
	local ok = retry("Volver a la sala", 3, function()
		members = stillHere(members)
		if #members == 0 then
			return
		end
		TeleportService:TeleportAsync(lobbyPlaceId(), members)
	end)
	if not ok then
		warn("No se pudo volver a la sala")
	end
	return ok
end

return LobbyService
