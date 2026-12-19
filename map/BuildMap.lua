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
-- Techo con el hueco de la rejilla de ventilacion (x -6 a -4, z 3.5 a 5.5): por ahi puede bajar Mr. Bag
local ROOF = Color3.fromRGB(62, 58, 54)
part(store, "Roof", Vector3.new(26, 1, 13), Vector3.new(0, 10.5, -3), ROOF, {Material = Enum.Material.Concrete})
part(store, "RoofBack", Vector3.new(26, 1, 6), Vector3.new(0, 10.5, 8.5), ROOF, {Material = Enum.Material.Concrete})
part(store, "RoofVentLeft", Vector3.new(7, 1, 2), Vector3.new(-9.5, 10.5, 4.5), ROOF, {Material = Enum.Material.Concrete})
part(store, "RoofVentRight", Vector3.new(17, 1, 2), Vector3.new(4.5, 10.5, 4.5), ROOF, {Material = Enum.Material.Concrete})
part(store, "BackWall", Vector3.new(24, 10, 1), Vector3.new(0, 5, 10.5), WALL, {Material = PLASTER})
-- Pared izquierda: ventana lateral (hueco z -2.3 a 0.5, y 2.6 a 6.6) y puerta de la bodega (hueco z 5.5 a 9)
part(store, "LeftWallFront", Vector3.new(1, 10, 6.7), Vector3.new(-12.5, 5, -5.65), WALL, {Material = PLASTER})
part(store, "LeftWallMid", Vector3.new(1, 10, 5), Vector3.new(-12.5, 5, 3), WALL, {Material = PLASTER})
part(store, "LeftWindowBelow", Vector3.new(1, 2.6, 2.8), Vector3.new(-12.5, 1.3, -0.9), WALL, {Material = PLASTER})
part(store, "LeftWindowAbove", Vector3.new(1, 3.4, 2.8), Vector3.new(-12.5, 8.3, -0.9), WALL, {Material = PLASTER})
part(store, "LeftWallBack", Vector3.new(1, 10, 2), Vector3.new(-12.5, 5, 10), WALL, {Material = PLASTER})
part(store, "LeftLintel", Vector3.new(1, 3, 3.5), Vector3.new(-12.5, 8.5, 7.25), WALL, {Material = PLASTER})
-- Pared derecha: puerta del cuarto frio (hueco z -4 a -0.5) y puerta de servicio (hueco z 6.6 a 9.4, alto 7)
part(store, "RightWallFront", Vector3.new(1, 10, 5), Vector3.new(12.5, 5, -6.5), WALL, {Material = PLASTER})
part(store, "RightWallMid", Vector3.new(1, 10, 7.1), Vector3.new(12.5, 5, 3.05), WALL, {Material = PLASTER})
part(store, "RightWallBack", Vector3.new(1, 10, 1.6), Vector3.new(12.5, 5, 10.2), WALL, {Material = PLASTER})
part(store, "RightBackLintel", Vector3.new(1, 3, 2.8), Vector3.new(12.5, 8.5, 8), WALL, {Material = PLASTER})
part(store, "RightLintel", Vector3.new(1, 3, 3.5), Vector3.new(12.5, 8.5, -2.25), WALL, {Material = PLASTER})
-- Pared del frente con la ventanilla grande (hueco x -5 a 5, y 1.5 a 7.8)
part(store, "FrontLeft", Vector3.new(7, 10, 1), Vector3.new(-8.5, 5, -8), WALL, {Material = PLASTER})
part(store, "FrontRight", Vector3.new(7, 10, 1), Vector3.new(8.5, 5, -8), WALL, {Material = PLASTER})
part(store, "FrontBottom", Vector3.new(10, 1.5, 1), Vector3.new(0, 0.75, -8), WALL, {Material = PLASTER})
part(store, "FrontTop", Vector3.new(10, 2.2, 1), Vector3.new(0, 8.9, -8), WALL, {Material = PLASTER})

-- Zocalo oscuro y manchas de humedad: la tienda tiene años
local wear = folder(store, "Wear")
deco(wear, "BaseboardBack", Vector3.new(24, 0.6, 0.1), Vector3.new(0, 0.3, 9.95), Color3.fromRGB(70, 60, 50))
deco(wear, "BaseboardLeft", Vector3.new(0.1, 0.6, 14.5), Vector3.new(-11.95, 0.3, -1.75), Color3.fromRGB(70, 60, 50))
deco(wear, "BaseboardRight", Vector3.new(0.1, 0.6, 7.1), Vector3.new(11.95, 0.3, 3.05), Color3.fromRGB(70, 60, 50))
deco(wear, "BaseboardCorner", Vector3.new(0.1, 0.6, 0.6), Vector3.new(11.95, 0.3, 9.7), Color3.fromRGB(70, 60, 50))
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
deco(store, "Awning", Vector3.new(12, 0.25, 2.6), Vector3.new(0, 9.85, -9.8), Color3.fromRGB(35, 55, 45), {Material = Enum.Material.Fabric, CFrame = CFrame.new(0, 9.85, -9.8) * CFrame.Angles(math.rad(-12), 0, 0)})

-- Reja: barrotes cada 1 stud (nadie cabe entre ellos)
local bars = model(store, "Bars")
for i = 0, 9 do
	part(bars, "Bar", Vector3.new(0.15, 6.3, 0.15), Vector3.new(-4.5 + i, 4.65, -8.45), METAL, {Material = Enum.Material.CorrodedMetal})
end
part(bars, "BarTop", Vector3.new(10, 0.15, 0.15), Vector3.new(0, 7.7, -8.45), METAL, {Material = Enum.Material.CorrodedMetal})
part(bars, "BarBottom", Vector3.new(10, 0.15, 0.15), Vector3.new(0, 1.6, -8.45), METAL, {Material = Enum.Material.CorrodedMetal})

-- Vidrio sucio de la ventanilla (no estorba: no choca)
local glass = deco(store, "WindowGlass", Vector3.new(10, 6.3, 0.08), Vector3.new(0, 4.65, -7.9), Color3.fromRGB(150, 165, 150), {Material = Enum.Material.Glass, Transparency = 0.84, CastShadow = false})
glass.Reflectance = 0.08
for i, sm in ipairs({{Vector3.new(2.2, 1.1, 0.02), Vector3.new(-3.2, 2.4, -7.86)}, {Vector3.new(1.4, 1.8, 0.02), Vector3.new(3.6, 6.4, -7.86)}, {Vector3.new(3.2, 0.6, 0.02), Vector3.new(0.6, 2.1, -7.86)}, {Vector3.new(0.9, 0.9, 0.02), Vector3.new(-1.5, 6.9, -7.86)}}) do
	deco(store, "Smudge" .. i, sm[1], sm[2], Color3.fromRGB(70, 65, 55), {Transparency = 0.86, CastShadow = false})
end

-- Repisa de afuera: ahi se suben las mascotas de los clientes para que se vean
part(store, "WindowSill", Vector3.new(10.8, 0.3, 1.0), Vector3.new(0, 1.35, -9.0), Color3.fromRGB(120, 116, 108), {Material = Enum.Material.Concrete})
for _, x in ipairs({-4.6, 4.6}) do
	deco(store, "SillBracket", Vector3.new(0.2, 0.6, 0.8), Vector3.new(x, 0.95, -8.95), METAL, {Material = Enum.Material.Metal})
end

-- Cortina metalica enrollable. Se arma cerrada (cubre la ventanilla); StoreService la enrolla al empezar.
deco(store, "ShutterBox", Vector3.new(11, 0.7, 0.5), Vector3.new(0, 8.0, -8.78), Color3.fromRGB(80, 84, 88), {Material = Enum.Material.Metal})
part(store, "Shutter", Vector3.new(10.6, 6.45, 0.12), Vector3.new(0, 4.725, -8.6), Color3.fromRGB(105, 108, 112), {Material = Enum.Material.CorrodedMetal})

-- Mostrador bajo (2.2) para que no tape al cliente; cuaderno y nota (la caja y el gato se arman mas abajo)
part(store, "Counter", Vector3.new(10, 2.2, 2), Vector3.new(0, 1.1, -6.5), WOOD, {Material = Enum.Material.Wood})
deco(store, "CounterTop", Vector3.new(10.2, 0.12, 2.2), Vector3.new(0, 2.26, -6.5), Color3.fromRGB(70, 62, 55), {Material = Enum.Material.Granite})
part(store, "TabBookProp", Vector3.new(1.2, 0.15, 1.6), Vector3.new(2.5, 2.395, -6.5), Color3.fromRGB(196, 170, 100), {Material = Enum.Material.Fabric})
part(store, "Note", Vector3.new(0.9, 0.06, 1.1), Vector3.new(-1.1, 2.35, -6.3), Color3.fromRGB(240, 236, 220), {Transparency = 1})

-- Ayudantes para letreros, etiquetas y productos
local function font(name, fallback)
	local ok, f = pcall(function()
		return Enum.Font[name]
	end)
	return if ok and f then f else fallback
end
local SIGN_FONT = font("Oswald", Enum.Font.GothamBlack)
local TAG_FONT = font("GothamBold", Enum.Font.SourceSansBold)
local LABEL_FONT = font("GothamBlack", Enum.Font.SourceSansBold)
local TYPE_FONT = font("SpecialElite", Enum.Font.Code)
local CHALK_FONT = font("PermanentMarker", Enum.Font.Gotham)
local OLD_FONT = font("Antique", Enum.Font.Garamond)

-- CFrame cuyo frente (-Z, la cara Front de una pieza) mira hacia quien lo ve
local function facing(pos, toViewer)
	return CFrame.lookAt(pos, pos + toViewer)
end

-- Pieza de adorno colocada con un CFrame completo
local function piece(parent, name, size, cf, color, props)
	local p = deco(parent, name, size, cf.Position, color, props)
	p.CFrame = cf
	p.CastShadow = false
	return p
end

