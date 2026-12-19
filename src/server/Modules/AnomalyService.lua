-- AnomalyService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > AnomalyService
-- Activa y quita las anomalias de la tienda, y revisa los reportes.
-- Cada definicion cambia algo grande y tetrico, avisa con un sonido bajito y un destello rojo,
-- y devuelve una funcion que deja todo exactamente como estaba.
-- Los Id son los de Config.Anomalies (los botones de reporte los usan); algunos ya no coinciden con lo
-- que hacen (por ejemplo "Calendar" son huellas de manos en el vidrio): el nombre visible esta en Config.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local StoreService = require(script.Parent:WaitForChild("StoreService"))

local AnomalyService = {}

local store = workspace:WaitForChild("Store")
local active = {} -- [id] = funcion para deshacerla

local BLOOD = Color3.fromRGB(112, 10, 12)
local BLOOD_DARK = Color3.fromRGB(64, 4, 6)
local PALE = Color3.fromRGB(214, 212, 204)

local function font(name, fallback)
	local ok, f = pcall(function()
		return Enum.Font[name]
	end)
	return if ok and f then f else fallback
end
local SCRAWL_FONT = font("Creepster", Enum.Font.Fantasy)

---------------------------------------------------------------------
-- Ayudantes
---------------------------------------------------------------------
local function label(p)
	return p:FindFirstChild("Label", true)
end

local function pivotChange(m, cf)
	local original = m:GetPivot()
	m:PivotTo(cf(original))
	return function()
		m:PivotTo(original)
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
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent or store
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

-- Panel invisible con un SurfaceGui en su cara Front; cf debe mirar hacia quien lo ve (-Z hacia el jugador)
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

-- Huella de mano (palma y cinco dedos) con un chorrito que escurre
local function handprint(gui, x, y, s, rot, color)
	local hand = frame(gui, UDim2.fromScale(x, y), UDim2.fromScale(s, s * 1.3), Color3.new(0, 0, 0), 1, nil, rot)
	hand.AnchorPoint = Vector2.new(0.5, 0.5)
	frame(hand, UDim2.fromScale(0.18, 0.42), UDim2.fromScale(0.64, 0.5), color, 0.08, 0.45)
	for i, f in ipairs({{0.1, 0.22, 0.32}, {0.28, 0.06, 0.4}, {0.46, 0.02, 0.42}, {0.63, 0.08, 0.38}, {0.8, 0.36, 0.26}}) do
		local finger = frame(hand, UDim2.fromScale(f[1], f[2]), UDim2.fromScale(0.13, f[3]), color, 0.08, 1, if i == 5 then 35 else 0)
		finger.ZIndex = 2
	end
	frame(hand, UDim2.fromScale(0.42, 0.86), UDim2.fromScale(0.05, 0.6), color, 0.15, 1)
end

