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

-- Algunas propiedades no existen en todas las versiones (o en Lune); si fallan, se ignoran
local function set(inst, prop, value)
	pcall(function()
		inst[prop] = value
	end)
end

local function mat(name, fallback)
	local ok, m = pcall(function()
		return Enum.Material[name]
	end)
	return if ok and m then m else fallback
end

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

-- Pieza de adorno: no choca, no se puede tocar ni seleccionar con rayos
local function deco(parent, name, size, pos, color, props)
	local p = part(parent, name, size, pos, color, props)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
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
	return l, sg
end

local function zone(parent, name, size, pos)
	return part(parent, name, size, pos, Color3.new(0, 1, 0), {Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false})
end

local function pointLight(parent, range, brightness, color, shadows)
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = brightness
	l.Color = color
	l.Shadows = shadows ~= false
	l.Parent = parent
	return l
end

-- Cilindro parado (en Roblox el eje del cilindro es X)
local function upright(pos)
	return CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
end

local WALL = Color3.fromRGB(176, 162, 134)
local WOOD = Color3.fromRGB(96, 66, 44)
local METAL = Color3.fromRGB(88, 92, 98)
local SHELF = Color3.fromRGB(118, 122, 128)
local ICE = Color3.fromRGB(150, 175, 195)
local CARDBOARD = Color3.fromRGB(150, 112, 72)
local GRIME = Color3.fromRGB(40, 34, 28)

local PLASTER = mat("Plaster", Enum.Material.SmoothPlastic)
local TILES = mat("CeramicTiles", Enum.Material.Marble)

---------------------------------------------------------------------
-- La tienda: interior x de -12 a 12, z de -7.5 a 10
---------------------------------------------------------------------
local store = model(workspace, "Store")

part(store, "Floor", Vector3.new(24, 1, 19), Vector3.new(0, -0.5, 1), Color3.fromRGB(148, 143, 132), {Material = TILES})
part(store, "Roof", Vector3.new(26, 1, 21), Vector3.new(0, 10.5, 1), Color3.fromRGB(62, 58, 54), {Material = Enum.Material.Concrete})
part(store, "BackWall", Vector3.new(24, 10, 1), Vector3.new(0, 5, 10.5), WALL, {Material = PLASTER})
-- Pared izquierda con la puerta de la bodega (hueco z 5.5 a 9)
part(store, "LeftWallFront", Vector3.new(1, 10, 14.5), Vector3.new(-12.5, 5, -1.75), WALL, {Material = PLASTER})
part(store, "LeftWallBack", Vector3.new(1, 10, 2), Vector3.new(-12.5, 5, 10), WALL, {Material = PLASTER})
part(store, "LeftLintel", Vector3.new(1, 3, 3.5), Vector3.new(-12.5, 8.5, 7.25), WALL, {Material = PLASTER})
-- Pared derecha con la puerta del cuarto frio (hueco z -4 a -0.5)
part(store, "RightWallFront", Vector3.new(1, 10, 5), Vector3.new(12.5, 5, -6.5), WALL, {Material = PLASTER})
part(store, "RightWallBack", Vector3.new(1, 10, 11.5), Vector3.new(12.5, 5, 5.25), WALL, {Material = PLASTER})
part(store, "RightLintel", Vector3.new(1, 3, 3.5), Vector3.new(12.5, 8.5, -2.25), WALL, {Material = PLASTER})
-- Pared del frente con la ventanilla (hueco x -3 a 3, y 3 a 7)
part(store, "FrontLeft", Vector3.new(9, 10, 1), Vector3.new(-7.5, 5, -8), WALL, {Material = PLASTER})
part(store, "FrontRight", Vector3.new(9, 10, 1), Vector3.new(7.5, 5, -8), WALL, {Material = PLASTER})
part(store, "FrontBottom", Vector3.new(6, 3, 1), Vector3.new(0, 1.5, -8), WALL, {Material = PLASTER})
part(store, "FrontTop", Vector3.new(6, 3, 1), Vector3.new(0, 8.5, -8), WALL, {Material = PLASTER})

-- Zocalo oscuro y manchas de humedad: la tienda tiene años
local wear = folder(store, "Wear")
deco(wear, "BaseboardBack", Vector3.new(24, 0.6, 0.1), Vector3.new(0, 0.3, 9.95), Color3.fromRGB(70, 60, 50))
deco(wear, "BaseboardLeft", Vector3.new(0.1, 0.6, 14.5), Vector3.new(-11.95, 0.3, -1.75), Color3.fromRGB(70, 60, 50))
deco(wear, "BaseboardRight", Vector3.new(0.1, 0.6, 11.5), Vector3.new(11.95, 0.3, 5.25), Color3.fromRGB(70, 60, 50))
deco(wear, "StainBack", Vector3.new(3.5, 2.2, 0.05), Vector3.new(-9.5, 8.6, 9.97), GRIME, {Transparency = 0.75, CastShadow = false})
deco(wear, "StainLeft", Vector3.new(0.05, 3, 2.5), Vector3.new(-11.97, 1.6, -6.2), GRIME, {Transparency = 0.8, CastShadow = false})
deco(wear, "StainRight", Vector3.new(0.05, 2.5, 3), Vector3.new(11.97, 8.4, 8.2), GRIME, {Transparency = 0.78, CastShadow = false})
deco(wear, "StainCeiling", Vector3.new(4, 0.05, 3), Vector3.new(6.5, 9.97, 5.5), GRIME, {Transparency = 0.7, CastShadow = false})
for i, spot in ipairs({Vector3.new(-3, 0.02, -2), Vector3.new(4.5, 0.02, 2.5), Vector3.new(-7, 0.02, 6), Vector3.new(1, 0.02, 7.6)}) do
	deco(wear, "FloorGrime" .. i, Vector3.new(2.2 + i * 0.3, 0.02, 1.6 + i * 0.2), spot, GRIME, {Transparency = 0.82, CastShadow = false})
