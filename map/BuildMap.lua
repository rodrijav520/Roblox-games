-- BuildMap: arma la tienda, la calle y la luz de noche en Workspace/Lighting.
-- Los scripts y RemoteEvents los pone Rojo (o sync.js); este archivo solo toca el mapa.
-- Se corre desde la Command Bar de Studio o por el MCP. Se puede repetir.

local Lighting = game:GetService("Lighting")

local function removeIf(parent, name)
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end
removeIf(workspace, "Store")
removeIf(workspace, "Street")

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

local function folder(parent, name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function surfaceText(p, face, text, bg, fg, font)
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
	l.Font = font or Enum.Font.GothamBold
	l.TextScaled = true
	l.TextWrapped = true
	l.Text = text
	l.Parent = sg
	return l
end

local function zone(parent, name, size, pos)
	return part(parent, name, size, pos, Color3.new(0, 1, 0), {Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false})
end

local WALL = Color3.fromRGB(214, 190, 150)
local WOOD = Color3.fromRGB(120, 80, 50)
local METAL = Color3.fromRGB(90, 95, 100)
local ICE = Color3.fromRGB(150, 175, 195)

-- La tienda: interior x de -12 a 12, z de -7.5 a 10
local store = model(workspace, "Store")

part(store, "Floor", Vector3.new(24, 1, 19), Vector3.new(0, -0.5, 1), Color3.fromRGB(170, 160, 150), {Material = Enum.Material.Slate})
part(store, "Roof", Vector3.new(26, 1, 21), Vector3.new(0, 10.5, 1), Color3.fromRGB(150, 60, 50))
part(store, "BackWall", Vector3.new(24, 10, 1), Vector3.new(0, 5, 10.5), WALL)
-- Pared izquierda con la puerta de la bodega (hueco z 5.5 a 9)
part(store, "LeftWallFront", Vector3.new(1, 10, 14.5), Vector3.new(-12.5, 5, -1.75), WALL)
part(store, "LeftWallBack", Vector3.new(1, 10, 2), Vector3.new(-12.5, 5, 10), WALL)
part(store, "LeftLintel", Vector3.new(1, 3, 3.5), Vector3.new(-12.5, 8.5, 7.25), WALL)
-- Pared derecha con la puerta del cuarto frio (hueco z -4 a -0.5)
part(store, "RightWallFront", Vector3.new(1, 10, 5), Vector3.new(12.5, 5, -6.5), WALL)
part(store, "RightWallBack", Vector3.new(1, 10, 11.5), Vector3.new(12.5, 5, 5.25), WALL)
part(store, "RightLintel", Vector3.new(1, 3, 3.5), Vector3.new(12.5, 8.5, -2.25), WALL)
-- Pared del frente con la ventanilla (hueco x -3 a 3, y 3 a 7)
part(store, "FrontLeft", Vector3.new(9, 10, 1), Vector3.new(-7.5, 5, -8), WALL)
part(store, "FrontRight", Vector3.new(9, 10, 1), Vector3.new(7.5, 5, -8), WALL)
part(store, "FrontBottom", Vector3.new(6, 3, 1), Vector3.new(0, 1.5, -8), WALL)
part(store, "FrontTop", Vector3.new(6, 3, 1), Vector3.new(0, 8.5, -8), WALL)

local sign = part(store, "Sign", Vector3.new(10, 2, 0.3), Vector3.new(0, 11.8, -8.6), Color3.fromRGB(30, 90, 60))
surfaceText(sign, Enum.NormalId.Front, "TIENDITA DOÑA LICHA", Color3.fromRGB(30, 90, 60), Color3.fromRGB(250, 230, 160))

local bars = model(store, "Bars")
for i = 0, 5 do
	part(bars, "Bar", Vector3.new(0.15, 4, 0.15), Vector3.new(-2.5 + i, 5, -8.45), METAL, {Material = Enum.Material.Metal})
end
part(bars, "BarTop", Vector3.new(6, 0.15, 0.15), Vector3.new(0, 6.9, -8.45), METAL, {Material = Enum.Material.Metal})

part(store, "Shutter", Vector3.new(6.4, 4.2, 0.2), Vector3.new(0, 9.1, -8.7), Color3.fromRGB(120, 125, 130), {Material = Enum.Material.CorrodedMetal})

-- Mostrador, cuaderno, caja registradora, gato de la suerte y nota
part(store, "Counter", Vector3.new(8, 3, 2), Vector3.new(0, 1.5, -6.5), WOOD, {Material = Enum.Material.Wood})
part(store, "TabBookProp", Vector3.new(1.2, 0.15, 1.6), Vector3.new(2.5, 3.08, -6.5), Color3.fromRGB(230, 200, 110))
local register = model(store, "Register")
part(register, "Body", Vector3.new(1.4, 0.9, 1.1), Vector3.new(-2.8, 3.45, -6.5), Color3.fromRGB(60, 60, 65))
part(register, "Drawer", Vector3.new(1.2, 0.3, 0.9), Vector3.new(-2.8, 3.12, -6.45), Color3.fromRGB(80, 80, 85))
local luckyCat = model(store, "LuckyCat")
part(luckyCat, "Body", Vector3.new(0.6, 0.7, 0.5), Vector3.new(3.6, 3.35, -6.0), Color3.fromRGB(250, 245, 235))
part(luckyCat, "Face", Vector3.new(0.4, 0.15, 0.05), Vector3.new(3.6, 3.45, -5.73), Color3.fromRGB(220, 60, 60))
part(luckyCat, "Paw", Vector3.new(0.18, 0.35, 0.18), Vector3.new(3.85, 3.75, -5.85), Color3.fromRGB(250, 245, 235))
luckyCat.PrimaryPart = luckyCat.Body
part(store, "Note", Vector3.new(0.9, 0.06, 1.1), Vector3.new(-1.1, 3.03, -6.3), Color3.fromRGB(250, 248, 235), {Transparency = 1})

-- Repisas (la de arriba se puede torcer)
local shelves = model(store, "Shelves")
part(shelves, "ShelfLow", Vector3.new(20, 0.3, 1.6), Vector3.new(0, 2, 9.2), WOOD, {Material = Enum.Material.Wood})
part(shelves, "ShelfMid", Vector3.new(20, 0.3, 1.6), Vector3.new(0, 4, 9.2), WOOD, {Material = Enum.Material.Wood})
part(shelves, "ShelfTop", Vector3.new(20, 0.3, 1.6), Vector3.new(0, 6, 9.2), WOOD, {Material = Enum.Material.Wood})

-- Productos (los nombres tienen que coincidir con Config.Products)
local products = folder(store, "Products")
local PRODUCT_SPOTS = {
	{"BubbleSoda", Vector3.new(0.8, 1.4, 0.8), Vector3.new(-8, 2.85, 9.2), Color3.fromRGB(200, 40, 40), "Bubble Soda"},
	{"SweetBread", Vector3.new(1.6, 0.9, 1.2), Vector3.new(-4, 2.6, 9.2), Color3.fromRGB(222, 170, 110), "Sweet Bread"},
	{"Eggs", Vector3.new(1.6, 0.7, 1.2), Vector3.new(0, 2.5, 9.2), Color3.fromRGB(245, 240, 225), "Eggs"},
	{"CrujisChips", Vector3.new(1.2, 1.4, 0.5), Vector3.new(4, 2.85, 9.2), Color3.fromRGB(240, 200, 40), "Crujis Chips"},
	{"Tortillas", Vector3.new(1.4, 0.5, 1.4), Vector3.new(8, 2.4, 9.2), Color3.fromRGB(235, 215, 160), "Tortillas"},
	{"ChapincitasCookies", Vector3.new(1.4, 1, 0.6), Vector3.new(-6, 4.65, 9.2), Color3.fromRGB(140, 90, 50), "Chapincitas Cookies"},
	{"Coffee", Vector3.new(1, 1.3, 0.7), Vector3.new(-2, 4.8, 9.2), Color3.fromRGB(90, 50, 30), "Volcancito Coffee"},
	{"Milk", Vector3.new(0.9, 1.5, 0.9), Vector3.new(2, 4.9, 9.2), Color3.fromRGB(170, 210, 240), "Milk"},
	{"Beans", Vector3.new(1.2, 1, 0.8), Vector3.new(6, 4.65, 9.2), Color3.fromRGB(50, 30, 30), "Frijolitos Beans"},
}
for _, spot in ipairs(PRODUCT_SPOTS) do
	local p = part(products, spot[1], spot[2], spot[3], spot[4])
	local bb = Instance.new("BillboardGui")
	bb.Name = "Tag"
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

-- Pared izquierda: tabla de precios, calendario, foto y veladora (miran hacia +X)
local board = part(store, "PriceBoard", Vector3.new(0.2, 3, 3), Vector3.new(-11.9, 6, -4.5), Color3.fromRGB(30, 35, 30))
surfaceText(board, Enum.NormalId.Right, "Sweet Bread  Q1.00\nEggs  Q2.50\nMilk  Q8.00", Color3.fromRGB(30, 35, 30), Color3.fromRGB(240, 240, 220), Enum.Font.Gotham)
local calendar = part(store, "Calendar", Vector3.new(0.2, 2.5, 2), Vector3.new(-11.9, 6, 0), Color3.fromRGB(255, 255, 255))
surfaceText(calendar, Enum.NormalId.Right, "DECEMBER", Color3.fromRGB(255, 255, 255), Color3.fromRGB(180, 30, 30))
local photo = part(store, "Photo", Vector3.new(0.2, 2, 1.6), Vector3.new(-11.9, 6.2, 3.4), Color3.fromRGB(90, 60, 40))
surfaceText(photo, Enum.NormalId.Right, "Doña Licha :)", Color3.fromRGB(240, 225, 190), Color3.fromRGB(60, 40, 30))
part(store, "CandleShelf", Vector3.new(0.8, 0.15, 1.2), Vector3.new(-11.6, 4.6, 3.4), WOOD)
part(store, "Candle", Vector3.new(0.3, 0.7, 0.3), Vector3.new(-11.6, 5.03, 3.4), Color3.fromRGB(245, 240, 225))

-- Pared del fondo: reloj y cartel (miran hacia -Z)
local clock = part(store, "WallClock", Vector3.new(1.8, 1.8, 0.2), Vector3.new(-6, 8, 9.9), Color3.fromRGB(250, 250, 245))
surfaceText(clock, Enum.NormalId.Front, "10:00", Color3.fromRGB(250, 250, 245), Color3.fromRGB(30, 30, 30))
local poster = part(store, "Poster", Vector3.new(3, 2, 0.1), Vector3.new(5, 8, 9.95), Color3.fromRGB(200, 40, 40))
surfaceText(poster, Enum.NormalId.Front, "BUBBLE SODA\nFeel the bubbles!", Color3.fromRGB(200, 40, 40), Color3.fromRGB(255, 240, 200))
local radio = model(store, "Radio")
part(radio, "Body", Vector3.new(1.4, 0.8, 0.6), Vector3.new(8, 6.55, 9.2), Color3.fromRGB(110, 70, 45))
part(radio, "Dial", Vector3.new(0.6, 0.3, 0.05), Vector3.new(7.8, 6.6, 8.88), Color3.fromRGB(60, 60, 50))

-- Pared derecha: telefono (mira hacia -X)
local phone = model(store, "Phone")
part(phone, "Base", Vector3.new(0.3, 1, 0.6), Vector3.new(12, 5, 2.6), Color3.fromRGB(30, 30, 30))
part(phone, "Receiver", Vector3.new(0.3, 1.1, 0.3), Vector3.new(11.8, 5.1, 2.2), Color3.fromRGB(30, 30, 30))

-- Pared del frente por dentro: gancho
part(store, "Hook", Vector3.new(0.15, 0.4, 0.15), Vector3.new(5.5, 7.6, -7.4), METAL)

-- Rincones: planta, silla, escoba y maquina de chicles
local plant = model(store, "Plant")
part(plant, "Pot", Vector3.new(1.2, 1.2, 1.2), Vector3.new(-10.6, 0.6, -6.4), Color3.fromRGB(170, 90, 60))
part(plant, "Leaves", Vector3.new(1.8, 2, 1.8), Vector3.new(-10.6, 2.2, -6.4), Color3.fromRGB(60, 140, 60), {CanCollide = false})
local chair = model(store, "Chair")
part(chair, "Seat", Vector3.new(1.6, 0.3, 1.6), Vector3.new(6, 1.6, -4), WOOD)
part(chair, "Back", Vector3.new(1.6, 1.8, 0.25), Vector3.new(6, 2.6, -3.3), WOOD)
part(chair, "Legs", Vector3.new(1.4, 1.45, 1.4), Vector3.new(6, 0.72, -4), WOOD, {Transparency = 0.6})
chair.PrimaryPart = chair.Seat
local broom = model(store, "Broom")
part(broom, "Stick", Vector3.new(0.2, 5, 0.2), Vector3.new(-11.3, 2.6, 8.6), Color3.fromRGB(180, 140, 80))
part(broom, "Head", Vector3.new(1.2, 0.8, 0.4), Vector3.new(-11.3, 0.4, 8.6), Color3.fromRGB(200, 170, 70))
broom.PrimaryPart = broom.Stick
local gum = model(store, "GumMachine")
part(gum, "Stand", Vector3.new(0.6, 2.6, 0.6), Vector3.new(-10.6, 1.3, -3), Color3.fromRGB(180, 30, 30))
part(gum, "Glass", Vector3.new(1.6, 1.6, 1.6), Vector3.new(-10.6, 3.4, -3), Color3.fromRGB(220, 240, 255), {Shape = Enum.PartType.Ball, Material = Enum.Material.Glass, Transparency = 0.7, CanCollide = false})
local balls = folder(gum, "Balls")
local BALL_COLORS = {Color3.fromRGB(240, 80, 80), Color3.fromRGB(80, 180, 240), Color3.fromRGB(250, 210, 60), Color3.fromRGB(110, 210, 110), Color3.fromRGB(240, 140, 200)}
for i = 1, 5 do
	local a = (i / 5) * math.pi * 2
	part(balls, "Ball", Vector3.new(0.45, 0.45, 0.45), Vector3.new(-10.6 + math.cos(a) * 0.4, 3.2, -3 + math.sin(a) * 0.4), BALL_COLORS[i], {Shape = Enum.PartType.Ball, CanCollide = false})
end

-- Lampara fluorescente
local lamp = part(store, "Lamp", Vector3.new(6, 0.3, 0.6), Vector3.new(0, 9.8, 0), Color3.fromRGB(255, 250, 230), {Material = Enum.Material.Neon, CanCollide = false})
local light = Instance.new("PointLight")
light.Range = 28
light.Brightness = 1.6
light.Color = Color3.fromRGB(255, 240, 210)
light.Parent = lamp

-- Cuartos con puerta: la bodega (izquierda) y el cuarto frio (derecha)
local rooms = folder(store, "Rooms")

local function door(parent, pos, color)
	local d = part(parent, "Door", Vector3.new(0.4, 7, 3.5), pos, color, {Material = Enum.Material.WoodPlanks})
	d:SetAttribute("Open", true)
	return d
end

local bodega = folder(rooms, "Bodega")
part(bodega, "Floor", Vector3.new(11, 1, 10), Vector3.new(-17.5, -0.5, 7), Color3.fromRGB(120, 110, 100), {Material = Enum.Material.Concrete})
part(bodega, "Roof", Vector3.new(11, 1, 10), Vector3.new(-17.5, 10.5, 7), Color3.fromRGB(150, 60, 50))
part(bodega, "WallFar", Vector3.new(1, 10, 10), Vector3.new(-22.5, 5, 7), WALL)
part(bodega, "WallFront", Vector3.new(10, 10, 1), Vector3.new(-17.5, 5, 2.5), WALL)
part(bodega, "WallBack", Vector3.new(10, 10, 1), Vector3.new(-17.5, 5, 11.5), WALL)
for i, pos in ipairs({Vector3.new(-20.5, 1, 9.5), Vector3.new(-18.5, 1, 9.8), Vector3.new(-20.6, 3, 9.6), Vector3.new(-21, 1, 5)}) do
	part(bodega, "Box" .. i, Vector3.new(2, 2, 2), pos, Color3.fromRGB(170, 130, 80), {Material = Enum.Material.Cardboard})
end
local bodegaLamp = part(bodega, "Bulb", Vector3.new(0.6, 0.6, 0.6), Vector3.new(-17.5, 9.6, 7), Color3.fromRGB(255, 230, 170), {Material = Enum.Material.Neon, CanCollide = false, Shape = Enum.PartType.Ball})
local bl = Instance.new("PointLight")
bl.Range = 14
bl.Brightness = 0.9
bl.Color = Color3.fromRGB(255, 210, 150)
bl.Parent = bodegaLamp
door(bodega, Vector3.new(-12.5, 3.5, 7.25), Color3.fromRGB(110, 75, 50))
zone(bodega, "Zone", Vector3.new(9, 10, 8), Vector3.new(-17.5, 5, 7))
part(bodega, "DoorPoint", Vector3.new(1, 1, 1), Vector3.new(-12.5, 0.5, 7.25), Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false})

