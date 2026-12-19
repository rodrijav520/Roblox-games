-- INSTALADOR de "Don't Trust the Neighbors" (prototipo)
-- Como usarlo: en Roblox Studio abre View > Command Bar, pega TODO este archivo y presiona Enter.
-- Construye la tienda, la calle, las carpetas, los RemoteEvents y los 6 scripts.
-- Se puede correr otra vez: borra lo que creo antes y lo vuelve a hacer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local Lighting = game:GetService("Lighting")

local SOURCES = {}

SOURCES.Config = [====[
-- Config (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Config
-- Todos los datos del juego estan aqui para poder cambiarlos sin tocar la logica.

local Config = {}

-- Tiempos de la noche (en segundos de tiempo real)
Config.NightLength = 150        -- de 10 PM a 5 AM
Config.StartHour = 22           -- 10 PM
Config.NightHours = 7           -- 10 PM -> 5 AM
Config.LobbyCountdown = 10
Config.TimeBetweenNights = 12

-- Clientes
Config.WalkTime = 4             -- segundos que tarda en llegar a la ventanilla
Config.DecisionTime = 25        -- segundos que espera una respuesta
Config.GapMin = 3
Config.GapMax = 6
Config.CopycatChance = 0.35     -- probabilidad de que un cliente sea un Copycat

-- Anomalias
Config.AnomalyGapMin = 18
Config.AnomalyGapMax = 28
Config.MaxActiveAnomalies = 3   -- si se juntan 3 sin reportar, entra Mr. Bag

-- Errores permitidos por noche
Config.MaxStrikes = 3

-- Monedas
Config.Rewards = {
	GoodSale = 10,
	CaughtCopycat = 15,
	ReportOk = 10,
	FalseReport = -5,
	WrongShutter = -5,
	IgnoredNeighbor = -5,
}

-- Colores con nombre (el cuaderno muestra el nombre)
Config.Colors = {
	Orange = Color3.fromRGB(230, 126, 34),
	Purple = Color3.fromRGB(142, 68, 173),
	Green = Color3.fromRGB(39, 174, 96),
	Pink = Color3.fromRGB(232, 120, 170),
	Blue = Color3.fromRGB(52, 120, 219),
	Red = Color3.fromRGB(192, 57, 43),
	Yellow = Color3.fromRGB(241, 196, 15),
	Navy = Color3.fromRGB(30, 50, 90),
	Black = Color3.fromRGB(30, 30, 30),
	Gray = Color3.fromRGB(127, 140, 141),
	White = Color3.fromRGB(236, 240, 241),
	Brown = Color3.fromRGB(110, 70, 40),
}

Config.ShirtColors = {"Orange", "Purple", "Green", "Pink", "Blue", "Red", "Yellow"}

-- Productos que vende la tienda. Id = nombre de la pieza en Workspace > Store > Products
Config.Products = {
	{Id = "BubbleSoda", Name = "Bubble Soda", Color = Color3.fromRGB(200, 40, 40)},
	{Id = "SweetBread", Name = "Sweet Bread", Color = Color3.fromRGB(222, 170, 110)},
	{Id = "Eggs", Name = "Eggs", Color = Color3.fromRGB(245, 240, 225)},
	{Id = "CrujisChips", Name = "Crujis Chips", Color = Color3.fromRGB(240, 200, 40)},
	{Id = "ChapincitasCookies", Name = "Chapincitas Cookies", Color = Color3.fromRGB(140, 90, 50)},
	{Id = "Milk", Name = "Milk", Color = Color3.fromRGB(170, 210, 240)},
}

-- Cosas que la tienda NO vende (solo las pide un Copycat)
Config.FakeProducts = {"Blue Moon Juice", "Glow Gum", "Square Eggs", "Invisible Bread"}

-- Vecinos (las paginas del cuaderno)
Config.Neighbors = {
	{
		Id = "DonTono", Name = "Don Tono",
		Skin = Color3.fromRGB(198, 140, 100),
		Shirt = "Orange", Pants = "Navy",
		Glasses = false, Hat = true, Pet = "None",
		Order = "SweetBread", Owes = 15,
	},
	{
		Id = "SenoraMarta", Name = "Señora Marta",
		Skin = Color3.fromRGB(230, 190, 150),
		Shirt = "Purple", Pants = "Black",
		Glasses = true, Hat = false, Pet = "Cat",
		Order = "Eggs", Owes = 0,
	},
	{
		Id = "Luisito", Name = "Luisito",
		Skin = Color3.fromRGB(170, 110, 75),
		Shirt = "Green", Pants = "Gray",
		Glasses = false, Hat = true, Pet = "Dog",
		Order = "CrujisChips", Owes = 5,
	},
	{
		Id = "DonaRosa", Name = "Doña Rosa",
		Skin = Color3.fromRGB(215, 160, 120),
		Shirt = "Pink", Pants = "White",
		Glasses = true, Hat = false, Pet = "None",
		Order = "Milk", Owes = 30,
	},
}

-- Anomalias de la tienda (el servidor sabe aplicarlas, el cliente solo muestra los nombres)
Config.Anomalies = {
	{Id = "Calendar", Name = "The calendar changed"},
	{Id = "Photo", Name = "The photo is upside down"},
	{Id = "ExtraSoda", Name = "Strange soda in the fridge"},
	{Id = "RedLight", Name = "The light turned red"},
	{Id = "MovedProduct", Name = "A product moved"},
}

function Config.GetProduct(id)
	for _, p in ipairs(Config.Products) do
		if p.Id == id then
			return p
		end
	end
	return nil
end

function Config.GetNeighbor(id)
	for _, n in ipairs(Config.Neighbors) do
		if n.Id == id then
			return n
		end
	end
	return nil
end

return Config
]====]

SOURCES.StoreService = [====[
-- StoreService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > StoreService
-- Maneja la tienda: productos que se agarran, la cortina, la luz y Mr. Bag.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local StoreService = {}

local store = workspace:WaitForChild("Store")
local shutter = store:WaitForChild("Shutter")
local lamp = store:WaitForChild("Lamp")
local markers = store:WaitForChild("Markers")

local shutterUp = shutter.CFrame
local shutterDown = shutterUp - Vector3.new(0, 4.1, 0)
local shutterIsDown = false

local held = {} -- [player] = productId

function StoreService.SetupProducts(onGrab)
	local folder = store:WaitForChild("Products")
	for _, product in ipairs(Config.Products) do
		local part = folder:FindFirstChild(product.Id)
		if part then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Grab"
			prompt.ObjectText = product.Name
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 8
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
			prompt.Triggered:Connect(function(player)
				held[player] = product.Id
				if onGrab then
					onGrab(player, product)
				end
			end)
		else
			warn("Missing product part: " .. product.Id)
		end
	end
end

function StoreService.GetHeld(player)
	return held[player]
end

function StoreService.ClearHeld(player)
	held[player] = nil
end

function StoreService.ClearAllHeld()
	held = {}
end

function StoreService.ShutterDown()
	if shutterIsDown then
		return
	end
	shutterIsDown = true
	local tween = TweenService:Create(shutter, TweenInfo.new(0.6, Enum.EasingStyle.Quad), {CFrame = shutterDown})
	tween:Play()
end

function StoreService.ShutterUp()
	if not shutterIsDown then
		return
	end
	shutterIsDown = false
	local tween = TweenService:Create(shutter, TweenInfo.new(1.2, Enum.EasingStyle.Quad), {CFrame = shutterUp})
	tween:Play()
end

function StoreService.Flicker(times)
	local light = lamp:FindFirstChildOfClass("PointLight")
	if not light then
		return
	end
	task.spawn(function()
		local original = light.Brightness
		for _ = 1, times or 6 do
			light.Brightness = 0
			lamp.Material = Enum.Material.SmoothPlastic
			task.wait(0.08 + math.random() * 0.12)
			light.Brightness = original
			lamp.Material = Enum.Material.Neon
			task.wait(0.05 + math.random() * 0.15)
		end
	end)
end

-- Mr. Bag: una figura alta hecha de "bolsas" con un solo ojo grande
local function buildMrBag()
	local model = Instance.new("Model")
	model.Name = "MrBag"

	local function bag(name, size, offset, color)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color or Color3.fromRGB(235, 235, 225)
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CFrame = CFrame.new(offset)
		p.Parent = model
		return p
	end

	local body = bag("Body", Vector3.new(3, 6, 2), Vector3.new(0, 3, 0))
	bag("BagLeft", Vector3.new(1.4, 4, 1.4), Vector3.new(-2, 3.5, 0), Color3.fromRGB(220, 220, 210))
	bag("BagRight", Vector3.new(1.4, 4, 1.4), Vector3.new(2, 3.5, 0), Color3.fromRGB(220, 220, 210))
	bag("Head", Vector3.new(3.4, 3, 2.4), Vector3.new(0, 7.5, 0))
	bag("Knot1", Vector3.new(0.6, 1.2, 0.6), Vector3.new(-0.8, 9.4, 0))
	bag("Knot2", Vector3.new(0.6, 1.2, 0.6), Vector3.new(0.8, 9.4, 0))
	local eye = bag("Eye", Vector3.new(1.6, 1.6, 0.3), Vector3.new(0, 7.6, -1.3), Color3.fromRGB(20, 20, 20))
	eye.Shape = Enum.PartType.Cylinder
	eye.Size = Vector3.new(0.3, 1.8, 1.8)
	eye.CFrame = CFrame.new(Vector3.new(0, 7.6, -1.3)) * CFrame.Angles(0, math.rad(90), 0)
	local pupil = bag("Pupil", Vector3.new(0.2, 0.6, 0.6), Vector3.new(0, 7.6, -1.45), Color3.fromRGB(255, 255, 255))
	pupil.Shape = Enum.PartType.Cylinder
	pupil.Material = Enum.Material.Neon
	pupil.CFrame = CFrame.new(Vector3.new(0, 7.6, -1.45)) * CFrame.Angles(0, math.rad(90), 0)

	model.PrimaryPart = body
	return model
end

function StoreService.ShowMrBag(seconds)
	local spot = markers:WaitForChild("CustomerSpot")
	local model = buildMrBag()
	-- Mira hacia la tienda (+Z)
	local base = Vector3.new(spot.Position.X, spot.Position.Y + 3, spot.Position.Z - 1.5)
	model:PivotTo(CFrame.lookAt(base, base + Vector3.new(0, 0, 1)))
	model.Parent = workspace
	StoreService.Flicker(8)
	task.delay(seconds or 2.5, function()
		model:Destroy()
	end)
end

return StoreService
]====]

SOURCES.CustomerService = [====[
-- CustomerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > CustomerService
-- Arma a los clientes (vecinos reales o Copycats), los hace caminar y hablar.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local CustomerService = {}

local markers = workspace:WaitForChild("Store"):WaitForChild("Markers")

local function copyTable(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = v
	end
	return c
end

local function pickOther(list, current)
	local options = {}
	for _, v in ipairs(list) do
		if v ~= current then
			table.insert(options, v)
		end
	end
	return options[math.random(1, #options)]
end

-- Cambia uno o dos detalles del vecino para crear un Copycat
local CHANGES = {"Shirt", "Pants", "Glasses", "Hat", "Pet", "Order", "FakeOrder", "Owes"}

local function makeCopycat(neighbor)
	local fake = copyTable(neighbor)
	local change = CHANGES[math.random(1, #CHANGES)]
	if change == "Shirt" then
		fake.Shirt = pickOther(Config.ShirtColors, neighbor.Shirt)
	elseif change == "Pants" then
		fake.Pants = pickOther({"Navy", "Black", "Gray", "White", "Brown"}, neighbor.Pants)
	elseif change == "Glasses" then
		fake.Glasses = not neighbor.Glasses
	elseif change == "Hat" then
		fake.Hat = not neighbor.Hat
	elseif change == "Pet" then
		fake.Pet = pickOther({"None", "Cat", "Dog"}, neighbor.Pet)
	elseif change == "Order" then
		local ids = {}
		for _, p in ipairs(Config.Products) do
			table.insert(ids, p.Id)
		end
		fake.Order = pickOther(ids, neighbor.Order)
	elseif change == "FakeOrder" then
		fake.FakeOrderName = Config.FakeProducts[math.random(1, #Config.FakeProducts)]
	elseif change == "Owes" then
		fake.Owes = neighbor.Owes + math.random(1, 4) * 5
	end
	return fake, change
end

local function newPart(model, name, size, color, offset)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CFrame = CFrame.new(offset)
	p.Parent = model
	return p
end

-- Construye un personaje sencillo de bloques. Mira hacia -Z (el frente en Roblox).
local function buildCharacter(look, isCopycat)
	local model = Instance.new("Model")
	model.Name = "Customer"

	local shirt = Config.Colors[look.Shirt] or Color3.new(1, 1, 1)
	local pants = Config.Colors[look.Pants] or Color3.new(0.2, 0.2, 0.2)

	newPart(model, "LeftLeg", Vector3.new(1, 2, 1), pants, Vector3.new(-0.5, 1, 0))
	newPart(model, "RightLeg", Vector3.new(1, 2, 1), pants, Vector3.new(0.5, 1, 0))
	local torso = newPart(model, "Torso", Vector3.new(2, 2, 1), shirt, Vector3.new(0, 3, 0))
	newPart(model, "LeftArm", Vector3.new(1, 2, 1), look.Skin, Vector3.new(-1.5, 3, 0))
	newPart(model, "RightArm", Vector3.new(1, 2, 1), look.Skin, Vector3.new(1.5, 3, 0))
	local head = newPart(model, "Head", Vector3.new(1.3, 1.3, 1.3), look.Skin, Vector3.new(0, 4.65, 0))

	-- Ojos
	local eyeColor = Color3.fromRGB(20, 20, 20)
	newPart(model, "EyeL", Vector3.new(0.18, 0.18, 0.05), eyeColor, Vector3.new(-0.28, 4.8, -0.66))
	newPart(model, "EyeR", Vector3.new(0.18, 0.18, 0.05), eyeColor, Vector3.new(0.28, 4.8, -0.66))
	-- Boca: la del Copycat es un poco mas ancha (una pista extra, muy sutil)
	local mouthWidth = isCopycat and 0.75 or 0.45
	newPart(model, "Mouth", Vector3.new(mouthWidth, 0.1, 0.05), eyeColor, Vector3.new(0, 4.35, -0.66))

	if look.Glasses then
		newPart(model, "Glasses", Vector3.new(1.0, 0.3, 0.08), Color3.fromRGB(15, 15, 15), Vector3.new(0, 4.8, -0.7))
	end
	if look.Hat then
		newPart(model, "HatTop", Vector3.new(1.4, 0.5, 1.4), Config.Colors.Red, Vector3.new(0, 5.55, 0))
		newPart(model, "HatBrim", Vector3.new(1.4, 0.12, 0.7), Config.Colors.Red, Vector3.new(0, 5.36, -0.95))
	end
	if look.Pet == "Cat" then
		newPart(model, "CatBody", Vector3.new(0.8, 0.7, 1.4), Config.Colors.Orange, Vector3.new(2, 0.35, 0))
		newPart(model, "CatHead", Vector3.new(0.7, 0.6, 0.6), Config.Colors.Orange, Vector3.new(2, 0.9, -0.8))
		newPart(model, "CatEarL", Vector3.new(0.15, 0.25, 0.15), Config.Colors.Orange, Vector3.new(1.8, 1.3, -0.8))
		newPart(model, "CatEarR", Vector3.new(0.15, 0.25, 0.15), Config.Colors.Orange, Vector3.new(2.2, 1.3, -0.8))
	elseif look.Pet == "Dog" then
		newPart(model, "DogBody", Vector3.new(1, 1, 1.8), Config.Colors.Brown, Vector3.new(2, 0.6, 0))
		newPart(model, "DogHead", Vector3.new(0.9, 0.8, 0.8), Config.Colors.Brown, Vector3.new(2, 1.3, -1.1))
		newPart(model, "DogEar", Vector3.new(1.1, 0.4, 0.3), Config.Colors.Black, Vector3.new(2, 1.6, -1.0))
	end

	model.PrimaryPart = torso
	return model, head
end

local function buildSpeech(head)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Speech"
	gui.Size = UDim2.new(0, 280, 0, 90)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.MaxDistance = 40
	gui.Adornee = head
	gui.Parent = head

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundColor3 = Color3.fromRGB(250, 250, 245)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.fromRGB(25, 25, 25)
	label.Font = Enum.Font.Gotham
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = ""
	label.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = label

	return label
end

local function moveTo(model, targetCFrame, seconds)
	local value = Instance.new("CFrameValue")
	value.Value = model:GetPivot()
	local conn = value.Changed:Connect(function(cf)
		if model.Parent then
			model:PivotTo(cf)
		end
	end)
	local tween = TweenService:Create(value, TweenInfo.new(seconds, Enum.EasingStyle.Linear), {Value = targetCFrame})
	tween:Play()
	tween.Completed:Wait()
	conn:Disconnect()
	value:Destroy()
end

local function standCFrame(position, lookAtPosition)
	-- El torso esta 3 studs arriba de los pies
	local p = position + Vector3.new(0, 3, 0)
	local l = Vector3.new(lookAtPosition.X, p.Y, lookAtPosition.Z)
	return CFrame.lookAt(p, l)
end

-- Crea una visita: elige vecino, decide si es Copycat, arma el modelo
function CustomerService.NewVisit()
	local neighbor = Config.Neighbors[math.random(1, #Config.Neighbors)]
	local isCopycat = math.random() < Config.CopycatChance
	local look, change = neighbor, nil
	if isCopycat then
		look, change = makeCopycat(neighbor)
	end

	local orderName
	if look.FakeOrderName then
		orderName = look.FakeOrderName
	else
		local product = Config.GetProduct(look.Order)
		orderName = product and product.Name or "something"
	end

	local line = "Good evening! I'm " .. neighbor.Name .. ". One " .. orderName .. ", please."
	if look.Owes > 0 then
		line = line .. " Put it on my tab, I owe " .. look.Owes .. "."
	else
		line = line .. " I don't owe anything."
	end

	local model, head = buildCharacter(look, isCopycat)
	local speech = buildSpeech(head)

	return {
		Neighbor = neighbor,
		Look = look,
		IsCopycat = isCopycat,
		Change = change,
		OrderId = look.FakeOrderName and nil or look.Order,
		OrderName = orderName,
		Line = line,
		Model = model,
		Speech = speech,
		Decided = false,
	}
end

function CustomerService.WalkIn(visit)
	local spawnPos = markers.CustomerSpawn.Position
	local spotPos = markers.CustomerSpot.Position
	visit.Model:PivotTo(standCFrame(spawnPos, spotPos))
	visit.Model.Parent = workspace
	moveTo(visit.Model, standCFrame(spotPos, spotPos + (spotPos - spawnPos)), Config.WalkTime)
	-- Voltea hacia la tienda (+Z)
	moveTo(visit.Model, standCFrame(spotPos, spotPos + Vector3.new(0, 0, 5)), 0.3)
	visit.Speech.Text = visit.Line
end

function CustomerService.Say(visit, text)
	if visit and visit.Speech and visit.Speech.Parent then
		visit.Speech.Text = text
	end
end

function CustomerService.WalkOut(visit)
	if not visit.Model.Parent then
		return
	end
	local spotPos = markers.CustomerSpot.Position
	local exitPos = markers.CustomerExit.Position
	task.wait(1.2)
	visit.Speech.Text = ""
	moveTo(visit.Model, standCFrame(spotPos, exitPos), 0.3)
	moveTo(visit.Model, standCFrame(exitPos, exitPos + (exitPos - spotPos)), Config.WalkTime)
	visit.Model:Destroy()
end

function CustomerService.Remove(visit)
	if visit and visit.Model then
		visit.Model:Destroy()
	end
end

return CustomerService
]====]

SOURCES.AnomalyService = [====[
-- AnomalyService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > AnomalyService
-- Activa y quita las anomalias de la tienda, y revisa los reportes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local AnomalyService = {}

local store = workspace:WaitForChild("Store")
local active = {} -- [id] = funcion para deshacerla

local MONTHS = {"JANUARY", "MARCH", "MAY", "JULY", "OCTOBER", "OCTEMBER", "SMILE"}

local definitions = {}

definitions.Calendar = function()
	local label = store.Calendar:FindFirstChild("Label", true)
	local original = label.Text
	label.Text = MONTHS[math.random(1, #MONTHS)]
	return function()
		label.Text = original
	end
end

definitions.Photo = function()
	local photo = store.Photo
	local original = photo.CFrame
	photo.CFrame = original * CFrame.Angles(math.pi, 0, 0)
	return function()
		photo.CFrame = original
	end
end

definitions.ExtraSoda = function()
	local fridge = store.Fridge
	local soda = Instance.new("Part")
	soda.Name = "StrangeSoda"
	soda.Size = Vector3.new(0.5, 0.9, 0.5)
	soda.Color = Color3.fromRGB(80, 255, 120)
	soda.Material = Enum.Material.Neon
	soda.Anchored = true
	soda.CanCollide = false
	soda.CFrame = fridge.CFrame * CFrame.new(-0.4, -0.6, 0.6)
	soda.Parent = store
	return function()
		soda:Destroy()
	end
end

definitions.RedLight = function()
	local lamp = store.Lamp
	local light = lamp:FindFirstChildOfClass("PointLight")
	local originalLight = light.Color
	local originalLamp = lamp.Color
	light.Color = Color3.fromRGB(255, 60, 60)
	lamp.Color = Color3.fromRGB(255, 90, 90)
	return function()
		light.Color = originalLight
		lamp.Color = originalLamp
	end
end

definitions.MovedProduct = function()
	local products = store.Products:GetChildren()
	local part = products[math.random(1, #products)]
	local original = part.CFrame
	part.CFrame = original + Vector3.new(0, 2, 0) -- sube a la repisa de arriba
	return function()
		part.CFrame = original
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
		if not active[a.Id] and definitions[a.Id] then
			table.insert(options, a.Id)
		end
	end
	if #options == 0 then
		return nil
	end
	local id = options[math.random(1, #options)]
	local ok, undo = pcall(definitions[id])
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
]====]

SOURCES.GameManager = [====[
-- GameManager (Script)
-- Lugar en Studio: ServerScriptService > GameManager
-- Controla la partida: lobby, la noche, clientes, anomalias, errores y monedas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local CustomerService = require(Modules:WaitForChild("CustomerService"))
local AnomalyService = require(Modules:WaitForChild("AnomalyService"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateEvent = Remotes:WaitForChild("State")
local DecisionEvent = Remotes:WaitForChild("Decision")
local ReportEvent = Remotes:WaitForChild("ReportAnomaly")
local NotifyEvent = Remotes:WaitForChild("Notify")
local ScareEvent = Remotes:WaitForChild("Scare")

local state = {
	Phase = "Lobby",   -- Lobby, Night, Won, Lost
	Clock = "",
	Strikes = 0,
	MaxStrikes = Config.MaxStrikes,
	Coins = 0,
	Customer = nil,    -- {Line = "...", Name = "..."}
	Message = "",
	Held = {},         -- [userId] = nombre del producto
}

local nightRunning = false
local nightId = 0

local function stillRunning(id)
	return nightRunning and id == nightId
end
local currentVisit = nil

local function broadcast()
	StateEvent:FireAllClients(state)
end

local function setMessage(text)
	state.Message = text
	broadcast()
end

local function notify(player, text)
	NotifyEvent:FireClient(player, text)
end

local function addCoins(amount)
	state.Coins = math.max(0, state.Coins + amount)
end

local function formatClock(elapsed)
	local hoursPassed = (elapsed / Config.NightLength) * Config.NightHours
	local hour24 = (Config.StartHour + math.floor(hoursPassed)) % 24
	local minutes = math.floor(((hoursPassed % 1) * 60) / 10) * 10
	local suffix = hour24 >= 12 and "PM" or "AM"
	local hour12 = hour24 % 12
	if hour12 == 0 then
		hour12 = 12
	end
	return string.format("%d:%02d %s", hour12, minutes, suffix)
end

local function strike(reason)
	state.Strikes = state.Strikes + 1
	setMessage(reason)
	ScareEvent:FireAllClients()
	StoreService.ShowMrBag(2.5)
end

-- Productos: al agarrar uno, se guarda y se avisa
StoreService.SetupProducts(function(player, product)
	state.Held[tostring(player.UserId)] = product.Name
	broadcast()
end)

Players.PlayerRemoving:Connect(function(player)
	StoreService.ClearHeld(player)
	state.Held[tostring(player.UserId)] = nil
end)

-- Decision en la ventanilla: "Sell" o "Shutter"
DecisionEvent.OnServerEvent:Connect(function(player, action)
	if state.Phase ~= "Night" then
		return
	end
	local visit = currentVisit
	if not visit or visit.Decided then
		notify(player, "There is no one at the window.")
		return
	end

	if action == "Sell" then
		if not visit.OrderId then
			notify(player, "We don't sell " .. visit.OrderName .. "...")
			return
		end
		local heldId = StoreService.GetHeld(player)
		if heldId ~= visit.OrderId then
			notify(player, "Grab " .. visit.OrderName .. " from the shelf first.")
			return
		end
		visit.Decided = true
		StoreService.ClearHeld(player)
		state.Held[tostring(player.UserId)] = nil
		if visit.IsCopycat then
			CustomerService.Say(visit, "Thank youuuu...")
			strike("That was not " .. visit.Neighbor.Name .. "! Something got in...")
		else
			addCoins(Config.Rewards.GoodSale)
			CustomerService.Say(visit, "Thanks, see you tomorrow!")
			setMessage("Sold to " .. visit.Neighbor.Name .. ".")
		end
	elseif action == "Shutter" then
		visit.Decided = true
		StoreService.ShutterDown()
		if visit.IsCopycat then
			addCoins(Config.Rewards.CaughtCopycat)
			CustomerService.Say(visit, "...")
			setMessage("Good call. That was a Copycat.")
		else
			addCoins(Config.Rewards.WrongShutter)
			CustomerService.Say(visit, "Hey! It's really me...")
			setMessage("Oops. That was the real " .. visit.Neighbor.Name .. ".")
		end
	end
end)

-- Reporte de anomalia
ReportEvent.OnServerEvent:Connect(function(player, anomalyId)
	if state.Phase ~= "Night" or type(anomalyId) ~= "string" then
		return
	end
	if AnomalyService.Report(anomalyId) then
		addCoins(Config.Rewards.ReportOk)
		setMessage(player.DisplayName .. " fixed an anomaly.")
	else
		addCoins(Config.Rewards.FalseReport)
		notify(player, "Nothing strange there. You lost a few coins.")
		broadcast()
	end
end)

local function customerLoop(id)
	while stillRunning(id) do
		task.wait(math.random(Config.GapMin, Config.GapMax))
		if not stillRunning(id) then
			break
		end

		local visit = CustomerService.NewVisit()
		CustomerService.WalkIn(visit)
		if not stillRunning(id) then
			CustomerService.Remove(visit)
			break
		end

		currentVisit = visit
		state.Customer = {Name = visit.Neighbor.Name, Line = visit.Line}
		broadcast()

		local deadline = os.clock() + Config.DecisionTime
		while stillRunning(id) and not visit.Decided and os.clock() < deadline do
			task.wait(0.2)
		end

		if stillRunning(id) and not visit.Decided then
			visit.Decided = true
			if visit.IsCopycat then
				CustomerService.Say(visit, "...")
			else
				addCoins(Config.Rewards.IgnoredNeighbor)
				CustomerService.Say(visit, "Nobody is attending? I'll come back later.")
				setMessage(visit.Neighbor.Name .. " got tired of waiting.")
			end
		end

		currentVisit = nil
		state.Customer = nil
		broadcast()

		if stillRunning(id) then
			CustomerService.WalkOut(visit)
		else
			CustomerService.Remove(visit)
		end
		StoreService.ShutterUp()
	end
end

local function anomalyLoop(id)
	while stillRunning(id) do
		task.wait(math.random(Config.AnomalyGapMin, Config.AnomalyGapMax))
		if not stillRunning(id) then
			break
		end
		AnomalyService.TriggerRandom()
		if AnomalyService.CountActive() >= Config.MaxActiveAnomalies then
			AnomalyService.ClearAll()
			strike("Too many strange things in the store. Mr. Bag got in!")
		end
	end
end

local function runNight()
	state.Phase = "Night"
	state.Strikes = 0
	state.Customer = nil
	state.Held = {}
	StoreService.ClearAllHeld()
	AnomalyService.ClearAll()
	StoreService.ShutterUp()
	nightId = nightId + 1
	nightRunning = true
	setMessage("Night 1. Don't trust the neighbors.")

	task.spawn(customerLoop, nightId)
	task.spawn(anomalyLoop, nightId)

	local start = os.clock()
	local result = nil
	while true do
		local elapsed = os.clock() - start
		state.Clock = formatClock(math.min(elapsed, Config.NightLength))
		if state.Strikes >= Config.MaxStrikes then
			result = "Lost"
			break
		end
		if elapsed >= Config.NightLength then
			result = "Won"
			break
		end
		if #Players:GetPlayers() == 0 then
			result = "Lost"
			break
		end
		broadcast()
		task.wait(0.5)
	end

	nightRunning = false
	if currentVisit then
		CustomerService.Remove(currentVisit)
		currentVisit = nil
	end
	AnomalyService.ClearAll()
	StoreService.ShutterUp()
	state.Customer = nil
	state.Phase = result

	if result == "Won" then
		setMessage("5:00 AM. You survived the night! Coins: " .. state.Coins)
	else
		setMessage("Mr. Bag took over the store. Try again.")
	end
end

-- Bucle principal
while true do
	state.Phase = "Lobby"
	state.Clock = ""
	broadcast()
	while #Players:GetPlayers() == 0 do
		task.wait(1)
	end
	for i = Config.LobbyCountdown, 1, -1 do
		setMessage("Your shift starts in " .. i .. "...")
		task.wait(1)
	end
	runNight()
	task.wait(Config.TimeBetweenNights)
end
]====]

SOURCES.UIController = [====[
-- UIController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UIController
-- Crea toda la interfaz por codigo: reloj, errores, monedas, cuaderno, botones y sustos.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local DARK = Color3.fromRGB(20, 22, 30)
local PAPER = Color3.fromRGB(245, 238, 215)
local INK = Color3.fromRGB(35, 30, 25)
local WHITE = Color3.fromRGB(240, 240, 240)

local gui = Instance.new("ScreenGui")
gui.Name = "GameUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.Parent = playerGui

local function make(className, props, parent)
	local obj = Instance.new(className)
	for k, v in pairs(props) do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end

local function corner(parent, radius)
	make("UICorner", {CornerRadius = UDim.new(0, radius or 8)}, parent)
end

local function label(parent, props)
	local base = {
		BackgroundTransparency = 1,
		TextColor3 = WHITE,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		Text = "",
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	return make("TextLabel", base, parent)
end

local function button(parent, text, color, props)
	local base = {
		Text = text,
		BackgroundColor3 = color,
		TextColor3 = WHITE,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		AutoButtonColor = true,
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	local b = make("TextButton", base, parent)
	corner(b, 8)
	make("UIPadding", {PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, b)
	return b
end

---------------------------------------------------------------------
-- Barra superior: reloj, errores, monedas
---------------------------------------------------------------------
local top = make("Frame", {
	Size = UDim2.new(0, 420, 0, 44),
	Position = UDim2.new(0.5, -210, 0, 8),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
}, gui)
corner(top, 10)

local clockLabel = label(top, {Size = UDim2.new(0.34, 0, 1, -10), Position = UDim2.new(0, 8, 0, 5), Text = "--:--"})
local strikesLabel = label(top, {Size = UDim2.new(0.34, 0, 1, -10), Position = UDim2.new(0.33, 0, 0, 5), Text = "Mistakes 0/3", TextColor3 = Color3.fromRGB(255, 120, 110)})
local coinsLabel = label(top, {Size = UDim2.new(0.3, 0, 1, -10), Position = UDim2.new(0.68, 0, 0, 5), Text = "Coins 0", TextColor3 = Color3.fromRGB(255, 215, 90)})

local messageLabel = label(gui, {
	Size = UDim2.new(0, 600, 0, 30),
	Position = UDim2.new(0.5, -300, 0, 58),
	Font = Enum.Font.Gotham,
	TextStrokeTransparency = 0.4,
})

---------------------------------------------------------------------
-- Panel de la ventanilla: lo que pide el cliente y los botones
---------------------------------------------------------------------
local panel = make("Frame", {
	Size = UDim2.new(0, 520, 0, 130),
	Position = UDim2.new(0.5, -260, 1, -140),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.15,
	Visible = false,
}, gui)
corner(panel, 12)

local customerLine = label(panel, {
	Size = UDim2.new(1, -20, 0, 48),
	Position = UDim2.new(0, 10, 0, 6),
	Font = Enum.Font.Gotham,
	TextWrapped = true,
})
local holdingLabel = label(panel, {
	Size = UDim2.new(1, -20, 0, 20),
	Position = UDim2.new(0, 10, 0, 56),
	Font = Enum.Font.Gotham,
	TextColor3 = Color3.fromRGB(180, 200, 255),
	Text = "Holding: nothing",
})
local sellButton = button(panel, "Sell", Color3.fromRGB(46, 140, 80), {
	Size = UDim2.new(0.5, -15, 0, 40),
	Position = UDim2.new(0, 10, 1, -48),
})
local shutterButton = button(panel, "Close the shutter", Color3.fromRGB(170, 50, 45), {
	Size = UDim2.new(0.5, -15, 0, 40),
	Position = UDim2.new(0.5, 5, 1, -48),
})

sellButton.MouseButton1Click:Connect(function()
	Remotes.Decision:FireServer("Sell")
end)
shutterButton.MouseButton1Click:Connect(function()
	Remotes.Decision:FireServer("Shutter")
end)

---------------------------------------------------------------------
-- Botones laterales
---------------------------------------------------------------------
local bookButton = button(gui, "Tab Book (Q)", Color3.fromRGB(140, 110, 60), {
	Size = UDim2.new(0, 170, 0, 42),
	Position = UDim2.new(0, 12, 0.5, -50),
})
local reportButton = button(gui, "Report (R)", Color3.fromRGB(70, 80, 120), {
	Size = UDim2.new(0, 170, 0, 42),
	Position = UDim2.new(0, 12, 0.5, 2),
})

---------------------------------------------------------------------
-- Cuaderno del fiado (The Tab Book)
---------------------------------------------------------------------
local book = make("Frame", {
	Size = UDim2.new(0, 360, 0, 420),
	Position = UDim2.new(0, 195, 0.5, -210),
	BackgroundColor3 = PAPER,
	Visible = false,
}, gui)
corner(book, 10)

local bookTitle = label(book, {Size = UDim2.new(1, -20, 0, 36), Position = UDim2.new(0, 10, 0, 10), TextColor3 = INK})
local pageNumber = label(book, {Size = UDim2.new(1, -20, 0, 18), Position = UDim2.new(0, 10, 0, 46), TextColor3 = Color3.fromRGB(120, 110, 90), Font = Enum.Font.Gotham})

local rows = {}
local ROW_NAMES = {"Shirt", "Pants", "Glasses", "Hat", "Pet", "Usually buys", "Owes"}
for i, name in ipairs(ROW_NAMES) do
	local y = 72 + (i - 1) * 40
	label(book, {
		Size = UDim2.new(0.45, -10, 0, 28),
		Position = UDim2.new(0, 14, 0, y),
		Text = name,
		TextColor3 = Color3.fromRGB(110, 95, 70),
		Font = Enum.Font.Gotham,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local value = label(book, {
		Size = UDim2.new(0.55, -40, 0, 28),
		Position = UDim2.new(0.45, 0, 0, y),
		TextColor3 = INK,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local swatch = make("Frame", {
		Size = UDim2.new(0, 22, 0, 22),
		Position = UDim2.new(1, -36, 0, y + 3),
		BorderSizePixel = 0,
		Visible = false,
	}, book)
	corner(swatch, 11)
	rows[name] = {Value = value, Swatch = swatch}
end

local prevButton = button(book, "<", Color3.fromRGB(140, 110, 60), {Size = UDim2.new(0, 50, 0, 36), Position = UDim2.new(0, 14, 1, -48)})
local nextButton = button(book, ">", Color3.fromRGB(140, 110, 60), {Size = UDim2.new(0, 50, 0, 36), Position = UDim2.new(1, -64, 1, -48)})

local page = 1
local function yesNo(v)
	return v and "Yes" or "No"
end

local function showPage()
	local n = Config.Neighbors[page]
	bookTitle.Text = n.Name
	pageNumber.Text = "Page " .. page .. " of " .. #Config.Neighbors
	local product = Config.GetProduct(n.Order)
	local values = {
		["Shirt"] = n.Shirt,
		["Pants"] = n.Pants,
		["Glasses"] = yesNo(n.Glasses),
		["Hat"] = yesNo(n.Hat),
		["Pet"] = n.Pet,
		["Usually buys"] = product and product.Name or n.Order,
		["Owes"] = tostring(n.Owes),
	}
	for name, row in pairs(rows) do
		row.Value.Text = values[name]
		row.Swatch.Visible = false
	end
	rows["Shirt"].Swatch.BackgroundColor3 = Config.Colors[n.Shirt]
	rows["Shirt"].Swatch.Visible = true
	rows["Pants"].Swatch.BackgroundColor3 = Config.Colors[n.Pants]
	rows["Pants"].Swatch.Visible = true
end

prevButton.MouseButton1Click:Connect(function()
	page = page - 1
	if page < 1 then
		page = #Config.Neighbors
	end
	showPage()
end)
nextButton.MouseButton1Click:Connect(function()
	page = page + 1
	if page > #Config.Neighbors then
		page = 1
	end
	showPage()
end)
showPage()

---------------------------------------------------------------------
-- Reporte de anomalias
---------------------------------------------------------------------
local report = make("Frame", {
	Size = UDim2.new(0, 320, 0, 60 + #Config.Anomalies * 46),
	Position = UDim2.new(0, 195, 0.5, -120),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.1,
	Visible = false,
}, gui)
corner(report, 10)
label(report, {Size = UDim2.new(1, -20, 0, 34), Position = UDim2.new(0, 10, 0, 8), Text = "What looks strange?"})

for i, anomaly in ipairs(Config.Anomalies) do
	local b = button(report, anomaly.Name, Color3.fromRGB(60, 66, 90), {
		Size = UDim2.new(1, -20, 0, 38),
		Position = UDim2.new(0, 10, 0, 48 + (i - 1) * 46),
		Font = Enum.Font.Gotham,
	})
	b.MouseButton1Click:Connect(function()
		Remotes.ReportAnomaly:FireServer(anomaly.Id)
		report.Visible = false
	end)
end

local function toggleBook()
	book.Visible = not book.Visible
	if book.Visible then
		report.Visible = false
	end
end
local function toggleReport()
	report.Visible = not report.Visible
	if report.Visible then
		book.Visible = false
	end
end
bookButton.MouseButton1Click:Connect(toggleBook)
reportButton.MouseButton1Click:Connect(toggleReport)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.Q then
		toggleBook()
	elseif input.KeyCode == Enum.KeyCode.R then
		toggleReport()
	end
end)

---------------------------------------------------------------------
-- Avisos personales
---------------------------------------------------------------------
local toast = label(gui, {
	Size = UDim2.new(0, 480, 0, 34),
	Position = UDim2.new(0.5, -240, 1, -190),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
	Font = Enum.Font.Gotham,
	Visible = false,
})
corner(toast, 8)
local toastToken = 0
Remotes.Notify.OnClientEvent:Connect(function(text)
	toastToken = toastToken + 1
	local myToken = toastToken
	toast.Text = text
	toast.Visible = true
	task.delay(2.5, function()
		if toastToken == myToken then
			toast.Visible = false
		end
	end)
end)

---------------------------------------------------------------------
-- Susto: pantalla oscura con el ojo de Mr. Bag (corto, sin sangre)
---------------------------------------------------------------------
local scare = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(5, 5, 8),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 50,
}, gui)
local eye = make("Frame", {
	Size = UDim2.new(0, 220, 0, 220),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	BackgroundColor3 = Color3.fromRGB(235, 235, 225),
	ZIndex = 51,
}, scare)
corner(eye, 110)
local pupil = make("Frame", {
	Size = UDim2.new(0, 70, 0, 70),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	BackgroundColor3 = Color3.fromRGB(15, 15, 15),
	ZIndex = 52,
}, eye)
corner(pupil, 35)

Remotes.Scare.OnClientEvent:Connect(function()
	scare.Visible = true
	scare.BackgroundTransparency = 0
	eye.Size = UDim2.new(0, 60, 0, 60)
	TweenService:Create(eye, TweenInfo.new(0.25, Enum.EasingStyle.Back), {Size = UDim2.new(0, 260, 0, 260)}):Play()
	task.wait(1.1)
	TweenService:Create(scare, TweenInfo.new(0.4), {BackgroundTransparency = 1}):Play()
	task.wait(0.4)
	scare.Visible = false
end)

---------------------------------------------------------------------
-- Estado del juego que manda el servidor
---------------------------------------------------------------------
Remotes.State.OnClientEvent:Connect(function(state)
	clockLabel.Text = (state.Clock ~= "" and state.Clock) or "--:--"
	strikesLabel.Text = "Mistakes " .. state.Strikes .. "/" .. state.MaxStrikes
	coinsLabel.Text = "Coins " .. state.Coins
	messageLabel.Text = state.Message or ""

	local inNight = state.Phase == "Night"
	bookButton.Visible = inNight
	reportButton.Visible = inNight
	if not inNight then
		book.Visible = false
		report.Visible = false
	end

	if inNight and state.Customer then
		panel.Visible = true
		customerLine.Text = state.Customer.Line
	else
		panel.Visible = false
	end

	local held = state.Held and state.Held[tostring(player.UserId)]
	holdingLabel.Text = "Holding: " .. (held or "nothing")
end)
]====]

-- 1. Limpiar lo que haya creado una corrida anterior
local function removeIf(parent, name)
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end
removeIf(workspace, "Store")
removeIf(workspace, "Street")
removeIf(ReplicatedStorage, "Shared")
removeIf(ReplicatedStorage, "Remotes")
removeIf(ServerScriptService, "Modules")
removeIf(ServerScriptService, "GameManager")
removeIf(StarterPlayer.StarterPlayerScripts, "UIController")

-- 2. Ayudante para crear piezas
local function part(parent, name, size, pos, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Position = pos
	p.Color = color
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

local function surfaceText(p, face, text, bg, fg)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 50
	sg.Parent = p
	local l = Instance.new("TextLabel")
	l.Name = "Label"
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundColor3 = bg
	l.TextColor3 = fg
	l.Font = Enum.Font.GothamBold
	l.TextScaled = true
	l.Text = text
	l.Parent = sg
	return l
end

local WALL = Color3.fromRGB(214, 190, 150)
local WOOD = Color3.fromRGB(120, 80, 50)
local METAL = Color3.fromRGB(90, 95, 100)

-- 3. La tienda
local store = Instance.new("Model")
store.Name = "Store"
store.Parent = workspace

part(store, "Floor", Vector3.new(24, 1, 19), Vector3.new(0, -0.5, 1), Color3.fromRGB(170, 160, 150), {Material = Enum.Material.Slate})
part(store, "Roof", Vector3.new(26, 1, 21), Vector3.new(0, 10.5, 1), Color3.fromRGB(150, 60, 50))
part(store, "BackWall", Vector3.new(24, 10, 1), Vector3.new(0, 5, 10.5), WALL)
part(store, "LeftWall", Vector3.new(1, 10, 20), Vector3.new(-12.5, 5, 1), WALL)
part(store, "RightWall", Vector3.new(1, 10, 20), Vector3.new(12.5, 5, 1), WALL)
-- Pared del frente con la ventanilla (hueco de x -3 a 3, y de 3 a 7)
part(store, "FrontLeft", Vector3.new(9, 10, 1), Vector3.new(-7.5, 5, -8), WALL)
part(store, "FrontRight", Vector3.new(9, 10, 1), Vector3.new(7.5, 5, -8), WALL)
part(store, "FrontBottom", Vector3.new(6, 3, 1), Vector3.new(0, 1.5, -8), WALL)
part(store, "FrontTop", Vector3.new(6, 3, 1), Vector3.new(0, 8.5, -8), WALL)

-- Rotulo de la tienda
local sign = part(store, "Sign", Vector3.new(10, 2, 0.3), Vector3.new(0, 11.8, -8.6), Color3.fromRGB(30, 90, 60))
surfaceText(sign, Enum.NormalId.Front, "TIENDITA DOÑA LICHA", Color3.fromRGB(30, 90, 60), Color3.fromRGB(250, 230, 160))

-- La reja (barrotes)
local bars = Instance.new("Model")
bars.Name = "Bars"
bars.Parent = store
for i = 0, 5 do
	part(bars, "Bar", Vector3.new(0.15, 4, 0.15), Vector3.new(-2.5 + i, 5, -8.45), METAL, {Material = Enum.Material.Metal})
end
part(bars, "BarTop", Vector3.new(6, 0.15, 0.15), Vector3.new(0, 6.9, -8.45), METAL, {Material = Enum.Material.Metal})

-- La cortina metalica (empieza arriba)
part(store, "Shutter", Vector3.new(6.4, 4.2, 0.2), Vector3.new(0, 9.1, -8.7), Color3.fromRGB(120, 125, 130), {Material = Enum.Material.CorrodedMetal})

-- Mostrador y cuaderno
part(store, "Counter", Vector3.new(8, 3, 2), Vector3.new(0, 1.5, -6.5), WOOD, {Material = Enum.Material.Wood})
part(store, "TabBookProp", Vector3.new(1.2, 0.15, 1.6), Vector3.new(2.5, 3.08, -6.5), Color3.fromRGB(230, 200, 110))

-- Repisas
local shelves = Instance.new("Model")
shelves.Name = "Shelves"
shelves.Parent = store
for _, y in ipairs({2, 4, 6}) do
	part(shelves, "Shelf", Vector3.new(20, 0.3, 1.6), Vector3.new(0, y, 9.2), WOOD, {Material = Enum.Material.Wood})
end

-- Productos (los nombres tienen que coincidir con Config.Products)
local products = Instance.new("Folder")
products.Name = "Products"
products.Parent = store
local PRODUCT_SPOTS = {
	{"BubbleSoda", Vector3.new(0.8, 1.4, 0.8), Vector3.new(-8, 2.85, 9.2), Color3.fromRGB(200, 40, 40), "Bubble Soda"},
	{"SweetBread", Vector3.new(1.6, 0.9, 1.2), Vector3.new(-4, 2.6, 9.2), Color3.fromRGB(222, 170, 110), "Sweet Bread"},
	{"Eggs", Vector3.new(1.6, 0.7, 1.2), Vector3.new(0, 2.5, 9.2), Color3.fromRGB(245, 240, 225), "Eggs"},
	{"CrujisChips", Vector3.new(1.2, 1.4, 0.5), Vector3.new(4, 2.85, 9.2), Color3.fromRGB(240, 200, 40), "Crujis Chips"},
	{"ChapincitasCookies", Vector3.new(1.4, 1, 0.6), Vector3.new(-6, 4.65, 9.2), Color3.fromRGB(140, 90, 50), "Chapincitas Cookies"},
	{"Milk", Vector3.new(0.9, 1.5, 0.9), Vector3.new(2, 4.9, 9.2), Color3.fromRGB(170, 210, 240), "Milk"},
}
for _, spot in ipairs(PRODUCT_SPOTS) do
	local p = part(products, spot[1], spot[2], spot[3], spot[4])
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 120, 0, 24)
	bb.StudsOffset = Vector3.new(0, 1.3, 0)
	bb.MaxDistance = 18
	bb.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.TextColor3 = Color3.fromRGB(255, 255, 255)
	l.TextStrokeTransparency = 0.3
	l.Font = Enum.Font.GothamBold
	l.TextScaled = true
	l.Text = spot[5]
	l.Parent = bb
end

-- Refri de vidrio con gaseosas
part(store, "Fridge", Vector3.new(2.4, 7, 2.6), Vector3.new(10.6, 3.5, 6), Color3.fromRGB(200, 230, 255), {Material = Enum.Material.Glass, Transparency = 0.6, CanCollide = true})
for i = 0, 2 do
	for j = 0, 1 do
		part(store, "FridgeSoda", Vector3.new(0.45, 0.9, 0.45), Vector3.new(10.4, 1 + i * 2, 5.4 + j * 1.1), Color3.fromRGB(200, 40, 40), {CanCollide = false})
	end
end

-- Calendario y foto en la pared izquierda (miran hacia +X)
local calendar = part(store, "Calendar", Vector3.new(0.2, 2.5, 2), Vector3.new(-11.9, 6, 0), Color3.fromRGB(255, 255, 255))
surfaceText(calendar, Enum.NormalId.Right, "DECEMBER", Color3.fromRGB(255, 255, 255), Color3.fromRGB(180, 30, 30))
local photo = part(store, "Photo", Vector3.new(0.2, 2, 1.6), Vector3.new(-11.9, 6, 4), Color3.fromRGB(90, 60, 40))
surfaceText(photo, Enum.NormalId.Right, "Doña Licha :)", Color3.fromRGB(240, 225, 190), Color3.fromRGB(60, 40, 30))

-- Lampara fluorescente
local lamp = part(store, "Lamp", Vector3.new(6, 0.3, 0.6), Vector3.new(0, 9.8, 0), Color3.fromRGB(255, 250, 230), {Material = Enum.Material.Neon, CanCollide = false})
local light = Instance.new("PointLight")
light.Range = 28
light.Brightness = 1.6
light.Color = Color3.fromRGB(255, 240, 210)
light.Parent = lamp

-- Lugar donde aparecen los jugadores
part(store, "SpawnPad", Vector3.new(4, 0.1, 4), Vector3.new(0, 0.05, 4), Color3.fromRGB(150, 140, 130))
local spawn = Instance.new("SpawnLocation")
spawn.Name = "Spawn"
spawn.Size = Vector3.new(4, 0.2, 4)
spawn.Position = Vector3.new(0, 0.1, 4)
spawn.Anchored = true
spawn.Transparency = 1
spawn.CanCollide = false
spawn.Neutral = true
spawn.Parent = store

-- Marcadores invisibles para el camino de los clientes
local markers = Instance.new("Folder")
markers.Name = "Markers"
markers.Parent = store
local function marker(name, pos)
	part(markers, name, Vector3.new(1, 1, 1), pos, Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false})
end
marker("CustomerSpawn", Vector3.new(-60, 0.2, -13))
marker("CustomerSpot", Vector3.new(0, 0.2, -11))
marker("CustomerExit", Vector3.new(60, 0.2, -13))

-- 4. La calle
local street = Instance.new("Model")
street.Name = "Street"
street.Parent = workspace
part(street, "Road", Vector3.new(220, 1, 40), Vector3.new(0, -0.7, -30), Color3.fromRGB(45, 45, 50), {Material = Enum.Material.Asphalt})
part(street, "Sidewalk", Vector3.new(220, 0.4, 6), Vector3.new(0, 0, -11.5), Color3.fromRGB(150, 150, 150), {Material = Enum.Material.Concrete})
part(street, "SidewalkBack", Vector3.new(220, 0.4, 30), Vector3.new(0, -0.3, 13), Color3.fromRGB(110, 120, 100), {Material = Enum.Material.Grass})
-- Poste de luz
part(street, "LampPole", Vector3.new(0.5, 12, 0.5), Vector3.new(-14, 6, -14), METAL)
local streetLamp = part(street, "LampHead", Vector3.new(2, 0.4, 1), Vector3.new(-13.2, 12, -14), Color3.fromRGB(255, 220, 150), {Material = Enum.Material.Neon})
local sl = Instance.new("SpotLight")
sl.Face = Enum.NormalId.Bottom
sl.Range = 22
sl.Angle = 70
sl.Brightness = 3
sl.Color = Color3.fromRGB(255, 210, 140)
sl.Parent = streetLamp
-- Casas al otro lado de la calle
local HOUSE_COLORS = {
	Color3.fromRGB(70, 130, 180), Color3.fromRGB(200, 120, 60), Color3.fromRGB(120, 170, 110),
	Color3.fromRGB(190, 90, 120), Color3.fromRGB(230, 200, 90), Color3.fromRGB(140, 110, 170),
}
for i = 1, 6 do
	local x = -75 + (i - 1) * 30
	part(street, "House", Vector3.new(22, 12, 14), Vector3.new(x, 6, -58), HOUSE_COLORS[i])
	part(street, "Door", Vector3.new(3, 6, 0.3), Vector3.new(x, 3, -50.9), Color3.fromRGB(60, 40, 30))
	part(street, "Window", Vector3.new(3, 2.5, 0.3), Vector3.new(x + 6, 7, -50.9), Color3.fromRGB(255, 220, 140), {Material = Enum.Material.Neon})
end

-- 5. Noche
Lighting.ClockTime = 0
Lighting.Brightness = 1
Lighting.Ambient = Color3.fromRGB(45, 45, 60)
Lighting.OutdoorAmbient = Color3.fromRGB(40, 45, 70)
Lighting.FogColor = Color3.fromRGB(15, 18, 30)
Lighting.FogEnd = 180

-- 6. Carpetas, RemoteEvents y scripts
local shared = Instance.new("Folder")
shared.Name = "Shared"
shared.Parent = ReplicatedStorage

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage
for _, name in ipairs({"State", "Decision", "ReportAnomaly", "Notify", "Scare"}) do
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
end

local modules = Instance.new("Folder")
modules.Name = "Modules"
modules.Parent = ServerScriptService

local function makeScript(className, name, parent, source)
	if not source then
		return nil
	end
	local s = Instance.new(className)
	s.Name = name
	s.Source = source
	s.Parent = parent
	return s
end

makeScript("ModuleScript", "Config", shared, SOURCES.Config)
makeScript("ModuleScript", "StoreService", modules, SOURCES.StoreService)
makeScript("ModuleScript", "CustomerService", modules, SOURCES.CustomerService)
makeScript("ModuleScript", "AnomalyService", modules, SOURCES.AnomalyService)
makeScript("Script", "GameManager", ServerScriptService, SOURCES.GameManager)
makeScript("LocalScript", "UIController", StarterPlayer.StarterPlayerScripts, SOURCES.UIController)

if SOURCES.GameManager then
	print("Don't Trust the Neighbors: prototype installed. Press Play to test.")
else
	print("Don't Trust the Neighbors: map, folders and RemoteEvents created. Now add the 6 scripts by hand.")
end