end
-- Tubos y cables en el techo
for i, x in ipairs({-8, 7.5}) do
	deco(wear, "Pipe" .. i, Vector3.new(18, 0.35, 0.35), Vector3.new(x, 9.6, 1), Color3.fromRGB(80, 82, 85), {Material = Enum.Material.Metal, Shape = Enum.PartType.Cylinder, CFrame = CFrame.new(x, 9.6, 1) * CFrame.Angles(0, math.rad(90), 0)})
end
deco(wear, "Cable", Vector3.new(0.08, 0.08, 17), Vector3.new(2.2, 9.85, 1), Color3.fromRGB(25, 25, 25))
deco(wear, "LampCable", Vector3.new(0.06, 0.4, 0.06), Vector3.new(0, 9.95, 0), Color3.fromRGB(25, 25, 25))

-- Rotulo de afuera y techito sobre la ventanilla
local sign = part(store, "Sign", Vector3.new(10, 2, 0.3), Vector3.new(0, 11.8, -8.6), Color3.fromRGB(28, 60, 48))
local _, signGui = surfaceText(sign, Enum.NormalId.Front, "ALICE'S CORNER STORE", Color3.fromRGB(28, 60, 48), Color3.fromRGB(235, 220, 170))
set(signGui, "LightInfluence", 0.6)
deco(store, "Awning", Vector3.new(8, 0.25, 2.6), Vector3.new(0, 9.85, -9.8), Color3.fromRGB(35, 55, 45), {Material = Enum.Material.Fabric, CFrame = CFrame.new(0, 9.85, -9.8) * CFrame.Angles(math.rad(-12), 0, 0)})

local bars = model(store, "Bars")
for i = 0, 5 do
	part(bars, "Bar", Vector3.new(0.15, 4, 0.15), Vector3.new(-2.5 + i, 5, -8.45), METAL, {Material = Enum.Material.CorrodedMetal})
end
part(bars, "BarTop", Vector3.new(6, 0.15, 0.15), Vector3.new(0, 6.9, -8.45), METAL, {Material = Enum.Material.CorrodedMetal})

-- Vidrio sucio de la ventanilla (no estorba: no choca)
local glass = deco(store, "WindowGlass", Vector3.new(6, 4, 0.08), Vector3.new(0, 5, -7.9), Color3.fromRGB(150, 165, 150), {Material = Enum.Material.Glass, Transparency = 0.82, CastShadow = false})
glass.Reflectance = 0.08
for i, s in ipairs({{Vector3.new(1.6, 0.9, 0.02), Vector3.new(-1.8, 3.6, -7.86)}, {Vector3.new(1.1, 1.4, 0.02), Vector3.new(2.1, 6.2, -7.86)}, {Vector3.new(2.4, 0.5, 0.02), Vector3.new(0.4, 3.3, -7.86)}}) do
	deco(store, "Smudge" .. i, s[1], s[2], Color3.fromRGB(70, 65, 55), {Transparency = 0.85, CastShadow = false})
end

part(store, "Shutter", Vector3.new(6.4, 4.2, 0.2), Vector3.new(0, 9.1, -8.7), Color3.fromRGB(105, 108, 112), {Material = Enum.Material.CorrodedMetal})

-- Mostrador, cuaderno, caja registradora, gato de la suerte y nota
part(store, "Counter", Vector3.new(8, 3, 2), Vector3.new(0, 1.5, -6.5), WOOD, {Material = Enum.Material.Wood})
deco(store, "CounterTop", Vector3.new(8.2, 0.12, 2.2), Vector3.new(0, 3.0, -6.5), Color3.fromRGB(70, 62, 55), {Material = Enum.Material.Granite})
part(store, "TabBookProp", Vector3.new(1.2, 0.15, 1.6), Vector3.new(2.5, 3.13, -6.5), Color3.fromRGB(196, 170, 100), {Material = Enum.Material.Fabric})
local register = model(store, "Register")
part(register, "Body", Vector3.new(1.4, 0.9, 1.1), Vector3.new(-2.8, 3.5, -6.5), Color3.fromRGB(45, 45, 50), {Material = Enum.Material.Metal})
part(register, "Drawer", Vector3.new(1.2, 0.3, 0.9), Vector3.new(-2.8, 3.17, -6.45), Color3.fromRGB(70, 70, 75), {Material = Enum.Material.Metal})
local luckyCat = model(store, "LuckyCat")
part(luckyCat, "Body", Vector3.new(0.6, 0.7, 0.5), Vector3.new(3.6, 3.4, -6.0), Color3.fromRGB(240, 235, 222))
part(luckyCat, "Face", Vector3.new(0.4, 0.15, 0.05), Vector3.new(3.6, 3.5, -5.73), Color3.fromRGB(190, 50, 50))
part(luckyCat, "Paw", Vector3.new(0.18, 0.35, 0.18), Vector3.new(3.85, 3.8, -5.85), Color3.fromRGB(240, 235, 222))
luckyCat.PrimaryPart = luckyCat.Body
part(store, "Note", Vector3.new(0.9, 0.06, 1.1), Vector3.new(-1.1, 3.09, -6.3), Color3.fromRGB(240, 236, 220), {Transparency = 1})

-- Repisas metalicas (la de arriba se puede torcer)
local shelves = model(store, "Shelves")
part(shelves, "ShelfLow", Vector3.new(20, 0.3, 1.6), Vector3.new(0, 2, 9.2), SHELF, {Material = Enum.Material.Metal})
part(shelves, "ShelfMid", Vector3.new(20, 0.3, 1.6), Vector3.new(0, 4, 9.2), SHELF, {Material = Enum.Material.Metal})
part(shelves, "ShelfTop", Vector3.new(20, 0.3, 1.6), Vector3.new(0, 6, 9.2), SHELF, {Material = Enum.Material.Metal})
for i, x in ipairs({-10, -3.3, 3.3, 10}) do
	part(shelves, "Upright" .. i, Vector3.new(0.2, 6.4, 1.6), Vector3.new(x, 3.2, 9.2), Color3.fromRGB(70, 74, 80), {Material = Enum.Material.Metal})