local cooler = folder(rooms, "Cooler")
part(cooler, "Floor", Vector3.new(11, 1, 10), Vector3.new(17.5, -0.5, -2.5), Color3.fromRGB(120, 140, 155), {Material = Enum.Material.Concrete})
part(cooler, "Roof", Vector3.new(11, 1, 10), Vector3.new(17.5, 10.5, -2.5), Color3.fromRGB(150, 60, 50))
part(cooler, "WallFar", Vector3.new(1, 10, 10), Vector3.new(22.5, 5, -2.5), ICE)
part(cooler, "WallFront", Vector3.new(10, 10, 1), Vector3.new(17.5, 5, -7), ICE)
part(cooler, "WallBack", Vector3.new(10, 10, 1), Vector3.new(17.5, 5, 2), ICE)
part(cooler, "ColdShelf", Vector3.new(1.6, 6, 7), Vector3.new(21.2, 3, -2.5), Color3.fromRGB(160, 170, 180), {Material = Enum.Material.DiamondPlate})
for i = 0, 2 do
	part(cooler, "Crate" .. i, Vector3.new(1.4, 1, 1.4), Vector3.new(21.2, 1.6 + i * 2, -4.5 + i * 2), Color3.fromRGB(60, 120, 200), {Material = Enum.Material.Plastic})
