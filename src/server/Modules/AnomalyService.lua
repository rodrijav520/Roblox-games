-- AnomalyService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > AnomalyService
-- Activa y quita las anomalias de la tienda, y revisa los reportes.
-- Cada definicion cambia algo que se nota al mirarlo (sin sangre: el juego es para todo publico), registra lo que
-- cambio para que el jugador lo pueda reportar con un clic y devuelve una funcion que deja todo como estaba.
-- El servidor no pinta nada: publica que cambio y donde (ReplicatedStorage.AnomalyHints) y AnomalyHints.client decide la
-- ayuda de cada noche (Config.AnomalyHints). Ademas, las pistas de siempre:
--   1. al cambiar, el zumbido de la tienda se corta medio segundo y suena algo corto en el lugar (cue)
--   2. mientras siga, cada 14 a 22 s un sonido leve propio (hint) y un toque de la lampara mas cercana
--   3. el vecino de la ventanilla lo comenta (CustomerService usa HintSubject)
--   4. el perro de afuera grune si hay 2 o mas
-- Los props pueden ser modelos de la Creator Store (Assets.Props), asi que los efectos actuan sobre el
-- contenedor entero (moverlo, ocultarlo, poner cosas al lado), no sobre piezas internas.
-- Los Id son los de Config.Anomalies; algunos ya no coinciden con lo que hacen (por ejemplo "Calendar"
-- son huellas de manos en el vidrio): el nombre visible esta en Config.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local StoreService = require(script.Parent:WaitForChild("StoreService"))
local SpillArt = require(script.Parent:WaitForChild("SpillArt"))
-- Todo el azar de las anomalias (y de sus variantes) sale del Random de la partida, no del math.random global
local math = require(script.Parent:WaitForChild("GameRandom")).Math

local AnomalyService = {}

local store = workspace:WaitForChild("Store")
local active = {} -- [id] = {Undo = funcion, Targets = {...}, Spots = {...}, Mark = instancia, Hint = ObjectValue publicado}

-- Una entrada por anomalia activa. ObjectValue: Value = lo que se remarca. Atributos: Point, Fixed (el punto manda sobre
-- el centro del objeto), Area (zona de Config.AreaHints) y Since (hora del servidor). No dice cual anomalia es.
local published = ReplicatedStorage:FindFirstChild("AnomalyHints")
if not published then
	published = Instance.new("Folder")
	published.Name = "AnomalyHints"
	published.Parent = ReplicatedStorage
end
local publishedCount = 0
local recent = {} -- las ultimas anomalias que salieron, para no repetirlas seguidas

local PALE = Color3.fromRGB(214, 212, 204)
local CLICK_MARGIN = 3 -- studs de tolerancia alrededor de lo que cambio (reportar es generoso a proposito)

-- Ayudas que fija GameManager en cada noche (ver Configure)
local settings = {ReportSlack = 0.8}
local MAX_REPORT_DISTANCE = 45 -- studs entre quien reporta y lo que senala
local ANIMATION_STEP = 1 / 12  -- las animaciones del servidor van a 12 Hz como mucho
-- Azar de adorno (temblores, cada cuanto suena la pista): no gasta el Random de la partida
local cosmetic = Random.new()

local function font(name, fallback)
	local ok, f = pcall(function()
		return Enum.Font[name]
	end)
	if not ok then
		warn("Font not available: " .. name)
	end
	return if ok and f then f else fallback
end
local SCRAWL_FONT = font("Creepster", Enum.Font.Fantasy)

---------------------------------------------------------------------
-- Registro de lo que se puede reportar con un clic
---------------------------------------------------------------------
local building = nil -- se llena mientras corre una definicion

local function target(inst, margin)
	if building and inst then
		table.insert(building.Targets, {Inst = inst, Margin = margin or CLICK_MARGIN})
	end
	return inst
end

local function spot(pos, radius)
	if building and pos then
		table.insert(building.Spots, {Pos = pos, Radius = math.max(2.5, (radius or 3) * 1.3)})
	end
end

-- Zona de la tienda de esta vez (para el aviso "Something changed near...") cuando depende de donde cayo
local function zone(name)
	if building then
		building.Area = name
	end
end

-- Lo que se le remarca al jugador. at (opcional): punto fijo cuando el centro del objeto no sirve (rastros, circulos).
-- Si la definicion no llama a mark, se usa lo primero que registro con target.
local function mark(inst, at)
	if building and inst then
		building.Mark, building.MarkAt = inst, at
	end
	return inst
end

-- Modelo que junta las piezas sueltas de una anomalia: asi un solo contorno las marca todas
local function group(name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = store
	if building then
		table.insert(building.Spawned, m)
	end
	return m
end

-- Adornos colgados lejos de la pared: el clic los atraviesa. Se vuelven clicables mientras dure la anomalia.
local function clickable(inst)
	local changed = {}
	local all = inst:GetDescendants()
	table.insert(all, inst)
	for _, p in ipairs(all) do
		if p:IsA("BasePart") and not p.CanQuery and p.Transparency < 1 then
			p.CanQuery = true
			table.insert(changed, p)
		end
	end
	if building then
		table.insert(building.Cleanup, function()
			for _, p in ipairs(changed) do
				p.CanQuery = false
			end
		end)
	end
end

---------------------------------------------------------------------
-- Ayudantes
---------------------------------------------------------------------
local function label(p)
	return p and p:FindFirstChild("Label", true)
end

local function container(name)
	return store:FindFirstChild(name)
end

-- Lugares libres del piso en medio de los pasillos: marcadores Store.Markers.FloorSpot1.. del mapa (con respaldo)
local function floorSpots()
	local list = {}
	local markers = store:FindFirstChild("Markers")
	if markers then
		for _, m in ipairs(markers:GetChildren()) do
			if string.sub(m.Name, 1, 9) == "FloorSpot" and m:IsA("BasePart") then
				table.insert(list, Vector3.new(m.Position.X, 0, m.Position.Z))
			end
		end
	end
	if #list == 0 then
		list = {Vector3.new(-4.75, 0, 7), Vector3.new(4.75, 0, 7), Vector3.new(3, 0, -1.2)}
	end
	return list
end

-- Los lugares del piso donde no hay ya otra anomalia (si estan todos ocupados, todos)
local function freeFloorSpots()
	local all, free = floorSpots(), {}
	for _, s in ipairs(all) do
		local taken = false
		for _, entry in pairs(active) do
			local anchor = entry.Anchor
			if anchor and anchor.Parent and ((anchor.Position - s) * Vector3.new(1, 0, 1)).Magnitude < 3.5 then
				taken = true
			end
		end
		if not taken then
			table.insert(free, s)
		end
	end
	return if #free > 0 then free else all
end

local function partOf(inst)
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") and inst.PrimaryPart then
		return inst.PrimaryPart
	end
	return inst:FindFirstChildWhichIsA("BasePart", true)
end

local function boxOf(inst)
	if inst:IsA("BasePart") then
		return inst.CFrame, inst.Size
	end
	if inst:IsA("Model") then
		return inst:GetBoundingBox()
	end
	return nil, nil
end

local function centerOf(inst)
	local cf, size = boxOf(inst)
	if cf then
		return cf.Position, size
	end
	local p = partOf(inst)
	if p then
		return p.Position, p.Size
	end
	return nil, nil
end

local function savePivot(inst)
	local cf = inst:GetPivot()
	return function()
		if inst.Parent then
			inst:PivotTo(cf)
		end
	end
end

local function spawnPart(name, size, cf, color, props, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = true -- el clic de reporte tiene que poder darle
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent or store
	target(p)
	if building then
		table.insert(building.Spawned, p)
	end
	return p
end

local function ball(name, diameter, pos, color, props, parent)
	local p = spawnPart(name, Vector3.new(diameter, diameter, diameter), CFrame.new(pos), color, props, parent)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Cilindro parado (el eje X de la pieza queda vertical)
local function standing(name, height, diameter, pos, color, props, parent)
	local p = spawnPart(name, Vector3.new(height, diameter, diameter), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), color, props, parent)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Panel invisible con un SurfaceGui en su cara Front; el Front mira hacia donde apunta cf (-Z)
local function panel(name, size, cf, parent)
	local p = spawnPart(name, size, cf, Color3.new(1, 1, 1), {Transparency = 1}, parent)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 60
	sg.LightInfluence = 0.5
	sg.Parent = p
	return p, sg
end

local function facing(pos, dir)
	return CFrame.lookAt(pos, pos + dir)
end

local function frame(parent, pos, size, color, transparency, round, rotation)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.Rotation = rotation or 0
	if round then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(round, 0)
		c.Parent = f
	end
	f.Parent = parent
	return f
end

local function scrawl(gui, text, color, rotation)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 0.9)
	t.Text = text
	t.TextColor3 = color
	t.Font = SCRAWL_FONT
	t.TextScaled = true
	t.Rotation = rotation or 0
	t.Parent = gui
	return t
end

-- Huella de mano tiznada (palma y cinco dedos) con una mancha que escurre
local function handprint(gui, x, y, s, rot, color)
	local hand = frame(gui, UDim2.fromScale(x, y), UDim2.fromScale(s, s * 1.3), Color3.new(0, 0, 0), 1, nil, rot)
	hand.AnchorPoint = Vector2.new(0.5, 0.5)
	frame(hand, UDim2.fromScale(0.18, 0.42), UDim2.fromScale(0.64, 0.5), color, 0.15, 0.45)
	for i, f in ipairs({{0.1, 0.22, 0.32}, {0.28, 0.06, 0.4}, {0.46, 0.02, 0.42}, {0.63, 0.08, 0.38}, {0.8, 0.36, 0.26}}) do
		local finger = frame(hand, UDim2.fromScale(f[1], f[2]), UDim2.fromScale(0.13, f[3]), color, 0.15, 1, if i == 5 then 35 else 0)
		finger.ZIndex = 2
	end
	frame(hand, UDim2.fromScale(0.42, 0.86), UDim2.fromScale(0.05, 0.5), color, 0.35, 1)
end

local function playAt(part, soundName, volume, speed, duration)
	local snd = Sounds.Play(soundName, part, {Volume = volume, PlaybackSpeed = speed, Duration = duration})
	if snd then
		snd.RollOffMinDistance = 8
		snd.RollOffMaxDistance = 60
	end
end

-- Pista 1: algo corto EN el lugar al momento del cambio. Ese punto queda como origen de las pistas siguientes.
local function cue(where, soundName, volume, speed)
	local p = partOf(where)
	if not p then
		return
	end
	if building then
		building.Anchor = p
	end
	playAt(p, soundName or "Whisper", volume or 0.8, speed, 1.6)
end

-- Pista 2: el sonido leve y propio que se repite mientras la anomalia siga ahi
local function hint(soundName, volume, speed)
	if building then
		building.Hint = {Sound = soundName, Volume = volume, Speed = speed}
	end
end

-- Repite fn(dt, t) a 12 Hz mientras la anomalia este activa; devuelve la funcion que la detiene
local function animate(fn)
	local running = true
	task.spawn(function()
		local t = 0
		while running do
			local dt = task.wait(ANIMATION_STEP)
			t = t + dt
			if running then
				local ok, err = pcall(fn, dt, t)
				if not ok then
					running = false
					warn("Anomaly animation failed: " .. tostring(err))
				end
			end
		end
	end)
	return function()
		running = false
	end
end

local function destroyAll(list)
	for _, inst in ipairs(list) do
		if inst then
			inst:Destroy()
		end
	end
end