end
deco(shelves, "PriceStripLow", Vector3.new(20, 0.25, 0.05), Vector3.new(0, 1.85, 8.38), Color3.fromRGB(225, 215, 160))
deco(shelves, "PriceStripMid", Vector3.new(20, 0.25, 0.05), Vector3.new(0, 3.85, 8.38), Color3.fromRGB(225, 215, 160))

-- Productos (los nombres tienen que coincidir con Config.Products)
-- Cada producto es una sola pieza: las anomalias la mueven o la esconden entera.
local products = folder(store, "Products")
local LOW, MID = 2.15, 4.15
local PRODUCT_SPOTS = {
	-- Id, tamaño, centro, color, nombre, cilindro, material
	{"BubbleSoda", Vector3.new(1.5, 0.75, 0.75), Vector3.new(-8, LOW + 0.75, 9.2), Color3.fromRGB(170, 25, 30), "Bubble Soda", true, Enum.Material.Glass},
	{"Donuts", Vector3.new(1.6, 0.55, 1.1), Vector3.new(-4, LOW + 0.275, 9.2), Color3.fromRGB(230, 170, 180), "Donuts", false, Enum.Material.Cardboard},
	{"Eggs", Vector3.new(1.6, 0.6, 1.0), Vector3.new(0, LOW + 0.3, 9.2), Color3.fromRGB(205, 195, 175), "Eggs", false, Enum.Material.Cardboard},
	{"CrunchyChips", Vector3.new(1.0, 1.4, 0.45), Vector3.new(4, LOW + 0.7, 9.2), Color3.fromRGB(235, 160, 30), "Crunchy Chips", false, Enum.Material.Foil},
	{"Bread", Vector3.new(1.6, 0.85, 0.9), Vector3.new(8, LOW + 0.425, 9.2), Color3.fromRGB(225, 205, 165), "White Bread", false, Enum.Material.Fabric},
	{"Cookies", Vector3.new(1.3, 1.0, 0.5), Vector3.new(-6, MID + 0.5, 9.2), Color3.fromRGB(45, 60, 120), "Choco Cookies", false, Enum.Material.Cardboard},
	{"Coffee", Vector3.new(1.1, 0.8, 0.8), Vector3.new(-2, MID + 0.55, 9.2), Color3.fromRGB(70, 42, 28), "Morning Coffee", true, Enum.Material.Metal},
	{"Milk", Vector3.new(0.8, 1.4, 0.8), Vector3.new(2, MID + 0.7, 9.2), Color3.fromRGB(232, 236, 240), "Milk", false, Enum.Material.SmoothPlastic},
	{"Soup", Vector3.new(0.8, 0.6, 0.6), Vector3.new(6, MID + 0.4, 9.2), Color3.fromRGB(185, 40, 35), "Tomato Soup", true, Enum.Material.Metal},
}
for _, spot in ipairs(PRODUCT_SPOTS) do
	local props = {Material = spot[7]}
	if spot[6] then
		props.Shape = Enum.PartType.Cylinder
		props.CFrame = upright(spot[3])
	end
	local p = part(products, spot[1], spot[2], spot[3], spot[4], props)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Tag"
	bb.Size = UDim2.new(0, 120, 0, 24)
	bb.StudsOffset = Vector3.new(0, 1.3, 0)
	bb.MaxDistance = 18
	set(bb, "LightInfluence", 0.4)
	bb.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.TextColor3 = Color3.fromRGB(240, 235, 220)
	l.TextStrokeTransparency = 0.3
	l.Font = Enum.Font.GothamBold
	l.TextScaled = true
	l.Text = spot[5]
	l.Parent = bb
end

-- Mercaderia de relleno en la repisa de arriba y en el piso (solo adorno)
local stock = folder(store, "Stock")
for i, x in ipairs({-9, -4, 0, 4}) do
	deco(stock, "TopBox" .. i, Vector3.new(1.2, 0.9, 1.1), Vector3.new(x, 6.6, 9.3), CARDBOARD, {Material = Enum.Material.Cardboard})
end
for i, x in ipairs({-9.5, 9.5}) do
	deco(stock, "MidCans" .. i, Vector3.new(0.9, 0.7, 0.7), Vector3.new(x, MID + 0.35, 9.2), Color3.fromRGB(60, 110, 70), {Material = Enum.Material.Metal})
end

-- Refri de vidrio con gaseosas
part(store, "Fridge", Vector3.new(2.4, 7, 2.6), Vector3.new(10.6, 3.5, 6), Color3.fromRGB(190, 215, 235), {Material = Enum.Material.Glass, Transparency = 0.6, CanCollide = true})
deco(store, "FridgeFrame", Vector3.new(2.6, 0.4, 2.8), Vector3.new(10.6, 7.2, 6), Color3.fromRGB(55, 58, 62), {Material = Enum.Material.Metal})
for i = 0, 2 do
	for j = 0, 1 do
		part(store, "FridgeSoda", Vector3.new(0.45, 0.9, 0.45), Vector3.new(10.4, 1 + i * 2, 5.4 + j * 1.1), Color3.fromRGB(170, 25, 30), {CanCollide = false})
	end
end

-- Pared izquierda: tabla de precios, calendario, foto y vela (miran hacia +X)
local board = part(store, "PriceBoard", Vector3.new(0.2, 3, 3), Vector3.new(-11.9, 6, -4.5), Color3.fromRGB(28, 32, 28))
surfaceText(board, Enum.NormalId.Right, "Donuts  $1.50\nEggs  $3.00\nMilk  $2.50", Color3.fromRGB(28, 32, 28), Color3.fromRGB(225, 225, 205), Enum.Font.Gotham)
local calendar = part(store, "Calendar", Vector3.new(0.2, 2.5, 2), Vector3.new(-11.9, 6, 0), Color3.fromRGB(235, 232, 225))
surfaceText(calendar, Enum.NormalId.Right, "DECEMBER", Color3.fromRGB(235, 232, 225), Color3.fromRGB(160, 30, 30))
local photo = part(store, "Photo", Vector3.new(0.2, 2, 1.6), Vector3.new(-11.9, 6.2, 3.4), Color3.fromRGB(80, 55, 38), {Material = Enum.Material.Wood})
surfaceText(photo, Enum.NormalId.Right, "Ms. Alice :)", Color3.fromRGB(205, 192, 162), Color3.fromRGB(55, 38, 28))
part(store, "CandleShelf", Vector3.new(0.8, 0.15, 1.2), Vector3.new(-11.6, 4.6, 3.4), WOOD, {Material = Enum.Material.Wood})
part(store, "Candle", Vector3.new(0.3, 0.7, 0.3), Vector3.new(-11.6, 5.03, 3.4), Color3.fromRGB(235, 228, 210))

