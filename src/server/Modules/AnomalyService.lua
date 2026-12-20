-- AnomalyService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > AnomalyService
-- Activa y quita las anomalias de la tienda, y revisa los reportes.
-- Cada definicion cambia algo grande y evidente (sin sangre: el juego es para todo publico), avisa con un
-- sonido en el lugar que se oye en toda la tienda y un destello, registra lo que cambio para que el jugador lo pueda reportar con un clic,
-- y devuelve una funcion que deja todo exactamente como estaba.
-- Los props pueden ser modelos de la Creator Store (Assets.Props), asi que los efectos actuan sobre el
-- contenedor entero (moverlo, ocultarlo, resaltarlo, poner cosas al lado), no sobre piezas internas.
-- Los Id son los de Config.Anomalies; algunos ya no coinciden con lo que hacen (por ejemplo "Calendar"
-- son huellas de manos en el vidrio): el nombre visible esta en Config.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local StoreService = require(script.Parent:WaitForChild("StoreService"))
-- Todo el azar de las anomalias (y de sus variantes) sale del Random de la partida, no del math.random global
local math = require(script.Parent:WaitForChild("GameRandom")).Math

local AnomalyService = {}

local store = workspace:WaitForChild("Store")
local active = {} -- [id] = {Undo = funcion, Targets = {...}, Spots = {...}}
local recent = {} -- las ultimas anomalias que salieron, para no repetirlas seguidas

local PALE = Color3.fromRGB(214, 212, 204)
local CLICK_MARGIN = 3 -- studs de tolerancia alrededor de lo que cambio (reportar es generoso a proposito)

-- Ayudas que fija GameManager en cada noche (ver Configure)
local settings = {Flash = false, ShimmerAfter = nil, ReportSlack = 0.8}

local function font(name, fallback)
	local ok, f = pcall(function()
		return Enum.Font[name]
	end)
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
		local ok, cf, size = pcall(function()
			return inst:GetBoundingBox()
		end)
		if ok then
			return cf, size
		end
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

-- Aviso al aparecer: sonido 3D en el objeto (se oye en toda la tienda) y un destello que late tres veces
local function cue(where, soundName, volume)
	local p = partOf(where)
	if not p then
		return
	end
	local snd = Sounds.Play(soundName or "Whisper", p, {Volume = volume or 0.8})
	if snd then
		snd.RollOffMinDistance = 14
		snd.RollOffMaxDistance = 75
	end
	local glint = Instance.new("PointLight")
	glint.Name = "AnomalyGlint"
	glint.Color = Color3.fromRGB(255, 90, 60)
	glint.Range = 18
	glint.Brightness = 0
	glint.Parent = p
	task.spawn(function()
		for _ = 1, 3 do
			glint.Brightness = 6
			task.wait(0.2)
			glint.Brightness = 0.5
			task.wait(0.2)
		end
		glint:Destroy()
	end)
end