-- Aviso al aparecer: sonido bajito en el objeto y un destello rojo de un segundo
local function cue(target, soundName)
	if not (target and target:IsA("BasePart")) then
		return
	end
	Sounds.Play(soundName or "Whisper", target, {Volume = 0.28})
	local glint = Instance.new("PointLight")
	glint.Name = "AnomalyGlint"
	glint.Color = Color3.fromRGB(255, 30, 30)
	glint.Range = 9
	glint.Brightness = 3
	glint.Parent = target
	TweenService:Create(glint, TweenInfo.new(1), {Brightness = 0}):Play()
	task.delay(1.1, function()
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

local function randomProduct()
	local products = store.Products:GetChildren()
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

local INSIDE = Vector3.new(0, 0, 1) -- la pared del frente por dentro mira hacia quien atiende

---------------------------------------------------------------------
-- Las 25 anomalias
---------------------------------------------------------------------
local d = {}

-- "Handprints on the window": manos ensangrentadas por dentro del vidrio de la ventanilla
d.Calendar = function()
	local pos = Vector3.new(0, 4.65, -7.84)
	local p, gui = panel("Handprints", Vector3.new(10, 6.3, 0.02), CFrame.lookAt(pos, pos + INSIDE))
	for _, h in ipairs({{0.18, 0.35, 0.11, -12}, {0.3, 0.62, 0.1, 8}, {0.47, 0.28, 0.12, -4}, {0.62, 0.55, 0.1, 15}, {0.78, 0.33, 0.11, -18}, {0.86, 0.7, 0.09, 6}}) do
		handprint(gui, h[1], h[2], h[3], h[4], BLOOD)
	end
	frame(gui, UDim2.fromScale(0.3, 0.75), UDim2.fromScale(0.42, 0.04), BLOOD_DARK, 0.25, 1, -6)
	cue(p, "Whisper")
	return function()
		p:Destroy()
	end
end

-- "Ms. Alice's photo changed": en la foto ahora hay una cara palida con ojos negros y una sonrisa enorme
d.Photo = function()
	local photo = store.Photo
	local sg = Instance.new("SurfaceGui")
	sg.Name = "WrongFace"
	sg.Face = Enum.NormalId.Right
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 80
	sg.ZOffset = 2
	sg.LightInfluence = 0.4
	sg.Parent = photo
	frame(sg, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(20, 18, 18))
	local head = frame(sg, UDim2.fromScale(0.18, 0.08), UDim2.fromScale(0.64, 0.82), PALE, 0, 0.5)
	for _, x in ipairs({0.16, 0.56}) do
		frame(head, UDim2.fromScale(x, 0.25), UDim2.fromScale(0.28, 0.24), Color3.fromRGB(5, 5, 5), 0, 1)
	end
	local mouth = frame(head, UDim2.fromScale(0.08, 0.6), UDim2.fromScale(0.84, 0.2), Color3.fromRGB(40, 6, 8), 0, 0.5)
	for i = 0, 6 do
		frame(mouth, UDim2.fromScale(0.08 + i * 0.12, 0.05), UDim2.fromScale(0.08, 0.35), Color3.fromRGB(230, 225, 205))
	end
	frame(head, UDim2.fromScale(0.3, 0.5), UDim2.fromScale(0.04, 0.45), BLOOD, 0.2, 1)
	cue(photo, "Whisper")
	return function()
		sg:Destroy()
	end
end

-- "The fridge sodas are glowing": todas las botellas del refri brillan verde
d.ExtraSoda = function()
	local saved = {}
	for _, soda in ipairs(store:GetChildren()) do
		if soda.Name == "FridgeSoda" and soda:IsA("BasePart") then
			saved[soda] = {soda.Color, soda.Material}
			soda.Color = Color3.fromRGB(80, 255, 120)
			soda.Material = Enum.Material.Neon
		end
	end
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(90, 255, 130)
	glow.Range = 14
	glow.Brightness = 1.6
	glow.Parent = store.Fridge
	cue(store.Fridge, "LightZap")
	return function()
		glow:Destroy()
		for soda, v in pairs(saved) do
			soda.Color = v[1]
			soda.Material = v[2]
		end
	end
end

-- "The lights turned red": todas las luces de la tienda se ponen rojo intenso
d.RedLight = function()
	local saved = {}
	local function redden(light)
		saved[light] = light.Color
		light.Color = Color3.fromRGB(255, 22, 22)
		local holder = light.Parent
		if holder and holder:IsA("BasePart") and holder.Material == Enum.Material.Neon and saved[holder] == nil then
			saved[holder] = holder.Color
			holder.Color = Color3.fromRGB(255, 60, 60)
		end
	end
	for _, l in ipairs(store.Lamp:GetChildren()) do
		if l:IsA("Light") then
			redden(l)
		end
	end
	if saved[store.Lamp] == nil then
		saved[store.Lamp] = store.Lamp.Color
		store.Lamp.Color = Color3.fromRGB(255, 60, 60)
	end
	local lights = store:FindFirstChild("Lights")
	if lights then
		for _, l in ipairs(lights:GetDescendants()) do
			if l:IsA("Light") then
				redden(l)
			end
		end
	end
	cue(store.Lamp, "LightZap")
	return function()
		for obj, color in pairs(saved) do
			obj.Color = color
		end
	end
end

-- "Products are on the floor": un producto entero tirado por el piso frente a su repisa
d.MovedProduct = function()
	local p = randomProduct()
	local saved = {}
	for _, part in ipairs(productParts(p)) do
		saved[part] = part.CFrame
	end
	local origin = p.Position
	local front, right = p.CFrame.LookVector, p.CFrame.RightVector
	local rng = Random.new()
	local visual = p:FindFirstChild("Visual")
	if visual then
		for _, unit in ipairs(visual:GetChildren()) do
			if unit:IsA("Model") then
				local box, size = unit:GetBoundingBox()
				local spot = Vector3.new(origin.X, 0, origin.Z) + front * rng:NextNumber(1.2, 3.2) + right * rng:NextNumber(-2.2, 2.2)
				local tipped = rng:NextNumber() < 0.6
				local height = if tipped then size.Z else size.Y
				local target = CFrame.new(spot + Vector3.new(0, height / 2 + 0.02, 0))
					* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0) * CFrame.Angles(if tipped then math.rad(90) else 0, 0, 0)
				for _, part in ipairs(unit:GetDescendants()) do
					if part:IsA("BasePart") then
						part.CFrame = target * box:ToObjectSpace(part.CFrame)
					end
				end
			end
		end
	end
	-- El aviso de "Grab" queda junto a lo que se cayo
	p.CFrame = CFrame.new(Vector3.new(origin.X, p.Size.Y / 2, origin.Z) + front * 2.2) * p.CFrame.Rotation
	cue(p, "BagRustle")
	return function()
		for part, cf in pairs(saved) do
			if part.Parent then
				part.CFrame = cf
			end
		end
	end