-- Pared del fondo: reloj y cartel (miran hacia -Z)
local clock = part(store, "WallClock", Vector3.new(1.8, 1.8, 0.2), Vector3.new(-6, 8, 9.9), Color3.fromRGB(235, 232, 225))
surfaceText(clock, Enum.NormalId.Front, "10:00", Color3.fromRGB(235, 232, 225), Color3.fromRGB(30, 30, 30))
local poster = part(store, "Poster", Vector3.new(3, 2, 0.1), Vector3.new(5, 8, 9.95), Color3.fromRGB(150, 30, 32))
surfaceText(poster, Enum.NormalId.Front, "BUBBLE SODA\nFeel the bubbles!", Color3.fromRGB(150, 30, 32), Color3.fromRGB(240, 225, 190))
local radio = model(store, "Radio")
part(radio, "Body", Vector3.new(1.4, 0.8, 0.6), Vector3.new(8, 6.55, 9.2), Color3.fromRGB(95, 60, 40), {Material = Enum.Material.Wood})
part(radio, "Dial", Vector3.new(0.6, 0.3, 0.05), Vector3.new(7.8, 6.6, 8.88), Color3.fromRGB(55, 55, 48))

-- Pared derecha: telefono (mira hacia -X)
local phone = model(store, "Phone")
part(phone, "Base", Vector3.new(0.3, 1, 0.6), Vector3.new(12, 5, 2.6), Color3.fromRGB(28, 28, 28))
part(phone, "Receiver", Vector3.new(0.3, 1.1, 0.3), Vector3.new(11.8, 5.1, 2.2), Color3.fromRGB(28, 28, 28))
deco(phone, "Cord", Vector3.new(0.06, 1.2, 0.06), Vector3.new(11.85, 4.3, 2.4), Color3.fromRGB(20, 20, 20))

-- Pared del frente por dentro: gancho
part(store, "Hook", Vector3.new(0.15, 0.4, 0.15), Vector3.new(5.5, 7.6, -7.4), METAL, {Material = Enum.Material.Metal})

-- Rincones: planta, silla, escoba y maquina de chicles
local plant = model(store, "Plant")
part(plant, "Pot", Vector3.new(1.2, 1.2, 1.2), Vector3.new(-10.6, 0.6, -6.4), Color3.fromRGB(140, 75, 50), {Material = Enum.Material.Brick})
part(plant, "Leaves", Vector3.new(1.8, 2, 1.8), Vector3.new(-10.6, 2.2, -6.4), Color3.fromRGB(48, 105, 50), {CanCollide = false, Material = Enum.Material.Grass})
local chair = model(store, "Chair")
part(chair, "Seat", Vector3.new(1.6, 0.3, 1.6), Vector3.new(6, 1.6, -4), WOOD, {Material = Enum.Material.Wood})
part(chair, "Back", Vector3.new(1.6, 1.8, 0.25), Vector3.new(6, 2.6, -3.3), WOOD, {Material = Enum.Material.Wood})
part(chair, "Legs", Vector3.new(1.4, 1.45, 1.4), Vector3.new(6, 0.72, -4), WOOD, {Transparency = 0.6})
chair.PrimaryPart = chair.Seat
local broom = model(store, "Broom")
part(broom, "Stick", Vector3.new(0.2, 5, 0.2), Vector3.new(-11.3, 2.6, 8.6), Color3.fromRGB(150, 115, 70), {Material = Enum.Material.Wood})
part(broom, "Head", Vector3.new(1.2, 0.8, 0.4), Vector3.new(-11.3, 0.4, 8.6), Color3.fromRGB(170, 145, 65), {Material = Enum.Material.Fabric})
broom.PrimaryPart = broom.Stick
local gum = model(store, "GumMachine")
part(gum, "Stand", Vector3.new(0.6, 2.6, 0.6), Vector3.new(-10.6, 1.3, -3), Color3.fromRGB(150, 25, 25), {Material = Enum.Material.Metal})
part(gum, "Glass", Vector3.new(1.6, 1.6, 1.6), Vector3.new(-10.6, 3.4, -3), Color3.fromRGB(220, 240, 255), {Shape = Enum.PartType.Ball, Material = Enum.Material.Glass, Transparency = 0.7, CanCollide = false})
local balls = folder(gum, "Balls")
local BALL_COLORS = {Color3.fromRGB(220, 70, 70), Color3.fromRGB(70, 160, 220), Color3.fromRGB(230, 190, 55), Color3.fromRGB(95, 185, 95), Color3.fromRGB(220, 125, 180)}
for i = 1, 5 do
	local a = (i / 5) * math.pi * 2
	part(balls, "Ball", Vector3.new(0.45, 0.45, 0.45), Vector3.new(-10.6 + math.cos(a) * 0.4, 3.2, -3 + math.sin(a) * 0.4), BALL_COLORS[i], {Shape = Enum.PartType.Ball, CanCollide = false})
end