-- Repite fn(dt, t) en cada frame mientras la anomalia este activa; devuelve la funcion que la detiene
local function animate(fn)
	local running = true
	task.spawn(function()
		local t = 0
		while running do
			local dt = RunService.Heartbeat:Wait()
			t = t + dt
			if running then
				local ok = pcall(fn, dt, t)
				if not ok then
					running = false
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

-- Tinte encima de cualquier modelo (funciona aunque las mallas tengan textura propia)
local function tint(inst, color, fill)
	local h = Instance.new("Highlight")
	h.Name = "AnomalyTint"
	h.Adornee = inst
	h.FillColor = color
	h.FillTransparency = fill or 0.25
	h.OutlineTransparency = 1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = inst
	return h
end

local function propAsset(name)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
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
		pcall(function()
			m:ScaleTo(m:GetScale() * k)
		end)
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
-- Las 25 anomalias (todas grandes y con sonido en el lugar; las "Easy" de Config son las mas evidentes)
---------------------------------------------------------------------
local d = {}

local GLOW = Color3.fromRGB(235, 245, 255)
local RED = Color3.fromRGB(255, 40, 40)

-- "Glowing handprints": manos grandes y brillantes en el vidrio por dentro (ventanilla, refri o pared del fondo)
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
		{"WallBack", function()
			local pos = Vector3.new(math.random(-12, 6), 9.4, 26.43)
			return Vector3.new(6, 2.6, 0.02), facing(pos, Vector3.new(0, 0, -1))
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
	gui.LightInfluence = 0 -- brillan solas, aunque la tienda este oscura
	gui.Brightness = 2
	for _ = 1, math.random(7, 10) do
		handprint(gui, math.random(12, 88) / 100, math.random(25, 75) / 100, math.random(14, 20) / 100, math.random(-20, 20), GLOW)
	end
	frame(gui, UDim2.fromScale(math.random(15, 45) / 100, 0.8), UDim2.fromScale(0.4, 0.05), GLOW, 0.3, 1, math.random(-8, 8))
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(170, 205, 255)
	light.Range = 16
	light.Brightness = 2.5
	light.Parent = p
	cue(p, "Knock", 0.9)
	return function()
		p:Destroy()
	end
end

-- "Ms. Alice's photo changed": cara palida con ojos negros y sonrisa enorme, de cabeza, con brillo rojo
d.Photo = function()
	zone("WallLeft")
	local photo = target(container("Photo"))
	local sg = Instance.new("SurfaceGui")
	sg.Name = "WrongFace"
	sg.Face = Enum.NormalId.Right
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 80
	sg.ZOffset = 2
	sg.LightInfluence = 0
	sg.Parent = photo
	frame(sg, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(150, 15, 15))
	local head = frame(sg, UDim2.fromScale(0.18, 0.08), UDim2.fromScale(0.64, 0.82), PALE, 0, 0.5)
	for _, x in ipairs({0.16, 0.56}) do
		frame(head, UDim2.fromScale(x, 0.25), UDim2.fromScale(0.28, 0.24), Color3.fromRGB(5, 5, 5), 0, 1)
	end
	local mouth = frame(head, UDim2.fromScale(0.08, 0.6), UDim2.fromScale(0.84, 0.2), Color3.fromRGB(25, 20, 20), 0, 0.5)
	for i = 0, 6 do
		frame(mouth, UDim2.fromScale(0.08 + i * 0.12, 0.05), UDim2.fromScale(0.08, 0.35), Color3.fromRGB(230, 225, 205))
	end
	-- Siempre queda de cabeza, con un brillo rojo alrededor
	local undoPivot = savePivot(photo)
	photo:PivotTo(photo:GetPivot() * CFrame.Angles(math.pi, 0, 0))
	local glow = tint(photo, RED, 0.6)
	glow.OutlineTransparency = 0
	glow.OutlineColor = RED
	local light = Instance.new("PointLight")
	light.Color = RED
	light.Range = 14
	light.Brightness = 3
	light.Parent = partOf(photo)
	cue(photo, "PaperRustle", 0.9)
	return function()
		sg:Destroy()
		glow:Destroy()
		light:Destroy()
		undoPivot()
	end
end

-- "The fridge sodas are glowing": las bebidas del refri brillan verde fuerte y la luz del refri late
d.ExtraSoda = function()
	zone("Fridge")
	local fridge = target(container("Fridge"))
	local saved, made = {}, {}
	local function glowUp(part)
		saved[part] = {part.Color, part.Material}
		part.Color = Color3.fromRGB(80, 255, 120)
		part.Material = Enum.Material.Neon
		target(part)
	end
	for _, soda in ipairs(store:GetDescendants()) do
		if soda:IsA("BasePart") and (soda.Name == "FridgeSoda" or soda.Name == "Bottle" or soda.Name == "Can") and soda:IsDescendantOf(store) then
			local c, s = centerOf(fridge)
			if c and (soda.Position - c).Magnitude < math.max(s.X, s.Y, s.Z) then
				glowUp(soda)
			end
		end
	end
	local c, s = centerOf(fridge)
	if next(saved) == nil and c then
		for row = 0, 2 do
			for k = 0, 2 do
				table.insert(made, standing("GlowBottle", 0.8, 0.32, c + Vector3.new(-s.X * 0.3, -s.Y * 0.3 + row * s.Y * 0.28, -s.Z * 0.3 + k * s.Z * 0.3), Color3.fromRGB(80, 255, 120), {Material = Enum.Material.Neon}))
			end
		end
	end
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(90, 255, 130)
	glow.Range = 22
	glow.Brightness = 4
	glow.Parent = partOf(fridge)
	local stop = animate(function(_, t)
		glow.Brightness = 3 + math.sin(t * 5) * 2
	end)
	cue(fridge, "LightZap", 0.9)
	return function()
		stop()
		glow:Destroy()
		destroyAll(made)
		for part, v in pairs(saved) do
			part.Color = v[1]
			part.Material = v[2]
		end
	end
end

-- "The lights turned red": todas las luces de la tienda se ponen rojo intenso (y mas fuertes)
d.RedLight = function()
	zone("Ceiling")
	local saved = {} -- lista de {objeto, color original}
	local function recolor(obj, color)
		for _, s in ipairs(saved) do
			if s[1] == obj then
				return
			end
		end
		table.insert(saved, {obj, obj.Color})
		obj.Color = color
	end
	local function redden(light)
		recolor(light, Color3.fromRGB(255, 22, 22))
		local holder = light.Parent
		if holder and holder:IsA("BasePart") then
			target(holder)
			if holder.Material == Enum.Material.Neon then
				recolor(holder, Color3.fromRGB(255, 60, 60))
			end
		end
	end
	local lamp = container("Lamp")
	if lamp then
		target(lamp, 6)
		if lamp:IsA("BasePart") then
			recolor(lamp, Color3.fromRGB(255, 60, 60))
		end
		for _, l in ipairs(lamp:GetDescendants()) do
			if l:IsA("Light") then
				redden(l)
			end
		end
	end
	local lights = container("Lights")
	if lights then
		for _, l in ipairs(lights:GetDescendants()) do
			if l:IsA("Light") then
				redden(l)
			end
		end
	end
	if lamp then
		local c = centerOf(lamp)
		if c then
			spot(c, 9)
		end
	end
	cue(lamp, "LightZap", 0.9)
	return function()
		for i = #saved, 1, -1 do
			local obj, color = saved[i][1], saved[i][2]
			if obj.Parent then
				obj.Color = color
			end
		end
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
	spot(Vector3.new(origin.X, 0.5, origin.Z) + front * 2.2, 4)
	cue(p, "BagRustle", 1)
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
	local mark, gui = panel("Taken", Vector3.new(math.max(p.Size.X, 2.4), math.max(p.Size.Y, 1.6), 0.02), p.CFrame * CFrame.new(0, 0, p.Size.Z / 2 - 0.05))
	gui.LightInfluence = 0.1
	frame(gui, UDim2.fromScale(0.04, 0.06), UDim2.fromScale(0.92, 0.88), Color3.fromRGB(240, 235, 215), 0, 0.06)
	local text = scrawl(gui, pick({"TAKEN", "GONE", "MINE"}), Color3.fromRGB(190, 20, 20), -6)
	text.ZIndex = 3
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 220, 160)
	light.Range = 10
	light.Brightness = 2
	light.Parent = mark
	spot(p.Position, 3.5)
	cue(mark, "PaperRustle", 0.9)
	return function()
		mark:Destroy()
		restore()
	end
end

-- "The clock hands are spinning": las agujas giran muy rapido sin parar
d.WallClock = function()
	zone("WallBack")
	local clock = target(container("WallClock"), 4)
	clock:SetAttribute("Frozen", true)
	local minutes = 600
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
	return function()
		stop()
		clock:SetAttribute("Frozen", nil)
	end
end

-- "The radio is whispering": el radio se enciende solo, tiembla fuerte, brilla verde y susurra a todo volumen
d.Radio = function()
	zone("Shelves")
	local radio = target(container("Radio"), 4)
	local undoPivot = savePivot(radio)
	local base = radio:GetPivot()
	local dial = radio:FindFirstChild("Dial")
	local dialColor, dialMaterial
	if dial and dial:IsA("BasePart") then
		dialColor, dialMaterial = dial.Color, dial.Material
		dial.Color = Color3.fromRGB(120, 255, 140)
		dial.Material = Enum.Material.Neon
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(120, 255, 140)
	light.Range = 16
	light.Brightness = 3
	light.Parent = partOf(radio)
	local whisper = Sounds.Loop("Whisper", partOf(radio), {Volume = 0.7})
	if whisper then
		whisper.RollOffMaxDistance = 60
	end
	local stop = animate(function()
		radio:PivotTo(base * CFrame.new((math.random() - 0.5) * 0.14, 0, (math.random() - 0.5) * 0.14))
	end)
	local c = centerOf(radio)
	if c then
		spot(c, 3.5)
	end
	cue(radio, "LightZap", 0.9)
	return function()
		stop()
		if whisper then
			whisper:Destroy()
		end
		light:Destroy()
		undoPivot()
		if dialColor then
			dial.Color, dial.Material = dialColor, dialMaterial
		end
	end
end

-- "The plant was knocked over": la planta tirada en el piso, negra, con un charco enorme de tierra y hojas por todos lados
d.Plant = function()
	zone("Corner")
	local plant = target(container("Plant"), 4)
	local c, s = centerOf(plant)
	local made, undos = {}, {}
	table.insert(undos, savePivot(plant))
	local dark = tint(plant, Color3.fromRGB(30, 22, 16), 0.15)
	table.insert(undos, function()
		dark:Destroy()
	end)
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
	cue(plant, "BagRustle", 1)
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
	local where = pick(floorSpots())
	local stop = animate(function(_, t)
		chair:PivotTo(CFrame.new(where.X, baseY + 2.4 + math.sin(t * 1.6) * 0.35, where.Z)
			* CFrame.Angles(math.sin(t * 0.9) * 0.25, t * 0.8, math.sin(t * 1.3) * 0.25))
	end)
	spot(Vector3.new(where.X, baseY + 2.4, where.Z), 3.5)
	cue(chair, "Whisper", 1)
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
	return function()
		destroyAll(made)
		for i = #undos, 1, -1 do
			undos[i]()
		end
	end
end

-- "A plastic bag is breathing": una bolsa grande y palida se infla y desinfla, con una luz tenue y su respiracion
d.HookBag = function()
	local hook = container("Hook")
	local made = {}
	local top
	local place = math.random(1, 3)
	if place == 1 and hook then
		top = CFrame.new(partOf(hook).Position + Vector3.new(0, -0.15, 0.45))
		zone("Window")
	elseif place == 2 then
		top = CFrame.new(({-4.75, 4.75})[math.random(1, 2)], 10.8, math.random(3, 10))
		table.insert(made, spawnPart("String", Vector3.new(0.04, 1.4, 0.04), top * CFrame.new(0, 0.7, 0), Color3.fromRGB(30, 30, 30)))
		zone("Ceiling")
	else
		local y = counterTop()
		top = CFrame.new(-3.6, y + 3.1, -6.4)
		zone("Counter")
	end
	local bag = spawnPart("BreathingBag", Vector3.new(2.2, 3, 1.4), top * CFrame.new(0, -1.5, 0), Color3.fromRGB(245, 245, 238), {Material = Enum.Material.SmoothPlastic, Transparency = 0.1})
	table.insert(made, bag)
	table.insert(made, spawnPart("BagKnot", Vector3.new(0.5, 0.5, 0.5), top, Color3.fromRGB(235, 235, 228), {Shape = Enum.PartType.Ball}))
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(220, 235, 255)
	light.Range = 14
	light.Brightness = 2
	light.Parent = bag
	local breath = Sounds.Loop("BagBreath", bag, {Volume = 0.7})
	if breath then
		breath.RollOffMaxDistance = 60
	end
	local nextSound = 0
	local stop = animate(function(_, t)
		local k = 1 + math.sin(t * 1.7) * 0.2
		bag.Size = Vector3.new(2.2 * k, 3, 1.4 * k * k)
		bag.CFrame = top * CFrame.new(0, -1.5, 0) * CFrame.Angles(0, 0, math.sin(t * 0.6) * 0.06)
		if t > nextSound then
			nextSound = t + 3 + math.random() * 2
			Sounds.Play("BagRustle", bag, {Volume = 0.6})
		end
	end)
	spot(top.Position - Vector3.new(0, 1.5, 0), 3)
	cue(bag, "BagRustle", 1)
	return function()
		stop()
		if breath then
			breath:Destroy()
		end
		destroyAll(made)
	end
end

-- "The lucky cat is staring": el gato crece al doble, se ladea y le salen ojos rojos grandes que siguen a quien atiende
d.LuckyCat = function()
	zone("Counter")
	local cat = target(container("LuckyCat"), 4)
	local undoPivot = savePivot(cat)
	local scale = 1
	if cat:IsA("Model") then
		pcall(function()
			scale = cat:GetScale()
			cat:ScaleTo(scale * 2.2)
		end)
	end
	cat:PivotTo(cat:GetPivot() * CFrame.Angles(0, 0, math.rad(18)))
	local c, s = centerOf(cat)
	local eyeSize = math.clamp(s.X * 0.16, 0.25, 0.7)
	local eyes = {}
	for _, side in ipairs({-1, 1}) do
		table.insert(eyes, {Part = spawnPart("RedEye", Vector3.new(eyeSize, eyeSize, 0.08), CFrame.new(c), Color3.fromRGB(255, 20, 20), {Material = Enum.Material.Neon}), Side = side})
	end
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 30, 30)
	glow.Range = 16
	glow.Brightness = 3
	glow.Parent = eyes[1].Part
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
	cue(cat, "Whisper", 1)
	return function()
		stop()
		for _, e in ipairs(eyes) do
			e.Part:Destroy()
		end
		if cat:IsA("Model") then
			pcall(function()
				cat:ScaleTo(scale)
			end)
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
	local pivotPos = c + Vector3.new(-0.25, -0.45, 0)
	local cord = spawnPart("HangingCord", Vector3.new(0.05, 1.8, 0.05), CFrame.new(pivotPos), Color3.fromRGB(20, 20, 20))
	table.insert(made, cord)
	local anchor = partOf(phone) or receiver
	local nextRing = 0
	local stop = animate(function(_, t)
		local swing = CFrame.new(pivotPos) * CFrame.Angles(math.sin(t * 2.2) * 0.45, 0, 0)
		cord.CFrame = swing * CFrame.new(0, -0.9, 0)
		receiver.CFrame = swing * CFrame.new(0, -2.2, 0)
		-- Timbra dos veces cada 3 segundos
		if t > nextRing then
			nextRing = t + 3
			for k = 0, 1 do
				task.delay(k * 0.25, function()
					local s = Sounds.Play("CustomerBell", anchor, {PlaybackSpeed = 1.55, Volume = 0.8, Duration = 1.2})
					if s then
						s.RollOffMaxDistance = 70
					end
				end)
			end
		end
	end)
	spot(pivotPos - Vector3.new(0, 1.2, 0), 3)
	cue(phone, "Whisper", 0.8)
	return function()
		stop()
		destroyAll(made)
		if original and receiver.Parent then
			receiver.CFrame = original
		end
	end
