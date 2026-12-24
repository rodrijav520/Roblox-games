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

-- Algunas propiedades no existen en todas las versiones (o en Lune): si fallan, se avisa y se sigue
local function set(inst, prop, value)
	local ok, err = pcall(function()
		inst[prop] = value
	end)
	if not ok then
		warn("[BuildMap] no se pudo poner " .. inst.ClassName .. "." .. prop .. ": " .. tostring(err))
	end
end

-- Enum que puede no existir: nil (y set() avisa al intentar usarlo)
local function enumItem(enumName, item)
	local ok, value = pcall(function()
		return Enum[enumName][item]
	end)
	return if ok then value else nil
end

-- Modelos de la Creator Store que salen rotos (una caja roja "OOF!"): no se usan, se arman versiones propias
local BROKEN = {Building = true, Building1 = true, Building2 = true, Safe = true, Corkboard = true, MagazineRack = true,
	Fridge = true} -- Fridge: quedaba a media altura y negro; el propio trae letrero, puertas y bebidas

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
	p.CFrame = CFrame.new(pos) -- CFrame (y no Position): asi tambien funciona en Lune (tools/build-place)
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

-- Imagenes propias (docs/ASSETS.md, ronda 11)
local ART = {
	Slats = "rbxassetid://107983741369385",      -- lamina galvanizada: 4 laminas por mosaico
	Grime = "rbxassetid://104507653707268",      -- polvo y chorros del vidrio (transparente)
	Alice = "rbxassetid://127043405796408",      -- retrato de la duena
}

-- Modelos de la ronda 11 (ReplicatedStorage.Assets.Shop11): cada uno es un MeshPart que mira hacia -Z.
-- Si falta alguno, cada mueble usa sus piezas de siempre.
local shop11 = nil
do
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	shop11 = assets and assets:FindFirstChild("Shop11")
end
local function mesh11(parent, asset, name, size, cf)
	local template = shop11 and shop11:FindFirstChild(asset)
	if not template then
		return nil
	end
	local m = template:Clone()
	m.Name = name
	-- Atributo Turn: grados para que el frente del modelo quede hacia -Z (size ya viene con el frente en X)
	local turn = template:GetAttribute("Turn") or 0
	m.Size = if turn % 180 == 90 then Vector3.new(size.Z, size.Y, size.X) else size
	m.CFrame = cf * CFrame.Angles(0, math.rad(turn), 0)
	m.Anchored = true
	m.CanCollide = false
	m.CanTouch = false
	m.CanQuery = false
	m.Parent = parent
	return m
end
-- Alto deseado: conserva la proporcion del modelo
local function sizeFor(asset, height)
	local template = shop11 and shop11:FindFirstChild(asset)
	if not template then
		return nil
	end
	local s = template.Size * (height / template.Size.Y)
	return if (template:GetAttribute("Turn") or 0) % 180 == 90 then Vector3.new(s.Z, s.Y, s.X) else s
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
	l.Shadows = shadows == true -- cada luz con sombra cuesta en celular: se piden una por una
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
-- Caja de carton: UNA pieza (la anomalia de la repisa tira las TopBox). size.X = frente, que mira hacia toward.
-- Cada una queda un poco girada y alterna cerrada y abierta.
local function cardBox(parent, name, i, size, pos, toward)
	local cf = CFrame.lookAt(pos, pos + toward) * CFrame.Angles(0, math.rad((i * 37) % 13 - 6), 0)
	return mesh11(parent, if i % 3 == 0 then "BoxOpen" else "BoxClosed", name, size, cf)
		or deco(parent, name, size, pos, if i % 2 == 0 then CARDBOARD else Color3.fromRGB(135, 100, 65), {CFrame = cf, Material = Enum.Material.Cardboard})
end
local GRIME = Color3.fromRGB(40, 34, 28)

local PLASTER = mat("Plaster", Enum.Material.SmoothPlastic)
local TILES = mat("CeramicTiles", Enum.Material.Marble)


-- Caja armada por limites (x0..x1, y0..y1, z0..z1): mas facil que sacar centros y tamanos a mano
local function slab(parent, name, x0, x1, y0, y1, z0, z1, color, props)
	return part(parent, name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, props)
end

-- Igual, pero de adorno (no choca, no se clica, no tira sombra)
local function dslab(parent, name, x0, x1, y0, y1, z0, z1, color, props)
	local p = slab(parent, name, x0, x1, y0, y1, z0, z1, color, props)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	if not (props and props.CastShadow ~= nil) then
		p.CastShadow = false
	end
	return p
end

-- Choque invisible (para muebles hechos de muchas piezas de adorno)
local function solid(parent, name, size, pos)
	return part(parent, name, size, pos, Color3.new(1, 1, 1), {Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false})
end