-- Desorden de tienda real (solo adorno, lejos de las puertas)
local clutter = folder(store, "Clutter")
deco(clutter, "BoxStack1", Vector3.new(2, 1.6, 1.8), Vector3.new(10.4, 0.8, -6.5), CARDBOARD, {Material = Enum.Material.Cardboard, CanCollide = true})
deco(clutter, "BoxStack2", Vector3.new(1.5, 1.2, 1.4), Vector3.new(10.5, 2.2, -6.6), Color3.fromRGB(135, 100, 65), {Material = Enum.Material.Cardboard, CFrame = CFrame.new(10.5, 2.2, -6.6) * CFrame.Angles(0, math.rad(14), 0)})
deco(clutter, "TrashCan", Vector3.new(1.5, 1.1, 1.1), Vector3.new(5, 0.75, -7), Color3.fromRGB(45, 50, 48), {Material = Enum.Material.Metal, Shape = Enum.PartType.Cylinder, CFrame = upright(Vector3.new(5, 0.75, -7)), CanCollide = true})
deco(clutter, "TrashBag", Vector3.new(0.9, 0.7, 0.9), Vector3.new(5, 1.65, -7), Color3.fromRGB(20, 20, 22), {Material = Enum.Material.Fabric})
deco(clutter, "NewsRack", Vector3.new(1, 2.4, 1.6), Vector3.new(-11.3, 1.2, 1.6), Color3.fromRGB(60, 62, 66), {Material = Enum.Material.Metal, CanCollide = true})
deco(clutter, "Newspapers", Vector3.new(0.9, 0.5, 1.4), Vector3.new(-11.25, 2.65, 1.6), Color3.fromRGB(200, 196, 185), {Material = Enum.Material.Fabric})
deco(clutter, "MopBucket", Vector3.new(1, 0.9, 0.9), Vector3.new(11.2, 0.5, 9.3), Color3.fromRGB(190, 150, 40), {Material = Enum.Material.Plastic, Shape = Enum.PartType.Cylinder, CFrame = upright(Vector3.new(11.2, 0.5, 9.3))})
deco(clutter, "MopStick", Vector3.new(0.15, 4.5, 0.15), Vector3.new(11.3, 2.6, 9.4), Color3.fromRGB(120, 110, 95), {CFrame = CFrame.new(11.3, 2.6, 9.4) * CFrame.Angles(math.rad(8), 0, math.rad(-6))})
deco(clutter, "Doormat", Vector3.new(3, 0.05, 1.4), Vector3.new(0, 0.03, -4.6), Color3.fromRGB(60, 45, 40), {Material = Enum.Material.Carpet})

-- Luces: la lampara principal (Lamp) y luces extra en Store.Lights para que el codigo de sustos las apague juntas
local lamp = part(store, "Lamp", Vector3.new(6, 0.3, 0.6), Vector3.new(0, 9.75, 0), Color3.fromRGB(255, 244, 222), {Material = Enum.Material.Neon, CanCollide = false, CastShadow = false})
deco(store, "LampHousing", Vector3.new(6.4, 0.2, 0.9), Vector3.new(0, 9.95, 0), Color3.fromRGB(60, 62, 64), {Material = Enum.Material.Metal})
pointLight(lamp, 24, 1.15, Color3.fromRGB(255, 226, 180))

local lights = folder(store, "Lights")
local shelfBulb = deco(lights, "ShelfBulb", Vector3.new(0.5, 0.5, 0.5), Vector3.new(5, 9.5, 7.2), Color3.fromRGB(255, 205, 140), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
pointLight(shelfBulb, 12, 0.45, Color3.fromRGB(255, 195, 130))
local counterSpot = deco(lights, "CounterSpot", Vector3.new(0.8, 0.25, 0.8), Vector3.new(0, 9.8, -5.6), Color3.fromRGB(50, 50, 52), {Material = Enum.Material.Metal, CastShadow = false})
local spot = Instance.new("SpotLight")
spot.Face = Enum.NormalId.Bottom
spot.Angle = 70
spot.Range = 13
spot.Brightness = 0.9
spot.Color = Color3.fromRGB(255, 215, 160)
spot.Shadows = true
spot.Parent = counterSpot
-- Luz afuera sobre la ventanilla: sin ella no se distingue la ropa de los clientes
local windowLight = deco(lights, "WindowLight", Vector3.new(1.2, 0.3, 0.6), Vector3.new(0, 8.4, -9.6), Color3.fromRGB(255, 246, 232), {Material = Enum.Material.Neon, CastShadow = false})
local wl = Instance.new("SpotLight")
wl.Face = Enum.NormalId.Bottom
wl.Angle = 80
wl.Range = 14
wl.Brightness = 1.8
wl.Color = Color3.fromRGB(255, 246, 232)
wl.Shadows = true
wl.Parent = windowLight
local fridgeGlow = deco(lights, "FridgeGlow", Vector3.new(0.15, 6, 0.15), Vector3.new(11.6, 3.6, 6), Color3.fromRGB(200, 230, 255), {Material = Enum.Material.Neon, CastShadow = false})
pointLight(fridgeGlow, 8, 0.55, Color3.fromRGB(170, 210, 255), false)

---------------------------------------------------------------------
-- Cuartos con puerta: la bodega (izquierda) y el cuarto frio (derecha)
---------------------------------------------------------------------
local rooms = folder(store, "Rooms")

local function door(parent, pos, color, material)
	local d = part(parent, "Door", Vector3.new(0.4, 7, 3.5), pos, color, {Material = material or Enum.Material.WoodPlanks})
	d:SetAttribute("Open", true)
	return d
end

local bodega = folder(rooms, "Bodega")
part(bodega, "Floor", Vector3.new(11, 1, 10), Vector3.new(-17.5, -0.5, 7), Color3.fromRGB(100, 95, 88), {Material = Enum.Material.Concrete})
part(bodega, "Roof", Vector3.new(11, 1, 10), Vector3.new(-17.5, 10.5, 7), Color3.fromRGB(55, 52, 48), {Material = Enum.Material.Concrete})
part(bodega, "WallFar", Vector3.new(1, 10, 10), Vector3.new(-22.5, 5, 7), Color3.fromRGB(130, 120, 105), {Material = Enum.Material.Brick})
part(bodega, "WallFront", Vector3.new(10, 10, 1), Vector3.new(-17.5, 5, 2.5), Color3.fromRGB(130, 120, 105), {Material = Enum.Material.Brick})
part(bodega, "WallBack", Vector3.new(10, 10, 1), Vector3.new(-17.5, 5, 11.5), Color3.fromRGB(130, 120, 105), {Material = Enum.Material.Brick})
for i, pos in ipairs({Vector3.new(-20.5, 1, 9.5), Vector3.new(-18.5, 1, 9.8), Vector3.new(-20.6, 3, 9.6), Vector3.new(-21, 1, 5), Vector3.new(-21, 3, 5.2), Vector3.new(-16.5, 1, 10)}) do
	part(bodega, "Box" .. i, Vector3.new(2, 2, 2), pos, CARDBOARD, {Material = Enum.Material.Cardboard, CFrame = CFrame.new(pos) * CFrame.Angles(0, math.rad((i * 23) % 17 - 8), 0)})
end
deco(bodega, "Sacks", Vector3.new(2.4, 1, 1.6), Vector3.new(-21, 0.5, 7.4), Color3.fromRGB(170, 155, 120), {Material = Enum.Material.Fabric})
local bodegaLamp = part(bodega, "Bulb", Vector3.new(0.6, 0.6, 0.6), Vector3.new(-17.5, 9.4, 7), Color3.fromRGB(255, 215, 150), {Material = Enum.Material.Neon, CanCollide = false, Shape = Enum.PartType.Ball, CastShadow = false})
deco(bodega, "BulbCord", Vector3.new(0.05, 0.8, 0.05), Vector3.new(-17.5, 9.9, 7), Color3.fromRGB(20, 20, 20))
pointLight(bodegaLamp, 13, 0.7, Color3.fromRGB(255, 200, 140))
door(bodega, Vector3.new(-12.5, 3.5, 7.25), Color3.fromRGB(90, 62, 42))
zone(bodega, "Zone", Vector3.new(9, 10, 8), Vector3.new(-17.5, 5, 7))
part(bodega, "DoorPoint", Vector3.new(1, 1, 1), Vector3.new(-12.5, 0.5, 7.25), Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false})