end

-- "The price board changed": la pizarra tiembla, brilla en rojo y dice cosas que no son
d.PriceBoard = function()
	zone("WallLeft")
	local board = target(container("PriceBoard"), 4)
	local body, title = label(board), board:FindFirstChild("Title", true)
	local bodyText, bodyColor = body.Text, body.TextColor3
	body.Text = pick({"Donuts  $0.00\nEggs  $666\nMilk  $99.99", "Donuts  $1.50\nEggs  $3.00\nMilk  $99.99"})
	body.TextColor3 = Color3.fromRGB(255, 50, 45)
	local titleText, titleColor
	if title then
		titleText, titleColor = title.Text, title.TextColor3
		title.Text = pick({"DON'T STAY", "GO HOME", "HE'S HUNGRY"})
		title.TextColor3 = Color3.fromRGB(255, 50, 45)
	end
	local glow = tint(board, RED, 0.6)
	glow.OutlineTransparency = 0
	glow.OutlineColor = RED
	local undoPivot = savePivot(board)
	local base = board:GetPivot()
	local stop = animate(function()
		board:PivotTo(base * CFrame.new((math.random() - 0.5) * 0.08, (math.random() - 0.5) * 0.08, 0))
	end)
	local c = centerOf(board)
	if c then
		spot(c, 3.5)
	end
	cue(board, "MetalScreech", 0.45)
	return function()
		stop()
		undoPivot()
		glow:Destroy()
		body.Text, body.TextColor3 = bodyText, bodyColor
		if title then
			title.Text, title.TextColor3 = titleText, titleColor
		end
	end