end

-- "A product is missing": la repisa vacia y "TAKEN" escrito en rojo donde estaba
d.MissingProduct = function()
	local p = randomProduct()
	local prompt = p:FindFirstChildOfClass("ProximityPrompt")
	local saved, guis = {}, {}
	for _, part in ipairs(productParts(p)) do
		saved[part] = part.Transparency
		part.Transparency = 1
	end
	for _, dsc in ipairs(p:GetDescendants()) do
		if dsc:IsA("SurfaceGui") or dsc:IsA("BillboardGui") then
			guis[dsc] = dsc.Enabled
			dsc.Enabled = false
		elseif dsc:IsA("Decal") or dsc:IsA("Texture") then
			saved[dsc] = dsc.Transparency
			dsc.Transparency = 1
		end
	end
	if prompt then
		prompt.Enabled = false
	end
	local scrawl, gui = panel("Taken", Vector3.new(p.Size.X, math.max(p.Size.Y, 1), 0.02), p.CFrame * CFrame.new(0, 0, p.Size.Z / 2 - 0.05))
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Text = "TAKEN"
	text.TextColor3 = BLOOD
	text.Font = SCRAWL_FONT
	text.TextScaled = true
	text.Rotation = -6
	text.Parent = gui
	cue(scrawl, "Whisper")
	return function()
		scrawl:Destroy()
		for obj, t in pairs(saved) do
			obj.Transparency = t
		end
		for g, enabled in pairs(guis) do
			g.Enabled = enabled
		end
		if prompt then
			prompt.Enabled = true
		end
	end
end

-- "The clock hands are spinning": las agujas giran al reves sin parar
d.WallClock = function()
	local clock = store.WallClock
	clock:SetAttribute("Frozen", true)
	local minutes = 600
	local stop = animate(function(dt)
		minutes = (minutes - dt * 150) % 720
		StoreService.SetWallClock(string.format("%d:%02d", math.floor(minutes / 60), math.floor(minutes % 60)), true)
	end)
	cue(clock.PrimaryPart or clock:FindFirstChildWhichIsA("BasePart"), "LightZap")
	return function()
		stop()
		clock:SetAttribute("Frozen", nil)
	end
end

-- "The radio is whispering": el radio se enciende solo, tiembla y susurra
d.Radio = function()
	local dial, body = store.Radio.Dial, store.Radio.Body
	local dialColor, dialMaterial = dial.Color, dial.Material
	local bodyCF, dialCF = body.CFrame, dial.CFrame
	dial.Color = Color3.fromRGB(120, 255, 140)
	dial.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(120, 255, 140)
	light.Range = 8
	light.Parent = dial
	local whisper = Sounds.Loop("Whisper", dial, {Volume = 0.3})
	local stop = animate(function()
		local jitter = CFrame.new((math.random() - 0.5) * 0.06, 0, (math.random() - 0.5) * 0.06)
		body.CFrame = bodyCF * jitter
		dial.CFrame = dialCF * jitter
	end)
	cue(dial, "LightZap")
	return function()
		stop()
		if whisper then
			whisper:Destroy()
		end
		light:Destroy()
		body.CFrame, dial.CFrame = bodyCF, dialCF
		dial.Color, dial.Material = dialColor, dialMaterial
	end
end