local cooler = folder(rooms, "Cooler")
part(cooler, "Floor", Vector3.new(11, 1, 10), Vector3.new(17.5, -0.5, -2.5), Color3.fromRGB(110, 125, 135), {Material = Enum.Material.DiamondPlate})
part(cooler, "Roof", Vector3.new(11, 1, 10), Vector3.new(17.5, 10.5, -2.5), Color3.fromRGB(55, 58, 62), {Material = Enum.Material.Concrete})
part(cooler, "WallFar", Vector3.new(1, 10, 10), Vector3.new(22.5, 5, -2.5), ICE, {Material = Enum.Material.Metal})
part(cooler, "WallFront", Vector3.new(10, 10, 1), Vector3.new(17.5, 5, -7), ICE, {Material = Enum.Material.Metal})
part(cooler, "WallBack", Vector3.new(10, 10, 1), Vector3.new(17.5, 5, 2), ICE, {Material = Enum.Material.Metal})
part(cooler, "ColdShelf", Vector3.new(1.6, 6, 7), Vector3.new(21.2, 3, -2.5), Color3.fromRGB(140, 150, 160), {Material = Enum.Material.DiamondPlate})
for i = 0, 2 do
	part(cooler, "Crate" .. i, Vector3.new(1.4, 1, 1.4), Vector3.new(21.2, 1.6 + i * 2, -4.5 + i * 2), Color3.fromRGB(50, 95, 160), {Material = Enum.Material.Plastic})
end
local coolerLamp = part(cooler, "Bulb", Vector3.new(3, 0.2, 0.5), Vector3.new(17.5, 9.8, -2.5), Color3.fromRGB(200, 230, 255), {Material = Enum.Material.Neon, CanCollide = false, CastShadow = false})
pointLight(coolerLamp, 13, 0.55, Color3.fromRGB(165, 205, 255))
local frost = Instance.new("ParticleEmitter")
frost.Name = "ColdMist"
frost.Rate = 6
frost.Lifetime = NumberRange.new(3, 5)
frost.Speed = NumberRange.new(0.3, 0.8)
frost.SpreadAngle = Vector2.new(180, 20)
frost.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4)})
frost.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.88), NumberSequenceKeypoint.new(1, 1)})
frost.Color = ColorSequence.new(Color3.fromRGB(210, 230, 245))
frost.Parent = cooler.Floor
door(cooler, Vector3.new(12.5, 3.5, -2.25), Color3.fromRGB(170, 176, 182), Enum.Material.Metal)
zone(cooler, "Zone", Vector3.new(9, 10, 8), Vector3.new(17.5, 5, -2.5))
part(cooler, "DoorPoint", Vector3.new(1, 1, 1), Vector3.new(12.5, 0.5, -2.25), Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false})

local zones = folder(store, "Zones")
zone(zones, "Shop", Vector3.new(24, 10, 17.5), Vector3.new(0, 5, 1.25))

-- Lugar donde aparecen los jugadores
part(store, "SpawnPad", Vector3.new(4, 0.1, 4), Vector3.new(0, 0.05, -0.5), Color3.fromRGB(120, 112, 102), {Material = Enum.Material.Concrete})
local spawn = Instance.new("SpawnLocation")
spawn.Name = "Spawn"
spawn.Size = Vector3.new(4, 0.2, 4)
spawn.Position = Vector3.new(0, 0.1, -0.5)
spawn.Anchored = true
spawn.Transparency = 1
spawn.CanCollide = false
spawn.Neutral = true
set(spawn, "Duration", 0)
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

---------------------------------------------------------------------
-- La calle: mojada, con niebla, llovizna y casi todo apagado
---------------------------------------------------------------------
local street = model(workspace, "Street")
local road = part(street, "Road", Vector3.new(220, 1, 40), Vector3.new(0, -0.7, -30), Color3.fromRGB(28, 29, 33), {Material = Enum.Material.Asphalt})
road.Reflectance = 0.12
local sidewalk = part(street, "Sidewalk", Vector3.new(220, 0.4, 6), Vector3.new(0, 0, -11.5), Color3.fromRGB(88, 88, 92), {Material = Enum.Material.Concrete})
sidewalk.Reflectance = 0.04
part(street, "Curb", Vector3.new(220, 0.5, 0.4), Vector3.new(0, -0.05, -14.6), Color3.fromRGB(110, 110, 112), {Material = Enum.Material.Concrete})
part(street, "SidewalkBack", Vector3.new(220, 0.4, 30), Vector3.new(0, -0.3, 13), Color3.fromRGB(45, 55, 40), {Material = Enum.Material.Grass})
part(street, "FarSidewalk", Vector3.new(220, 0.4, 6), Vector3.new(0, -0.1, -48), Color3.fromRGB(70, 70, 74), {Material = Enum.Material.Concrete})