end

-- "The gumball machine is full of eyes": los chicles son ojos grandes que miran hacia la tienda, con una luz pálida
d.GumMachine = function()
	zone("Corner")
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
				b.Material = Enum.Material.Neon
				eyeball(b.Position, b.Size.X)
			end
		end
	end
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		local pos = glass + Vector3.new(math.cos(a) * radius, (i % 3) * 0.2 - 0.1, math.sin(a) * radius)
		table.insert(made, ball("ExtraEye", 0.5, pos, Color3.fromRGB(245, 242, 232), {Material = Enum.Material.Neon}))
		eyeball(pos, 0.5)
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(235, 240, 255)
	light.Range = 14
	light.Brightness = 3
	light.Parent = partOf(gum)
	spot(glass, 3)
	cue(gum, "Whisper", 1)
	return function()
		light:Destroy()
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
		local door = doorPos or Vector3.new(-25.5, 0, 11.75)
		path = {Vector3.new(-6, 0, -4), Vector3.new(-13.75, 0, -2), Vector3.new(-13.75, 0, door.Z), Vector3.new(door.X, 0, door.Z), Vector3.new(door.X - 4, 0, door.Z)}
	else
		local door = doorPos or Vector3.new(25.5, 0, 14.75)
		path = {Vector3.new(6, 0, -4), Vector3.new(11, 0, -1), Vector3.new(13.5, 0, 2), Vector3.new(13.5, 0, door.Z), Vector3.new(door.X, 0, door.Z), Vector3.new(door.X + 4, 0, door.Z)}
	end
	local prints = {}
	local stepCount = 0
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local dir = (b - a).Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local n = math.floor((b - a).Magnitude / 1.6)
		for k = 0, n - 1 do
			stepCount = stepCount + 1
			local pos = a + dir * (k * 1.6) + side * (if stepCount % 2 == 0 then 0.4 else -0.4)
			table.insert(prints, spawnPart("Footprint", Vector3.new(0.85, 0.04, 1.7), CFrame.lookAt(pos + Vector3.new(0, 0.04, 0), pos + dir + Vector3.new(0, 0.04, 0)),
				Color3.fromRGB(160, 118, 76), {Material = Enum.Material.Mud}))
		end
		spot((a + b) / 2, 3)
	end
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
	cue(prints[1], "Whisper", 0.8)
	return function()
		alive = false
		destroyAll(prints)
	end