-- Cilindro parado (el eje X de la pieza queda vertical)
local function standing(parent, name, height, diameter, cf, color, props)
	local p = piece(parent, name, Vector3.new(height, diameter, diameter), cf * CFrame.Angles(0, 0, math.rad(90)), color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Disco que mira al frente (eje hacia -Z local)
local function frontDisc(parent, name, thick, diameter, cf, color, props)
	local p = piece(parent, name, Vector3.new(thick, diameter, diameter), cf * CFrame.Angles(0, math.rad(90), 0), color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Panel con texto en la cara Front, legible con poca luz
local function textPanel(parent, name, size, cf, bg, fg, text, fontEnum, opts)
	opts = opts or {}
	local p = piece(parent, name, size, cf, bg)
	local l, sg = surfaceText(p, Enum.NormalId.Front, text, bg, fg, fontEnum)
	set(sg, "LightInfluence", opts.LightInfluence or 0.35)
	set(sg, "Brightness", opts.Brightness or 1.3)
	if opts.Transparent then
		p.Transparency = 1
		l.BackgroundTransparency = 1
	end
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.06, 0)
	pad.PaddingBottom = UDim.new(0.06, 0)
	pad.Parent = l
	return p, l, sg
end

-- Etiqueta impresa pegada a un producto
local function sticker(parent, size, cf, bg, fg, text)
	local p = piece(parent, "Sticker", size, cf, bg)
	local _, sg = surfaceText(p, Enum.NormalId.Front, text, bg, fg, LABEL_FONT)
	sg.PixelsPerStud = 100
	set(sg, "LightInfluence", 0.6)
	return p
end

---------------------------------------------------------------------
-- Productos armados con piezas (si no hay modelo real en ReplicatedStorage.Assets.Products)
-- Cada funcion recibe el CFrame del centro de la base de la unidad; su frente mira a quien compra.
---------------------------------------------------------------------
local function buildBottle(parent, cf, withLabel, o)
	local glassy = {Material = Enum.Material.Glass, Transparency = o.BodyT or 0.15}
	standing(parent, "Body", 0.8, 0.42, cf * CFrame.new(0, 0.4, 0), o.Body, glassy)
	standing(parent, "Band", 0.32, 0.44, cf * CFrame.new(0, 0.42, 0), o.Band)
	standing(parent, "Shoulder", 0.16, 0.32, cf * CFrame.new(0, 0.88, 0), o.Body, glassy)
	standing(parent, "Neck", 0.2, 0.16, cf * CFrame.new(0, 1.04, 0), o.Body, glassy)
	standing(parent, "Cap", 0.08, 0.19, cf * CFrame.new(0, 1.18, 0), o.Cap)
	if withLabel then
		sticker(parent, Vector3.new(0.3, 0.26, 0.02), cf * CFrame.new(0, 0.42, -0.225), o.Band, o.TextColor, o.Text)
	end
end

local function buildSoda(parent, cf, withLabel)
	buildBottle(parent, cf, withLabel, {
		Body = Color3.fromRGB(110, 18, 22), Band = Color3.fromRGB(205, 30, 35), Cap = Color3.fromRGB(215, 40, 40),
		Text = "BUBBLE", TextColor = Color3.fromRGB(255, 245, 230),
	})
end

local function buildWater(parent, cf, withLabel)
	buildBottle(parent, cf, withLabel, {
		Body = Color3.fromRGB(175, 205, 230), BodyT = 0.45, Band = Color3.fromRGB(40, 110, 190), Cap = Color3.fromRGB(30, 90, 170),
		Text = "WATER", TextColor = Color3.fromRGB(255, 255, 255),
	})
end

local function buildChips(parent, cf, withLabel)
	local bag = Color3.fromRGB(232, 165, 30)
	piece(parent, "Bag", Vector3.new(0.7, 0.84, 0.26), cf * CFrame.new(0, 0.5, 0), bag, {Material = Enum.Material.Foil})
	piece(parent, "Puff", Vector3.new(0.6, 0.62, 0.34), cf * CFrame.new(0, 0.48, 0), bag, {Material = Enum.Material.Foil})
	for _, y in ipairs({0.06, 0.95}) do
		piece(parent, "Crimp", Vector3.new(0.74, 0.08, 0.16), cf * CFrame.new(0, y, 0), Color3.fromRGB(190, 120, 20), {Material = Enum.Material.Foil})
	end
	if withLabel then
		sticker(parent, Vector3.new(0.52, 0.34, 0.02), cf * CFrame.new(0, 0.55, -0.18), Color3.fromRGB(200, 35, 30), Color3.fromRGB(255, 240, 200), "CRUNCHY\nCHIPS")
	end
end

local function buildCookies(parent, cf, withLabel)
	local box = Color3.fromRGB(38, 52, 112)
	piece(parent, "Box", Vector3.new(0.9, 0.55, 0.36), cf * CFrame.new(0, 0.275, 0), box)
	for _, x in ipairs({-0.22, 0.2}) do
		frontDisc(parent, "Cookie", 0.04, 0.26, cf * CFrame.new(x, 0.2, -0.19), Color3.fromRGB(150, 95, 50), {Material = Enum.Material.Sand})
		local chip = piece(parent, "Chip", Vector3.new(0.06, 0.06, 0.06), cf * CFrame.new(x + 0.04, 0.23, -0.215), Color3.fromRGB(50, 30, 20))
		chip.Shape = Enum.PartType.Ball
	end
	if withLabel then
		sticker(parent, Vector3.new(0.7, 0.14, 0.02), cf * CFrame.new(0, 0.44, -0.19), box, Color3.fromRGB(250, 220, 120), "CHOCO COOKIES")
	end
end

local function buildDonuts(parent, cf, withLabel)
	local box = Color3.fromRGB(238, 214, 216)
	piece(parent, "Box", Vector3.new(1.05, 0.3, 0.8), cf * CFrame.new(0, 0.15, 0), box, {Material = Enum.Material.Cardboard})
	piece(parent, "Window", Vector3.new(0.82, 0.02, 0.56), cf * CFrame.new(0, 0.31, 0), Color3.fromRGB(230, 240, 245), {Material = Enum.Material.Glass, Transparency = 0.55})
	for i, x in ipairs({-0.3, 0, 0.3}) do
		local icing = if i == 2 then Color3.fromRGB(110, 60, 35) else Color3.fromRGB(236, 120, 165)
		standing(parent, "Donut", 0.12, 0.26, cf * CFrame.new(x, 0.23, 0), Color3.fromRGB(196, 132, 70), {Material = Enum.Material.Sand})
		standing(parent, "Icing", 0.04, 0.24, cf * CFrame.new(x, 0.28, 0), icing)
		standing(parent, "Hole", 0.05, 0.08, cf * CFrame.new(x, 0.29, 0), Color3.fromRGB(60, 40, 30))
	end
	if withLabel then
		sticker(parent, Vector3.new(0.6, 0.16, 0.02), cf * CFrame.new(0, 0.15, -0.41), box, Color3.fromRGB(200, 60, 110), "DONUTS")
	end
end

local function buildBread(parent, cf, withLabel)
	piece(parent, "Loaf", Vector3.new(1.08, 0.34, 0.48), cf * CFrame.new(0, 0.17, 0), Color3.fromRGB(196, 140, 78), {Material = Enum.Material.Sand})
	local top = piece(parent, "Top", Vector3.new(1.08, 0.48, 0.48), cf * CFrame.new(0, 0.34, 0), Color3.fromRGB(206, 150, 85), {Material = Enum.Material.Sand})
	top.Shape = Enum.PartType.Cylinder
	piece(parent, "Bag", Vector3.new(1.16, 0.62, 0.56), cf * CFrame.new(0, 0.3, 0), Color3.fromRGB(245, 245, 245), {Transparency = 0.78})
	piece(parent, "Tie", Vector3.new(0.08, 0.14, 0.14), cf * CFrame.new(0.6, 0.3, 0), Color3.fromRGB(40, 90, 200))
	if withLabel then
		sticker(parent, Vector3.new(0.5, 0.24, 0.02), cf * CFrame.new(0, 0.3, -0.29), Color3.fromRGB(245, 245, 240), Color3.fromRGB(30, 70, 170), "WHITE\nBREAD")
	end
end

local function buildEggs(parent, cf, withLabel)
	local carton = Color3.fromRGB(176, 168, 150)
	piece(parent, "Tray", Vector3.new(1.1, 0.2, 0.5), cf * CFrame.new(0, 0.1, 0), carton, {Material = Enum.Material.Cardboard})
	for _, x in ipairs({-0.36, 0, 0.36}) do
		for _, z in ipairs({-0.12, 0.12}) do
			local egg = piece(parent, "Egg", Vector3.new(0.24, 0.24, 0.24), cf * CFrame.new(x, 0.27, z), Color3.fromRGB(236, 222, 196))
			egg.Shape = Enum.PartType.Ball
		end
	end
	piece(parent, "Lid", Vector3.new(1.1, 0.04, 0.5), cf * CFrame.new(0, 0.42, 0.36) * CFrame.Angles(math.rad(-65), 0, 0), carton, {Material = Enum.Material.Cardboard})
	if withLabel then
		sticker(parent, Vector3.new(0.62, 0.15, 0.02), cf * CFrame.new(0, 0.1, -0.26), carton, Color3.fromRGB(60, 45, 30), "FARM EGGS")
	end
end

local function buildMilk(parent, cf, withLabel)
	local white = Color3.fromRGB(240, 242, 245)
	local blue = Color3.fromRGB(40, 100, 200)
	piece(parent, "Carton", Vector3.new(0.44, 0.82, 0.44), cf * CFrame.new(0, 0.41, 0), white)
	piece(parent, "Band", Vector3.new(0.45, 0.3, 0.45), cf * CFrame.new(0, 0.48, 0), blue)
	for _, s in ipairs({-1, 1}) do
		piece(parent, "Gable", Vector3.new(0.44, 0.03, 0.32), cf * CFrame.new(0, 0.93, s * 0.11) * CFrame.Angles(math.rad(45 * s), 0, 0), white)
	end
	piece(parent, "Ridge", Vector3.new(0.44, 0.12, 0.04), cf * CFrame.new(0, 1.08, 0), white)
	if withLabel then
		sticker(parent, Vector3.new(0.34, 0.2, 0.02), cf * CFrame.new(0, 0.48, -0.235), blue, Color3.fromRGB(255, 255, 255), "MILK")
	end
end

local function buildSoup(parent, cf, withLabel)
	local red = Color3.fromRGB(190, 35, 30)
	local cream = Color3.fromRGB(238, 232, 220)
	standing(parent, "Can", 0.5, 0.38, cf * CFrame.new(0, 0.25, 0), Color3.fromRGB(175, 175, 180), {Material = Enum.Material.Metal})
	standing(parent, "LabelLow", 0.24, 0.39, cf * CFrame.new(0, 0.17, 0), red)
	standing(parent, "LabelHigh", 0.16, 0.39, cf * CFrame.new(0, 0.37, 0), cream)
	if withLabel then
		sticker(parent, Vector3.new(0.24, 0.12, 0.02), cf * CFrame.new(0, 0.37, -0.2), cream, red, "SOUP")
	end
end

local function buildCoffee(parent, cf, withLabel)
	local bag = Color3.fromRGB(58, 36, 24)
	local gold = Color3.fromRGB(205, 160, 70)
	piece(parent, "Bag", Vector3.new(0.58, 0.78, 0.34), cf * CFrame.new(0, 0.39, 0), bag, {Material = Enum.Material.Foil})
	piece(parent, "Fold", Vector3.new(0.6, 0.12, 0.18), cf * CFrame.new(0, 0.84, 0), bag, {Material = Enum.Material.Foil})
	piece(parent, "Band", Vector3.new(0.59, 0.2, 0.35), cf * CFrame.new(0, 0.46, 0), gold)
	if withLabel then
		sticker(parent, Vector3.new(0.44, 0.24, 0.02), cf * CFrame.new(0, 0.46, -0.18), gold, Color3.fromRGB(40, 25, 15), "MORNING\nCOFFEE")
	end
end

-- Coloca un modelo real de la Creator Store en el espacio de una unidad
local function placeAsset(template, parent, unitSize, cf)
	local m = template:Clone()
	if m:IsA("BasePart") then
		local wrap = Instance.new("Model")
		wrap.Name = template.Name
		m.Parent = wrap
		m = wrap
	end
	for _, dsc in ipairs(m:GetDescendants()) do
		if dsc:IsA("LuaSourceContainer") then
			dsc:Destroy()
		elseif dsc:IsA("BasePart") then
			dsc.Anchored = true
			dsc.CanCollide = false
			dsc.CanQuery = false
			dsc.CanTouch = false
		end
	end
	m.Parent = parent
	local _, size = m:GetBoundingBox()
	local factor = math.min(unitSize.X / size.X, unitSize.Y / size.Y, unitSize.Z / size.Z)
	if factor == factor and factor > 0 and math.abs(factor - 1) > 0.01 then
		pcall(function()
			m:ScaleTo(m:GetScale() * factor)
		end)
	end
	local box, newSize = m:GetBoundingBox()
	m:PivotTo(cf * CFrame.new(0, newSize.Y / 2, 0) * box:ToObjectSpace(m:GetPivot()))
	return m
end

---------------------------------------------------------------------
-- Muebles y objetos: modelo real de ReplicatedStorage.Assets.Props si existe; si no, piezas.
---------------------------------------------------------------------
local assetProps = nil
do
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	assetProps = assets and assets:FindFirstChild("Props")
end

-- Pieza de un objeto: se puede clicar (para reportar anomalias) pero no estorba al caminar
local function propPiece(parent, name, size, cf, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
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

-- Cilindro parado (clicable)
local function propCyl(parent, name, height, diameter, cf, color, props)
	local p = propPiece(parent, name, Vector3.new(height, diameter, diameter), cf * CFrame.Angles(0, 0, math.rad(90)), color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function propBall(parent, name, diameter, pos, color, props)
	local p = propPiece(parent, name, Vector3.new(diameter, diameter, diameter), CFrame.new(pos), color, props)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Clona el modelo, le quita lo que corre, suena o se puede usar, lo escala para que quepa en box y lo apoya
-- en cf (centro de la base; el frente del modelo queda hacia -Z de cf). Sus piezas quedan clicables.
local function fitAsset(template, parent, box, cf)
	local m = template:Clone()
	if m:IsA("BasePart") then
		local wrap = Instance.new("Model")
		m.Parent = wrap
		m = wrap
	end
	m.Name = "Asset"
	for _, dsc in ipairs(m:GetDescendants()) do
		if dsc:IsA("LuaSourceContainer") or dsc:IsA("ClickDetector") or dsc:IsA("ProximityPrompt") or dsc:IsA("Sound") or dsc:IsA("Humanoid") then
			dsc:Destroy()
		elseif dsc:IsA("BasePart") then
			dsc.Anchored = true
			dsc.CanCollide = false
			dsc.CanQuery = true
			dsc.CanTouch = false
		end
	end
	m.Parent = parent
	local _, size = m:GetBoundingBox()
	local factor = math.min(box.X / size.X, box.Y / size.Y, box.Z / size.Z)
	if factor == factor and factor > 0 and factor < math.huge and math.abs(factor - 1) > 0.01 then
		pcall(function()
			m:ScaleTo(m:GetScale() * factor)
		end)
	end
	local bb, newSize = m:GetBoundingBox()
	m:PivotTo(cf * CFrame.new(0, newSize.Y / 2, 0) * bb:ToObjectSpace(m:GetPivot()))
	return m
end

-- Arma el contenedor `name` con el modelo real `assetName` (si existe): una pieza Root invisible del tamaño
-- de la caja hace de PrimaryPart (y de choque si solid) y el modelo va adentro. Devuelve nil si no hay modelo.
local function assetProp(parent, name, assetName, box, cf, solid)
	local template = assetProps and assetProps:FindFirstChild(assetName)
	if not template or not (template:IsA("Model") or template:IsA("BasePart")) then
		return nil
	end
	local m = model(parent, name)
	local root = propPiece(m, "Root", box, cf * CFrame.new(0, box.Y / 2, 0), Color3.new(1, 1, 1), {Transparency = 1, CanQuery = false, CastShadow = false})
	root.CanCollide = solid == true
	m.PrimaryPart = root
	local ok = pcall(fitAsset, template, m, box, cf)
	if not ok then
		m:Destroy()
		return nil
	end
	return m
end

---------------------------------------------------------------------
-- Repisas metalicas de la tienda: tres secciones con letrero colgante
---------------------------------------------------------------------
local shelves = model(store, "Shelves")
part(shelves, "ShelfLow", Vector3.new(20, 0.3, 1.6), Vector3.new(0, 2, 9.2), SHELF, {Material = Enum.Material.Metal})
part(shelves, "ShelfMid", Vector3.new(20, 0.3, 1.6), Vector3.new(0, 4, 9.2), SHELF, {Material = Enum.Material.Metal})
part(shelves, "ShelfTop", Vector3.new(20, 0.3, 1.6), Vector3.new(0, 6, 9.2), SHELF, {Material = Enum.Material.Metal})
for i, x in ipairs({-10, -3.3, 3.3, 10}) do
	part(shelves, "Upright" .. i, Vector3.new(0.2, 6.4, 1.6), Vector3.new(x, 3.2, 9.2), Color3.fromRGB(70, 74, 80), {Material = Enum.Material.Metal})
end
deco(shelves, "BackPanel", Vector3.new(20, 6.2, 0.1), Vector3.new(0, 3.3, 9.95), Color3.fromRGB(58, 60, 64), {Material = Enum.Material.DiamondPlate})

local SECTIONS = {
	{"SignDrinks", "DRINKS", -6.65, Color3.fromRGB(30, 78, 140)},
	{"SignBread", "BREAD & SWEETS", 0, Color3.fromRGB(165, 105, 28)},
	{"SignSnacks", "SNACKS", 6.65, Color3.fromRGB(155, 35, 30)},
}
for _, s in ipairs(SECTIONS) do
	local pos = Vector3.new(s[3], 8.35, 8.5)
	textPanel(shelves, s[1], Vector3.new(5.6, 1.15, 0.12), facing(pos, Vector3.new(0, 0, -1)), s[4], Color3.fromRGB(250, 246, 235), s[2], SIGN_FONT, {LightInfluence = 0.25, Brightness = 1.6})
	for _, dx in ipairs({-2.5, 2.5}) do
		deco(shelves, s[1] .. "Wire", Vector3.new(0.04, 1.1, 0.04), Vector3.new(s[3] + dx, 9.45, 8.5), Color3.fromRGB(20, 20, 20))
	end
end

---------------------------------------------------------------------
-- Productos: cada uno tiene una pieza base invisible con su Id (ahi va el aviso de "Grab")
-- y adentro "Visual" con varias unidades. Estan en la tienda, en el cuarto frio y en la bodega.
---------------------------------------------------------------------
local products = folder(store, "Products")
local priceTags = folder(store, "PriceTags")
local assetProducts = nil
do
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	assetProducts = assets and assets:FindFirstChild("Products")
end

local TO_SHOP = Vector3.new(0, 0, -1)   -- repisas de la tienda y de la bodega: el frente mira hacia -Z
local TO_COOLER_DOOR = Vector3.new(-1, 0, 0) -- anaquel del cuarto frio: el frente mira hacia la puerta (-X)
local SLOTS = {
	{Id = "BubbleSoda", Name = "Bubble Soda", Price = "$1.99", Surface = Vector3.new(-6.65, 2.15, 9.2), Front = TO_SHOP, Width = 3.4, Depth = 1.5, TagZ = 0.86,
		Build = buildSoda, Unit = Vector3.new(0.5, 1.25, 0.5), Across = 5, Rows = 2, Stack = 1},
	{Id = "Bread", Name = "White Bread", Price = "$2.99", Surface = Vector3.new(0, 2.15, 9.2), Front = TO_SHOP, Width = 4.2, Depth = 1.5, TagZ = 0.86,
		Build = buildBread, Unit = Vector3.new(1.2, 0.62, 0.56), Across = 3, Rows = 2, Stack = 1},
	{Id = "Donuts", Name = "Donuts", Price = "$1.50", Surface = Vector3.new(0, 4.15, 9.2), Front = TO_SHOP, Width = 4.0, Depth = 1.5, TagZ = 0.86,
		Build = buildDonuts, Unit = Vector3.new(1.1, 0.4, 0.85), Across = 3, Rows = 1, Stack = 2},
	{Id = "CrunchyChips", Name = "Crunchy Chips", Price = "$2.49", Surface = Vector3.new(6.65, 2.15, 9.2), Front = TO_SHOP, Width = 4.0, Depth = 1.5, TagZ = 0.86,
		Build = buildChips, Unit = Vector3.new(0.75, 1.0, 0.32), Across = 4, Rows = 3, Stack = 1},
	{Id = "Cookies", Name = "Choco Cookies", Price = "$3.49", Surface = Vector3.new(6.65, 4.15, 9.2), Front = TO_SHOP, Width = 4.0, Depth = 1.5, TagZ = 0.86,
		Build = buildCookies, Unit = Vector3.new(0.95, 0.6, 0.4), Across = 3, Rows = 2, Stack = 2},
	{Id = "Milk", Name = "Milk", Price = "$2.50", Surface = Vector3.new(21.2, 2.7, -4.0), Front = TO_COOLER_DOOR, Width = 2.8, Depth = 1.5, TagZ = 0.86,
		Build = buildMilk, Unit = Vector3.new(0.5, 1.2, 0.5), Across = 4, Rows = 2, Stack = 1},
	{Id = "Eggs", Name = "Eggs", Price = "$3.00", Surface = Vector3.new(21.2, 2.7, -1.0), Front = TO_COOLER_DOOR, Width = 2.6, Depth = 1.5, TagZ = 0.86,
		Build = buildEggs, Unit = Vector3.new(1.15, 0.65, 0.55), Across = 2, Rows = 2, Stack = 1},
	{Id = "Soup", Name = "Tomato Soup", Price = "$1.79", Surface = Vector3.new(-19.6, 2.7, 10.4), Front = TO_SHOP, Width = 2.8, Depth = 1.1, TagZ = 0.66,
		Build = buildSoup, Unit = Vector3.new(0.42, 0.55, 0.42), Across = 5, Rows = 2, Stack = 2},
	{Id = "Coffee", Name = "Morning Coffee", Price = "$6.99", Surface = Vector3.new(-16.4, 2.7, 10.4), Front = TO_SHOP, Width = 2.8, Depth = 1.1, TagZ = 0.66,
		Build = buildCoffee, Unit = Vector3.new(0.62, 0.95, 0.38), Across = 4, Rows = 2, Stack = 1},
}

local function priceTag(name, price, cf)
	local p, l = textPanel(priceTags, "Tag" .. string.gsub(name, " ", ""), Vector3.new(2.3, 0.62, 0.04), cf,
		Color3.fromRGB(246, 243, 232), Color3.fromRGB(22, 22, 24), string.upper(name) .. "\n" .. price, TAG_FONT, {LightInfluence = 0.3, Brightness = 1.4})
	piece(priceTags, "TagStripe", Vector3.new(2.3, 0.08, 0.045), cf * CFrame.new(0, 0.27, 0), Color3.fromRGB(200, 40, 35))
	return p, l
end

local function fillSlot(container, s, build, template)
	local slotCF = facing(s.Surface, s.Front)
	local stepX = s.Width / s.Across
	local stepZ = if s.Rows > 1 then (s.Depth - s.Unit.Z) / (s.Rows - 1) else 0
	for r = 1, s.Rows do
		for i = 1, s.Across do
			for k = 1, s.Stack do
				local cf = slotCF * CFrame.new((i - (s.Across + 1) / 2) * stepX, (k - 1) * s.Unit.Y, -s.Depth / 2 + s.Unit.Z / 2 + (r - 1) * stepZ)
				local unit = Instance.new("Model")
				unit.Name = "Unit"
				unit.Parent = container
				if template then
					placeAsset(template, unit, s.Unit, cf)
				else
					build(unit, cf, r == 1 and k == 1)
				end
			end
		end
	end
	return slotCF
end

for _, s in ipairs(SLOTS) do
	local slotCF = facing(s.Surface, s.Front)
	local height = s.Unit.Y * s.Stack
	local base = part(products, s.Id, Vector3.new(s.Width, height, s.Depth), s.Surface, Color3.new(1, 1, 1),
		{Transparency = 1, CanCollide = false, CanTouch = false, CastShadow = false})
	base.CFrame = slotCF * CFrame.new(0, height / 2, 0)
	local visual = Instance.new("Model")
	visual.Name = "Visual"
	visual.Parent = base
	fillSlot(visual, s, s.Build, assetProducts and assetProducts:FindFirstChild(s.Id))
	priceTag(s.Name, s.Price, facing((slotCF * CFrame.new(0, -0.42, -s.TagZ)).Position, s.Front))
end

-- Mercaderia de relleno (solo adorno): agua en la seccion de bebidas y cajas arriba
local stock = folder(store, "Stock")
fillSlot(stock, {Surface = Vector3.new(-6.65, 4.15, 9.2), Front = TO_SHOP, Width = 3.4, Depth = 1.5, Unit = Vector3.new(0.5, 1.25, 0.5), Across = 5, Rows = 2, Stack = 1}, buildWater, nil)
for i, x in ipairs({-9, -4, 0, 4}) do
	deco(stock, "TopBox" .. i, Vector3.new(1.2, 0.9, 1.1), Vector3.new(x, 6.6, 9.3), CARDBOARD, {Material = Enum.Material.Cardboard})
end

-- SurfaceGui vacio en la cara Front de una pieza
local function frontGui(p, ppu, lightInfluence)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = ppu or 80
	set(sg, "LightInfluence", lightInfluence or 0.7)
	sg.Parent = p
	return sg
end

local function guiLabel(parent, name, text, pos, size, color, fontEnum, props)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Text = text
	l.TextColor3 = color
	l.Font = fontEnum
	l.TextScaled = true
	l.TextWrapped = true
	for k, v in pairs(props or {}) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function guiFrame(parent, name, pos, size, color, transparency, round, rotation)
	local f = Instance.new("Frame")
	f.Name = name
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

-- Manchas de humedad y una esquina rota (del color de la pared) sobre un papel viejo
local function ageSheet(sg, seed)
	for i = 1, 3 do
		local s = 0.12 + ((seed * 7 + i * 13) % 10) / 50
		guiFrame(sg, "Stain", UDim2.fromScale(((seed * 3 + i * 29) % 70) / 100, ((seed * 5 + i * 37) % 75) / 100), UDim2.fromScale(s, s * 0.8),
			Color3.fromRGB(110, 82, 45), 0.8, 1)
	end
	guiFrame(sg, "TornCorner", UDim2.fromScale(0.86, 0.9), UDim2.fromScale(0.3, 0.3), WALL, 0, nil, 40)
end

local function tape(parent, name, sheetCF, size, corner)
	piece(parent, name, Vector3.new(0.45, 0.14, 0.02), sheetCF * CFrame.new(corner * (size.X / 2 - 0.12), size.Y / 2 - 0.05, -0.03) * CFrame.Angles(0, 0, math.rad(corner * 25)),
		Color3.fromRGB(225, 220, 195), {Transparency = 0.35})
end

local INSIDE = Vector3.new(0, 0, 1) -- la pared del frente por dentro mira hacia quien atiende
local PAPER = Color3.fromRGB(214, 202, 170)
local INK = Color3.fromRGB(38, 30, 24)

---------------------------------------------------------------------
-- Reloj de agujas, viejo y con el vidrio rajado (StoreService.SetWallClock mueve las agujas)
---------------------------------------------------------------------
local clock = model(store, "WallClock")
local clockCF = facing(Vector3.new(-8.6, 7.7, -7.42), INSIDE)
local rim = piece(clock, "Rim", Vector3.new(0.18, 1.95, 1.95), clockCF * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(45, 32, 24), {Material = Enum.Material.Wood})
rim.Shape = Enum.PartType.Cylinder
local face = piece(clock, "Face", Vector3.new(0.06, 1.72, 1.72), clockCF * CFrame.new(0, 0, -0.07) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(206, 194, 160))
face.Shape = Enum.PartType.Cylinder
local dial = piece(clock, "Dial", Vector3.new(1.62, 1.62, 0.02), clockCF * CFrame.new(0, 0, -0.11), Color3.new(1, 1, 1), {Transparency = 1})
local dialGui = frontGui(dial, 120, 0.75)
for h = 1, 12 do
	local a = h / 12 * math.pi * 2
	guiLabel(dialGui, "N" .. h, tostring(h), UDim2.fromScale(0.5 + math.sin(a) * 0.4, 0.5 - math.cos(a) * 0.4), UDim2.fromScale(0.15, 0.15), INK, OLD_FONT,
		{AnchorPoint = Vector2.new(0.5, 0.5)})
end
guiFrame(dialGui, "Stain", UDim2.fromScale(0.55, 0.58), UDim2.fromScale(0.3, 0.22), Color3.fromRGB(110, 82, 45), 0.78, 1)
guiFrame(dialGui, "Stain2", UDim2.fromScale(0.15, 0.2), UDim2.fromScale(0.18, 0.14), Color3.fromRGB(90, 70, 40), 0.82, 1)
local hourHand = piece(clock, "HourHand", Vector3.new(0.09, 0.48, 0.03), clockCF, Color3.fromRGB(20, 16, 14))
local minuteHand = piece(clock, "MinuteHand", Vector3.new(0.06, 0.7, 0.03), clockCF, Color3.fromRGB(20, 16, 14))
-- Mismas cuentas que StoreService.SetWallClock: arranca en 10:00
hourHand.CFrame = clockCF * CFrame.Angles(0, 0, 10 / 12 * math.pi * 2) * CFrame.new(0, hourHand.Size.Y / 2 - 0.04, -0.15)
minuteHand.CFrame = clockCF * CFrame.new(0, minuteHand.Size.Y / 2 - 0.04, -0.17)
local cap = piece(clock, "Cap", Vector3.new(0.05, 0.12, 0.12), clockCF * CFrame.new(0, 0, -0.19) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(20, 16, 14))
cap.Shape = Enum.PartType.Cylinder
local clockGlass = piece(clock, "Glass", Vector3.new(0.03, 1.72, 1.72), clockCF * CFrame.new(0, 0, -0.22) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(220, 230, 235),
	{Material = Enum.Material.Glass, Transparency = 0.86})
clockGlass.Shape = Enum.PartType.Cylinder
piece(clock, "Crack", Vector3.new(0.02, 0.9, 0.02), clockCF * CFrame.new(0.28, 0.22, -0.24) * CFrame.Angles(0, 0, math.rad(35)), Color3.fromRGB(230, 235, 240), {Transparency = 0.4})
piece(clock, "Crack2", Vector3.new(0.02, 0.45, 0.02), clockCF * CFrame.new(0.05, 0.5, -0.24) * CFrame.Angles(0, 0, math.rad(-20)), Color3.fromRGB(230, 235, 240), {Transparency = 0.4})
clock.PrimaryPart = face

---------------------------------------------------------------------
-- Reglas del turno de noche (papel viejo con cinta)
---------------------------------------------------------------------
local rulesCF = facing(Vector3.new(-8.6, 4.7, -7.46), INSIDE)
local rulesSize = Vector3.new(2.3, 2.9, 0.03)
local rules = piece(store, "RulesSheet", rulesSize, rulesCF, PAPER)
local rulesGui = frontGui(rules, 90, 0.7)
guiLabel(rulesGui, "Title", "NIGHT SHIFT RULES", UDim2.fromScale(0.06, 0.04), UDim2.fromScale(0.88, 0.13), INK, TYPE_FONT)
guiLabel(rulesGui, "Body",
	"1. Check the book before you sell.\n2. Never open the gate after midnight.\n3. If the lights die, hide.\n4. If someone knocks twice, don't answer.\n5. Ms. Alice never comes at night.",
	UDim2.fromScale(0.07, 0.2), UDim2.fromScale(0.86, 0.72), INK, TYPE_FONT,
	{TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top})
guiFrame(rulesGui, "Underline", UDim2.fromScale(0.08, 0.79), UDim2.fromScale(0.62, 0.012), Color3.fromRGB(150, 25, 20), 0.2)
ageSheet(rulesGui, 3)
tape(store, "RulesTapeL", rulesCF, rulesSize, -1)
tape(store, "RulesTapeR", rulesCF, rulesSize, 1)

---------------------------------------------------------------------
-- Cartel de desaparecido
---------------------------------------------------------------------
local missingCF = facing(Vector3.new(7.4, 5.4, -7.46), INSIDE)
local missingSize = Vector3.new(2.1, 2.8, 0.03)
local missing = piece(store, "MissingPoster", missingSize, missingCF, Color3.fromRGB(222, 214, 192))
local missingGui = frontGui(missing, 90, 0.7)
guiLabel(missingGui, "Title", "MISSING", UDim2.fromScale(0.05, 0.03), UDim2.fromScale(0.9, 0.18), Color3.fromRGB(30, 22, 20), SIGN_FONT)
local photoBox = guiFrame(missingGui, "Photo", UDim2.fromScale(0.2, 0.23), UDim2.fromScale(0.6, 0.38), Color3.fromRGB(96, 94, 90))
guiFrame(photoBox, "Head", UDim2.fromScale(0.34, 0.12), UDim2.fromScale(0.32, 0.42), Color3.fromRGB(28, 28, 30), 0, 1)
guiFrame(photoBox, "Shoulders", UDim2.fromScale(0.12, 0.6), UDim2.fromScale(0.76, 0.5), Color3.fromRGB(28, 28, 30), 0, 0.45)
guiLabel(missingGui, "Ask", "HAVE YOU SEEN HIM?", UDim2.fromScale(0.06, 0.64), UDim2.fromScale(0.88, 0.11), Color3.fromRGB(30, 22, 20), SIGN_FONT)
guiLabel(missingGui, "Info", "Last seen near this store\nafter midnight.\nCall 555-0137", UDim2.fromScale(0.08, 0.77), UDim2.fromScale(0.84, 0.17), Color3.fromRGB(50, 40, 34), TYPE_FONT)
ageSheet(missingGui, 7)
tape(store, "MissingTapeL", missingCF, missingSize, -1)
tape(store, "MissingTapeR", missingCF, missingSize, 1)

---------------------------------------------------------------------
-- Anuncio viejo de refresco (la anomalia "Poster" le cambia el texto de Label)
---------------------------------------------------------------------
local posterCF = facing(Vector3.new(10.3, 5.6, -7.46), INSIDE)
local posterSize = Vector3.new(1.7, 2.6, 0.03)
local poster = piece(store, "Poster", posterSize, posterCF, Color3.fromRGB(138, 58, 50))
local posterGui = frontGui(poster, 90, 0.7)
guiFrame(posterGui, "Cap", UDim2.fromScale(0.3, 0.06), UDim2.fromScale(0.4, 0.26), Color3.fromRGB(200, 185, 150), 0, 1)
guiLabel(posterGui, "Label", "BUBBLE SODA\nFeel the bubbles!", UDim2.fromScale(0.06, 0.36), UDim2.fromScale(0.88, 0.5), Color3.fromRGB(236, 222, 190), SIGN_FONT)
guiFrame(posterGui, "Fade", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(235, 225, 200), 0.72)
ageSheet(posterGui, 11)
tape(store, "PosterTape", posterCF, posterSize, -1)

---------------------------------------------------------------------
-- Pared izquierda: pizarra de precios, calendario, foto y vela (miran hacia +X)
---------------------------------------------------------------------
local board = part(store, "PriceBoard", Vector3.new(0.2, 3, 3), Vector3.new(-11.9, 6, -4.5), Color3.fromRGB(30, 36, 32), {Material = Enum.Material.Slate})
local boardLabel, boardGui = surfaceText(board, Enum.NormalId.Right, "Donuts  $1.50\nEggs  $3.00\nMilk  $2.50", Color3.fromRGB(30, 36, 32), Color3.fromRGB(228, 228, 212), CHALK_FONT)
boardLabel.BackgroundTransparency = 1
boardLabel.Position = UDim2.fromScale(0.08, 0.3)
boardLabel.Size = UDim2.fromScale(0.84, 0.62)
set(boardGui, "LightInfluence", 0.6)
guiLabel(boardGui, "Title", "TODAY'S PRICES", UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.84, 0.18), Color3.fromRGB(235, 200, 120), CHALK_FONT)
for _, f in ipairs({
	{Vector3.new(0.12, 0.18, 3.25), Vector3.new(-11.86, 7.55, -4.5)},
	{Vector3.new(0.12, 0.18, 3.25), Vector3.new(-11.86, 4.45, -4.5)},
	{Vector3.new(0.12, 3.25, 0.18), Vector3.new(-11.86, 6, -6.05)},
	{Vector3.new(0.12, 3.25, 0.18), Vector3.new(-11.86, 6, -2.95)},
}) do
	deco(store, "BoardFrame", f[1], f[2], Color3.fromRGB(80, 55, 35), {Material = Enum.Material.Wood})
end

-- El calendario quedo en la pared derecha, entre el cuarto frio y el telefono (a la izquierda esta la ventana)
local calendar = part(store, "Calendar", Vector3.new(0.2, 2.5, 2), Vector3.new(11.9, 6, 0.75), Color3.fromRGB(222, 214, 196))
local monthLabel, calGui = surfaceText(calendar, Enum.NormalId.Left, "DECEMBER", Color3.fromRGB(222, 214, 196), Color3.fromRGB(150, 30, 28), SIGN_FONT)
monthLabel.BackgroundTransparency = 1
monthLabel.Position = UDim2.fromScale(0.08, 0.04)
monthLabel.Size = UDim2.fromScale(0.84, 0.2)
set(calGui, "LightInfluence", 0.7)
for day = 1, 31 do
	local col = (day - 1) % 7
	local row = math.floor((day - 1) / 7)
	local x, y = 0.06 + col * 0.126, 0.3 + row * 0.13
	guiLabel(calGui, "D" .. day, tostring(day), UDim2.fromScale(x, y), UDim2.fromScale(0.11, 0.1), INK, TAG_FONT)
	if day <= 18 then
		guiLabel(calGui, "X" .. day, "X", UDim2.fromScale(x, y), UDim2.fromScale(0.11, 0.1), Color3.fromRGB(170, 25, 20), TAG_FONT, {TextTransparency = 0.15})
	end
end
ageSheet(calGui, 5)

local photo = part(store, "Photo", Vector3.new(0.2, 2, 1.6), Vector3.new(-11.9, 6.2, 3.4), Color3.fromRGB(80, 55, 38), {Material = Enum.Material.Wood})
surfaceText(photo, Enum.NormalId.Right, "Ms. Alice :)", Color3.fromRGB(205, 192, 162), Color3.fromRGB(55, 38, 28))
-- Refri de bebidas contra la pared derecha (el frente de vidrio mira hacia -X). "Fridge" es el volumen de
-- vidrio (las anomalias lo usan); alrededor va el gabinete, adentro repisas con botellas y latas.
local FRIDGE_C = Vector3.new(10.7, 0, 4.8) -- centro de la base
local fridge = part(store, "Fridge", Vector3.new(2.3, 6.2, 2.4), Vector3.new(10.65, 3.6, 4.8), Color3.fromRGB(185, 210, 225),
	{Material = Enum.Material.Glass, Transparency = 0.72, CanCollide = true, CastShadow = false})
fridge.Reflectance = 0.12
local fridgeAsset = assetProp(store, "FridgeModel", "Fridge", Vector3.new(2.5, 7.4, 2.7), facing(FRIDGE_C, Vector3.new(-1, 0, 0)), false)
if fridgeAsset then
	fridge.Transparency = 0.92
else
	local cab = model(store, "FridgeCabinet")
	local BODY = Color3.fromRGB(32, 34, 38)
	local TRIM = Color3.fromRGB(150, 155, 160)
	piece(cab, "Back", Vector3.new(0.15, 7.4, 2.7), CFrame.new(11.88, 3.7, 4.8), BODY, {Material = Enum.Material.Metal})
	for _, z in ipairs({3.52, 6.08}) do
		piece(cab, "Side", Vector3.new(2.5, 7.4, 0.14), CFrame.new(10.7, 3.7, z), BODY, {Material = Enum.Material.Metal})
	end
	local base = piece(cab, "Base", Vector3.new(2.5, 0.5, 2.7), CFrame.new(10.7, 0.25, 4.8), Color3.fromRGB(24, 25, 28), {Material = Enum.Material.Metal})
	local grille = frontGui(base, 40, 0.8)
	grille.Face = Enum.NormalId.Left
	for i = 0, 5 do
		guiFrame(grille, "Slot" .. i, UDim2.fromScale(0.06, 0.15 + i * 0.12), UDim2.fromScale(0.88, 0.05), Color3.fromRGB(8, 8, 10))
	end
	-- Letrero luminoso de arriba
	local header = piece(cab, "FridgeFrame", Vector3.new(2.5, 0.8, 2.7), CFrame.new(10.7, 7.1, 4.8), Color3.fromRGB(150, 20, 24), {Material = Enum.Material.Metal})
	local hl, hg = surfaceText(header, Enum.NormalId.Left, "ICE COLD DRINKS", Color3.fromRGB(150, 20, 24), Color3.fromRGB(255, 245, 225), SIGN_FONT)
	set(hg, "LightInfluence", 0.15)
	set(hg, "Brightness", 1.4)
	hl.BackgroundTransparency = 1
	-- Marco de las dos puertas de vidrio y sus jaladeras
	for _, z in ipairs({3.62, 4.8, 5.98}) do
		piece(cab, "DoorFrame", Vector3.new(0.12, 6.2, 0.16), CFrame.new(9.47, 3.6, z), TRIM, {Material = Enum.Material.Metal})
	end
	for _, y in ipairs({0.55, 6.65}) do
		piece(cab, "DoorFrame", Vector3.new(0.12, 0.16, 2.5), CFrame.new(9.47, y, 4.8), TRIM, {Material = Enum.Material.Metal})
	end
	for _, z in ipairs({4.62, 4.98}) do
		piece(cab, "Handle", Vector3.new(0.1, 1.8, 0.07), CFrame.new(9.36, 3.7, z), Color3.fromRGB(200, 204, 208), {Material = Enum.Material.Metal})
	end
	-- Repisas de alambre con bebidas de colores (los nombres Bottle/Can los usa la anomalia de las bebidas)
	local stockModel = model(store, "FridgeStock")
	local function bottle(pos, h, d, body, label, capColor)
		standing(stockModel, "Bottle", h * 0.72, d, CFrame.new(pos + Vector3.new(0, h * 0.36, 0)), body, {Material = Enum.Material.Glass, Transparency = 0.2})
		standing(stockModel, "Label", h * 0.3, d + 0.02, CFrame.new(pos + Vector3.new(0, h * 0.34, 0)), label)
		standing(stockModel, "Neck", h * 0.22, d * 0.42, CFrame.new(pos + Vector3.new(0, h * 0.83, 0)), body, {Material = Enum.Material.Glass, Transparency = 0.2})
		standing(stockModel, "Cap", h * 0.06, d * 0.46, CFrame.new(pos + Vector3.new(0, h * 0.97, 0)), capColor)
	end
	local function can(pos, color)
		standing(stockModel, "Can", 0.46, 0.27, CFrame.new(pos + Vector3.new(0, 0.23, 0)), color, {Material = Enum.Material.Metal})
		standing(stockModel, "Rim", 0.03, 0.22, CFrame.new(pos + Vector3.new(0, 0.475, 0)), Color3.fromRGB(190, 194, 198), {Material = Enum.Material.Metal})
	end
	local COLA, LIME, ORANGE, GRAPE = Color3.fromRGB(70, 22, 14), Color3.fromRGB(110, 190, 70), Color3.fromRGB(235, 120, 25), Color3.fromRGB(110, 45, 130)
	local RED, WHITE, BLUE, SILVER = Color3.fromRGB(190, 25, 30), Color3.fromRGB(235, 235, 230), Color3.fromRGB(30, 80, 170), Color3.fromRGB(190, 195, 200)
	local SHELF_Y = {0.62, 2.05, 3.5, 4.95}
	for _, y in ipairs(SHELF_Y) do
		piece(cab, "Rack", Vector3.new(2.1, 0.05, 2.25), CFrame.new(10.75, y, 4.8), Color3.fromRGB(170, 175, 180), {Material = Enum.Material.Metal})
		piece(cab, "PriceStrip", Vector3.new(0.04, 0.12, 2.25), CFrame.new(9.71, y - 0.02, 4.8), Color3.fromRGB(235, 200, 50))
	end
	for row = 0, 1 do
		local x = 10.05 + row * 0.6
		-- Abajo: botellas grandes de refresco
		for i = 0, 3 do
			local z = 3.95 + i * 0.57
			bottle(Vector3.new(x, SHELF_Y[1] + 0.03, z), 1.25, 0.44, if i % 2 == 0 then COLA else LIME, if i % 2 == 0 then RED else Color3.fromRGB(30, 120, 50), RED)
		end
		-- Botellas chicas de sabores
		for i = 0, 5 do
			local z = 3.85 + i * 0.38
			local flavor = ({COLA, ORANGE, LIME, GRAPE, COLA, ORANGE})[i + 1]
			bottle(Vector3.new(x, SHELF_Y[2] + 0.03, z), 0.95, 0.3, flavor, if flavor == COLA then RED else WHITE, Color3.fromRGB(30, 30, 30))
		end
		-- Latas apiladas
		for i = 0, 5 do
			local z = 3.85 + i * 0.38
			local color = ({RED, BLUE, SILVER, RED, BLUE, Color3.fromRGB(30, 30, 32)})[i + 1]
			can(Vector3.new(x, SHELF_Y[3] + 0.03, z), color)
			can(Vector3.new(x, SHELF_Y[3] + 0.51, z), color)
		end
		-- Arriba: agua y bebidas energeticas
		for i = 0, 5 do
			local z = 3.85 + i * 0.38
			if i % 3 == 2 then
				can(Vector3.new(x, SHELF_Y[4] + 0.03, z), Color3.fromRGB(40, 200, 90))
			else
				bottle(Vector3.new(x, SHELF_Y[4] + 0.03, z), 1.0, 0.3, Color3.fromRGB(200, 225, 240), BLUE, BLUE)
			end
		end
	end
end

-- Pieza delgada de a hasta b (palos, cables)
local function rod(parent, name, a, b, thick, color, props)
	local d = b - a
	local mid = (a + b) / 2
	local cf = if math.abs(d.X) + math.abs(d.Z) < 1e-3 then CFrame.new(mid) else CFrame.lookAt(mid, b) * CFrame.Angles(math.rad(90), 0, 0)
	return piece(parent, name, Vector3.new(thick, d.Magnitude, thick), cf, color, props)
end

-- Vela de la repisa junto a la foto (apagada: las velas prendidas son una anomalia).
-- "Candle" es una pieza invisible del tamaño de la vela para que se pueda clicar y medir.
part(store, "CandleShelf", Vector3.new(0.8, 0.15, 1.2), Vector3.new(-11.6, 4.6, 3.4), WOOD, {Material = Enum.Material.Wood})
if not assetProp(store, "Candle", "Candle", Vector3.new(0.4, 0.8, 0.4), facing(Vector3.new(-11.6, 4.675, 3.4), Vector3.new(1, 0, 0))) then
	local WAX = Color3.fromRGB(232, 224, 204)
	part(store, "Candle", Vector3.new(0.3, 0.7, 0.3), Vector3.new(-11.6, 5.03, 3.4), WAX, {Transparency = 1, CanCollide = false, CanTouch = false})
	standing(store, "CandleSaucer", 0.05, 0.55, CFrame.new(-11.6, 4.7, 3.4), Color3.fromRGB(160, 120, 55), {Material = Enum.Material.Metal})
	standing(store, "CandleWax", 0.62, 0.3, CFrame.new(-11.6, 5.035, 3.4), WAX)
	standing(store, "CandleTop", 0.04, 0.24, CFrame.new(-11.6, 5.35, 3.4), Color3.fromRGB(215, 205, 180))
	piece(store, "CandleWick", Vector3.new(0.03, 0.12, 0.03), CFrame.new(-11.6, 5.41, 3.4), Color3.fromRGB(20, 18, 16))
	piece(store, "CandleDrip", Vector3.new(0.06, 0.22, 0.06), CFrame.new(-11.46, 5.22, 3.38), WAX)
	piece(store, "CandleDrip", Vector3.new(0.05, 0.14, 0.05), CFrame.new(-11.62, 5.26, 3.54), WAX)
end

-- Radio viejo de madera en la repisa de arriba (mira hacia la tienda)
if not assetProp(store, "Radio", "Radio", Vector3.new(1.5, 1.0, 0.7), facing(Vector3.new(8, 6.15, 9.2), TO_SHOP)) then
	local radio = model(store, "Radio")
	local body = propPiece(radio, "Body", Vector3.new(1.4, 0.8, 0.6), CFrame.new(8, 6.55, 9.2), Color3.fromRGB(95, 60, 40), {Material = Enum.Material.Wood})
	radio.PrimaryPart = body
	propPiece(radio, "Grille", Vector3.new(0.72, 0.56, 0.02), CFrame.new(8.25, 6.55, 8.895), Color3.fromRGB(58, 46, 34), {Material = Enum.Material.Fabric})
	local radioDial = propPiece(radio, "Dial", Vector3.new(0.46, 0.26, 0.03), CFrame.new(7.68, 6.7, 8.89), Color3.fromRGB(60, 58, 45))
	local radioGui = frontGui(radioDial, 120, 0.6)
	for i = 0, 6 do
		guiFrame(radioGui, "Tick" .. i, UDim2.fromScale(0.1 + i * 0.13, 0.25), UDim2.fromScale(0.02, if i % 2 == 0 then 0.4 else 0.25), Color3.fromRGB(210, 190, 140))
	end
	guiFrame(radioGui, "Needle", UDim2.fromScale(0.42, 0.1), UDim2.fromScale(0.025, 0.8), Color3.fromRGB(190, 40, 30))
	for _, x in ipairs({7.54, 7.82}) do
		frontDisc(radio, "Knob", 0.08, 0.17, CFrame.new(x, 6.38, 8.87), Color3.fromRGB(30, 26, 22))
	end
	piece(radio, "Handle", Vector3.new(1.0, 0.06, 0.08), CFrame.new(8, 7.06, 9.2), Color3.fromRGB(40, 30, 22))
	for _, x in ipairs({7.52, 8.48}) do
		piece(radio, "HandlePost", Vector3.new(0.06, 0.12, 0.08), CFrame.new(x, 7.0, 9.2), Color3.fromRGB(40, 30, 22))
	end
	rod(radio, "Antenna", Vector3.new(8.6, 6.95, 9.35), Vector3.new(9.1, 8.0, 9.4), 0.04, Color3.fromRGB(170, 172, 175), {Material = Enum.Material.Metal})
end

-- Pared derecha: telefono de pared (mira hacia -X), con el auricular colgado y una nota con el numero de la dueña
if not assetProp(store, "Phone", "Phone", Vector3.new(0.5, 1.3, 1.0), facing(Vector3.new(11.8, 4.35, 2.45), Vector3.new(-1, 0, 0))) then
	local phone = model(store, "Phone")
	local BEIGE = Color3.fromRGB(205, 194, 168)
	local base = propPiece(phone, "Base", Vector3.new(0.3, 1, 0.6), CFrame.new(12, 5, 2.6), BEIGE)
	phone.PrimaryPart = base
	local keys = frontGui(base, 100, 0.6)
	keys.Face = Enum.NormalId.Left
	for row = 0, 3 do
		for col = 0, 2 do
			guiFrame(keys, "Key", UDim2.fromScale(0.18 + col * 0.24, 0.3 + row * 0.15), UDim2.fromScale(0.18, 0.1), Color3.fromRGB(235, 230, 215), 0, 0.2)
		end
	end
	guiFrame(keys, "Screen", UDim2.fromScale(0.15, 0.08), UDim2.fromScale(0.7, 0.14), Color3.fromRGB(70, 90, 70))
	local receiver = propPiece(phone, "Receiver", Vector3.new(0.3, 1.1, 0.3), CFrame.new(11.8, 5.1, 2.2), BEIGE)
	for _, dy in ipairs({0.42, -0.42}) do
		propPiece(phone, "ReceiverCup", Vector3.new(0.12, 0.3, 0.36), receiver.CFrame * CFrame.new(-0.18, dy, 0), BEIGE)
	end
	local CORD = Color3.fromRGB(30, 28, 26)
	rod(phone, "Cord", Vector3.new(11.8, 4.55, 2.2), Vector3.new(11.82, 3.75, 2.35), 0.07, CORD)
	rod(phone, "Cord", Vector3.new(11.82, 3.75, 2.35), Vector3.new(11.86, 3.9, 2.55), 0.07, CORD)
	rod(phone, "Cord", Vector3.new(11.86, 3.9, 2.55), Vector3.new(11.88, 4.5, 2.62), 0.07, CORD)
	local note = textPanel(store, "PhoneNote", Vector3.new(0.42, 0.42, 0.01), facing(Vector3.new(11.96, 5.75, 3.15), Vector3.new(-1, 0, 0)),
		Color3.fromRGB(245, 225, 120), INK, "ALICE\n555-0142", TYPE_FONT, {LightInfluence = 0.7})
	note.CFrame = note.CFrame * CFrame.Angles(0, 0, math.rad(6))
end

-- Pared del frente por dentro: gancho
part(store, "Hook", Vector3.new(0.15, 0.4, 0.15), Vector3.new(5.5, 7.6, -7.4), METAL, {Material = Enum.Material.Metal})

-- Planta de verdad en la esquina: maceta de barro, tierra, tres tallos y hojas largas que se doblan.
-- "Pot" y "Leaves" son los nombres que buscan las anomalias.
local PLANT_C = Vector3.new(-10.3, 0, -6.0)
if not assetProp(store, "Plant", "Plant", Vector3.new(2.4, 4.6, 2.4), facing(PLANT_C, Vector3.new(1, 0, 1).Unit), true) then
	local plant = model(store, "Plant")
	local CLAY = Color3.fromRGB(158, 84, 56)
	propCyl(plant, "Saucer", 0.08, 1.6, CFrame.new(PLANT_C + Vector3.new(0, 0.04, 0)), Color3.fromRGB(128, 66, 44))
	propCyl(plant, "PotFoot", 0.36, 1.12, CFrame.new(PLANT_C + Vector3.new(0, 0.26, 0)), CLAY)
	local pot = propCyl(plant, "Pot", 0.85, 1.35, CFrame.new(PLANT_C + Vector3.new(0, 0.85, 0)), CLAY, {CanCollide = true})
	plant.PrimaryPart = pot
	propCyl(plant, "PotRim", 0.16, 1.5, CFrame.new(PLANT_C + Vector3.new(0, 1.28, 0)), Color3.fromRGB(170, 92, 62))
	propCyl(plant, "Soil", 0.05, 1.32, CFrame.new(PLANT_C + Vector3.new(0, 1.32, 0)), Color3.fromRGB(52, 38, 28), {Material = mat("Ground", Enum.Material.Sand)})
	local LEAF = {Color3.fromRGB(46, 104, 48), Color3.fromRGB(62, 128, 58), Color3.fromRGB(38, 88, 44), Color3.fromRGB(80, 136, 60)}
	local TIP = {Color3.fromRGB(58, 118, 52), Color3.fromRGB(96, 140, 62), Color3.fromRGB(122, 140, 66)}
	local named = false
	local function spray(top, count, size, spin, lift)
		for k = 1, count do
			local yaw = (k / count) * math.pi * 2 + spin
			local tilt = math.rad(lift + (k % 3) * 14)
			-- Las hojas que apuntan a las paredes son mas cortas (la planta esta en la esquina)
			local toRoom = (math.sin(yaw) + math.cos(yaw)) / math.sqrt(2)
			local len = size * (0.6 + 0.2 * (toRoom + 1))
			local frame = CFrame.new(top) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(tilt, 0, 0)
			local name = if named then "Leaf" else "Leaves"
			named = true
			propPiece(plant, name, Vector3.new(0.3, len, 0.04), frame * CFrame.new(0, len / 2, 0), LEAF[(k % #LEAF) + 1])
			local tip = frame * CFrame.new(0, len, 0) * CFrame.Angles(math.rad(32), 0, 0)
			propPiece(plant, "Leaf", Vector3.new(0.22, len * 0.6, 0.04), tip * CFrame.new(0, len * 0.3, 0), TIP[(k % #TIP) + 1])
		end
	end
	-- Tallos (de la tierra hacia afuera) con un ramo de hojas arriba de cada uno
	for i, s in ipairs({
		{Vector3.new(-0.15, 0, 0.1), Vector3.new(-0.1, 1.6, 0.35), 0.95},
		{Vector3.new(0.18, 0, -0.05), Vector3.new(0.4, 2.3, 0.05), 1.05},
		{Vector3.new(0, 0, -0.22), Vector3.new(0.15, 2.9, -0.1), 1.15},
	}) do
		local from = PLANT_C + Vector3.new(0, 1.34, 0) + s[1]
		local to = PLANT_C + Vector3.new(0, 1.34, 0) + s[2]
		rod(plant, "Stem", from, to, 0.12, Color3.fromRGB(112, 92, 62), {Material = Enum.Material.Wood})
		spray(to, 8, s[3], i * 0.7, 26)
	end
	-- Hojas bajas que salen de la tierra
	spray(PLANT_C + Vector3.new(0, 1.36, 0), 6, 0.9, 0.3, 58)
	deco(store, "FallenLeaf", Vector3.new(0.28, 0.02, 0.55), PLANT_C + Vector3.new(1.1, 0.02, 0.6), Color3.fromRGB(120, 100, 50), {CFrame = CFrame.new(PLANT_C + Vector3.new(1.1, 0.02, 0.6)) * CFrame.Angles(0, 0.7, 0)})
end

-- Silla de madera con cojin viejo, mirando hacia la ventanilla. "Seat" es la pieza principal.
if not assetProp(store, "Chair", "Chair", Vector3.new(1.8, 3.6, 1.8), facing(Vector3.new(6, 0, -4), Vector3.new(0, 0, -1)), true) then
	local chair = model(store, "Chair")
	local W = Color3.fromRGB(96, 66, 44)
	local seat = propPiece(chair, "Seat", Vector3.new(1.6, 0.18, 1.5), CFrame.new(6, 1.55, -4.05), W, {Material = Enum.Material.Wood, CanCollide = true})
	chair.PrimaryPart = seat
	local first = true
	for _, dx in ipairs({-0.68, 0.68}) do
		for _, dz in ipairs({-0.62, 0.62}) do
			propPiece(chair, if first then "Legs" else "Leg", Vector3.new(0.14, 1.46, 0.14), CFrame.new(6 + dx, 0.73, -4.05 + dz), W, {Material = Enum.Material.Wood})
			first = false
		end
		propPiece(chair, "Post", Vector3.new(0.14, 1.75, 0.14), CFrame.new(6 + dx, 2.52, -3.43), W, {Material = Enum.Material.Wood})
		propPiece(chair, "Stretcher", Vector3.new(0.08, 0.08, 1.24), CFrame.new(6 + dx, 0.38, -4.05), W, {Material = Enum.Material.Wood})
	end
	propPiece(chair, "Back", Vector3.new(1.5, 0.28, 0.1), CFrame.new(6, 3.25, -3.43), W, {Material = Enum.Material.Wood})
	for _, dx in ipairs({-0.38, 0, 0.38}) do
		propPiece(chair, "Slat", Vector3.new(0.16, 1.25, 0.06), CFrame.new(6 + dx, 2.45, -3.43), W, {Material = Enum.Material.Wood})
	end
	propPiece(chair, "Cushion", Vector3.new(1.35, 0.12, 1.25), CFrame.new(6, 1.7, -4.12) * CFrame.Angles(0, math.rad(4), 0), Color3.fromRGB(128, 48, 42), {Material = Enum.Material.Fabric})
end

-- Escoba recargada en la pared del frente, detras del mostrador (no tapa letreros ni la pizarra)
if not assetProp(store, "Broom", "Broom", Vector3.new(1.2, 5.6, 1.2), facing(Vector3.new(-6.2, 0, -6.9), INSIDE)) then
	local broom = model(store, "Broom")
	local stick = rod(broom, "Stick", Vector3.new(-6.0, 0.95, -6.85), Vector3.new(-6.35, 5.6, -7.38), 0.14, Color3.fromRGB(150, 115, 70), {Material = Enum.Material.Wood})
	stick.CanQuery = true
	broom.PrimaryPart = stick
	local headCF = CFrame.new(-5.98, 0.4, -6.8) * CFrame.Angles(0, math.rad(-6), 0)
	propPiece(broom, "Head", Vector3.new(1.1, 0.75, 0.32), headCF, Color3.fromRGB(176, 150, 72), {Material = Enum.Material.Fabric})
	propPiece(broom, "Ferrule", Vector3.new(1.14, 0.18, 0.38), headCF * CFrame.new(0, 0.46, 0), Color3.fromRGB(150, 40, 35))
end

-- Maquina de chicles: pie cromado, cuerpo rojo con la ranura de monedas y globo de vidrio lleno
if not assetProp(store, "GumMachine", "GumballMachine", Vector3.new(1.7, 4.9, 1.7), facing(Vector3.new(-10.6, 0, -3), Vector3.new(1, 0, 0)), true) then
	local gum = model(store, "GumMachine")
	local RED = Color3.fromRGB(175, 25, 25)
	local CHROME = Color3.fromRGB(185, 188, 192)
	propCyl(gum, "Foot", 0.12, 1.2, CFrame.new(-10.6, 0.06, -3), Color3.fromRGB(40, 40, 44), {Material = Enum.Material.Metal})
	propCyl(gum, "Stand", 2.2, 0.22, CFrame.new(-10.6, 1.22, -3), CHROME, {Material = Enum.Material.Metal, CanCollide = true})
	local body = propPiece(gum, "Body", Vector3.new(0.95, 0.75, 0.95), CFrame.new(-10.6, 2.7, -3), RED, {Material = Enum.Material.Metal, CanCollide = true})
	gum.PrimaryPart = body
	propPiece(gum, "CoinPlate", Vector3.new(0.04, 0.36, 0.42), CFrame.new(-10.11, 2.78, -3), CHROME, {Material = Enum.Material.Metal})
	local knobCF = CFrame.new(-10.06, 2.78, -3) * CFrame.Angles(0, math.rad(90), 0)
	frontDisc(gum, "Knob", 0.08, 0.24, knobCF, CHROME, {Material = Enum.Material.Metal})
	propPiece(gum, "Chute", Vector3.new(0.05, 0.18, 0.26), CFrame.new(-10.11, 2.45, -3), Color3.fromRGB(25, 25, 28))
	propCyl(gum, "Collar", 0.1, 1.0, CFrame.new(-10.6, 3.12, -3), CHROME, {Material = Enum.Material.Metal})
	propBall(gum, "Glass", 1.5, Vector3.new(-10.6, 3.9, -3), Color3.fromRGB(220, 240, 255), {Material = Enum.Material.Glass, Transparency = 0.65, CastShadow = false})
	propCyl(gum, "Cap", 0.18, 0.55, CFrame.new(-10.6, 4.68, -3), RED, {Material = Enum.Material.Metal})
	propBall(gum, "Lid", 0.18, Vector3.new(-10.6, 4.82, -3), CHROME, {Material = Enum.Material.Metal})
	local balls = folder(gum, "Balls")
	local BALL_COLORS = {Color3.fromRGB(220, 70, 70), Color3.fromRGB(70, 160, 220), Color3.fromRGB(230, 190, 55), Color3.fromRGB(95, 185, 95),
		Color3.fromRGB(220, 125, 180), Color3.fromRGB(240, 240, 235), Color3.fromRGB(240, 140, 50)}
	local n = 0
	for layer, dy in ipairs({-0.56, -0.32, -0.08, 0.16}) do
		local r = math.sqrt(0.68 * 0.68 - dy * dy) - 0.15
		local count = if layer == 4 then 7 else math.max(4, math.floor(2 * math.pi * r / 0.28))
		for k = 1, count do
			local a = k / count * math.pi * 2 + layer * 0.4
			n += 1
			local rr = if layer == 4 then r * 0.7 else r
			propBall(balls, "Ball", 0.26, Vector3.new(-10.6 + math.cos(a) * rr, 3.9 + dy, -3 + math.sin(a) * rr), BALL_COLORS[(n % #BALL_COLORS) + 1])
		end
		if layer > 1 then
			for k = 1, 3 do
				local a = k / 3 * math.pi * 2 + layer
				n += 1
				propBall(balls, "Ball", 0.26, Vector3.new(-10.6 + math.cos(a) * r * 0.4, 3.9 + dy, -3 + math.sin(a) * r * 0.4), BALL_COLORS[(n % #BALL_COLORS) + 1])
			end
		end
	end
end

-- Caja registradora (mira a quien atiende, +Z): base con cajon, teclado inclinado, pantalla y ticket
if not assetProp(store, "Register", "Register", Vector3.new(1.5, 1.3, 1.2), facing(Vector3.new(-2.8, 2.32, -6.5), INSIDE)) then
	local register = model(store, "Register")
	local DARK = Color3.fromRGB(45, 46, 50)
	local body = propPiece(register, "Body", Vector3.new(1.45, 0.34, 1.12), CFrame.new(-2.8, 2.49, -6.5), DARK, {Material = Enum.Material.Metal})
	register.PrimaryPart = body
	local drawer = propPiece(register, "Drawer", Vector3.new(1.2, 0.26, 1.0), CFrame.new(-2.8, 2.47, -6.43), Color3.fromRGB(70, 70, 75), {Material = Enum.Material.Metal})
	local dg = frontGui(drawer, 80, 0.7)
	dg.Face = Enum.NormalId.Back
	guiFrame(dg, "Pull", UDim2.fromScale(0.35, 0.35), UDim2.fromScale(0.3, 0.25), Color3.fromRGB(150, 150, 155), 0, 0.3)
	guiFrame(dg, "Lock", UDim2.fromScale(0.82, 0.3), UDim2.fromScale(0.06, 0.4), Color3.fromRGB(190, 170, 90), 0, 1)
	local deck = propPiece(register, "Keys", Vector3.new(1.3, 0.14, 0.72), CFrame.new(-2.8, 2.74, -6.32) * CFrame.Angles(math.rad(14), 0, 0), Color3.fromRGB(60, 62, 66))
	local kg = frontGui(deck, 60, 0.7)
	kg.Face = Enum.NormalId.Top
	for row = 0, 3 do
		for col = 0, 5 do
			local tint = if col >= 4 then Color3.fromRGB(190, 70, 55) else Color3.fromRGB(215, 212, 200)
			guiFrame(kg, "K", UDim2.fromScale(0.06 + col * 0.15, 0.1 + row * 0.21), UDim2.fromScale(0.12, 0.16), tint, 0, 0.2)
		end
	end
	propPiece(register, "Riser", Vector3.new(0.9, 0.5, 0.35), CFrame.new(-2.8, 2.91, -6.88), DARK, {Material = Enum.Material.Metal})
	local screen = propPiece(register, "Display", Vector3.new(0.8, 0.28, 0.05), CFrame.new(-2.8, 3.25, -6.75) * CFrame.Angles(math.rad(-10), 0, 0), Color3.fromRGB(20, 26, 22))
	local sg = frontGui(screen, 120, 0.1)
	sg.Face = Enum.NormalId.Back
	guiLabel(sg, "Total", "$ 0.00", UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.9, 0.8), Color3.fromRGB(120, 255, 140), TAG_FONT)
	propPiece(register, "Printer", Vector3.new(0.4, 0.22, 0.35), CFrame.new(-2.25, 2.77, -6.88), DARK, {Material = Enum.Material.Metal})
	piece(register, "Receipt", Vector3.new(0.26, 0.4, 0.01), CFrame.new(-2.25, 3.0, -6.72) * CFrame.Angles(math.rad(-25), 0, 0), Color3.fromRGB(240, 238, 228))
end

-- Gato de la suerte de ceramica junto al cuaderno (saluda a quien atiende)
if not assetProp(store, "LuckyCat", "LuckyCat", Vector3.new(0.7, 1.05, 0.6), facing(Vector3.new(3.6, 2.32, -6.0), INSIDE)) then
	local luckyCat = model(store, "LuckyCat")
	local CERAMIC = Color3.fromRGB(245, 240, 228)
	propPiece(luckyCat, "Base", Vector3.new(0.62, 0.1, 0.5), CFrame.new(3.6, 2.37, -6.0), Color3.fromRGB(170, 30, 30))
	local body = propPiece(luckyCat, "Body", Vector3.new(0.56, 0.5, 0.44), CFrame.new(3.6, 2.67, -6.0), CERAMIC)
	body.Reflectance = 0.06
	luckyCat.PrimaryPart = body
	propBall(luckyCat, "Head", 0.5, Vector3.new(3.6, 3.12, -6.0), CERAMIC, {Reflectance = 0.06})
	for _, dx in ipairs({-0.15, 0.15}) do
		propPiece(luckyCat, "Ear", Vector3.new(0.14, 0.14, 0.07), CFrame.new(3.6 + dx, 3.35, -6.02) * CFrame.Angles(0, 0, math.rad(45)), CERAMIC)
		piece(luckyCat, "Eye", Vector3.new(0.07, 0.04, 0.02), CFrame.new(3.6 + dx * 0.65, 3.16, -5.765), Color3.fromRGB(20, 18, 16))
	end
	propPiece(luckyCat, "Face", Vector3.new(0.42, 0.06, 0.4), CFrame.new(3.6, 2.9, -6.0), Color3.fromRGB(190, 40, 40))
	propBall(luckyCat, "Bell", 0.12, Vector3.new(3.6, 2.86, -5.78), Color3.fromRGB(225, 185, 60), {Material = Enum.Material.Metal})
	propPiece(luckyCat, "Coin", Vector3.new(0.2, 0.28, 0.04), CFrame.new(3.6, 2.62, -5.77), Color3.fromRGB(220, 180, 60), {Material = Enum.Material.Metal})
	propPiece(luckyCat, "Paw", Vector3.new(0.16, 0.36, 0.16), CFrame.new(3.88, 3.12, -5.9) * CFrame.Angles(0, 0, math.rad(-10)), CERAMIC)
	piece(luckyCat, "Nose", Vector3.new(0.05, 0.035, 0.02), CFrame.new(3.6, 3.09, -5.755), Color3.fromRGB(220, 120, 130))
end

-- Desorden de tienda real (lejos de las puertas y de las entradas)
local clutter = folder(store, "Clutter")
deco(clutter, "Doormat", Vector3.new(3, 0.05, 1.4), Vector3.new(0, 0.03, -4.6), Color3.fromRGB(60, 45, 40), {Material = Enum.Material.Carpet})

-- Bote de basura con bolsa y papeles, junto al mostrador
if not assetProp(clutter, "TrashCan", "TrashCan", Vector3.new(1.1, 1.6, 1.1), facing(Vector3.new(5.55, 0, -6.95), INSIDE), true) then
	local bin = model(clutter, "TrashCan")
	local b = propCyl(bin, "Bin", 1.45, 1.0, CFrame.new(5.55, 0.725, -6.95), Color3.fromRGB(50, 58, 52), {CanCollide = true})
	bin.PrimaryPart = b
	propCyl(bin, "Bag", 0.25, 1.06, CFrame.new(5.55, 1.36, -6.95), Color3.fromRGB(18, 18, 20), {Material = Enum.Material.Fabric})
	propCyl(bin, "Rim", 0.06, 1.08, CFrame.new(5.55, 1.47, -6.95), Color3.fromRGB(40, 46, 42))
	propBall(bin, "Paper", 0.3, Vector3.new(5.45, 1.55, -6.85), Color3.fromRGB(225, 222, 210), {Material = Enum.Material.Fabric})
	propBall(bin, "Paper", 0.24, Vector3.new(5.72, 1.53, -7.05), Color3.fromRGB(200, 196, 180), {Material = Enum.Material.Fabric})
	propCyl(bin, "Cup", 0.4, 0.22, CFrame.new(5.4, 1.62, -7.1) * CFrame.Angles(math.rad(30), 0, math.rad(20)), Color3.fromRGB(240, 240, 235))
end

-- Cajas de carton apiladas en la esquina del frente, con cinta y letreros
if not assetProp(clutter, "BoxStack1", "Boxes", Vector3.new(2.0, 2.8, 1.8), facing(Vector3.new(11.0, 0, -6.5), Vector3.new(-1, 0, 0)), true) then
	local boxes = model(clutter, "BoxStack1")
	local b1 = propPiece(boxes, "Box", Vector3.new(1.8, 1.6, 2), CFrame.new(11.0, 0.8, -6.5), CARDBOARD, {Material = Enum.Material.Cardboard, CanCollide = true})
	boxes.PrimaryPart = b1
	local b2CF = CFrame.new(10.95, 2.2, -6.6) * CFrame.Angles(0, math.rad(14), 0)
	local b2 = propPiece(boxes, "Box", Vector3.new(1.4, 1.2, 1.5), b2CF, Color3.fromRGB(135, 100, 65), {Material = Enum.Material.Cardboard, CanCollide = true})
	piece(boxes, "Tape", Vector3.new(1.81, 0.02, 0.3), CFrame.new(11.0, 1.61, -6.5), Color3.fromRGB(196, 170, 120), {Transparency = 0.2})
	piece(boxes, "Tape", Vector3.new(1.41, 0.02, 0.28), b2CF * CFrame.new(0, 0.61, 0), Color3.fromRGB(196, 170, 120), {Transparency = 0.2})
	local l1, g1 = surfaceText(b1, Enum.NormalId.Left, "FRAGILE\nHANDLE WITH CARE", CARDBOARD, Color3.fromRGB(150, 30, 25), SIGN_FONT)
	l1.BackgroundTransparency = 1
	l1.Size = UDim2.fromScale(0.7, 0.35)
	l1.Position = UDim2.fromScale(0.15, 0.2)
	set(g1, "LightInfluence", 1)
	local l2, g2 = surfaceText(b2, Enum.NormalId.Left, "THIS SIDE UP", Color3.fromRGB(135, 100, 65), Color3.fromRGB(40, 30, 20), TAG_FONT)
	l2.BackgroundTransparency = 1
	l2.Size = UDim2.fromScale(0.8, 0.25)
	l2.Position = UDim2.fromScale(0.1, 0.1)
	set(g2, "LightInfluence", 1)
	deco(clutter, "FlatBox", Vector3.new(0.1, 1.6, 1.9), Vector3.new(11.8, 0.7, -4.75), CARDBOARD, {Material = Enum.Material.Cardboard, Size = Vector3.new(0.1, 1.4, 1.4), CFrame = CFrame.new(11.8, 0.7, -4.75) * CFrame.Angles(0, 0, math.rad(-8))})
end

-- Barra del cafe contra la pared del frente: microondas, servilletero, vasos y cafetera
local station = model(clutter, "CoffeeStation")
local cabinet = part(station, "Cabinet", Vector3.new(3.4, 2.9, 1.3), Vector3.new(7.9, 1.45, -6.8), Color3.fromRGB(86, 62, 45), {Material = Enum.Material.Wood})
local cabGui = frontGui(cabinet, 30, 0.8)
cabGui.Face = Enum.NormalId.Back
for i, x in ipairs({0.03, 0.515}) do
	local door = guiFrame(cabGui, "Door" .. i, UDim2.fromScale(x, 0.06), UDim2.fromScale(0.455, 0.88), Color3.fromRGB(96, 70, 50))
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(50, 36, 26)
	stroke.Thickness = 2
	stroke.Parent = door
	guiFrame(door, "Knob", UDim2.fromScale(if i == 1 then 0.86 else 0.08, 0.1), UDim2.fromScale(0.06, 0.06), Color3.fromRGB(170, 160, 140), 0, 1)
end
deco(station, "Top", Vector3.new(3.5, 0.1, 1.4), Vector3.new(7.9, 2.95, -6.8), Color3.fromRGB(70, 62, 55), {Material = Enum.Material.Granite})

if not assetProp(station, "Microwave", "Microwave", Vector3.new(1.3, 0.8, 0.95), facing(Vector3.new(6.95, 3.0, -6.85), INSIDE)) then
	local mw = model(station, "Microwave")
	local OFFWHITE = Color3.fromRGB(212, 206, 194)
	local mBody = propPiece(mw, "Body", Vector3.new(1.3, 0.75, 0.9), CFrame.new(6.95, 3.375, -6.85), OFFWHITE)
	mw.PrimaryPart = mBody
	propPiece(mw, "Window", Vector3.new(0.78, 0.5, 0.02), CFrame.new(6.8, 3.38, -6.39), Color3.fromRGB(25, 28, 30), {Material = Enum.Material.Glass, Reflectance = 0.2})
	propPiece(mw, "Handle", Vector3.new(0.05, 0.5, 0.06), CFrame.new(7.24, 3.38, -6.37), Color3.fromRGB(150, 150, 150), {Material = Enum.Material.Metal})
	local panel = propPiece(mw, "Panel", Vector3.new(0.28, 0.62, 0.02), CFrame.new(7.44, 3.38, -6.39), Color3.fromRGB(45, 46, 48))
	local pg = frontGui(panel, 120, 0.2)
	pg.Face = Enum.NormalId.Back
	guiLabel(pg, "Clock", "12:00", UDim2.fromScale(0.08, 0.05), UDim2.fromScale(0.84, 0.16), Color3.fromRGB(110, 255, 130), TAG_FONT)
	for row = 0, 3 do
		for col = 0, 1 do
			guiFrame(pg, "B", UDim2.fromScale(0.14 + col * 0.42, 0.3 + row * 0.16), UDim2.fromScale(0.3, 0.1), Color3.fromRGB(120, 122, 126), 0, 0.2)
		end
	end
end

local napkin = propPiece(station, "Napkins", Vector3.new(0.48, 0.42, 0.32), CFrame.new(7.9, 3.21, -6.55), Color3.fromRGB(180, 184, 190), {Material = Enum.Material.Metal})
piece(station, "Napkin", Vector3.new(0.4, 0.04, 0.24), napkin.CFrame * CFrame.new(0, 0.22, 0), Color3.fromRGB(240, 238, 232))
piece(station, "NapkinTab", Vector3.new(0.22, 0.12, 0.02), napkin.CFrame * CFrame.new(0, -0.05, 0.17) * CFrame.Angles(math.rad(-30), 0, 0), Color3.fromRGB(240, 238, 232))
for i, z in ipairs({-7.0, -6.6}) do
	local base = Vector3.new(8.38, 3.0, z)
	propCyl(station, "Cups", 0.85, 0.28, CFrame.new(base + Vector3.new(0, 0.425, 0)), Color3.fromRGB(240, 238, 232))
	for r = 0, 5 do
		standing(station, "CupRim", 0.025, 0.31, CFrame.new(base + Vector3.new(0, 0.1 + r * 0.13, 0)), if i == 1 then Color3.fromRGB(180, 40, 35) else Color3.fromRGB(225, 222, 214))
	end
end

if not assetProp(station, "CoffeeMachine", "CoffeeMachine", Vector3.new(0.9, 1.4, 0.9), facing(Vector3.new(9.05, 3.0, -6.85), INSIDE)) then
	local cm = model(station, "CoffeeMachine")
	local BLACK = Color3.fromRGB(28, 28, 30)
	local cBase = propPiece(cm, "Base", Vector3.new(0.85, 0.12, 0.85), CFrame.new(9.05, 3.06, -6.85), BLACK)
	cm.PrimaryPart = cBase
	propPiece(cm, "Tower", Vector3.new(0.85, 1.0, 0.35), CFrame.new(9.05, 3.62, -7.1), BLACK)
	local head = propPiece(cm, "Head", Vector3.new(0.85, 0.3, 0.85), CFrame.new(9.05, 4.27, -6.85), BLACK)
	local hl, hg = surfaceText(head, Enum.NormalId.Back, "HOT COFFEE", BLACK, Color3.fromRGB(235, 225, 200), TAG_FONT)
	hl.BackgroundTransparency = 1
	set(hg, "LightInfluence", 0.6)
	propCyl(cm, "Carafe", 0.55, 0.46, CFrame.new(9.05, 3.4, -6.72), Color3.fromRGB(200, 215, 220), {Material = Enum.Material.Glass, Transparency = 0.55})
	standing(cm, "Coffee", 0.3, 0.4, CFrame.new(9.05, 3.29, -6.72), Color3.fromRGB(42, 24, 14))
	standing(cm, "CarafeLid", 0.08, 0.36, CFrame.new(9.05, 3.71, -6.72), BLACK)
	piece(cm, "CarafeHandle", Vector3.new(0.08, 0.35, 0.08), CFrame.new(9.05, 3.42, -6.42), BLACK)
	piece(cm, "PowerLight", Vector3.new(0.08, 0.04, 0.02), CFrame.new(9.3, 3.08, -6.42), Color3.fromRGB(255, 40, 30), {Material = Enum.Material.Neon})
end

-- Salsas y bote de propinas en la orilla del mostrador
for i, c in ipairs({Color3.fromRGB(185, 25, 20), Color3.fromRGB(230, 185, 30)}) do
	local pos = Vector3.new(-4.5 + i * 0.26, 2.32, -6.05)
	propCyl(clutter, "Sauce", 0.46, 0.2, CFrame.new(pos + Vector3.new(0, 0.23, 0)), c)
	standing(clutter, "SauceCap", 0.12, 0.1, CFrame.new(pos + Vector3.new(0, 0.52, 0)), Color3.fromRGB(240, 240, 235))
end
local jarPos = Vector3.new(-4.35, 2.32, -6.85)
propCyl(clutter, "TipJar", 0.48, 0.36, CFrame.new(jarPos + Vector3.new(0, 0.24, 0)), Color3.fromRGB(205, 220, 225), {Material = Enum.Material.Glass, Transparency = 0.6})
for i = 0, 3 do
	standing(clutter, "Coin", 0.03, 0.12, CFrame.new(jarPos + Vector3.new(math.cos(i * 1.7) * 0.08, 0.03 + i * 0.03, math.sin(i * 1.7) * 0.08)), Color3.fromRGB(200, 170, 80), {Material = Enum.Material.Metal})
end
textPanel(clutter, "TipLabel", Vector3.new(0.3, 0.14, 0.01), facing(jarPos + Vector3.new(0, 0.28, -0.19), Vector3.new(0, 0, -1)), PAPER, INK, "TIPS :)", TAG_FONT, {LightInfluence = 0.7})

-- Revistero con el periodico del dia (mira hacia la tienda)
local rack = model(clutter, "NewsRack")
for _, z in ipairs({0.84, 2.36}) do
	part(rack, "Side", Vector3.new(0.9, 2.5, 0.06), Vector3.new(-11.4, 1.25, z), Color3.fromRGB(60, 62, 66), {Material = Enum.Material.Metal})
end
local HEADLINES = {
	"STRANGE FIGURE SEEN NEAR ELM STREET",
	"STORE OWNER STILL MISSING",
	"STORM WARNING: STAY INDOORS",
}
for k = 0, 2 do
	local y = 0.2 + k * 0.7
	part(rack, "Tray", Vector3.new(0.4, 0.06, 1.5), Vector3.new(-11.05 - k * 0.25, y, 1.6), Color3.fromRGB(60, 62, 66), {Material = Enum.Material.Metal})
	local paperCF = facing(Vector3.new(-11.1 - k * 0.25, y + 0.5, 1.6), Vector3.new(1, 0, 0)) * CFrame.Angles(math.rad(12), 0, 0)
	local paper = propPiece(rack, "Newspaper", Vector3.new(1.3, 0.9, 0.05), paperCF, Color3.fromRGB(214, 210, 198), {Material = Enum.Material.Fabric})
	local pg = frontGui(paper, 90, 0.8)
	guiLabel(pg, "Masthead", "THE DAILY POST", UDim2.fromScale(0.05, 0.03), UDim2.fromScale(0.9, 0.18), INK, OLD_FONT)
	guiFrame(pg, "Rule", UDim2.fromScale(0.05, 0.22), UDim2.fromScale(0.9, 0.012), INK)
	guiLabel(pg, "Headline", HEADLINES[k + 1], UDim2.fromScale(0.05, 0.25), UDim2.fromScale(0.9, 0.24), Color3.fromRGB(20, 16, 14), TAG_FONT)
	guiFrame(pg, "Photo", UDim2.fromScale(0.05, 0.53), UDim2.fromScale(0.4, 0.4), Color3.fromRGB(90, 88, 84))
	for line = 0, 5 do
		guiFrame(pg, "Line", UDim2.fromScale(0.5, 0.55 + line * 0.065), UDim2.fromScale(0.45, 0.025), Color3.fromRGB(120, 116, 108))
	end
end

-- Tele vieja en la pared derecha, sin señal (AtmosphereController anima la estatica). Su luz esta en Store.Lights.
local tv = model(clutter, "WallTV")
local tvCF = facing(Vector3.new(11.45, 7.7, -5.8), Vector3.new(-1, -0.2, 0).Unit)
piece(tv, "Mount", Vector3.new(0.5, 0.5, 0.05), CFrame.new(11.96, 7.7, -5.8) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(40, 40, 42), {Material = Enum.Material.Metal})
rod(tv, "Arm", Vector3.new(11.94, 7.7, -5.8), Vector3.new(11.62, 7.68, -5.8), 0.12, Color3.fromRGB(40, 40, 42), {Material = Enum.Material.Metal})
propPiece(tv, "Body", Vector3.new(2.3, 1.45, 0.35), tvCF, Color3.fromRGB(22, 22, 24))
local screen = propPiece(tv, "Screen", Vector3.new(2.08, 1.24, 0.02), tvCF * CFrame.new(0, 0.03, -0.185), Color3.fromRGB(40, 42, 46))
local static = frontGui(screen, 40, 0)
static.Name = "Static"
set(static, "Brightness", 1.4)
for row = 0, 9 do
	for col = 0, 15 do
		local g = 0.25 + ((row * 7 + col * 13) % 11) / 16
		guiFrame(static, "N", UDim2.fromScale(col / 16, row / 10), UDim2.fromScale(1 / 16 + 0.002, 0.102), Color3.new(g, g, g * 1.05))
	end
end
local roll = guiFrame(static, "Roll", UDim2.fromScale(0, 0.4), UDim2.fromScale(1, 0.08), Color3.new(1, 1, 1), 0.75)
roll.ZIndex = 2
rod(tv, "Cable", Vector3.new(11.7, 6.95, -6.4), Vector3.new(11.95, 6.7, -6.6), 0.06, Color3.fromRGB(18, 18, 18))
rod(tv, "Cable", Vector3.new(11.95, 6.7, -6.6), Vector3.new(11.95, 1.3, -6.7), 0.06, Color3.fromRGB(18, 18, 18))
piece(tv, "Outlet", Vector3.new(0.04, 0.4, 0.26), CFrame.new(11.97, 1.2, -6.7), Color3.fromRGB(220, 215, 200))

-- Cables sueltos: uno colgando del techo junto al tubo que falla y otro que sube del telefono
local wires = folder(clutter, "Wires")
rod(wires, "HangingWire", Vector3.new(-7.4, 9.98, 6.6), Vector3.new(-7.0, 9.0, 6.9), 0.05, Color3.fromRGB(20, 20, 20))
rod(wires, "HangingWire", Vector3.new(-7.0, 9.0, 6.9), Vector3.new(-7.05, 8.55, 6.95), 0.05, Color3.fromRGB(20, 20, 20))
piece(wires, "FrayedEnd", Vector3.new(0.1, 0.1, 0.1), CFrame.new(-7.05, 8.5, 6.95), Color3.fromRGB(170, 110, 60), {Material = Enum.Material.Metal})
rod(wires, "PhoneWire", Vector3.new(11.97, 5.55, 2.62), Vector3.new(11.97, 9.98, 2.62), 0.05, Color3.fromRGB(230, 225, 210))
rod(wires, "CeilingWire", Vector3.new(11.9, 9.95, 2.62), Vector3.new(4, 9.95, 2.4), 0.05, Color3.fromRGB(230, 225, 210))

-- Luces: la lampara principal (Lamp) y luces extra en Store.Lights para que el codigo de sustos las apague juntas
local lamp = part(store, "Lamp", Vector3.new(6, 0.3, 0.6), Vector3.new(0, 9.75, 0), Color3.fromRGB(255, 244, 222), {Material = Enum.Material.Neon, CanCollide = false, CastShadow = false})
deco(store, "LampHousing", Vector3.new(6.4, 0.2, 0.9), Vector3.new(0, 9.95, 0), Color3.fromRGB(60, 62, 64), {Material = Enum.Material.Metal})
-- Alcance corto: un charco de luz en el centro y las esquinas en penumbra
pointLight(lamp, 19, 1.0, Color3.fromRGB(255, 226, 180))

local lights = folder(store, "Lights")
local shelfBulb = deco(lights, "ShelfBulb", Vector3.new(0.5, 0.5, 0.5), Vector3.new(5, 9.5, 7.2), Color3.fromRGB(255, 205, 140), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
pointLight(shelfBulb, 12, 0.45, Color3.fromRGB(255, 195, 130))
local counterSpot = deco(lights, "CounterSpot", Vector3.new(0.8, 0.25, 0.8), Vector3.new(0, 9.8, -5.6), Color3.fromRGB(50, 50, 52), {Material = Enum.Material.Metal, CastShadow = false})
local spot = Instance.new("SpotLight")
spot.Face = Enum.NormalId.Bottom
spot.Angle = 58
spot.Range = 13
spot.Brightness = 1.05
spot.Color = Color3.fromRGB(255, 215, 160)
spot.Shadows = true
spot.Parent = counterSpot
-- Luz afuera sobre la ventanilla: sin ella no se distingue la ropa de los clientes
local windowLight = deco(lights, "WindowLight", Vector3.new(1.6, 0.3, 0.6), Vector3.new(0, 9.45, -9.7), Color3.fromRGB(255, 246, 232), {Material = Enum.Material.Neon, CastShadow = false})
local wl = Instance.new("SpotLight")
wl.Face = Enum.NormalId.Bottom
wl.Angle = 85
wl.Range = 16
wl.Brightness = 2.2
wl.Color = Color3.fromRGB(255, 246, 232)
wl.Shadows = true
wl.Parent = windowLight
-- Tubo sobre las repisas para leer las etiquetas
local shelfTube = deco(lights, "ShelfTube", Vector3.new(8, 0.15, 0.3), Vector3.new(0, 9.55, 8.0), Color3.fromRGB(240, 245, 250), {Material = Enum.Material.Neon, CastShadow = false})
local st = Instance.new("SpotLight")
st.Face = Enum.NormalId.Bottom
st.Angle = 120
st.Range = 11
st.Brightness = 0.9
st.Color = Color3.fromRGB(235, 240, 245)
st.Shadows = false
st.Parent = shelfTube
-- Tira de luz fria adentro del refri, detras del marco del centro
local fridgeGlow = deco(lights, "FridgeGlow", Vector3.new(0.06, 5.9, 0.06), Vector3.new(9.62, 3.6, 4.8), Color3.fromRGB(205, 232, 255), {Material = Enum.Material.Neon, CastShadow = false})
pointLight(fridgeGlow, 6, 0.8, Color3.fromRGB(185, 218, 255), false)
-- Tubo fluorescente viejo en la esquina del fondo (AtmosphereController lo hace fallar)
deco(lights, "FlickerTubeHousing", Vector3.new(4.3, 0.18, 0.55), Vector3.new(-9.2, 9.86, 6.4), Color3.fromRGB(70, 72, 74), {Material = Enum.Material.Metal})
local flickerTube = deco(lights, "FlickerTube", Vector3.new(4, 0.14, 0.14), Vector3.new(-9.2, 9.7, 6.4), Color3.fromRGB(225, 236, 250), {Material = Enum.Material.Neon, CastShadow = false})
local ft = Instance.new("SpotLight")
ft.Face = Enum.NormalId.Bottom
ft.Angle = 115
ft.Range = 11
ft.Brightness = 0.7
ft.Color = Color3.fromRGB(215, 230, 255)
ft.Shadows = true
ft.Parent = flickerTube
-- Letrero de salida sobre la puerta de servicio (verde, sin sombras)
local exitSign = deco(lights, "ExitSign", Vector3.new(0.12, 0.45, 1.1), Vector3.new(11.92, 7.5, 8), Color3.fromRGB(30, 34, 32))
local exitLabel, exitGui = surfaceText(exitSign, Enum.NormalId.Left, "EXIT", Color3.fromRGB(30, 34, 32), Color3.fromRGB(90, 255, 140), SIGN_FONT)
exitLabel.BackgroundTransparency = 1
set(exitGui, "LightInfluence", 0)
pointLight(exitSign, 6, 0.35, Color3.fromRGB(70, 255, 130), false)
-- Resplandor azulado de la tele sin señal
local tvGlow = deco(lights, "TVGlow", Vector3.new(0.2, 0.2, 0.2), (tvCF * CFrame.new(0, 0, -0.7)).Position, Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
pointLight(tvGlow, 9, 0.5, Color3.fromRGB(150, 175, 215), false)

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
-- Anaquel de la bodega contra la pared del fondo: aqui estan la sopa y el cafe
local bodegaRack = model(bodega, "StockShelf")
for _, y in ipairs({1.0, 2.6, 4.2}) do
	part(bodegaRack, "Plank", Vector3.new(6.4, 0.2, 1.2), Vector3.new(-18, y, 10.4), Color3.fromRGB(120, 95, 60), {Material = Enum.Material.WoodPlanks})
end
for _, x in ipairs({-21.15, -14.85}) do
	part(bodegaRack, "Upright", Vector3.new(0.15, 5.2, 1.2), Vector3.new(x, 2.6, 10.4), Color3.fromRGB(90, 70, 45), {Material = Enum.Material.Wood})
end
for i, x in ipairs({-19.5, -16.5}) do
	deco(bodega, "ShelfBox" .. i, Vector3.new(1.4, 0.9, 1.0), Vector3.new(x, 1.55, 10.4), CARDBOARD, {Material = Enum.Material.Cardboard})
end
for i, pos in ipairs({Vector3.new(-21, 1, 5), Vector3.new(-21, 3, 5.2), Vector3.new(-17.5, 1, 3.8)}) do
	part(bodega, "Box" .. i, Vector3.new(2, 2, 2), pos, CARDBOARD, {Material = Enum.Material.Cardboard, CFrame = CFrame.new(pos) * CFrame.Angles(0, math.rad((i * 23) % 17 - 8), 0)})
end
deco(bodega, "Sacks", Vector3.new(2.4, 1, 1.6), Vector3.new(-21, 0.5, 7.4), Color3.fromRGB(170, 155, 120), {Material = Enum.Material.Fabric})
textPanel(bodega, "RackSign", Vector3.new(4.5, 0.9, 0.08), facing(Vector3.new(-18, 5.6, 10.94), Vector3.new(0, 0, -1)), Color3.fromRGB(30, 34, 38), Color3.fromRGB(240, 230, 200), "SOUP & COFFEE", SIGN_FONT)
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
-- Anaquel del cuarto frio: aqui estan la leche y los huevos
local coolerRack = model(cooler, "ColdShelf")
for _, y in ipairs({1.0, 2.6, 4.2}) do
	part(coolerRack, "Plank", Vector3.new(1.6, 0.2, 6.6), Vector3.new(21.2, y, -2.5), Color3.fromRGB(140, 150, 160), {Material = Enum.Material.DiamondPlate})
end
for _, z in ipairs({-5.85, 0.85}) do
	part(coolerRack, "Upright", Vector3.new(1.6, 5.2, 0.15), Vector3.new(21.2, 2.6, z), Color3.fromRGB(110, 118, 126), {Material = Enum.Material.Metal})
end
for i = 0, 2 do
	deco(cooler, "Crate" .. i, Vector3.new(1.3, 0.8, 1.3), Vector3.new(21.2, 1.5, -5 + i * 2.2), Color3.fromRGB(50, 95, 160), {Material = Enum.Material.Plastic})
end
textPanel(cooler, "RackSign", Vector3.new(4.5, 0.9, 0.08), facing(Vector3.new(21.94, 5.6, -2.5), Vector3.new(-1, 0, 0)), Color3.fromRGB(20, 60, 100), Color3.fromRGB(240, 245, 250), "MILK & EGGS", SIGN_FONT)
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

-- Letreros sobre las puertas: que hay adentro y que sirven para esconderse
local doorSigns = folder(store, "DoorSigns")
textPanel(doorSigns, "StoreroomSign", Vector3.new(3.3, 1.2, 0.08), facing(Vector3.new(-11.93, 8.55, 7.25), Vector3.new(1, 0, 0)),
	Color3.fromRGB(30, 34, 38), Color3.fromRGB(240, 230, 200), "STOREROOM\nSoup, Coffee", SIGN_FONT, {LightInfluence = 0.25, Brightness = 1.5})
textPanel(doorSigns, "CoolerSign", Vector3.new(3.3, 1.2, 0.08), facing(Vector3.new(11.93, 8.55, -2.25), Vector3.new(-1, 0, 0)),
	Color3.fromRGB(20, 60, 100), Color3.fromRGB(240, 245, 250), "COOLER\nMilk, Eggs", SIGN_FONT, {LightInfluence = 0.25, Brightness = 1.5})
textPanel(doorSigns, "StoreroomHide", Vector3.new(1.5, 1.0, 0.02), facing(Vector3.new(-11.95, 5.3, 10.1), Vector3.new(1, 0, 0)),
	WALL, Color3.fromRGB(185, 40, 30), "HIDE HERE\nSHUT THE DOOR", TYPE_FONT, {Transparent = true, LightInfluence = 0.5})
textPanel(doorSigns, "CoolerHide", Vector3.new(1.5, 1.0, 0.02), facing(Vector3.new(11.95, 5.3, -4.9), Vector3.new(-1, 0, 0)),
	WALL, Color3.fromRGB(185, 40, 30), "HIDE HERE\nSHUT THE DOOR", TYPE_FONT, {Transparent = true, LightInfluence = 0.5})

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
marker("CustomerSpot", Vector3.new(0, 0.2, -10))
marker("CustomerExit", Vector3.new(60, 0.2, -13))
marker("BagEntry", Vector3.new(-9, 0, -5.5))
marker("Limbo", Vector3.new(0, 300, 0))

---------------------------------------------------------------------
-- Entradas de Mr. Bag (MrBagService elige una distinta cada vez). Cada modelo trae dos marcadores
-- invisibles: Outside (afuera, donde se le ve antes de entrar) e Inside (adentro, donde cae).
-- Las barreras invisibles no dejan salir a los jugadores cuando el vidrio o la puerta ya no estan.
---------------------------------------------------------------------
local entries = folder(store, "Entries")
local function entryMarker(parent, name, pos)
	part(parent, name, Vector3.new(1, 1, 1), pos, Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false})
end
local function barrier(parent, size, pos)
	part(parent, "Barrier", size, pos, Color3.new(1, 1, 1), {Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false})
end

-- Ventana lateral en la pared izquierda: dos vidrios "Glass" en un marco de madera, persiana rota por dentro
do
	local win = model(entries, "SideWindow")
	local FRAME = Color3.fromRGB(70, 56, 42)
	part(win, "FrameTop", Vector3.new(1.1, 0.2, 2.8), Vector3.new(-12.5, 6.5, -0.9), FRAME, {Material = Enum.Material.Wood})
	part(win, "Sill", Vector3.new(1.5, 0.2, 3.1), Vector3.new(-12.3, 2.7, -0.9), FRAME, {Material = Enum.Material.Wood})
	for _, z in ipairs({-2.2, 0.4}) do
		part(win, "FrameSide", Vector3.new(1.1, 3.6, 0.2), Vector3.new(-12.5, 4.6, z), FRAME, {Material = Enum.Material.Wood})
	end
	part(win, "Mullion", Vector3.new(0.14, 3.6, 0.12), Vector3.new(-12.5, 4.6, -0.9), FRAME, {Material = Enum.Material.Wood})
	for _, z in ipairs({-1.53, -0.27}) do
		local g = part(win, "Glass", Vector3.new(0.08, 3.6, 1.14), Vector3.new(-12.5, 4.6, z), Color3.fromRGB(150, 168, 175), {Material = Enum.Material.Glass, Transparency = 0.6, CastShadow = false})
		g.Reflectance = 0.15
	end
	deco(win, "Grime", Vector3.new(0.02, 1.4, 2.2), Vector3.new(-12.44, 3.6, -0.9), Color3.fromRGB(70, 66, 55), {Transparency = 0.86, CastShadow = false})
	deco(win, "Crack", Vector3.new(0.02, 1.1, 0.03), Vector3.new(-12.45, 5.2, -1.7), Color3.fromRGB(225, 232, 236), {Transparency = 0.4, CFrame = CFrame.new(-12.45, 5.2, -1.7) * CFrame.Angles(math.rad(28), 0, 0)})
	deco(win, "BlindRail", Vector3.new(0.16, 0.12, 2.6), Vector3.new(-11.85, 6.42, -0.9), Color3.fromRGB(190, 184, 168))
	for i = 0, 4 do
		local cf = CFrame.new(-11.85, 6.25 - i * 0.17, -0.9) * (if i == 3 then CFrame.Angles(math.rad(-22), 0, 0) else CFrame.Angles(0, 0, math.rad(25)))
		deco(win, "Blind", Vector3.new(0.25, 0.03, 2.4), cf.Position, Color3.fromRGB(205, 198, 180), {CFrame = cf})
	end
	barrier(win, Vector3.new(0.4, 4.4, 2.8), Vector3.new(-12.75, 4.6, -0.9))
	entryMarker(win, "Outside", Vector3.new(-15.2, 0.5, -0.9))
	entryMarker(win, "Inside", Vector3.new(-9.8, 0.5, -0.9))
end

-- Puerta metalica de servicio en la pared derecha, junto al fondo. "Door" gira desde su orilla -Z local
-- (el lado del fondo, z 9.35) hacia adentro, como la abre MrBagService.
do
	local back = model(entries, "BackDoor")
	local TRIM = Color3.fromRGB(58, 60, 62)
	local backDoor = part(back, "Door", Vector3.new(0.25, 6.9, 2.7), Vector3.new(12.5, 3.47, 8), Color3.fromRGB(72, 84, 76), {Material = Enum.Material.Metal})
	backDoor.CFrame = CFrame.new(12.5, 3.47, 8) * CFrame.Angles(0, math.pi, 0)
	local inGui = frontGui(backDoor, 40, 0.8)
	inGui.Face = Enum.NormalId.Right -- la cara que mira hacia la tienda
	guiFrame(inGui, "PushBar", UDim2.fromScale(0.08, 0.5), UDim2.fromScale(0.84, 0.045), Color3.fromRGB(170, 172, 175), 0, 0.3)
	guiFrame(inGui, "Kick", UDim2.fromScale(0, 0.88), UDim2.fromScale(1, 0.12), Color3.fromRGB(110, 112, 110))
	local signBg = guiFrame(inGui, "Sign", UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.64, 0.13), Color3.fromRGB(235, 225, 200))
	guiLabel(signBg, "Text", "EMPLOYEES ONLY\nKEEP CLOSED", UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.84), Color3.fromRGB(150, 30, 25), TAG_FONT)
	local outGui = frontGui(backDoor, 40, 0.8)
	outGui.Face = Enum.NormalId.Left
	guiFrame(outGui, "Pull", UDim2.fromScale(0.3, 0.48), UDim2.fromScale(0.4, 0.04), Color3.fromRGB(170, 172, 175), 0, 0.3)
	guiFrame(outGui, "Kick", UDim2.fromScale(0, 0.88), UDim2.fromScale(1, 0.12), Color3.fromRGB(110, 112, 110))
	guiLabel(outGui, "Text", "DELIVERIES", UDim2.fromScale(0.15, 0.2), UDim2.fromScale(0.7, 0.07), Color3.fromRGB(230, 225, 210), TAG_FONT)
	for _, x in ipairs({11.95, 13.05}) do
		for _, z in ipairs({6.475, 9.525}) do
			deco(back, "Jamb", Vector3.new(0.1, 7.25, 0.25), Vector3.new(x, 3.625, z), TRIM, {Material = Enum.Material.Metal})
		end
		deco(back, "Header", Vector3.new(0.1, 0.25, 3.3), Vector3.new(x, 7.125, 8), TRIM, {Material = Enum.Material.Metal})
	end
	deco(back, "Threshold", Vector3.new(1.1, 0.04, 2.8), Vector3.new(12.5, 0.02, 8), Color3.fromRGB(120, 122, 124), {Material = Enum.Material.DiamondPlate})
	barrier(back, Vector3.new(0.3, 7, 2.8), Vector3.new(12.9, 3.5, 8))
	entryMarker(back, "Outside", Vector3.new(15.4, 0.5, 8))
	entryMarker(back, "Inside", Vector3.new(9.9, 0.5, 7.4))
end

-- Rejilla del ducto en el techo: "Cover" tapa el hueco y se cae; arriba esta el ducto oscuro
do
	local vent = model(entries, "Vent")
	local cover = part(vent, "Cover", Vector3.new(2.1, 0.1, 2.1), Vector3.new(-5, 9.95, 4.5), Color3.fromRGB(150, 150, 144), {Material = Enum.Material.Metal})
	local slats = frontGui(cover, 50, 0.9)
	slats.Face = Enum.NormalId.Bottom
	for i = 0, 7 do
		guiFrame(slats, "Slot" .. i, UDim2.fromScale(0.08, 0.08 + i * 0.11), UDim2.fromScale(0.84, 0.06), Color3.fromRGB(18, 18, 20))
	end
	guiFrame(slats, "Rust", UDim2.fromScale(0.6, 0.55), UDim2.fromScale(0.3, 0.35), Color3.fromRGB(110, 70, 40), 0.55, 1)
	local RIM = Color3.fromRGB(120, 120, 116)
	for _, z in ipairs({3.38, 5.62}) do
		deco(vent, "Rim", Vector3.new(2.5, 0.08, 0.22), Vector3.new(-5, 9.94, z), RIM, {Material = Enum.Material.Metal})
	end
	for _, x in ipairs({-6.12, -3.88}) do
		deco(vent, "Rim", Vector3.new(0.22, 0.08, 2.5), Vector3.new(x, 9.94, 4.5), RIM, {Material = Enum.Material.Metal})
	end
	local DUCT = Color3.fromRGB(105, 108, 110)
	for _, z in ipairs({3.4, 5.6}) do
		part(vent, "Duct", Vector3.new(2.4, 1.6, 0.2), Vector3.new(-5, 11.8, z), DUCT, {Material = Enum.Material.Metal})
	end
	for _, x in ipairs({-6.1, -3.9}) do
		part(vent, "Duct", Vector3.new(0.2, 1.6, 2.0), Vector3.new(x, 11.8, 4.5), DUCT, {Material = Enum.Material.Metal})
	end
	part(vent, "DuctCap", Vector3.new(2.6, 0.2, 2.6), Vector3.new(-5, 12.7, 4.5), DUCT, {Material = Enum.Material.Metal})
	part(vent, "DuctRun", Vector3.new(1.8, 1.2, 5.6), Vector3.new(-5, 11.7, 8.6), DUCT, {Material = Enum.Material.Metal})
	deco(vent, "DuctDark", Vector3.new(1.9, 0.05, 1.9), Vector3.new(-5, 12.55, 4.5), Color3.fromRGB(5, 5, 6), {CastShadow = false})
	entryMarker(vent, "Outside", Vector3.new(-5, 12, 4.5))
	entryMarker(vent, "Inside", Vector3.new(-5, 0.5, 4.5))
end

-- La ventanilla de siempre: sin piezas nuevas (usa la cortina y los barrotes)
do
	local front = model(entries, "FrontShutter")
	entryMarker(front, "Outside", Vector3.new(0, 0.5, -10.4))
	entryMarker(front, "Inside", Vector3.new(0, 0.5, -4.3))
end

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
local openSign = part(street, "OpenSign", Vector3.new(2.4, 0.9, 0.1), Vector3.new(8.3, 6.4, -8.58), Color3.fromRGB(15, 10, 10))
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

-- A los lados y atras de la tienda: el callejon que se ve por la ventana lateral y el patio de la puerta de servicio
for _, x in ipairs({-27.5, 27.5}) do
	part(street, "SideAlley", Vector3.new(30, 0.4, 6.5), Vector3.new(x, -0.3, -5.25), Color3.fromRGB(58, 58, 62), {Material = Enum.Material.Concrete})
end
part(street, "NeighborWall", Vector3.new(0.6, 13, 22), Vector3.new(-30, 6.5, 1), Color3.fromRGB(78, 52, 44), {Material = Enum.Material.Brick})
part(street, "AlleyLampBox", Vector3.new(0.5, 0.4, 0.3), Vector3.new(-16, 7.4, 1.85), Color3.fromRGB(40, 40, 42), {Material = Enum.Material.Metal})
local alleyBulb = deco(street, "AlleyLamp", Vector3.new(0.3, 0.3, 0.3), Vector3.new(-16, 7.05, 1.8), Color3.fromRGB(255, 200, 130), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
pointLight(alleyBulb, 13, 0.45, Color3.fromRGB(255, 185, 115))
part(street, "BackPad", Vector3.new(7, 0.2, 9), Vector3.new(16.5, -0.1, 7.5), Color3.fromRGB(92, 92, 94), {Material = Enum.Material.Concrete})
part(street, "BackStep", Vector3.new(1.2, 0.3, 3.2), Vector3.new(13.6, 0, 8), Color3.fromRGB(110, 108, 104), {Material = Enum.Material.Concrete})
part(street, "BackLampBox", Vector3.new(0.3, 0.4, 0.5), Vector3.new(13.15, 7.75, 8), Color3.fromRGB(40, 40, 42), {Material = Enum.Material.Metal})
local backBulb = deco(street, "BackLamp", Vector3.new(0.28, 0.28, 0.28), Vector3.new(13.25, 7.4, 8), Color3.fromRGB(255, 205, 140), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
pointLight(backBulb, 11, 0.4, Color3.fromRGB(255, 190, 120))
local dumpster = model(street, "Dumpster")
part(dumpster, "Bin", Vector3.new(4, 3, 2.4), Vector3.new(18.5, 1.5, 11.2), Color3.fromRGB(38, 66, 48), {Material = Enum.Material.Metal})
deco(dumpster, "Lid", Vector3.new(4.1, 0.15, 2.5), Vector3.new(18.5, 3.1, 11.2), Color3.fromRGB(30, 50, 38), {Material = Enum.Material.Metal, CFrame = CFrame.new(18.5, 3.12, 11.2) * CFrame.Angles(math.rad(-6), 0, 0)})
for i, pos in ipairs({Vector3.new(16.2, 0.45, 10.4), Vector3.new(16.6, 0.4, 9.5)}) do
	deco(dumpster, "TrashBag" .. i, Vector3.new(0.9, 0.9, 0.9), pos, Color3.fromRGB(18, 18, 20), {Material = Enum.Material.Fabric, Shape = Enum.PartType.Ball})
end
deco(street, "MopBucket", Vector3.new(0.9, 0.9, 0.9), Vector3.new(13.8, 0.45, 10.4), Color3.fromRGB(190, 150, 40), {Material = Enum.Material.Plastic, Shape = Enum.PartType.Cylinder, CFrame = upright(Vector3.new(13.8, 0.45, 10.4))})
deco(street, "MopStick", Vector3.new(0.15, 4.5, 0.15), Vector3.new(13.4, 2.4, 10.6), Color3.fromRGB(120, 110, 95), {CFrame = CFrame.new(13.4, 2.4, 10.6) * CFrame.Angles(math.rad(8), 0, math.rad(10))})

-- Luz fria de la noche que entra por la ventanilla y por la ventana lateral (dibuja los barrotes en el piso)
local function spill(name, from, to, brightness, angle, range)
	local p = deco(street, name, Vector3.new(0.5, 0.5, 0.5), from, Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
	p.CFrame = CFrame.lookAt(from, to)
	local l = Instance.new("SpotLight")
	l.Face = Enum.NormalId.Front
	l.Angle = angle
	l.Range = range
	l.Brightness = brightness
	l.Color = Color3.fromRGB(120, 150, 215)
	l.Shadows = true
	l.Parent = p
end
spill("MoonSpill", Vector3.new(-3, 15, -22), Vector3.new(1, 0, -3), 1.1, 32, 34)
spill("SideSpill", Vector3.new(-26, 11, -4), Vector3.new(-8, 1, 0), 0.9, 28, 30)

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
-- Ambiente bajo: lo que no toca una lampara queda en penumbra (los letreros tienen luz propia)
set(Lighting, "Ambient", Color3.fromRGB(15, 15, 21))
set(Lighting, "OutdoorAmbient", Color3.fromRGB(28, 36, 58))
set(Lighting, "EnvironmentDiffuseScale", 0.18)
set(Lighting, "EnvironmentSpecularScale", 0.5)
set(Lighting, "ShadowSoftness", 0.18)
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
set(grade, "Saturation", -0.3)
set(grade, "Contrast", 0.24)
set(grade, "Brightness", -0.04)
set(grade, "TintColor", Color3.fromRGB(210, 222, 255))
grade.Parent = Lighting

local bloom = Instance.new("BloomEffect")
bloom.Name = "NightBloom"
set(bloom, "Intensity", 0.75)
set(bloom, "Size", 28)
set(bloom, "Threshold", 1.35)
bloom.Parent = Lighting

print("BuildMap: tienda y calle listas.")