-- "The plant died": hojas negras y caidas, y hojas secas por el piso
d.Plant = function()
	local leaves = store.Plant.Leaves
	local color, size, cf = leaves.Color, leaves.Size, leaves.CFrame
	leaves.Color = Color3.fromRGB(32, 26, 22)
	leaves.Size = Vector3.new(1.5, 1.1, 1.5)
	leaves.CFrame = cf * CFrame.new(0, -0.5, 0) * CFrame.Angles(0, 0, math.rad(18))
	local dead = {}
	local pot = store.Plant.Pot.Position
	for i = 1, 7 do
		local a = i / 7 * math.pi * 2
		table.insert(dead, spawnPart("DeadLeaf", Vector3.new(0.5, 0.03, 0.3), CFrame.new(pot.X + math.cos(a) * 1.4, 0.03, pot.Z + math.sin(a) * 1.4) * CFrame.Angles(0, a * 1.7, 0),
			Color3.fromRGB(70, 50, 30)))
	end
	cue(leaves, "Whisper")
	return function()
		destroyAll(dead)
		leaves.Color, leaves.Size, leaves.CFrame = color, size, cf
	end
end

-- "A chair is facing the window": la silla aparece en medio de la tienda, mirando hacia la ventanilla
d.Chair = function()
	local undo = pivotChange(store.Chair, function(cf)
		return CFrame.new(0, cf.Position.Y, 1.2) * cf.Rotation
	end)
	cue(store.Chair.PrimaryPart, "Whisper")
	return undo
end

-- "The cash drawer is open": cajon abierto, billetes regados y dedos de sangre en la caja
d.Register = function()
	local drawer, body = store.Register.Drawer, store.Register.Body
	local original = drawer.CFrame
	drawer.CFrame = original * CFrame.new(0, 0, 0.75)
	local made = {}
	local top = body.Position.Y - body.Size.Y / 2 + 0.01
	for i = 1, 6 do
		local onFloor = i > 4
		local pos = if onFloor then Vector3.new(body.Position.X + (i - 5) * 0.9, 0.02, body.Position.Z + 1.6) else Vector3.new(body.Position.X + (i - 2.5) * 0.45, top, body.Position.Z + 0.9)
		table.insert(made, spawnPart("Bill", Vector3.new(0.6, 0.02, 0.3), CFrame.new(pos) * CFrame.Angles(0, i * 1.3, 0), Color3.fromRGB(110, 150, 100)))
	end
	local front = body.Position + Vector3.new(0, 0, body.Size.Z / 2 + 0.01)
	local smear, gui = panel("Fingerprints", Vector3.new(1.3, 0.85, 0.02), CFrame.lookAt(front, front + INSIDE))
	for i = 0, 3 do
		frame(gui, UDim2.fromScale(0.2 + i * 0.16, 0.25 + (i % 2) * 0.08), UDim2.fromScale(0.08, 0.5), BLOOD, 0.15, 1, -8)
	end
	table.insert(made, smear)
	cue(drawer, "Whisper")
	return function()
		destroyAll(made)
		drawer.CFrame = original
	end
end

-- "A plastic bag is breathing": una bolsa colgada del gancho se infla y desinfla
d.HookBag = function()
	local hook = store.Hook
	local top = hook.CFrame * CFrame.new(0, -0.15, 0.45)
	local bag = spawnPart("BreathingBag", Vector3.new(1.4, 1.9, 0.9), top * CFrame.new(0, -0.95, 0), Color3.fromRGB(240, 240, 232), {Material = Enum.Material.SmoothPlastic, Transparency = 0.12})
	local knot = spawnPart("BagKnot", Vector3.new(0.35, 0.35, 0.35), top, Color3.fromRGB(230, 230, 222), {Shape = Enum.PartType.Ball})
	local nextSound = 0
	local stop = animate(function(_, t)
		local k = 1 + math.sin(t * 1.7) * 0.14
		bag.Size = Vector3.new(1.4 * k, 1.9, 0.9 * k * k)
		bag.CFrame = top * CFrame.new(0, -0.95, 0) * CFrame.Angles(0, 0, math.sin(t * 0.6) * 0.05)
		if t > nextSound then
			nextSound = t + 3 + math.random() * 2
			Sounds.Play(if math.random() < 0.5 then "BagRustle" else "BagBreath", bag, {Volume = 0.3})
		end
	end)
	cue(bag, "BagRustle")
	return function()
		stop()
		destroyAll({bag, knot})
	end
end