-- Charcos que reflejan las luces
for i, pd in ipairs({
	{Vector3.new(7, 0.05, 3), Vector3.new(-9, -0.17, -20)},
	{Vector3.new(4, 0.05, 2.2), Vector3.new(6, -0.17, -24)},
	{Vector3.new(9, 0.05, 3.5), Vector3.new(22, -0.17, -33)},
	{Vector3.new(5, 0.05, 2.5), Vector3.new(-30, -0.17, -28)},
	{Vector3.new(2.5, 0.05, 1.4), Vector3.new(3.5, 0.22, -12.3)},
	{Vector3.new(3, 0.05, 1.6), Vector3.new(-12, 0.22, -10.4)},
}) do
	local puddle = deco(street, "Puddle" .. i, pd[1], pd[2], Color3.fromRGB(20, 24, 32), {Material = Enum.Material.Glass, Transparency = 0.15, CastShadow = false})
	puddle.Reflectance = 0.45
end

-- Poste de luz que zumba (el cliente lo hace parpadear)
part(street, "LampPole", Vector3.new(0.5, 12, 0.5), Vector3.new(-14, 6, -14), METAL, {Material = Enum.Material.Metal})
local streetLamp = part(street, "LampHead", Vector3.new(2, 0.4, 1), Vector3.new(-13.2, 12, -14), Color3.fromRGB(255, 205, 140), {Material = Enum.Material.Neon, CastShadow = false})
local sl = Instance.new("SpotLight")
sl.Face = Enum.NormalId.Bottom
sl.Range = 26
sl.Angle = 75
sl.Brightness = 2.2
sl.Color = Color3.fromRGB(255, 195, 120)
sl.Shadows = true
sl.Parent = streetLamp

-- Segundo poste, descompuesto: a veces chisporrotea
part(street, "BrokenPole", Vector3.new(0.5, 12, 0.5), Vector3.new(38, 6, -14), METAL, {Material = Enum.Material.Metal})
local brokenLamp = part(street, "BrokenLamp", Vector3.new(2, 0.4, 1), Vector3.new(37.2, 12, -14), Color3.fromRGB(70, 66, 60), {CastShadow = false})
local bsl = Instance.new("SpotLight")
bsl.Face = Enum.NormalId.Bottom
bsl.Range = 24
bsl.Angle = 70
bsl.Brightness = 2
bsl.Color = Color3.fromRGB(220, 230, 255)
bsl.Shadows = true
bsl.Enabled = false
bsl.Parent = brokenLamp

-- Postes de luz electrica con cables
for i, x in ipairs({-46, 2, 50}) do
	part(street, "PowerPole" .. i, Vector3.new(0.7, 18, 0.7), Vector3.new(x, 9, -16.5), Color3.fromRGB(70, 55, 40), {Material = Enum.Material.Wood})
	deco(street, "CrossArm" .. i, Vector3.new(4, 0.3, 0.3), Vector3.new(x, 17, -16.5), Color3.fromRGB(70, 55, 40), {Material = Enum.Material.Wood})
end
for _, dz in ipairs({-1.5, 1.5}) do
	deco(street, "Wire", Vector3.new(96, 0.06, 0.06), Vector3.new(2, 16.7, -16.5 + dz * 0.2), Color3.fromRGB(15, 15, 15))
end

-- Letrero de "abierto" que parpadea
local openSign = part(street, "OpenSign", Vector3.new(2.4, 0.9, 0.1), Vector3.new(5.6, 7.4, -8.58), Color3.fromRGB(15, 10, 10))
local openLabel, openGui = surfaceText(openSign, Enum.NormalId.Front, "OPEN 24H", Color3.fromRGB(15, 10, 10), Color3.fromRGB(255, 60, 55))
set(openGui, "LightInfluence", 0)
openLabel.BackgroundTransparency = 1
pointLight(openSign, 7, 0.6, Color3.fromRGB(255, 70, 60), false)

-- Casas al otro lado: oscuras, solo un par de ventanas prendidas
local HOUSE_COLORS = {
	Color3.fromRGB(58, 70, 84), Color3.fromRGB(86, 66, 54), Color3.fromRGB(60, 72, 60),
	Color3.fromRGB(80, 62, 70), Color3.fromRGB(90, 84, 64), Color3.fromRGB(66, 60, 78),
}
local LIT = {[2] = true, [5] = true}
for i = 1, 6 do
	local x = -75 + (i - 1) * 30
	part(street, "House", Vector3.new(22, 12, 14), Vector3.new(x, 6, -58), HOUSE_COLORS[i], {Material = PLASTER})
	part(street, "HouseRoof", Vector3.new(24, 1.2, 16), Vector3.new(x, 12.6, -58), Color3.fromRGB(35, 32, 30), {Material = Enum.Material.Slate})
	part(street, "Door", Vector3.new(3, 6, 0.3), Vector3.new(x, 3, -50.9), Color3.fromRGB(40, 28, 22), {Material = Enum.Material.Wood})
	for w, dx in ipairs({-6, 6}) do
		local lit = LIT[i] and w == 2
		local win = part(street, "Window", Vector3.new(3, 2.5, 0.3), Vector3.new(x + dx, 7, -50.9),
			if lit then Color3.fromRGB(210, 150, 80) else Color3.fromRGB(18, 20, 26),
			{Material = if lit then Enum.Material.Neon else Enum.Material.Glass})
		if lit then
			pointLight(win, 10, 0.5, Color3.fromRGB(255, 170, 90), false)
		else
			win.Reflectance = 0.25
		end
	end
end