end
local coolerLamp = part(cooler, "Bulb", Vector3.new(3, 0.2, 0.5), Vector3.new(17.5, 9.8, -2.5), Color3.fromRGB(200, 230, 255), {Material = Enum.Material.Neon, CanCollide = false})
local cl = Instance.new("PointLight")
cl.Range = 14
cl.Brightness = 0.6
cl.Color = Color3.fromRGB(170, 210, 255)
cl.Parent = coolerLamp
door(cooler, Vector3.new(12.5, 3.5, -2.25), Color3.fromRGB(200, 205, 210))
zone(cooler, "Zone", Vector3.new(9, 10, 8), Vector3.new(17.5, 5, -2.5))
part(cooler, "DoorPoint", Vector3.new(1, 1, 1), Vector3.new(12.5, 0.5, -2.25), Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false})

local zones = folder(store, "Zones")
zone(zones, "Shop", Vector3.new(24, 10, 17.5), Vector3.new(0, 5, 1.25))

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

-- Marcadores invisibles
local markers = folder(store, "Markers")
local function marker(name, pos)
	part(markers, name, Vector3.new(1, 1, 1), pos, Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false})
end
marker("CustomerSpawn", Vector3.new(-60, 0.2, -13))
marker("CustomerSpot", Vector3.new(0, 0.2, -11))
marker("CustomerExit", Vector3.new(60, 0.2, -13))
marker("BagEntry", Vector3.new(-9, 0, -5.5))
marker("Limbo", Vector3.new(0, 300, 0))