-- "The lucky cat is staring": el gato crece, ladea la cabeza y le brillan los ojos rojos
d.LuckyCat = function()
	local cat = store.LuckyCat
	local pivot = cat:GetPivot()
	local scale = 1
	pcall(function()
		scale = cat:GetScale()
		cat:ScaleTo(scale * 1.5)
	end)
	cat:PivotTo(cat:GetPivot() * CFrame.Angles(0, 0, math.rad(18)))
	local eyes = {}
	local face = cat:FindFirstChild("Face")
	if face then
		for _, x in ipairs({-0.12, 0.12}) do
			table.insert(eyes, spawnPart("RedEye", Vector3.new(0.1, 0.1, 0.05), face.CFrame * CFrame.new(x, 0.12, 0.04), Color3.fromRGB(255, 20, 20), {Material = Enum.Material.Neon}))
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 30, 30)
		glow.Range = 5
		glow.Brightness = 1.5
		glow.Parent = eyes[1]
	end
	cue(cat.PrimaryPart, "Whisper")
	return function()
		destroyAll(eyes)
		pcall(function()
			cat:ScaleTo(scale)
		end)
		cat:PivotTo(pivot)
	end
end

-- "The phone is off the hook": el auricular cuelga del cable, se mece y se oyen susurros
d.Phone = function()
	local r, base = store.Phone.Receiver, store.Phone.Base
	local original = r.CFrame
	local pivotPos = base.Position + Vector3.new(-0.25, -0.45, 0)
	local cord = spawnPart("HangingCord", Vector3.new(0.05, 1.8, 0.05), CFrame.new(pivotPos), Color3.fromRGB(20, 20, 20))
	local whisper = Sounds.Loop("Whisper", r, {Volume = 0.22})
	local stop = animate(function(_, t)
		local swing = CFrame.new(pivotPos) * CFrame.Angles(math.sin(t * 2.2) * 0.45, 0, 0)
		cord.CFrame = swing * CFrame.new(0, -0.9, 0)
		r.CFrame = swing * CFrame.new(0, -2.2, 0)
	end)
	cue(r, "Whisper")
	return function()
		stop()
		if whisper then
			whisper:Destroy()
		end
		cord:Destroy()
		r.CFrame = original
	end
end

-- "A price changed": la pizarra en tiza roja, la leche a $99.99 y "DON'T STAY" de titulo
d.PriceBoard = function()
	local board = store.PriceBoard
	local body, title = label(board), board:FindFirstChild("Title", true)
	local bodyText, bodyColor = body.Text, body.TextColor3
	body.Text = "Donuts  $1.50\nEggs  $3.00\nMilk  $99.99"
	body.TextColor3 = Color3.fromRGB(215, 40, 35)
	local titleText, titleColor
	if title then
		titleText, titleColor = title.Text, title.TextColor3
		title.Text = "DON'T STAY"
		title.TextColor3 = Color3.fromRGB(215, 40, 35)
	end
	cue(board, "Whisper")
	return function()
		body.Text, body.TextColor3 = bodyText, bodyColor
		if title then
			title.Text, title.TextColor3 = titleText, titleColor
		end
	end
end

-- "The gumball machine is full of eyes": todos los chicles son ojos que miran hacia la tienda
d.GumMachine = function()
	local gum = store.GumMachine
	local glass = gum.Glass.Position
	local look = Vector3.new(0, 3.5, 2)
	local saved, made = {}, {}
	local function eyeball(pos, size)
		local dir = (look - pos).Unit
		table.insert(made, ball("Iris", size * 0.45, pos + dir * size * 0.36, Color3.fromRGB(70, 110, 60)))
		table.insert(made, ball("Pupil", size * 0.22, pos + dir * size * 0.47, Color3.fromRGB(5, 5, 5)))
	end
	for _, b in ipairs(gum.Balls:GetChildren()) do
		saved[b] = b.Color
		b.Color = Color3.fromRGB(240, 236, 226)
		eyeball(b.Position, b.Size.X)
	end
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		local pos = glass + Vector3.new(math.cos(a) * 0.35, 0.25 + (i % 2) * 0.2, math.sin(a) * 0.35)
		table.insert(made, ball("ExtraEye", 0.42, pos, Color3.fromRGB(240, 236, 226)))
		eyeball(pos, 0.42)
	end
	cue(gum.Glass, "Whisper")
	return function()
		destroyAll(made)
		for b, color in pairs(saved) do
			b.Color = color
		end
	end
end