end

-- "Something is dripping from the ceiling": mancha grande en el techo, gotas, un charco oscuro y un haz de luz que lo marca
d.Puddle = function()
	zone("Ceiling")
	local where = pick(floorSpots())
	local water = Color3.fromRGB(20, 22, 26)
	local puddle = spawnPart("Puddle", Vector3.new(0.05, 6, 6), CFrame.new(where.X, 0.03, where.Z) * CFrame.Angles(0, 0, math.rad(90)), water,
		{Shape = Enum.PartType.Cylinder, Material = Enum.Material.Glass, Transparency = 0.1, Reflectance = 0.2})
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
	local beam = Instance.new("SpotLight")
	beam.Face = Enum.NormalId.Bottom
	beam.Color = Color3.fromRGB(190, 255, 215)
	beam.Range = 20
	beam.Angle = 55
	beam.Brightness = 4
	beam.Parent = stain
	spot(Vector3.new(where.X, 1, where.Z), 4)
	cue(puddle, "VentRattle", 0.6)
	return function()
		destroyAll({puddle, stain})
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
	cold.Range = 18
	cold.Brightness = 3
	cold.Parent = frost
	table.insert(made, cold)
	local nextKnock = 2
	local stop = animate(function(_, t)
		if t > nextKnock then
			nextKnock = t + 4
			local k = Sounds.Play("Knock", frost, {Volume = 0.6})
			if k then
				k.RollOffMaxDistance = 60
			end
		end
	end)
	spot(c, math.max(s.Y, s.Z) * 0.5)
	cue(fridge, "Knock", 0.8)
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
	for i = 1, 22 do
		local onFloor = i > 10
		local pos = if onFloor then Vector3.new(c.X + math.random(-40, 40) / 10, 0.02, c.Z + math.random(12, 50) / 10) else Vector3.new(c.X + math.random(-30, 30) / 10, top + 0.02, c.Z + math.random(-8, 8) / 10)
		local pg = spawnPart("TornPage", Vector3.new(1.2, 0.03, 1.5), CFrame.new(pos) * CFrame.Angles(math.rad(math.random(-8, 8)), math.random() * math.pi * 2, 0), Color3.fromRGB(245, 240, 220), {Material = Enum.Material.Fabric})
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
	local where = pick(floorSpots())
	local at = Vector3.new(where.X, original.Position.Y, where.Z)
	local stop = animate(function(_, t)
		broom:PivotTo(CFrame.new(at + Vector3.new(0, 0.3 + math.sin(t * 2) * 0.25, 0)) * CFrame.Angles(0, t * 1.8, math.sin(t * 3.1) * 0.05))
	end)
	spot(at, 3)
	cue(broom, "Whisper", 1)
	return function()
		stop()
		undo()
	end