-- La calle
local street = model(workspace, "Street")
part(street, "Road", Vector3.new(220, 1, 40), Vector3.new(0, -0.7, -30), Color3.fromRGB(45, 45, 50), {Material = Enum.Material.Asphalt})
part(street, "Sidewalk", Vector3.new(220, 0.4, 6), Vector3.new(0, 0, -11.5), Color3.fromRGB(150, 150, 150), {Material = Enum.Material.Concrete})
part(street, "SidewalkBack", Vector3.new(220, 0.4, 30), Vector3.new(0, -0.3, 13), Color3.fromRGB(110, 120, 100), {Material = Enum.Material.Grass})
part(street, "LampPole", Vector3.new(0.5, 12, 0.5), Vector3.new(-14, 6, -14), METAL)
local streetLamp = part(street, "LampHead", Vector3.new(2, 0.4, 1), Vector3.new(-13.2, 12, -14), Color3.fromRGB(255, 220, 150), {Material = Enum.Material.Neon})
local sl = Instance.new("SpotLight")
sl.Face = Enum.NormalId.Bottom
sl.Range = 22
sl.Angle = 70
sl.Brightness = 3
sl.Color = Color3.fromRGB(255, 210, 140)
sl.Parent = streetLamp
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

-- Canelo, el perro de la tienda, echado en la banqueta
local canelo = model(street, "Canelo")
local CANELO = Color3.fromRGB(190, 110, 50)
part(canelo, "Body", Vector3.new(1.2, 1, 2.2), Vector3.new(-6.5, 0.7, -12.4), CANELO)
part(canelo, "Head", Vector3.new(1, 0.9, 0.9), Vector3.new(-6.5, 1.4, -13.8), CANELO)
part(canelo, "Snout", Vector3.new(0.5, 0.4, 0.4), Vector3.new(-6.5, 1.25, -14.4), Color3.fromRGB(60, 40, 30))
part(canelo, "Ears", Vector3.new(1.2, 0.4, 0.3), Vector3.new(-6.5, 1.9, -13.7), Color3.fromRGB(120, 70, 35))
part(canelo, "Tail", Vector3.new(0.2, 0.2, 1), Vector3.new(-6.5, 1.1, -11), CANELO)
canelo.PrimaryPart = canelo.Body

-- Noche
Lighting.ClockTime = 0
Lighting.Brightness = 1
Lighting.Ambient = Color3.fromRGB(45, 45, 60)
Lighting.OutdoorAmbient = Color3.fromRGB(40, 45, 70)
Lighting.FogColor = Color3.fromRGB(15, 18, 30)
Lighting.FogEnd = 180

print("BuildMap: tienda y calle listas.")
