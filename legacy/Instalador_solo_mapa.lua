-- INSTALADOR SOLO DEL MAPA de "Don't Trust the Neighbors" (plan B)
-- Como usarlo: en Roblox Studio abre View > Command Bar, pega TODO este archivo y presiona Enter.
-- Construye la tienda, la calle, las carpetas y los RemoteEvents. Los 6 scripts se agregan a mano.
-- Se puede correr otra vez: borra lo que creo antes y lo vuelve a hacer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local Lighting = game:GetService("Lighting")

local SOURCES = {}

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