-- "Footprints lead to the storeroom": un rastro de pisadas oscuras de la ventanilla a la bodega
d.Footprints = function()
	local path = {Vector3.new(-6.5, 0, -6), Vector3.new(-8, 0, -2), Vector3.new(-9.2, 0, 2), Vector3.new(-10.8, 0, 5.6), Vector3.new(-13.2, 0, 7.2), Vector3.new(-16.5, 0, 7.6)}
	local prints = {}
	local step = 0
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local dir = (b - a).Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local n = math.floor((b - a).Magnitude / 1.1)
		for k = 0, n - 1 do
			step = step + 1
			local pos = a + dir * (k * 1.1) + side * (if step % 2 == 0 then 0.25 else -0.25)
			table.insert(prints, spawnPart("Footprint", Vector3.new(0.45, 0.03, 0.95), CFrame.lookAt(pos + Vector3.new(0, 0.03, 0), pos + dir + Vector3.new(0, 0.03, 0)),
				Color3.fromRGB(78, 12, 14), {Transparency = 0.1}))
		end
	end
	cue(prints[1], "Whisper")
	return function()
		destroyAll(prints)
	end
end

-- "Something is dripping from the ceiling": un charco rojo oscuro y gotas que caen del techo
d.Puddle = function()
	local puddle = spawnPart("Puddle", Vector3.new(0.05, 4.5, 4.5), CFrame.new(3, 0.03, 1) * CFrame.Angles(0, 0, math.rad(90)), BLOOD_DARK,
		{Shape = Enum.PartType.Cylinder, Material = Enum.Material.Glass, Transparency = 0.12, Reflectance = 0.15})
	local stain = spawnPart("CeilingStain", Vector3.new(2.4, 0.03, 2.4), CFrame.new(3, 9.97, 1), BLOOD_DARK, {Transparency = 0.25})
	local drip = Instance.new("ParticleEmitter")
	drip.Rate = 4
	drip.Lifetime = NumberRange.new(0.9, 1.1)
	drip.Speed = NumberRange.new(0, 0)
	drip.Acceleration = Vector3.new(0, -12, 0)
	drip.EmissionDirection = Enum.NormalId.Bottom
	drip.Size = NumberSequence.new(0.09)
	drip.Color = ColorSequence.new(Color3.fromRGB(120, 10, 12))
	drip.LightInfluence = 1
	drip.Parent = stain
	cue(puddle, "Whisper")
	return function()
		destroyAll({puddle, stain})
	end
end

-- "Someone is inside the fridge": una figura alta y palida detras del vidrio empanado, con las manos pegadas
d.FrostedFridge = function()
	local f = store.Fridge
	local color, transparency = f.Color, f.Transparency
	f.Color = Color3.fromRGB(225, 235, 245)
	f.Transparency = 0.32
	local made = {}
	local base = Vector3.new(f.Position.X + 0.2, 0, f.Position.Z)
	local figure = Color3.fromRGB(196, 194, 188)
	table.insert(made, spawnPart("Legs", Vector3.new(0.6, 3.2, 0.7), CFrame.new(base + Vector3.new(0, 1.6, 0)), figure))
	table.insert(made, spawnPart("Torso", Vector3.new(0.7, 2.3, 1.2), CFrame.new(base + Vector3.new(0, 4.35, 0)), figure))
	table.insert(made, ball("Head", 0.95, base + Vector3.new(-0.05, 6.05, 0), figure))
	for _, z in ipairs({-0.75, 0.75}) do
		table.insert(made, spawnPart("Arm", Vector3.new(1.2, 0.28, 0.28), CFrame.new(base + Vector3.new(-0.55, 5.0, z)), figure))
		table.insert(made, spawnPart("Hand", Vector3.new(0.06, 0.55, 0.4), CFrame.new(f.Position.X - f.Size.X / 2 + 0.06, 5.0, f.Position.Z + z), Color3.fromRGB(210, 208, 202)))
	end
	cue(f, "Whisper")
	return function()
		destroyAll(made)
		f.Color, f.Transparency = color, transparency
	end
end

-- "The tab book is bleeding": el cuaderno se pone rojo y le sale un charco que escurre por el mostrador
d.BookColor = function()
	local b = store.TabBookProp
	local original = b.Color
	b.Color = Color3.fromRGB(120, 18, 20)
	local top = b.Position.Y - b.Size.Y / 2 + 0.01
	local pool = spawnPart("BookPool", Vector3.new(0.03, 0.6, 0.6), CFrame.new(b.Position.X, top, b.Position.Z + 0.2) * CFrame.Angles(0, 0, math.rad(90)), BLOOD,
		{Shape = Enum.PartType.Cylinder, Reflectance = 0.1})
	TweenService:Create(pool, TweenInfo.new(5), {Size = Vector3.new(0.03, 2.2, 2.2)}):Play()
	local counter = store:FindFirstChild("Counter")
	local made = {pool}
	if counter then
		local edge = counter.Position.Z + counter.Size.Z / 2 + 0.01
		local dripTop = counter.Position.Y + counter.Size.Y / 2
		for i, x in ipairs({0.1, 0.45}) do
			local len = 0.7 + i * 0.35
			table.insert(made, spawnPart("BookDrip", Vector3.new(0.12, len, 0.02), CFrame.new(b.Position.X + x, dripTop - len / 2, edge), BLOOD, {Transparency = 0.05}))
		end
	end
	cue(b, "Whisper")
	return function()
		destroyAll(made)
		b.Color = original
	end