end

-- "Candles are lit on the floor": un circulo grande de velas prendidas en medio de la tienda
d.Candle = function()
	zone("Floor")
	local made, flames = {}, {}
	local center = pick(floorSpots())
	local spots = {}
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
		table.insert(made, standing("FloorCandle", 0.9, 0.34, pos + Vector3.new(0, 0.45, 0), Color3.fromRGB(235, 228, 208)))
		table.insert(spots, pos + Vector3.new(0, 1.05, 0))
	end
	for _, pos in ipairs(spots) do
		local flame = spawnPart("Flame", Vector3.new(0.22, 0.45, 0.22), CFrame.new(pos), Color3.fromRGB(255, 170, 60), {Material = Enum.Material.Neon})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 150, 70)
		light.Range = 12
		light.Brightness = 2.2
		light.Parent = flame
		table.insert(made, flame)
		table.insert(flames, light)
	end
	local stop = animate(function()
		for _, l in ipairs(flames) do
			l.Brightness = 1.6 + math.random() * 1.2
		end
	end)
	spot(center + Vector3.new(0, 0.5, 0), 4)
	cue(made[1], "Whisper", 1)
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
	return function()
		for part, cf in pairs(saved) do
			part.CFrame = cf
		end
	end
end

-- "Red writing on the wall": letras rojas grandes y brillantes en la pared (sobre la ventanilla, el fondo o la pared izquierda)
d.Poster = function()
	local text = pick({"HE'S INSIDE", "DON'T TRUST THEM", "BEHIND YOU", "HE SEES YOU"})
	local places = {
		{Vector3.new(0, 9.9, -7.47), INSIDE, Vector3.new(11, 2.6, 0.02), "Window"},
		{Vector3.new(-4.75, 9.4, 26.43), Vector3.new(0, 0, -1), Vector3.new(13, 2.8, 0.02), "WallBack"},
		{Vector3.new(-24.93, 10.2, 1.0), Vector3.new(1, 0, 0), Vector3.new(8, 2.4, 0.02), "WallLeft"},
	}
	local where = pick(places)
	zone(where[4])
	local p, gui = panel("Writing", where[3], facing(where[1], where[2]))
	gui.LightInfluence = 0
	gui.Brightness = 2
	scrawl(gui, text, RED, math.random(-4, 4))
	for i = 0, 7 do
		frame(gui, UDim2.fromScale(0.08 + i * 0.11, 0.1 + (i % 3) * 0.1), UDim2.fromScale(0.008, 0.6 + (i % 2) * 0.2), RED, 0.3, nil, 8 + i * 3)
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 60, 50)
	light.Range = 16
	light.Brightness = 2.5
	light.Parent = p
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
	cue(p, "Whisper", 0.9)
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
			table.insert(parts, {Part = ball("Eye", 0.11 * K, headCenter, RED, {Material = Enum.Material.Neon}, doll), Offset = CFrame.new(x * K, 0.02 * K, -0.21 * K)})
		end
		table.insert(parts, {Part = spawnPart("Mouth", Vector3.new(0.12, 0.03, 0.02) * K, CFrame.new(headCenter), Color3.fromRGB(60, 40, 40), nil, doll), Offset = CFrame.new(0, -0.11 * K, -0.22 * K)})
		doll.Parent = store
		target(doll)
		table.insert(made, doll)
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 80, 70)
	light.Range = 12
	light.Brightness = 2
	light.Parent = head
	table.insert(made, light)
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
	cue(head, "Whisper", 1)
	return function()
		stop()
		destroyAll(made)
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

