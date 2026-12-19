-- AnomalyService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > AnomalyService
-- Activa y quita las anomalias de la tienda, y revisa los reportes.
-- Cada definicion cambia algo y devuelve una funcion que lo deja como estaba.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local AnomalyService = {}

local store = workspace:WaitForChild("Store")
local active = {} -- [id] = funcion para deshacerla

local function label(p)
	return p:FindFirstChild("Label", true)
end

local function setText(p, text)
	local l = label(p)
	local original = l.Text
	l.Text = text
	return function()
		l.Text = original
	end
end

local function pivotChange(m, cf)
	local original = m:GetPivot()
	m:PivotTo(cf(original))
	return function()
		m:PivotTo(original)
	end
end

local function spawnPart(name, size, cf, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = store
	return p
end

local function randomProduct()
	local products = store.Products:GetChildren()
	return products[math.random(1, #products)]
end

local d = {}

d.Calendar = function()
	local months = {"JANUARY", "MARCH", "MAY", "JULY", "OCTOBER", "OCTEMBER", "SMILE"}
	return setText(store.Calendar, months[math.random(1, #months)])
end

d.Photo = function()
	return pivotChange(store.Photo, function(cf)
		return cf * CFrame.Angles(math.pi, 0, 0)
	end)
end

d.ExtraSoda = function()
	local soda = spawnPart("StrangeSoda", Vector3.new(0.5, 0.9, 0.5), store.Fridge.CFrame * CFrame.new(-0.4, -0.6, 0.6), Color3.fromRGB(80, 255, 120), {Material = Enum.Material.Neon})
	return function()
		soda:Destroy()
	end
end

d.RedLight = function()
	local lamp = store.Lamp
	local light = lamp:FindFirstChildOfClass("PointLight")
	local originalLight, originalLamp = light.Color, lamp.Color
	light.Color = Color3.fromRGB(255, 60, 60)
	lamp.Color = Color3.fromRGB(255, 90, 90)
	return function()
		light.Color = originalLight
		lamp.Color = originalLamp
	end
end

d.MovedProduct = function()
	local p = randomProduct()
	return pivotChange(p, function(cf)
		return cf + Vector3.new(0, 2, 0)
	end)
end

d.MissingProduct = function()
	local p = randomProduct()
	local prompt = p:FindFirstChildOfClass("ProximityPrompt")
	local tag = p:FindFirstChild("Tag")
	p.Transparency = 1
	if prompt then
		prompt.Enabled = false
	end
	if tag then
		tag.Enabled = false
	end
	return function()
		p.Transparency = 0
		if prompt then
			prompt.Enabled = true
		end
		if tag then
			tag.Enabled = true
		end
	end
end

d.WallClock = function()
	local undo = setText(store.WallClock, "3:33")
	store.WallClock:SetAttribute("Frozen", true)
	return function()
		store.WallClock:SetAttribute("Frozen", nil)
		undo()
	end
end

d.Radio = function()
	local dial = store.Radio.Dial
	local original = dial.Color
	dial.Color = Color3.fromRGB(120, 255, 140)
	dial.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(120, 255, 140)
	light.Range = 6
	light.Parent = dial
	return function()
		light:Destroy()
		dial.Color = original
		dial.Material = Enum.Material.SmoothPlastic
	end
end

d.Plant = function()
	local leaves = store.Plant.Leaves
	local original = leaves.Color
	leaves.Color = Color3.fromRGB(60, 50, 40)
	leaves.Size = Vector3.new(1.4, 1.2, 1.4)
	leaves.Position = leaves.Position - Vector3.new(0, 0.4, 0)
	return function()
		leaves.Color = original
		leaves.Size = Vector3.new(1.8, 2, 1.8)
		leaves.Position = leaves.Position + Vector3.new(0, 0.4, 0)
	end
end

d.Chair = function()
	return pivotChange(store.Chair, function(cf)
		return cf * CFrame.new(0, -0.8, 0) * CFrame.Angles(math.rad(90), 0, 0)
	end)
end

d.Register = function()
	local drawer = store.Register.Drawer
	local original = drawer.CFrame
	drawer.CFrame = original * CFrame.new(0, 0, 0.7)
	return function()
		drawer.CFrame = original
	end
end

d.HookBag = function()
	local hook = store.Hook
	local bag = spawnPart("HangingBag", Vector3.new(1.1, 1.5, 0.6), hook.CFrame * CFrame.new(0, -0.9, 0.35), Color3.fromRGB(240, 240, 232), {Material = Enum.Material.Fabric, Transparency = 0.15})
	return function()
		bag:Destroy()
	end
end

d.LuckyCat = function()
	return pivotChange(store.LuckyCat, function(cf)
		return cf * CFrame.Angles(0, math.pi, 0)
	end)
end

d.Phone = function()
	local r = store.Phone.Receiver
	local original = r.CFrame
	r.CFrame = original * CFrame.new(0, -2, 0.2) * CFrame.Angles(0, 0, math.rad(20))
	return function()
		r.CFrame = original
	end
end

d.PriceBoard = function()
	return setText(store.PriceBoard, "Sweet Bread  Q1.00\nEggs  Q2.50\nMilk  Q99.99")
end

d.GumMachine = function()
	local undo = {}
	for _, ball in ipairs(store.GumMachine.Balls:GetChildren()) do
		local original = ball.Color
		ball.Color = Color3.fromRGB(250, 250, 245)
		local pupil = spawnPart("Pupil", Vector3.new(0.18, 0.18, 0.18), ball.CFrame * CFrame.new(0.15, 0, 0), Color3.fromRGB(10, 10, 10), {Shape = Enum.PartType.Ball})
		table.insert(undo, function()
			ball.Color = original
			pupil:Destroy()
		end)
	end
	return function()
		for _, u in ipairs(undo) do
			u()
		end
	end
end

d.Footprints = function()
	local prints = {}
	for i = 0, 6 do
		local side = if i % 2 == 0 then -0.4 else 0.4
		table.insert(prints, spawnPart("Footprint", Vector3.new(0.6, 0.05, 1), CFrame.new(-6 + side, 0.03, -6 + i * 2), Color3.fromRGB(70, 50, 35)))
	end
	return function()
		for _, p in ipairs(prints) do
			p:Destroy()
		end
	end
end

d.Puddle = function()
	local puddle = spawnPart("Puddle", Vector3.new(0.05, 4, 4), CFrame.new(3, 0.03, 1) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(70, 110, 160), {Shape = Enum.PartType.Cylinder, Material = Enum.Material.Glass, Transparency = 0.3})
	return function()
		puddle:Destroy()
	end
end

d.FrostedFridge = function()
	local f = store.Fridge
	local color, transparency = f.Color, f.Transparency
	f.Color = Color3.fromRGB(245, 250, 255)
	f.Transparency = 0.1
	return function()
		f.Color = color
		f.Transparency = transparency
	end
end

d.BookColor = function()
	local b = store.TabBookProp
	local original = b.Color
	b.Color = Color3.fromRGB(170, 30, 30)
	return function()
		b.Color = original
	end
end

d.Broom = function()
	return pivotChange(store.Broom, function(cf)
		return CFrame.new(-1, 2.6, 3) * CFrame.Angles(0, 0, math.rad(12)) * (cf - cf.Position)
	end)
end

d.Candle = function()
	local candle = store.Candle
	local flame = spawnPart("Flame", Vector3.new(0.15, 0.3, 0.15), candle.CFrame * CFrame.new(0, 0.5, 0), Color3.fromRGB(255, 170, 60), {Material = Enum.Material.Neon})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range = 8
	light.Brightness = 1.5
	light.Parent = flame
	return function()
		flame:Destroy()
	end
end

d.ShelfTilt = function()
	local s = store.Shelves.ShelfTop
	local original = s.CFrame
	s.CFrame = original * CFrame.Angles(0, 0, math.rad(6))
	return function()
		s.CFrame = original
	end
end

d.Poster = function()
	return setText(store.Poster, "DON'T TRUST\nTHE NEIGHBORS")
end

d.Basket = function()
	local basket = Instance.new("Model")
	basket.Name = "Basket"
	spawnPart("Bottom", Vector3.new(1.6, 0.8, 1.1), CFrame.new(-4, 0.4, 2), Color3.fromRGB(190, 140, 70), {Material = Enum.Material.Fabric}).Parent = basket
	spawnPart("Handle", Vector3.new(0.15, 1, 1.1), CFrame.new(-4, 1.2, 2), Color3.fromRGB(150, 100, 50)).Parent = basket
	basket.Parent = store
	return function()
		basket:Destroy()
	end
end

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