end

-- "The broom is standing by itself": la escoba parada sola en medio del piso, girando despacio
d.Broom = function()
	local broom = store.Broom
	local original = broom:GetPivot()
	local spot = Vector3.new(1.8, original.Position.Y, 3)
	local stop = animate(function(_, t)
		broom:PivotTo(CFrame.new(spot) * CFrame.Angles(0, t * 0.6, math.sin(t * 3.1) * 0.03))
	end)
	cue(broom.PrimaryPart, "Whisper")
	return function()
		stop()
		broom:PivotTo(original)
	end
end

-- "Candles are lit on the floor": un circulo de velas prendidas en medio de la tienda (y la de la pared)
d.Candle = function()
	local made, flames = {}, {}
	local center = Vector3.new(-1, 0, 2.8)
	local spots = {store.Candle.Position + Vector3.new(0, 0.5, 0)}
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		local pos = center + Vector3.new(math.cos(a) * 1.7, 0, math.sin(a) * 1.7)
		table.insert(made, standing("FloorCandle", 0.6, 0.26, pos + Vector3.new(0, 0.3, 0), Color3.fromRGB(232, 225, 205)))
		table.insert(spots, pos + Vector3.new(0, 0.72, 0))
	end
	for _, pos in ipairs(spots) do
		local flame = spawnPart("Flame", Vector3.new(0.14, 0.28, 0.14), CFrame.new(pos), Color3.fromRGB(255, 170, 60), {Material = Enum.Material.Neon})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 150, 70)
		light.Range = 7
		light.Brightness = 1.2
		light.Parent = flame
		table.insert(made, flame)
		table.insert(flames, light)
	end
	local stop = animate(function()
		for _, l in ipairs(flames) do
			l.Brightness = 0.9 + math.random() * 0.6
		end
	end)
	cue(made[1], "Whisper")
	return function()
		stop()
		destroyAll(made)
	end
end

-- "A shelf collapsed": la repisa de arriba se va de frente y las cajas caen al piso
d.ShelfTilt = function()
	local s = store.Shelves.ShelfTop
	local saved = {[s] = s.CFrame}
	local hinge = s.CFrame * CFrame.new(0, 0, s.Size.Z / 2)
	-- Girar -20 grados sobre la orilla de atras baja la orilla del frente
	s.CFrame = hinge * CFrame.Angles(math.rad(-20), 0, 0) * hinge:ToObjectSpace(s.CFrame)
	local stock = store:FindFirstChild("Stock")
	if stock then
		for i = 1, 4 do
			local box = stock:FindFirstChild("TopBox" .. i)
			if box then
				saved[box] = box.CFrame
				box.CFrame = CFrame.new(box.Position.X + math.random(-6, 6) / 10, box.Size.Y / 2, 6.8 - (i % 2) * 0.9) * CFrame.Angles(0, math.rad(i * 37), math.rad(if i % 2 == 0 then 90 else 0))
			end
		end
	end
	cue(s, "LightZap")
	return function()
		for part, cf in pairs(saved) do
			part.CFrame = cf
		end
	end
end

-- "Writing above the window": "HE'S INSIDE" embarrado en rojo arriba de la ventanilla (y el anuncio tambien lo dice)
d.Poster = function()
	local pos = Vector3.new(0, 8.85, -7.47)
	local p, gui = panel("HesInside", Vector3.new(10, 2.1, 0.02), CFrame.lookAt(pos, pos + INSIDE))
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 0.9)
	text.Text = "HE'S INSIDE"
	text.TextColor3 = BLOOD
	text.Font = SCRAWL_FONT
	text.TextScaled = true
	text.Rotation = -3
	text.Parent = gui
	for i = 0, 5 do
		frame(gui, UDim2.fromScale(0.12 + i * 0.14, 0.62), UDim2.fromScale(0.012, 0.22 + (i % 3) * 0.12), BLOOD, 0.1, 1)
	end
	local poster = label(store.Poster)
	local posterText, posterColor = poster.Text, poster.TextColor3
	poster.Text = "HE'S INSIDE"
	poster.TextColor3 = Color3.fromRGB(150, 10, 12)
	cue(p, "Whisper")
	return function()
		p:Destroy()
		poster.Text, poster.TextColor3 = posterText, posterColor
	end