-- Reporte por clic: devuelve el id de la anomalia reportada, o nil si ahi no habia nada raro
function AnomalyService.ReportAt(hitInstance, hitPosition)
	local hit = if typeof(hitInstance) == "Instance" then hitInstance else nil
	local pos = if typeof(hitPosition) == "Vector3" and hitPosition == hitPosition then hitPosition else nil
	if hit and not pos and hit:IsA("BasePart") then
		pos = hit.Position
	end
	if not hit and not pos then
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

-- Activa una anomalia al azar: evita las dos ultimas y las zonas que ya tienen una activa. Devuelve su id o nil.
-- onlyEasy: solo las marcadas Easy en Config.Anomalies (las noches de aprendizaje)
function AnomalyService.TriggerRandom(onlyEasy)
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
			if not active[id] and d[id] and (not onlyEasy or a.Easy) and (not strict or (not table.find(recent, id) and not busy[areas[id] or ""])) then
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
--   Flash       : al aparecer, el objeto se marca unos segundos a traves de las paredes
--   ShimmerAfter: segundos sin reportar para que empiece a brillar suave (nil = nunca)
--   ReportSlack : studs extra de tolerancia al hacer clic
function AnomalyService.Configure(opts)
	opts = opts or {}
	settings.Flash = opts.Flash == true
	settings.ShimmerAfter = tonumber(opts.ShimmerAfter)
	settings.ReportSlack = tonumber(opts.ReportSlack) or 0.8