-- Arboles sin hojas
for i, pos in ipairs({Vector3.new(-30, 0, -46), Vector3.new(15, 0, -45), Vector3.new(55, 0, -47)}) do
	local tree = model(street, "Tree" .. i)
	part(tree, "Trunk", Vector3.new(0.9, 9, 0.9), pos + Vector3.new(0, 4.5, 0), Color3.fromRGB(45, 35, 28), {Material = Enum.Material.Wood})
	for b = 1, 4 do
		local a = math.rad(b * 90 + i * 20)
		local base = pos + Vector3.new(0, 7 + b * 0.5, 0)
		local dir = Vector3.new(math.cos(a), 0.8, math.sin(a)).Unit
		deco(tree, "Branch" .. b, Vector3.new(0.3, 4, 0.3), base + dir * 2, Color3.fromRGB(45, 35, 28), {Material = Enum.Material.Wood, CFrame = CFrame.lookAt(base + dir * 2, base + dir * 4) * CFrame.Angles(math.rad(90), 0, 0)})
	end
end

-- Llovizna: solo sobre la calle (nunca sobre la tienda, porque las particulas atraviesan el techo)
local rainArea = deco(street, "RainArea", Vector3.new(160, 1, 58), Vector3.new(0, 38, -38), Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
local rain = Instance.new("ParticleEmitter")
rain.Name = "Drizzle"
rain.Rate = 650
rain.Lifetime = NumberRange.new(0.7, 0.9)
rain.Speed = NumberRange.new(55, 65)
rain.EmissionDirection = Enum.NormalId.Bottom
rain.SpreadAngle = Vector2.new(4, 4)
rain.Acceleration = Vector3.new(2, 0, 0)
rain.Size = NumberSequence.new(0.07)
rain.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0.7)})
rain.Color = ColorSequence.new(Color3.fromRGB(170, 185, 205))
rain.LightEmission = 0.15
rain.LightInfluence = 1
set(rain, "Squash", NumberSequence.new(4))
set(rain, "Orientation", Enum.ParticleOrientation.VelocityParallel)
rain.Parent = rainArea

local splashArea = deco(street, "SplashArea", Vector3.new(160, 0.1, 50), Vector3.new(0, -0.15, -35), Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
local splash = Instance.new("ParticleEmitter")
splash.Name = "Splashes"
splash.Rate = 120
splash.Lifetime = NumberRange.new(0.15, 0.25)
splash.Speed = NumberRange.new(2, 4)
splash.EmissionDirection = Enum.NormalId.Top
splash.SpreadAngle = Vector2.new(60, 60)
splash.Size = NumberSequence.new(0.08)
splash.Transparency = NumberSequence.new(0.6)
splash.Color = ColorSequence.new(Color3.fromRGB(180, 195, 215))
splash.Parent = splashArea

-- Canelo, el perro de la tienda, echado en la banqueta
local canelo = model(street, "Canelo")
local CANELO = Color3.fromRGB(160, 95, 45)
part(canelo, "Body", Vector3.new(1.2, 1, 2.2), Vector3.new(-6.5, 0.7, -12.4), CANELO, {Material = Enum.Material.Fabric})
part(canelo, "Head", Vector3.new(1, 0.9, 0.9), Vector3.new(-6.5, 1.4, -13.8), CANELO, {Material = Enum.Material.Fabric})
part(canelo, "Snout", Vector3.new(0.5, 0.4, 0.4), Vector3.new(-6.5, 1.25, -14.4), Color3.fromRGB(50, 35, 25))
part(canelo, "Ears", Vector3.new(1.2, 0.4, 0.3), Vector3.new(-6.5, 1.9, -13.7), Color3.fromRGB(100, 60, 30), {Material = Enum.Material.Fabric})
part(canelo, "Tail", Vector3.new(0.2, 0.2, 1), Vector3.new(-6.5, 1.1, -11), CANELO, {Material = Enum.Material.Fabric})
canelo.PrimaryPart = canelo.Body

---------------------------------------------------------------------
-- Noche: luz fria afuera, sombras suaves, niebla azul y colores apagados
---------------------------------------------------------------------
for _, c in ipairs(Lighting:GetChildren()) do
	if c:IsA("Atmosphere") or c:IsA("Sky") or c.Name == "NightGrade" or c.Name == "NightBloom" then
		c:Destroy()
	end
end

set(Lighting, "Technology", Enum.Technology.Future)
set(Lighting, "ClockTime", 0)
set(Lighting, "Brightness", 0.5)
set(Lighting, "Ambient", Color3.fromRGB(22, 22, 28))
set(Lighting, "OutdoorAmbient", Color3.fromRGB(32, 40, 62))
set(Lighting, "EnvironmentDiffuseScale", 0.25)
set(Lighting, "EnvironmentSpecularScale", 0.5)
set(Lighting, "ShadowSoftness", 0.3)
set(Lighting, "GlobalShadows", true)
set(Lighting, "ExposureCompensation", 0)
set(game:GetService("StarterPlayer"), "CameraMaxZoomDistance", 8)
set(Lighting, "FogColor", Color3.fromRGB(14, 17, 26))
set(Lighting, "FogStart", 20)
set(Lighting, "FogEnd", 140)

local atmosphere = Instance.new("Atmosphere")
atmosphere.Name = "NightAtmosphere"
set(atmosphere, "Density", 0.38)
set(atmosphere, "Offset", 0.05)
set(atmosphere, "Color", Color3.fromRGB(95, 110, 140))
set(atmosphere, "Decay", Color3.fromRGB(30, 35, 50))
set(atmosphere, "Glare", 0)
set(atmosphere, "Haze", 2.5)
atmosphere.Parent = Lighting

local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "NightGrade"
set(grade, "Saturation", -0.25)
set(grade, "Contrast", 0.15)
set(grade, "Brightness", -0.03)
set(grade, "TintColor", Color3.fromRGB(215, 225, 255))
grade.Parent = Lighting

local bloom = Instance.new("BloomEffect")
bloom.Name = "NightBloom"
set(bloom, "Intensity", 0.6)
set(bloom, "Size", 24)
set(bloom, "Threshold", 1.6)
bloom.Parent = Lighting

print("BuildMap: tienda y calle listas.")