local function pick(list)
	return list[math.random(1, #list)]
end

-- Oculta todo lo visible de un objeto (piezas, calcomanias, carteles) y devuelve como restaurarlo
local function hideVisual(inst)
	local saved, guis = {}, {}
	local all = inst:GetDescendants()
	table.insert(all, inst)
	for _, dsc in ipairs(all) do
		if dsc:IsA("BasePart") or dsc:IsA("Decal") or dsc:IsA("Texture") then
			saved[dsc] = dsc.Transparency
			dsc.Transparency = 1
		elseif dsc:IsA("SurfaceGui") or dsc:IsA("BillboardGui") or dsc:IsA("ProximityPrompt") or dsc:IsA("Light") then
			guis[dsc] = dsc.Enabled
			dsc.Enabled = false
		end
	end
	return function()
		for obj, t in pairs(saved) do
			if obj.Parent then
				obj.Transparency = t
			end
		end
		for g, enabled in pairs(guis) do
			if g.Parent then
				g.Enabled = enabled
			end
		end
	end
end

local function propAsset(name)
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local props = assets and assets:FindFirstChild("Props")
	return props and props:FindFirstChild(name)
end

-- Clona un modelo, lo limpia y lo acomoda para que quepa en la caja (cf, size), apoyado abajo
local function fitClone(asset, cf, size)
	local m = asset:Clone()
	for _, dsc in ipairs(m:GetDescendants()) do
		if dsc:IsA("LuaSourceContainer") then
			dsc:Destroy()
		elseif dsc:IsA("BasePart") then
			dsc.Anchored = true
			dsc.CanCollide = false
			dsc.CanTouch = false
		end
	end
	if m:IsA("Model") then
		local _, s = m:GetBoundingBox()
		local k = math.min(size.X / math.max(s.X, 0.01), size.Y / math.max(s.Y, 0.01), size.Z / math.max(s.Z, 0.01))
		m:ScaleTo(m:GetScale() * k)
		local box, s2 = m:GetBoundingBox()
		local bottom = cf.Position - Vector3.new(0, size.Y / 2, 0)
		m:PivotTo(m:GetPivot() + (bottom + Vector3.new(0, s2.Y / 2, 0) - box.Position))
	end
	m.Parent = store
	target(m)
	if building then
		table.insert(building.Spawned, m)
	end
	return m
end

-- Un producto al azar. shopOnly: solo los de la repisa de la tienda (los del cuarto frio y la bodega quedan detras de una puerta)
local function randomProduct(shopOnly)
	local products = store.Products:GetChildren()
	if shopOnly then
		local list = {}
		for _, p in ipairs(products) do
			local info = Config.GetProduct(p.Name)
			if not info or info.Location == "Shelf" then
				table.insert(list, p)
			end
		end
		if #list > 0 then
			products = list
		end
	end
	return products[math.random(1, #products)]
end

-- La pieza base del producto (invisible) y todas las piezas de sus unidades
local function productParts(p)
	local list = {p}
	for _, dsc in ipairs(p:GetDescendants()) do
		if dsc:IsA("BasePart") then
			table.insert(list, dsc)
		end
	end
	return list
end

local function nearestRoot(pos)
	local best, bestDist = nil, math.huge
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local dist = (root.Position - pos).Magnitude
			if dist < bestDist then
				best, bestDist = root, dist
			end
		end
	end
	return best
end

local function counterTop()
	local counter = container("Counter")
	if counter and counter:IsA("BasePart") then
		return counter.Position.Y + counter.Size.Y / 2, counter
	end
	return 2.2, counter
end

local INSIDE = Vector3.new(0, 0, 1) -- la pared del frente por dentro mira hacia quien atiende

---------------------------------------------------------------------
-- Las anomalias (las "Easy" de Config son las mas evidentes; las demas piden fijarse)
---------------------------------------------------------------------
local d = {}

local FOG = Color3.fromRGB(205, 214, 220) -- huellas de vaho sobre vidrio
local SOOT = Color3.fromRGB(32, 28, 26)   -- huellas tiznadas sobre la pared
local RED = Color3.fromRGB(170, 28, 28)

-- "Handprints appeared": manos grandes en el vidrio por dentro (ventanilla o refri) o tiznadas en la pared izquierda
d.Calendar = function()
	local places = {
		{"Window", function()
			local pos = Vector3.new(0, 4.65, -7.84)
			return Vector3.new(10, 6.3, 0.02), facing(pos, INSIDE)
		end},
		{"Fridge", function()
			local fridge = container("Fridge")
			local c, s = centerOf(fridge)
			if not c then
				return nil
			end
			local pos = c - Vector3.new(s.X / 2 + 0.03, 0, 0)
			return Vector3.new(s.Z * 0.95, s.Y * 0.8, 0.02), facing(pos, Vector3.new(-1, 0, 0))
		end},
		-- La pared del fondo no: ahi estan los letreros de seccion y taparian las manos
		{"WallLeft", function()
			return Vector3.new(6, 2.6, 0.02), facing(Vector3.new(-19.93, 7.2, 1), Vector3.new(1, 0, 0))
		end},
	}
	local choice = pick(places)
	local size, cf = choice[2]()
	if not size then
		choice = places[1]
		size, cf = choice[2]()
	end
	zone(choice[1])
	local p, gui = panel("Handprints", size, cf)
	gui.LightInfluence = 0.7
	gui.Brightness = 1.3
	local color = if choice[1] == "WallLeft" then SOOT else FOG
	for _ = 1, math.random(7, 10) do
		handprint(gui, math.random(12, 88) / 100, math.random(25, 75) / 100, math.random(14, 20) / 100, math.random(-20, 20), color)
	end
	frame(gui, UDim2.fromScale(math.random(15, 45) / 100, 0.8), UDim2.fromScale(0.4, 0.05), color, 0.3, 1, math.random(-8, 8))
	cue(p, "Knock", 0.9)
	hint("Knock", 0.18, 1.35)
	return function()
		p:Destroy()
	end
end

-- "Ms. Alice's photo changed": cara palida con ojos negros y sonrisa enorme, y el cuadro de cabeza
d.Photo = function()
	zone("WallLeft")
	local photo = target(container("Photo"))
	local sg = Instance.new("SurfaceGui")
	sg.Name = "WrongFace"
	sg.Face = Enum.NormalId.Right
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 80
	sg.ZOffset = 2
	sg.LightInfluence = 0.7
	sg.Parent = photo
	frame(sg, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(96, 40, 32))
	local head = frame(sg, UDim2.fromScale(0.18, 0.08), UDim2.fromScale(0.64, 0.82), PALE, 0, 0.5)
	for _, x in ipairs({0.16, 0.56}) do
		frame(head, UDim2.fromScale(x, 0.25), UDim2.fromScale(0.28, 0.24), Color3.fromRGB(5, 5, 5), 0, 1)
	end
	local mouth = frame(head, UDim2.fromScale(0.08, 0.6), UDim2.fromScale(0.84, 0.2), Color3.fromRGB(25, 20, 20), 0, 0.5)
	for i = 0, 6 do
		frame(mouth, UDim2.fromScale(0.08 + i * 0.12, 0.05), UDim2.fromScale(0.08, 0.35), Color3.fromRGB(230, 225, 205))
	end
	-- Siempre queda de cabeza
	local undoPivot = savePivot(photo)
	photo:PivotTo(photo:GetPivot() * CFrame.Angles(math.pi, 0, 0))
	cue(photo, "PaperRustle", 0.9)
	hint("PaperRustle", 0.2, 0.75)
	return function()
		sg:Destroy()
		undoPivot()
	end
end

-- "The fridge sodas turned green": todas las bebidas del refri del mismo verde imposible (sin brillar)
d.ExtraSoda = function()
	zone("Fridge")
	local fridge = target(container("Fridge"))
	local c, s = centerOf(fridge)
	local green = Color3.fromRGB(60, 205, 105)
	local saved, made = {}, {}
	for _, soda in ipairs(store:GetDescendants()) do
		if soda:IsA("BasePart") and (soda.Name == "FridgeSoda" or soda.Name == "Bottle" or soda.Name == "Can" or soda.Name == "Water" or soda.Name == "Juice")
			and (soda.Position - c).Magnitude < math.max(s.X, s.Y, s.Z) then
			local skin = soda:FindFirstChildOfClass("SurfaceAppearance")
			saved[soda] = {soda.Color, soda.Material, Texture = if soda:IsA("MeshPart") then soda.TextureID else nil, Skin = skin}
			-- Las bebidas con etiqueta (modelo importado) solo se ven verdes sin su textura
			if soda:IsA("MeshPart") then
				soda.TextureID = ""
			end
			if skin then
				skin.Parent = nil
			end
			soda.Color = green
			soda.Material = Enum.Material.SmoothPlastic
			target(soda)
		end
	end
	if next(saved) == nil then
		for row = 0, 2 do
			for k = 0, 2 do
				table.insert(made, standing("GreenBottle", 0.8, 0.32, c + Vector3.new(-s.X * 0.3, -s.Y * 0.3 + row * s.Y * 0.28, -s.Z * 0.3 + k * s.Z * 0.3), green))
			end
		end
	end
	cue(fridge, "LightZap", 0.7)
	hint("FlashClick", 0.25, 1.8)
	return function()
		destroyAll(made)
		for part, v in pairs(saved) do
			part.Color = v[1]
			part.Material = v[2]
			if v.Texture then
				part.TextureID = v.Texture
			end
			if v.Skin then
				v.Skin.Parent = part
			end
		end
	end
end

-- "A lamp turned red": una sola lampara del techo alumbra rojo (no toda la tienda)
d.RedLight = function()
	zone("Ceiling")
	local options = {}
	local lights = container("Lights")
	for _, tube in ipairs(if lights then lights:GetChildren() else {}) do
		local light = tube:FindFirstChildWhichIsA("Light")
		if light and tube:IsA("BasePart") and (string.find(tube.Name, "^AisleLight") or string.find(tube.Name, "^LaneLight") or string.find(tube.Name, "^ShelfTube")) then
			table.insert(options, {tube, light})
		end
	end
	if #options == 0 then
		error("no ceiling lamp to turn red")
	end
	local choice = pick(options)
	local tube, light = choice[1], choice[2]
	-- Solo colores: el brillo y el encendido los maneja StoreService
	local tubeColor, lightColor = tube.Color, light.Color
	tube.Color = Color3.fromRGB(185, 40, 35)
	light.Color = Color3.fromRGB(255, 60, 50)
	target(tube, 4)
	spot(tube.Position - Vector3.new(0, 1, 0), 3)
	cue(tube, "LightZap", 0.8)
	hint("LightZap", 0.15, 1.5)
	return function()
		tube.Color = tubeColor
		light.Color = lightColor
	end
end

-- "Products are on the floor": un producto entero tirado por el piso frente a su repisa
d.MovedProduct = function()
	zone("Shelves")
	local p = randomProduct(true)
	local saved = {}
	for _, part in ipairs(productParts(p)) do
		saved[part] = part.CFrame
	end
	target(p, 4)
	local origin = p.Position
	local front, right = p.CFrame.LookVector, p.CFrame.RightVector
	local rng = Random.new()
	local visual = p:FindFirstChild("Visual")
	if visual then
		for _, unit in ipairs(visual:GetChildren()) do
			if unit:IsA("Model") then
				local box, size = unit:GetBoundingBox()
				local floorSpot = Vector3.new(origin.X, 0, origin.Z) + front * rng:NextNumber(1.2, 3.6) + right * rng:NextNumber(-2.6, 2.6)
				local tipped = rng:NextNumber() < 0.6
				local height = if tipped then size.Z else size.Y
				local goal = CFrame.new(floorSpot + Vector3.new(0, height / 2 + 0.02, 0))
					* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0) * CFrame.Angles(if tipped then math.rad(90) else 0, 0, 0)
				for _, part in ipairs(unit:GetDescendants()) do
					if part:IsA("BasePart") then
						part.CFrame = goal * box:ToObjectSpace(part.CFrame)
					end
				end
				target(unit)
			end
		end
	end
	-- El aviso de "Grab" queda junto a lo que se cayo
	p.CFrame = CFrame.new(Vector3.new(origin.X, p.Size.Y / 2, origin.Z) + front * 2.2) * p.CFrame.Rotation
	local fallen = Vector3.new(origin.X, 0.5, origin.Z) + front * 2.2
	spot(fallen, 4)
	mark(if visual and visual:IsA("Model") then visual else p, fallen)
	cue(p, "CanRoll", 1)
	hint("CanRoll", 0.2, 1.1)
	return function()
		for part, cf in pairs(saved) do
			if part.Parent then
				part.CFrame = cf
			end
		end
	end
end

-- "A product is missing": la repisa vacia y un cartel de papel grande con "TAKEN" en rojo
d.MissingProduct = function()
	zone("Shelves")
	local p = target(randomProduct(true), 4)
	local restore = hideVisual(p)
	local paper, gui = panel("Taken", Vector3.new(math.max(p.Size.X, 2.4), math.max(p.Size.Y, 1.6), 0.02), p.CFrame * CFrame.new(0, 0, p.Size.Z / 2 - 0.05))
	gui.LightInfluence = 0.6
	frame(gui, UDim2.fromScale(0.04, 0.06), UDim2.fromScale(0.92, 0.88), Color3.fromRGB(240, 235, 215), 0, 0.06)
	local text = scrawl(gui, pick({"TAKEN", "GONE", "MINE"}), Color3.fromRGB(190, 20, 20), -6)
	text.ZIndex = 3
	spot(p.Position, 3.5)
	mark(paper) -- el producto no esta: se remarca el papel que quedo en su hueco
	cue(paper, "PaperRustle", 0.9)
	hint("PaperRustle", 0.2, 1.4)
	return function()
		paper:Destroy()
		restore()
	end
end

-- "The clock hands are spinning": las agujas giran muy rapido sin parar
d.WallClock = function()
	zone("Window") -- el reloj cuelga en la pared del frente
	local clock = target(container("WallClock"), 4)
	clock:SetAttribute("Frozen", true)
	local minutes = StoreService.ClockMinutes()
	local speed = if math.random() < 0.5 then 260 else -380
	local stop = animate(function(dt)
		minutes = (minutes - dt * speed) % 720
		StoreService.SetWallClock(string.format("%d:%02d", math.floor(minutes / 60), math.floor(minutes % 60)), true)
	end)
	local c = centerOf(clock)
	if c then
		spot(c, 3.5)
	end
	cue(clock, "LightZap", 0.9)
	hint("FlashClick", 0.35, 1.8)
	return function()
		stop()
		clock:SetAttribute("Frozen", nil)
	end
end

-- "The radio is whispering": el radio se enciende solo, tiembla y susurra
d.Radio = function()
	zone("Shelves")
	local radio = target(container("Radio"), 4)
	local undoPivot = savePivot(radio)
	local base = radio:GetPivot()
	local dial = radio:FindFirstChild("Dial")
	local dialColor
	if dial and dial:IsA("BasePart") then
		dialColor = dial.Color
		dial.Color = Color3.fromRGB(150, 220, 150)
	end
	local whisper = Sounds.Loop("Whisper", partOf(radio), {Volume = 0.45})
	if whisper then
		whisper.RollOffMaxDistance = 45
	end
	local stop = animate(function()
		radio:PivotTo(base * CFrame.new(cosmetic:NextNumber(-0.04, 0.04), 0, cosmetic:NextNumber(-0.04, 0.04)))
	end)
	local c = centerOf(radio)
	if c then
		spot(c, 3.5)
	end
	cue(radio, "FlashClick", 0.9, 0.7)
	hint("FlashClick", 0.25, 0.7)
	return function()
		stop()
		if whisper then
			whisper:Destroy()
		end
		undoPivot()
		if dialColor then
			dial.Color = dialColor
		end
	end
end

-- "The plant was knocked over": la planta tirada en el piso, con un charco de tierra y hojas por todos lados
d.Plant = function()
	zone("Corner")
	local plant = target(container("Plant"), 4)
	local c, s = centerOf(plant)
	local made, undos = {}, {}
	table.insert(undos, savePivot(plant))
	if c then
		-- Tirada de lado hacia el centro de la tienda, girando sobre la orilla de abajo
		local toward = Vector3.new(-c.X, 0, 2 - c.Z)
		toward = if toward.Magnitude > 0.1 then toward.Unit else Vector3.new(1, 0, 0)
		local axis = Vector3.new(0, 1, 0):Cross(toward)
		local bottom = c - Vector3.new(0, s.Y / 2, 0)
		local tip = CFrame.new(bottom + Vector3.new(0, math.min(s.X, s.Z) / 2, 0)) * CFrame.fromAxisAngle(axis, math.rad(85)) * CFrame.new(-bottom)
		plant:PivotTo(tip * plant:GetPivot())
		table.insert(made, standing("Soil", 0.06, 3.6, Vector3.new(c.X, 0.03, c.Z) + toward * (s.Y * 0.7), Color3.fromRGB(45, 32, 24)))
		for i = 1, 14 do
			local a = i / 14 * math.pi * 2
			local r = 1.4 + (i % 3) * 0.7
			table.insert(made, spawnPart("DeadLeaf", Vector3.new(0.9, 0.04, 0.5), CFrame.new(c.X + math.cos(a) * r, 0.05, c.Z + math.sin(a) * r) * CFrame.Angles(0, a * 1.7, 0), Color3.fromRGB(95, 70, 40)))
		end
		spot(c, math.max(s.X, s.Z) * 0.6 + 2.5)
	end
	cue(plant, "PaperRustle", 1, 0.7)
	hint("PaperRustle", 0.2, 0.6)
	return function()
		destroyAll(made)
		for i = #undos, 1, -1 do
			undos[i]()
		end
	end
end

-- "A chair is floating": la silla flota a 2 studs del piso en medio de la tienda, girando y balanceandose
d.Chair = function()
	zone("Floor")
	local chair = target(container("Chair"), 4)
	local undo = savePivot(chair)
	local baseY = chair:GetPivot().Position.Y
	local where = pick(freeFloorSpots())
	local stop = animate(function(_, t)
		chair:PivotTo(CFrame.new(where.X, baseY + 2.4 + math.sin(t * 1.6) * 0.35, where.Z)
			* CFrame.Angles(math.sin(t * 0.9) * 0.25, t * 0.8, math.sin(t * 1.3) * 0.25))
	end)
	spot(Vector3.new(where.X, baseY + 2.4, where.Z), 3.5)
	cue(chair, "Whisper", 0.8)
	hint("DoorOpen", 0.22, 1.6)
	return function()
		stop()
		undo()
	end
end

-- "The cash drawer is open": la caja abierta y billetes grandes regados por el mostrador y el piso
d.Register = function()
	zone("Counter")
	local reg = target(container("Register"), 4)
	local undos, made = {}, {}
	local drawer = reg:FindFirstChild("Drawer")
	local c, s = centerOf(reg)
	if drawer and drawer:IsA("BasePart") then
		local original = drawer.CFrame
		drawer.CFrame = original * CFrame.new(0, 0, 1.1)
		table.insert(undos, function()
			drawer.CFrame = original
		end)
	elseif c then
		table.insert(undos, savePivot(reg))
		reg:PivotTo(reg:GetPivot() + Vector3.new(0, 0, 0.8))
		reg:PivotTo(reg:GetPivot() * CFrame.Angles(0, math.rad(14), 0))
	end
	if c then
		local top = c.Y - s.Y / 2 + 0.02
		for i = 1, 14 do
			local onFloor = i > 7
			local pos = if onFloor then Vector3.new(c.X + (i - 10.5) * 0.9, 0.02, c.Z + 1.9 + (i % 3) * 0.5) else Vector3.new(c.X + (i - 4) * 0.55, top, c.Z + 0.9 + (i % 2) * 0.3)
			table.insert(made, spawnPart("Bill", Vector3.new(0.95, 0.03, 0.5), CFrame.new(pos) * CFrame.Angles(0, i * 1.3, 0), Color3.fromRGB(120, 200, 110)))
		end
		spot(c, 3.5)
	end
	cue(reg, "DoorOpen", 1)
	hint("FlashClick", 0.3, 1.2)
	return function()
		destroyAll(made)
		for i = #undos, 1, -1 do
			undos[i]()
		end
	end
end

-- "Someone's arm is sticking out": un brazo largo y gris (el de Tomas) cuelga de la rejilla del techo o entra por los barrotes de la
-- ventanilla y tamborilea en el mostrador. Si alguien se acerca, se estira hacia el
d.LongArm = function()
	local creatures = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	creatures = creatures and creatures:FindFirstChild("Creatures")
	local source = creatures and creatures:FindFirstChild("Tomas")
	local arm, hand = source and source:FindFirstChild("RightLowerArm"), source and source:FindFirstChild("RightHand")
	local wrist = hand and hand:FindFirstChildWhichIsA("Motor6D", true)
	if not wrist then
		for _, m in ipairs(if source then source:GetDescendants() else {}) do
			if m:IsA("Motor6D") and m.Part1 == hand then
				wrist = m
			end
		end
	end
	if not arm or not hand or not wrist then
		error("no arm model")
	end
	local group = Instance.new("Model")
	group.Name = "LongArm"
	local function copy(part)
		local c = part:Clone()
		c:ClearAllChildren()
		c.Anchored, c.CanCollide, c.CanTouch, c.CanQuery = true, false, false, true
		c.Parent = group
		return c
	end
	local forearm, palm = copy(arm), copy(hand)
	group.PrimaryPart = forearm
	local c0, c1 = wrist.C0, wrist.C1
	-- base: de donde sale. En la malla el brazo apunta hacia -Y y el hombro queda arriba
	local base, tap
	local ceiling = math.random() < 0.45
	if ceiling then
		base = CFrame.new(-5, 13.1, 4.5) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
		zone("Ceiling")
	else
		base = CFrame.new(({-3.4, 3.4})[math.random(1, 2)], counterTop() + 0.75, -8.7) * CFrame.Angles(math.rad(-90), 0, 0)
		zone("Counter")
	end
	local half = arm.Size.Y / 2
	local reach = 0
	local function pose(t)
		local root = nearestRoot(palm.Position)
		local close = root ~= nil and (root.Position - palm.Position).Magnitude < (if ceiling then 7.5 else 6)
		reach += ((if close then 1 else 0) - reach) * 0.22
		local swing = if ceiling
			then CFrame.Angles(math.sin(t * 0.8) * 0.12 * (1 - reach) + math.sin(t * 9) * 0.03 * reach, 0, math.sin(t * 0.53) * 0.1)
			else CFrame.Angles(0, 0, math.sin(t * 0.6) * 0.08)
		local out = (if ceiling then 1.1 else 0.7) * reach - math.max(0, math.sin(t * 0.7)) * 0.25
		local forearmAt = base * swing * CFrame.new(0, -half - out, 0)
		-- Tamborilea: rafagas de golpecitos y descansos
		local burst = math.sin(t * 1.1) > 0.1
		tap = if burst and not close then math.abs(math.sin(t * 7)) else 0
		local bend = if ceiling then 0.25 + math.sin(t * 1.4) * 0.25 - reach * 0.7 else 0.25 + tap * 0.3 - reach * 0.35
		forearm.CFrame = forearmAt
		palm.CFrame = forearmAt * c0 * CFrame.Angles(-bend, math.sin(t * 0.9) * 0.12, 0) * c1:Inverse()
		return close
	end
	palm.CFrame = base
	pose(0)
	group.Parent = store
	table.insert(building.Spawned, group)
	target(group)
	mark(palm)
	local nextSound, was = 0.5, false
	local stop = animate(function(_, t)
		local close = pose(t)
		if close and not was then
			Sounds.Play("SpiderSteps", palm, {Volume = 0.9, PlaybackSpeed = 0.8, Duration = 0.5})
			Sounds.Play("TomasBreath", palm, {Volume = 0.7, PlaybackSpeed = 1.1, Duration = 1.6})
		elseif not close and not ceiling and tap > 0.9 and t > nextSound then
			nextSound = t + 0.4
			Sounds.Play("KnockOne", palm, {Volume = 0.35, PlaybackSpeed = 1.7})
		elseif ceiling and t > nextSound then
			nextSound = t + 3 + math.random() * 2
			Sounds.Play("VentRattle", palm, {Volume = 0.3, PlaybackSpeed = 0.8, Duration = 0.8})
		end
		was = close
	end)
	spot(palm.Position, 3)
	cue(palm, "VentRattle", 0.8, 0.8)
	hint("SpiderSteps", 0.25, 0.7)
	return function()
		stop()
		group:Destroy()
	end
end

-- "The lucky cat is staring": el gato crece al doble, se ladea y le salen ojos rojos que siguen a quien atiende
d.LuckyCat = function()
	zone("Counter")
	local cat = target(container("LuckyCat"), 4)
	local undoPivot = savePivot(cat)
	local scale = 1
	if cat:IsA("Model") then
		scale = cat:GetScale()
		cat:ScaleTo(scale * 2.2)
	end
	cat:PivotTo(cat:GetPivot() * CFrame.Angles(0, 0, math.rad(18)))
	local c, s = centerOf(cat)
	local eyeSize = math.clamp(s.X * 0.16, 0.25, 0.7)
	local eyes = {}
	for _, side in ipairs({-1, 1}) do
		table.insert(eyes, {Part = spawnPart("RedEye", Vector3.new(eyeSize, eyeSize, 0.08), CFrame.new(c), RED, {Material = Enum.Material.Neon}), Side = side})
	end
	local stop = animate(function()
		local root = nearestRoot(c)
		local dir = if root then Vector3.new(root.Position.X - c.X, 0, root.Position.Z - c.Z) else Vector3.new(0, 0, 1)
		dir = if dir.Magnitude > 0.1 then dir.Unit else Vector3.new(0, 0, 1)
		local right = dir:Cross(Vector3.new(0, 1, 0))
		local face = c + dir * (math.max(s.X, s.Z) / 2 + 0.04) + Vector3.new(0, s.Y * 0.22, 0)
		for _, e in ipairs(eyes) do
			e.Part.CFrame = CFrame.lookAt(face + right * e.Side * s.X * 0.16, face + right * e.Side * s.X * 0.16 + dir)
		end
	end)
	spot(c, 3)
	cue(cat, "Whisper", 0.8)
	hint("FlashClick", 0.25, 2.2)
	return function()
		stop()
		for _, e in ipairs(eyes) do
			e.Part:Destroy()
		end
		if cat:IsA("Model") then
			cat:ScaleTo(scale)
		end
		undoPivot()
	end
end

-- "The phone is off the hook": el auricular cuelga y se mece, y el telefono suena sin parar
d.Phone = function()
	zone("WallRight")
	local phone = target(container("Phone"), 4)
	local c = centerOf(phone)
	local receiver = phone:FindFirstChild("Receiver")
	local made = {}
	local original
	if receiver and receiver:IsA("BasePart") then
		original = receiver.CFrame
	else
		receiver = spawnPart("LooseReceiver", Vector3.new(0.3, 1, 0.3), CFrame.new(c), Color3.fromRGB(25, 25, 25))
		table.insert(made, receiver)
	end
	-- El cable en espiral del modelo importado no puede seguir al auricular: se esconde mientras cuelga
	local coil = phone:FindFirstChild("Cord")
	coil = if coil and coil:IsA("MeshPart") then coil else nil
	if coil then
		coil.Transparency = 1
	end
	local pivotPos = c + Vector3.new(-0.25, -0.45, 0)
	local cord = spawnPart("HangingCord", Vector3.new(0.05, 1.8, 0.05), CFrame.new(pivotPos), Color3.fromRGB(20, 20, 20))
	table.insert(made, cord)
	local anchor = partOf(phone) or receiver
	local nextRing = 0
	local stop = animate(function(_, t)
		local swing = CFrame.new(pivotPos) * CFrame.Angles(math.sin(t * 2.2) * 0.45, 0, 0)
		cord.CFrame = swing * CFrame.new(0, -0.9, 0)
		-- Cuelga bajo el cable segun su largo y conserva su giro (el del modelo importado no es el del mundo)
		receiver.CFrame = swing * CFrame.new(0, -1.7 - receiver.Size.Y / 2, 0) * (if original then original.Rotation else CFrame.identity)
		-- Timbra dos veces cada 6 segundos
		if t > nextRing then
			nextRing = t + 6
			for k = 0, 1 do
				task.delay(k * 0.25, function()
					local s = Sounds.Play("CustomerBell", anchor, {PlaybackSpeed = 1.55, Volume = 0.5, Duration = 1.2})
					if s then
						s.RollOffMaxDistance = 60
					end
				end)
			end
		end
	end)
	spot(pivotPos - Vector3.new(0, 1.2, 0), 3)
	cue(phone, "Whisper", 0.7)
	hint("FlashClick", 0.25, 0.9)
	return function()
		stop()
		destroyAll(made)
		if original and receiver.Parent then
			receiver.CFrame = original
		end
		if coil then
			coil.Transparency = 0
		end
	end
end

-- "The price board changed": la pizarra dice cosas que no son
d.PriceBoard = function()
	zone("WallLeft")
	local board = target(container("PriceBoard"), 4)
	local body, title = label(board), board:FindFirstChild("Title", true)
	local bodyText, bodyColor = body.Text, body.TextColor3
	body.Text = pick({"Donuts  $0.00\nEggs  $666\nMilk  $99.99", "Donuts  $1.50\nEggs  $3.00\nMilk  $99.99"})
	body.TextColor3 = Color3.fromRGB(215, 90, 75)
	local titleText, titleColor
	if title then
		titleText, titleColor = title.Text, title.TextColor3
		title.Text = pick({"DON'T STAY", "GO HOME", "HE'S HUNGRY"})
		title.TextColor3 = Color3.fromRGB(215, 90, 75)
	end
	local c = centerOf(board)
	if c then
		spot(c, 3.5)
	end
	cue(board, "MetalScreech", 0.3, 1.3)
	hint("PaperRustle", 0.2, 0.6)
	return function()
		body.Text, body.TextColor3 = bodyText, bodyColor
		if title then
			title.Text, title.TextColor3 = titleText, titleColor
		end
	end
end

-- "The gumball machine is full of eyes": los chicles son ojos grandes que miran hacia la tienda
d.GumMachine = function()
	zone("Counter")
	local gum = target(container("GumMachine"), 4)
	local c, s = centerOf(gum)
	local glassPart = gum:FindFirstChild("Glass")
	local glass = if glassPart and glassPart:IsA("BasePart") then glassPart.Position else c + Vector3.new(0, s.Y * 0.25, 0)
	local radius = if glassPart and glassPart:IsA("BasePart") then glassPart.Size.X * 0.3 else math.min(s.X, s.Z) * 0.3
	local look = Vector3.new(0, 3.5, 2)
	local saved, made = {}, {}
	local function eyeball(pos, size)
		local dir = (look - pos).Unit
		table.insert(made, ball("Iris", size * 0.45, pos + dir * size * 0.36, pick({Color3.fromRGB(70, 110, 60), Color3.fromRGB(60, 90, 140), Color3.fromRGB(110, 80, 50)})))
		table.insert(made, ball("Pupil", size * 0.22, pos + dir * size * 0.47, Color3.fromRGB(5, 5, 5)))
	end
	local balls = gum:FindFirstChild("Balls")
	if balls then
		for _, b in ipairs(balls:GetChildren()) do
			if b:IsA("BasePart") then
				saved[b] = {b.Color, b.Material}
				b.Color = Color3.fromRGB(245, 242, 232)
				b.Material = Enum.Material.SmoothPlastic
				eyeball(b.Position, b.Size.X)
			end
		end
	end
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		local pos = glass + Vector3.new(math.cos(a) * radius, (i % 3) * 0.2 - 0.1, math.sin(a) * radius)
		table.insert(made, ball("ExtraEye", 0.5, pos, Color3.fromRGB(245, 242, 232)))
		eyeball(pos, 0.5)
	end
	spot(glass, 3)
	cue(gum, "Whisper", 0.8)
	hint("FlashClick", 0.25, 0.6)
	return function()
		destroyAll(made)
		for b, v in pairs(saved) do
			b.Color, b.Material = v[1], v[2]
		end
	end
end

-- "Muddy footprints": un rastro largo de pisadas grandes de lodo que entra a la bodega o al cuarto frio, con sonido de pasos
d.Footprints = function()
	zone("Floor")
	local toBodega = math.random() < 0.5
	local doorPos = StoreService.DoorPoint(if toBodega then "Bodega" else "Cooler")
	local path
	if toBodega then
		local door = doorPos or Vector3.new(-20.5, 0, 11.75)
		path = {Vector3.new(-6, 0, -4), Vector3.new(-15, 0, -2), Vector3.new(-15, 0, door.Z), Vector3.new(door.X, 0, door.Z), Vector3.new(door.X - 4, 0, door.Z)}
	else
		local door = doorPos or Vector3.new(20.5, 0, 14.75)
		path = {Vector3.new(6, 0, -4), Vector3.new(6.5, 0, 8), Vector3.new(14, 0, 8), Vector3.new(14, 0, door.Z), Vector3.new(door.X, 0, door.Z), Vector3.new(door.X + 4, 0, door.Z)}
	end
	local prints = {}    -- la suela de cada pisada (de ahi salen los sonidos)
	local allParts = {}
	local trail = group("Footprints")
	local stepCount = 0
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local dir = (b - a).Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local n = math.floor((b - a).Magnitude / 1.6)
		for k = 0, n - 1 do
			stepCount = stepCount + 1
			local pos = a + dir * (k * 1.6) + side * (if stepCount % 2 == 0 then 0.4 else -0.4)
			local sole, parts = SpillArt.Footprint(function(name, size, cf, color, props, parent)
				return spawnPart(name, size, cf, color, props, parent)
			end, trail, CFrame.lookAt(pos + Vector3.new(0, 0.04, 0), pos + dir + Vector3.new(0, 0.04, 0)), Color3.fromRGB(128, 92, 58))
			for _, p in ipairs(parts) do
				p.Material = Enum.Material.Mud
				table.insert(allParts, p)
			end
			table.insert(prints, sole)
		end
		spot((a + b) / 2, 3)
	end
	mark(trail, prints[math.min(4, #prints)].Position)
	-- Se oyen los pasos uno por uno al aparecer el rastro
	local alive = true
	task.spawn(function()
		for i, pr in ipairs(prints) do
			if not alive or i > 12 then
				break
			end
			local s = Sounds.Play("Footstep", pr, {Volume = 1})
			if s then
				s.RollOffMaxDistance = 60
			end
			task.wait(0.4)
		end
	end)
	cue(prints[1], "Whisper", 0.6)
	hint("Footstep", 0.35, 0.8)
	return function()
		alive = false
		destroyAll(allParts)
	end
end

-- "Something is dripping from the ceiling": mancha grande en el techo, gotas y un charco oscuro
d.Puddle = function()
	zone("Floor") -- se marca el charco, que es lo que esta a la vista
	local where = pick(freeFloorSpots())
	local pool = group("Puddle")
	local puddle = SpillArt.Puddle(spawnPart, pool, Vector3.new(where.X, 0, where.Z), function(x, y)
		return cosmetic:NextNumber(x, y)
	end)
	mark(pool, puddle.Position)
	local stain = spawnPart("CeilingStain", Vector3.new(3.6, 0.03, 3.6), CFrame.new(where.X, 11.97, where.Z), Color3.fromRGB(28, 26, 22), {Transparency = 0.1})
	local drip = Instance.new("ParticleEmitter")
	drip.Rate = 12
	drip.Lifetime = NumberRange.new(0.9, 1.1)
	drip.Speed = NumberRange.new(0, 0)
	drip.Acceleration = Vector3.new(0, -12, 0)
	drip.EmissionDirection = Enum.NormalId.Bottom
	drip.Size = NumberSequence.new(0.16)
	drip.Color = ColorSequence.new(Color3.fromRGB(70, 80, 90))
	drip.LightInfluence = 0.3
	drip.Parent = stain
	spot(Vector3.new(where.X, 1, where.Z), 4)
	cue(puddle, "VentRattle", 0.6)
	hint("FlashClick", 0.2, 2.4)
	return function()
		destroyAll({pool, stain})
	end
end

-- "Someone is inside the fridge": una figura alta y palida detras del vidrio empanado, con luz fria y golpes
d.FrostedFridge = function()
	zone("Fridge")
	local fridge = target(container("Fridge"), 4)
	local c, s = centerOf(fridge)
	local made = {}
	local frontX = c.X - s.X / 2
	local frost, frostGui = panel("Frost", Vector3.new(s.Z * 0.95, s.Y * 0.95, 0.02), facing(Vector3.new(frontX - 0.04, c.Y, c.Z), Vector3.new(-1, 0, 0)))
	frame(frostGui, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(225, 235, 245), 0.45)
	table.insert(made, frost)
	local figure = Color3.fromRGB(196, 194, 188)
	local h = math.min(s.Y * 0.9, 6.6)
	local floorY = c.Y - s.Y / 2
	local base = Vector3.new(c.X + s.X * 0.15, floorY, c.Z)
	table.insert(made, spawnPart("Legs", Vector3.new(0.6, h * 0.46, 0.7), CFrame.new(base + Vector3.new(0, h * 0.23, 0)), figure))
	table.insert(made, spawnPart("Torso", Vector3.new(0.7, h * 0.34, 1.2), CFrame.new(base + Vector3.new(0, h * 0.63, 0)), figure))
	table.insert(made, ball("Head", 0.95, base + Vector3.new(-0.05, h * 0.88, 0), figure))
	for _, z in ipairs({-0.75, 0.75}) do
		table.insert(made, spawnPart("Arm", Vector3.new(s.X * 0.4, 0.28, 0.28), CFrame.new(base + Vector3.new(-s.X * 0.3, h * 0.72, z)), figure))
		table.insert(made, spawnPart("Hand", Vector3.new(0.06, 0.55, 0.4), CFrame.new(frontX + 0.06, floorY + h * 0.72, c.Z + z), Color3.fromRGB(210, 208, 202)))
	end
	local cold = Instance.new("PointLight")
	cold.Color = Color3.fromRGB(150, 200, 255)
	cold.Range = 9
	cold.Brightness = 0.7
	cold.Parent = frost
	table.insert(made, cold)
	local nextKnock = 2
	local stop = animate(function(_, t)
		if t > nextKnock then
			nextKnock = t + 8
			local k = Sounds.Play("GlassTap", frost, {Volume = 0.5})
			if k then
				k.RollOffMaxDistance = 60
			end
		end
	end)
	spot(c, math.max(s.Y, s.Z) * 0.5)
	cue(fridge, "Knock", 0.8)
	hint("Knock", 0.18, 0.8)
	return function()
		stop()
		destroyAll(made)
	end
end

-- "The tab book was torn apart": muchas hojas grandes y blancas regadas por el mostrador y el piso, flotando un poco
d.BookColor = function()
	zone("Counter")
	local book = target(container("TabBookProp"), 4)
	local c = centerOf(book)
	local made, undos, pages = {}, {}, {}
	if book:IsA("BasePart") then
		local color = book.Color
		book.Color = Color3.fromRGB(60, 50, 40)
		table.insert(undos, function()
			book.Color = color
		end)
	end
	local top = counterTop()
	local loose = group("TornPages")
	mark(loose, c + Vector3.new(0, 0.3, 0))
	for i = 1, 22 do
		local onFloor = i > 10
		local pos = if onFloor then Vector3.new(c.X + math.random(-40, 40) / 10, 0.02, c.Z + math.random(12, 50) / 10) else Vector3.new(c.X + math.random(-30, 30) / 10, top + 0.02, c.Z + math.random(-8, 8) / 10)
		local pg = spawnPart("TornPage", Vector3.new(1.2, 0.03, 1.5), CFrame.new(pos) * CFrame.Angles(math.rad(math.random(-8, 8)), math.random() * math.pi * 2, 0), Color3.fromRGB(245, 240, 220), {Material = Enum.Material.Fabric}, loose)
		table.insert(made, pg)
		table.insert(pages, {Part = pg, Base = pg.CFrame})
	end
	local stop = animate(function(_, t)
		for i, e in ipairs(pages) do
			e.Part.CFrame = e.Base * CFrame.new(0, 0.12 + math.sin(t * 1.5 + i) * 0.12, 0) * CFrame.Angles(0, math.sin(t * 0.7 + i) * 0.4, 0)
		end
	end)
	spot(c, 3.5)
	spot(Vector3.new(c.X, 0.5, c.Z + 2.5), 4)
	cue(book, "PaperRustle", 1)
	hint("PaperRustle", 0.2, 1.2)
	return function()
		stop()
		destroyAll(made)
		for _, u in ipairs(undos) do
			u()
		end
	end
end

-- "The broom is standing by itself": la escoba parada sola en medio del piso, girando rapido y flotando
d.Broom = function()
	zone("Floor")
	local broom = target(container("Broom"), 4)
	local undo = savePivot(broom)
	local original = broom:GetPivot()
	local where = pick(freeFloorSpots())
	local at = Vector3.new(where.X, original.Position.Y, where.Z)
	local stop = animate(function(_, t)
		broom:PivotTo(CFrame.new(at + Vector3.new(0, 0.3 + math.sin(t * 2) * 0.25, 0)) * CFrame.Angles(0, t * 1.8, math.sin(t * 3.1) * 0.05))
	end)
	spot(at, 3)
	cue(broom, "Whisper", 0.8)
	hint("DoorOpen", 0.2, 1.8)
	return function()
		stop()
		undo()
	end
end

-- "Candles are lit on the floor": un circulo grande de velas prendidas en medio de la tienda
d.Candle = function()
	zone("Floor")
	local made, flames = {}, {}
	local center = pick(freeFloorSpots())
	local spots = {}
	local circle = group("CandleCircle")
	mark(circle, center + Vector3.new(0, 0.6, 0))
	local wallCandle = container("Candle")
	if wallCandle then
		target(wallCandle)
		local c, s = centerOf(wallCandle)
		if c then
			table.insert(spots, c + Vector3.new(0, s.Y / 2 + 0.15, 0))
		end
	end
	local n = math.random(7, 9)
	for i = 1, n do
		local a = i / n * math.pi * 2
		local pos = center + Vector3.new(math.cos(a) * 2.2, 0, math.sin(a) * 2.2)
		table.insert(made, standing("FloorCandle", 0.9, 0.34, pos + Vector3.new(0, 0.45, 0), Color3.fromRGB(235, 228, 208), nil, circle))
		table.insert(spots, pos + Vector3.new(0, 1.05, 0))
	end
	for _, pos in ipairs(spots) do
		-- La llama de la vela de la pared queda fuera del grupo
		local inCircle = (pos - center).Magnitude < 4
		local flame = spawnPart("Flame", Vector3.new(0.16, 0.34, 0.16), CFrame.new(pos), Color3.fromRGB(255, 160, 55), {Material = Enum.Material.Neon}, if inCircle then circle else nil)
		table.insert(made, flame)
		table.insert(flames, flame)
	end
	-- Una sola luz bajita para todo el circulo
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 150, 70)
	light.Range = 8
	light.Brightness = 0.9
	light.Parent = flames[#flames]
	local bases = {}
	for i, flame in ipairs(flames) do
		bases[i] = flame.CFrame
	end
	local stop = animate(function()
		for i, flame in ipairs(flames) do
			flame.CFrame = bases[i] + Vector3.new(0, cosmetic:NextNumber(-0.025, 0.025), 0)
		end
	end)
	spot(center + Vector3.new(0, 0.5, 0), 4)
	cue(made[1], "Whisper", 0.8)
	hint("FlashClick", 0.18, 0.5)
	return function()
		stop()
		destroyAll(made)
	end
end

-- "A shelf collapsed": la repisa de arriba se va de frente y las cajas caen al piso con estruendo
d.ShelfTilt = function()
	zone("Shelves")
	local s = target(store.Shelves.ShelfTop, 4)
	local saved = {[s] = s.CFrame}
	local hinge = s.CFrame * CFrame.new(0, 0, s.Size.Z / 2)
	s.CFrame = hinge * CFrame.Angles(math.rad(-24), 0, 0) * hinge:ToObjectSpace(s.CFrame)
	local stock = container("Stock")
	if stock then
		-- Todas las cajas de arriba de la repisa caen al piso frente a ella
		local i = 0
		for _, box in ipairs(stock:GetChildren()) do
			if string.sub(box.Name, 1, 6) == "TopBox" and box:IsA("BasePart") then
				i += 1
				saved[box] = box.CFrame
				box.CFrame = CFrame.new(box.Position.X + math.random(-6, 6) / 10, box.Size.Y / 2, s.Position.Z - 2.4 - (i % 2) * 0.9) * CFrame.Angles(0, math.rad(i * 37), math.rad(if i % 2 == 0 then 90 else 0))
				target(box)
			end
		end
	end
	spot(s.Position, 5)
	spot(Vector3.new(s.Position.X, 0.5, s.Position.Z - 2.6), 6)
	cue(s, "MetalScreech", 0.5)
	hint("DoorOpen", 0.22, 1.2)
	return function()
		for part, cf in pairs(saved) do
			part.CFrame = cf
		end
	end
end

-- "Red writing on the wall": letras rojas grandes en la pared (sobre la ventanilla o la pared izquierda)
d.Poster = function()
	local text = pick({"HE'S INSIDE", "DON'T TRUST THEM", "BEHIND YOU", "HE SEES YOU"})
	local places = {
		{Vector3.new(0, 9.9, -7.47), INSIDE, Vector3.new(11, 2.6, 0.02), "Window"},
		{Vector3.new(-19.93, 10.2, 1.0), Vector3.new(1, 0, 0), Vector3.new(8, 2.4, 0.02), "WallLeft"},
	}
	local where = pick(places)
	zone(where[4])
	local p, gui = panel("Writing", where[3], facing(where[1], where[2]))
	gui.LightInfluence = 0.8
	gui.Brightness = 1.2
	scrawl(gui, text, RED, math.random(-4, 4))
	local poster = container("Poster")
	local posterLabel = label(poster)
	local posterText, posterColor
	if posterLabel then
		target(poster)
		posterText, posterColor = posterLabel.Text, posterLabel.TextColor3
		posterLabel.Text = text
		posterLabel.TextColor3 = RED
	end
	spot(where[1], 4)
	cue(p, "Whisper", 0.8)
	hint("Whisper", 0.18, 1.2)
	return function()
		p:Destroy()
		if posterLabel then
			posterLabel.Text, posterLabel.TextColor3 = posterText, posterColor
		end
	end
end

-- "A doll appeared": una muneca grande con ojos rojos que gira la cabeza hacia ti (mostrador, repisa o piso)
d.Basket = function()
	local top = counterTop()
	local seats = {{Vector3.new(0.9, top + 0.12, -6.3), "Counter"}, {Vector3.new(0, 0.12, -1.5), "Floor"}}
	local shelf = store:FindFirstChild("Shelves") and store.Shelves:FindFirstChild("ShelfTop")
	if shelf then
		table.insert(seats, {shelf.Position + Vector3.new(math.random(-6, 6), shelf.Size.Y / 2 + 0.12, -0.2), "Shelves"})
	end
	local asset = propAsset("Doll")
	local choice = pick(seats)
	local seat = choice[1]
	zone(choice[2])
	local K = 2.4 -- la muneca es mucho mas grande que una de verdad
	local made = {}
	local head
	local headCenter = seat + Vector3.new(0, 0.72 * K, 0)
	local parts = {}
	local assetDoll, assetBase = nil, nil
	if asset then
		assetDoll = fitClone(asset, CFrame.new(seat + Vector3.new(0, 0.6, 0)), Vector3.new(2.8, 2.8, 2.8))
		assetBase = assetDoll:GetPivot()
		table.insert(made, assetDoll)
		head = partOf(assetDoll)
	else
		local doll = Instance.new("Model")
		doll.Name = "Doll"
		local dress = Color3.fromRGB(176, 140, 150)
		local skin = Color3.fromRGB(232, 224, 214)
		spawnPart("Dress", Vector3.new(0.55, 0.5, 0.4) * K, CFrame.new(seat + Vector3.new(0, 0.25 * K, 0)), dress, {Material = Enum.Material.Fabric}, doll)
		for _, x in ipairs({-0.12, 0.12}) do
			spawnPart("Leg", Vector3.new(0.12, 0.12, 0.45) * K, CFrame.new(seat + Vector3.new(x * K, 0.06 * K, 0.38 * K)), skin, nil, doll)
			spawnPart("Arm", Vector3.new(0.1, 0.38, 0.1) * K, CFrame.new(seat + Vector3.new(x * 2.7 * K, 0.28 * K, 0)), skin, nil, doll)
		end
		head = ball("Head", 0.46 * K, headCenter, skin, nil, doll)
		table.insert(parts, {Part = ball("Hair", 0.48 * K, headCenter, Color3.fromRGB(30, 20, 15), nil, doll), Offset = CFrame.new(0, 0.05 * K, 0.04 * K)})
		for _, x in ipairs({-0.09, 0.09}) do
			table.insert(parts, {Part = ball("Eye", 0.11 * K, headCenter, RED, nil, doll), Offset = CFrame.new(x * K, 0.02 * K, -0.21 * K)})
		end
		table.insert(parts, {Part = spawnPart("Mouth", Vector3.new(0.12, 0.03, 0.02) * K, CFrame.new(headCenter), Color3.fromRGB(60, 40, 40), nil, doll), Offset = CFrame.new(0, -0.11 * K, -0.22 * K)})
		doll.Parent = store
		target(doll)
		table.insert(made, doll)
	end
	mark(made[1])
	local yaw = math.pi
	local stop = animate(function(dt)
		local root = nearestRoot(headCenter)
		if assetDoll then
			-- Modelo de la tienda: gira entero, muy despacio, hacia quien este mas cerca
			if root then
				local flat = Vector3.new(root.Position.X - headCenter.X, 0, root.Position.Z - headCenter.Z)
				if flat.Magnitude > 0.1 then
					local goal = math.atan2(-flat.X, -flat.Z)
					yaw = yaw + ((goal - yaw + math.pi) % (math.pi * 2) - math.pi) * math.min(1, dt * 0.8)
				end
			end
			assetDoll:PivotTo(CFrame.new(assetBase.Position) * CFrame.Angles(0, yaw - math.pi, 0) * assetBase.Rotation)
			return
		end
		if root then
			local flat = Vector3.new(root.Position.X - headCenter.X, 0, root.Position.Z - headCenter.Z)
			if flat.Magnitude > 0.1 then
				local goal = math.atan2(-flat.X, -flat.Z)
				local diff = (goal - yaw + math.pi) % (math.pi * 2) - math.pi
				yaw = yaw + diff * math.min(1, dt * 1.5)
			end
		end
		local headCF = CFrame.new(headCenter) * CFrame.Angles(0, yaw, math.rad(12))
		head.CFrame = headCF
		for _, e in ipairs(parts) do
			e.Part.CFrame = headCF * e.Offset
		end
	end)
	spot(seat + Vector3.new(0, 0.4 * K, 0), 2.5)
	cue(head, "Whisper", 0.8)
	hint("Whisper", 0.18, 1.6)
	return function()
		stop()
		destroyAll(made)
	end
end

---------------------------------------------------------------------
-- Anomalias de la ronda 9
---------------------------------------------------------------------
local function tvScreen()
	local tv = store:FindFirstChild("TV")
	if not tv then
		local clutter = container("Clutter")
		tv = clutter and clutter:FindFirstChild("WallTV")
	end
	local screen = tv and (tv:FindFirstChild("Screen", true) or (if tv:IsA("BasePart") then tv else nil))
	return tv, screen
end

local function caption(parent, text, pos, size, color, background)
	local t = Instance.new("TextLabel")
	t.BorderSizePixel = 0
	t.BackgroundColor3 = background or Color3.new(0, 0, 0)
	t.BackgroundTransparency = if background then 0 else 1
	t.Position = pos
	t.Size = size
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.TextColor3 = color
	t.Text = text
	t.ZIndex = 4
	t.Parent = parent
	return t
end

-- Noticiero viejo: conductor detras de su mesa y una cinta de noticias que corre
local function newsShow(gui)
	frame(gui, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(38, 62, 104))
	frame(gui, UDim2.fromScale(0.62, 0.1), UDim2.fromScale(0.3, 0.3), Color3.fromRGB(96, 128, 160), 0, 0.08)
	frame(gui, UDim2.fromScale(0.2, 0.46), UDim2.fromScale(0.34, 0.4), Color3.fromRGB(60, 56, 62), 0, 0.35)
	local head = frame(gui, UDim2.fromScale(0.28, 0.17), UDim2.fromScale(0.18, 0.32), Color3.fromRGB(196, 150, 116), 0, 1)
	frame(head, UDim2.fromScale(0, -0.06), UDim2.fromScale(1, 0.32), Color3.fromRGB(44, 30, 22), 0, 0.5)
	for _, x in ipairs({0.26, 0.62}) do
		frame(head, UDim2.fromScale(x, 0.42), UDim2.fromScale(0.12, 0.08), Color3.fromRGB(20, 16, 14), 0, 1)
	end
	local mouth = frame(head, UDim2.fromScale(0.36, 0.7), UDim2.fromScale(0.28, 0.06), Color3.fromRGB(80, 36, 34), 0, 1)
	frame(gui, UDim2.fromScale(0.05, 0.68), UDim2.fromScale(0.64, 0.2), Color3.fromRGB(94, 62, 40))
	caption(gui, "NIGHT NEWS", UDim2.fromScale(0.04, 0.05), UDim2.fromScale(0.4, 0.13), Color3.new(1, 1, 1), Color3.fromRGB(150, 30, 28))
	frame(gui, UDim2.fromScale(0, 0.86), UDim2.fromScale(1, 0.14), Color3.fromRGB(225, 222, 210)).ZIndex = 3
	local ticker = caption(gui, "NEIGHBORS ASKED TO STAY INDOORS  -  SNOW ALL NIGHT", UDim2.fromScale(1, 0.87), UDim2.fromScale(2.4, 0.12), Color3.fromRGB(24, 22, 22))
	return function(t)
		ticker.Position = UDim2.fromScale(1 - (t * 0.28) % 3.4, 0.87)
		mouth.Size = UDim2.fromScale(0.28, if math.floor(t * 6) % 3 == 0 then 0.14 else 0.05)
		head.Position = UDim2.fromScale(0.28, 0.17 + math.sin(t * 2) * 0.008)
	end
end

-- Caricatura vieja: un personaje redondo rebotando en el campo
local function cartoonShow(gui)
	frame(gui, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(150, 196, 214))
	frame(gui, UDim2.fromScale(0.74, 0.08), UDim2.fromScale(0.16, 0.27), Color3.fromRGB(244, 212, 110), 0, 1)
	frame(gui, UDim2.fromScale(-0.2, 0.68), UDim2.fromScale(1.0, 0.7), Color3.fromRGB(116, 160, 92), 0, 1)
	frame(gui, UDim2.fromScale(0.4, 0.74), UDim2.fromScale(0.9, 0.6), Color3.fromRGB(94, 138, 80), 0, 1)
	local body = frame(gui, UDim2.fromScale(0.2, 0.4), UDim2.fromScale(0.22, 0.37), Color3.fromRGB(226, 122, 72), 0, 1)
	body.ZIndex = 2
	for _, x in ipairs({0.22, 0.54}) do
		local eye = frame(body, UDim2.fromScale(x, 0.2), UDim2.fromScale(0.24, 0.3), Color3.new(1, 1, 1), 0, 1)
		frame(eye, UDim2.fromScale(0.35, 0.4), UDim2.fromScale(0.4, 0.45), Color3.new(0, 0, 0), 0, 1)
	end
	frame(body, UDim2.fromScale(0.28, 0.66), UDim2.fromScale(0.44, 0.1), Color3.fromRGB(60, 20, 16), 0, 1)
	return function(t)
		body.Position = UDim2.fromScale(0.1 + (t * 0.16) % 0.68, 0.52 - math.abs(math.sin(t * 3.4)) * 0.3)
		body.Rotation = math.sin(t * 3.4) * 9
	end
end

-- "The TV is showing an old show": la tele deja la estatica y pasa sola un noticiero o una caricatura
d.TVShow = function()
	local tv, screen = tvScreen()
	if not screen or not screen:IsA("BasePart") then
		error("no TV screen")
	end
	zone("WallRight")
	target(tv, 3)
	local static = screen:FindFirstChild("Static")
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Program"
	gui.Face = if static then static.Face else Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 100
	gui.LightInfluence = 0
	gui.Brightness = 1.1
	gui.ZOffset = 1
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = screen
	local step = if math.random() < 0.5 then newsShow(gui) else cartoonShow(gui)
	-- Lineas de tele vieja por encima
	for i = 0, 11 do
		frame(gui, UDim2.fromScale(0, i / 12), UDim2.fromScale(1, 0.012), Color3.new(0, 0, 0), 0.82).ZIndex = 5
	end
	-- AtmosphereController apaga la estatica mientras haya programa
	screen:SetAttribute("Program", true)
	local nextNote = 1
	local stop = animate(function(_, t)
		step(t)
		if t > nextNote then
			nextNote = t + 2.6
			playAt(screen, "CustomerBell", 0.14, pick({1.25, 1.5, 1.9}), 0.45)
		end
	end)
	cue(screen, "FlashClick", 0.9, 0.6)
	hint("FlashClick", 0.25, 1.1)
	return function()
		stop()
		gui:Destroy()
		screen:SetAttribute("Program", nil)
	end
end

-- "The clock is running backwards": sin prisa, para que haya que fijarse
d.ClockBackwards = function()
	local clock = container("WallClock")
	if not clock then
		error("no wall clock")
	end
	zone("Window")
	target(clock, 4)
	clock:SetAttribute("Frozen", true)
	local minutes = StoreService.ClockMinutes()
	local stop = animate(function(dt)
		minutes = (minutes - dt * 8) % 720
		StoreService.SetWallClock(string.format("%d:%02d", math.floor(minutes / 60), math.floor(minutes % 60)), true)
	end)
	local c = centerOf(clock)
	if c then
		spot(c, 3.5)
	end
	cue(clock, "FlashClick", 0.8, 0.8)
	hint("FlashClick", 0.35, 1.5)
	return function()
		stop()
		clock:SetAttribute("Frozen", nil)
	end
end

-- "A sign has the wrong letters": un letrero de la tienda dice casi lo mismo
local SIGN_SWAPS = {
	["HAPPY HOLIDAYS"] = "HAPPY HOWLIDAYS",
	["CASH ONLY"] = "CASH ONYL",
	["NO LOITERING"] = "NO LOOKING",
	["ICE CREAM\nALL FLAVORS"] = "ICE SCREAM\nALL FLAVORS",
	["PASTA & CANNED"] = "PASTA & CANDLES",
	["SNACKS & JUICE"] = "SNAKES & JUICE",
}
d.SignLetters = function()
	local found, texts = {}, {}
	for _, folderName in ipairs({"Decor", "Gondolas"}) do
		local folder = container(folderName)
		for _, inst in ipairs(if folder then folder:GetDescendants() else {}) do
			if inst:IsA("TextLabel") and SIGN_SWAPS[inst.Text] then
				if not found[inst.Text] then
					found[inst.Text] = {}
					table.insert(texts, inst.Text)
				end
				table.insert(found[inst.Text], inst)
			end
		end
	end
	if #texts == 0 then
		error("no sign to change")
	end
	local original = pick(texts)
	local first
	for _, sign in ipairs(found[original]) do
		sign.Text = SIGN_SWAPS[original]
		local part = sign:FindFirstAncestorWhichIsA("BasePart")
		if part then
			target(part, 2)
			clickable(part)
			first = first or part
		end
	end
	if first then
		local at = first.Position
		zone(if at.Z < -7 then "Window" elseif at.X > 8 then "WallRight" elseif at.X < -15 then "WallLeft" else "Shelves")
		cue(first, "PaperRustle", 0.6, 1.2)
		hint("PaperRustle", 0.15, 1.6)
	end
	return function()
		for _, sign in ipairs(found[original]) do
			sign.Text = original
		end
	end
end

-- "The missing poster is watching you": a la silueta del cartel de desaparecido le salen ojos que te siguen
d.PhotoEyes = function()
	local poster = container("MissingPoster")
	if not (poster and poster:IsA("BasePart")) then
		error("no missing poster")
	end
	zone("Window")
	target(poster, 2.5)
	local p, gui = panel("PosterEyes", Vector3.new(poster.Size.X, poster.Size.Y, 0.02), poster.CFrame * CFrame.new(0, 0, -(poster.Size.Z / 2 + 0.02)))
	gui.PixelsPerStud = 90
	local pupils = {}
	for _, x in ipairs({0.455, 0.545}) do
		local eye = frame(gui, UDim2.fromScale(x, 0.345), UDim2.fromScale(0.072, 0.052), Color3.fromRGB(232, 228, 214), 0, 1)
		eye.AnchorPoint = Vector2.new(0.5, 0.5)
		local pupil = frame(eye, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.45, 0.62), Color3.new(0, 0, 0), 0, 1)
		pupil.AnchorPoint = Vector2.new(0.5, 0.5)
		table.insert(pupils, pupil)
	end
	local stop = animate(function()
		local root = nearestRoot(poster.Position)
		if not root then
			return
		end
		local to = poster.CFrame:PointToObjectSpace(root.Position + Vector3.new(0, 1.5, 0))
		if to.Magnitude < 0.1 then
			return
		end
		local u = to.Unit
		-- La derecha del que mira el cartel es -X de la pieza
		local look = UDim2.fromScale(0.5 - math.round(u.X * 15) / 50, 0.5 - math.round(u.Y * 15) / 50)
		for _, pupil in ipairs(pupils) do
			pupil.Position = look
		end
	end)
	cue(p, "Whisper", 0.45, 0.8)
	hint("PaperRustle", 0.15, 0.8)
	return function()
		stop()
		p:Destroy()
	end
end

-- true si algun jugador de la tienda esta mirando (o muy cerca de) ese punto. El servidor no ve la camara:
-- se usa hacia donde mira el personaje.
local function watched(pos)
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and StoreService.RegionOf(root.Position) == "Shop" then
			local to = Vector3.new(pos.X - root.Position.X, 0, pos.Z - root.Position.Z)
			if to.Magnitude < 7 or root.CFrame.LookVector:Dot(to.Unit) > 0.25 then
				return true
			end
		end
	end
	return false
end

-- "A coat moved by itself": un perchero con abrigo y sombrero (parece alguien) que cambia de sitio si nadie lo mira
d.CoatStand = function()
	zone("Floor")
	local coatStand = Instance.new("Model")
	coatStand.Name = "CoatStand"
	local WOOD = Color3.fromRGB(70, 48, 32)
	local CLOTH = Color3.fromRGB(58, 48, 44)
	local wood = {Material = Enum.Material.Wood}
	local cloth = {Material = Enum.Material.Fabric}
	standing("CoatBase", 0.16, 1.6, Vector3.new(0, 0.08, 0), WOOD, wood, coatStand)
	local pole = standing("CoatPole", 5.8, 0.22, Vector3.new(0, 2.9, 0), WOOD, wood, coatStand)
	spawnPart("Coat", Vector3.new(1.6, 3.2, 0.8), CFrame.new(0, 3.45, 0), CLOTH, cloth, coatStand)
	spawnPart("CoatShoulders", Vector3.new(2.15, 0.5, 0.9), CFrame.new(0, 5.15, 0), CLOTH, cloth, coatStand)
	for _, x in ipairs({-1, 1}) do
		spawnPart("CoatSleeve", Vector3.new(0.42, 2.5, 0.5), CFrame.new(x * 1.08, 3.8, 0) * CFrame.Angles(0, 0, x * math.rad(6)), CLOTH, cloth, coatStand)
	end
	spawnPart("CoatOpening", Vector3.new(0.34, 2.9, 0.04), CFrame.new(0, 3.6, -0.42), Color3.fromRGB(14, 12, 12), cloth, coatStand)
	standing("HatBrim", 0.1, 1.5, Vector3.new(0, 5.95, 0), Color3.fromRGB(34, 30, 30), cloth, coatStand)
	standing("HatTop", 0.6, 0.85, Vector3.new(0, 6.28, 0), Color3.fromRGB(34, 30, 30), cloth, coatStand)
	coatStand.WorldPivot = CFrame.identity
	coatStand.Parent = store
	target(coatStand)
	mark(coatStand)
	table.insert(building.Spawned, coatStand)

	local current
	local function moveTo(pos)
		current = pos
		local root = nearestRoot(pos)
		local yaw = if root then math.atan2(pos.X - root.Position.X, pos.Z - root.Position.Z) else 0
		coatStand:PivotTo(CFrame.new(pos.X, 0, pos.Z) * CFrame.Angles(0, yaw, 0))
	end
	moveTo(pick(freeFloorSpots()))
	local nextMove = 6
	local stop = animate(function(_, t)
		if t < nextMove then
			return
		end
		nextMove = t + 0.5
		if watched(current) then
			return
		end
		local options = {}
		for _, s in ipairs(freeFloorSpots()) do
			if (s - current).Magnitude > 3 and not watched(s) then
				table.insert(options, s)
			end
		end
		if #options > 0 then
			moveTo(pick(options))
			nextMove = t + cosmetic:NextNumber(5, 9)
			playAt(pole, "DoorOpen", 0.2, 1.4, 0.6)
		end
	end)
	cue(pole, "DoorOpen", 0.6, 1.3)
	hint("DoorOpen", 0.16, 1.3)
	return function()
		stop()
		coatStand:Destroy()
	end
end

-- "Cans are stacked way too high": una torre de latas cada vez mas ladeada que no deberia sostenerse
d.CanTower = function()
	zone("Floor")
	local base = pick(freeFloorSpots())
	local colors = {Color3.fromRGB(176, 60, 52), Color3.fromRGB(200, 164, 80), Color3.fromRGB(70, 104, 150), Color3.fromRGB(92, 130, 88)}
	local cans = {}
	local tower = group("CanTower")
	mark(tower)
	for i = 0, 13 do
		local lean = math.sin(i * 0.75) * (0.1 + i * 0.055)
		local side = math.cos(i * 0.55) * i * 0.03
		local pos = base + Vector3.new(lean, 0.34 + i * 0.68, side)
		table.insert(cans, standing("TowerCan", 0.68, 0.64, pos, colors[i % #colors + 1], {Material = Enum.Material.Metal}, tower))
		table.insert(cans, standing("TowerCanLabel", 0.3, 0.66, pos, Color3.fromRGB(232, 226, 210), nil, tower))
	end
	spot(base + Vector3.new(0, 4, 0), 2.5)
	cue(cans[1], "VentRattle", 0.45, 1.6)
	hint("FlashClick", 0.25, 0.55)
	return function()
		destroyAll(cans)
	end
end

-- "The fridge door keeps opening": una puerta de vidrio del refri se abre despacio y se cierra de golpe
d.FridgeDoor = function()
	local fridge = container("Fridge")
	if not fridge then
		error("no fridge")
	end
	local c, s = centerOf(fridge)
	zone("Fridge")
	target(fridge, 2)
	local width = s.Z / 3 - 0.1
	local height = s.Y - 1.1
	local hinge = CFrame.new(c.X - s.X / 2 - 0.15, c.Y, c.Z - s.Z / 2 + math.random(0, 2) * s.Z / 3)
	local TRIMC = Color3.fromRGB(165, 170, 176)
	local metal = {Material = Enum.Material.Metal}
	local parts = {}
	local loose = group("LooseDoor")
	mark(loose)
	local function add(size, offset, color, props)
		local part = spawnPart("LooseDoor", size, hinge * offset, color, props, loose)
		table.insert(parts, {Part = part, Offset = offset})
		return part
	end
	local glass = add(Vector3.new(0.05, height, width), CFrame.new(0, 0, width / 2), Color3.fromRGB(190, 215, 230), {Material = Enum.Material.Glass, Transparency = 0.55})
	for _, y in ipairs({-height / 2, height / 2}) do
		add(Vector3.new(0.12, 0.14, width), CFrame.new(0, y, width / 2), TRIMC, metal)
	end
	for _, z in ipairs({0.06, width - 0.06}) do
		add(Vector3.new(0.12, height, 0.14), CFrame.new(0, 0, z), TRIMC, metal)
	end
	add(Vector3.new(0.12, 1.6, 0.08), CFrame.new(-0.14, 0, width - 0.3), Color3.fromRGB(205, 208, 212), metal)
	local function swing(angle)
		local cf = hinge * CFrame.Angles(0, -angle, 0)
		for _, e in ipairs(parts) do
			e.Part.CFrame = cf * e.Offset
		end
	end
	local OPEN = math.rad(72)
	local stage = 0
	local stop = animate(function(_, t)
		local phase = t % 6
		if phase < 1.8 then
			if stage ~= 1 then
				stage = 1
				playAt(glass, "DoorOpen", 0.35, 0.9, 1.8)
			end
			local a = phase / 1.8
			swing(OPEN * a * a * (3 - 2 * a))
		elseif phase < 3.4 then
			swing(OPEN)
		elseif phase < 3.8 then
			swing(OPEN * (1 - (phase - 3.4) / 0.4))
		elseif stage == 1 then
			stage = 2
			swing(0)
			playAt(glass, "DoorClose", 0.45, 1.1, 1.5)
		end
	end)
	spot(Vector3.new(hinge.X - 1, c.Y, hinge.Z + width / 2), 2.5)
	cue(glass, "DoorOpen", 0.8)
	hint("DoorClose", 0.2, 1.5)
	return function()
		stop()
		for _, e in ipairs(parts) do
			e.Part:Destroy()
		end
	end
end

-- "A ceiling fan started spinning": los ventiladores estan parados desde el apagon; este arranca solo, al reves
d.CeilingFan = function()
	local decor = container("Decor")
	local fans = {}
	for i = 1, 2 do
		local f = decor and decor:FindFirstChild("CeilingFan" .. i)
		if f then
			table.insert(fans, f)
		end
	end
	if #fans == 0 then
		error("no ceiling fan")
	end
	local fan = pick(fans)
	zone("Ceiling")
	target(fan, 2)
	clickable(fan)
	local blades = {}
	for _, part in ipairs(fan:GetDescendants()) do
		if part:IsA("BasePart") and part.Name == "Blade" then
			blades[part] = part.CFrame
		end
	end
	local rotate
	if next(blades) then
		local motor = fan:FindFirstChild("Motor", true)
		local center = if motor then motor.Position else fan:GetPivot().Position
		rotate = function(angle)
			local turn = CFrame.new(center) * CFrame.Angles(0, angle, 0) * CFrame.new(-center)
			for part, cf in pairs(blades) do
				part.CFrame = turn * cf
			end
		end
	else
		local pivot = fan:GetPivot()
		rotate = function(angle)
			fan:PivotTo(CFrame.new(pivot.Position) * CFrame.Angles(0, angle, 0) * pivot.Rotation)
		end
	end
	local angle, speed = 0, 0
	local stop = animate(function(dt)
		speed = math.min(2.6, speed + dt * 0.8)
		angle = (angle - speed * dt) % (math.pi * 2)
		rotate(angle)
	end)
	local at = centerOf(fan)
	spot(at, 3)
	cue(fan, "VentRattle", 0.45, 1.25)
	hint("VentRattle", 0.12, 1.6)
	return function()
		stop()
		rotate(0)
	end
end

-- "That product is way too big": una copia gigante de un producto parada en medio del piso
d.GiantProduct = function()
	local p = randomProduct(true)
	local visual = p:FindFirstChild("Visual")
	local unit = visual and visual:FindFirstChildWhichIsA("Model")
	if not unit then
		error("product without visual")
	end
	zone("Floor")
	local where = pick(freeFloorSpots())
	local giant = unit:Clone()
	giant.Name = "GiantProduct"
	for _, part in ipairs(giant:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = true
			part.CanTouch = false
		end
	end
	giant.Parent = store
	table.insert(building.Spawned, giant)
	local _, size = giant:GetBoundingBox()
	local k = math.min(4.6 / math.max(size.Y, 0.2), 5.5 / math.max(size.X, size.Z, 0.2))
	giant:ScaleTo(giant:GetScale() * k)
	local box, big = giant:GetBoundingBox()
	giant:PivotTo(giant:GetPivot() + (Vector3.new(where.X, big.Y / 2, where.Z) - box.Position))
	target(giant)
	spot(Vector3.new(where.X, big.Y / 2, where.Z), 2.5)
	cue(giant, "HeavyStep", 1, 0.8)
	hint("HeavyStep", 0.25, 0.8)
	return function()
		giant:Destroy()
	end
end

-- "The doormat says something else": el tapete (el WELCOME del mapa si lo hay, o el de la puerta de atras) con otra palabra
d.WelcomeMat = function()
	local word = pick({"UNWELCOME", "GO AWAY", "RUN HOME"})
	local mat = store:FindFirstChild("WelcomeMat", true)
	local existing = mat and mat:FindFirstChildWhichIsA("TextLabel", true)
	if existing then
		local original = existing.Text
		existing.Text = word
		zone("Floor")
		target(mat, 2)
		cue(mat, "PaperRustle", 0.7, 0.7)
		hint("Footstep", 0.25, 0.7)
		return function()
			existing.Text = original
		end
	end
	local decor = container("Decor")
	local rug = decor and (decor:FindFirstChild("BackDoorMat") or decor:FindFirstChild("CounterRug"))
	if not rug then
		error("no rug for the doormat")
	end
	local c, s = centerOf(rug)
	zone("Floor")
	target(rug, 1.5)
	-- Acostado: la cara Front mira arriba y el texto se lee caminando hacia el fondo
	local pos = Vector3.new(c.X, c.Y + s.Y / 2 + 0.02, c.Z)
	local p, gui = panel("MatWord", Vector3.new(s.X * 0.85, s.Z * 0.75, 0.02), CFrame.lookAt(pos, pos + Vector3.new(0, 1, 0), Vector3.new(0, 0, 1)))
	gui.LightInfluence = 0.8
	frame(gui, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(62, 46, 32), 0, 0.08)
	caption(gui, word, UDim2.fromScale(0.06, 0.12), UDim2.fromScale(0.88, 0.76), Color3.fromRGB(226, 208, 164))
	cue(p, "PaperRustle", 0.7, 0.7)
	hint("Footstep", 0.25, 0.7)
	return function()
		p:Destroy()
	end
end

-- "A shadow with no one there": una sombra de persona acostada en el piso, que gira muy despacio hacia quien pasa
d.FloorShadow = function()
	zone("Floor")
	local where = pick(freeFloorSpots())
	local parts = {}
	local body = group("Shadow")
	mark(body)
	local function add(size, offset, shape)
		local part = spawnPart("Shadow", size, CFrame.new(where), Color3.new(0, 0, 0), {Transparency = 0.32, Shape = shape}, body)
		table.insert(parts, {Part = part, Offset = CFrame.new(0, 0, 3.3) * offset})
	end
	local block = Enum.PartType.Block
	for _, x in ipairs({-1, 1}) do
		add(Vector3.new(0.45, 0.02, 2.7), CFrame.new(x * 0.38, 0, -1.4) * CFrame.Angles(0, math.rad(x * -5), 0), block)
		add(Vector3.new(0.32, 0.02, 2.6), CFrame.new(x * 1.05, 0, -3.7) * CFrame.Angles(0, math.rad(x * -12), 0), block)
	end
	add(Vector3.new(1.45, 0.019, 2.5), CFrame.new(0, 0, -3.9), block)
	add(Vector3.new(0.02, 1.1, 1.1), CFrame.new(0, 0, -5.8) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
	local yaw = math.random() * math.pi * 2
	local function place()
		local cf = CFrame.new(where.X, 0.12, where.Z) * CFrame.Angles(0, yaw, 0)
		for _, e in ipairs(parts) do
			e.Part.CFrame = cf * e.Offset
		end
	end
	place()
	local stop = animate(function(dt)
		local root = nearestRoot(where)
		if root then
			local goal = math.atan2(where.X - root.Position.X, where.Z - root.Position.Z)
			local diff = (goal - yaw + math.pi) % (math.pi * 2) - math.pi
			yaw = yaw + math.clamp(diff, -dt * 0.12, dt * 0.12)
			place()
		end
	end)
	spot(where + Vector3.new(0, 0.5, 0), 3)
	cue(parts[1].Part, "Whisper", 0.35, 0.7)
	hint("Whisper", 0.14, 0.6)
	return function()
		stop()
		for _, e in ipairs(parts) do
			e.Part:Destroy()
		end
	end
end

-- "Footprints on the ceiling": pisadas que van apareciendo arriba, una por una
d.CeilingPrints = function()
	zone("Ceiling")
	local dir = if math.random() < 0.5 then 1 else -1
	local prints = {}
	local trail = group("CeilingPrints")
	for i = 0, 15 do
		local pos = Vector3.new(dir * (-12 + i * 1.6), 11.94, 6.5 + (if i % 2 == 0 then 0.4 else -0.4))
		table.insert(prints, spawnPart("CeilingPrint", Vector3.new(1.3, 0.04, 0.7), CFrame.new(pos), Color3.fromRGB(128, 98, 70),
			{Material = Enum.Material.Mud, Transparency = 1}, trail))
	end
	mark(trail, prints[3].Position)
	local shown = 0
	local nextStep = 0
	local stop = animate(function(_, t)
		if shown < #prints and t >= nextStep then
			nextStep = t + 0.5
			shown += 1
			prints[shown].Transparency = 0
			playAt(prints[shown], "Footstep", 0.45, 0.6, 1)
		end
	end)
	for _, i in ipairs({3, 8, 13}) do
		spot(prints[i].Position, 3)
	end
	cue(prints[1], "Footstep", 0.8, 0.6)
	hint("Footstep", 0.35, 0.55)
	return function()
		stop()
		destroyAll(prints)
	end
end

-- "The register is ringing by itself": la caja marca sola, el total sube y el cajon salta
d.RegisterRings = function()
	local reg = container("Register")
	if not reg then
		error("no register")
	end
	zone("Counter")
	target(reg, 3)
	local c, s = centerOf(reg)
	local total = reg:FindFirstChild("Total", true)
	local made = {}
	if not (total and total:IsA("TextLabel")) then
		local p, gui = panel("RegisterTotal", Vector3.new(1.3, 0.45, 0.04), facing(c + Vector3.new(0, s.Y / 2 + 0.3, 0), Vector3.new(0, 0, 1)))
		total = caption(gui, "$ 0.00", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(120, 255, 140), Color3.fromRGB(16, 24, 18))
		table.insert(made, p)
	end
	local original = total.Text
	local drawer = reg:FindFirstChild("Drawer")
	local shut = drawer and drawer:IsA("BasePart") and drawer.CFrame or nil
	local speaker = partOf(reg)
	local amount, beats = 0, 0
	local nextBeat = 0.5
	local stop = animate(function(_, t)
		if t < nextBeat then
			return
		end
		nextBeat = t + 0.75
		beats += 1
		amount += math.random(3, 40) + 0.99
		total.Text = string.format("$ %.2f", amount % 1000)
		local ring = beats % 5 == 0
		if ring then
			playAt(speaker, "CustomerBell", 0.4, 1.8, 0.8)
		else
			playAt(speaker, "FlashClick", 0.2, 1.3, 0.4)
		end
		if shut then
			drawer.CFrame = if ring then shut * CFrame.new(0, 0, 0.8) else shut
		end
	end)
	spot(c, 3)
	cue(reg, "CustomerBell", 0.7, 1.8)
	hint("FlashClick", 0.35, 1.3)
	return function()
		stop()
		total.Text = original
		if shut then
			drawer.CFrame = shut
		end
		destroyAll(made)
	end
end

local function someoneNear(point, radius)
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and ((root.Position - point) * Vector3.new(1, 0, 1)).Magnitude < radius then
			return true
		end
	end
	return false
end

local function someoneIn(region)
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and StoreService.RegionOf(root.Position) == region then
			return true
		end
	end
	return false
end

-- "A light is on under the storeroom door": la puerta de la bodega se cierra sola y adentro hay luz y alguien camina
d.StoreroomLight = function()
	local rooms = container("Rooms")
	local room = rooms and rooms:FindFirstChild("Bodega")
	local door = room and room:FindFirstChild("Door")
	if not door then
		error("no storeroom door")
	end
	local point = StoreService.DoorPoint("Bodega")
	zone("WallLeft")
	target(door, 1)
	-- Solo se cierra si no hay nadie adentro ni en el hueco
	local closed = false
	if StoreService.IsDoorOpen("Bodega") and not someoneIn("Bodega") and not someoneNear(point, 4.5) then
		StoreService.SetDoor("Bodega", false)
		closed = true
	end
	local x = point.X + 0.55
	local strip = spawnPart("UnderDoorLight", Vector3.new(0.08, 0.07, 6.4), CFrame.new(x, 0.07, point.Z), Color3.fromRGB(255, 208, 120), {Material = Enum.Material.Neon})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 196, 110)
	light.Range = 5
	light.Brightness = 0.7
	light.Parent = strip
	-- Si la puerta se quedo abierta (habia alguien adentro), se marca la rendija de luz y no la puerta
	if StoreService.IsDoorOpen("Bodega") then
		mark(strip)
	end
	-- Dos sombras de pies que tapan la luz al pasar
	local feet = {}
	for i = 1, 2 do
		feet[i] = spawnPart("Feet", Vector3.new(0.14, 0.12, 0.55), CFrame.new(x, 0.08, point.Z), Color3.new(0, 0, 0))
	end
	local nextStep = 3
	local stop = animate(function(_, t)
		local z = point.Z + math.sin(t * 0.55) * 2.3
		feet[1].CFrame = CFrame.new(x, 0.08, z - 0.45)
		feet[2].CFrame = CFrame.new(x, 0.08, z + 0.45)
		if t > nextStep then
			nextStep = t + 4.5
			playAt(strip, "Footstep", 0.3, 0.75, 1)
		end
	end)
	spot(Vector3.new(x, 0.5, point.Z), 3)
	cue(strip, "DoorClose", 0.9)
	hint("Footstep", 0.3, 0.75)
	return function()
		stop()
		strip:Destroy()
		destroyAll(feet)
		if closed and not someoneIn("Bodega") then
			StoreService.SetDoor("Bodega", true)
		end
	end
end

---------------------------------------------------------------------
-- Reportar con un clic
---------------------------------------------------------------------
local function distanceToBox(cf, size, pos)
	local p = cf:PointToObjectSpace(pos)
	local h = size / 2
	local dx = math.max(math.abs(p.X) - h.X, 0)
	local dy = math.max(math.abs(p.Y) - h.Y, 0)
	local dz = math.max(math.abs(p.Z) - h.Z, 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Que tan cerca quedo el clic de una anomalia: 0 si le dio de lleno, nil si no le dio
local function clickScore(entry, hit, pos)
	local best = nil
	for _, t in ipairs(entry.Targets) do
		local inst = t.Inst
		if inst and inst.Parent then
			if hit and (hit == inst or hit:IsDescendantOf(inst)) then
				return 0
			end
			if pos then
				local cf, size = boxOf(inst)
				if cf then
					local dist = distanceToBox(cf, size, pos)
					if dist <= t.Margin + settings.ReportSlack and (best == nil or dist < best) then
						best = dist
					end
				end
			end
		end
	end
	if pos then
		for _, s in ipairs(entry.Spots) do
			local dist = (pos - s.Pos).Magnitude - s.Radius - settings.ReportSlack
			if dist <= 0 and (best == nil or math.max(dist, 0) < best) then
				best = math.max(dist, 0) + 0.05
			end
		end
	end
	return best
end

-- Reporte por clic: devuelve el id de la anomalia reportada, o nil si ahi no habia nada raro.
-- fromPosition (opcional): donde esta parado quien reporta; desde muy lejos no cuenta.
function AnomalyService.ReportAt(hitInstance, hitPosition, fromPosition)
	local hit = if typeof(hitInstance) == "Instance" then hitInstance else nil
	local pos = if typeof(hitPosition) == "Vector3" and hitPosition == hitPosition then hitPosition else nil
	if hit and not pos and hit:IsA("BasePart") then
		pos = hit.Position
	end
	if not hit and not pos then
		return nil
	end
	if pos and typeof(fromPosition) == "Vector3" and (pos - fromPosition).Magnitude > MAX_REPORT_DISTANCE then
		return nil
	end
	local bestId, bestScore = nil, math.huge
	for id, entry in pairs(active) do
		local score = clickScore(entry, hit, pos)
		if score and score < bestScore then
			bestId, bestScore = id, score
		end
	end
	if bestId and AnomalyService.Report(bestId) then
		return bestId
	end
	return nil
end

---------------------------------------------------------------------
-- API
---------------------------------------------------------------------
function AnomalyService.IsActive(id)
	return active[id] ~= nil
end

function AnomalyService.CountActive()
	local n = 0
	for _ in pairs(active) do
		n = n + 1
	end
	return n
end

function AnomalyService.ActiveIds()
	local ids = {}
	for id in pairs(active) do
		table.insert(ids, id)
	end
	return ids
end

-- Anomalias que usan la misma cosa de la tienda: nunca dos a la vez
local USES = {
	WallClock = "clock", ClockBackwards = "clock",
	ExtraSoda = "fridge", FrostedFridge = "fridge", FridgeDoor = "fridge",
	Register = "register", RegisterRings = "register",
	MovedProduct = "product", MissingProduct = "product", GiantProduct = "product",
}

local function inUse(id)
	local use = USES[id]
	if use then
		for other in pairs(active) do
			if USES[other] == use then
				return true
			end
		end
	end
	return false
end

-- Activa una anomalia al azar: evita las dos ultimas y las zonas que ya tienen una activa. Devuelve su id o nil.
-- onlyEasy: solo las marcadas Easy en Config.Anomalies (las noches de aprendizaje)
-- skip = {[id] = true}: las que no pueden salir ahora
function AnomalyService.TriggerRandom(onlyEasy, skip)
	local areas = Config.AnomalyAreas or {}
	local busy = {}
	for id in pairs(active) do
		if areas[id] then
			busy[areas[id]] = true
		end
	end
	local function options(strict)
		local list = {}
		for _, a in ipairs(Config.Anomalies) do
			local id = a.Id
			if not active[id] and d[id] and not (skip and skip[id]) and not inUse(id) and (not onlyEasy or a.Easy) and (not strict or (not table.find(recent, id) and not busy[areas[id] or ""])) then
				table.insert(list, id)
			end
		end
		return list
	end
	local list = options(true)
	if #list == 0 then
		list = options(false)
	end
	if #list == 0 then
		return nil
	end
	return AnomalyService.Trigger(pick(list))
end

-- Zona de una anomalia activa ("Window", "Fridge"...): la de esta vez si la definicion la fijo, si no la de Config.AnomalyAreas
function AnomalyService.AreaOf(id)
	local entry = active[id]
	return (entry and entry.Area) or Config.AnomalyAreas[id]
end

-- Ayudas de la noche (las fija GameManager al empezar cada noche):
--   ReportSlack : studs extra de tolerancia al hacer clic
--   CanReveal   : funcion(player) -> bool; false = ahora no se puede usar la pista completa (persecucion, atrapado)
function AnomalyService.Configure(opts)
	settings.ReportSlack = tonumber(opts and opts.ReportSlack) or 0.8
	settings.CanReveal = opts and opts.CanReveal or nil
end

-- Pista completa (flecha y contorno) de la anomalia mas cercana, solo para ese jugador, durante Config.AnomalyHints.RevealTime.
-- Devuelve false si no hay ninguna activa o si ahora no se puede: quien la llama no debe cobrar en ese caso.
function AnomalyService.RevealNearest(player)
	local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or (settings.CanReveal and not settings.CanReveal(player)) then
		return false
	end
	local best, bestDist = nil, math.huge
	for _, entry in pairs(active) do
		local at = entry.MarkAt or (entry.Mark and entry.Mark.Parent and centerOf(entry.Mark)) or entry.Published:GetAttribute("Point")
		local dist = (at - root.Position).Magnitude
		if dist < bestDist then
			best, bestDist = entry, dist
		end
	end
	if not best then
		return false
	end
	player:SetAttribute("AnomalyReveal", best.Published.Name)
	player:SetAttribute("AnomalyRevealUntil", workspace:GetServerTimeNow() + Config.AnomalyHints.RevealTime)
	return true
end

-- Id de la anomalia activa que lleva mas tiempo sin pista (o nil), para que el vecino la comente.
-- Pedirla cuenta como pista: la siguiente vez sale otra.
function AnomalyService.HintSubject()
	local best, oldest = nil, math.huge
	for id, entry in pairs(active) do
		if entry.LastHint < oldest then
			best, oldest = id, entry.LastHint
		end
	end
	if best then
		active[best].LastHint = os.clock()
	end
	return best
end

-- Grunido del perro de afuera: su ladrido muy lento y bajito, sin cartel
local function dogGrowl()
	local street = workspace:FindFirstChild("Street")
	local canelo = street and street:FindFirstChild("Canelo")
	local head = canelo and partOf(canelo:FindFirstChild("Head") or canelo)
	if head then
		Sounds.Play("Bark", head, {PlaybackSpeed = 0.5, Volume = 0.45, Duration = 2.2})
	end
end

-- Pistas que se repiten: un solo ciclo para todas las activas
task.spawn(function()
	local nextGrowl = 0
	while true do
		task.wait(0.5)
		local now = os.clock()
		local count = 0
		for _, entry in pairs(active) do
			count += 1
			if now >= entry.NextHint then
				entry.NextHint = now + cosmetic:NextNumber(14, 22)
				local anchor = entry.Anchor
				if anchor and anchor.Parent then
					entry.LastHint = now
					playAt(anchor, entry.Hint.Sound, entry.Hint.Volume, entry.Hint.Speed, 1.6)
					StoreService.LampTap(anchor.Position)
				end
			end
		end
		if count < 2 then
			nextGrowl = now + 4
		elseif now >= nextGrowl then
			nextGrowl = now + cosmetic:NextNumber(16, 26)
			dogGrowl()
		end
	end
end)

-- Le cuenta a los clientes que hay algo que marcar y donde
local function publish(entry)
	publishedCount += 1
	local point = entry.MarkAt or (entry.Mark and centerOf(entry.Mark)) or (entry.Anchor and entry.Anchor.Position)
		or (entry.Spots[1] and entry.Spots[1].Pos) or Vector3.zero
	local value = Instance.new("ObjectValue")
	value.Name = "Hint" .. publishedCount
	value.Value = entry.Mark
	value:SetAttribute("Point", point)
	value:SetAttribute("Fixed", entry.MarkAt ~= nil)
	value:SetAttribute("Area", entry.Area)
	value:SetAttribute("Since", workspace:GetServerTimeNow())
	value.Parent = published
	entry.Published = value
end

-- Apaga una anomalia (la deshace)
local function dispose(entry)
	entry.Published:Destroy()
	local ok, err = pcall(entry.Undo)
	if not ok then
		warn("Anomaly undo failed: " .. tostring(err))
	end
	for _, fn in ipairs(entry.Cleanup) do
		fn()
	end
	destroyAll(entry.Spawned)
end

function AnomalyService.Trigger(id)
	if active[id] or not d[id] or inUse(id) then
		return nil
	end
	building = {Targets = {}, Spots = {}, Spawned = {}, Cleanup = {}}
	local ok, undo = pcall(d[id])
	local reg = building
	building = nil
	if ok and type(undo) == "function" then
		local now = os.clock()
		local first = reg.Targets[1]
		local entry = {
			Undo = undo, Targets = reg.Targets, Spots = reg.Spots, Spawned = reg.Spawned, Cleanup = reg.Cleanup,
			Area = reg.Area or Config.AnomalyAreas[id], Mark = reg.Mark or (first and first.Inst), MarkAt = reg.MarkAt,
			Anchor = reg.Anchor, Hint = reg.Hint or {Sound = "DoorOpen", Volume = 0.2, Speed = 1.45},
			LastHint = now, NextHint = now + cosmetic:NextNumber(14, 22),
		}
		publish(entry)
		active[id] = entry
		StoreService.CutHum()
		table.insert(recent, 1, id)
		while #recent > 2 do
			table.remove(recent)
		end
		return id
	end
	-- Si fallo a medias (por ejemplo falta un prop), lo que alcanzo a crear se borra
	for _, fn in ipairs(reg.Cleanup) do
		fn()
	end
	destroyAll(reg.Spawned)
	if ok then
		-- La definicion no devolvio como deshacerse: se deja como estaba lo que se pueda
		warn("Anomaly failed: " .. id .. " (no undo function)")
	else
		warn("Anomaly failed: " .. id .. " " .. tostring(undo))
	end
	return nil
end

-- Reporte de un jugador por id. Devuelve true si la anomalia estaba activa.
function AnomalyService.Report(id)
	local entry = active[id]
	if entry then
		active[id] = nil
		dispose(entry)
		return true
	end
	return false
end

function AnomalyService.ClearAll()
	for id, entry in pairs(active) do
		active[id] = nil
		dispose(entry)
	end
end

return AnomalyService