end

---------------------------------------------------------------------
-- Ayudas visuales de cada anomalia: pulso rojo al aparecer, marca a traves de las paredes (noches de aprendizaje)
-- y brillo suave si lleva mucho sin reportar
---------------------------------------------------------------------
-- El objeto mas conveniente para resaltar: el primero con algo visible y de tamano razonable
local function highlightTarget(entry)
	local fallback = nil
	for _, t in ipairs(entry.Targets) do
		local inst = t.Inst
		if inst and inst.Parent then
			fallback = fallback or inst
			local cf, size = boxOf(inst)
			local part = partOf(inst)
			if cf and part and size.Magnitude < 30 and part.Transparency < 0.9 then
				return inst
			end
		end
	end
	return fallback
end

-- Devuelve una funcion que apaga todo
local function startAssist(entry)
	local inst = highlightTarget(entry)
	local part = inst and partOf(inst)
	if not part then
		return function() end
	end
	local shimmerAfter = settings.ShimmerAfter
	local light = Instance.new("PointLight")
	light.Name = "AnomalyBeacon"
	light.Color = Color3.fromRGB(255, 90, 60)
	light.Range = 16
	light.Brightness = 0
	light.Parent = part
	local flash = nil
	if settings.Flash then
		flash = Instance.new("Highlight")
		flash.Name = "AnomalyFlash"
		flash.Adornee = inst
		flash.FillColor = Color3.fromRGB(255, 230, 120)
		flash.OutlineColor = Color3.fromRGB(255, 255, 255)
		flash.FillTransparency = 0.35
		flash.OutlineTransparency = 0
		flash.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		flash.Parent = inst
		TweenService:Create(flash, TweenInfo.new(4.5, Enum.EasingStyle.Quad), {FillTransparency = 1, OutlineTransparency = 1}):Play()
		task.delay(4.7, function()
			if flash then
				flash:Destroy()
			end
		end)
	end
	local shimmer = nil
	local stop = animate(function(_, t)
		if t < 9 then
			-- Los primeros segundos late fuerte, en todas las noches
			light.Brightness = 1.5 + 3 * (0.5 + 0.5 * math.sin(t * 5))
		elseif shimmerAfter and t >= shimmerAfter then
			-- Despues de un rato sin reportar brilla suave para que se vea de lejos
			if not shimmer then
				shimmer = Instance.new("Highlight")
				shimmer.Name = "AnomalyShimmer"
				shimmer.Adornee = inst
				shimmer.FillColor = Color3.fromRGB(255, 240, 190)
				shimmer.OutlineColor = Color3.fromRGB(255, 255, 255)
				shimmer.DepthMode = Enum.HighlightDepthMode.Occluded
				shimmer.Parent = inst
				light.Color = Color3.fromRGB(255, 240, 200)
			end
			local k = 0.5 + 0.5 * math.sin(t * 2.2)
			shimmer.FillTransparency = 0.9 - 0.25 * k
			shimmer.OutlineTransparency = 0.55 - 0.4 * k
			light.Brightness = 0.4 + 1.4 * k
		else
			light.Brightness = 0
		end
	end)
	return function()
		stop()
		light:Destroy()
		if flash then
			flash:Destroy()
		end
		if shimmer then
			shimmer:Destroy()
		end
	end
end

-- Apaga una anomalia (la deshace y quita sus ayudas)
local function dispose(entry)
	if entry.Assist then
		pcall(entry.Assist)
	end
	pcall(entry.Undo)
end

function AnomalyService.Trigger(id)
	if active[id] or not d[id] then
		return nil
	end
	building = {Targets = {}, Spots = {}, Spawned = {}}
	local ok, undo = pcall(d[id])
	local reg = building
	building = nil
	if ok and type(undo) == "function" then
		local entry = {Undo = undo, Targets = reg.Targets, Spots = reg.Spots, Area = reg.Area}
		active[id] = entry
		local okAssist, assist = pcall(startAssist, entry)
		if okAssist then
			entry.Assist = assist
		end
		table.insert(recent, 1, id)
		while #recent > 2 do
			table.remove(recent)
		end
		return id
	end
	-- Si fallo a medias (por ejemplo falta un prop), lo que alcanzo a crear se borra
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