end

-- "A doll is sitting on the counter": una muneca sentada en el mostrador que voltea la cabeza hacia ti
d.Basket = function()
	local counter = store:FindFirstChild("Counter")
	local seat = if counter then Vector3.new(0.9, counter.Position.Y + counter.Size.Y / 2 + 0.12, counter.Position.Z + 0.2) else Vector3.new(0.9, 2.34, -6.3)
	local doll = Instance.new("Model")
	doll.Name = "Doll"
	local dress = Color3.fromRGB(176, 140, 150)
	local skin = Color3.fromRGB(232, 224, 214)
	spawnPart("Dress", Vector3.new(0.55, 0.5, 0.4), CFrame.new(seat + Vector3.new(0, 0.25, 0)), dress, {Material = Enum.Material.Fabric}, doll)
	for _, x in ipairs({-0.12, 0.12}) do
		spawnPart("Leg", Vector3.new(0.12, 0.12, 0.45), CFrame.new(seat + Vector3.new(x, 0.06, 0.38)), skin, nil, doll)
		spawnPart("Arm", Vector3.new(0.1, 0.38, 0.1), CFrame.new(seat + Vector3.new(x * 2.7, 0.28, 0)), skin, nil, doll)
	end
	local headCenter = seat + Vector3.new(0, 0.72, 0)
	local head = ball("Head", 0.46, headCenter, skin, nil, doll)
	local hair = ball("Hair", 0.48, headCenter + Vector3.new(0, 0.05, -0.03), Color3.fromRGB(30, 20, 15), nil, doll)
	local eyes = {}
	for _, x in ipairs({-0.09, 0.09}) do
		table.insert(eyes, {Part = ball("Eye", 0.09, headCenter, Color3.fromRGB(5, 5, 5), nil, doll), Offset = CFrame.new(x, 0.02, -0.21)})
	end
	local mouth = {Part = spawnPart("Mouth", Vector3.new(0.12, 0.03, 0.02), CFrame.new(headCenter), Color3.fromRGB(120, 30, 35), nil, doll), Offset = CFrame.new(0, -0.11, -0.22)}
	local hairOffset = CFrame.new(0, 0.05, 0.04)
	doll.Parent = store
	local yaw = math.pi
	local stop = animate(function(dt)
		local target = nearestRoot(headCenter)
		if target then
			local flat = Vector3.new(target.Position.X - headCenter.X, 0, target.Position.Z - headCenter.Z)
			if flat.Magnitude > 0.1 then
				local goal = math.atan2(-flat.X, -flat.Z)
				local diff = (goal - yaw + math.pi) % (math.pi * 2) - math.pi
				yaw = yaw + diff * math.min(1, dt * 1.5)
			end
		end
		local headCF = CFrame.new(headCenter) * CFrame.Angles(0, yaw, math.rad(12))
		head.CFrame = headCF
		hair.CFrame = headCF * hairOffset
		for _, e in ipairs(eyes) do
			e.Part.CFrame = headCF * e.Offset
		end
		mouth.Part.CFrame = headCF * mouth.Offset
	end)
	cue(head, "Whisper")
	return function()
		stop()
		doll:Destroy()
	end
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

-- Activa una anomalia al azar que no este activa. Devuelve su id o nil.
function AnomalyService.TriggerRandom()
	local options = {}
	for _, a in ipairs(Config.Anomalies) do
		if not active[a.Id] and d[a.Id] then
			table.insert(options, a.Id)
		end
	end
	if #options == 0 then
		return nil
	end
	local id = options[math.random(1, #options)]
	return AnomalyService.Trigger(id)
end

function AnomalyService.Trigger(id)
	if active[id] or not d[id] then
		return nil
	end
	local ok, undo = pcall(d[id])
	if ok and undo then
		active[id] = undo
		return id
	end
	warn("Anomaly failed: " .. id .. " " .. tostring(undo))
	return nil
end

-- Reporte de un jugador. Devuelve true si la anomalia estaba activa.
function AnomalyService.Report(id)
	local undo = active[id]
	if undo then
		active[id] = nil
		pcall(undo)
		return true
	end
	return false
end

function AnomalyService.ClearAll()
	for id, undo in pairs(active) do
		pcall(undo)
		active[id] = nil
	end
end

return AnomalyService