-- Mueble con repisas (estante, gondola, anaquel): ninguna de sus piezas choca y se le pone UNA caja lisa invisible que
-- abarca todo. Si no, el Humanoid trepa los tablones como si fueran una escalera (y el monstruo tambien).
local function shelfUnit(unit, size, pos)
	for _, d in ipairs(unit:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
		end
	end
	return part(unit, "ShelfCollider", size, pos, Color3.new(1, 1, 1), {Transparency = 1, CanCollide = true, CanQuery = false, CanTouch = false, CastShadow = false})
end

-- Mueve (y gira sobre Y alrededor de pivot) todo lo que se armo en `containers` desde que se tomo la foto `snap`.
-- Asi los muebles armados con coordenadas viejas se acomodan sin reescribir cada numero.
local function snapshot(containers)
	-- Cuantos hijos habia: los nuevos quedan al final (en Lune los Instance no se pueden comparar entre llamadas)
	local snap = {}
	for _, c in ipairs(containers) do
		snap[c] = #c:GetChildren()
	end
	return snap
end

local function moveTree(inst, delta, rotY, pivot)
	local cf = CFrame.new(delta)
	if rotY then
		local p = pivot or Vector3.zero
		cf = CFrame.new(delta) * CFrame.new(p) * CFrame.Angles(0, rotY, 0) * CFrame.new(-p)
	end
	local function one(p)
		if p:IsA("BasePart") then
			p.CFrame = cf * p.CFrame
		end
	end
	one(inst)
	for _, d in ipairs(inst:GetDescendants()) do
		one(d)
	end
end

local function moveNew(snap, delta, rotY, pivot)
	for c, count in pairs(snap) do
		for i, ch in ipairs(c:GetChildren()) do
			if i > count then
				moveTree(ch, delta, rotY, pivot)
			end
		end
	end
end

-- Generador de numeros repetible (el mapa sale igual cada vez; Random no existe en Lune)
local rngState = 20261219
local function rnd()
	rngState = (rngState * 1103515245 + 12345) % 2147483648
	return rngState / 2147483648
end
local function rndPick(list)
	return list[1 + math.floor(rnd() * #list) % #list]
end

local WAINS = Color3.fromRGB(62, 82, 78)
local TRIM = Color3.fromRGB(82, 62, 46)
local CONCRETE = Enum.Material.Concrete
local WOODP = Enum.Material.WoodPlanks

---------------------------------------------------------------------
-- La tienda: interior x -20 a 20, z -7.5 a 20.5 (40 x 28), techo a 12. El frente esta en z -8 (la calle, la ventanilla y los
-- clientes no se mueven).
-- Coordenadas clave: Sign (0, 10.55, -9); Counter (0, 1.1, -6.5); Spawn (0, 0.1, -2.8); CustomerSpot (0, 0.2, -10);
--   puerta de la bodega x -20.5, z 8.25 a 15.25 (cuarto x -33.5 a -21, z 8 a 20.5); puerta del cuarto frio x 20.5, z 11.25 a 18.25
--   (cuarto x 21 a 33.5, z 11 a 20.5); oficina x 9 a 20, z -7.5 a 5 (puerta de 7 en x 9.25 a 16.25, caja de fusibles en la cara
--   de afuera de su pared oeste); ventana lateral x -20.5, z -1.3 a 3.3; puerta de servicio x 12 a 17, z 20.5 a 21.5; estante del
--   fondo z 18.9 a 20.5 (x -16.9 a 9.9); dos gondolas (x -10 y -0.4) de z 2.6 a 11.7. Pasillos de 7.5 studs o mas y vuelta
--   completa a la tienda; fachada en Workspace.Street.Facade.
-- Cuartos: bodega a la izquierda (atras), cuarto frio a la derecha (atras), oficina en la esquina del frente a la derecha.
-- Nada de cajas ni muebles sueltos en el piso por donde se camina. Lo que tiene repisas (estantes, gondolas) no choca: tiene
-- una sola caja lisa "ShelfCollider" (el Humanoid trepa lo que parece escalera).
---------------------------------------------------------------------
local H = 12
local ROOF_T = 2 -- grosor del techo: tapa la camara aunque alguien salte pegado a el
local OZ = 5     -- cara de adentro de la pared sur de la oficina (la pared llega hasta OZ + 1)
local store = model(workspace, "Store")

do
local FLOORC = Color3.fromRGB(150, 146, 136)
slab(store, "Floor", -21, 21, -1, 0, -8.5, 21.5, FLOORC, {Material = TILES})

-- Techo con el hueco de la rejilla de ventilacion (x -6 a -4, z 3.5 a 5.5): por ahi puede bajar The Hollow Man
local ROOF = Color3.fromRGB(62, 58, 54)
slab(store, "Roof", -21, -6, H, H + ROOF_T, -8.5, 21.5, ROOF, {Material = CONCRETE})
slab(store, "RoofRight", -4, 21, H, H + ROOF_T, -8.5, 21.5, ROOF, {Material = CONCRETE})
slab(store, "RoofVentFront", -6, -4, H, H + ROOF_T, -8.5, 3.5, ROOF, {Material = CONCRETE})
slab(store, "RoofVentBack", -6, -4, H, H + ROOF_T, 5.5, 21.5, ROOF, {Material = CONCRETE})

-- Pared del fondo: puerta de servicio (hueco x 12 a 17, alto 8.6)
slab(store, "BackWall", -21, 12, 0, H, 20.5, 21.5, WALL, {Material = PLASTER})
slab(store, "BackWallRight", 17, 21, 0, H, 20.5, 21.5, WALL, {Material = PLASTER})
slab(store, "BackLintel", 12, 17, 8.6, H, 20.5, 21.5, WALL, {Material = PLASTER})
-- Pared izquierda: ventana lateral (hueco z -1.3 a 3.3, y 3.5 a 8.2) y puerta de la bodega (hueco z 8.25 a 15.25, alto 9)
slab(store, "LeftWallFront", -21, -20, 0, H, -8.5, -1.3, WALL, {Material = PLASTER})
slab(store, "LeftWindowBelow", -21, -20, 0, 3.5, -1.3, 3.3, WALL, {Material = PLASTER})
slab(store, "LeftWindowAbove", -21, -20, 8.2, H, -1.3, 3.3, WALL, {Material = PLASTER})
slab(store, "LeftWallMid", -21, -20, 0, H, 3.3, 8.25, WALL, {Material = PLASTER})
slab(store, "LeftLintel", -21, -20, 9, H, 8.25, 15.25, WALL, {Material = PLASTER})
slab(store, "LeftWallBack", -21, -20, 0, H, 15.25, 21.5, WALL, {Material = PLASTER})
-- Pared derecha: puerta del cuarto frio (hueco z 11.25 a 18.25, alto 9)
slab(store, "RightWallFront", 20, 21, 0, H, -8.5, 11.25, WALL, {Material = PLASTER})
slab(store, "RightLintel", 20, 21, 9, H, 11.25, 18.25, WALL, {Material = PLASTER})
slab(store, "RightWallBack", 20, 21, 0, H, 18.25, 21.5, WALL, {Material = PLASTER})
-- Pared del frente con la ventanilla grande (hueco x -5 a 5, y 1.5 a 7.8)
slab(store, "FrontLeft", -21, -5, 0, H, -8.5, -7.5, WALL, {Material = PLASTER})
slab(store, "FrontRight", 5, 21, 0, H, -8.5, -7.5, WALL, {Material = PLASTER})
slab(store, "FrontBottom", -5, 5, 0, 1.5, -8.5, -7.5, WALL, {Material = PLASTER})
slab(store, "FrontTop", -5, 5, 7.8, H, -8.5, -7.5, WALL, {Material = PLASTER})

-- Oficina (esquina del frente a la derecha): pared de oeste y pared del sur con la puerta (hueco x 9.25 a 16.25)
local OFFICE_WALL = Color3.fromRGB(150, 140, 118)
slab(store, "OfficeWallWest", 8, 9, 0, H, -7.5, OZ, OFFICE_WALL, {Material = PLASTER})
slab(store, "OfficeWallSouthWest", 8, 9.25, 0, H, OZ, OZ + 1, OFFICE_WALL, {Material = PLASTER})
slab(store, "OfficeWallSouthEast", 16.25, 20, 0, H, OZ, OZ + 1, OFFICE_WALL, {Material = PLASTER})
slab(store, "OfficeLintel", 9.25, 16.25, 9, H, OZ, OZ + 1, OFFICE_WALL, {Material = PLASTER})

end

-- Zocalo, lambrin de azulejo oscuro, moldura y friso de arriba. Cada tramo evita los huecos.
local wear = folder(store, "Wear")
local function wainscot(axis, fixed, dir, segs)
	-- axis "x": la pared corre a lo largo de x (en z = fixed); axis "z": corre a lo largo de z (en x = fixed). dir: hacia donde mira (+1/-1)
	for i, s in ipairs(segs) do
		local a, b = s[1], s[2]
		local function put(name, y0, y1, depth, color, props)
			local lo, hi = if dir > 0 then fixed else fixed - depth, if dir > 0 then fixed + depth else fixed
			if axis == "x" then
				return dslab(wear, name .. i, a, b, y0, y1, lo, hi, color, props)
			end
			return dslab(wear, name .. i, lo, hi, y0, y1, a, b, color, props)
		end
		put("Wainscot", 0.45, 3.2, 0.07, WAINS, {Material = TILES})
		put("Baseboard", 0, 0.45, 0.12, Color3.fromRGB(46, 38, 32), {Material = Enum.Material.Wood})
		put("ChairRail", 3.2, 3.45, 0.14, TRIM, {Material = Enum.Material.Wood})
		-- Canto redondo del riel: una sombra suave en vez de una arista de caja
		local along = if axis == "x" then CFrame.new((a + b) / 2, 3.45, fixed + dir * 0.14) else CFrame.new(fixed + dir * 0.14, 3.45, (a + b) / 2) * CFrame.Angles(0, math.rad(90), 0)
		deco(wear, "RailNose" .. i, Vector3.new(b - a, 0.14, 0.14), along.Position, TRIM, {CFrame = along, Shape = Enum.PartType.Cylinder, Material = Enum.Material.Wood, CastShadow = false})
		put("Crown", 11.55, 12, 0.14, Color3.fromRGB(196, 186, 160), {Material = PLASTER})
	end
end
wainscot("x", 20.5, -1, {{-20, 12}, {17, 20}})
wainscot("z", -20, 1, {{-7.5, -1.3}, {3.3, 8.25}, {15.25, 20.5}})
wainscot("z", 20, -1, {{-7.5, 11.25}, {18.25, 20.5}})
wainscot("x", -7.5, 1, {{-20, -5}, {5, 20}})
wainscot("x", OZ + 1, 1, {{8, 9.25}, {16.25, 20}}) -- oficina: pared del sur por el lado de la tienda
wainscot("z", 8, -1, {{-7.5, OZ + 1}})

-- Lineas de azulejo mas oscuro en el piso a lo largo de las paredes y manchas de mugre
local border = Color3.fromRGB(116, 112, 104)
dslab(wear, "FloorBorderBack", -20, 20, 0, 0.02, 19.2, 20, border, {Material = TILES})
dslab(wear, "FloorBorderLeft", -20, -19.2, 0, 0.02, -7.5, 19.2, border, {Material = TILES})
dslab(wear, "FloorBorderRight", 19.2, 20, 0, 0.02, -7.5, 19.2, border, {Material = TILES})
for i, spot in ipairs({
	{-3, -2.5}, {4.5, 2}, {-7, 9}, {1, 14.5}, {-14, 6}, {13, 8}, {-16, 1}, {7.5, 17.5}, {-4.75, 12}, {15, -1}, {0, 17},
}) do
	dslab(wear, "FloorGrime" .. i, spot[1] - 1.4, spot[1] + 1.4 + (i % 3) * 0.4, 0, 0.02, spot[2] - 1, spot[2] + 1 + (i % 2) * 0.5, GRIME, {Transparency = 0.82})
end

-- Humedad en paredes y techo
dslab(wear, "StainBack", -15, -11.5, 8.2, 11, 20.45, 20.5, GRIME, {Transparency = 0.75})
dslab(wear, "StainLeft", -20, -19.95, 1.6, 4.5, -7, -4.5, GRIME, {Transparency = 0.8})
dslab(wear, "StainRight", 19.95, 20, 8.4, 11.4, 4, 7, GRIME, {Transparency = 0.78})
dslab(wear, "StainFront", 12, 15.5, 9.6, 11.5, -7.5, -7.47, GRIME, {Transparency = 0.8})
for i, st in ipairs({
	{12, 17, 8, 11.5}, {-10, -5.5, 14, 18}, {-17, -13, -4, 0}, {3, 8, 15, 18.5}, {16, 19.5, 1, 4}, {-1, 3, -2, 1.5},
}) do
	dslab(wear, "StainCeiling" .. i, st[1], st[2], H - 0.03, H, st[3], st[4], GRIME, {Transparency = 0.7 + (i % 3) * 0.04})
end

-- Vigas, tubos y cables en el techo
for i, z in ipairs({-1.5, 9.5, 17}) do
	dslab(wear, "Beam" .. i, -20, 20, H - 0.75, H, z - 0.5, z + 0.5, Color3.fromRGB(70, 66, 62), {Material = CONCRETE})
end
for i, x in ipairs({-17.5, 17.5}) do
	deco(wear, "Pipe" .. i, Vector3.new(26, 0.35, 0.35), Vector3.new(x, H - 1.1, 7), Color3.fromRGB(80, 82, 85),
		{Material = Enum.Material.Metal, Shape = Enum.PartType.Cylinder, CFrame = CFrame.new(x, H - 1.1, 7) * CFrame.Angles(0, math.rad(90), 0)})
end
deco(wear, "Duct", Vector3.new(30, 1.1, 1.5), Vector3.new(-3, H - 1.3, 13.2), Color3.fromRGB(122, 126, 128), {Material = Enum.Material.Metal})
deco(wear, "Cable", Vector3.new(0.08, 0.08, 26), Vector3.new(2.2, H - 0.15, 7), Color3.fromRGB(25, 25, 25))

-- Rejillas de aire en el techo (solo adorno)
local function grille(parent, name, pos, w, d)
	local g = deco(parent, name, Vector3.new(w, 0.1, d), pos, Color3.fromRGB(176, 176, 170), {Material = Enum.Material.Metal})
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Bottom
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	set(sg, "LightInfluence", 0.9)
	sg.Parent = g
	for i = 0, 6 do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(16, 16, 18)
		f.Position = UDim2.fromScale(0.06, 0.08 + i * 0.13)
		f.Size = UDim2.fromScale(0.88, 0.06)
		f.Parent = sg
	end
	return g
end
grille(wear, "CeilingGrille1", Vector3.new(10, H - 0.05, 0), 2.6, 2.6)
grille(wear, "CeilingGrille2", Vector3.new(-12, H - 0.05, 12), 2.6, 2.6)
grille(wear, "CeilingGrille3", Vector3.new(12, H - 0.05, 14.5), 2.6, 2.6)

do
-- (El rotulo "Sign", el toldo y la fachada de afuera se arman al final, en el bloque de la calle)

-- Reja: barrotes cada 1 stud (nadie cabe entre ellos)
-- Cada barrote es UNA pieza alta (MonsterNav dobla los dos del centro moviendo su CFrame) y se apoya en dos soleras fijas.
local bars = model(store, "Bars")
local IRON = Color3.fromRGB(42, 41, 42)
for i = 0, 9 do
	local at = Vector3.new(-4.5 + i, 4.65, -8.45)
	local bar = mesh11(bars, "IronBar", "Bar", Vector3.new(0.4, 6.3, 0.4), CFrame.new(at) * CFrame.Angles(0, math.rad(90 * (i % 4)), 0))
	if bar then
		bar.CanCollide = true
		bar.CanQuery = true
	else
		part(bars, "Bar", Vector3.new(0.15, 6.3, 0.15), at, METAL, {Material = Enum.Material.CorrodedMetal})
	end
end
for _, r in ipairs({{"BarTop", 7.72}, {"BarBottom", 1.6}}) do
	part(bars, r[1], Vector3.new(10.3, 0.26, 0.3), Vector3.new(0, r[2], -8.45), IRON, {Material = Enum.Material.CorrodedMetal})
	-- Filo gastado y remaches de la solera
	deco(bars, r[1] .. "Edge", Vector3.new(10.32, 0.05, 0.32), Vector3.new(0, r[2] + 0.12, -8.45), Color3.fromRGB(96, 92, 88), {Material = Enum.Material.Metal})
	for i = 0, 10 do
		local rivet = deco(bars, "Rivet", Vector3.new(0.08, 0.13, 0.13), Vector3.new(-5 + i, r[2], -8.28), Color3.fromRGB(104, 98, 90), {Material = Enum.Material.Metal, CastShadow = false})
		rivet.CFrame = CFrame.new(-5 + i, r[2], -8.28) * CFrame.Angles(0, math.rad(90), 0)
		rivet.Shape = Enum.PartType.Cylinder
	end
end
-- Jambas de hierro a los lados, con sus placas atornilladas a la pared
for _, sx in ipairs({-1, 1}) do
	deco(bars, "Jamb", Vector3.new(0.22, 6.4, 0.34), Vector3.new(sx * 5.12, 4.66, -8.45), IRON, {Material = Enum.Material.CorrodedMetal})
	for _, y in ipairs({2.4, 4.7, 7.0}) do
		deco(bars, "JambPlate", Vector3.new(0.34, 0.5, 0.42), Vector3.new(sx * 5.14, y, -8.45), Color3.fromRGB(64, 61, 58), {Material = Enum.Material.CorrodedMetal})
	end
end

-- Vidrio de la ventanilla (no estorba: no choca) y encima una lamina con polvo en las orillas y chorros de lluvia seca
local glass = deco(store, "WindowGlass", Vector3.new(10, 6.3, 0.08), Vector3.new(0, 4.65, -7.9), Color3.fromRGB(150, 165, 150), {Material = Enum.Material.Glass, Transparency = 0.86, CastShadow = false})
glass.Reflectance = 0.08
local grime = deco(store, "WindowGrime", Vector3.new(10, 6.3, 0.02), Vector3.new(0, 4.65, -7.84), Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
for _, face in ipairs({Enum.NormalId.Back, Enum.NormalId.Front}) do
	local d = Instance.new("Decal")
	d.Face = face
	d.Texture = ART.Grime
	d.Transparency = 0.25
	d.Parent = grime
end
-- Empaque de hule y perfil de aluminio: el vidrio queda metido en algo, no flotando
for _, b in ipairs({{10.2, 0.14, 0, 1.52}, {10.2, 0.14, 0, 7.78}, {0.14, 6.3, -5.02, 4.65}, {0.14, 6.3, 5.02, 4.65}}) do
	deco(store, "WindowSeal", Vector3.new(b[1], b[2], 0.2), Vector3.new(b[3], b[4], -7.9), Color3.fromRGB(24, 24, 25), {Material = Enum.Material.Rubber, CastShadow = false})
end
-- Marco de madera por dentro de la ventanilla
-- Dos molduras: la ancha pegada a la pared y una angosta encima, mas clara, con el filo gastado
for _, f in ipairs({
	{-5.42, -4.92, 1.5, 8.28, "FrameL"}, {4.92, 5.42, 1.5, 8.28, "FrameR"}, {-5.42, 5.42, 7.78, 8.28, "FrameTop"},
}) do
	dslab(store, "WindowTrim" .. f[5], f[1], f[2], f[3], f[4], -7.5, -7.36, TRIM, {Material = Enum.Material.WoodPlanks})
	dslab(store, "WindowMold" .. f[5], f[1] + 0.1, f[2] - 0.1, f[3] + 0.1, f[4] - 0.1, -7.4, -7.28, Color3.fromRGB(128, 94, 62), {Material = Enum.Material.Wood})
end
for _, c in ipairs({{-5.17, 8.03}, {5.17, 8.03}, {-5.17, 2.6}, {5.17, 2.6}}) do
	local screw = deco(store, "TrimScrew", Vector3.new(0.05, 0.12, 0.12), Vector3.new(c[1], c[2], -7.26), Color3.fromRGB(150, 140, 120), {Material = Enum.Material.Metal, CastShadow = false})
	screw.CFrame = CFrame.new(c[1], c[2], -7.26) * CFrame.Angles(0, math.rad(90), 0)
	screw.Shape = Enum.PartType.Cylinder
end

-- Repisa de afuera: ahi se suben las mascotas de los clientes para que se vean
part(store, "WindowSill", Vector3.new(10.8, 0.3, 1.0), Vector3.new(0, 1.35, -9.0), Color3.fromRGB(120, 116, 108), {Material = CONCRETE})
for _, x in ipairs({-4.6, 4.6}) do
	deco(store, "SillBracket", Vector3.new(0.2, 0.6, 0.8), Vector3.new(x, 0.95, -8.95), METAL, {Material = Enum.Material.Metal})
end

-- Cortina metalica enrollable. Se arma cerrada (cubre la ventanilla); StoreService la enrolla al empezar.
deco(store, "ShutterBox", Vector3.new(11, 0.7, 0.5), Vector3.new(0, 8.0, -8.78), Color3.fromRGB(80, 84, 88), {Material = Enum.Material.Metal})
local shutter = part(store, "Shutter", Vector3.new(10.6, 6.45, 0.12), Vector3.new(0, 4.725, -8.6), Color3.fromRGB(105, 108, 112), {Material = Enum.Material.Metal})
-- Las laminas van en mosaico por studs: al enrollarse (StoreService cambia el alto) no se estiran
for _, face in ipairs({Enum.NormalId.Back, Enum.NormalId.Front}) do
	local t = Instance.new("Texture")
	t.Face = face
	t.Texture = ART.Slats
	t.StudsPerTileU, t.StudsPerTileV = 2.2, 2.2
	t.Parent = shutter
end

-- Mostrador largo (16) y bajo (2.2) para que no tape al cliente; cuaderno y nota (la caja y el gato se arman mas abajo)
part(store, "Counter", Vector3.new(16, 2.2, 2), Vector3.new(0, 1.1, -6.5), WOOD, {Material = Enum.Material.Wood})
deco(store, "CounterTop", Vector3.new(16.2, 0.12, 2.2), Vector3.new(0, 2.26, -6.5), Color3.fromRGB(70, 62, 55), {Material = Enum.Material.Granite})
for i, x in ipairs({-6, -2, 2, 6}) do
	dslab(store, "CounterPanel" .. i, x - 1.6, x + 1.6, 0.45, 2.0, -5.52, -5.47, Color3.fromRGB(80, 56, 38), {Material = Enum.Material.Wood})
	-- Moldura alrededor de cada tablero
	for _, m in ipairs({{x - 1.66, x + 1.66, 2.0, 2.1}, {x - 1.66, x + 1.66, 0.35, 0.45}, {x - 1.66, x - 1.56, 0.45, 2.0}, {x + 1.56, x + 1.66, 0.45, 2.0}}) do
		dslab(store, "CounterMold", m[1], m[2], m[3], m[4], -5.52, -5.42, Color3.fromRGB(120, 86, 58), {Material = Enum.Material.Wood})
	end
end
dslab(store, "CounterKick", -8.02, 8.02, 0, 0.3, -5.52, -5.44, Color3.fromRGB(42, 30, 22), {Material = Enum.Material.Wood})
-- Cantos redondos de la cubierta y esquinas del frente
for _, z in ipairs({-5.4, -7.6}) do
	deco(store, "CounterNose", Vector3.new(16.2, 0.16, 0.16), Vector3.new(0, 2.25, z), Color3.fromRGB(88, 70, 54), {Shape = Enum.PartType.Cylinder, Material = Enum.Material.Wood})
end
for _, x in ipairs({-8, 8}) do
	deco(store, "CounterCorner", Vector3.new(2.2, 0.2, 0.2), Vector3.new(x, 1.1, -5.5), Color3.fromRGB(120, 86, 58),
		{CFrame = CFrame.new(x, 1.1, -5.5) * CFrame.Angles(0, 0, math.rad(90)), Shape = Enum.PartType.Cylinder, Material = Enum.Material.Wood})
end
-- El cuaderno: hojas, tapa de cuero cosido y su separador rojo (la pieza TabBookProp es la que usan las anomalias)
local tabBook = part(store, "TabBookProp", Vector3.new(1.2, 0.17, 1.6), Vector3.new(2.5, 2.405, -6.5), Color3.fromRGB(92, 58, 36), {Material = Enum.Material.Leather})
do
	local cover = Instance.new("Decal")
	cover.Face = Enum.NormalId.Top
	cover.Texture = "rbxassetid://128053451913105" -- BookArt.Leather
	cover.Parent = tabBook
	deco(store, "TabBookPages", Vector3.new(1.22, 0.09, 1.5), Vector3.new(2.52, 2.4, -6.5), Color3.fromRGB(226, 212, 176), {Material = Enum.Material.Cardboard, CastShadow = false})
	deco(store, "TabBookRibbon", Vector3.new(0.09, 0.012, 1.9), Vector3.new(2.7, 2.497, -6.42), Color3.fromRGB(150, 32, 28), {Material = Enum.Material.Fabric, CastShadow = false})
end
part(store, "Note", Vector3.new(0.9, 0.06, 1.1), Vector3.new(-1.1, 2.35, -6.3), Color3.fromRGB(240, 236, 220), {Transparency = 1})
end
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

local TO_SHOP = Vector3.new(0, 0, -1)   -- repisas de la tienda y de la bodega: el frente mira hacia -Z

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
	set(sg, "LightInfluence", 0.9)
	return p
end

-- Mercaderia con colores creibles: menos saturada, sin neon ni papel metalico ni vidrio brillante (si no parecen bloques que
-- brillan). Las etiquetas (SurfaceGui) se apagan igual para que sigan el color de su pieza.
local function mute(c)
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, s * 0.78, math.min(v, 0.95) * 0.92)
end
local function calm(root)
	local list = root:GetDescendants()
	table.insert(list, root)
	for _, d in ipairs(list) do
		if d:IsA("BasePart") then
			local m = d.Material
			if m == Enum.Material.Neon or m == Enum.Material.Foil or m == Enum.Material.Metal then
				d.Material = Enum.Material.SmoothPlastic
			elseif m == Enum.Material.Glass and d.Transparency < 0.3 then
				d.Material = Enum.Material.Plastic
			end
			d.Reflectance = 0
			d.Color = mute(d.Color)
		elseif d:IsA("TextLabel") or d:IsA("Frame") then
			d.BackgroundColor3 = mute(d.BackgroundColor3)
		end
	end
end
---------------------------------------------------------------------
-- Productos armados con piezas (si no hay modelo en ReplicatedStorage.Assets.Products)
-- Cada funcion recibe el CFrame del centro de la base de la unidad; su frente mira a quien compra.
-- front: es la fila de enfrente. Solo esa lleva etiqueta y detalle; las de atras son dos o tres piezas.
---------------------------------------------------------------------
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- SurfaceGui de etiqueta: se apaga de lejos para no cargar el celular
local function labelGui(p, ppu)
	local sg = frontGui(p, ppu or 100, 0.85)
	set(sg, "MaxDistance", 60)
	return sg
end
local function word(gui, text, x, y, w, h, color, fontEnum)
	return guiLabel(gui, "Word", text, UDim2.fromScale(x, y), UDim2.fromScale(w, h), color, fontEnum or LABEL_FONT)
end
local function blob(gui, x, y, w, h, color, round)
	return guiFrame(gui, "Shape", UDim2.fromScale(x, y), UDim2.fromScale(w, h), color, 0, round)
end
-- Etiqueta pegada a algo curvo (latas y frascos): una plaquita delante
local function plate(parent, w, h, cf, color)
	return labelGui(piece(parent, "Label", Vector3.new(w, h, 0.02), cf, color), 140)
end

-- Caja de carton de pie: cuerpo y tapa que sobresale
local function box(parent, cf, w, h, d, color, lidColor)
	local body = piece(parent, "Box", Vector3.new(w, h, d), cf * CFrame.new(0, h / 2, 0), color, {Material = Enum.Material.Cardboard})
	piece(parent, "Lid", Vector3.new(w + 0.05, 0.08, d + 0.05), cf * CFrame.new(0, h + 0.03, 0), lidColor, {Material = Enum.Material.Cardboard})
	return body
end

-- Carton de leche o jugo: cuerpo, techo de dos aguas y cresta; art dibuja la etiqueta en el frente
local function carton(parent, cf, front, color, top, art)
	local body = piece(parent, "Carton", Vector3.new(0.44, 0.82, 0.44), cf * CFrame.new(0, 0.41, 0), color)
	for _, s in ipairs({-1, 1}) do
		piece(parent, "Gable", Vector3.new(0.44, 0.03, 0.32), cf * CFrame.new(0, 0.93, s * 0.11) * CFrame.Angles(math.rad(45 * s), 0, 0), top)
	end
	piece(parent, "Ridge", Vector3.new(0.44, 0.12, 0.04), cf * CFrame.new(0, 1.08, 0), top)
	if front then
		art(labelGui(body, 120))
	end
end

local PRODUCT = {}

function PRODUCT.Cookies(parent, cf, front)
	local body = box(parent, cf, 0.9, 0.56, 0.32, rgb(44, 60, 124), rgb(230, 186, 84))
	if not front then
		return
	end
	local g = labelGui(body)
	word(g, "CHOCO COOKIES", 0.04, 0.04, 0.92, 0.3, rgb(255, 224, 140), SIGN_FONT)
	blob(g, 0.06, 0.4, 0.88, 0.54, rgb(236, 220, 180), 0.2) -- ventana
	for _, x in ipairs({-0.25, 0, 0.25}) do
		local at = cf * CFrame.new(x, 0.2, -0.175)
		frontDisc(parent, "Cookie", 0.04, 0.23, at, rgb(178, 118, 62))
		frontDisc(parent, "Chip", 0.03, 0.055, at * CFrame.new(0.04, 0.035, -0.025), rgb(62, 36, 22))
		frontDisc(parent, "Chip", 0.03, 0.045, at * CFrame.new(-0.045, -0.03, -0.025), rgb(62, 36, 22))
	end
end

function PRODUCT.Donuts(parent, cf, front)
	local body = box(parent, cf, 1.0, 0.7, 0.34, rgb(232, 170, 186), rgb(196, 80, 118))
	if not front then
		return
	end
	local g = labelGui(body)
	blob(g, 0.05, 0.06, 0.9, 0.56, rgb(250, 236, 214), 0.15) -- ventana
	word(g, "DONUTS", 0.1, 0.66, 0.8, 0.3, rgb(128, 34, 70), SIGN_FONT)
	for i, x in ipairs({-0.29, 0, 0.29}) do
		local at = cf * CFrame.new(x, 0.46, -0.185)
		frontDisc(parent, "Donut", 0.04, 0.27, at, rgb(200, 138, 74))
		frontDisc(parent, "Icing", 0.02, 0.23, at * CFrame.new(0, 0.012, -0.025), if i == 2 then rgb(104, 58, 36) else rgb(236, 112, 160))
		frontDisc(parent, "Hole", 0.02, 0.075, at * CFrame.new(0, 0, -0.04), rgb(250, 236, 214))
	end
end

function PRODUCT.CrunchyChips(parent, cf, front)
	local body = piece(parent, "Bag", Vector3.new(0.66, 0.78, 0.24), cf * CFrame.new(0, 0.49, 0), rgb(226, 158, 34))
	for _, y in ipairs({0.07, 0.92}) do
		piece(parent, "Crimp", Vector3.new(0.72, 0.09, 0.08), cf * CFrame.new(0, y, 0), rgb(186, 118, 22))
	end
	if front then
		local g = labelGui(body)
		blob(g, 0.06, 0.08, 0.88, 0.46, rgb(176, 32, 28), 0.4)
		word(g, "CRUNCHY\nCHIPS", 0.12, 0.11, 0.76, 0.4, rgb(255, 238, 196), SIGN_FONT)
		for _, c in ipairs({{0.12, 0.64}, {0.4, 0.73}, {0.62, 0.61}}) do
			blob(g, c[1], c[2], 0.28, 0.17, rgb(250, 212, 100), 0.5)
		end
	end
end

function PRODUCT.Bread(parent, cf, front)
	piece(parent, "Loaf", Vector3.new(1.06, 0.32, 0.46), cf * CFrame.new(0, 0.17, 0), rgb(196, 140, 78), {Material = Enum.Material.Sand})
	local top = piece(parent, "Top", Vector3.new(1.06, 0.46, 0.46), cf * CFrame.new(0, 0.33, 0), rgb(208, 152, 86), {Material = Enum.Material.Sand})
	top.Shape = Enum.PartType.Cylinder
	local bag = piece(parent, "Bag", Vector3.new(1.14, 0.6, 0.54), cf * CFrame.new(0, 0.3, 0), rgb(245, 245, 245), {Transparency = 0.8})
	piece(parent, "Tie", Vector3.new(0.08, 0.14, 0.14), cf * CFrame.new(0.6, 0.3, 0), rgb(40, 90, 200))
	if front then
		local g = labelGui(bag)
		blob(g, 0.24, 0.2, 0.52, 0.64, rgb(246, 242, 228), 0.3)
		word(g, "WHITE\nBREAD", 0.28, 0.24, 0.44, 0.56, rgb(30, 70, 170), SIGN_FONT)
	end
end

function PRODUCT.Eggs(parent, cf, front)
	local shell = rgb(176, 168, 150)
	piece(parent, "Tray", Vector3.new(1.1, 0.2, 0.5), cf * CFrame.new(0, 0.1, 0), shell, {Material = Enum.Material.Cardboard})
	for _, x in ipairs({-0.36, 0, 0.36}) do
		for _, z in ipairs({-0.12, 0.12}) do
			local egg = piece(parent, "Egg", Vector3.new(0.24, 0.24, 0.24), cf * CFrame.new(x, 0.27, z), rgb(236, 222, 196))
			egg.Shape = Enum.PartType.Ball
		end
	end
	piece(parent, "Lid", Vector3.new(1.1, 0.04, 0.5), cf * CFrame.new(0, 0.42, 0.36) * CFrame.Angles(math.rad(-65), 0, 0), shell, {Material = Enum.Material.Cardboard})
	if front then
		sticker(parent, Vector3.new(0.62, 0.15, 0.02), cf * CFrame.new(0, 0.1, -0.26), shell, rgb(60, 45, 30), "FARM EGGS")
	end
end

function PRODUCT.Milk(parent, cf, front)
	local white, blue = rgb(240, 242, 245), rgb(40, 100, 200)
	carton(parent, cf, front, white, white, function(g)
		blob(g, 0, 0.5, 1, 0.5, blue)
		blob(g, -0.1, 0.44, 0.7, 0.16, blue, 1) -- ola de leche
		blob(g, 0.62, 0.08, 0.24, 0.14, rgb(36, 36, 40), 1) -- manchas de vaca
		blob(g, 0.12, 0.2, 0.18, 0.12, rgb(36, 36, 40), 1)
		word(g, "MILK", 0.06, 0.62, 0.88, 0.3, white, SIGN_FONT)
	end)
end

function PRODUCT.OrangeJuice(parent, cf, front)
	local orange, cream = rgb(240, 142, 28), rgb(250, 238, 205)
	carton(parent, cf, front, orange, cream, function(g)
		blob(g, 0.14, 0.08, 0.72, 0.4, cream, 1)
		blob(g, 0.24, 0.135, 0.52, 0.29, rgb(250, 178, 50), 1) -- rodaja
		blob(g, 0.48, 0.135, 0.04, 0.29, cream)
		blob(g, 0.24, 0.265, 0.52, 0.025, cream)
		word(g, "ORANGE\nJUICE", 0.06, 0.55, 0.88, 0.4, rgb(255, 250, 235), SIGN_FONT)
	end)
end

function PRODUCT.BubbleSoda(parent, cf, front)
	local red = rgb(198, 34, 40)
	standing(parent, "Can", 0.86, 0.44, cf * CFrame.new(0, 0.43, 0), red)
	standing(parent, "Rim", 0.06, 0.4, cf * CFrame.new(0, 0.89, 0), rgb(196, 200, 206))
	if front then
		local g = plate(parent, 0.32, 0.56, cf * CFrame.new(0, 0.43, -0.23), red)
		word(g, "BUBBLE\nSODA", 0.04, 0.3, 0.92, 0.46, rgb(255, 246, 232), SIGN_FONT)
		for _, b in ipairs({{0.16, 0.08, 0.26}, {0.52, 0.14, 0.18}, {0.62, 0.8, 0.22}}) do
			blob(g, b[1], b[2], b[3], b[3] * 0.57, rgb(255, 190, 190), 1)
		end
	end
end

function PRODUCT.Soup(parent, cf, front)
	local red, cream = rgb(188, 38, 32), rgb(238, 230, 212)
	standing(parent, "Can", 0.5, 0.38, cf * CFrame.new(0, 0.25, 0), rgb(180, 182, 188))
	standing(parent, "Band", 0.34, 0.39, cf * CFrame.new(0, 0.25, 0), red)
	if front then
		local g = plate(parent, 0.28, 0.3, cf * CFrame.new(0, 0.25, -0.2), cream)
		word(g, "TOMATO\nSOUP", 0.05, 0.06, 0.9, 0.56, red, SIGN_FONT)
		blob(g, 0.34, 0.66, 0.32, 0.28, red, 1) -- jitomate
		blob(g, 0.44, 0.62, 0.12, 0.09, rgb(60, 130, 60), 0.4)
	end
end

function PRODUCT.Coffee(parent, cf, front)
	local brown, gold = rgb(70, 44, 30), rgb(205, 160, 70)
	local bag = piece(parent, "Bag", Vector3.new(0.56, 0.74, 0.3), cf * CFrame.new(0, 0.37, 0), brown)
	piece(parent, "Fold", Vector3.new(0.58, 0.14, 0.14), cf * CFrame.new(0, 0.81, 0), brown)
	piece(parent, "Clip", Vector3.new(0.3, 0.05, 0.17), cf * CFrame.new(0, 0.86, 0), gold)
	if front then
		local g = labelGui(bag)
		blob(g, 0.04, 0.24, 0.92, 0.5, gold, 0.15)
		word(g, "MORNING\nCOFFEE", 0.08, 0.27, 0.84, 0.3, rgb(40, 25, 15), SIGN_FONT)
		blob(g, 0.36, 0.6, 0.24, 0.1, brown, 0.3) -- taza
		blob(g, 0.58, 0.62, 0.08, 0.05, brown, 1)
	end
end

function PRODUCT.ToiletPaper(parent, cf, front)
	local sleeve = piece(parent, "Sleeve", Vector3.new(1.15, 0.6, 0.56), cf * CFrame.new(0, 0.3, 0), rgb(235, 242, 248), {Transparency = 0.7})
	for _, x in ipairs({-0.28, 0.28}) do
		frontDisc(parent, "Roll", 0.52, 0.54, cf * CFrame.new(x, 0.29, 0), rgb(242, 240, 232), {Material = Enum.Material.Fabric})
		if front then
			frontDisc(parent, "Core", 0.02, 0.2, cf * CFrame.new(x, 0.34, -0.265), rgb(150, 118, 78))
		end
	end
	if front then
		local g = labelGui(sleeve)
		blob(g, 0, 0.68, 1, 0.32, rgb(70, 150, 210))
		word(g, "SOFT ROLLS", 0.08, 0.7, 0.84, 0.28, rgb(255, 255, 255), SIGN_FONT)
	end
end

function PRODUCT.PeanutButter(parent, cf, front)
	standing(parent, "Jar", 0.62, 0.52, cf * CFrame.new(0, 0.31, 0), rgb(176, 114, 52), {Material = Enum.Material.Glass, Transparency = 0.1})
	standing(parent, "JarLid", 0.1, 0.54, cf * CFrame.new(0, 0.67, 0), rgb(196, 40, 34))
	if front then
		local g = plate(parent, 0.4, 0.3, cf * CFrame.new(0, 0.32, -0.27), rgb(242, 226, 186))
		word(g, "PEANUT\nBUTTER", 0.05, 0.08, 0.9, 0.84, rgb(120, 66, 24), SIGN_FONT)
	end
end

-- La pizza entera va dibujada en la caja: una sola pieza
function PRODUCT.FrozenPizza(parent, cf, front)
	local red = rgb(196, 44, 36)
	local body = piece(parent, "Box", Vector3.new(1.0, 1.0, 0.14), cf * CFrame.new(0, 0.5, 0), red, {Material = Enum.Material.Cardboard})
	if not front then
		return
	end
	local g = labelGui(body)
	blob(g, 0.14, 0.04, 0.72, 0.72, rgb(186, 120, 56), 1) -- orilla
	blob(g, 0.2, 0.1, 0.6, 0.6, rgb(240, 188, 80), 1)
	for _, p in ipairs({{0.3, 0.2}, {0.56, 0.18}, {0.44, 0.38}, {0.28, 0.48}, {0.58, 0.46}}) do
		blob(g, p[1], p[2], 0.13, 0.13, rgb(168, 38, 30), 1)
	end
	blob(g, 0, 0.78, 1, 0.22, rgb(32, 60, 128))
	word(g, "FROZEN PIZZA", 0.05, 0.8, 0.9, 0.18, rgb(255, 246, 225), SIGN_FONT)
end

-- Relleno de las repisas (no se vende): botellas de agua y frascos de mermelada
function PRODUCT.Water(parent, cf, front)
	local glassy = {Material = Enum.Material.Glass, Transparency = 0.45}
	local body, blue = rgb(175, 205, 230), rgb(40, 110, 190)
	standing(parent, "Body", 0.9, 0.4, cf * CFrame.new(0, 0.45, 0), body, glassy)
	standing(parent, "Band", 0.3, 0.42, cf * CFrame.new(0, 0.45, 0), blue)
	standing(parent, "Neck", 0.22, 0.17, cf * CFrame.new(0, 1.01, 0), body, glassy)
	standing(parent, "Cap", 0.08, 0.2, cf * CFrame.new(0, 1.16, 0), blue)
	if front then
		sticker(parent, Vector3.new(0.28, 0.22, 0.02), cf * CFrame.new(0, 0.45, -0.215), blue, rgb(255, 255, 255), "WATER")
	end
end

function PRODUCT.Jam(parent, cf)
	local c = rndPick({rgb(150, 30, 60), rgb(120, 40, 120), rgb(200, 90, 30), rgb(60, 120, 50)})
	standing(parent, "Jam", 0.5, 0.42, cf * CFrame.new(0, 0.25, 0), c, {Material = Enum.Material.Glass, Transparency = 0.2})
	standing(parent, "JamLid", 0.08, 0.44, cf * CFrame.new(0, 0.54, 0), rgb(225, 220, 205))
end

---------------------------------------------------------------------
-- Letrero de tienda: carton con franja de color, titulo con contorno, dos tachuelas y una sombra pintada detras
-- (otra pieza: en celular sin sombras igual se ve despegado de la pared)
---------------------------------------------------------------------
local function shopSign(parent, name, cf, w, h, title, accent, shadow)
	if shadow then
		piece(parent, name .. "Shadow", Vector3.new(w, h, 0.02), cf * CFrame.new(0.12, -0.12, 0.05), rgb(14, 11, 9), {Transparency = 0.5})
	end
	local card = piece(parent, name, Vector3.new(w, h, 0.08), cf, rgb(206, 170, 122), {Material = Enum.Material.Cardboard})
	local g = frontGui(card, 50, 0.3)
	set(g, "Brightness", 1.3)
	blob(g, 0.025, 0.09, 0.95, 0.82, accent, 0.16)
	local text = word(g, title, 0.09, 0.19, 0.82, 0.62, rgb(255, 247, 228), SIGN_FONT)
	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(30, 20, 14)
	stroke.Thickness = 1.5
	stroke.Parent = text
	for _, x in ipairs({0.04, 0.935}) do
		guiFrame(g, "Tack", UDim2.fromScale(x, 0.44), UDim2.fromOffset(6, 6), rgb(226, 214, 180), 0, 1)
	end
	return card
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
		local ok, err = pcall(function()
			m:ScaleTo(m:GetScale() * factor)
		end)
		if not ok then
			warn("[BuildMap] no se pudo escalar " .. template.Name .. ": " .. tostring(err))
		end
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
		local ok, err = pcall(function()
			m:ScaleTo(m:GetScale() * factor)
		end)
		if not ok then
			warn("[BuildMap] no se pudo escalar " .. template.Name .. ": " .. tostring(err))
		end
	end
	local bb, newSize = m:GetBoundingBox()
	m:PivotTo(cf * CFrame.new(0, newSize.Y / 2, 0) * bb:ToObjectSpace(m:GetPivot()))
	return m
end

-- Arma el contenedor `name` con el modelo real `assetName` (si existe): una pieza Root invisible del tamaño
-- de la caja hace de PrimaryPart (y de choque si solid) y el modelo va adentro. Devuelve nil si no hay modelo.
local function assetProp(parent, name, assetName, box, cf, solid)
	if BROKEN[assetName] then
		return nil
	end
	local template = assetProps and assetProps:FindFirstChild(assetName)
	if not template or not (template:IsA("Model") or template:IsA("BasePart")) then
		return nil
	end
	local m = model(parent, name)
	local root = propPiece(m, "Root", box, cf * CFrame.new(0, box.Y / 2, 0), Color3.new(1, 1, 1), {Transparency = 1, CanQuery = false, CastShadow = false})
	root.CanCollide = solid == true
	m.PrimaryPart = root
	local ok, err = pcall(fitAsset, template, m, box, cf)
	if not ok then
		warn("[BuildMap] modelo " .. assetName .. " fallo, se arman piezas: " .. tostring(err))
		m:Destroy()
		return nil
	end
	return m
end

-- (Estantes del fondo, productos y gondolas: se arman mas abajo, con las medidas nuevas, despues de agrandar la tienda)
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

---------------------------------------------------------------------
-- Muebles de la ronda 12 (ReplicatedStorage.Assets.Shop12.<Nombre>): se modelan con tools/props/props.py y se
-- importan desde docs/modelos/props. El frente del modelo importado mira a -Z; si llega girado, se corrige con el
-- atributo Turn (grados) en el modelo de Assets. Si falta un modelo, queda el mueble de siempre.
---------------------------------------------------------------------
local shop12 = {
	-- Caja de cada mueble respecto a su origen ("Bounds" de docs/modelos/props/<Nombre>.json). El origen es el
	-- centro de la base, o el centro de la cara de atras de la placa en los de pared (telefono y fusibles).
	Box = {
		Phone = {Center = Vector3.new(0, -0.018, -0.454), Size = Vector3.new(1.5, 2.536, 0.907)},
		ATM = {Center = Vector3.new(0, 3, -0.035), Size = Vector3.new(2.7, 6, 2.231)},
		IceFreezer = {Center = Vector3.new(0, 3.5, 0.019), Size = Vector3.new(3.4, 7, 2.841)},
		FuseBox = {Center = Vector3.new(0.046, 0.15, -1.167), Size = Vector3.new(2.492, 3.4, 2.334)},
	},
	-- Alto de cada bebida de DrinksFridge
	Height = {Bottle = 1.2, Can = 0.62, Water = 1.12, Juice = 0.86},
}
do
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	shop12.Folder = assets and assets:FindFirstChild("Shop12")
end

function shop12.find(name)
	return shop12.Folder and shop12.Folder:FindFirstChild(name)
end

-- Limites en ejes del mundo de una lista de piezas: centro y tamano
function shop12.extents(pieces)
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, p in ipairs(pieces) do
		for _, x in ipairs({-0.5, 0.5}) do
			for _, y in ipairs({-0.5, 0.5}) do
				for _, z in ipairs({-0.5, 0.5}) do
					local corner = p.CFrame * (p.Size * Vector3.new(x, y, z))
					lo, hi = lo:Min(corner), hi:Max(corner)
				end
			end
		end
	end
	return (lo + hi) / 2, hi - lo
end

-- Clona Assets.Shop12.<assetName> con su origen en cf (frente hacia -Z de cf), escalado al tamano de Box. Las piezas
-- quedan directas en el contenedor (AnomalyService busca Store.Phone.Receiver). Devuelve nil si no hay modelo.
function shop12.place(parent, name, assetName, cf, solid)
	local template = shop12.find(assetName)
	if not template then
		return nil
	end
	local clone = template:Clone()
	local pieces = if clone:IsA("BasePart") then {clone} else {}
	for _, dsc in ipairs(clone:GetDescendants()) do
		if dsc:IsA("LuaSourceContainer") then
			dsc:Destroy()
		elseif dsc:IsA("BasePart") then
			table.insert(pieces, dsc)
		end
	end
	if #pieces == 0 then
		warn("[BuildMap] Assets.Shop12." .. assetName .. " no tiene piezas")
		return nil
	end
	local center = shop12.extents(pieces)
	local turn = CFrame.new(center) * CFrame.Angles(0, math.rad(template:GetAttribute("Turn") or 0), 0) * CFrame.new(-center)
	for _, p in ipairs(pieces) do
		p.CFrame = turn * p.CFrame
	end
	local size
	center, size = shop12.extents(pieces)
	local box = shop12.Box[assetName]
	local factor = box.Size.Y / size.Y
	if math.abs(size.X * factor - box.Size.X) > box.Size.X * 0.15 then
		warn("[BuildMap] Assets.Shop12." .. assetName .. " no tiene las proporciones esperadas: revisa su atributo Turn")
	end
	local m = model(parent, name)
	local root = propPiece(m, "Root", box.Size, cf * CFrame.new(box.Center), Color3.new(1, 1, 1), {Transparency = 1, CanQuery = false, CastShadow = false})
	root.CanCollide = solid == true
	m.PrimaryPart = root
	for _, p in ipairs(pieces) do
		local offset = box.Center + (p.Position - center) * factor
		p.Size *= factor
		p.CFrame = cf * CFrame.new(offset) * p.CFrame.Rotation
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = true
		p.Parent = m
	end
	if not clone:IsA("BasePart") then
		clone:Destroy()
	end
	return m
end

-- Las cuatro bebidas de DrinksFridge ({Bottle, Can, Water, Juice}), o nil si falta el modelo o alguna
function shop12.drinks()
	local template = shop12.find("DrinksFridge")
	if not template then
		return nil
	end
	local set = {Turn = template:GetAttribute("Turn") or 0}
	for name in pairs(shop12.Height) do
		local p = template:FindFirstChild(name, true)
		if not (p and p:IsA("BasePart")) then
			warn("[BuildMap] a Assets.Shop12.DrinksFridge le falta la pieza " .. name)
			return nil
		end
		set[name] = p
	end
	return set
end

-- Una bebida parada en pos (centro de su base), con la etiqueta hacia -X (la puerta del refri)
function shop12.drink(parent, set, name, pos)
	local p = set[name]:Clone()
	local height = shop12.Height[name]
	local _, size = shop12.extents({p})
	p.Size *= height / size.Y
	p.CFrame = facing(pos + Vector3.new(0, height / 2, 0), Vector3.new(-1, 0, 0)) * CFrame.Angles(0, math.rad(set.Turn), 0) * p.CFrame.Rotation
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false -- son muchas: sin sombra por el celular
	p.Parent = parent
end

local INSIDE = Vector3.new(0, 0, 1) -- la pared del frente por dentro mira hacia quien atiende
local PAPER = Color3.fromRGB(214, 202, 170)
local INK = Color3.fromRGB(38, 30, 24)
-- Pieza delgada de a hasta b (palos, cables)
local function rod(parent, name, a, b, thick, color, props)
	local d = b - a
	local mid = (a + b) / 2
	local cf = if math.abs(d.X) + math.abs(d.Z) < 1e-3 then CFrame.new(mid) else CFrame.lookAt(mid, b) * CFrame.Angles(math.rad(90), 0, 0)
	return piece(parent, name, Vector3.new(thick, d.Magnitude, thick), cf, color, props)
end

---------------------------------------------------------------------
-- Reloj de pared: aro de metal con bisel en relieve, esfera de papel viejo con numeros, agujas con sombra y vidrio.
-- StoreService.SetWallClock mueve "HourHand", "MinuteHand" y "SecondHand" a partir de la pieza "Face" (no cambiar
-- esos nombres ni las distancias -0.07 / -0.15 / -0.17 / -0.19 respecto del centro).
---------------------------------------------------------------------
do
local clock = model(store, "WallClock")
local clockCF = facing(Vector3.new(-10, 8.9, -7.42), INSIDE)
local STEEL = Color3.fromRGB(148, 140, 122)
local DARK_STEEL = Color3.fromRGB(62, 56, 48)
local function disc(name, thick, diameter, z, color, props)
	local p = piece(clock, name, Vector3.new(thick, diameter, diameter), clockCF * CFrame.new(0, 0, z) * CFrame.Angles(0, math.rad(90), 0), color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end
local rim = disc("Rim", 0.2, 3.7, 0.05, DARK_STEEL, {Material = Enum.Material.Metal})
rim.CastShadow = true
-- Bisel: aro en relieve hecho de segmentos cortos
for i = 1, 24 do
	local a = i / 24 * math.pi * 2
	piece(clock, "Bezel", Vector3.new(0.46, 0.24, 0.24), clockCF * CFrame.Angles(0, 0, a) * CFrame.new(0, 1.6, -0.17), STEEL, {Material = Enum.Material.Metal})
end
local face = disc("Face", 0.06, 2.95, -0.07, Color3.fromRGB(214, 200, 164))
local dial = piece(clock, "Dial", Vector3.new(2.8, 2.8, 0.02), clockCF * CFrame.new(0, 0, -0.12), Color3.new(1, 1, 1), {Transparency = 1})
local dialGui = frontGui(dial, 120, 0.75)
for h = 1, 12 do
	local a = h / 12 * math.pi * 2
	guiLabel(dialGui, "N" .. h, tostring(h), UDim2.fromScale(0.5 + math.sin(a) * 0.36, 0.5 - math.cos(a) * 0.36), UDim2.fromScale(0.15, 0.15), INK, OLD_FONT,
		{AnchorPoint = Vector2.new(0.5, 0.5)})
end
for m = 0, 59 do
	local a = m / 60 * math.pi * 2
	local big = m % 5 == 0
	local tick = guiFrame(dialGui, "Tick" .. m, UDim2.fromScale(0.5 + math.sin(a) * 0.465, 0.5 - math.cos(a) * 0.465), UDim2.fromScale(if big then 0.016 else 0.008, if big then 0.055 else 0.03), INK, 0, nil, math.deg(a))
	tick.AnchorPoint = Vector2.new(0.5, 0.5)
end
guiLabel(dialGui, "Maker", "EST. 1971", UDim2.fromScale(0.34, 0.62), UDim2.fromScale(0.32, 0.07), Color3.fromRGB(96, 76, 52), TYPE_FONT)
guiFrame(dialGui, "Stain", UDim2.fromScale(0.55, 0.58), UDim2.fromScale(0.3, 0.22), Color3.fromRGB(110, 82, 45), 0.78, 1)
guiFrame(dialGui, "Stain2", UDim2.fromScale(0.15, 0.2), UDim2.fromScale(0.18, 0.14), Color3.fromRGB(90, 70, 40), 0.82, 1)

-- Agujas: la pieza es invisible y la forma va dibujada en su cara, dos veces: primero su sombra, corrida unos pixeles
local function clockHand(name, w, len, shape, color)
	local p = piece(clock, name, Vector3.new(w, len, 0.03), clockCF, Color3.fromRGB(20, 16, 14), {Transparency = 1})
	local g = frontGui(p, 150, 0.7)
	shape(g, Color3.fromRGB(70, 52, 30), 0.6, 5)
	shape(g, color, 0, 0)
	return p
end
local INKHAND = Color3.fromRGB(20, 16, 14)
local hourHand = clockHand("HourHand", 0.42, 1.0, function(g, color, t, off)
	guiFrame(g, "Shaft", UDim2.new(0.5, -5 + off, 0.2, off), UDim2.new(0, 10, 0.78, 0), color, t)
	guiFrame(g, "Leaf", UDim2.new(0.5, -15 + off, 0.2, off), UDim2.fromOffset(30, 30), color, t, nil, 45)
end, INKHAND)
local minuteHand = clockHand("MinuteHand", 0.3, 1.4, function(g, color, t, off)
	guiFrame(g, "Shaft", UDim2.new(0.5, -3 + off, 0.12, off), UDim2.new(0, 6, 0.86, 0), color, t)
	guiFrame(g, "Tip", UDim2.new(0.5, -9 + off, 0.05, off), UDim2.fromOffset(18, 18), color, t, nil, 45)
end, INKHAND)
local secondHand = clockHand("SecondHand", 0.14, 1.5, function(g, color, t, off)
	guiFrame(g, "Needle", UDim2.new(0.5, -1 + off, 0, off), UDim2.new(0, 2, 1, 0), color, t)
	guiFrame(g, "Weight", UDim2.new(0.5, -4 + off, 0.9, off), UDim2.fromOffset(8, 8), color, t, 1)
end, Color3.fromRGB(165, 30, 25))
-- Mismas cuentas que StoreService.SetWallClock: arranca en 10:00
hourHand.CFrame = clockCF * CFrame.Angles(0, 0, 10 / 12 * math.pi * 2) * CFrame.new(0, hourHand.Size.Y / 2 - 0.04, -0.15)
minuteHand.CFrame = clockCF * CFrame.new(0, minuteHand.Size.Y / 2 - 0.04, -0.17)
secondHand.CFrame = clockCF * CFrame.new(0, secondHand.Size.Y / 2 - 0.2, -0.19)
disc("Cap", 0.05, 0.22, -0.21, Color3.fromRGB(150, 118, 58), {Material = Enum.Material.Metal})
disc("CapPin", 0.04, 0.09, -0.235, DARK_STEEL, {Material = Enum.Material.Metal})
disc("Glass", 0.02, 2.98, -0.25, Color3.fromRGB(220, 230, 235), {Transparency = 0.93, Reflectance = 0.05}) -- sin Material Glass: tapa los SurfaceGui de atras
piece(clock, "Crack", Vector3.new(0.02, 1.3, 0.01), clockCF * CFrame.new(0.45, 0.35, -0.265) * CFrame.Angles(0, 0, math.rad(35)), Color3.fromRGB(230, 235, 240), {Transparency = 0.45})
piece(clock, "Crack2", Vector3.new(0.02, 0.7, 0.01), clockCF * CFrame.new(0.08, 0.8, -0.265) * CFrame.Angles(0, 0, math.rad(-20)), Color3.fromRGB(230, 235, 240), {Transparency = 0.45})
-- Tornillos del aro
for _, a in ipairs({45, 135, 225, 315}) do
	frontDisc(clock, "Screw", 0.05, 0.11, clockCF * CFrame.Angles(0, 0, math.rad(a)) * CFrame.new(0, 1.6, -0.31), DARK_STEEL, {Material = Enum.Material.Metal})
end
clock.PrimaryPart = face
end

---------------------------------------------------------------------
-- Reglas del turno de noche (papel viejo con cinta), encima de la barra del cafe
---------------------------------------------------------------------
do
local rulesCF = facing(Vector3.new(-14.2, 7.1, -7.46), INSIDE)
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
end

---------------------------------------------------------------------
-- Cartel de desaparecido (arriba de la planta)
---------------------------------------------------------------------
do
local missingCF = facing(Vector3.new(-17.6, 7.6, -7.46), INSIDE)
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
end

---------------------------------------------------------------------
-- Anuncio viejo de refresco (la anomalia "Poster" le cambia el texto de Label)
---------------------------------------------------------------------
do
local posterCF = facing(Vector3.new(-6.6, 6.6, -7.46), INSIDE)
local posterSize = Vector3.new(1.7, 2.6, 0.03)
local poster = piece(store, "Poster", posterSize, posterCF, Color3.fromRGB(138, 58, 50))
local posterGui = frontGui(poster, 90, 0.7)
guiFrame(posterGui, "Cap", UDim2.fromScale(0.3, 0.06), UDim2.fromScale(0.4, 0.26), Color3.fromRGB(200, 185, 150), 0, 1)
guiLabel(posterGui, "Label", "BUBBLE SODA\nFeel the bubbles!", UDim2.fromScale(0.06, 0.36), UDim2.fromScale(0.88, 0.5), Color3.fromRGB(236, 222, 190), SIGN_FONT)
guiFrame(posterGui, "Fade", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(235, 225, 200), 0.72)
ageSheet(posterGui, 11)
tape(store, "PosterTape", posterCF, posterSize, -1)
end

---------------------------------------------------------------------
-- Pared izquierda: pizarra de precios, cartel pintado de Ms. Alice y vela (miran hacia +X). El calendario va en la oficina.
---------------------------------------------------------------------
do
	-- Pizarra: "Label" y "Title" son los textos que cambia la anomalia PriceBoard
	local board = part(store, "PriceBoard", Vector3.new(0.16, 3, 3.6), Vector3.new(-19.91, 7.2, -4.8), Color3.fromRGB(30, 36, 32), {Material = Enum.Material.Slate, CanCollide = false})
	local boardLabel, boardGui = surfaceText(board, Enum.NormalId.Right, "Donuts  $1.50\nEggs  $3.00\nMilk  $2.50", Color3.fromRGB(30, 36, 32), Color3.fromRGB(228, 228, 212), CHALK_FONT)
	boardLabel.BackgroundTransparency = 1
	boardLabel.Position = UDim2.fromScale(0.08, 0.3)
	boardLabel.Size = UDim2.fromScale(0.84, 0.56)
	set(boardGui, "LightInfluence", 0.6)
	guiLabel(boardGui, "Title", "TODAY'S PRICES", UDim2.fromScale(0.08, 0.05), UDim2.fromScale(0.84, 0.18), Color3.fromRGB(235, 200, 120), CHALK_FONT)
	-- Rayas y borrones de gis
	guiFrame(boardGui, "Underline", UDim2.fromScale(0.16, 0.245), UDim2.fromScale(0.68, 0.012), Color3.fromRGB(235, 200, 120), 0.3, nil, -1)
	guiFrame(boardGui, "Smear", UDim2.fromScale(0.62, 0.84), UDim2.fromScale(0.3, 0.1), Color3.fromRGB(220, 224, 214), 0.9, 1, -6)
	local OAK = Color3.fromRGB(104, 70, 44)
	local function wood(name, size, pos)
		deco(store, name, size, pos, OAK, {Material = Enum.Material.Wood})
	end
	wood("BoardFrame", Vector3.new(0.24, 0.2, 3.94), Vector3.new(-19.88, 8.78, -4.8))
	wood("BoardFrame", Vector3.new(0.24, 0.2, 3.94), Vector3.new(-19.88, 5.62, -4.8))
	wood("BoardFrame", Vector3.new(0.24, 3.0, 0.2), Vector3.new(-19.88, 7.2, -6.7))
	wood("BoardFrame", Vector3.new(0.24, 3.0, 0.2), Vector3.new(-19.88, 7.2, -2.9))
	wood("ChalkTray", Vector3.new(0.45, 0.08, 3.2), Vector3.new(-19.76, 5.52, -4.8))
	for i, z in ipairs({-5.7, -5.2}) do
		deco(store, "Chalk", Vector3.new(0.09, 0.09, 0.35), Vector3.new(-19.7, 5.6, z), if i == 1 then Color3.fromRGB(235, 232, 222) else Color3.fromRGB(235, 200, 120))
	end
	deco(store, "Eraser", Vector3.new(0.22, 0.14, 0.6), Vector3.new(-19.72, 5.63, -4.0), Color3.fromRGB(92, 66, 46), {Material = Enum.Material.Fabric})
end

do
	-- Cartel de Ms. Alice: tabla pintada a mano, con marco, tornillos y la pintura gastada.
	-- La pieza "Photo" es la que voltea la anomalia; el marco y los tornillos se quedan en la pared.
	local CENTER = Vector3.new(-19.91, 6.75, 7.0)
	local photo = part(store, "Photo", Vector3.new(0.16, 2.3, 2.1), CENTER, Color3.fromRGB(150, 104, 62), {Material = Enum.Material.WoodPlanks, CanCollide = false})
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Right
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 100
	set(sg, "LightInfluence", 0.6)
	sg.Parent = photo
	-- Retrato de estudio impreso en papel viejo (con el nombre abajo); la anomalia le pone otra cara encima
	local portrait = Instance.new("ImageLabel")
	portrait.Name = "Portrait"
	portrait.BackgroundColor3 = Color3.fromRGB(196, 176, 140)
	portrait.BorderSizePixel = 0
	portrait.Size = UDim2.fromScale(1, 1)
	portrait.Image = ART.Alice
	portrait.Parent = sg
	local FRAME = Color3.fromRGB(78, 50, 32)
	for _, y in ipairs({-1.19, 1.19}) do
		deco(store, "PhotoFrame", Vector3.new(0.26, 0.2, 2.5), CENTER + Vector3.new(0.03, y, 0), FRAME, {Material = Enum.Material.Wood})
	end
	for _, z in ipairs({-1.15, 1.15}) do
		deco(store, "PhotoFrame", Vector3.new(0.26, 2.2, 0.2), CENTER + Vector3.new(0.03, 0, z), FRAME, {Material = Enum.Material.Wood})
	end
	-- Filete dorado por dentro y moldura redonda por fuera
	local GILT = Color3.fromRGB(168, 130, 62)
	for _, k in ipairs({-1, 1}) do
		deco(store, "PhotoGilt", Vector3.new(0.2, 0.06, 2.12), CENTER + Vector3.new(0.09, k * 1.07, 0), GILT, {Material = Enum.Material.Metal, CastShadow = false})
		deco(store, "PhotoGilt", Vector3.new(0.2, 2.2, 0.06), CENTER + Vector3.new(0.09, 0, k * 1.03), GILT, {Material = Enum.Material.Metal, CastShadow = false})
		deco(store, "PhotoMold", Vector3.new(2.62, 0.14, 0.14), CENTER, FRAME,
			{CFrame = CFrame.new(CENTER + Vector3.new(0.14, k * 1.26, 0)) * CFrame.Angles(0, math.rad(90), 0), Shape = Enum.PartType.Cylinder, Material = Enum.Material.Wood})
		deco(store, "PhotoMold", Vector3.new(2.62, 0.14, 0.14), CENTER, FRAME,
			{CFrame = CFrame.new(CENTER + Vector3.new(0.14, 0, k * 1.22)) * CFrame.Angles(0, 0, math.rad(90)), Shape = Enum.PartType.Cylinder, Material = Enum.Material.Wood})
	end
	for _, o in ipairs({{-1.19, -1.15}, {-1.19, 1.15}, {1.19, -1.15}, {1.19, 1.15}}) do
		local screw = deco(store, "PhotoScrew", Vector3.new(0.06, 0.13, 0.13), CENTER + Vector3.new(0.17, o[1], o[2]), Color3.fromRGB(170, 160, 136), {Material = Enum.Material.Metal})
		screw.Shape = Enum.PartType.Cylinder
	end
end

local FR_Z0, FR_Z1 = 6.3, 11.1
local FR_LEN = FR_Z1 - FR_Z0
local FR_ZC = (FR_Z0 + FR_Z1) / 2
local FR_DOORS = 3 -- la anomalia FridgeDoor cuenta con tres
-- Refri de bebidas contra la pared derecha, con tres puertas de vidrio (el frente mira hacia -X). "Fridge" es el volumen
-- de vidrio (las anomalias lo usan); alrededor va el gabinete, adentro repisas con botellas y latas.
do
local fridge = part(store, "Fridge", Vector3.new(2.6, 7.2, FR_LEN), Vector3.new(18.7, 3.7, FR_ZC), Color3.fromRGB(185, 210, 225),
	{Material = Enum.Material.Glass, Transparency = 0.72, CanCollide = true, CastShadow = false})
fridge.Reflectance = 0.12
local fridgeAsset = nil
for k = 0, 1 do -- dos modelos reales llenan el largo sin apretarse
	local zc = FR_Z0 + (k + 0.5) * FR_LEN / 2
	local m = assetProp(store, "FridgeModel" .. (k + 1), "Fridge", Vector3.new(FR_LEN / 2, 7.4, 2.5), facing(Vector3.new(18.7, 0, zc), Vector3.new(-1, 0, 0)), false)
	fridgeAsset = fridgeAsset or m
end
if fridgeAsset then
	fridge.Transparency = 0.92
else
	local cab = model(store, "FridgeCabinet")
	local BODY = Color3.fromRGB(32, 34, 38)
	local TRIMC = Color3.fromRGB(150, 155, 160)
	piece(cab, "Back", Vector3.new(0.15, 7.4, FR_LEN + 0.28), CFrame.new(19.92, 3.7, FR_ZC), BODY, {Material = Enum.Material.Metal})
	for _, z in ipairs({FR_Z0 - 0.07, FR_Z1 + 0.07}) do
		piece(cab, "Side", Vector3.new(2.6, 7.4, 0.14), CFrame.new(18.7, 3.7, z), BODY, {Material = Enum.Material.Metal})
	end
	local base = piece(cab, "Base", Vector3.new(2.6, 0.5, FR_LEN + 0.28), CFrame.new(18.7, 0.25, FR_ZC), Color3.fromRGB(24, 25, 28), {Material = Enum.Material.Metal})
	local grille = frontGui(base, 40, 0.8)
	grille.Face = Enum.NormalId.Left
	for i = 0, 11 do
		guiFrame(grille, "Slot" .. i, UDim2.fromScale(0.04 + i * 0.08, 0.2), UDim2.fromScale(0.05, 0.6), Color3.fromRGB(8, 8, 10))
	end
	-- Letrero luminoso de arriba
	local header = piece(cab, "FridgeFrame", Vector3.new(2.6, 0.8, FR_LEN + 0.28), CFrame.new(18.7, 7.1, FR_ZC), Color3.fromRGB(150, 20, 24), {Material = Enum.Material.Metal})
	local hl, hg = surfaceText(header, Enum.NormalId.Left, "ICE COLD DRINKS", Color3.fromRGB(150, 20, 24), Color3.fromRGB(255, 245, 225), SIGN_FONT)
	set(hg, "LightInfluence", 0.15)
	set(hg, "Brightness", 1.4)
	hl.BackgroundTransparency = 1
	-- Marco de las puertas de vidrio y sus jaladeras
	for k = 0, FR_DOORS do
		piece(cab, "DoorFrame", Vector3.new(0.12, 6.2, 0.16), CFrame.new(17.47, 3.6, FR_Z0 + k * FR_LEN / FR_DOORS), TRIMC, {Material = Enum.Material.Metal})
	end
	for _, y in ipairs({0.55, 6.65}) do
		piece(cab, "DoorFrame", Vector3.new(0.12, 0.16, FR_LEN), CFrame.new(17.47, y, FR_ZC), TRIMC, {Material = Enum.Material.Metal})
	end
	for k = 0, FR_DOORS - 1 do
		local zc = FR_Z0 + (k + 0.5) * FR_LEN / FR_DOORS
		for _, dz in ipairs({-0.18, 0.18}) do
			piece(cab, "Handle", Vector3.new(0.1, 1.8, 0.07), CFrame.new(17.36, 3.7, zc + dz), Color3.fromRGB(200, 204, 208), {Material = Enum.Material.Metal})
		end
	end
	-- Repisas de alambre con bebidas de colores (los nombres Bottle/Can los usa la anomalia de las bebidas)
	local stockModel = model(store, "FridgeStock")
	local function bottle(pos, h, d, body, label, capColor)
		standing(stockModel, "Bottle", h * 0.86, d, CFrame.new(pos + Vector3.new(0, h * 0.43, 0)), body, {Material = Enum.Material.Glass, Transparency = 0.2})
		standing(stockModel, "Label", h * 0.3, d + 0.02, CFrame.new(pos + Vector3.new(0, h * 0.34, 0)), label)
		standing(stockModel, "Cap", h * 0.07, d * 0.46, CFrame.new(pos + Vector3.new(0, h * 0.96, 0)), capColor)
	end
	local function can(pos, color)
		standing(stockModel, "Can", 0.46, 0.27, CFrame.new(pos + Vector3.new(0, 0.23, 0)), color, {Material = Enum.Material.Metal})
	end
	local COLA, LIME, ORANGE, GRAPE = Color3.fromRGB(70, 22, 14), Color3.fromRGB(110, 190, 70), Color3.fromRGB(235, 120, 25), Color3.fromRGB(110, 45, 130)
	local RED, WHITE, BLUE, SILVER = Color3.fromRGB(190, 25, 30), Color3.fromRGB(235, 235, 230), Color3.fromRGB(30, 80, 170), Color3.fromRGB(190, 195, 200)
	local SHELF_Y = {0.62, 2.05, 3.5, 4.95}
	for _, y in ipairs(SHELF_Y) do
		piece(cab, "Rack", Vector3.new(2.1, 0.05, FR_LEN - 0.1), CFrame.new(18.75, y, FR_ZC), Color3.fromRGB(170, 175, 180), {Material = Enum.Material.Metal})
		piece(cab, "PriceStrip", Vector3.new(0.04, 0.12, FR_LEN - 0.1), CFrame.new(17.71, y - 0.02, FR_ZC), Color3.fromRGB(235, 200, 50))
	end
	local drinks = shop12.drinks()
	if drinks then
		-- Filas derechas: tres por puerta (sin quedar detras de los marcos) y dos de fondo
		for _, x in ipairs({18.05, 18.6}) do
			for k = 0, FR_DOORS - 1 do
				for _, dz in ipairs({-0.47, 0, 0.47}) do
					local z = FR_Z0 + (k + 0.5) * FR_LEN / FR_DOORS + dz
					local function put(name, y)
						shop12.drink(stockModel, drinks, name, Vector3.new(x, y + 0.025, z))
					end
					put("Bottle", SHELF_Y[1])
					put("Juice", SHELF_Y[2])
					put("Can", SHELF_Y[3])
					put("Can", SHELF_Y[3] + shop12.Height.Can)
					put("Water", SHELF_Y[4])
				end
			end
		end
	end
	local n = if drinks then -1 else math.floor((FR_LEN - 0.8) / 0.6) -- -1: ya estan puestas
	for row = 0, 1 do
		local x = 18.15 + row * 0.6
		for i = 0, n do
			local z = FR_Z0 + 0.45 + i * 0.6
			-- Abajo: botellas grandes de refresco
			bottle(Vector3.new(x, SHELF_Y[1] + 0.03, z), 1.25, 0.44, if i % 2 == 0 then COLA else LIME, if i % 2 == 0 then RED else Color3.fromRGB(30, 120, 50), RED)
			-- Botellas chicas de sabores
			local flavor = ({COLA, ORANGE, LIME, GRAPE, COLA, ORANGE})[i % 6 + 1]
			bottle(Vector3.new(x, SHELF_Y[2] + 0.03, z), 0.95, 0.3, flavor, if flavor == COLA then RED else WHITE, Color3.fromRGB(30, 30, 30))
			-- Latas apiladas
			local color = ({RED, BLUE, SILVER, RED, BLUE, Color3.fromRGB(30, 30, 32)})[i % 6 + 1]
			can(Vector3.new(x, SHELF_Y[3] + 0.03, z), color)
			can(Vector3.new(x, SHELF_Y[3] + 0.51, z), color)
			-- Arriba: agua y bebidas energeticas
			if i % 3 == 2 then
				can(Vector3.new(x, SHELF_Y[4] + 0.03, z), Color3.fromRGB(40, 200, 90))
			else
				bottle(Vector3.new(x, SHELF_Y[4] + 0.03, z), 1.0, 0.3, Color3.fromRGB(200, 225, 240), BLUE, BLUE)
			end
		end
	end
end
end
do
	local snap = snapshot({store})
	-- Vela de la repisa junto a la foto (apagada: las velas prendidas son una anomalia).
	-- "Candle" es una pieza invisible del tamaño de la vela para que se pueda clicar y medir.
	part(store, "CandleShelf", Vector3.new(0.8, 0.15, 1.2), Vector3.new(-11.6, 4.6, 3.4), WOOD, {Material = Enum.Material.Wood, CanCollide = false})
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
	moveNew(snap, Vector3.new(-8, 0, 3.6))
end

do
	local snap = snapshot({store})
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
	moveNew(snap, Vector3.new(-1, 0.6, 10.5))
end

if shop12.place(store, "Phone", "Phone", facing(Vector3.new(19.98, 5, 1.5), Vector3.new(-1, 0, 0)), false) then
	local note = textPanel(store, "PhoneNote", Vector3.new(0.42, 0.42, 0.01), facing(Vector3.new(19.96, 5.75, 2.75), Vector3.new(-1, 0, 0)),
		Color3.fromRGB(245, 225, 120), INK, "ALICE\n555-0142", TYPE_FONT, {LightInfluence = 0.7})
	note.CFrame = note.CFrame * CFrame.Angles(0, 0, math.rad(6))
else
	local snap = snapshot({store})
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
	moveNew(snap, Vector3.new(8, 0, -0.95))
end

-- Pared del frente por dentro: gancho
part(store, "Hook", Vector3.new(0.15, 0.4, 0.15), Vector3.new(5.5, 7.6, -7.4), METAL, {Material = Enum.Material.Metal, CanCollide = false})

-- Planta de verdad en la esquina: maceta de barro, tierra, tres tallos y hojas largas que se doblan.
-- "Pot" y "Leaves" son los nombres que buscan las anomalias.
do
local PLANT_C = Vector3.new(-18, 0, -5.6)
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
-- La silla se queda en la oficina, en la esquina del frente junto a la pared de oeste (atras del mostrador estorbaba)
do
	local chairModel = store:FindFirstChild("Chair")
	if chairModel then
		moveTree(chairModel, Vector3.new(4.1, 0, -1.7))
	end
end

do
	local snap = snapshot({store})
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
	moveNew(snap, Vector3.new(-2.8, 0, 0))
end

do
	local snap = snapshot({store})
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
	moveNew(snap, Vector3.new(-7.9, 0, 0))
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

do
	local snap = snapshot({clutter})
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
	moveNew(snap, Vector3.new(-15.95, 0, 0))
end

-- (Sin cajas de carton en el piso: la oficina y la tienda quedan libres para caminar)

-- Barra del cafe contra la pared del frente: microondas, servilletero, vasos y cafetera
do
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
deco(station, "TopNose", Vector3.new(3.5, 0.12, 0.12), Vector3.new(7.9, 2.95, -6.1), Color3.fromRGB(96, 74, 54), {Shape = Enum.PartType.Cylinder, Material = Enum.Material.Wood})
deco(station, "Kick", Vector3.new(3.4, 0.25, 0.05), Vector3.new(7.9, 0.125, -6.13), Color3.fromRGB(42, 30, 22), {Material = Enum.Material.Wood})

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
moveTree(station, Vector3.new(-22.1, 0, 0))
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
do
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
shelfUnit(rack, Vector3.new(1.6, 2.5, 1.7), Vector3.new(-11.2, 1.25, 1.6))
moveTree(rack, Vector3.new(-8, 0, 3.6))
end

-- Cables sueltos: uno colgando del techo junto al tubo que falla y otro que sube del telefono
do
local wires = folder(clutter, "Wires")
rod(wires, "HangingWire", Vector3.new(-15.4, 11.98, 13.6), Vector3.new(-15.0, 10.8, 13.9), 0.05, Color3.fromRGB(20, 20, 20))
rod(wires, "HangingWire", Vector3.new(-15.0, 10.8, 13.9), Vector3.new(-15.05, 10.25, 13.95), 0.05, Color3.fromRGB(20, 20, 20))
piece(wires, "FrayedEnd", Vector3.new(0.1, 0.1, 0.1), CFrame.new(-15.05, 10.2, 13.95), Color3.fromRGB(170, 110, 60), {Material = Enum.Material.Metal})
rod(wires, "PhoneWire", Vector3.new(19.97, 5.6, 1.62), Vector3.new(19.97, 11.98, 1.62), 0.05, Color3.fromRGB(230, 225, 210))
rod(wires, "CeilingWire", Vector3.new(19.9, 11.95, 1.62), Vector3.new(12, 11.95, 1.4), 0.05, Color3.fromRGB(230, 225, 210))

---------------------------------------------------------------------
-- Luces: la lampara principal (Lamp) y las demas en Store.Lights para que el codigo de sustos las apague juntas.
-- Pocas con sombras (la lampara, el foco del mostrador, la luz de afuera y el tubo que falla): el juego corre en celulares.
---------------------------------------------------------------------
local lamp = part(store, "Lamp", Vector3.new(6, 0.3, 0.6), Vector3.new(0, 11.7, 3.5), Color3.fromRGB(255, 244, 222), {Material = Enum.Material.Neon, CanCollide = false, CastShadow = false})
deco(store, "LampHousing", Vector3.new(6.4, 0.2, 0.9), Vector3.new(0, 11.9, 3.5), Color3.fromRGB(60, 62, 64), {Material = Enum.Material.Metal})
for _, dx in ipairs({-2.8, 2.8}) do
	deco(store, "LampHanger", Vector3.new(0.06, 0.3, 0.06), Vector3.new(dx, 11.85, 3.5), Color3.fromRGB(25, 25, 25))
end
pointLight(lamp, 24, 0.7, Color3.fromRGB(255, 226, 180), true) -- sombra 1 de 4 adentro
end

local lights = folder(store, "Lights")
local fixture -- se usa tambien despues de agrandar la tienda
do

-- Luminaria fluorescente con carcasa de metal; la luz va en el tubo (que es la pieza que se apaga). Sin sombra.
local TUBE = Color3.fromRGB(221, 235, 221)
function fixture(name, pos, len)
	deco(lights, name .. "Housing", Vector3.new(len + 0.3, 0.2, 0.8), pos + Vector3.new(0, 0.2, 0), Color3.fromRGB(70, 72, 74), {Material = Enum.Material.Metal})
	local tube = deco(lights, name, Vector3.new(len, 0.12, 0.45), pos, TUBE, {Material = Enum.Material.Neon, CastShadow = false})
	local sl = Instance.new("SurfaceLight")
	sl.Face = Enum.NormalId.Bottom
	sl.Angle = 150
	sl.Range = 14
	sl.Brightness = 1.2
	sl.Color = TUBE
	sl.Shadows = false
	sl.Parent = tube
	return tube
end
fixture("AisleLightA", Vector3.new(-4.0, 11.65, 9), 5)
fixture("AisleLightB", Vector3.new(4.4, 11.65, 9), 5)
fixture("LaneLightL", Vector3.new(-15, 11.65, 3), 4)
fixture("LaneLightR", Vector3.new(15, 11.65, 8.5), 4)
local shelfBulb = deco(lights, "ShelfBulb", Vector3.new(0.5, 0.5, 0.5), Vector3.new(9, 11.2, 14), Color3.fromRGB(255, 205, 140), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
pointLight(shelfBulb, 14, 0.45, Color3.fromRGB(255, 195, 130), false)

local counterSpot = deco(lights, "CounterSpot", Vector3.new(0.8, 0.25, 0.8), Vector3.new(0, 11.75, -4.8), Color3.fromRGB(50, 50, 52), {Material = Enum.Material.Metal, CastShadow = false})
local spot = Instance.new("SpotLight")
spot.Face = Enum.NormalId.Bottom
spot.Angle = 90
spot.Range = 12
spot.Brightness = 2
spot.Color = Color3.fromRGB(255, 201, 138) -- #FFC98A
spot.Shadows = true -- sombra 2 de 4 adentro
spot.Parent = counterSpot
-- Luz afuera sobre la ventanilla: sin ella no se distingue la ropa de los clientes
local windowLight = deco(lights, "WindowLight", Vector3.new(1.6, 0.3, 0.6), Vector3.new(0, 9.45, -9.7), Color3.fromRGB(255, 246, 232), {Material = Enum.Material.Neon, CastShadow = false})
local wl = Instance.new("SpotLight")
wl.Face = Enum.NormalId.Bottom
wl.Angle = 85
wl.Range = 14
wl.Brightness = 3
wl.Color = Color3.fromRGB(255, 217, 168) -- #FFD9A8
wl.Shadows = true
wl.Parent = windowLight
-- Relleno desde adentro hacia el vecino: la ropa y la cara se tienen que leer siempre (es la mecanica del juego)
local fill = deco(lights, "WindowFill", Vector3.new(0.4, 0.2, 0.2), Vector3.new(0, 8, -8.3), Color3.fromRGB(60, 52, 44), {CastShadow = false,
	CFrame = CFrame.lookAt(Vector3.new(0, 8, -8.3), Vector3.new(0, 3.2, -11.8))})
local fl = Instance.new("SpotLight")
fl.Face = Enum.NormalId.Front
fl.Angle = 100
fl.Range = 14
fl.Brightness = 1.8
fl.Color = Color3.fromRGB(255, 232, 204)
fl.Shadows = false
fl.Parent = fill
-- Tira de luz fria adentro del refri, detras de los marcos
local COLD = Color3.fromRGB(191, 227, 255) -- #BFE3FF
for k = 0, FR_DOORS do
	local strip = deco(lights, if k == 1 then "FridgeGlow" else "FridgeStrip", Vector3.new(0.06, 5.9, 0.06), Vector3.new(17.56, 3.6, FR_Z0 + k * FR_LEN / FR_DOORS), COLD, {Material = Enum.Material.Neon, CastShadow = false})
	if k == 1 then
		pointLight(strip, 8, 0.8, COLD)
	end
end
-- Tubo fluorescente viejo en la esquina del fondo (AtmosphereController lo hace fallar)
deco(lights, "FlickerTubeHousing", Vector3.new(4.3, 0.18, 0.55), Vector3.new(-15, 11.9, 14.5), Color3.fromRGB(70, 72, 74), {Material = Enum.Material.Metal})
local flickerTube = deco(lights, "FlickerTube", Vector3.new(4, 0.14, 0.14), Vector3.new(-15, 11.75, 14.5), Color3.fromRGB(225, 236, 250), {Material = Enum.Material.Neon, CastShadow = false})
local ft = Instance.new("SpotLight")
ft.Face = Enum.NormalId.Bottom
ft.Angle = 115
ft.Range = 14
ft.Brightness = 1.2
ft.Color = Color3.fromRGB(221, 235, 221)
ft.Shadows = false
ft.Parent = flickerTube
-- Letrero de salida sobre la puerta de servicio (verde, sin sombras)
local exitSign = deco(lights, "ExitSign", Vector3.new(1.1, 0.45, 0.12), Vector3.new(14.5, 10.2, 20.42), Color3.fromRGB(30, 34, 32))
local exitLabel, exitGui = surfaceText(exitSign, Enum.NormalId.Front, "EXIT", Color3.fromRGB(30, 34, 32), Color3.fromRGB(90, 255, 140), SIGN_FONT)
exitLabel.BackgroundTransparency = 1
set(exitGui, "LightInfluence", 0)
pointLight(exitSign, 7, 0.35, Color3.fromRGB(70, 255, 130), false)
end

---------------------------------------------------------------------
-- Cuartos con puerta: la bodega (izquierda) y el cuarto frio (derecha). Puertas de 7 x 9 que giran 90 grados hacia
-- adentro del cuarto y quedan pegadas a su pared de enfrente (StoreService.SetupDoors las abre sin choque).
---------------------------------------------------------------------
local rooms = folder(store, "Rooms")

local function door(parent, pos, color, material, trimColor)
	local d = part(parent, "Door", Vector3.new(0.4, 9, 7), pos, color, {Material = material or Enum.Material.WoodPlanks})
	d:SetAttribute("Open", true)
	-- Tableros, jaladera y placa de patada dibujados en las dos caras (la perilla va del lado contrario a la bisagra)
	local dark = trimColor or Color3.new(color.R * 0.7, color.G * 0.7, color.B * 0.7)
	for _, f in ipairs({{Enum.NormalId.Right, 0.1}, {Enum.NormalId.Left, 0.9}}) do
		local g = frontGui(d, 30, 0.8)
		g.Face = f[1]
		for c = 0, 1 do
			for r = 0, 1 do
				local panel = guiFrame(g, "Panel", UDim2.fromScale(0.1 + c * 0.41, if r == 0 then 0.05 else 0.5), UDim2.fromScale(0.38, if r == 0 then 0.4 else 0.45), dark, 0.55)
				local stroke = Instance.new("UIStroke")
				stroke.Color = Color3.new(dark.R * 0.5, dark.G * 0.5, dark.B * 0.5)
				stroke.Thickness = 2
				stroke.Parent = panel
			end
		end
		guiFrame(g, "Kick", UDim2.fromScale(0, 0.93), UDim2.fromScale(1, 0.07), Color3.fromRGB(110, 112, 112))
		local knob = guiFrame(g, "Knob", UDim2.fromScale(f[2], 0.5), UDim2.fromOffset(16, 16), Color3.fromRGB(190, 175, 120), 0, 0.5)
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
	end
	return d
end

-- Marco de madera de un hueco de puerta en un muro que corre a lo largo de z (cara en x = faceX, mirando dir)
local function doorFrameZ(parent, faceX, dir, z0, z1, h)
	local lo, hi = if dir > 0 then faceX else faceX - 0.14, if dir > 0 then faceX + 0.14 else faceX
	dslab(parent, "Jamb", lo, hi, 0, h + 0.2, z0 - 0.18, z0, TRIM, {Material = Enum.Material.Wood})
	dslab(parent, "Jamb", lo, hi, 0, h + 0.2, z1, z1 + 0.18, TRIM, {Material = Enum.Material.Wood})
	dslab(parent, "Header", lo, hi, h, h + 0.2, z0 - 0.18, z1 + 0.18, TRIM, {Material = Enum.Material.Wood})
end

local BRICK = Color3.fromRGB(130, 120, 105)

do
local bodega = folder(rooms, "Bodega")
slab(bodega, "Floor", -34.5, -21, -1, 0, 7, 21.5, Color3.fromRGB(100, 95, 88), {Material = CONCRETE})
slab(bodega, "Roof", -34.5, -21, H, H + ROOF_T, 7, 21.5, Color3.fromRGB(55, 52, 48), {Material = CONCRETE})
slab(bodega, "WallFar", -34.5, -33.5, 0, H, 7, 21.5, BRICK, {Material = Enum.Material.Brick})
slab(bodega, "WallFront", -34.5, -21, 0, H, 7, 8, BRICK, {Material = Enum.Material.Brick})
slab(bodega, "WallBack", -34.5, -21, 0, H, 20.5, 21.5, BRICK, {Material = Enum.Material.Brick})
-- Anaquel de la bodega contra la pared del fondo: aqui estan la sopa y el cafe
local bodegaRack = model(bodega, "StockShelf")
for _, y in ipairs({1.0, 2.6, 4.2}) do
	part(bodegaRack, "Plank", Vector3.new(8.4, 0.2, 1.2), Vector3.new(-27.5, y, 19.9), Color3.fromRGB(120, 95, 60), {Material = Enum.Material.WoodPlanks})
end
for _, x in ipairs({-31.7, -27.5, -23.3}) do
	part(bodegaRack, "Upright", Vector3.new(0.15, 5.4, 1.2), Vector3.new(x, 2.7, 19.9), Color3.fromRGB(90, 70, 45), {Material = Enum.Material.Wood})
end
-- (en la repisa de abajo va el papel higienico, que se arma despues con las medidas nuevas)
for i, x in ipairs({-30.2, -26.5, -23.8}) do
	cardBox(bodega, "UpperBox" .. i, i, Vector3.new(1.5, 0.8, 1.0), Vector3.new(x, 4.7, 19.9), Vector3.new(0, 0, -1))
end
-- Estante metalico en la pared del fondo izquierda con cajas
local farRack = model(bodega, "FarShelf")
for _, y in ipairs({1.2, 3.0, 4.8}) do
	part(farRack, "Plank", Vector3.new(1.4, 0.15, 7), Vector3.new(-32.7, y, 13), METAL, {Material = Enum.Material.Metal})
end
for _, z in ipairs({9.5, 13, 16.5}) do
	part(farRack, "Upright", Vector3.new(0.15, 5.6, 0.15), Vector3.new(-32.0, 2.8, z), Color3.fromRGB(70, 74, 80), {Material = Enum.Material.Metal})
end
for i = 0, 8 do
	local y = ({1.2, 3.0, 4.8})[i % 3 + 1]
	local bh = 0.9 + (i % 2) * 0.3
	cardBox(bodega, "RackBox" .. i, i, Vector3.new(1.3, bh, 1.1), Vector3.new(-32.7, y + 0.08 + bh / 2, 10 + math.floor(i / 3) * 2.4 + (i % 3) * 0.4), Vector3.new(1, 0, 0))
end
-- Nada suelto en el piso de la bodega (cajas, costales, barril, tarimas): solo los dos estantes de las paredes.
-- Los estantes no chocan salvo una caja lisa, para que nadie los trepe.
shelfUnit(bodegaRack, Vector3.new(8.6, 5.4, 1.2), Vector3.new(-27.5, 2.7, 19.9))
shelfUnit(farRack, Vector3.new(1.6, 5.6, 7.3), Vector3.new(-32.7, 2.8, 13))
textPanel(bodega, "RackSign", Vector3.new(5, 0.9, 0.08), facing(Vector3.new(-27.5, 6.6, 20.44), Vector3.new(0, 0, -1)), Color3.fromRGB(30, 34, 38), Color3.fromRGB(240, 230, 200), "SOUP & COFFEE", SIGN_FONT)
local bodegaLamp = part(bodega, "Bulb", Vector3.new(0.6, 0.6, 0.6), Vector3.new(-27.5, 11.3, 14), Color3.fromRGB(255, 215, 150), {Material = Enum.Material.Neon, CanCollide = false, Shape = Enum.PartType.Ball, CastShadow = false})
deco(bodega, "BulbCord", Vector3.new(0.05, 1.4, 0.05), Vector3.new(-27.5, 11.9, 14), Color3.fromRGB(20, 20, 20))
pointLight(bodegaLamp, 18, 0.75, Color3.fromRGB(255, 200, 140), true) -- sombra 3 de 4 adentro
local bodegaDoor = door(bodega, Vector3.new(-20.5, 4.5, 11.75), Color3.fromRGB(90, 62, 42))
zone(bodega, "Zone", Vector3.new(12.5, 12, 12.5), Vector3.new(-27.25, 6, 14.25))
part(bodega, "DoorPoint", Vector3.new(1, 1, 1), Vector3.new(-20.5, 0.5, 11.75), Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false})
doorFrameZ(store, -20, 1, 8.25, 15.25, 9)
end

do
local cooler = folder(rooms, "Cooler")
slab(cooler, "Floor", 21, 34.5, -1, 0, 10, 21.5, Color3.fromRGB(110, 125, 135), {Material = Enum.Material.DiamondPlate})
slab(cooler, "Roof", 21, 34.5, H, H + ROOF_T, 10, 21.5, Color3.fromRGB(55, 58, 62), {Material = CONCRETE})
slab(cooler, "WallFar", 33.5, 34.5, 0, H, 10, 21.5, ICE, {Material = Enum.Material.Metal})
slab(cooler, "WallFront", 21, 34.5, 0, H, 10, 11, ICE, {Material = Enum.Material.Metal})
slab(cooler, "WallBack", 21, 34.5, 0, H, 20.5, 21.5, ICE, {Material = Enum.Material.Metal})
-- Anaquel del cuarto frio: aqui estan la leche y los huevos
local coolerRack = model(cooler, "ColdShelf")
for _, y in ipairs({1.0, 2.6, 4.2}) do
	part(coolerRack, "Plank", Vector3.new(1.6, 0.2, 7.6), Vector3.new(32.7, y, 15.9), Color3.fromRGB(140, 150, 160), {Material = Enum.Material.DiamondPlate})
end
for _, z in ipairs({12.1, 15.9, 19.7}) do
	part(coolerRack, "Upright", Vector3.new(1.6, 5.4, 0.15), Vector3.new(32.7, 2.7, z), Color3.fromRGB(110, 118, 126), {Material = Enum.Material.Metal})
end
for i = 0, 2 do
	deco(cooler, "Crate" .. i, Vector3.new(1.3, 0.8, 1.3), Vector3.new(32.7, 1.5, 13 + i * 2.8), Color3.fromRGB(50, 95, 160), {Material = Enum.Material.Plastic})
end
for i = 0, 3 do
	deco(cooler, "UpperCrate" .. i, Vector3.new(1.3, 0.8, 1.3), Vector3.new(32.7, 4.7, 13 + i * 1.9), Color3.fromRGB(180, 70, 50), {Material = Enum.Material.Plastic})
end
-- Segundo anaquel contra la pared del fondo del cuarto, con cajas de refrescos
local backCold = model(cooler, "BackColdShelf")
for _, y in ipairs({1.0, 2.6}) do
	part(backCold, "Plank", Vector3.new(8, 0.2, 1.4), Vector3.new(27, y, 19.8), Color3.fromRGB(140, 150, 160), {Material = Enum.Material.DiamondPlate})
end
for _, x in ipairs({23, 27, 31}) do
	part(backCold, "Upright", Vector3.new(0.15, 3.4, 1.4), Vector3.new(x, 1.7, 19.8), Color3.fromRGB(110, 118, 126), {Material = Enum.Material.Metal})
end
-- Cajas de refrescos solo en la repisa de abajo (en la de arriba van el jugo y la pizza)
for i = 0, 5 do
	deco(cooler, "SodaCrate" .. i, Vector3.new(1.2, 0.8, 1.1), Vector3.new(23.8 + i * 1.3, 1.5, 19.8), Color3.fromRGB(176, 70, 60), {Material = Enum.Material.Plastic})
end
-- Los anaqueles no chocan salvo una caja lisa, para que nadie los trepe
shelfUnit(coolerRack, Vector3.new(1.7, 5.4, 7.8), Vector3.new(32.7, 2.7, 15.9))
shelfUnit(backCold, Vector3.new(8.2, 3.5, 1.5), Vector3.new(27, 1.75, 19.8))
textPanel(cooler, "RackSign", Vector3.new(5, 0.9, 0.08), facing(Vector3.new(33.44, 6.4, 15.9), Vector3.new(-1, 0, 0)), Color3.fromRGB(20, 60, 100), Color3.fromRGB(240, 245, 250), "MILK & EGGS", SIGN_FONT)
local coolerLamp = part(cooler, "Bulb", Vector3.new(3, 0.2, 0.5), Vector3.new(27, 11.8, 15.75), Color3.fromRGB(200, 230, 255), {Material = Enum.Material.Neon, CanCollide = false, CastShadow = false})
pointLight(coolerLamp, 14, 0.8, Color3.fromRGB(191, 227, 255))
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
local coolerDoor = door(cooler, Vector3.new(20.5, 4.5, 14.75), Color3.fromRGB(170, 176, 182), Enum.Material.Metal, Color3.fromRGB(120, 128, 136))
zone(cooler, "Zone", Vector3.new(12.5, 12, 9.5), Vector3.new(27.75, 6, 15.75))
part(cooler, "DoorPoint", Vector3.new(1, 1, 1), Vector3.new(20.5, 0.5, 14.75), Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false})
doorFrameZ(store, 20, -1, 11.25, 18.25, 9)
end

local zones = folder(store, "Zones")
zone(zones, "Shop", Vector3.new(40, 12, 28), Vector3.new(0, 6, 6.5))

-- Letreros sobre las puertas: que hay adentro y que sirven para esconderse
local doorSigns = folder(store, "DoorSigns")
textPanel(doorSigns, "StoreroomSign", Vector3.new(4.2, 1.5, 0.08), facing(Vector3.new(-19.93, 10.55, 11.75), Vector3.new(1, 0, 0)),
	Color3.fromRGB(30, 34, 38), Color3.fromRGB(240, 230, 200), "STOREROOM\nSoup, Coffee", SIGN_FONT, {LightInfluence = 0.25, Brightness = 1.5})
textPanel(doorSigns, "CoolerSign", Vector3.new(4.2, 1.5, 0.08), facing(Vector3.new(19.93, 10.55, 14.75), Vector3.new(-1, 0, 0)),
	Color3.fromRGB(20, 60, 100), Color3.fromRGB(240, 245, 250), "COOLER\nMilk, Eggs", SIGN_FONT, {LightInfluence = 0.25, Brightness = 1.5})
textPanel(doorSigns, "StoreroomHide", Vector3.new(1.8, 1.2, 0.02), facing(Vector3.new(-19.95, 6.0, if shop12.find("IceFreezer") then 16.1 else 17.6), Vector3.new(1, 0, 0)), -- la nevera de hielo es alta
	WALL, Color3.fromRGB(185, 40, 30), "HIDE HERE\nSHUT THE DOOR", TYPE_FONT, {Transparent = true, LightInfluence = 0.5})
textPanel(doorSigns, "CoolerHide", Vector3.new(1.8, 1.2, 0.02), facing(Vector3.new(19.95, if shop12.find("ATM") then 7.3 else 6.0, 19.4), Vector3.new(-1, 0, 0)), -- sobre el cajero
	WALL, Color3.fromRGB(185, 40, 30), "HIDE HERE\nSHUT THE DOOR", TYPE_FONT, {Transparent = true, LightInfluence = 0.5})

---------------------------------------------------------------------
-- Ayudantes para muebles: modelo real de Assets.Props si existe; si no, un armado con piezas.
-- build(modelo, cf) recibe el CFrame del centro de la base (el frente del mueble es -Z de cf).
---------------------------------------------------------------------
local function solidAt(parent, name, size, cf)
	local p = part(parent, name, size, cf.Position, Color3.new(1, 1, 1), {Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false})
	p.CFrame = cf
	return p
end

local function furniture(parent, name, assetName, box, cf, solidFlag, build)
	local m = assetProp(parent, name, assetName, box, cf, solidFlag)
	if m then
		return m
	end
	m = model(parent, name)
	build(m, cf)
	if solidFlag then
		solidAt(m, "Collision", box, cf * CFrame.new(0, box.Y / 2, 0))
	end
	if not m.PrimaryPart then
		m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
	end
	return m
end

-- Pantalla con cuadros oscuros y estatica (monitor de camaras de seguridad)
local function cameraGrid(g)
	local cams = {"CAM 1", "CAM 2", "CAM 3", "CAM 4"}
	for i = 0, 3 do
		local qx, qy = (i % 2) * 0.5, math.floor(i / 2) * 0.5
		local q = guiFrame(g, "Cam" .. (i + 1), UDim2.fromScale(qx + 0.012, qy + 0.012), UDim2.fromScale(0.476, 0.476), Color3.fromRGB(14 + i * 3, 20 + i * 2, 22 + i * 3))
		for n = 0, 5 do
			local v = 0.16 + ((n * 7 + i * 5) % 9) / 40
			guiFrame(q, "Noise", UDim2.fromScale(((n * 37 + i * 11) % 80) / 100, ((n * 23 + i * 29) % 85) / 100), UDim2.fromScale(0.18, 0.012), Color3.new(v, v, v), 0.35)
		end
		guiLabel(q, "Tag", cams[i + 1], UDim2.fromScale(0.05, 0.04), UDim2.fromScale(0.4, 0.14), Color3.fromRGB(120, 200, 140), TAG_FONT, {TextXAlignment = Enum.TextXAlignment.Left})
		if i == 3 then
			guiLabel(q, "NoSignal", "NO SIGNAL", UDim2.fromScale(0.15, 0.42), UDim2.fromScale(0.7, 0.16), Color3.fromRGB(190, 190, 190), TAG_FONT, {TextTransparency = 0.3})
		end
	end
end

---------------------------------------------------------------------
-- Oficina de Ms. Alice (esquina del frente a la derecha, x 9 a 20 y z -7.5 a OZ). El hueco de 7 x 9 queda siempre abierto.
-- Esta dentro de la zona "Shop": los monstruos y los jugadores pueden entrar. Muebles pegados a las paredes: de la puerta
-- al escritorio queda un paso de mas de 6 studs.
---------------------------------------------------------------------
do
local office = folder(store, "Office")
dslab(office, "OfficeFloor", 9, 20, 0, 0.03, -7.5, OZ, Color3.fromRGB(92, 66, 46), {Material = WOODP})
wainscot("z", 9, 1, {{-7.5, OZ}})
wainscot("x", OZ, -1, {{16.25, 20}})
do
	-- Marco de la puerta por el lado de la tienda
	local z0, z1 = OZ + 1, OZ + 1.14
	dslab(office, "OfficeJamb", 9.07, 9.25, 0, 9.2, z0, z1, TRIM, {Material = Enum.Material.Wood})
	dslab(office, "OfficeJamb", 16.25, 16.43, 0, 9.2, z0, z1, TRIM, {Material = Enum.Material.Wood})
	dslab(office, "OfficeHeader", 9.07, 16.43, 9, 9.2, z0, z1, TRIM, {Material = Enum.Material.Wood})
	-- (Sin hoja de puerta: el hueco de 7 studs queda siempre abierto y no hay nada que se atraviese)
	shopSign(office, "OfficeSign", facing(Vector3.new(12.75, 10.5, OZ + 1.06), INSIDE), 3.4, 1.1, "STAFF ONLY", Color3.fromRGB(46, 70, 66), true)
end

-- Escritorio contra la pared del frente (el monitor de camaras mira hacia la silla)
local deskCF = facing(Vector3.new(15.2, 0, -6.2), INSIDE)
furniture(office, "OfficeDesk", "OfficeDesk", Vector3.new(6.2, 2.8, 2.6), deskCF, true, function(m, cf)
	local WOODD = Color3.fromRGB(88, 60, 40)
	piece(m, "Top", Vector3.new(6.2, 0.2, 2.6), cf * CFrame.new(0, 2.7, 0), WOODD, {Material = Enum.Material.Wood})
	local nose = piece(m, "TopNose", Vector3.new(6.2, 0.22, 0.22), cf * CFrame.new(0, 2.69, -1.3), Color3.fromRGB(108, 76, 50), {Material = Enum.Material.Wood})
	nose.Shape = Enum.PartType.Cylinder
	piece(m, "Back", Vector3.new(6.0, 1.9, 0.1), cf * CFrame.new(0, 1.65, -1.1), Color3.fromRGB(70, 48, 32), {Material = Enum.Material.Wood})
	for _, sx in ipairs({-1, 1}) do
		local ped = piece(m, "Pedestal", Vector3.new(1.7, 2.6, 2.4), cf * CFrame.new(sx * 2.15, 1.3, 0), Color3.fromRGB(78, 54, 36), {Material = Enum.Material.Wood})
		local dg = frontGui(ped, 40, 0.8)
		dg.Face = Enum.NormalId.Back
		for k = 0, 2 do
			local d = guiFrame(dg, "Drawer", UDim2.fromScale(0.08, 0.06 + k * 0.31), UDim2.fromScale(0.84, 0.27), Color3.fromRGB(92, 64, 44))
			guiFrame(d, "Pull", UDim2.fromScale(0.4, 0.4), UDim2.fromScale(0.2, 0.18), Color3.fromRGB(175, 160, 120))
		end
	end
end)
-- Encima: monitor de camaras de seguridad (4 cuadros oscuros con estatica), computadora, teclado, papeles y taza
do
	local top = 2.8
	local mon = model(office, "SecurityMonitor")
	local mcf = facing(Vector3.new(13.2, top, -6.6), INSIDE)
	piece(mon, "Stand", Vector3.new(0.9, 0.12, 0.7), mcf * CFrame.new(0, 0.06, 0), Color3.fromRGB(46, 46, 48))
	piece(mon, "Neck", Vector3.new(0.3, 0.6, 0.3), mcf * CFrame.new(0, 0.4, 0), Color3.fromRGB(46, 46, 48))
	local body = propPiece(mon, "Body", Vector3.new(2.6, 2.0, 1.1), mcf * CFrame.new(0, 1.7, 0.05), Color3.fromRGB(150, 146, 134), {Material = Enum.Material.Plastic})
	mon.PrimaryPart = body
	local screen = propPiece(mon, "Screen", Vector3.new(2.2, 1.6, 0.04), mcf * CFrame.new(0, 1.72, 0.52), Color3.fromRGB(18, 22, 24))
	local sg = frontGui(screen, 100, 0)
	sg.Face = Enum.NormalId.Back
	set(sg, "Brightness", 1.3)
	cameraGrid(sg)
	-- Resplandor del monitor
	local mg = deco(lights, "MonitorGlow", Vector3.new(0.2, 0.2, 0.2), Vector3.new(13.2, 4.6, -5.5), Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
	pointLight(mg, 9, 0.4, Color3.fromRGB(130, 175, 220))

	furniture(office, "Computer", "Computer", Vector3.new(1.7, 1.5, 1.2), facing(Vector3.new(16.6, top, -6.5), INSIDE), false, function(m, cf)
		piece(m, "Stand", Vector3.new(0.7, 0.1, 0.5), cf * CFrame.new(0, 0.05, 0), Color3.fromRGB(40, 40, 42))
		local scr = propPiece(m, "Monitor", Vector3.new(1.6, 1.1, 0.14), cf * CFrame.new(0, 0.8, 0), Color3.fromRGB(30, 32, 34))
		m.PrimaryPart = scr
		local face = propPiece(m, "Display", Vector3.new(1.4, 0.9, 0.02), cf * CFrame.new(0, 0.8, -0.08), Color3.fromRGB(26, 52, 74))
		local dg = frontGui(face, 100, 0.2)
		guiLabel(dg, "Text", "C:\\> _", UDim2.fromScale(0.08, 0.1), UDim2.fromScale(0.5, 0.2), Color3.fromRGB(150, 240, 170), TYPE_FONT, {TextXAlignment = Enum.TextXAlignment.Left})
		piece(m, "Keyboard", Vector3.new(1.3, 0.07, 0.45), cf * CFrame.new(0, 0.04, -0.95), Color3.fromRGB(190, 186, 176))
	end)
	piece(office, "Papers", Vector3.new(1.0, 0.04, 1.3), CFrame.new(18.0, top + 0.02, -5.9) * CFrame.Angles(0, math.rad(12), 0), Color3.fromRGB(238, 234, 220))
	piece(office, "Papers", Vector3.new(0.9, 0.03, 1.2), CFrame.new(10.9 + 2.4, top + 0.05, -5.4) * CFrame.Angles(0, math.rad(-18), 0), Color3.fromRGB(228, 222, 204))
	standing(office, "Mug", 0.4, 0.3, CFrame.new(14.4, top + 0.22, -5.6), Color3.fromRGB(225, 222, 214))
	-- Lampara de escritorio (la bombilla va en Store.Lights para que se apague con todo)
	furniture(office, "DeskLamp", "DeskLamp", Vector3.new(0.9, 1.5, 0.9), facing(Vector3.new(17.6, top, -7.0), INSIDE), false, function(m, cf)
		standing(m, "Base", 0.1, 0.7, cf * CFrame.new(0, 0.05, 0), Color3.fromRGB(30, 60, 40), {Material = Enum.Material.Metal})
		rod(m, "Arm1", cf.Position + Vector3.new(0, 0.1, 0), cf.Position + Vector3.new(0.1, 1.0, 0.1), 0.07, Color3.fromRGB(150, 150, 150), {Material = Enum.Material.Metal})
		rod(m, "Arm2", cf.Position + Vector3.new(0.1, 1.0, 0.1), cf.Position + Vector3.new(-0.2, 1.3, -0.3), 0.07, Color3.fromRGB(150, 150, 150), {Material = Enum.Material.Metal})
		piece(m, "Shade", Vector3.new(0.7, 0.4, 0.6), CFrame.new(cf.Position + Vector3.new(-0.3, 1.2, -0.45)) * CFrame.Angles(math.rad(-25), 0, 0), Color3.fromRGB(30, 80, 50), {Material = Enum.Material.Metal})
		m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
	end)
	local bulb = deco(lights, "DeskLampBulb", Vector3.new(0.3, 0.3, 0.3), Vector3.new(17.3, top + 1.15, -7.4), Color3.fromRGB(255, 220, 160), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
	pointLight(bulb, 11, 0.85, Color3.fromRGB(255, 205, 140))
end

-- Silla de oficina con ruedas, girada hacia el escritorio
furniture(office, "OfficeChair", "OfficeChair", Vector3.new(1.8, 3.6, 1.8), CFrame.new(14.9, 0, -3.9) * CFrame.Angles(0, math.rad(20), 0), false, function(m, cf)
	local C = Color3.fromRGB(34, 36, 40)
	piece(m, "Seat", Vector3.new(1.6, 0.3, 1.5), cf * CFrame.new(0, 1.85, 0), C, {Material = Enum.Material.Fabric})
	piece(m, "Back", Vector3.new(1.5, 1.9, 0.25), cf * CFrame.new(0, 3.0, 0.7) * CFrame.Angles(math.rad(8), 0, 0), C, {Material = Enum.Material.Fabric})
	for _, sx in ipairs({-1, 1}) do
		piece(m, "Arm", Vector3.new(0.14, 0.12, 1.0), cf * CFrame.new(sx * 0.8, 2.5, 0), C)
		piece(m, "ArmPost", Vector3.new(0.12, 0.6, 0.12), cf * CFrame.new(sx * 0.8, 2.2, 0.1), C)
	end
	standing(m, "Column", 1.3, 0.22, cf * CFrame.new(0, 1.15, 0), Color3.fromRGB(110, 112, 116), {Material = Enum.Material.Metal})
	piece(m, "BaseA", Vector3.new(1.9, 0.12, 0.2), cf * CFrame.new(0, 0.45, 0), C)
	piece(m, "BaseB", Vector3.new(0.2, 0.12, 1.9), cf * CFrame.new(0, 0.45, 0), C)
	for _, o in ipairs({{0.9, 0}, {-0.9, 0}, {0, 0.9}, {0, -0.9}}) do
		local w = piece(m, "Wheel", Vector3.new(0.3, 0.3, 0.3), cf * CFrame.new(o[1], 0.2, o[2]), Color3.fromRGB(20, 20, 20))
		w.Shape = Enum.PartType.Ball
	end
	m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
end)
solid(office, "ChairBox", Vector3.new(1.7, 2, 1.7), Vector3.new(14.9, 1, -3.9))

-- Corcho con notas, fotos e hilos rojos (sobre el escritorio)
furniture(office, "Corkboard", "Corkboard", Vector3.new(4.6, 2.8, 0.2), facing(Vector3.new(15.2, 4.4, -7.4), INSIDE), false, function(m, cf)
	local frame = piece(m, "Frame", Vector3.new(4.6, 2.8, 0.1), cf * CFrame.new(0, 1.4, 0), Color3.fromRGB(86, 58, 38), {Material = Enum.Material.Wood})
	for _, f in ipairs({{4.72, 0.18, 0, 2.77}, {4.72, 0.18, 0, 0.03}, {0.18, 2.8, -2.27, 1.4}, {0.18, 2.8, 2.27, 1.4}}) do
		piece(m, "Molding", Vector3.new(f[1], f[2], 0.14), cf * CFrame.new(f[3], f[4], -0.08), Color3.fromRGB(112, 76, 50), {Material = Enum.Material.Wood})
	end
	local cork = propPiece(m, "Cork", Vector3.new(4.3, 2.5, 0.06), cf * CFrame.new(0, 1.4, -0.06), Color3.fromRGB(172, 128, 82), {Material = mat("Sand", Enum.Material.Fabric)})
	m.PrimaryPart = frame
	local g = frontGui(cork, 80, 0.6)
	local NOTE = {Color3.fromRGB(245, 225, 120), Color3.fromRGB(235, 235, 225), Color3.fromRGB(240, 170, 150), Color3.fromRGB(170, 215, 235)}
	local TXT = {"Call back\nthe plumber", "Rent due\n1st", "He's not\nthe mailman", "DON'T\nOPEN AFTER 12", "Order\nmilk!", "Ask Tony\nabout tab"}
	for i = 0, 5 do
		local n = guiFrame(g, "Note", UDim2.fromScale(0.04 + (i % 3) * 0.2 + (i * 7 % 3) * 0.01, 0.08 + math.floor(i / 3) * 0.4), UDim2.fromScale(0.17, 0.32), NOTE[i % 4 + 1], 0, nil, (i * 13) % 11 - 5)
		guiLabel(n, "T", TXT[i + 1], UDim2.fromScale(0.08, 0.1), UDim2.fromScale(0.84, 0.8), Color3.fromRGB(40, 32, 26), TYPE_FONT)
		guiFrame(n, "Pin", UDim2.fromScale(0.44, 0.02), UDim2.fromOffset(6, 6), Color3.fromRGB(190, 30, 30), 0, 0.5)
	end
	for i = 0, 2 do
		local ph = guiFrame(g, "Photo", UDim2.fromScale(0.66 + i * 0.1 - (i % 2) * 0.02, 0.1 + i * 0.26), UDim2.fromScale(0.13, 0.24), Color3.fromRGB(78, 76, 72), 0, nil, i * 7 - 6)
		guiFrame(ph, "Head", UDim2.fromScale(0.3, 0.2), UDim2.fromScale(0.4, 0.34), Color3.fromRGB(22, 22, 24), 0, 1)
		guiFrame(ph, "Body", UDim2.fromScale(0.15, 0.58), UDim2.fromScale(0.7, 0.45), Color3.fromRGB(22, 22, 24), 0, 0.4)
	end
	guiFrame(g, "String1", UDim2.fromScale(0.24, 0.3), UDim2.fromScale(0.5, 0.008), Color3.fromRGB(170, 30, 30), 0, nil, 12)
	guiFrame(g, "String2", UDim2.fromScale(0.4, 0.62), UDim2.fromScale(0.4, 0.008), Color3.fromRGB(170, 30, 30), 0, nil, -9)
end)

-- Calendario en la pared derecha (mira hacia -X): espiral, foto de arriba y el mes con los dias tachados
do
	local cf = facing(Vector3.new(19.95, 6.2, 3.6), Vector3.new(-1, 0, 0))
	local cal = piece(store, "Calendar", Vector3.new(2, 2.6, 0.05), cf, Color3.fromRGB(230, 222, 202))
	cal.CanQuery = true
	local cg = frontGui(cal, 90, 0.7)
	guiFrame(cg, "Sky", UDim2.fromScale(0.05, 0.04), UDim2.fromScale(0.9, 0.34), Color3.fromRGB(46, 66, 104))
	guiFrame(cg, "Moon", UDim2.fromScale(0.68, 0.08), UDim2.fromScale(0.16, 0.12), Color3.fromRGB(238, 232, 196), 0, 1)
	guiFrame(cg, "Hill", UDim2.fromScale(0.05, 0.3), UDim2.fromScale(0.9, 0.08), Color3.fromRGB(210, 220, 232), 0, 0.4)
	guiFrame(cg, "House", UDim2.fromScale(0.24, 0.23), UDim2.fromScale(0.2, 0.1), Color3.fromRGB(120, 60, 46))
	guiFrame(cg, "Window", UDim2.fromScale(0.31, 0.26), UDim2.fromScale(0.05, 0.04), Color3.fromRGB(255, 206, 100))
	guiLabel(cg, "Month", "DECEMBER", UDim2.fromScale(0.08, 0.4), UDim2.fromScale(0.84, 0.12), Color3.fromRGB(150, 30, 28), SIGN_FONT)
	for day = 1, 31 do
		local col, row = (day - 1) % 7, math.floor((day - 1) / 7)
		local x, y = 0.06 + col * 0.128, 0.55 + row * 0.085
		guiLabel(cg, "D" .. day, tostring(day), UDim2.fromScale(x, y), UDim2.fromScale(0.11, 0.07), INK, TAG_FONT)
		if day <= 18 then
			guiFrame(cg, "X" .. day, UDim2.fromScale(x, y + 0.03), UDim2.fromScale(0.11, 0.01), Color3.fromRGB(170, 25, 20), 0.2, nil, 30)
		end
	end
	ageSheet(cg, 5)
	for i = -2, 2 do
		local ring = piece(store, "CalendarRing", Vector3.new(0.05, 0.16, 0.16), cf * CFrame.new(i * 0.4, 1.3, -0.04), Color3.fromRGB(120, 122, 126), {Material = Enum.Material.Metal})
		ring.Shape = Enum.PartType.Cylinder
	end
end

-- Caja de fusibles (la usa el monstruo que corta la luz; SmilerService busca Store.FuseBox y le pone su ProximityPrompt).
-- Va en la cara de afuera de la pared oeste de la oficina (mira hacia -X): se ve desde el mostrador y el piso de venta, a la
-- altura del pecho, con una lucecita roja encendida siempre (para encontrarla aun en la oscuridad).
local fuseOrigin = facing(Vector3.new(8, 4.7, 2.2), Vector3.new(-1, 0, 0)) -- sobre la cara de la pared
local fuse = shop12.place(store, "FuseBox", "FuseBox", fuseOrigin, false)
if fuse then
	-- Los tubos del modelo siguen hasta el techo
	for _, pipe in ipairs({{0.15, 0.22}, {-0.65, 0.17}}) do
		local foot = (fuseOrigin * CFrame.new(pipe[1], 1.83, -0.27)).Position
		rod(fuse, "Conduit", foot, Vector3.new(foot.X, H - 0.02, foot.Z), pipe[2], Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
	end
	local led = fuse:FindFirstChild("Lamp")
	if led and led:IsA("MeshPart") then
		-- La lucecita brilla sola: sin textura y en Neon
		led.TextureID = ""
		local skin = led:FindFirstChildOfClass("SurfaceAppearance")
		if skin then
			skin:Destroy()
		end
		led.Color = Color3.fromRGB(255, 50, 40)
		led.Material = Enum.Material.Neon
		led.CastShadow = false
		led.CanQuery = false
		pointLight(led, 9, 0.7, Color3.fromRGB(255, 60, 45))
	else
		warn("[BuildMap] a Assets.Shop12.FuseBox le falta la pieza Lamp")
	end
else
	fuse = model(store, "FuseBox")
	local fuseCF = facing(Vector3.new(7.75, 4.7, 2.2), Vector3.new(-1, 0, 0))
	local body = propPiece(fuse, "Body", Vector3.new(1.8, 2.4, 0.5), fuseCF, Color3.fromRGB(84, 88, 92), {Material = Enum.Material.Metal})
	fuse.PrimaryPart = body
	local fdoor = propPiece(fuse, "PanelDoor", Vector3.new(1.62, 2.2, 0.08), fuseCF * CFrame.new(0, 0, -0.29), Color3.fromRGB(122, 126, 130), {Material = Enum.Material.Metal})
	local fg = frontGui(fdoor, 80, 0.7)
	local tri = guiFrame(fg, "Warn", UDim2.fromScale(0.36, 0.08), UDim2.fromOffset(34, 34), Color3.fromRGB(235, 200, 40), 0, nil, 45)
	guiLabel(fg, "Danger", "DANGER\n240V", UDim2.fromScale(0.1, 0.34), UDim2.fromScale(0.8, 0.2), Color3.fromRGB(170, 30, 25), SIGN_FONT)
	guiFrame(fg, "Slot", UDim2.fromScale(0.15, 0.62), UDim2.fromScale(0.7, 0.012), Color3.fromRGB(50, 52, 54))
	guiFrame(fg, "Slot", UDim2.fromScale(0.15, 0.72), UDim2.fromScale(0.7, 0.012), Color3.fromRGB(50, 52, 54))
	propPiece(fuse, "Handle", Vector3.new(0.14, 0.5, 0.12), fuseCF * CFrame.new(0.55, -0.4, -0.37), Color3.fromRGB(170, 40, 35))
	propPiece(fuse, "Hinge", Vector3.new(0.08, 0.3, 0.1), fuseCF * CFrame.new(-0.8, 0.7, -0.3), Color3.fromRGB(60, 62, 64), {Material = Enum.Material.Metal})
	propPiece(fuse, "Hinge", Vector3.new(0.08, 0.3, 0.1), fuseCF * CFrame.new(-0.8, -0.7, -0.3), Color3.fromRGB(60, 62, 64), {Material = Enum.Material.Metal})
	rod(fuse, "Conduit", (fuseCF * CFrame.new(0, 1.2, 0.12)).Position, Vector3.new(7.87, H - 0.02, 2.2), 0.22, Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
	-- Lucecita roja (siempre prendida) con su resplandor
	local led = propPiece(fuse, "Lamp", Vector3.new(0.26, 0.26, 0.12), fuseCF * CFrame.new(-0.55, 1.0, -0.38), Color3.fromRGB(255, 50, 40), {Material = Enum.Material.Neon, CastShadow = false})
	led.CanQuery = false
	pointLight(led, 9, 0.7, Color3.fromRGB(255, 60, 45))
end

-- Sofa viejo contra la pared de la derecha (mira hacia -X)
furniture(office, "Couch", "Couch", Vector3.new(3.8, 2.8, 2.3), facing(Vector3.new(18.85, 0, -1.0), Vector3.new(-1, 0, 0)), true, function(m, cf)
	local FAB = Color3.fromRGB(96, 52, 44)
	local FAB2 = Color3.fromRGB(110, 62, 52)
	piece(m, "Base", Vector3.new(3.8, 1.0, 2.3), cf * CFrame.new(0, 0.5, 0), Color3.fromRGB(70, 40, 34), {Material = Enum.Material.Fabric})
	piece(m, "BackRest", Vector3.new(3.8, 1.9, 0.7), cf * CFrame.new(0, 1.7, 0.8), FAB, {Material = Enum.Material.Fabric})
	for _, sx in ipairs({-1, 1}) do
		piece(m, "Arm", Vector3.new(0.6, 1.0, 1.6), cf * CFrame.new(sx * 1.6, 1.5, -0.2), FAB, {Material = Enum.Material.Fabric})
	end
	for k, sx in ipairs({-0.9, 0.9}) do
		piece(m, "Cushion", Vector3.new(1.5, 0.4, 1.4), cf * CFrame.new(sx, 1.2, -0.1) * CFrame.Angles(0, 0, math.rad(k * 3 - 4)), if k == 1 then FAB2 else FAB, {Material = Enum.Material.Fabric})
	end
	piece(m, "Blanket", Vector3.new(1.3, 0.06, 1.0), cf * CFrame.new(0.9, 1.43, 0) * CFrame.Angles(0, math.rad(15), 0), Color3.fromRGB(150, 140, 100), {Material = Enum.Material.Fabric})
	m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
end)

-- Caja fuerte en la esquina del frente (version propia) y archivero junto a la pared del sur
furniture(office, "Safe", "Safe", Vector3.new(1.7, 2.6, 1.7), facing(Vector3.new(19.1, 0, -6.6), INSIDE), true, function(m, cf)
	local S, TRIMS = Color3.fromRGB(44, 52, 50), Color3.fromRGB(176, 150, 92)
	local body = piece(m, "Body", Vector3.new(1.7, 2.35, 1.55), cf * CFrame.new(0, 1.42, 0.05), S, {Material = Enum.Material.Metal})
	m.PrimaryPart = body
	for _, x in ipairs({-0.65, 0.65}) do
		piece(m, "Foot", Vector3.new(0.3, 0.25, 1.4), cf * CFrame.new(x, 0.125, 0.05), Color3.fromRGB(28, 30, 30), {Material = Enum.Material.Metal})
	end
	piece(m, "Door", Vector3.new(1.36, 2.0, 0.1), cf * CFrame.new(0, 1.42, -0.77), Color3.fromRGB(58, 70, 66), {Material = Enum.Material.Metal})
	for _, x in ipairs({-0.82, 0.82}) do
		local post = piece(m, "Edge", Vector3.new(2.35, 0.14, 0.14), cf * CFrame.new(x, 1.42, -0.73) * CFrame.Angles(0, 0, math.rad(90)), S, {Material = Enum.Material.Metal})
		post.Shape = Enum.PartType.Cylinder
	end
	frontDisc(m, "Dial", 0.08, 0.56, cf * CFrame.new(0, 1.72, -0.86), Color3.fromRGB(190, 192, 196), {Material = Enum.Material.Metal})
	frontDisc(m, "DialKnob", 0.1, 0.22, cf * CFrame.new(0, 1.72, -0.93), Color3.fromRGB(36, 38, 40), {Material = Enum.Material.Metal})
	piece(m, "DialMark", Vector3.new(0.03, 0.12, 0.02), cf * CFrame.new(0, 2.05, -0.84), TRIMS)
	for _, r in ipairs({0, 60, 120}) do
		local spoke = piece(m, "Handle", Vector3.new(0.7, 0.08, 0.08), cf * CFrame.new(0.1, 0.95, -0.88) * CFrame.Angles(0, 0, math.rad(r)), TRIMS, {Material = Enum.Material.Metal})
		spoke.Shape = Enum.PartType.Cylinder
	end
	for _, y in ipairs({2.1, 0.75}) do
		local hinge = piece(m, "Hinge", Vector3.new(0.4, 0.14, 0.14), cf * CFrame.new(-0.7, y, -0.8) * CFrame.Angles(0, 0, math.rad(90)), TRIMS, {Material = Enum.Material.Metal})
		hinge.Shape = Enum.PartType.Cylinder
	end
end)
furniture(office, "FilingCabinet", "FilingCabinet", Vector3.new(1.9, 4.2, 1.5), facing(Vector3.new(18.6, 0, OZ - 0.8), Vector3.new(0, 0, -1)), true, function(m, cf)
	local F = Color3.fromRGB(110, 118, 112)
	local body = piece(m, "Body", Vector3.new(1.9, 4.2, 1.5), cf * CFrame.new(0, 2.1, 0), F, {Material = Enum.Material.Metal})
	m.PrimaryPart = body
	local fg = frontGui(body, 50, 0.7)
	for k = 0, 3 do
		local d = guiFrame(fg, "Drawer", UDim2.fromScale(0.06, 0.03 + k * 0.24), UDim2.fromScale(0.88, 0.21), Color3.fromRGB(122, 130, 124))
		guiFrame(d, "Pull", UDim2.fromScale(0.3, 0.2), UDim2.fromScale(0.4, 0.14), Color3.fromRGB(180, 182, 176))
		guiFrame(d, "Label", UDim2.fromScale(0.35, 0.5), UDim2.fromScale(0.3, 0.2), Color3.fromRGB(235, 230, 210))
	end
end)

-- Mesita con la cafetera (junto a la pared de oeste)
do
	local tcf = facing(Vector3.new(9.95, 0, -2.6), Vector3.new(1, 0, 0))
	local t = model(office, "CoffeeTable")
	piece(t, "Top", Vector3.new(2.4, 0.15, 1.8), tcf * CFrame.new(0, 1.6, 0), Color3.fromRGB(84, 60, 42), {Material = Enum.Material.Wood})
	for _, o in ipairs({{-1.05, -0.75}, {-1.05, 0.75}, {1.05, -0.75}, {1.05, 0.75}}) do
		piece(t, "Leg", Vector3.new(0.14, 1.55, 0.14), tcf * CFrame.new(o[1], 0.78, o[2]), Color3.fromRGB(70, 50, 36), {Material = Enum.Material.Wood})
	end
	solidAt(t, "Collision", Vector3.new(1.8, 1.7, 2.4), CFrame.new(9.95, 0.85, -2.6))
	furniture(office, "OfficeCoffee", "CoffeeMachine", Vector3.new(0.9, 1.4, 0.9), facing(Vector3.new(9.85, 1.68, -3.1), Vector3.new(1, 0, 0)), false, function(m, cf)
		local BLACK = Color3.fromRGB(28, 28, 30)
		piece(m, "Base", Vector3.new(0.85, 0.12, 0.85), cf * CFrame.new(0, 0.06, 0), BLACK)
		piece(m, "Tower", Vector3.new(0.85, 1.0, 0.35), cf * CFrame.new(0, 0.6, 0.25), BLACK)
		piece(m, "Head", Vector3.new(0.85, 0.3, 0.85), cf * CFrame.new(0, 1.2, 0), BLACK)
		piece(m, "Carafe", Vector3.new(0.46, 0.55, 0.46), cf * CFrame.new(0, 0.4, -0.1), Color3.fromRGB(200, 215, 220), {Material = Enum.Material.Glass, Transparency = 0.55})
		m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
	end)
	standing(office, "OfficeMug", 0.35, 0.28, CFrame.new(9.95, 1.85, -1.9), Color3.fromRGB(186, 60, 50))
end

-- Luz de la oficina (foco con cable) y alfombra
local officeBulb = deco(lights, "OfficeBulb", Vector3.new(0.6, 0.6, 0.6), Vector3.new(14.5, 10.9, -1.2), Color3.fromRGB(255, 214, 150), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
deco(office, "OfficeBulbCord", Vector3.new(0.05, 1.2, 0.05), Vector3.new(14.5, 11.5, -1.2), Color3.fromRGB(20, 20, 20))
pointLight(officeBulb, 17, 0.8, Color3.fromRGB(255, 200, 140), true) -- sombra 4 de 4 adentro
end

do
---------------------------------------------------------------------
-- Decoracion: alfombras, cajero, maquina de hielo, congelador, revistero, "wet floor", camaras, ventiladores y signos
---------------------------------------------------------------------
local decor = folder(store, "Decor")

-- Alfombra con orilla y medallon (modelo "Rug" si existe)
local function rug(name, cx, cz, w, d, base, trimColor)
	local m = assetProp(decor, name, "Rug", Vector3.new(w, 0.1, d), facing(Vector3.new(cx, 0, cz), Vector3.new(0, 0, -1)), false)
	if m then
		return m
	end
	m = model(decor, name)
	local carpet = mat("Carpet", Enum.Material.Fabric)
	dslab(m, "RugBase", cx - w / 2, cx + w / 2, 0.02, 0.07, cz - d / 2, cz + d / 2, base, {Material = carpet})
	local t = 0.18
	dslab(m, "RugTrimF", cx - w / 2 + 0.3, cx + w / 2 - 0.3, 0.07, 0.085, cz - d / 2 + 0.3, cz - d / 2 + 0.3 + t, trimColor, {Material = carpet})
	dslab(m, "RugTrimB", cx - w / 2 + 0.3, cx + w / 2 - 0.3, 0.07, 0.085, cz + d / 2 - 0.3 - t, cz + d / 2 - 0.3, trimColor, {Material = carpet})
	dslab(m, "RugTrimL", cx - w / 2 + 0.3, cx - w / 2 + 0.3 + t, 0.07, 0.085, cz - d / 2 + 0.3, cz + d / 2 - 0.3, trimColor, {Material = carpet})
	dslab(m, "RugTrimR", cx + w / 2 - 0.3 - t, cx + w / 2 - 0.3, 0.07, 0.085, cz - d / 2 + 0.3, cz + d / 2 - 0.3, trimColor, {Material = carpet})
	dslab(m, "RugCenter", cx - w * 0.28, cx + w * 0.28, 0.07, 0.09, cz - d * 0.2, cz + d * 0.2, Color3.new(base.R * 0.78, base.G * 0.78, base.B * 0.78), {Material = carpet})
	m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
	return m
end
rug("CounterRug", 0, -3.9, 12, 3.6, Color3.fromRGB(104, 42, 38), Color3.fromRGB(190, 160, 100))
rug("BackDoorMat", 14.5, 18.6, 4.4, 2.2, Color3.fromRGB(52, 44, 40), Color3.fromRGB(110, 96, 70))
rug("OfficeRug", 14.2, -0.4, 6, 5, Color3.fromRGB(46, 70, 66), Color3.fromRGB(176, 150, 96))
rug("LaneRug", -4.75, -1.0, 3.2, 2, Color3.fromRGB(70, 56, 46), Color3.fromRGB(150, 130, 96))

-- (Sin letrero de "wet floor" ni balde de trapeador en el piso: estorbaban el paso)

-- Cajero automatico contra la pared del fondo, a la derecha de la puerta de servicio
local newATM = shop12.place(decor, "ATM", "ATM", facing(Vector3.new(18.55, 0, 19.35), Vector3.new(0, 0, -1)), true)
local _ = newATM or furniture(decor, "ATM", "ATM", Vector3.new(1.8, 4.0, 1.5), facing(Vector3.new(18.8, 0, 19.7), Vector3.new(0, 0, -1)), true, function(m, cf)
	local G = Color3.fromRGB(70, 74, 80)
	local body = piece(m, "Body", Vector3.new(1.7, 3.3, 1.3), cf * CFrame.new(0, 1.65, 0.1), G, {Material = Enum.Material.Metal})
	m.PrimaryPart = body
	local top = piece(m, "TopSign", Vector3.new(1.8, 0.7, 1.4), cf * CFrame.new(0, 3.65, 0.1), Color3.fromRGB(28, 80, 150), {Material = Enum.Material.Metal})
	local tl, tg = surfaceText(top, Enum.NormalId.Front, "ATM", Color3.fromRGB(28, 80, 150), Color3.fromRGB(240, 245, 250), SIGN_FONT)
	set(tg, "LightInfluence", 0.2)
	local scr = piece(m, "Screen", Vector3.new(1.0, 0.8, 0.05), cf * CFrame.new(0, 2.65, -0.57), Color3.fromRGB(20, 40, 46), {Material = Enum.Material.Glass})
	local sg = frontGui(scr, 100, 0.1)
	guiLabel(sg, "Msg", "INSERT CARD", UDim2.fromScale(0.1, 0.3), UDim2.fromScale(0.8, 0.3), Color3.fromRGB(150, 240, 200), TAG_FONT)
	local pad = piece(m, "Keypad", Vector3.new(0.9, 0.55, 0.08), cf * CFrame.new(0, 1.95, -0.62) * CFrame.Angles(math.rad(-12), 0, 0), Color3.fromRGB(46, 48, 52))
	local kg = frontGui(pad, 100, 0.5)
	for r = 0, 3 do
		for c = 0, 2 do
			guiFrame(kg, "K", UDim2.fromScale(0.1 + c * 0.3, 0.1 + r * 0.22), UDim2.fromScale(0.24, 0.17), Color3.fromRGB(190, 192, 188), 0, 0.2)
		end
	end
	piece(m, "CardSlot", Vector3.new(0.5, 0.06, 0.05), cf * CFrame.new(0, 1.45, -0.66), Color3.fromRGB(10, 10, 12))
	piece(m, "Dispenser", Vector3.new(0.9, 0.24, 0.06), cf * CFrame.new(0, 0.95, -0.66), Color3.fromRGB(10, 10, 12))
	piece(m, "Rim", Vector3.new(1.0, 0.05, 0.08), cf * CFrame.new(0, 1.08, -0.68), Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
end)
do
	local g = deco(lights, "ATMGlow", Vector3.new(0.2, 0.2, 0.2), Vector3.new(18.8, 3.2, if newATM then 17.7 else 18.4), Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
	pointLight(g, 7, 0.35, Color3.fromRGB(120, 210, 190), false)
end

-- Maquina de hielo dentro del cuarto frio, contra su pared del frente (mira hacia +Z)
furniture(decor, "IceMachine", "IceMachine", Vector3.new(2.3, 3.8, 1.5), facing(Vector3.new(29.8, 0, 11.75), Vector3.new(0, 0, 1)), true, function(m, cf)
	local body = piece(m, "Body", Vector3.new(2.2, 3.7, 1.4), cf * CFrame.new(0, 1.85, 0.05), Color3.fromRGB(196, 202, 208), {Material = Enum.Material.Metal})
	m.PrimaryPart = body
	piece(m, "Hopper", Vector3.new(2.0, 1.3, 0.08), cf * CFrame.new(0, 2.95, -0.7), Color3.fromRGB(150, 195, 225), {Material = Enum.Material.Glass, Transparency = 0.35})
	piece(m, "Chute", Vector3.new(0.9, 0.5, 0.3), cf * CFrame.new(0, 1.65, -0.78), Color3.fromRGB(60, 62, 66), {Material = Enum.Material.Metal})
	piece(m, "Handle", Vector3.new(1.4, 0.1, 0.12), cf * CFrame.new(0, 1.1, -0.78), Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
	textPanel(m, "IceSign", Vector3.new(1.8, 0.5, 0.04), cf * CFrame.new(0, 3.55, -0.72), Color3.fromRGB(28, 80, 150), Color3.fromRGB(240, 245, 250), "PACKAGED ICE", SIGN_FONT)
end)

-- Congelador horizontal de helados, pegado a la pared izquierda (mira hacia +X)
-- Con el modelo de la ronda 12 es una nevera vertical de hielo (conserva el nombre Freezer: la usa ChoreService)
local _ = shop12.place(decor, "Freezer", "IceFreezer", facing(Vector3.new(-18.5, 0, 18.7), Vector3.new(1, 0, 0)), true)
	or furniture(decor, "Freezer", "Freezer", Vector3.new(4.2, 3.1, 2.6), facing(Vector3.new(-18.45, 0, 17.9), Vector3.new(1, 0, 0)), true, function(m, cf)
	local WHITE = Color3.fromRGB(232, 236, 240)
	local body = piece(m, "Body", Vector3.new(4.2, 2.4, 2.6), cf * CFrame.new(0, 1.2, 0), WHITE, {Material = Enum.Material.Metal})
	m.PrimaryPart = body
	piece(m, "Deck", Vector3.new(3.9, 0.05, 2.3), cf * CFrame.new(0, 2.42, 0), Color3.fromRGB(26, 46, 74))
	local TUB = {Color3.fromRGB(230, 90, 130), Color3.fromRGB(240, 220, 150), Color3.fromRGB(110, 70, 50), Color3.fromRGB(90, 190, 130), Color3.fromRGB(80, 140, 220), Color3.fromRGB(245, 245, 240)}
	for i = 0, 7 do
		piece(m, "IceCream", Vector3.new(0.8, 0.35, 0.8), cf * CFrame.new(-1.5 + (i % 4) * 1.0, 2.6, if i < 4 then -0.5 else 0.55), TUB[i % 6 + 1])
	end
	for _, x in ipairs({-1.0, 1.0}) do
		piece(m, "SlidingLid", Vector3.new(2.0, 0.08, 2.4), cf * CFrame.new(x, 2.9, 0), Color3.fromRGB(190, 215, 225), {Material = Enum.Material.Glass, Transparency = 0.7})
	end
	piece(m, "LidFrame", Vector3.new(4.2, 0.12, 0.12), cf * CFrame.new(0, 2.85, -1.2), Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
	piece(m, "LidFrame", Vector3.new(4.2, 0.12, 0.12), cf * CFrame.new(0, 2.85, 1.2), Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
	textPanel(m, "FreezerSign", Vector3.new(3.4, 0.9, 0.04), cf * CFrame.new(0, 1.3, -1.32), Color3.fromRGB(220, 60, 100), Color3.fromRGB(255, 245, 240), "ICE CREAM\n$3.99", SIGN_FONT)
	piece(m, "Foot", Vector3.new(4.0, 0.2, 2.4), cf * CFrame.new(0, 0.1, 0), Color3.fromRGB(60, 62, 66))
end)

-- Revistero de alambre (version propia): dos costados, tres repisas con borde y revistas con portada
furniture(decor, "MagazineRack", "MagazineRack", Vector3.new(1.4, 4.45, 1.9), CFrame.new(-19.2, 0, 6.9), true, function(m, cf)
	local WIRE = Color3.fromRGB(52, 54, 60)
	local function wire(a, b)
		rod(m, "Wire", (cf * CFrame.new(a)).Position, (cf * CFrame.new(b)).Position, 0.09, WIRE, {Material = Enum.Material.Metal})
	end
	for _, z in ipairs({-0.88, 0.88}) do
		wire(Vector3.new(-0.55, 0, z), Vector3.new(-0.55, 4.4, z))
		wire(Vector3.new(0.6, 0, z), Vector3.new(-0.4, 4.4, z))
	end
	wire(Vector3.new(-0.55, 4.4, -0.88), Vector3.new(-0.55, 4.4, 0.88))
	local COVERS = {
		{"NEWS", Color3.fromRGB(176, 46, 40)}, {"HOME", Color3.fromRGB(226, 180, 56)}, {"CARS", Color3.fromRGB(46, 96, 160)},
		{"PETS", Color3.fromRGB(56, 128, 84)}, {"SPORT", Color3.fromRGB(196, 98, 40)}, {"STARS", Color3.fromRGB(120, 62, 140)},
	}
	for t = 0, 2 do
		local y = 0.45 + t * 1.45
		local x = 0.34 - t * 0.28
		piece(m, "Tray", Vector3.new(0.5, 0.06, 1.8), cf * CFrame.new(x - 0.15, y, 0), WIRE, {Material = Enum.Material.Metal})
		wire(Vector3.new(x + 0.1, y + 0.3, -0.88), Vector3.new(x + 0.1, y + 0.3, 0.88))
		for k = 0, 1 do
			local cover = COVERS[t * 2 + k + 1]
			local mag = piece(m, "Magazine", Vector3.new(0.78, 1.0, 0.05),
				cf * CFrame.new(x - 0.12, y + 0.52, -0.43 + k * 0.86) * CFrame.Angles(0, math.rad(-90), 0) * CFrame.Angles(math.rad(12), 0, 0), cover[2])
			local g = frontGui(mag, 80, 0.8)
			set(g, "MaxDistance", 45)
			guiLabel(g, "Title", cover[1], UDim2.fromScale(0.08, 0.04), UDim2.fromScale(0.84, 0.22), Color3.fromRGB(250, 244, 230), SIGN_FONT)
			guiFrame(g, "Photo", UDim2.fromScale(0.12, 0.32), UDim2.fromScale(0.76, 0.5), Color3.fromRGB(232, 222, 200), 0, 0.1)
			guiFrame(g, "Blob", UDim2.fromScale(0.3, 0.42), UDim2.fromScale(0.4, 0.28), cover[2], 0.25, 1)
		end
	end
end)

-- Tele de tubo (CRT) grande encima del refri, mirando al piso de venta. Nace apagada: la enciende la anomalia.
-- Modelo Store.TV; la pantalla es la pieza "Screen" con un SurfaceGui (cara Front) deshabilitado.
do
	local tv = model(store, "TV")
	local cf = facing(Vector3.new(17.55, 9.0, FR_ZC), Vector3.new(-1, 0, 0))
	local CASE, BEZEL, DARK = Color3.fromRGB(96, 66, 46), Color3.fromRGB(150, 140, 120), Color3.fromRGB(28, 26, 24)
	local body = propPiece(tv, "Body", Vector3.new(3.8, 2.9, 1.1), cf * CFrame.new(0, 0, 0.55), CASE, {Material = Enum.Material.Wood})
	tv.PrimaryPart = body
	propPiece(tv, "Tube", Vector3.new(2.9, 2.3, 0.9), cf * CFrame.new(-0.2, 0, 1.55), DARK)
	local screen = propPiece(tv, "Screen", Vector3.new(2.66, 2.12, 0.06), cf * CFrame.new(-0.38, 0.05, -0.03), Color3.fromRGB(16, 20, 20), {Reflectance = 0.06})
	screen.Reflectance = 0.08
	local sg = frontGui(screen, 60, 0)
	sg.Enabled = false
	guiFrame(sg, "Background", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(16, 18, 20))
	-- Marco en relieve alrededor de la pantalla
	for _, f in ipairs({{3.0, 0.18, 0, 1.2}, {3.0, 0.18, 0, -1.1}, {0.18, 2.3, -1.42, 0.05}, {0.18, 2.3, 1.42, 0.05}}) do
		piece(tv, "Bezel", Vector3.new(f[1], f[2], 0.18), cf * CFrame.new(f[3] - 0.38, f[4], -0.09), BEZEL, {Material = Enum.Material.Metal})
	end
	-- Panel de la derecha: dos perillas y la bocina
	for _, y in ipairs({0.85, 0.3}) do
		frontDisc(tv, "Knob", 0.16, 0.38, cf * CFrame.new(1.48, y, -0.08), BEZEL, {Material = Enum.Material.Metal})
		piece(tv, "KnobMark", Vector3.new(0.05, 0.17, 0.02), cf * CFrame.new(1.48, y + 0.08, -0.17), DARK)
	end
	local speaker = piece(tv, "Speaker", Vector3.new(0.55, 0.9, 0.04), cf * CFrame.new(1.48, -0.55, -0.02), DARK)
	local slits = frontGui(speaker, 60, 0.8)
	for i = 0, 6 do
		guiFrame(slits, "Slit", UDim2.fromScale(0.08, 0.07 + i * 0.13), UDim2.fromScale(0.84, 0.06), Color3.fromRGB(120, 108, 90))
	end
	for _, x in ipairs({-1.6, 1.6}) do
		piece(tv, "Foot", Vector3.new(0.35, 0.2, 0.9), cf * CFrame.new(x, -1.55, 0.55), DARK)
	end
	-- Antena de conejo y el cable a la pared
	piece(tv, "AntennaBase", Vector3.new(0.7, 0.18, 0.5), cf * CFrame.new(0, 1.54, 0.6), DARK)
	for _, s in ipairs({-1, 1}) do
		rod(tv, "Antenna", (cf * CFrame.new(s * 0.15, 1.6, 0.6)).Position, (cf * CFrame.new(s * 1.3, 2.7, 0.8)).Position, 0.05, Color3.fromRGB(176, 180, 186), {Material = Enum.Material.Metal})
	end
	rod(tv, "Cable", (cf * CFrame.new(1.2, -0.9, 1.9)).Position, Vector3.new(19.96, 6.9, 10.9), 0.06, Color3.fromRGB(18, 18, 18))
end

-- Camaras de seguridad en las esquinas (cuelgan del techo y miran hacia el centro de la tienda)
local function securityCamera(n, pos, target)
	local flat = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z).Unit
	local m = assetProp(decor, "SecurityCamera" .. n, "SecurityCamera", Vector3.new(0.8, 0.8, 1.6), facing(Vector3.new(pos.X, pos.Y - 0.7, pos.Z), flat), false)
	if m then
		return m
	end
	m = model(decor, "SecurityCamera" .. n)
	local cf = CFrame.lookAt(pos, target)
	rod(m, "Pole", Vector3.new(pos.X, H - 0.02, pos.Z), pos + Vector3.new(0, 0.2, 0), 0.14, Color3.fromRGB(70, 72, 76), {Material = Enum.Material.Metal})
	piece(m, "Housing", Vector3.new(0.55, 0.5, 1.1), cf * CFrame.new(0, 0, -0.45), Color3.fromRGB(205, 205, 200), {Material = Enum.Material.Plastic})
	piece(m, "Visor", Vector3.new(0.6, 0.05, 0.6), cf * CFrame.new(0, 0.28, -0.72), Color3.fromRGB(150, 150, 146))
	frontDisc(m, "Lens", 0.1, 0.34, cf * CFrame.new(0, 0, -1.02), Color3.fromRGB(14, 16, 22), {Material = Enum.Material.Glass})
	piece(m, "Led", Vector3.new(0.07, 0.07, 0.02), cf * CFrame.new(0.17, 0.16, -1.02), Color3.fromRGB(255, 40, 30), {Material = Enum.Material.Neon})
	m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
	return m
end
securityCamera(1, Vector3.new(-19.2, 11.0, -6.6), Vector3.new(0, 4, 6))
securityCamera(2, Vector3.new(-19.2, 11.0, 19.6), Vector3.new(0, 4, 4))
securityCamera(3, Vector3.new(19.2, 11.0, 19.6), Vector3.new(0, 4, 4))
securityCamera(4, Vector3.new(19.2, 11.0, 4.2), Vector3.new(11, 3, -4))

-- Ventiladores de techo (quietos: el apagon los dejo parados)
local function ceilingFan(n, x, z)
	local m = assetProp(decor, "CeilingFan" .. n, "CeilingFan", Vector3.new(5.6, 1.6, 5.6), CFrame.new(x, H - 1.6, z), false)
	if m then
		return m
	end
	m = model(decor, "CeilingFan" .. n)
	local DARKF = Color3.fromRGB(52, 46, 42)
	standing(m, "Canopy", 0.25, 0.8, CFrame.new(x, H - 0.12, z), DARKF, {Material = Enum.Material.Metal})
	standing(m, "Rod", 0.7, 0.14, CFrame.new(x, H - 0.6, z), DARKF, {Material = Enum.Material.Metal})
	standing(m, "Motor", 0.5, 1.2, CFrame.new(x, H - 1.05, z), DARKF, {Material = Enum.Material.Metal})
	for k = 0, 3 do
		piece(m, "Blade", Vector3.new(2.4, 0.05, 0.7), CFrame.new(x, H - 1.25, z) * CFrame.Angles(0, math.rad(k * 90 + 20 + n * 15), 0) * CFrame.new(1.6, 0, 0) * CFrame.Angles(0, 0, math.rad(5)), Color3.fromRGB(120, 88, 58), {Material = Enum.Material.Wood})
	end
	standing(m, "LightBowl", 0.35, 0.9, CFrame.new(x, H - 1.5, z), Color3.fromRGB(235, 230, 215), {Material = Enum.Material.Glass, Transparency = 0.35})
	m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
	return m
end
ceilingFan(1, -14.5, 7.5)
ceilingFan(2, 14.5, 9.5)

-- Carteles viejos en las paredes
local function wallSign(name, pos, toward, size, bg, fg, text, fontEnum)
	return textPanel(decor, name, size, facing(pos, toward), bg, fg, text, fontEnum or SIGN_FONT, {LightInfluence = 0.3, Brightness = 1.3})
end
wallSign("NoLoitering", Vector3.new(-19.93, 9.9, -4.8), Vector3.new(1, 0, 0), Vector3.new(2.6, 1.0, 0.04), Color3.fromRGB(235, 235, 228), Color3.fromRGB(170, 30, 28), "NO LOITERING", SIGN_FONT)
wallSign("CashOnly", Vector3.new(-3.2, 9.3, -7.46), INSIDE, Vector3.new(2.2, 0.9, 0.04), Color3.fromRGB(28, 60, 48), Color3.fromRGB(235, 220, 170), "CASH ONLY", SIGN_FONT)
wallSign("Holidays", Vector3.new(-14.2, 10.3, -7.46), INSIDE, Vector3.new(4.6, 0.9, 0.04), Color3.fromRGB(110, 28, 28), Color3.fromRGB(215, 190, 110), "HAPPY HOLIDAYS", CHALK_FONT)
wallSign("Deliveries", Vector3.new(14.5, 6.6, 20.43), Vector3.new(0, 0, -1), Vector3.new(2.6, 0.7, 0.04), Color3.fromRGB(235, 235, 228), Color3.fromRGB(30, 30, 34), "DELIVERIES AT THE BACK", TAG_FONT)
wallSign("AtmFee", Vector3.new(18.55, if shop12.find("ATM") then 6.75 else 6.0, 20.43), Vector3.new(0, 0, -1), Vector3.new(1.6, 0.6, 0.04), Color3.fromRGB(28, 80, 150), Color3.fromRGB(240, 245, 250), "ATM  FEE $2.50", TAG_FONT)
wallSign("IceCreamAd", Vector3.new(-19.93, 8.2, 17.9), Vector3.new(1, 0, 0), Vector3.new(3.4, 1.4, 0.04), Color3.fromRGB(220, 60, 100), Color3.fromRGB(255, 245, 240), "ICE CREAM\nALL FLAVORS", SIGN_FONT)
end

do
-- Lugar donde aparecen los jugadores (detras del mostrador, sobre la alfombra)
part(store, "SpawnPad", Vector3.new(4, 0.1, 4), Vector3.new(0, 0.05, -2.8), Color3.fromRGB(120, 112, 102), {Material = CONCRETE, Transparency = 1})
local spawn = Instance.new("SpawnLocation")
spawn.Name = "Spawn"
spawn.Size = Vector3.new(4, 0.2, 4)
spawn.CFrame = CFrame.new(0, 0.1, -2.8)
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
marker("BagEntry", Vector3.new(-9, 0, -4.5))
marker("Limbo", Vector3.new(0, 300, 0))
-- (La caja de fusibles es el modelo Store.FuseBox, en la pared de la oficina junto a su puerta; SmilerService la usa tal cual, sin marcador)
-- Lugares libres del piso (en medio de los pasillos de 7.5 studs): ahi caen charcos, velas, la escoba o la silla de las anomalias
for i, p in ipairs({
	Vector3.new(-4.0, 0, 7), Vector3.new(4.4, 0, 7), Vector3.new(-4.0, 0, 15.3),
	Vector3.new(4.4, 0, 15.3), Vector3.new(3, 0, -1.2), Vector3.new(-14.5, 0, 0.8),
}) do
	marker("FloorSpot" .. i, p)
end
-- Centros de las paredes donde pasan las anomalias de escritura y manos tiznadas
marker("WallBackSpot", Vector3.new(-4.75, 9.4, 20.43))
marker("WallLeftSpot", Vector3.new(-19.93, 10.2, 1.0))
marker("ShelfFloorSpot", Vector3.new(-4.75, 0, 17.2))

---------------------------------------------------------------------
-- Entradas de The Hollow Man (MrBagService elige una distinta cada vez). Cada modelo trae dos marcadores
-- invisibles: Outside (afuera, donde se le ve antes de entrar) e Inside (adentro, donde cae).
-- Las barreras invisibles no dejan salir a los jugadores cuando el vidrio ya no esta (la puerta de atras no lleva:
-- se puede abrir y da al patio cerrado, Store.Yard).
---------------------------------------------------------------------
local entries = folder(store, "Entries")
local function entryMarker(parent, name, pos)
	part(parent, name, Vector3.new(1, 1, 1), pos, Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false})
end
local function barrier(parent, size, pos)
	part(parent, "Barrier", size, pos, Color3.new(1, 1, 1), {Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false})
end

-- Ventana lateral en la pared izquierda (hueco z -1.3 a 3.3, y 3.5 a 8.2): dos vidrios "Glass" en un marco de madera, persiana rota por dentro
do
	local win = model(entries, "SideWindow")
	local FRAME = Color3.fromRGB(70, 56, 42)
	part(win, "FrameTop", Vector3.new(1.1, 0.2, 4.8), Vector3.new(-20.5, 8.1, 1.0), FRAME, {Material = Enum.Material.Wood})
	part(win, "Sill", Vector3.new(1.5, 0.2, 5.1), Vector3.new(-20.3, 3.6, 1.0), FRAME, {Material = Enum.Material.Wood})
	for _, z in ipairs({-1.2, 3.2}) do
		part(win, "FrameSide", Vector3.new(1.1, 4.6, 0.2), Vector3.new(-20.5, 5.85, z), FRAME, {Material = Enum.Material.Wood})
	end
	part(win, "Mullion", Vector3.new(0.14, 4.6, 0.12), Vector3.new(-20.5, 5.85, 1.0), FRAME, {Material = Enum.Material.Wood})
	for _, z in ipairs({-0.1, 2.1}) do
		local g = part(win, "Glass", Vector3.new(0.08, 4.4, 2.0), Vector3.new(-20.5, 5.85, z), Color3.fromRGB(150, 168, 175), {Material = Enum.Material.Glass, Transparency = 0.6, CastShadow = false})
		g.Reflectance = 0.15
	end
	deco(win, "Grime", Vector3.new(0.02, 2.4, 4.2), Vector3.new(-20.44, 4.8, 1.0), Color3.fromRGB(70, 66, 55), {Transparency = 0.86, CastShadow = false})
	deco(win, "Crack", Vector3.new(0.02, 1.4, 0.03), Vector3.new(-20.45, 6.6, 0.3), Color3.fromRGB(225, 232, 236), {Transparency = 0.4, CFrame = CFrame.new(-20.45, 6.6, 0.3) * CFrame.Angles(math.rad(28), 0, 0)})
	deco(win, "BlindRail", Vector3.new(0.16, 0.12, 4.4), Vector3.new(-19.85, 7.95, 1.0), Color3.fromRGB(190, 184, 168))
	for i = 0, 5 do
		local cf = CFrame.new(-19.85, 7.8 - i * 0.18, 1.0) * (if i == 4 then CFrame.Angles(math.rad(-22), 0, 0) else CFrame.Angles(0, 0, math.rad(25)))
		deco(win, "Blind", Vector3.new(0.25, 0.03, 4.0), cf.Position, Color3.fromRGB(205, 198, 180), {CFrame = cf})
	end
	barrier(win, Vector3.new(0.4, 5.2, 5.0), Vector3.new(-21.25, 5.85, 1.0))
	entryMarker(win, "Outside", Vector3.new(-24.0, 0.5, 1.0))
	entryMarker(win, "Inside", Vector3.new(-18.0, 0.5, 1.0))
end

-- Puerta metalica de servicio en la pared del fondo (hueco x 12 a 17). "Door" gira desde su orilla -Z local
-- (el lado de x 12) hacia adentro, como la abre MrBagService.
do
	local back = model(entries, "BackDoor")
	local TRIMM = Color3.fromRGB(58, 60, 62)
	local backDoor = part(back, "Door", Vector3.new(0.25, 8.6, 5), Vector3.new(14.5, 4.3, 21), Color3.fromRGB(72, 84, 76), {Material = Enum.Material.Metal})
	backDoor.CFrame = CFrame.new(14.5, 4.3, 21) * CFrame.Angles(0, math.rad(90), 0)
	local inGui = frontGui(backDoor, 40, 0.8)
	inGui.Face = Enum.NormalId.Right -- la cara que mira hacia la tienda
	guiFrame(inGui, "PushBar", UDim2.fromScale(0.08, 0.5), UDim2.fromScale(0.84, 0.04), Color3.fromRGB(170, 172, 175), 0, 0.3)
	guiFrame(inGui, "Kick", UDim2.fromScale(0, 0.9), UDim2.fromScale(1, 0.1), Color3.fromRGB(110, 112, 110))
	local signBg = guiFrame(inGui, "Sign", UDim2.fromScale(0.14, 0.16), UDim2.fromScale(0.72, 0.12), Color3.fromRGB(235, 225, 200))
	guiLabel(signBg, "Text", "EMPLOYEES ONLY\nKEEP CLOSED", UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.84), Color3.fromRGB(150, 30, 25), TAG_FONT)
	local outGui = frontGui(backDoor, 40, 0.8)
	outGui.Face = Enum.NormalId.Left
	guiFrame(outGui, "Pull", UDim2.fromScale(0.3, 0.46), UDim2.fromScale(0.4, 0.035), Color3.fromRGB(170, 172, 175), 0, 0.3)
	guiFrame(outGui, "Kick", UDim2.fromScale(0, 0.9), UDim2.fromScale(1, 0.1), Color3.fromRGB(110, 112, 110))
	guiLabel(outGui, "Text", "DELIVERIES", UDim2.fromScale(0.15, 0.2), UDim2.fromScale(0.7, 0.07), Color3.fromRGB(230, 225, 210), TAG_FONT)
	for _, zf in ipairs({{20.34, 20.5}, {21.5, 21.66}}) do
		for _, x in ipairs({11.82, 17.0}) do
			dslab(back, "Jamb", x, x + 0.18, 0, 8.8, zf[1], zf[2], TRIMM, {Material = Enum.Material.Metal})
		end
		dslab(back, "Header", 11.82, 17.18, 8.6, 8.8, zf[1], zf[2], TRIMM, {Material = Enum.Material.Metal})
	end
	dslab(back, "Threshold", 12, 17, 0, 0.04, 20.45, 21.55, Color3.fromRGB(120, 122, 124), {Material = Enum.Material.DiamondPlate})
	entryMarker(back, "Outside", Vector3.new(14.5, 0.5, 24.5))
	entryMarker(back, "Inside", Vector3.new(14.5, 0.5, 17.5))
end

-- Rejilla del ducto en el techo: "Cover" tapa el hueco y se cae; arriba esta el ducto oscuro
do
	local vent = model(entries, "Vent")
	local cover = part(vent, "Cover", Vector3.new(2.1, 0.1, 2.1), Vector3.new(-5, H - 0.05, 4.5), Color3.fromRGB(150, 150, 144), {Material = Enum.Material.Metal})
	local slats = frontGui(cover, 50, 0.9)
	slats.Face = Enum.NormalId.Bottom
	for i = 0, 7 do
		guiFrame(slats, "Slot" .. i, UDim2.fromScale(0.08, 0.08 + i * 0.11), UDim2.fromScale(0.84, 0.06), Color3.fromRGB(18, 18, 20))
	end
	guiFrame(slats, "Rust", UDim2.fromScale(0.6, 0.55), UDim2.fromScale(0.3, 0.35), Color3.fromRGB(110, 70, 40), 0.55, 1)
	local RIM = Color3.fromRGB(120, 120, 116)
	for _, z in ipairs({3.38, 5.62}) do
		deco(vent, "Rim", Vector3.new(2.5, 0.08, 0.22), Vector3.new(-5, H - 0.06, z), RIM, {Material = Enum.Material.Metal})
	end
	for _, x in ipairs({-6.12, -3.88}) do
		deco(vent, "Rim", Vector3.new(0.22, 0.08, 2.5), Vector3.new(x, H - 0.06, 4.5), RIM, {Material = Enum.Material.Metal})
	end
	local DUCT = Color3.fromRGB(105, 108, 110)
	local top = H + ROOF_T -- cara de arriba del techo
	for _, z in ipairs({3.4, 5.6}) do
		part(vent, "Duct", Vector3.new(2.4, 1.6, 0.2), Vector3.new(-5, top + 0.8, z), DUCT, {Material = Enum.Material.Metal})
	end
	for _, x in ipairs({-6.1, -3.9}) do
		part(vent, "Duct", Vector3.new(0.2, 1.6, 2.0), Vector3.new(x, top + 0.8, 4.5), DUCT, {Material = Enum.Material.Metal})
	end
	part(vent, "DuctCap", Vector3.new(2.6, 0.2, 2.6), Vector3.new(-5, top + 1.7, 4.5), DUCT, {Material = Enum.Material.Metal})
	part(vent, "DuctRun", Vector3.new(1.8, 1.2, 5.6), Vector3.new(-5, top + 0.7, 8.6), DUCT, {Material = Enum.Material.Metal})
	deco(vent, "DuctDark", Vector3.new(1.9, 0.05, 1.9), Vector3.new(-5, top + 1.55, 4.5), Color3.fromRGB(5, 5, 6), {CastShadow = false})
	entryMarker(vent, "Outside", Vector3.new(-5, top + 1, 4.5))
	entryMarker(vent, "Inside", Vector3.new(-5, 0.5, 4.5))
end

-- La ventanilla de siempre: sin piezas nuevas (usa la cortina y los barrotes)
do
	local front = model(entries, "FrontShutter")
	entryMarker(front, "Outside", Vector3.new(0, 0.5, -10.4))
	entryMarker(front, "Inside", Vector3.new(0, 0.5, -4.3))
end
end

-- (La tienda se queda en 40 x 28: interior x -20 a 20, z -7.5 a 20.5. Ya no se agranda.)
do
---------------------------------------------------------------------
-- Estante largo contra la pared del fondo (z 18.9 a 20.5): cuatro secciones de 6.7 studs, cada una con su letrero pegado a la pared.
-- La puerta de servicio ocupa x 12 a 17, asi que el estante va de x -16.9 a 9.9 (a la izquierda queda el congelador).
-- Los tablones y postes NO chocan (el Humanoid trepa lo que parece escalera): choca una sola caja lisa, "ShelfCollider".
---------------------------------------------------------------------
local BZ = 19.7 -- centro del estante del fondo (la pared mira desde z 20.5)
local PLANK_Y = {2.2, 4.4, 6.6}
local SX0, SX1 = -16.9, 9.9
local SEC_W = (SX1 - SX0) / 4
local SEC = {} -- centro de cada seccion
for i = 1, 4 do
	SEC[i] = SX0 + SEC_W * (i - 0.5)
end
local shelves = model(store, "Shelves")
local SH_LEN = SX1 - SX0
local SH_MID = (SX0 + SX1) / 2
part(shelves, "ShelfLow", Vector3.new(SH_LEN, 0.3, 1.6), Vector3.new(SH_MID, PLANK_Y[1], BZ), SHELF, {Material = Enum.Material.Metal})
part(shelves, "ShelfMid", Vector3.new(SH_LEN, 0.3, 1.6), Vector3.new(SH_MID, PLANK_Y[2], BZ), SHELF, {Material = Enum.Material.Metal})
-- La de arriba va en tres tramos: la anomalia de la repisa (AnomalyService.ShelfTilt) vuelca "ShelfTop"
part(shelves, "ShelfTopL", Vector3.new(SEC_W, 0.3, 1.6), Vector3.new(SEC[1], PLANK_Y[3], BZ), SHELF, {Material = Enum.Material.Metal})
part(shelves, "ShelfTop", Vector3.new(SEC_W * 2, 0.3, 1.6), Vector3.new((SEC[2] + SEC[3]) / 2, PLANK_Y[3], BZ), SHELF, {Material = Enum.Material.Metal})
part(shelves, "ShelfTopR", Vector3.new(SEC_W, 0.3, 1.6), Vector3.new(SEC[4], PLANK_Y[3], BZ), SHELF, {Material = Enum.Material.Metal})
for i = 0, 4 do
	part(shelves, "Upright" .. (i + 1), Vector3.new(0.22, 7.3, 1.6), Vector3.new(SX0 + SEC_W * i, 3.65, BZ), Color3.fromRGB(70, 74, 80), {Material = Enum.Material.Metal})
end
for i, x in ipairs(SEC) do
	dslab(shelves, "ShelfBrace" .. i, x - SEC_W / 2 + 0.2, x + SEC_W / 2 - 0.2, 0.15, 0.55, BZ - 0.78, BZ + 0.78, Color3.fromRGB(46, 48, 52), {Material = Enum.Material.Metal})
end
deco(shelves, "BackPanel", Vector3.new(SH_LEN, 7.3, 0.1), Vector3.new(SH_MID, 3.8, 20.43), Color3.fromRGB(58, 60, 64), {Material = Enum.Material.DiamondPlate})
-- Canto redondo en las dos repisas de abajo (la de arriba se cae en una anomalia: va sin adorno)
for i = 1, 2 do
	deco(shelves, "ShelfNose" .. i, Vector3.new(SH_LEN, 0.3, 0.3), Vector3.new(SH_MID, PLANK_Y[i], BZ - 0.82), Color3.fromRGB(150, 154, 160),
		{Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal})
end
shelfUnit(shelves, Vector3.new(SH_LEN, 7.4, 1.6), Vector3.new(SH_MID, 3.7, BZ))

-- Letreros de seccion (carton) pegados a la pared, arriba de las cajas (no cuelgan: no estorban la vista)
local SECTIONS = {
	{"SignDrinks", "DRINKS", SEC[1], Color3.fromRGB(30, 78, 140)},
	{"SignBread", "BREAD & SWEETS", SEC[2], Color3.fromRGB(165, 105, 28)},
	{"SignSnacks", "SNACKS", SEC[3], Color3.fromRGB(155, 35, 30)},
	{"SignPantry", "PANTRY", SEC[4], Color3.fromRGB(52, 110, 60)},
}
for _, s in ipairs(SECTIONS) do
	shopSign(shelves, s[1], facing(Vector3.new(s[3], 9.5, 20.42), TO_SHOP), 5.6, 1.35, s[2], s[4], true)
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

local TO_COOLER_DOOR = Vector3.new(-1, 0, 0) -- anaquel del cuarto frio: el frente mira hacia la puerta (-X)
local LOW, MID = PLANK_Y[1] + 0.15, PLANK_Y[2] + 0.15
local SW = SEC_W - 0.7 -- ancho de lo que cabe en una seccion
local SLOTS = {
	{Id = "BubbleSoda", Name = "Bubble Soda", Price = "$1.99", Surface = Vector3.new(SEC[1], LOW, BZ), Front = TO_SHOP, Width = SW, Depth = 1.5, TagZ = 1.0,
		Unit = Vector3.new(0.5, 1.0, 0.5), Across = 6, Rows = 2, Stack = 1},
	{Id = "Bread", Name = "White Bread", Price = "$2.99", Surface = Vector3.new(SEC[2], LOW, BZ), Front = TO_SHOP, Width = SW, Depth = 1.5, TagZ = 1.0,
		Unit = Vector3.new(1.2, 0.62, 0.56), Across = 4, Rows = 2, Stack = 1},
	{Id = "Donuts", Name = "Donuts", Price = "$1.50", Surface = Vector3.new(SEC[2], MID, BZ), Front = TO_SHOP, Width = SW, Depth = 1.5, TagZ = 1.0,
		Unit = Vector3.new(1.1, 0.8, 0.45), Across = 4, Rows = 2, Stack = 1},
	{Id = "CrunchyChips", Name = "Crunchy Chips", Price = "$2.49", Surface = Vector3.new(SEC[3], LOW, BZ), Front = TO_SHOP, Width = SW, Depth = 1.5, TagZ = 1.0,
		Unit = Vector3.new(0.75, 1.0, 0.72), Across = 6, Rows = 2, Stack = 1},
	{Id = "Cookies", Name = "Choco Cookies", Price = "$3.49", Surface = Vector3.new(SEC[3], MID, BZ), Front = TO_SHOP, Width = SW, Depth = 1.5, TagZ = 1.0,
		Unit = Vector3.new(0.95, 0.65, 0.4), Across = 4, Rows = 2, Stack = 2},
	{Id = "PeanutButter", Name = "Peanut Butter", Price = "$3.75", Surface = Vector3.new(SEC[4], LOW, BZ), Front = TO_SHOP, Width = SW, Depth = 1.5, TagZ = 1.0,
		Unit = Vector3.new(0.55, 0.8, 0.55), Across = 6, Rows = 2, Stack = 1},
	-- Cuarto frio (puerta en x 20.5): leche y huevos en el anaquel de la pared del fondo (x 32.7), jugo y pizza en el del costado (z 19.8)
	{Id = "Milk", Name = "Milk", Price = "$2.50", Surface = Vector3.new(32.7, 2.7, 14.4), Front = TO_COOLER_DOOR, Width = 2.8, Depth = 1.5, TagZ = 0.9,
		Unit = Vector3.new(0.5, 1.2, 0.5), Across = 4, Rows = 2, Stack = 1},
	{Id = "Eggs", Name = "Eggs", Price = "$3.00", Surface = Vector3.new(32.7, 2.7, 17.4), Front = TO_COOLER_DOOR, Width = 2.6, Depth = 1.5, TagZ = 0.9,
		Unit = Vector3.new(0.85, 0.8, 0.75), Across = 3, Rows = 2, Stack = 1},
	{Id = "OrangeJuice", Name = "Orange Juice", Price = "$3.25", Surface = Vector3.new(25.4, 2.7, 19.8), Front = TO_SHOP, Width = 2.8, Depth = 1.3, TagZ = 0.8,
		Unit = Vector3.new(0.5, 1.2, 0.5), Across = 4, Rows = 2, Stack = 1},
	{Id = "FrozenPizza", Name = "Frozen Pizza", Price = "$6.99", Surface = Vector3.new(29.1, 2.7, 19.8), Front = TO_SHOP, Width = 2.6, Depth = 1.3, TagZ = 0.8,
		Unit = Vector3.new(1.05, 1.05, 0.2), Across = 2, Rows = 4, Stack = 1},
	-- Bodega (anaquel contra la pared del fondo, x -31.7 a -23.3)
	{Id = "Soup", Name = "Tomato Soup", Price = "$1.79", Surface = Vector3.new(-29.6, 2.7, 19.9), Front = TO_SHOP, Width = 3.2, Depth = 1.1, TagZ = 0.7,
		Unit = Vector3.new(0.42, 0.55, 0.42), Across = 6, Rows = 2, Stack = 2},
	{Id = "Coffee", Name = "Morning Coffee", Price = "$6.99", Surface = Vector3.new(-25.4, 2.7, 19.9), Front = TO_SHOP, Width = 3.2, Depth = 1.1, TagZ = 0.7,
		Unit = Vector3.new(0.6, 1.0, 0.5), Across = 4, Rows = 2, Stack = 1},
	{Id = "ToiletPaper", Name = "Toilet Paper", Price = "$4.50", Surface = Vector3.new(-27.5, 1.1, 19.9), Front = TO_SHOP, Width = 7.0, Depth = 1.1, TagZ = 0.7,
		Unit = Vector3.new(1.2, 1.15, 0.65), Across = 5, Rows = 1, Stack = 1},
}

-- Modelos viejos que ya no se usan (pesados, en blanco o sin etiqueta): manda <Id>R9 y, si no, las piezas propias
local REPLACED = {Cookies = true, Donuts = true, CrunchyChips = true, Soup = true, Milk = true, BubbleSoda = true, Coffee = true, Bread = true}

-- Etiqueta de precio: tarjeta de carton con su sombra, nombre en franja roja y precio grande
local function priceTag(name, price, cf)
	local id = string.gsub(name, " ", "")
	piece(priceTags, "TagShadow" .. id, Vector3.new(2.1, 0.8, 0.02), cf * CFrame.new(0.07, -0.07, 0.035), Color3.fromRGB(14, 11, 9), {Transparency = 0.5})
	local card = piece(priceTags, "Tag" .. id, Vector3.new(2.1, 0.8, 0.05), cf, Color3.fromRGB(232, 208, 160), {Material = Enum.Material.Cardboard})
	local g = frontGui(card, 80, 0.45)
	set(g, "Brightness", 1.1)
	guiFrame(g, "Band", UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.4), Color3.fromRGB(170, 36, 32))
	guiLabel(g, "Name", string.upper(name), UDim2.fromScale(0.04, 0.03), UDim2.fromScale(0.92, 0.34), Color3.fromRGB(255, 244, 222), TAG_FONT)
	guiLabel(g, "Price", price, UDim2.fromScale(0.08, 0.43), UDim2.fromScale(0.84, 0.55), Color3.fromRGB(34, 24, 16), SIGN_FONT)
end

local function fillSlot(container, s, build, template)
	local slotCF = facing(s.Surface, s.Front)
	local stepX = s.Width / s.Across
	local stepZ = if s.Rows > 1 then (s.Depth - s.Unit.Z) / (s.Rows - 1) else 0
	for r = 1, s.Rows do
		for i = 1, s.Across do
			for k = 1, s.Stack do
				-- Un poco de desorden: cada unidad queda apenas movida y girada
				local cf = slotCF * CFrame.new((i - (s.Across + 1) / 2) * stepX + (rnd() - 0.5) * 0.06, (k - 1) * s.Unit.Y, -s.Depth / 2 + s.Unit.Z / 2 + (r - 1) * stepZ)
					* CFrame.Angles(0, (rnd() - 0.5) * 0.14, 0)
				local unit = Instance.new("Model")
				unit.Name = "Unit"
				unit.Parent = container
				if template then
					placeAsset(template, unit, s.Unit, cf)
				else
					build(unit, cf, r == 1)
				end
				-- Sombra solo en la fila de enfrente
				for _, p in ipairs(unit:GetDescendants()) do
					if p:IsA("BasePart") then
						p.CastShadow = r == 1 and p.Size.Magnitude >= 0.5
					end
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
	local template = assetProducts and (assetProducts:FindFirstChild(s.Id .. "R9") or (not REPLACED[s.Id] and assetProducts:FindFirstChild(s.Id)) or nil)
	fillSlot(visual, s, PRODUCT[s.Id], template)
	if not template then
		calm(visual)
	end
	priceTag(s.Name, s.Price, facing((slotCF * CFrame.new(0, -0.42, -s.TagZ)).Position, s.Front))
end

-- Mercaderia de relleno (solo adorno): agua en la seccion de bebidas, mermelada en la despensa y cajas arriba.
-- Las "TopBox" caen al piso cuando la anomalia de la repisa las tira (AnomalyService.ShelfTilt).
local stock = folder(store, "Stock")
fillSlot(stock, {Surface = Vector3.new(SEC[1], MID, BZ), Front = TO_SHOP, Width = SW, Depth = 1.5, Unit = Vector3.new(0.5, 1.25, 0.5), Across = 6, Rows = 2, Stack = 1}, PRODUCT.Water, nil)
fillSlot(stock, {Surface = Vector3.new(SEC[4], MID, BZ), Front = TO_SHOP, Width = SW, Depth = 1.5, Unit = Vector3.new(0.45, 0.6, 0.45), Across = 6, Rows = 2, Stack = 1}, PRODUCT.Jam, nil)
calm(stock)
for i = 1, 11 do
	local x = SX0 + 1.2 + (i - 1) * 2.4
	local w, h = 1.5 + (i % 3) * 0.3, 0.9 + (i % 2) * 0.35
	cardBox(stock, "TopBox" .. i, i, Vector3.new(w, h, 1.1), Vector3.new(x, PLANK_Y[3] + 0.15 + h / 2, BZ + 0.1), TO_SHOP)
end

---------------------------------------------------------------------
-- Dos gondolas en el piso de venta (z 2.6 a 11.7, x -10 y -0.4). A su derecha queda una plaza abierta hasta el refri y delante de la oficina. Entre ellas, contra las paredes y delante del estante del fondo
-- quedan pasillos de 7.5 studs o mas, y se puede dar la vuelta a toda la tienda.
-- Todo lo de adentro es relleno de adorno: nada se puede agarrar ni se llama como un producto vendible.
-- Ninguna pieza choca salvo "ShelfCollider" (una caja lisa); "Collision" es solo la medida que lee SmilerService.
---------------------------------------------------------------------
local gondolas = folder(store, "Gondolas")
-- Colores de empaque apagados (calm() los baja otro poco)
local PACK = {
	Color3.fromRGB(176, 70, 62), Color3.fromRGB(200, 164, 80), Color3.fromRGB(70, 104, 150), Color3.fromRGB(92, 130, 88),
	Color3.fromRGB(214, 210, 198), Color3.fromRGB(116, 88, 130), Color3.fromRGB(190, 120, 70), Color3.fromRGB(70, 124, 128),
}
local PALE_PACK = {Color3.fromRGB(226, 222, 206), Color3.fromRGB(226, 200, 140), Color3.fromRGB(190, 206, 220)}
local function vary(h)
	return h * (0.9 + rnd() * 0.2)
end

-- Cada funcion pone un tipo de mercaderia en una repisa: pos = base del centro de la unidad, s = hacia donde mira (+1 o -1 en X)
-- Cuerpo y etiqueta (una pieza delgada, mas barata que un SurfaceGui), de plastico, con un poco de variacion de tamano.
local CREAM = Color3.fromRGB(232, 224, 200)
-- Etiqueta en la cara que da al pasillo; half = medio fondo del empaque en X
local function tagOn(parent, pos, s, half, y, h, w)
	piece(parent, "PackLabel", Vector3.new(0.02, h, w), CFrame.new(pos + Vector3.new(s * (half + 0.012), y, 0)), CREAM)
end
-- Faja alrededor de una lata o botella
local function ring(parent, pos, d, y, h)
	standing(parent, "PackLabel", h, d + 0.02, CFrame.new(pos + Vector3.new(0, y, 0)), CREAM)
end

local FILL = {}
FILL.Cereal = {Step = 1.15, Build = function(parent, pos, s)
	local h, w = vary(1.25), vary(0.8)
	piece(parent, "Cereal", Vector3.new(0.5, h, w), CFrame.new(pos + Vector3.new(0, h / 2, 0)), rndPick(PACK), {Material = Enum.Material.Plastic})
	tagOn(parent, pos, s, 0.25, h * 0.6, h * 0.34, w * 0.76)
end}
FILL.Cans = {Step = 1.0, Build = function(parent, pos, s)
	local d, h = vary(0.7), vary(0.8)
	standing(parent, "CanGood", h, d, CFrame.new(pos + Vector3.new(0, h / 2, 0)), rndPick(PACK), {Material = Enum.Material.SmoothPlastic})
	ring(parent, pos, d, h * 0.5, h * 0.45)
end}
FILL.Snacks = {Step = 1.05, Build = function(parent, pos, s)
	local h, w = vary(0.95), vary(0.72)
	piece(parent, "SnackBox", Vector3.new(0.4, h, w), CFrame.new(pos + Vector3.new(0, h / 2, 0)), rndPick(PACK), {Material = Enum.Material.Plastic})
	tagOn(parent, pos, s, 0.2, h * 0.55, h * 0.36, w * 0.7)
end}
FILL.Bottles = {Step = 0.95, Build = function(parent, pos, s)
	local h, d = vary(1.15), vary(0.52)
	standing(parent, "JarBottle", h, d, CFrame.new(pos + Vector3.new(0, h / 2, 0)), rndPick({Color3.fromRGB(170, 100, 56), Color3.fromRGB(86, 130, 82), Color3.fromRGB(184, 160, 80), Color3.fromRGB(120, 70, 60)}), {Material = Enum.Material.SmoothPlastic})
	ring(parent, pos, d, h * 0.45, h * 0.3)
end}
FILL.Clean = {Step = 1.0, Build = function(parent, pos, s)
	local c = rndPick({Color3.fromRGB(70, 110, 160), Color3.fromRGB(80, 140, 100), Color3.fromRGB(200, 180, 90), Color3.fromRGB(214, 214, 210)})
	if rnd() < 0.5 then
		local h = vary(1.1)
		piece(parent, "JugClean", Vector3.new(0.55, h, vary(0.7)), CFrame.new(pos + Vector3.new(0, h / 2, 0)), c, {Material = Enum.Material.Plastic})
		tagOn(parent, pos, s, 0.275, h * 0.45, h * 0.3, 0.44)
	else
		local h = vary(1.0)
		standing(parent, "SprayBottle", h, 0.38, CFrame.new(pos + Vector3.new(0, h / 2, 0)), c, {Material = Enum.Material.SmoothPlastic})
		ring(parent, pos, 0.38, h * 0.4, h * 0.3)
	end
end}
FILL.Pasta = {Step = 0.62, Build = function(parent, pos, s)
	local h = vary(1.05)
	piece(parent, "PastaBox", Vector3.new(0.34, h, 0.6), CFrame.new(pos + Vector3.new(0, h / 2, 0)), rndPick({Color3.fromRGB(70, 100, 150), Color3.fromRGB(176, 80, 60), Color3.fromRGB(206, 170, 90), Color3.fromRGB(96, 130, 90)}), {Material = Enum.Material.Plastic})
	tagOn(parent, pos, s, 0.17, h * 0.62, h * 0.26, 0.44)
end}
FILL.Juice = {Step = 0.62, Build = function(parent, pos, s)
	local h = vary(1.05)
	piece(parent, "JuiceCarton", Vector3.new(0.5, h, 0.5), CFrame.new(pos + Vector3.new(0, h / 2, 0)), rndPick({Color3.fromRGB(206, 140, 60), Color3.fromRGB(160, 70, 84), Color3.fromRGB(110, 84, 140), Color3.fromRGB(120, 154, 90), Color3.fromRGB(214, 196, 110)}), {Material = Enum.Material.Plastic})
	tagOn(parent, pos, s, 0.25, h * 0.55, h * 0.32, 0.34)
end}
FILL.Soap = {Step = 0.62, Build = function(parent, pos, s)
	local h = vary(1.0)
	standing(parent, "SoapBottle", h, 0.46, CFrame.new(pos + Vector3.new(0, h / 2, 0)), rndPick({Color3.fromRGB(130, 170, 200), Color3.fromRGB(200, 150, 170), Color3.fromRGB(150, 184, 150), Color3.fromRGB(220, 220, 214), Color3.fromRGB(214, 190, 120)}), {Material = Enum.Material.SmoothPlastic})
	ring(parent, pos, 0.46, h * 0.4, h * 0.3)
end}

-- Mercaderia con empaque impreso (Assets.Shop11): {modelos, alto, filas de fondo}. Va en grupos de 3 o 4 iguales, como en
-- un super. Sin los modelos se usan las piezas de FILL.
local PRINTED = {
	Pasta = {Names = {"PastaBlue", "PastaRed"}, Height = 1.12, Rows = 2},
	Cans = {Names = {"CanTomato", "CanPeas", "CanCorn"}, Height = 0.86, Rows = 1},
	Snacks = {Names = {"Cereal", "Crackers"}, Height = 1.18, Rows = 1},
	Juice = {Names = {"JuiceGrape", "JuiceApple"}, Height = 1.16, Rows = 2},
}
local function printedRow(parent, kind, cx, s, y, z0, z1, level)
	local def = PRINTED[kind]
	if not def or not shop11 then
		return false
	end
	local names = {}
	for _, n in ipairs(def.Names) do
		if shop11:FindFirstChild(n) then
			table.insert(names, n)
		end
	end
	if #names == 0 then
		return false
	end
	local z, pickAt, left = z0 + 0.12, level, 0
	while z < z1 - 0.3 do
		if left == 0 then
			pickAt += 1
			left = 3 + math.floor(rnd() * 2)
		end
		left -= 1
		local name = names[(pickAt - 1) % #names + 1]
		local size = sizeFor(name, def.Height)
		if z + size.X > z1 - 0.08 then
			break
		end
		-- De vez en cuando falta uno (se vendio)
		if rnd() < 0.94 then
			for row = 1, def.Rows do
				if row == 1 or rnd() < 0.8 then
					local x = cx + s * (1.1 - size.Z / 2 - (row - 1) * (size.Z + 0.03) - rnd() * 0.05)
					local at = Vector3.new(x, y + size.Y / 2, z + size.X / 2)
					local unit = mesh11(parent, name, kind .. "Pack", size, CFrame.lookAt(at, at + Vector3.new(s, 0, 0)) * CFrame.Angles(0, (rnd() - 0.5) * 0.12, 0))
					unit.CastShadow = row == 1
				end
			end
		end
		z += size.X + 0.04 + rnd() * 0.05
	end
	return true
end

local GONDOLA_LEVELS = {0.75, 2.15, 3.55}
local function lastOf(parent, name)
	local found = nil
	for _, d in ipairs(parent:GetChildren()) do
		if d.Name == name then
			found = d
		end
	end
	return found
end
local function gondola(index, cx, z0, z1, leftKind, rightKind)
	local g = model(gondolas, "Gondola" .. index)
	local len = z1 - z0
	local mid = (z0 + z1) / 2
	-- Medida para SmilerService (calles entre gondolas): no choca ni se puede tocar
	part(g, "Collision", Vector3.new(2.4, 5.2, len), Vector3.new(cx, 2.6, mid), Color3.new(1, 1, 1), {Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false})
	-- El unico choque: una caja lisa (los tablones y los postes no chocan, asi nadie los trepa)
	part(g, "ShelfCollider", Vector3.new(2.4, 5.4, len), Vector3.new(cx, 2.7, mid), Color3.new(1, 1, 1), {Transparency = 1, CanCollide = true, CanQuery = false, CanTouch = false, CastShadow = false})
	dslab(g, "Kick", cx - 1.2, cx + 1.2, 0, 0.5, z0, z1, Color3.fromRGB(40, 42, 46), {Material = Enum.Material.Metal})
	dslab(g, "BackPanel", cx - 0.07, cx + 0.07, 0.5, 5.2, z0, z1, Color3.fromRGB(120, 124, 128), {Material = Enum.Material.Metal})
	for _, s in ipairs({-1, 1}) do
		local kind = if s < 0 then leftKind else rightKind
		for k = 0, 3 do
			dslab(g, "Post", cx + s * 1.2 - 0.06, cx + s * 1.2 + 0.06, 0.5, 5.2, z0 + k * len / 3 - 0.06, z0 + k * len / 3 + 0.06, Color3.fromRGB(70, 74, 80), {Material = Enum.Material.Metal})
		end
		dslab(g, "TopRail", cx + s * 1.2 - 0.06, cx + s * 1.2 + 0.06, 5.1, 5.25, z0, z1, Color3.fromRGB(70, 74, 80), {Material = Enum.Material.Metal})
		local fill = FILL[kind]
		for level, y in ipairs(GONDOLA_LEVELS) do
			local x0, x1 = if s < 0 then cx - 1.2 else cx + 0.07, if s < 0 then cx - 0.07 else cx + 1.2
			dslab(g, "Plank", x0, x1, y - 0.1, y, z0, z1, SHELF, {Material = Enum.Material.Metal})
			local lipX = cx + s * 1.17
			dslab(g, "PriceRail", lipX - 0.03, lipX + 0.03, y - 0.14, y + 0.03, z0, z1, Color3.fromRGB(196, 190, 172), {Material = Enum.Material.Plastic})
			-- Precios en el riel: una tarjetita cada tanto (una sola pieza con todas las etiquetas)
			local tags = Instance.new("SurfaceGui")
			tags.Face = if s > 0 then Enum.NormalId.Right else Enum.NormalId.Left
			tags.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			tags.PixelsPerStud = 90
			set(tags, "LightInfluence", 1)
			set(tags, "MaxDistance", 45)
			tags.Name = "PriceTags"
			tags.Parent = lastOf(g, "PriceRail")
			for k = 0, 7 do
				local card = guiFrame(tags, "Card", UDim2.fromScale(0.03 + k * 0.122, 0.08), UDim2.fromScale(0.075, 0.84), if (k + level) % 4 == 0 then Color3.fromRGB(236, 196, 70) else Color3.fromRGB(244, 240, 228))
				guiLabel(card, "Price", string.format("$%d.%s", 1 + (k * 3 + level) % 5, ({"49", "79", "99", "25"})[(k + level) % 4 + 1]), UDim2.fromScale(0.05, 0), UDim2.fromScale(0.9, 1), Color3.fromRGB(150, 30, 26), TAG_FONT)
			end
			local z = if printedRow(g, kind, cx, s, y, z0, z1, level) then z1 else z0 + 0.45
			while z < z1 - 0.4 do
				if rnd() < 0.92 then
					fill.Build(g, Vector3.new(cx + s * 0.62, y, z), s)
				end
				z += fill.Step * 1.12
			end
		end
	end
	-- Tapas redondas en las cuatro esquinas y remate arriba: el mueble no se ve como una caja
	for _, z in ipairs({z0, z1}) do
		for _, s in ipairs({-1, 1}) do
			deco(g, "Corner", Vector3.new(4.8, 0.22, 0.22), Vector3.new(cx + s * 1.2, 2.8, z), Color3.fromRGB(96, 100, 108),
				{CFrame = CFrame.new(cx + s * 1.2, 2.8, z) * CFrame.Angles(0, 0, math.rad(90)), Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal})
		end
		deco(g, "EndCap", Vector3.new(2.4, 0.22, 0.22), Vector3.new(cx, 5.2, z), Color3.fromRGB(96, 100, 108), {Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal})
	end
	calm(g)
	return g
end

local AISLES = {
	-- {x, z0, z1, izquierda, derecha, letrero, color}
	{-10.0, 2.6, 11.7, "Pasta", "Cans", "PASTA & CANNED", Color3.fromRGB(140, 44, 38)},
	{-0.4, 2.6, 11.7, "Snacks", "Juice", "SNACKS & JUICE", Color3.fromRGB(150, 84, 34)},
}
for i, a in ipairs(AISLES) do
	gondola(i, a[1], a[2], a[3], a[4], a[5])
	-- Un solo letrero por pasillo, con texto por los dos lados y pegado al techo (no tapa la vista)
	local mid = (a[2] + a[3]) / 2
	for _, d in ipairs({-1, 1}) do
		local pos = Vector3.new(a[1], 10.6, mid + d * 0.05)
		shopSign(gondolas, "AisleSign" .. i, facing(pos, Vector3.new(0, 0, d)), 3.8, 1.2, a[6], a[7], false)
	end
	for _, dx in ipairs({-1.5, 1.5}) do
		deco(gondolas, "AisleWire", Vector3.new(0.04, 1.0, 0.04), Vector3.new(a[1] + dx, 11.6, mid), Color3.fromRGB(20, 20, 20))
	end
end

---------------------------------------------------------------------
-- Luces del piso de venta (fluorescentes sin sombra: el juego corre en celulares)
---------------------------------------------------------------------
for i, x in ipairs({-12, -2, 7}) do
	-- Tubo sobre las repisas del fondo para leer las etiquetas
	fixture("ShelfTube" .. i, Vector3.new(x, 11.55, 18.3), 6)
end
fixture("AisleLightC", Vector3.new(-4.0, 11.65, 15.3), 5)
fixture("AisleLightD", Vector3.new(4.4, 11.65, 15.3), 5)
-- La luz de afuera de la ventanilla queda debajo del toldo nuevo
do
	local wl = lights:FindFirstChild("WindowLight")
	if wl then
		wl.CFrame = CFrame.new(0, 8.25, -9.9)
	end
end
end
do
---------------------------------------------------------------------
-- La calle: mojada, con niebla, llovizna y casi todo apagado
---------------------------------------------------------------------
local street = model(workspace, "Street")
local road = part(street, "Road", Vector3.new(220, 1, 40), Vector3.new(0, -0.7, -30), Color3.fromRGB(28, 29, 33), {Material = Enum.Material.Asphalt})
road.Reflectance = 0.12
local sidewalk = part(street, "Sidewalk", Vector3.new(220, 0.4, 6), Vector3.new(0, 0, -11.5), Color3.fromRGB(88, 88, 92), {Material = Enum.Material.Concrete})
sidewalk.Reflectance = 0.04
part(street, "Curb", Vector3.new(220, 0.5, 0.4), Vector3.new(0, -0.05, -14.6), Color3.fromRGB(110, 110, 112), {Material = Enum.Material.Concrete})
part(street, "SidewalkBack", Vector3.new(220, 0.4, 62), Vector3.new(0, -0.3, 23), Color3.fromRGB(45, 55, 40), {Material = Enum.Material.Grass})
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
sl.Range = 28
sl.Angle = 100
sl.Brightness = 2.5
sl.Color = Color3.fromRGB(255, 180, 92) -- #FFB45C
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

---------------------------------------------------------------------
-- Fachada: ladrillo con zocalo de piedra, toldo de rayas, letrero de neon, vitrinas con ofertas, luces de Navidad medio
-- fundidas, banqueta con juntas, poste, buzon, hidrante, bote de basura, auto viejo y los edificios de los lados.
-- Todo es adorno (no choca). El letrero "Sign" vive en Store y "OpenSign" en Street: otros scripts los parpadean.
---------------------------------------------------------------------
local assetRoot = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
-- Modelo real de la Creator Store (Assets.Lobby o Assets.Props) puesto en el suelo y escalado a una altura; nil si no hay
local function streetAsset(name, parent, cf, height)
	if BROKEN[name] then
		return nil
	end
	local src = nil
	for _, folderName in ipairs({"Lobby", "Props"}) do
		local f = assetRoot and assetRoot:FindFirstChild(folderName)
		local s = f and f:FindFirstChild(name)
		if s and (s:IsA("Model") or s:IsA("BasePart")) then
			src = s
			break
		end
	end
	if not src then
		return nil
	end
	local ok, m = pcall(function()
		local clone = src:Clone()
		if clone:IsA("BasePart") then
			local wrap = Instance.new("Model")
			clone.Parent = wrap
			clone = wrap
		end
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				if d.Size.Magnitude < 3 then
					d.CastShadow = false
				end
			end
		end
		local _, size = clone:GetBoundingBox()
		if size.Y > 0.01 then
			clone:ScaleTo(height / size.Y)
		end
		clone.Name = name
		clone.Parent = parent
		local bb, bs = clone:GetBoundingBox()
		clone:PivotTo(clone:GetPivot() + Vector3.new(cf.X - bb.X, cf.Y - (bb.Y - bs.Y / 2), cf.Z - bb.Z))
		return clone
	end)
	if not ok then
		warn("[BuildMap] modelo " .. name .. " fallo, se arman piezas: " .. tostring(m))
		return nil
	end
	return m
end

local F = model(street, "Facade")
local STONE = Color3.fromRGB(104, 100, 94)
local STONE2 = Color3.fromRGB(156, 148, 130)
local BRICKS = {Color3.fromRGB(122, 62, 46), Color3.fromRGB(110, 56, 42), Color3.fromRGB(134, 70, 50), Color3.fromRGB(118, 66, 52)}
local GRANITE = Enum.Material.Granite
local BRICKM = Enum.Material.Brick
local FZ = -8.5 -- cara de afuera de la pared del frente

-- Ladrillo a los dos lados de la ventanilla y encima (paneles de tono distinto para que no se vea parejo)
for i = 0, 3 do
	dslab(F, "Brick", -21 + i * 3.825, -21 + (i + 1) * 3.825, 1.7, 12, FZ - 0.22, FZ, BRICKS[i % 4 + 1], {Material = BRICKM})
	dslab(F, "Brick", 21 - (i + 1) * 3.825, 21 - i * 3.825, 1.7, 12, FZ - 0.22, FZ, BRICKS[(i + 2) % 4 + 1], {Material = BRICKM})
end
dslab(F, "BrickAbove", -5.7, 5.7, 7.8, 8.35, FZ - 0.22, FZ, BRICKS[2], {Material = BRICKM})
dslab(F, "BrickAbove", -5.7, 5.7, 8.9, 12, FZ - 0.22, FZ, BRICKS[3], {Material = BRICKM})
-- Zocalo de piedra, esquinas, marco y dintel de la ventanilla
for _, side in ipairs({-1, 1}) do
	local a, b = if side < 0 then -21.6 else 5.7, if side < 0 then -5.7 else 21.6
	dslab(F, "Plinth", a, b, 0, 1.75, FZ - 0.4, FZ, STONE, {Material = GRANITE})
	local ca, cb = if side < 0 then -21.6 else 20.4, if side < 0 then -20.4 else 21.6
	dslab(F, "Pilaster", ca, cb, 0, 12, FZ - 0.5, FZ, STONE, {Material = GRANITE})
	dslab(F, "WindowJamb", if side < 0 then -5.8 else 5.0, if side < 0 then -5.0 else 5.8, 1.75, 8.35, FZ - 0.36, FZ, STONE, {Material = GRANITE})
end
dslab(F, "BelowWindow", -5.8, 5.8, 0, 1.35, FZ - 0.36, FZ, STONE, {Material = GRANITE})
dslab(F, "Lintel", -6.2, 6.2, 8.35, 8.9, FZ - 0.4, FZ, STONE2, {Material = GRANITE})
-- Cornisa, friso y parapeto de arriba
dslab(F, "CorniceLow", -21.6, 21.6, 11.55, 12, FZ - 0.45, FZ, STONE2, {Material = GRANITE})
dslab(F, "Cornice", -21.8, 21.8, 12, 12.7, FZ - 0.8, FZ, STONE2, {Material = GRANITE})
dslab(F, "Parapet", -21, 21, 12.7, 14.4, FZ - 0.3, FZ + 0.3, BRICKS[1], {Material = BRICKM})
dslab(F, "Coping", -21.3, 21.3, 14.4, 14.7, FZ - 0.5, FZ + 0.5, STONE2, {Material = GRANITE})
-- Bajantes de agua en las esquinas
for _, x in ipairs({-21.1, 21.1}) do
	local pipe = deco(F, "Downspout", Vector3.new(12, 0.45, 0.45), Vector3.new(x, 6.2, FZ - 0.75), Color3.fromRGB(60, 62, 64), {Material = Enum.Material.Metal})
	pipe.CFrame = CFrame.new(x, 6.2, FZ - 0.75) * CFrame.Angles(0, 0, math.rad(90))
	pipe.Shape = Enum.PartType.Cylinder
end

-- Rotulo grande de neon (la pieza "Sign" va en Store; el neon parpadea apenas con FacadeNeon.client.lua)
local sign = part(store, "Sign", Vector3.new(19, 2.8, 0.45), Vector3.new(0, 10.55, FZ - 0.5), Color3.fromRGB(18, 22, 26), {Material = Enum.Material.Metal, CanCollide = false, CanQuery = false})
local signLabel, signGui = surfaceText(sign, Enum.NormalId.Front, "ALICE'S 24/7", Color3.fromRGB(18, 22, 26), Color3.fromRGB(255, 232, 188), SIGN_FONT)
set(signGui, "LightInfluence", 0)
set(signGui, "Brightness", 1.5)
signLabel.BackgroundTransparency = 1
signLabel.TextStrokeColor3 = Color3.fromRGB(255, 96, 70)
signLabel.TextStrokeTransparency = 0.25
local signPad = Instance.new("UIPadding")
signPad.PaddingLeft = UDim.new(0.04, 0)
signPad.PaddingRight = UDim.new(0.04, 0)
signPad.PaddingTop = UDim.new(0.1, 0)
signPad.PaddingBottom = UDim.new(0.1, 0)
signPad.Parent = signLabel
pointLight(sign, 22, 0.9, Color3.fromRGB(255, 170, 130), false)
-- Borde de neon rojo y brazos que lo sostienen
for _, o in ipairs({
	{Vector3.new(19.3, 0.14, 0.14), Vector3.new(0, 11.98, FZ - 0.78)}, {Vector3.new(19.3, 0.14, 0.14), Vector3.new(0, 9.12, FZ - 0.78)},
	{Vector3.new(0.14, 2.9, 0.14), Vector3.new(-9.6, 10.55, FZ - 0.78)}, {Vector3.new(0.14, 2.9, 0.14), Vector3.new(9.6, 10.55, FZ - 0.78)},
}) do
	deco(F, "SignNeon", o[1], o[2], Color3.fromRGB(255, 80, 64), {Material = Enum.Material.Neon, CastShadow = false})
end
for _, x in ipairs({-8, 8}) do
	deco(F, "SignArm", Vector3.new(0.2, 0.2, 0.6), Vector3.new(x, 10.55, FZ - 0.2), METAL, {Material = Enum.Material.Metal})
end

-- Toldo de lona a rayas sobre la ventanilla (cae hacia la calle) con flecos y un foco debajo
do
	local RED, CREAM = Color3.fromRGB(176, 40, 38), Color3.fromRGB(232, 222, 196)
	local ang = math.rad(-19.6)
	for i = 0, 13 do
		local x = -6.5 + i
		local c = if i % 2 == 0 then RED else CREAM
		local cf = CFrame.new(x, 8.5, FZ - 1.6) * CFrame.Angles(ang, 0, 0)
		local p = piece(F, if i == 7 then "Awning" else "AwningStripe", Vector3.new(1.0, 0.12, 3.0), cf, c, {Material = Enum.Material.Fabric})
		p.CastShadow = true
		piece(F, "Valance", Vector3.new(1.0, 0.6, 0.1), CFrame.new(x, 7.72, FZ - 3.05), c, {Material = Enum.Material.Fabric})
	end
	for _, x in ipairs({-7.1, 7.1}) do
		rod(F, "AwningArm", Vector3.new(x, 8.95, FZ - 0.3), Vector3.new(x, 7.95, FZ - 3.0), 0.12, METAL, {Material = Enum.Material.Metal})
	end
	-- Luces de Navidad del borde del toldo: la mitad fundidas
	local COLORS = {Color3.fromRGB(255, 60, 50), Color3.fromRGB(70, 230, 90), Color3.fromRGB(80, 140, 255), Color3.fromRGB(255, 205, 60)}
	for i = 0, 14 do
		local dead = (i * 5 + 1) % 5 < 2
		piece(F, "XmasBulb", Vector3.new(0.2, 0.28, 0.2), CFrame.new(-7 + i, 7.3 - math.abs(math.sin(i * 0.5)) * 0.12, FZ - 3.1),
			if dead then Color3.fromRGB(64, 60, 54) else COLORS[i % 4 + 1], {Shape = Enum.PartType.Ball, Material = if dead then Enum.Material.Plastic else Enum.Material.Neon})
	end
	for _, x in ipairs({-5, 0, 5}) do
		local g = deco(F, "XmasGlow", Vector3.new(0.2, 0.2, 0.2), Vector3.new(x, 7.2, FZ - 3.2), Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
		pointLight(g, 7, 0.3, COLORS[(x + 5) % 4 + 1], false)
	end
end

-- Letrero de "abierto" que parpadea (a la derecha de la ventanilla). Lo parpadea AtmosphereController.
local openSign = part(street, "OpenSign", Vector3.new(3.4, 1.3, 0.2), Vector3.new(8.2, 5.5, FZ - 0.5), Color3.fromRGB(14, 10, 10), {Material = Enum.Material.Metal, CanCollide = false, CanQuery = false})
local openLabel, openGui = surfaceText(openSign, Enum.NormalId.Front, "OPEN 24H", Color3.fromRGB(14, 10, 10), Color3.fromRGB(255, 70, 62), SIGN_FONT)
set(openGui, "LightInfluence", 0)
openLabel.BackgroundTransparency = 1
openLabel.TextStrokeColor3 = Color3.fromRGB(255, 40, 30)
openLabel.TextStrokeTransparency = 0.5
pointLight(openSign, 9, 0.6, Color3.fromRGB(255, 70, 60), false)
for _, y in ipairs({4.8, 6.2}) do
	deco(F, "OpenNeon", Vector3.new(3.5, 0.08, 0.08), Vector3.new(8.2, y, FZ - 0.62), Color3.fromRGB(255, 60, 50), {Material = Enum.Material.Neon, CastShadow = false})
end

-- Vitrinas con carteles de ofertas (a los lados): vidrio oscuro con marco y repisa de piedra
local function vitrina(cx, w, posters)
	dslab(F, "ShopFrame", cx - w / 2 - 0.5, cx + w / 2 + 0.5, 2.3, 8.2, FZ - 0.46, FZ - 0.22, STONE, {Material = GRANITE})
	dslab(F, "ShopBack", cx - w / 2, cx + w / 2, 2.8, 7.7, FZ - 0.5, FZ - 0.46, Color3.fromRGB(20, 18, 17))
	local glass = dslab(F, "ShopGlass", cx - w / 2, cx + w / 2, 2.8, 7.7, FZ - 0.56, FZ - 0.5, Color3.fromRGB(150, 175, 190), {Material = Enum.Material.Glass, Transparency = 0.55})
	glass.Reflectance = 0.2
	dslab(F, "ShopSill", cx - w / 2 - 0.8, cx + w / 2 + 0.8, 2.0, 2.8, FZ - 0.9, FZ - 0.22, STONE2, {Material = GRANITE})
	for i, p in ipairs(posters) do
		local px = cx - w / 2 + (i - 0.5) * w / #posters
		local panel = textPanel(F, "ShopPoster", Vector3.new(w / #posters - 0.7, 3.6, 0.04), facing(Vector3.new(px, 5.2 + (i % 2) * 0.3, FZ - 0.6), Vector3.new(0, 0, -1)) * CFrame.Angles(0, 0, math.rad((i * 5) % 7 - 3)),
			p[2], p[3], p[1], SIGN_FONT, {LightInfluence = 0.3, Brightness = 1.2})
	end
end
vitrina(-14.2, 8.4, {
	{"2 FOR $5\nSODA", Color3.fromRGB(240, 220, 100), Color3.fromRGB(180, 30, 30)},
	{"ICE COLD\nDRINKS", Color3.fromRGB(30, 80, 150), Color3.fromRGB(240, 245, 250)},
	{"FRESH\nBREAD", Color3.fromRGB(235, 220, 190), Color3.fromRGB(110, 60, 30)},
})
vitrina(14.2, 8.4, {
	{"BIG\nSALE", Color3.fromRGB(190, 40, 40), Color3.fromRGB(255, 240, 200)},
	{"OPEN\nLATE", Color3.fromRGB(28, 60, 48), Color3.fromRGB(235, 220, 170)},
	{"HOT\nCOFFEE", Color3.fromRGB(70, 44, 30), Color3.fromRGB(240, 225, 190)},
})

-- Luces de Navidad a lo largo de la cornisa (la mitad fundidas) y dos lamparas que alumbran el letrero
do
	local COLORS = {Color3.fromRGB(255, 60, 50), Color3.fromRGB(70, 230, 90), Color3.fromRGB(80, 140, 255), Color3.fromRGB(255, 205, 60)}
	local n = 0
	for i = 0, 32 do
		local x = -21 + i * 1.3125
		if math.abs(x) > 10.2 then
			n += 1
			local dead = (n * 7 + 3) % 5 < 2
			piece(F, "XmasBulb", Vector3.new(0.2, 0.28, 0.2), CFrame.new(x, 11.3 - math.abs(math.sin(n * 0.8)) * 0.15, FZ - 0.75),
				if dead then Color3.fromRGB(64, 60, 54) else COLORS[n % 4 + 1], {Shape = Enum.PartType.Ball, Material = if dead then Enum.Material.Plastic else Enum.Material.Neon})
		end
	end
	rod(F, "XmasWire", Vector3.new(-21, 11.45, FZ - 0.75), Vector3.new(-10.3, 11.45, FZ - 0.75), 0.03, Color3.fromRGB(20, 40, 24))
	rod(F, "XmasWire", Vector3.new(10.3, 11.45, FZ - 0.75), Vector3.new(21, 11.45, FZ - 0.75), 0.03, Color3.fromRGB(20, 40, 24))
	for _, x in ipairs({-16, 16}) do
		local g = deco(F, "XmasGlow", Vector3.new(0.2, 0.2, 0.2), Vector3.new(x, 11.0, FZ - 1), Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
		pointLight(g, 8, 0.3, COLORS[(x + 20) % 4 + 1], false)
	end
	for _, x in ipairs({-6, 6}) do
		rod(F, "GooseArm", Vector3.new(x, 12.5, FZ - 0.5), Vector3.new(x, 12.5, FZ - 1.6), 0.1, Color3.fromRGB(34, 36, 38), {Material = Enum.Material.Metal})
		piece(F, "GooseShade", Vector3.new(0.9, 0.35, 0.7), CFrame.new(x, 12.35, FZ - 1.9), Color3.fromRGB(34, 36, 38), {Material = Enum.Material.Metal})
		local bulb = deco(F, "GooseBulb", Vector3.new(0.3, 0.12, 0.3), Vector3.new(x, 12.14, FZ - 1.9), Color3.fromRGB(255, 226, 170), {Material = Enum.Material.Neon, CastShadow = false})
		local sl = Instance.new("SpotLight")
		sl.Face = Enum.NormalId.Bottom
		sl.Angle = 70
		sl.Range = 10
		sl.Brightness = 1.2
		sl.Color = Color3.fromRGB(255, 220, 170)
		sl.Shadows = false
		sl.Parent = bulb
	end
end

-- Cables de la luz: bajan del poste de la calle al techo y al medidor
do
	local WIRE = Color3.fromRGB(15, 15, 15)
	rod(F, "PowerDrop", Vector3.new(1.7, 16.7, -16.5), Vector3.new(-1, 14.2, FZ - 0.6), 0.05, WIRE)
	rod(F, "PowerDrop", Vector3.new(2.3, 16.7, -16.5), Vector3.new(4.5, 14.2, FZ - 0.6), 0.05, WIRE)
	rod(F, "PowerDrop", Vector3.new(2, 16.4, -16.5), Vector3.new(-19.6, 11.2, FZ - 0.5), 0.05, WIRE)
	rod(F, "Conduit", Vector3.new(-19.6, 11.2, FZ - 0.35), Vector3.new(-19.6, 3, FZ - 0.35), 0.18, Color3.fromRGB(110, 112, 114), {Material = Enum.Material.Metal})
	local meter = piece(F, "Meter", Vector3.new(0.9, 1.4, 0.5), CFrame.new(-19.6, 3.4, FZ - 0.5), Color3.fromRGB(150, 154, 158), {Material = Enum.Material.Metal})
	piece(F, "MeterGlass", Vector3.new(0.6, 0.6, 0.08), CFrame.new(-19.6, 3.6, FZ - 0.78), Color3.fromRGB(200, 220, 225), {Material = Enum.Material.Glass, Transparency = 0.4})
end

-- Azotea: unidades de aire, ducto y antena (se ven desde los planos altos de la cinematica)
do
	local GREY = Color3.fromRGB(120, 124, 126)
	for i, x in ipairs({-12, 8, 17}) do
		piece(F, "RoofUnit", Vector3.new(4, 2.2, 3.2), CFrame.new(x, H + ROOF_T + 1.1, 8 + i * 3), GREY, {Material = Enum.Material.Metal})
		standing(F, "RoofFan", 0.15, 2.2, CFrame.new(x, H + ROOF_T + 2.3, 8 + i * 3), Color3.fromRGB(40, 42, 44), {Material = Enum.Material.Metal})
	end
	standing(F, "RoofVent", 2.6, 0.9, CFrame.new(-18, H + ROOF_T + 1.3, 20), Color3.fromRGB(110, 112, 114), {Material = Enum.Material.Metal})
	standing(F, "RoofVentCap", 0.2, 1.4, CFrame.new(-18, H + ROOF_T + 2.7, 20), Color3.fromRGB(110, 112, 114), {Material = Enum.Material.Metal})
	rod(F, "Antenna", Vector3.new(18, H + ROOF_T, 4), Vector3.new(18, H + ROOF_T + 6, 4), 0.14, Color3.fromRGB(70, 72, 74), {Material = Enum.Material.Metal})
	for k = 0, 2 do
		piece(F, "AntennaBar", Vector3.new(0.1, 0.1, 2.6 - k * 0.5), CFrame.new(18, H + ROOF_T + 5.4 - k * 1.1, 4), Color3.fromRGB(70, 72, 74), {Material = Enum.Material.Metal})
	end
end

-- Banqueta: juntas, rejillas del desague y tapa de alcantarilla con vapor
do
	for i = -8, 8 do
		dslab(F, "Joint", i * 6 - 0.04, i * 6 + 0.04, 0.2, 0.215, -14.5, -8.9, Color3.fromRGB(46, 46, 50), {Material = CONCRETE})
	end
	for _, x in ipairs({-30, -5, 20}) do
		dslab(F, "DrainGrate", x - 0.9, x + 0.9, -0.2, -0.17, -15.8, -14.7, Color3.fromRGB(30, 30, 33), {Material = Enum.Material.DiamondPlate})
	end
	local hole = standing(F, "Manhole", 0.06, 3.2, CFrame.new(11, -0.17, -24), Color3.fromRGB(46, 46, 50), {Material = Enum.Material.DiamondPlate})
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Rate = 7
	steam.Lifetime = NumberRange.new(2.5, 4)
	steam.Speed = NumberRange.new(2, 3.5)
	steam.SpreadAngle = Vector2.new(14, 14)
	steam.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4.5)})
	steam.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.82), NumberSequenceKeypoint.new(0.5, 0.88), NumberSequenceKeypoint.new(1, 1)})
	steam.Color = ColorSequence.new(Color3.fromRGB(150, 160, 175))
	steam.Parent = hole
end

-- Poste de luz: base, collar y brazo con el que parece de verdad
do
	standing(F, "PoleBase", 1.6, 1.3, CFrame.new(-14, 0.8, -14), Color3.fromRGB(46, 50, 52), {Material = Enum.Material.Metal})
	standing(F, "PoleCollar", 0.3, 0.8, CFrame.new(-14, 1.8, -14), Color3.fromRGB(60, 64, 66), {Material = Enum.Material.Metal})
	rod(F, "PoleArm", Vector3.new(-14, 11.8, -14), Vector3.new(-13.2, 12.3, -14), 0.3, METAL, {Material = Enum.Material.Metal})
	piece(F, "PoleHood", Vector3.new(2.4, 0.3, 1.5), CFrame.new(-13.2, 12.5, -14), Color3.fromRGB(46, 50, 52), {Material = Enum.Material.Metal})
end

-- Buzon, hidrante y bote de basura en la orilla de la banqueta (lejos del camino de los vecinos, que va por el medio)
do
	-- Buzon azul
	local mx, mz = -22, -14.1
	local BLUE = Color3.fromRGB(32, 70, 140)
	for _, dz in ipairs({-0.7, 0.7}) do
		piece(F, "MailLeg", Vector3.new(0.18, 1.6, 0.18), CFrame.new(mx, 1.0, mz + dz), Color3.fromRGB(40, 42, 46), {Material = Enum.Material.Metal})
	end
	piece(F, "MailBody", Vector3.new(1.5, 1.3, 2.2), CFrame.new(mx, 2.25, mz), BLUE, {Material = Enum.Material.Metal})
	local arch = piece(F, "MailTop", Vector3.new(2.2, 1.5, 1.5), CFrame.new(mx, 2.9, mz) * CFrame.Angles(0, math.rad(90), 0), BLUE, {Material = Enum.Material.Metal})
	arch.Shape = Enum.PartType.Cylinder
	piece(F, "MailSlot", Vector3.new(0.06, 0.12, 1.0), CFrame.new(mx + 0.78, 2.7, mz), Color3.fromRGB(10, 10, 12))
	piece(F, "MailFlag", Vector3.new(0.08, 0.5, 0.3), CFrame.new(mx - 0.78, 2.6, mz + 0.8), Color3.fromRGB(190, 40, 36))
	textPanel(F, "MailLabel", Vector3.new(1.4, 0.5, 0.04), facing(Vector3.new(mx, 2.2, mz - 1.12), Vector3.new(0, 0, -1)), BLUE, Color3.fromRGB(240, 240, 235), "MAIL", SIGN_FONT, {LightInfluence = 0.4})
	-- Hidrante
	local hx, hz = 16.5, -14.1
	local HRED = Color3.fromRGB(180, 38, 32)
	standing(F, "HydrantBase", 0.35, 1.3, CFrame.new(hx, 0.38, hz), Color3.fromRGB(150, 30, 26), {Material = Enum.Material.Metal})
	standing(F, "HydrantBody", 1.7, 0.95, CFrame.new(hx, 1.4, hz), HRED, {Material = Enum.Material.Metal})
	local dome = piece(F, "HydrantDome", Vector3.new(1.0, 1.0, 1.0), CFrame.new(hx, 2.3, hz), HRED, {Material = Enum.Material.Metal})
	dome.Shape = Enum.PartType.Ball
	standing(F, "HydrantNut", 0.3, 0.35, CFrame.new(hx, 2.9, hz), Color3.fromRGB(150, 30, 26), {Material = Enum.Material.Metal})
	for _, dx in ipairs({-0.75, 0.75}) do
		local nozzle = piece(F, "HydrantNozzle", Vector3.new(0.5, 0.5, 0.5), CFrame.new(hx + dx, 1.6, hz), Color3.fromRGB(196, 190, 170), {Material = Enum.Material.Metal})
		nozzle.Shape = Enum.PartType.Cylinder
	end
	-- Bote de basura de la calle (modelo real si existe)
	local tx, tz = 29.5, -14.1
	if not streetAsset("TrashCan", F, CFrame.new(tx, 0.2, tz), 3.2) then
		standing(F, "StreetBin", 2.8, 1.7, CFrame.new(tx, 1.6, tz), Color3.fromRGB(44, 64, 52), {Material = Enum.Material.Metal})
		standing(F, "StreetBinRing", 0.2, 1.8, CFrame.new(tx, 2.7, tz), Color3.fromRGB(30, 44, 36), {Material = Enum.Material.Metal})
		standing(F, "StreetBinLid", 0.18, 1.5, CFrame.new(tx, 3.05, tz), Color3.fromRGB(36, 52, 42), {Material = Enum.Material.Metal})
		for i, o in ipairs({{-0.3, 0.2}, {0.35, -0.3}}) do
			piece(F, "StreetBinPaper", Vector3.new(0.5, 0.4, 0.4), CFrame.new(tx + o[1], 3.3, tz + o[2]) * CFrame.Angles(0, i, 0.3), Color3.fromRGB(225, 220, 205), {Material = Enum.Material.Fabric})
		end
	end
	-- Periodico mojado en la banqueta
	piece(F, "WetPaper", Vector3.new(1.1, 0.03, 0.8), CFrame.new(-31, 0.22, -13.9) * CFrame.Angles(0, 0.5, 0), Color3.fromRGB(190, 186, 172), {Material = Enum.Material.Fabric})
end

-- Auto viejo estacionado junto a la banqueta (de frente hacia -X). Luz trasera prendida a medias.
do
	local car = model(F, "OldCar")
	local base = CFrame.new(29, 0, -19.4)
	local BODY, DARK = Color3.fromRGB(70, 92, 80), Color3.fromRGB(34, 40, 36)
	local function cp(name, size, offset, color, props)
		return piece(car, name, size, base * offset, color, props)
	end
	cp("Chassis", Vector3.new(13, 0.8, 5.6), CFrame.new(0, 0.9, 0), DARK)
	cp("Body", Vector3.new(13, 1.7, 6), CFrame.new(0, 1.95, 0), BODY, {Material = Enum.Material.Metal})
	cp("Hood", Vector3.new(3.8, 0.3, 5.8), CFrame.new(-4.5, 2.95, 0), Color3.fromRGB(78, 100, 88), {Material = Enum.Material.Metal})
	cp("Trunk", Vector3.new(3, 0.3, 5.8), CFrame.new(5, 2.95, 0), Color3.fromRGB(66, 88, 76), {Material = Enum.Material.Metal})
	cp("Cabin", Vector3.new(5.8, 1.9, 5.4), CFrame.new(0.6, 3.85, 0), BODY, {Material = Enum.Material.Metal})
	cp("Roof", Vector3.new(5.4, 0.2, 5.2), CFrame.new(0.6, 4.85, 0), Color3.fromRGB(84, 106, 92), {Material = Enum.Material.Metal})
	cp("Windshield", Vector3.new(0.1, 1.7, 4.8), CFrame.new(-2.55, 3.85, 0) * CFrame.Angles(0, 0, math.rad(-22)), Color3.fromRGB(30, 38, 44), {Material = Enum.Material.Glass, Transparency = 0.3})
	cp("RearWindow", Vector3.new(0.1, 1.7, 4.8), CFrame.new(3.75, 3.85, 0) * CFrame.Angles(0, 0, math.rad(22)), Color3.fromRGB(30, 38, 44), {Material = Enum.Material.Glass, Transparency = 0.3})
	for _, s in ipairs({-1, 1}) do
		cp("SideWindow", Vector3.new(4.6, 1.3, 0.08), CFrame.new(0.6, 3.95, s * 2.72), Color3.fromRGB(30, 38, 44), {Material = Enum.Material.Glass, Transparency = 0.3})
		for _, x in ipairs({-4.1, 4.3}) do
			local w = cp("Wheel", Vector3.new(0.9, 2.4, 2.4), CFrame.new(x, 1.2, s * 2.9) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(20, 20, 22), {Shape = Enum.PartType.Cylinder})
			local hub = cp("Hubcap", Vector3.new(0.15, 1.2, 1.2), CFrame.new(x, 1.2, s * 3.4) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(140, 142, 146), {Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal})
		end
		cp("Headlight", Vector3.new(0.2, 0.6, 1.0), CFrame.new(-6.55, 2.2, s * 2.0), Color3.fromRGB(190, 180, 130), {Material = Enum.Material.Glass, Transparency = 0.2})
		cp("DoorLine", Vector3.new(0.04, 1.6, 0.06), CFrame.new(0.6, 2.4, s * 3.02), DARK)
	end
	cp("BumperFront", Vector3.new(0.5, 0.45, 6.2), CFrame.new(-6.7, 1.35, 0), Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
	cp("BumperRear", Vector3.new(0.5, 0.45, 6.2), CFrame.new(6.7, 1.35, 0), Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
	cp("RustPatch", Vector3.new(2.4, 0.9, 0.06), CFrame.new(3.2, 1.7, 3.03), Color3.fromRGB(110, 64, 36), {Material = Enum.Material.CorrodedMetal})
	cp("RustPatchB", Vector3.new(1.6, 0.7, 0.06), CFrame.new(-3.4, 1.6, -3.03), Color3.fromRGB(110, 64, 36), {Material = Enum.Material.CorrodedMetal})
	local tail = cp("Taillight", Vector3.new(0.15, 0.5, 1.0), CFrame.new(6.6, 2.4, 2.0), Color3.fromRGB(190, 40, 34), {Material = Enum.Material.Neon})
	cp("TaillightDead", Vector3.new(0.15, 0.5, 1.0), CFrame.new(6.6, 2.4, -2.0), Color3.fromRGB(90, 24, 22), {Material = Enum.Material.Glass})
	cp("Plate", Vector3.new(0.06, 0.5, 1.2), CFrame.new(6.98, 1.7, 0), Color3.fromRGB(220, 216, 190))
	cp("Antenna", Vector3.new(0.05, 2.2, 0.05), CFrame.new(2.2, 5.9, 2.2), Color3.fromRGB(30, 30, 32))
	pointLight(tail, 8, 0.35, Color3.fromRGB(255, 50, 40), false)
	car.PrimaryPart = car:FindFirstChild("Body")
end

-- Edificios de los lados: la tienda no flota sola. Fachada al ras de la de Alice, con tienda cerrada abajo y
-- pisos de departamentos arriba (dos ventanas prendidas).
local function neighbor(name, x0, x1, h, wall, shop, shopColor, awningColor, doorX, litWindows, mirror)
	local m = model(F, name)
	local BRICKM2 = Enum.Material.Brick
	dslab(m, "Body", x0, x1, 0, h, FZ, 21.5, wall, {Material = BRICKM2, CastShadow = true})
	dslab(m, "Cap", x0 - 0.4, x1 + 0.4, h, h + 0.9, FZ - 0.6, 21.9, STONE2, {Material = GRANITE})
	dslab(m, "Plinth", x0, x1, 0, 1.5, FZ - 0.3, FZ, STONE, {Material = GRANITE})
	dslab(m, "Band", x0, x1, 9.4, 9.9, FZ - 0.3, FZ, STONE2, {Material = GRANITE})
	-- Planta baja: vidrio oscuro, puerta y rotulo apagado
	local wx0, wx1 = if mirror then x0 + 8 else x0 + 2, if mirror then x1 - 2 else x1 - 8
	dslab(m, "ShopFrame", wx0 - 0.4, wx1 + 0.4, 1.5, 8.2, FZ - 0.3, FZ - 0.05, STONE, {Material = GRANITE})
	local glass = dslab(m, "ShopGlass", wx0, wx1, 1.9, 7.8, FZ - 0.4, FZ - 0.3, Color3.fromRGB(16, 22, 28), {Material = Enum.Material.Glass, Transparency = 0.2})
	glass.Reflectance = 0.22
	dslab(m, "ShopDoor", doorX - 1.6, doorX + 1.6, 0.2, 7.4, FZ - 0.4, FZ - 0.05, Color3.fromRGB(54, 40, 32), {Material = Enum.Material.Wood})
	dslab(m, "DoorGlass", doorX - 1.0, doorX + 1.0, 2.6, 6.8, FZ - 0.46, FZ - 0.4, Color3.fromRGB(16, 22, 28), {Material = Enum.Material.Glass, Transparency = 0.25})
	textPanel(m, "ShopSign", Vector3.new(x1 - x0 - 4, 1.5, 0.3), facing(Vector3.new((x0 + x1) / 2, 8.9, FZ - 0.5), Vector3.new(0, 0, -1)), shopColor, Color3.fromRGB(215, 205, 170), shop, SIGN_FONT, {LightInfluence = 0.45, Brightness = 0.7})
	-- Toldo apagado
	for i = 0, 7 do
		local x = wx0 + 0.5 + i * ((wx1 - wx0) / 8)
		piece(m, "AwningStripe", Vector3.new((wx1 - wx0) / 8, 0.1, 2.4), CFrame.new(x + 0.2, 7.1, FZ - 1.4) * CFrame.Angles(math.rad(-16), 0, 0), if i % 2 == 0 then awningColor else Color3.fromRGB(200, 192, 170), {Material = Enum.Material.Fabric})
	end
	-- Pisos de arriba
	local cols = math.floor((x1 - x0 - 3) / 5.2)
	for floor = 0, 1 do
		for c = 0, cols - 1 do
			local x = x0 + 2.8 + c * 5.2
			local y = 12.6 + floor * 4.4
			local lit = litWindows[floor * 10 + c + 1] == true
			dslab(m, "WinFrame", x - 1.5, x + 1.5, y - 1.9, y + 1.9, FZ - 0.2, FZ, STONE2, {Material = GRANITE})
			local w = dslab(m, "Window", x - 1.2, x + 1.2, y - 1.6, y + 1.6, FZ - 0.28, FZ - 0.2, if lit then Color3.fromRGB(225, 160, 90) else Color3.fromRGB(16, 20, 26),
				{Material = if lit then Enum.Material.Neon else Enum.Material.Glass, CastShadow = false})
			if lit then
				local lamp = deco(m, "WindowLight", Vector3.new(0.3, 0.3, 0.3), Vector3.new(x, y, FZ - 0.8), Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
				pointLight(lamp, 12, 0.4, Color3.fromRGB(255, 180, 110), false)
			else
				w.Reflectance = 0.25
			end
		end
	end
	return m
end
neighbor("NeighborLeft", -72, -40, 18, Color3.fromRGB(92, 72, 62), "WASH & DRY", Color3.fromRGB(34, 46, 62), Color3.fromRGB(60, 90, 120), -44, {[2] = true})
neighbor("NeighborRight", 40, 72, 18, Color3.fromRGB(78, 70, 74), "OLD BOOKS", Color3.fromRGB(52, 34, 30), Color3.fromRGB(110, 60, 40), 44, {[14] = true}, true)
-- Mas atras: dos edificios bajos de fondo (version propia): vitrina, puerta, ventanas con marco y repisa, y tinaco
for i, x in ipairs({-100, 100}) do
	local m = model(F, "FarBuilding" .. i)
	local wall = if i == 1 then Color3.fromRGB(78, 66, 62) else Color3.fromRGB(66, 68, 76)
	dslab(m, "Body", x - 14, x + 14, 0, 15, FZ, 24, wall, {Material = BRICKM, CastShadow = true})
	dslab(m, "Cap", x - 14.4, x + 14.4, 15, 15.8, FZ - 0.5, 24.4, STONE, {Material = GRANITE})
	dslab(m, "Band", x - 14.2, x + 14.2, 5.4, 5.9, FZ - 0.3, FZ, STONE2, {Material = GRANITE})
	dslab(m, "ShopGlass", x - 11, x + 2, 0.8, 4.8, FZ - 0.2, FZ, Color3.fromRGB(16, 22, 28), {Material = Enum.Material.Glass})
	dslab(m, "Door", x + 6, x + 9.4, 0, 5, FZ - 0.25, FZ, Color3.fromRGB(54, 40, 32), {Material = Enum.Material.Wood})
	dslab(m, "Awning", x - 11.4, x + 2.4, 4.9, 5.2, FZ - 1.6, FZ, Color3.fromRGB(70, 44, 40), {Material = Enum.Material.Fabric})
	for c = 0, 4 do
		for r = 0, 1 do
			local lit = (i + c * 3 + r) % 7 == 0
			local wx, wy = x - 11 + c * 5.4, 6.8 + r * 4.2
			dslab(m, "WinFrame", wx - 0.25, wx + 2.65, wy - 0.25, wy + 3.05, FZ - 0.15, FZ, STONE2, {Material = GRANITE})
			local w = dslab(m, "Window", wx, wx + 2.4, wy, wy + 2.8, FZ - 0.2, FZ - 0.15, if lit then Color3.fromRGB(214, 152, 86) else Color3.fromRGB(16, 20, 26),
				{Material = if lit then Enum.Material.Neon else Enum.Material.Glass})
			if not lit then
				w.Reflectance = 0.2
			end
			dslab(m, "Sill", wx - 0.4, wx + 2.8, wy - 0.45, wy - 0.25, FZ - 0.5, FZ, STONE, {Material = GRANITE})
		end
	end
	standing(m, "WaterTank", 2.6, 3.4, CFrame.new(x + 7, 17.6, 6), Color3.fromRGB(56, 58, 62), {Material = Enum.Material.Metal})
	standing(m, "TankLid", 0.3, 3.6, CFrame.new(x + 7, 19.05, 6), Color3.fromRGB(40, 42, 46), {Material = Enum.Material.Metal})
end

-- Callejon de la ventana lateral: cajas, bote y una escalera de incendios vieja en la pared del vecino
do
	local alley = model(F, "AlleyProps")
	for i, o in ipairs({{-27, -6.4, 2.2, 1.6}, {-28.8, -6.9, 1.6, 1.4}, {-27.6, -6.2, 1.4, 1.2}}) do
		piece(alley, "AlleyBox", Vector3.new(o[3], o[4], o[3]), CFrame.new(o[1], -0.06 + o[4] / 2 + (if i == 3 then 1.6 else 0), o[2]) * CFrame.Angles(0, i * 0.5, 0), CARDBOARD, {Material = Enum.Material.Cardboard})
	end
	standing(alley, "AlleyBin", 3.0, 1.9, CFrame.new(-36, 1.5, -3), Color3.fromRGB(46, 62, 50), {Material = Enum.Material.Metal})
	standing(alley, "AlleyBinLid", 0.2, 2.0, CFrame.new(-36, 3.1, -3), Color3.fromRGB(34, 46, 38), {Material = Enum.Material.Metal})
	-- Escalera de incendios en la pared de la derecha (lado del callejon de la izquierda)
	for k = 0, 2 do
		piece(alley, "FireLanding", Vector3.new(1.8, 0.2, 4.5), CFrame.new(-39.1, 5.5 + k * 4.4, 1.5), Color3.fromRGB(40, 42, 44), {Material = Enum.Material.DiamondPlate})
		piece(alley, "FireRail", Vector3.new(0.12, 0.12, 4.5), CFrame.new(-38.2, 6.6 + k * 4.4, 1.5), Color3.fromRGB(40, 42, 44), {Material = Enum.Material.Metal})
	end
	rod(alley, "FireLadder", Vector3.new(-39.1, 5.5, 3.3), Vector3.new(-38.3, 0.4, 3.3), 0.2, Color3.fromRGB(40, 42, 44), {Material = Enum.Material.Metal})
end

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
part(street, "SideAlleyLeft", Vector3.new(20, 0.4, 15.5), Vector3.new(-31, -0.26, -0.75), Color3.fromRGB(58, 58, 62), {Material = Enum.Material.Concrete})
part(street, "SideAlleyRight", Vector3.new(20, 0.4, 18.5), Vector3.new(31, -0.26, 0.75), Color3.fromRGB(58, 58, 62), {Material = Enum.Material.Concrete})
-- (La pared de ladrillo del vecino es el edificio NeighborLeft de la fachada)
part(street, "AlleyLampBox", Vector3.new(0.5, 0.4, 0.3), Vector3.new(-27.5, 9.4, 6.78), Color3.fromRGB(40, 40, 42), {Material = Enum.Material.Metal})
local alleyBulb = deco(street, "AlleyLamp", Vector3.new(0.3, 0.3, 0.3), Vector3.new(-27.5, 9.05, 6.5), Color3.fromRGB(255, 200, 130), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
pointLight(alleyBulb, 14, 0.45, Color3.fromRGB(255, 185, 115))
part(street, "BackStep", Vector3.new(5.4, 0.3, 1.2), Vector3.new(14.5, 0, 22.1), Color3.fromRGB(110, 108, 104), {Material = Enum.Material.Concrete})
-- (El contenedor, la lampara de atras y lo demas del patio se arman al final, en Store.Yard)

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
spill("SideSpill", Vector3.new(-36, 14, -4), Vector3.new(-17, 1, 1), 0.9, 28, 34)

-- Canelo, el perro de la tienda, echado en la banqueta
local canelo = model(street, "Canelo")
local CANELO = Color3.fromRGB(160, 95, 45)
part(canelo, "Body", Vector3.new(1.2, 1, 2.2), Vector3.new(-6.5, 0.7, -12.4), CANELO, {Material = Enum.Material.Fabric})
part(canelo, "Head", Vector3.new(1, 0.9, 0.9), Vector3.new(-6.5, 1.4, -13.8), CANELO, {Material = Enum.Material.Fabric})
part(canelo, "Snout", Vector3.new(0.5, 0.4, 0.4), Vector3.new(-6.5, 1.25, -14.4), Color3.fromRGB(50, 35, 25))
part(canelo, "Ears", Vector3.new(1.2, 0.4, 0.3), Vector3.new(-6.5, 1.9, -13.7), Color3.fromRGB(100, 60, 30), {Material = Enum.Material.Fabric})
part(canelo, "Tail", Vector3.new(0.2, 0.2, 1), Vector3.new(-6.5, 1.1, -11), CANELO, {Material = Enum.Material.Fabric})
canelo.PrimaryPart = canelo.Body

end

do
---------------------------------------------------------------------
-- Nadie se para en lo alto y saca la cabeza por el techo: encima de todo lo macizo que se pueda trepar va un bloque
-- invisible "HeadBlock" hasta el techo, dentro de Store.HeadBlocks. (CanQuery no tiene efecto en piezas que chocan:
-- los rayos si les pegan; quien no las quiera las excluye por la carpeta. Son transparentes: la camara las ignora.)
---------------------------------------------------------------------
local headBlocks = folder(store, "HeadBlocks")
local CLIMB_FROM = 3   -- desde mas abajo la cabeza no alcanza el techo
local INSET = 0.25     -- un poco mas angosto que el mueble: el clic de reporte llega antes a lo que hay al frente
local function headBlock(x0, x1, y0, y1, z0, z1)
	slab(headBlocks, "HeadBlock", x0, x1, y0, y1, z0, z1, Color3.new(1, 1, 1),
		{Transparency = 1, CanCollide = true, CanQuery = false, CanTouch = false, CastShadow = false})
end

-- Caja alineada a los ejes que ocupa una pieza de tamano size en cf
local function worldBox(cf, size)
	local r, u, l, h = cf.RightVector, cf.UpVector, cf.LookVector, size / 2
	local ex = math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(l.X) * h.Z
	local ey = math.abs(r.Y) * h.X + math.abs(u.Y) * h.Y + math.abs(l.Y) * h.Z
	local ez = math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(l.Z) * h.Z
	return cf.Position, Vector3.new(ex, ey, ez)
end

local function coverAbove(cf, size)
	local p, e = worldBox(cf, size)
	local top = p.Y + e.Y
	if top <= CLIMB_FROM or top >= H - 0.3 or p.Z < -7.5 then
		return
	end
	local ix, iz = if e.X > 0.5 then INSET else 0, if e.Z > 0.5 then INSET else 0
	headBlock(p.X - e.X + ix, p.X + e.X - ix, top, H, p.Z - e.Z + iz, p.Z + e.Z - iz)
end

-- Paredes, entradas y puertas no cuentan (las puertas van aparte: se mueven)
local function isStructure(p)
	local n = p.Name
	return n == "Door" or string.find(n, "Wall") ~= nil or string.find(n, "Lintel") ~= nil or string.find(n, "Roof") ~= nil
		or string.find(n, "Front") ~= nil or string.find(n, "Window") ~= nil or p.Parent.Parent.Name == "Entries" or p.Parent == headBlocks
end

local tall = {}
for _, p in ipairs(store:GetDescendants()) do
	if p:IsA("BasePart") and p.CanCollide and not isStructure(p) then
		table.insert(tall, p)
	end
end
for _, p in ipairs(tall) do
	coverAbove(p.CFrame, p.Size)
end

-- Puertas de la bodega y el cuarto frio abiertas (mismas cuentas que StoreService.SetupDoors): su canto de arriba
for _, room in ipairs(store.Rooms:GetChildren()) do
	local d, roomZone = room:FindFirstChild("Door"), room:FindFirstChild("Zone")
	if d and roomZone then
		local half = d.Size.Z / 2
		local inward = if roomZone.Position.X < d.Position.X then -1 else 1
		local opened = d.CFrame * CFrame.new(0, 0, -half) * CFrame.Angles(0, math.rad(90) * inward, 0) * CFrame.new(0, 0, half)
		local p, e = worldBox(opened, d.Size)
		headBlock(p.X - e.X, p.X + e.X, p.Y + e.Y, H, p.Z - e.Z, p.Z + e.Z)
	end
end
-- Caja de fusibles (no choca, pero es donde se asomaban) y el hueco de la rejilla del techo
headBlock(7.3, 8, 5.9, H, 1.2, 3.2)
headBlock(-6, -4, H + 1, H + ROOF_T, 3.5, 5.5)

---------------------------------------------------------------------
-- Sombras: muebles y paredes si; lo diminuto, lo transparente, lo que brilla y las manchas no.
-- (La mercaderia ya quedo resuelta en fillSlot: solo la fila de enfrente.)
---------------------------------------------------------------------
local stockFolder, productFolder = store.Stock, store.Products
for _, p in ipairs(store:GetDescendants()) do
	if p:IsA("BasePart") and not p:IsDescendantOf(wear) and not p:IsDescendantOf(productFolder) and not p:IsDescendantOf(stockFolder) then
		local s = p.Size
		local area = math.max(s.X * s.Y, s.Y * s.Z, s.X * s.Z)
		p.CastShadow = area >= 0.6 and p.Transparency < 0.5 and p.Material ~= Enum.Material.Neon
	end
end

---------------------------------------------------------------------
-- MaterialVariant opcionales: si en MaterialService hay uno llamado R9Floor, R9Wall, R9Wood, R9Metal o R9Asphalt,
-- se pone en las piezas que corresponden. Sin ellos queda el material de Roblox.
---------------------------------------------------------------------
local variants = {}
local okService, MaterialService = pcall(function()
	return game:GetService("MaterialService")
end)
if okService then
	for _, name in ipairs({"R9Floor", "R9Wall", "R9Wood", "R9Metal", "R9Asphalt"}) do
		local v = MaterialService:FindFirstChild(name, true)
		if v and v:IsA("MaterialVariant") then
			variants[name] = v
		end
	end
else
	warn("[BuildMap] sin MaterialService: no se aplican variantes")
end
local function variantFor(p)
	local m = p.Material
	if p.Name == "Floor" and p.Parent == store then
		return variants.R9Floor
	elseif m == Enum.Material.Wood or m == Enum.Material.WoodPlanks then
		return variants.R9Wood
	elseif m == Enum.Material.Metal then
		return variants.R9Metal
	elseif m == Enum.Material.Asphalt then
		return variants.R9Asphalt
	elseif m == PLASTER and PLASTER ~= Enum.Material.SmoothPlastic then
		return variants.R9Wall
	end
	return nil
end
if next(variants) then
	for _, root in ipairs({store, workspace.Street}) do
		for _, p in ipairs(root:GetDescendants()) do
			if p:IsA("BasePart") and p.Transparency < 1 and not p:IsDescendantOf(productFolder) then
				local v = variantFor(p)
				if v then
					-- El variant solo se ve si el material de la pieza es el de base
					p.Material = v.BaseMaterial
					p.MaterialVariant = v.Name
				end
			end
		end
	end
end
end

do
---------------------------------------------------------------------
-- Patio trasero (Store.Yard): al aire libre detras de la puerta de servicio. x -4 a 33, z 21.5 a 37, cerrado.
-- Va despues de los pases de sombras y HeadBlocks a proposito: aqui cada pieza decide su sombra y su choque.
-- Lo que se ve no choca; lo que estorba tiene una caja invisible hasta y 12 para que nadie se suba.
-- +X = derecha (misma convencion que el resto del mapa). StoreService, ChoreService y el guia usan estos nombres.
---------------------------------------------------------------------
local yard = folder(store, "Yard")
local yardLights = store:FindFirstChild("Lights")
local yardMarkers = store:FindFirstChild("Markers")

local X0, X1, Z0, Z1 = -4, 33, 21.5, 37
local DARK = Color3.fromRGB(34, 36, 40)
local STEELY = Color3.fromRGB(96, 100, 104)
local RUST = Color3.fromRGB(110, 68, 42)
local YBRICK = Color3.fromRGB(96, 62, 50)
local METALM, WOODM, CARDM = Enum.Material.Metal, Enum.Material.Wood, Enum.Material.Cardboard
local PLANKM, FABRICM = Enum.Material.WoodPlanks, Enum.Material.Fabric

local function group(name)
	return model(yard, name)
end
-- Pieza de adorno del patio (sin choque ni sombra, salvo que props lo pida)
local function d(parent, name, size, cf, color, props)
	local p = deco(parent, name, size, cf.Position, color, props)
	p.CFrame = cf
	if not (props and props.CastShadow) then
		p.CastShadow = false
	end
	return p
end
local function at(x, y, z)
	return CFrame.new(x, y, z)
end
local function box(parent, name, size, x, y, z, color, props)
	return d(parent, name, size, at(x, y, z), color, props)
end
-- Cilindro parado; thick = alto
local function cyl(parent, name, height, diameter, x, y, z, color, props)
	local p = d(parent, name, Vector3.new(height, diameter, diameter), upright(Vector3.new(x, y, z)), color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end
-- Ovalo plano (charcos, manchas): una bola aplastada con SpecialMesh
local function oval(parent, name, w, l, x, y, z, turn, color, props)
	local p = d(parent, name, Vector3.new(w, 0.02, l), at(x, y, z) * CFrame.Angles(0, turn, 0), color, props)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end
-- Choque invisible de x0..x1, z0..z1 desde el piso hasta top
local function blocker(name, x0, x1, z0, z1, top)
	slab(yard, name, x0, x1, 0, top or H, z0, z1, Color3.new(1, 1, 1),
		{Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false})
end

-- Zona (RegionOf = "Yard")
zone(yard, "Zone", Vector3.new(X1 - X0, H, Z1 - Z0), Vector3.new((X0 + X1) / 2, H / 2, (Z0 + Z1) / 2))

---------------------------------------------------------------------
-- Piso: asfalto mojado con parches, grietas, charcos, coladera y humedad
---------------------------------------------------------------------
do
	local ground = group("Ground")
	local asphalt = slab(ground, "Asphalt", X0, X1, -0.3, 0, Z0, Z1, Color3.fromRGB(38, 40, 44), {Material = Enum.Material.Asphalt, CastShadow = false})
	asphalt.Reflectance = 0.05
	for i, p in ipairs({{3, 24.5, 4.2, 2.6}, {19, 28, 5, 3.4}, {27, 24, 3, 2.2}, {8, 34, 3.6, 2.8}, {25, 30, 2.4, 2}, {-1, 29, 2.6, 4}}) do
		d(ground, "Patch", Vector3.new(p[3], 0.02, p[4]), at(p[1], 0.01, p[2]) * CFrame.Angles(0, math.rad(i * 23 % 17 - 8), 0),
			if i % 2 == 0 then Color3.fromRGB(33, 35, 39) else Color3.fromRGB(43, 45, 49), {Material = Enum.Material.Asphalt, Reflectance = 0.03})
	end
	for _, c in ipairs({{6, 27, 20}, {7.4, 27.8, 55}, {8.3, 29.1, 80}, {17, 33, -35}, {18.3, 32.3, -10}, {2, 31, 110}, {26, 35, 15}, {12, 35.5, -60}, {11, 34.6, -30}, {21, 24.5, 40}}) do
		d(ground, "Crack", Vector3.new(1.7, 0.012, 0.06), at(c[1], 0.022, c[2]) * CFrame.Angles(0, math.rad(c[3]), 0), Color3.fromRGB(10, 10, 12))
	end
	for i, p in ipairs({{7, 25.5, 3.6, 2.2}, {15, 30.5, 4.6, 2.6}, {26.5, 27.5, 2.4, 3.2}, {1, 34, 3, 1.8}, {19.5, 23.6, 1.8, 1.3}}) do
		local puddle = oval(ground, "YardPuddle", p[3], p[4], p[1], 0.022, p[2], math.rad(i * 37), Color3.fromRGB(52, 62, 76), {Material = Enum.Material.SmoothPlastic, Transparency = 0.3})
		puddle.Reflectance = 0.42
		-- Orilla mojada: el asfalto se oscurece alrededor del agua
		oval(ground, "WetEdge", p[3] * 1.28, p[4] * 1.32, p[1], 0.016, p[2], math.rad(i * 37 + 6), Color3.fromRGB(20, 21, 25), {Transparency = 0.45})
	end
	-- Coladera
	box(ground, "DrainFrame", Vector3.new(1.8, 0.03, 1.8), 12, 0.02, 31.5, STEELY, {Material = METALM})
	for i = -2, 2 do
		box(ground, "DrainSlot", Vector3.new(1.4, 0.012, 0.14), 12, 0.042, 31.5 + i * 0.3, Color3.fromRGB(8, 8, 9))
	end
	-- Linea de humedad al pie de los muros
	for _, s in ipairs({{X0, 11.8, Z0, Z0 + 0.04}, {17.2, X1, Z0, Z0 + 0.04}, {X0, X0 + 0.04, Z0, Z1}, {X1 - 0.04, X1, Z0, Z1}}) do
		dslab(ground, "Damp", s[1], s[2], 0, 0.9, s[3], s[4], Color3.fromRGB(22, 24, 22), {Transparency = 0.45})
	end
	-- Maleza en las grietas y junto a los muros
	for i, w in ipairs({{-3.6, 24}, {-3.5, 33}, {-1.5, 36.6}, {5, 36.5}, {13, 36.7}, {21, 36.6}, {27, 36.5}, {32.6, 30}, {32.5, 23}, {8.6, 29.4}, {17.4, 32.8}, {6.3, 26.9}, {2.2, 31.2}}) do
		for k = 0, 1 do
			d(ground, "Weed", Vector3.new(0.07, 0.5 + (i % 3) * 0.2, 0.22), at(w[1] + k * 0.18, 0.22 + (i % 3) * 0.08, w[2] + k * 0.1) * CFrame.Angles(math.rad(14 - k * 30), math.rad(i * 53 + k * 90), math.rad(k * 22 - 10)),
				Color3.fromRGB(58, 78 + i % 3 * 8, 40), {Material = Enum.Material.Grass})
		end
	end
end

---------------------------------------------------------------------
-- Muros: ladrillo a los lados, tablones al fondo y el porton entreabierto. Muros invisibles hasta y 30.
---------------------------------------------------------------------
do
	local walls = group("Fence")
	for _, x in ipairs({{X0 - 1, X0}, {X1, X1 + 1}}) do
		slab(walls, "SideWall", x[1], x[2], 0, 10, Z0, Z1 + 0.5, YBRICK, {Material = Enum.Material.Brick, CastShadow = true})
		dslab(walls, "SideCap", x[1] - 0.15, x[2] + 0.15, 10, 10.35, Z0, Z1 + 0.6, Color3.fromRGB(90, 90, 88), {Material = Enum.Material.Concrete})
	end
	-- Tablones (x -4 a 29): anchos, altos y tonos distintos
	for i = 0, 21 do
		local x = X0 + 0.75 + i * 1.5
		local h = 8.7 + (i * 7 % 5) * 0.14
		box(walls, "Plank", Vector3.new(1.4, h, 0.22), x, h / 2, Z1 + 0.16, Color3.fromRGB(70 + i * 13 % 18, 52 + i * 7 % 12, 36), {Material = PLANKM})
	end
	for _, y in ipairs({1.6, 7.2}) do
		box(walls, "Rail", Vector3.new(33, 0.3, 0.2), 12.5, y, Z1 - 0.02, Color3.fromRGB(58, 42, 30), {Material = WOODM})
	end
	for _, x in ipairs({X0 + 0.25, 4, 12.5, 21, 28.9}) do
		box(walls, "Post", Vector3.new(0.45, 9.4, 0.45), x, 4.7, Z1 - 0.15, Color3.fromRGB(48, 36, 26), {Material = WOODM})
	end
	-- Porton de lamina entreabierto y, detras, un hueco oscuro que dobla la esquina
	local hinge = at(29.1, 0, Z1)
	local leaf = hinge * CFrame.Angles(0, math.rad(38), 0)
	d(walls, "GateLeaf", Vector3.new(2.6, 8.4, 0.18), leaf * at(1.3, 4.3, 0), Color3.fromRGB(52, 60, 58), {Material = Enum.Material.CorrodedMetal})
	for _, y in ipairs({1.4, 4.3, 7.2}) do
		d(walls, "GateBrace", Vector3.new(2.6, 0.18, 0.06), leaf * at(1.3, y, -0.12), DARK, {Material = METALM})
	end
	box(walls, "GatePost", Vector3.new(0.4, 9.2, 0.4), 32.8, 4.6, Z1, DARK, {Material = METALM})
	box(walls, "GateLintel", Vector3.new(4, 0.3, 0.3), 31, 9.2, Z1, DARK, {Material = METALM})
	local BLACK = Color3.fromRGB(9, 9, 11)
	dslab(walls, "AlcoveFloor", 28.5, 34, -0.3, 0, Z1, 45, BLACK, {Material = Enum.Material.Asphalt})
	dslab(walls, "AlcoveLeft", 28.3, 28.8, 0, 10, Z1 + 0.3, 41, Color3.fromRGB(30, 22, 20), {Material = Enum.Material.Brick})
	dslab(walls, "AlcoveRight", X1, X1 + 1, 0, 10, Z1 + 0.5, 45, Color3.fromRGB(30, 22, 20), {Material = Enum.Material.Brick})
	dslab(walls, "AlcoveBack", 23, 34, 0, 10, 45, 45.4, BLACK, {Material = Enum.Material.Brick})
	dslab(walls, "AlcoveRoof", 28.3, 34, 9.4, 9.6, Z1 + 0.2, 45, BLACK, {Material = METALM})

	-- Nadie sale ni trepa (con "Wall" en el nombre, como los demas limites)
	for _, w in ipairs({{X0 - 1, X0, Z0, Z1 + 0.5}, {X1, X1 + 1, Z0, Z1 + 0.5}, {X0 - 1, X1 + 1, Z1, Z1 + 0.5}}) do
		slab(walls, "YardWall", w[1], w[2], 0, 30, w[3], w[4], Color3.new(1, 1, 1), {Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false})
	end
	-- Encima de la pared de la tienda: nadie pasa al techo
	slab(walls, "YardWallTop", X0 - 1, X1 + 1, H + 1, 30, Z0 - 0.6, Z0 - 0.1, Color3.new(1, 1, 1), {Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false})
end

---------------------------------------------------------------------
-- Contenedor grande (tapa con bisagra atras: ChoreService la abre) y bolsas
---------------------------------------------------------------------
do
	local bin = group("Dumpster")
	local GREEN = Color3.fromRGB(38, 68, 50)
	-- Caja hueca: fondo y cuatro lados, para que la bolsa entre de verdad
	box(bin, "Bottom", Vector3.new(6, 0.2, 3), 23, 0.45, 34, GREEN, {Material = METALM})
	box(bin, "Front", Vector3.new(6, 3, 0.2), 23, 1.95, 32.6, GREEN, {Material = METALM, CastShadow = true})
	box(bin, "Back", Vector3.new(6, 3.3, 0.2), 23, 2.1, 35.4, GREEN, {Material = METALM, CastShadow = true})
	for _, s in ipairs({-1, 1}) do
		box(bin, "Side", Vector3.new(0.2, 3.1, 2.8), 23 + s * 2.9, 2, 34, GREEN, {Material = METALM, CastShadow = true})
		box(bin, "Rib", Vector3.new(0.3, 2.8, 0.12), 23 + s * 1.5, 1.95, 32.45, Color3.fromRGB(28, 50, 38), {Material = METALM})
		box(bin, "Pocket", Vector3.new(0.4, 0.5, 1.2), 23 + s * 3.15, 2.7, 34, DARK, {Material = METALM})
		for _, z in ipairs({32.9, 35.1}) do
			cyl(bin, "Wheel", 0.4, 0.45, 23 + s * 2.5, 0.22, z, Color3.fromRGB(14, 14, 15))
		end
	end
	box(bin, "Rim", Vector3.new(6.2, 0.15, 0.25), 23, 3.52, 32.6, STEELY, {Material = METALM})
	box(bin, "Rust", Vector3.new(1.3, 0.8, 0.02), 24.6, 1.1, 32.48, RUST, {Material = Enum.Material.CorrodedMetal, Transparency = 0.25})
	box(bin, "Lid", Vector3.new(6.1, 0.16, 3), 23, 3.68, 34, Color3.fromRGB(26, 34, 30), {Material = Enum.Material.Plastic, CastShadow = true})
	for i, b in ipairs({{19.2, 0.6, 34.8, 1.3}, {18.3, 0.5, 35.8, 1.1}, {19, 1.45, 35.6, 0.9}, {27, 0.55, 35.6, 1.2}}) do
		box(bin, "TrashBag", Vector3.new(b[4], b[4], b[4]), b[1], b[2], b[3], Color3.fromRGB(16, 17, 19), {Material = FABRICM, Shape = Enum.PartType.Ball})
		cyl(bin, "BagKnot", 0.3, 0.2, b[1], b[2] + b[4] / 2 + 0.08, b[3], Color3.fromRGB(26, 27, 30), {Material = FABRICM})
	end
	blocker("DumpsterBlock", 19.9, 26.1, 32.4, 35.6)
	blocker("BagBlock", 17.7, 19.9, 34.2, 36.4)
end

---------------------------------------------------------------------
-- Pared de la tienda: congelador de hielo, medidor, aire acondicionado, bajante y escalera de incendios
---------------------------------------------------------------------
do
	local ice = group("IceFreezer")
	local WHITE = Color3.fromRGB(198, 206, 212)
	box(ice, "Body", Vector3.new(2.4, 3.6, 4.2), 31.7, 1.9, 26, WHITE, {Material = METALM, CastShadow = true})
	box(ice, "Top", Vector3.new(2.6, 0.35, 4.4), 31.7, 3.87, 26, Color3.fromRGB(70, 92, 130), {Material = METALM})
	for _, z in ipairs({24.95, 27.05}) do
		box(ice, "IceDoor", Vector3.new(0.08, 2.7, 1.9), 30.47, 2, z, Color3.fromRGB(176, 188, 198), {Material = METALM})
		box(ice, "Handle", Vector3.new(0.1, 0.9, 0.12), 30.38, 2.3, z + (if z < 26 then 0.75 else -0.75), DARK, {Material = METALM})
	end
	textPanel(ice, "IceSign", Vector3.new(3.4, 0.6, 0.05), facing(Vector3.new(30.4, 3.55, 26), Vector3.new(-1, 0, 0)), Color3.fromRGB(30, 62, 120), Color3.fromRGB(225, 240, 255), "ICE", SIGN_FONT)
	box(ice, "Grill", Vector3.new(0.05, 0.3, 3.6), 30.47, 0.4, 26, DARK, {Material = METALM})
	blocker("IceBlock", 30.3, X1, 23.8, 28.2)

	local meter = group("Meter")
	box(meter, "Box", Vector3.new(1.8, 2.4, 0.5), 20.6, 4.4, Z0 + 0.25, Color3.fromRGB(104, 108, 104), {Material = METALM})
	box(meter, "MeterDoor", Vector3.new(0.85, 1.4, 0.06), 20.2, 4.1, Z0 + 0.53, Color3.fromRGB(88, 92, 90), {Material = METALM})
	local dial = d(meter, "Dial", Vector3.new(0.3, 0.75, 0.75), at(21.05, 4.9, Z0 + 0.6) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(190, 200, 196), {Material = Enum.Material.Glass, Transparency = 0.25})
	dial.Shape = Enum.PartType.Cylinder
	for _, x in ipairs({20.2, 21.0}) do
		cyl(meter, "Conduit", 5.8, 0.22, x, 8.45, Z0 + 0.18, STEELY, {Material = METALM})
		cyl(meter, "Conduit", 3.2, 0.22, x, 1.6, Z0 + 0.18, STEELY, {Material = METALM})
	end
	for _, y in ipairs({1.4, 7.4}) do
		box(meter, "Clamp", Vector3.new(1.3, 0.14, 0.34), 20.6, y, Z0 + 0.18, DARK, {Material = METALM})
	end
	box(meter, "Warning", Vector3.new(0.45, 0.35, 0.03), 20.2, 4.5, Z0 + 0.58, Color3.fromRGB(215, 180, 40))
	-- Palanca: gira sobre su base (ChoreService)
	box(meter, "Lever", Vector3.new(0.16, 0.9, 0.16), 21.7, 4.6, Z0 + 0.55, Color3.fromRGB(150, 30, 26), {Material = METALM})
	box(meter, "LeverBase", Vector3.new(0.4, 0.4, 0.3), 21.7, 4.15, Z0 + 0.4, DARK, {Material = METALM})

	local ac = group("AirConditioner")
	box(ac, "Body", Vector3.new(3.4, 2.2, 1.6), 9.5, 7.2, Z0 + 0.8, Color3.fromRGB(150, 152, 146), {Material = METALM, CastShadow = true})
	local ring = d(ac, "FanHole", Vector3.new(0.06, 1.8, 1.8), at(8.9, 7.2, Z0 + 1.63) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(20, 22, 24))
	ring.Shape = Enum.PartType.Cylinder
	for i = 0, 2 do
		d(ac, "Blade", Vector3.new(0.34, 0.82, 0.04), at(8.9, 7.2, Z0 + 1.68) * CFrame.Angles(0, 0, math.rad(i * 120 + 15)) * at(0, 0.42, 0), STEELY, {Material = METALM})
	end
	for i = -1, 1 do
		box(ac, "Guard", Vector3.new(1.9, 0.05, 0.05), 8.9, 7.2 + i * 0.45, Z0 + 1.75, DARK, {Material = METALM})
		box(ac, "Vent", Vector3.new(1, 0.08, 0.04), 10.5, 7.2 + i * 0.4, Z0 + 1.62, DARK)
	end
	for _, x in ipairs({8.2, 10.8}) do
		box(ac, "Bracket", Vector3.new(0.15, 0.15, 1.5), x, 6, Z0 + 0.75, DARK, {Material = METALM})
	end

	local pipe = group("Downpipe")
	cyl(pipe, "Pipe", 11.6, 0.45, -2.6, 6.1, Z0 + 0.3, Color3.fromRGB(78, 84, 86), {Material = METALM})
	d(pipe, "Elbow", Vector3.new(0.45, 0.45, 1.1), at(-2.6, 0.45, Z0 + 0.7) * CFrame.Angles(math.rad(25), 0, 0), Color3.fromRGB(78, 84, 86), {Material = METALM})
	for _, y in ipairs({2.5, 6.5, 10.5}) do
		box(pipe, "Strap", Vector3.new(0.7, 0.14, 0.55), -2.6, y, Z0 + 0.28, DARK, {Material = METALM})
	end

	-- Escalera de incendios: queda arriba, no se alcanza
	local fire = group("FireEscape")
	local IRONY = Color3.fromRGB(40, 42, 44)
	box(fire, "Landing", Vector3.new(6, 0.2, 1.7), 2.5, 8.7, Z0 + 0.85, IRONY, {Material = Enum.Material.DiamondPlate, CastShadow = true})
	box(fire, "Rail", Vector3.new(6, 0.12, 0.12), 2.5, 10.7, Z0 + 1.65, IRONY, {Material = METALM})
	for i = 0, 6 do
		box(fire, "Baluster", Vector3.new(0.09, 2, 0.09), -0.4 + i * 0.97, 9.75, Z0 + 1.65, IRONY, {Material = METALM})
	end
	for _, x in ipairs({3.9, 5.1}) do
		box(fire, "LadderRail", Vector3.new(0.12, 3.2, 0.12), x, 7.3, Z0 + 1.75, RUST, {Material = Enum.Material.CorrodedMetal})
	end
	for i = 0, 3 do
		box(fire, "Rung", Vector3.new(1.2, 0.09, 0.09), 4.5, 6 + i * 0.75, Z0 + 1.75, RUST, {Material = Enum.Material.CorrodedMetal})
	end
	for _, x in ipairs({-0.3, 5.3}) do
		d(fire, "Strut", Vector3.new(0.12, 2.2, 0.12), at(x, 7.95, Z0 + 0.8) * CFrame.Angles(math.rad(50), 0, 0), IRONY, {Material = METALM})
	end
end

---------------------------------------------------------------------
-- Lado izquierdo: tanque de gas, cajas de refresco, llantas y el carrito tirado
---------------------------------------------------------------------
do
	local gas = group("GasTank")
	local TANK = Color3.fromRGB(168, 160, 140)
	cyl(gas, "Tank", 3, 1.5, -2.9, 1.7, 23.6, TANK, {Material = METALM, CastShadow = true})
	d(gas, "Dome", Vector3.new(1.5, 1.5, 1.5), at(-2.9, 3.2, 23.6), TANK, {Material = METALM, Shape = Enum.PartType.Ball})
	cyl(gas, "Valve", 0.45, 0.3, -2.9, 4.1, 23.6, RUST, {Material = METALM})
	cyl(gas, "Guard", 0.12, 0.8, -2.9, 4.3, 23.6, DARK, {Material = METALM})
	box(gas, "Chain", Vector3.new(1.7, 0.08, 0.06), -3, 2.3, 24.38, DARK, {Material = METALM})
	box(gas, "Stripe", Vector3.new(0.9, 0.5, 0.03), -2.9, 1.9, 24.36, Color3.fromRGB(190, 48, 36))
	blocker("GasBlock", X0, -2, 22.7, 24.6)

	local soda = group("SodaCrates")
	for i, c in ipairs({{-2.8, 0.55, 27, Color3.fromRGB(150, 36, 32)}, {-2.7, 1.55, 27.1, Color3.fromRGB(34, 76, 130)}, {-2.6, 0.55, 28.6, Color3.fromRGB(160, 130, 30)}}) do
		local cf = at(c[1], c[2], c[3]) * CFrame.Angles(0, math.rad(i * 9 - 16), 0)
		d(soda, "Crate", Vector3.new(1.6, 0.95, 1.4), cf, c[4], {Material = Enum.Material.Plastic, CastShadow = true})
		d(soda, "Slot", Vector3.new(1.62, 0.22, 0.9), cf * at(0, 0.1, 0), DARK)
		for k = 0, 2 do
			d(soda, "Neck", Vector3.new(0.18, 0.3, 0.18), cf * at(-0.5 + k * 0.5, 0.6, (k % 2) * 0.4 - 0.2), Color3.fromRGB(70, 110, 80), {Material = Enum.Material.Glass, Transparency = 0.25})
		end
	end
	blocker("CrateBlock", X0, -1.7, 26.2, 29.4)

	local tires = group("Tires")
	local RUBBER = Color3.fromRGB(16, 16, 18)
	for i = 0, 2 do
		cyl(tires, "Tire", 0.65, 2.2, -2.7 + i * 0.08, 0.34 + i * 0.66, 31.4, RUBBER)
	end
	cyl(tires, "Hub", 0.02, 1, -2.54, 2, 31.4, Color3.fromRGB(40, 42, 44), {Material = METALM})
	local lean = d(tires, "Tire", Vector3.new(0.65, 2.1, 2.1), at(-3.5, 1.05, 33.3) * CFrame.Angles(0, 0, math.rad(12)), RUBBER)
	lean.Shape = Enum.PartType.Cylinder
	blocker("TireBlock", X0, -1.5, 30.2, 34.4)

	-- Carrito de compras volcado de lado
	local cart = group("ShoppingCart")
	local base = at(3.6, 1, 32.6) * CFrame.Angles(0, math.rad(32), 0) * CFrame.Angles(0, 0, math.rad(84))
	local WIRE = Color3.fromRGB(128, 132, 136)
	local function bar(size, offset)
		d(cart, "Wire", size, base * CFrame.new(offset), WIRE, {Material = METALM})
	end
	for _, y in ipairs({-0.75, 0, 0.75}) do
		for _, z in ipairs({-0.95, 0.95}) do
			bar(Vector3.new(2.6, 0.08, 0.08), Vector3.new(0, y, z))
		end
	end
	for _, x in ipairs({-1.3, -0.45, 0.45, 1.3}) do
		bar(Vector3.new(0.08, 1.6, 0.08), Vector3.new(x, 0, -0.95))
		bar(Vector3.new(0.08, 0.08, 1.9), Vector3.new(x, -0.75, 0))
	end
	d(cart, "Handle", Vector3.new(0.18, 0.18, 2.1), base * at(1.5, 0.9, 0), Color3.fromRGB(150, 36, 32), {Material = Enum.Material.Plastic})
	for _, x in ipairs({-1, 1}) do
		local wheel = d(cart, "Wheel", Vector3.new(0.18, 0.45, 0.45), base * at(x, -1.15, 0.8), RUBBER)
		wheel.Shape = Enum.PartType.Cylinder
	end
	blocker("CartBlock", 2.2, 5, 31.4, 33.8, 2.2)
	blocker("CartTop", 2.2, 5, 31.4, 33.8, H)
end

---------------------------------------------------------------------
-- Tarimas y cajas junto al porton (tapan a medias el hueco)
---------------------------------------------------------------------
do
	local stack = group("Pallets")
	for level = 0, 2 do
		local y = 0.14 + level * 0.5
		local turn = CFrame.Angles(0, math.rad(level * 7 - 6), 0)
		local cf = at(31, y, 32) * turn
		for i = -1, 1 do
			d(stack, "Slat", Vector3.new(3, 0.14, 0.75), cf * at(0, 0.3, i * 1.05), Color3.fromRGB(132, 104, 70), {Material = PLANKM})
			d(stack, "Block", Vector3.new(0.4, 0.3, 2.9), cf * at(i * 1.25, 0.08, 0), Color3.fromRGB(104, 80, 54), {Material = WOODM})
		end
	end
	for i, c in ipairs({{30.5, 2.2, 31.4, 1.4}, {31.8, 2.1, 32.5, 1.2}, {30.7, 3.4, 31.6, 1}}) do
		local cf = at(c[1], c[2], c[3]) * CFrame.Angles(0, math.rad(i * 27 - 40), 0)
		d(stack, "Box", Vector3.new(c[4], c[4], c[4]), cf, CARDBOARD, {Material = CARDM, CastShadow = true})
		d(stack, "Tape", Vector3.new(c[4] + 0.02, 0.03, 0.22), cf * at(0, c[4] / 2, 0), Color3.fromRGB(176, 150, 104))
	end
	blocker("PalletBlock", 29.4, X1, 30.4, 33.6)
end

---------------------------------------------------------------------
-- Arboles y postes oscuros (uno adentro, junto a la esquina; el resto detras de la cerca)
---------------------------------------------------------------------
do
	local BARK = Color3.fromRGB(34, 28, 24)
	for i, t in ipairs({{7.5, 35.6, 9}, {0, 41, 14}, {13, 43, 16}, {24, 40.5, 13}}) do
		local tree = group("Tree" .. i)
		cyl(tree, "Trunk", t[3], if i == 1 then 0.8 else 1.1, t[1], t[3] / 2, t[2], BARK, {Material = WOODM, CastShadow = i == 1})
		for b = 1, 4 do
			local a = math.rad(b * 93 + i * 31)
			local from = Vector3.new(t[1], t[3] * 0.62 + b * t[3] * 0.08, t[2])
			local dir = Vector3.new(math.cos(a), 0.75, math.sin(a) * 0.55).Unit
			local len = if i == 1 then 2.4 else 4.2
			d(tree, "Branch", Vector3.new(0.22, 0.22, len), CFrame.lookAt(from + dir * len / 2, from + dir * len), BARK, {Material = WOODM})
		end
	end
	blocker("TreeBlock", 7, 8, 35.1, 36.1)
	for _, x in ipairs({-3, 20}) do
		local pole = group("Pole")
		cyl(pole, "Pole", 18, 0.6, x, 9, 39, Color3.fromRGB(30, 28, 26), {Material = WOODM})
		box(pole, "CrossArm", Vector3.new(2.2, 0.2, 0.2), x, 16.8, 39, BARK, {Material = WOODM})
	end
	box(group("Wire"), "Cable", Vector3.new(23, 0.06, 0.06), 8.5, 16.9, 39, Color3.fromRGB(8, 8, 8))
end

---------------------------------------------------------------------
-- Vapor de la rejilla y llovizna (solo sobre el patio: las particulas atraviesan techos)
---------------------------------------------------------------------
do
	local weather = group("Weather")
	box(weather, "Grate", Vector3.new(1.4, 0.04, 1.4), 16.5, 0.03, 34.5, DARK, {Material = Enum.Material.DiamondPlate})
	local mouth = box(weather, "SteamMouth", Vector3.new(1, 0.1, 1), 16.5, 0.1, 34.5, DARK, {Transparency = 1})
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Rate = 5
	steam.Lifetime = NumberRange.new(2, 3)
	steam.Speed = NumberRange.new(0.8, 1.6)
	steam.SpreadAngle = Vector2.new(15, 15)
	steam.Size = NumberSequence.new(0.6, 2.6)
	steam.Transparency = NumberSequence.new(0.8, 1)
	steam.Color = ColorSequence.new(Color3.fromRGB(190, 196, 204))
	steam.LightInfluence = 1
	steam.Parent = mouth
	local sky = box(weather, "RainArea", Vector3.new(34, 1, 13), 14.5, 20, 30, DARK, {Transparency = 1})
	local drizzle = Instance.new("ParticleEmitter")
	drizzle.Name = "Drizzle"
	drizzle.Rate = 110
	drizzle.Lifetime = NumberRange.new(0.34, 0.4)
	drizzle.Speed = NumberRange.new(50, 56)
	drizzle.EmissionDirection = Enum.NormalId.Bottom
	drizzle.Size = NumberSequence.new(0.06)
	drizzle.Transparency = NumberSequence.new(0.6)
	drizzle.Color = ColorSequence.new(Color3.fromRGB(170, 185, 205))
	drizzle.LightInfluence = 1
	set(drizzle, "Squash", NumberSequence.new(4))
	set(drizzle, "Orientation", Enum.ParticleOrientation.VelocityParallel)
	drizzle.Parent = sky
end

---------------------------------------------------------------------
-- Luces (2 en total): sodio sobre la puerta con sombra y una fria tenue al fondo. En Store.Lights para los apagones.
---------------------------------------------------------------------
do
	local fixtures = group("Fixtures")
	box(fixtures, "LampHood", Vector3.new(1.3, 0.3, 0.9), 14.5, 10.45, Z0 + 0.45, DARK, {Material = METALM})
	local bulb = deco(yardLights, "YardLampBulb", Vector3.new(0.7, 0.25, 0.45), Vector3.new(14.5, 10.18, Z0 + 0.55), Color3.fromRGB(255, 184, 96), {Material = Enum.Material.Neon, CastShadow = false})
	local sodium = Instance.new("SpotLight")
	sodium.Face = Enum.NormalId.Bottom
	sodium.Angle = 140
	sodium.Range = 38
	sodium.Brightness = 4.6
	sodium.Color = Color3.fromRGB(255, 172, 84)
	sodium.Shadows = true
	sodium.Parent = bulb
	cyl(fixtures, "LampPost", 8, 0.3, 16, 4, 36.6, DARK, {Material = METALM})
	local far = deco(yardLights, "YardFarBulb", Vector3.new(0.45, 0.45, 0.45), Vector3.new(16, 8.2, 36.6), Color3.fromRGB(176, 204, 255), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
	pointLight(far, 28, 1.5, Color3.fromRGB(140, 172, 232), false)
end

---------------------------------------------------------------------
-- Marcadores: donde se interactua (al aire libre, del lado por donde se llega), lampara, salida y sustos
---------------------------------------------------------------------
do
	local function spot(name, pos, look)
		local p = part(yardMarkers, name, Vector3.new(1, 1, 1), pos, Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false})
		if look then
			p.CFrame = CFrame.lookAt(pos, look)
		end
	end
	spot("YardDumpster", Vector3.new(23, 2.4, 31.4))
	spot("YardIce", Vector3.new(29.4, 2.6, 26))
	spot("YardCrate", Vector3.new(4, 0.5, 27))
	spot("YardMeter", Vector3.new(21.2, 4, Z0 + 1.6))
	spot("YardLamp", Vector3.new(14.5, 9.2, Z0 + 1.6))
	spot("YardExit", Vector3.new(31, 0.5, Z1))
	spot("YardExitHide", Vector3.new(31, 0.5, Z1 + 6))
	for i, pos in ipairs({
		Vector3.new(23, 3.5, 36.3),    -- detras del contenedor
		Vector3.new(10, 9.4, 37.7),    -- asomado sobre la cerca
		Vector3.new(8.8, 3.5, 36),     -- junto al arbol
		Vector3.new(-2.8, 3, 36),      -- esquina oscura
		Vector3.new(9.5, 9.6, Z0 + 1), -- encima del aire acondicionado
	}) do
		spot("YardScare" .. i, pos, Vector3.new(14.5, pos.Y, 29))
	end
end

local count = 0
for _, p in ipairs(yard:GetDescendants()) do
	if p:IsA("BasePart") then
		count += 1
	end
end
if count > 450 then
	warn("[BuildMap] el patio pasa del presupuesto: " .. count .. " piezas")
else
	print("BuildMap: patio con " .. count .. " piezas.")
end
end

do
---------------------------------------------------------------------
-- Noche: estilo de luz realista. Se tiene que leer tambien en un celular sin sombras: ambiente bajo pero no negro
-- y luces calidas donde importa (mostrador, ventanilla, calle).
---------------------------------------------------------------------
for _, c in ipairs(Lighting:GetChildren()) do
	if c:IsA("Atmosphere") or c:IsA("Sky") or c.Name == "NightGrade" or c.Name == "NightBloom" then
		c:Destroy()
	end
end

-- (Technology ya no se puede cambiar por script: se usan LightingStyle y PrioritizeLightingQuality)
set(Lighting, "LightingStyle", enumItem("LightingStyle", "Realistic"))
set(Lighting, "PrioritizeLightingQuality", true)
set(Lighting, "ClockTime", 0)
set(Lighting, "Brightness", 1)
set(Lighting, "Ambient", Color3.fromRGB(18, 20, 28))
set(Lighting, "OutdoorAmbient", Color3.fromRGB(45, 55, 75))
set(Lighting, "EnvironmentDiffuseScale", 0.2)
set(Lighting, "EnvironmentSpecularScale", 0.8)
set(Lighting, "ShadowSoftness", 0.18)
set(Lighting, "GlobalShadows", true)
set(Lighting, "ExposureCompensation", 0)
set(game:GetService("StarterPlayer"), "CameraMaxZoomDistance", 8)
set(Lighting, "FogColor", Color3.fromRGB(14, 17, 26))
set(Lighting, "FogStart", 20)
set(Lighting, "FogEnd", 140)

local atmosphere = Instance.new("Atmosphere")
atmosphere.Name = "NightAtmosphere"
set(atmosphere, "Density", 0.3)
set(atmosphere, "Offset", 0.05)
set(atmosphere, "Color", Color3.fromRGB(91, 102, 117)) -- #5B6675
set(atmosphere, "Decay", Color3.fromRGB(30, 35, 50))
set(atmosphere, "Glare", 0)
set(atmosphere, "Haze", 1.5)
atmosphere.Parent = Lighting

local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "NightGrade"
set(grade, "Saturation", -0.12)
set(grade, "Contrast", 0.08)
set(grade, "Brightness", 0)
set(grade, "TintColor", Color3.fromRGB(238, 242, 255)) -- #EEF2FF
grade.Parent = Lighting

local bloom = Instance.new("BloomEffect")
bloom.Name = "NightBloom"
set(bloom, "Intensity", 0.4)
set(bloom, "Size", 24)
set(bloom, "Threshold", 1.3)
bloom.Parent = Lighting

print("BuildMap: tienda y calle listas.")
end
