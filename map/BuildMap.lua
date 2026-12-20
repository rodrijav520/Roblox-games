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

---------------------------------------------------------------------
-- Agrandar la tienda. Lo viejo se arma con las medidas de antes (interior x -20..20, z -7.5..20.5) y al final se abren
-- tres huecos: 5 studs en x a cada lado del mostrador (x -8.5 y 8.5) y 6 en z delante de las repisas del fondo (z 19).
-- Lo que queda de un lado de un hueco se corre entero; lo largo que cruza el hueco (piso, techo, paredes, vigas) se estira.
-- Resultado: interior x -25..25, z -7.5..26.5 (50 x 34). Lo nuevo (estantes, gondolas, fachada) ya se arma en medidas nuevas.
---------------------------------------------------------------------
local GROW = {XL = -8.5, XR = 8.5, DX = 5, ZC = 19, DZ = 6}
local function growX(x)
	if x < GROW.XL then
		return x - GROW.DX
	elseif x >= GROW.XR then
		return x + GROW.DX
	end
	return x
end
local function growZ(z)
	return if z >= GROW.ZC then z + GROW.DZ else z
end

-- Mueve (o estira, si es largo y cruza un hueco) una pieza. pinZ: solo se agranda en x (se acomoda a mano en z)
local function growPart(p, pinZ)
	local cf, size = p.CFrame, p.Size
	local pos = cf.Position
	local axes = {cf.RightVector, cf.UpVector, cf.LookVector}
	local dims = {size.X, size.Y, size.Z}
	local newPos = {pos.X, pos.Z}
	for k = 1, 2 do
		local isX = k == 1
		if isX or not pinZ then
			local c = if isX then pos.X else pos.Z
			local grow = if isX then growX else growZ
			local cuts = if isX then {GROW.XL, GROW.XR} else {GROW.ZC}
			local idx = nil
			for i = 1, 3 do
				local comp = if isX then axes[i].X else axes[i].Z
				if math.abs(comp) > 0.999 then
					idx = i
				end
			end
			local stretched = false
			if idx and dims[idx] >= 3 then
				local lo, hi = c - dims[idx] / 2, c + dims[idx] / 2
				for _, cut in ipairs(cuts) do
					if lo < cut - 0.4 and hi > cut + 0.4 then
						local lo2, hi2 = grow(lo), grow(hi)
						dims[idx] = hi2 - lo2
						newPos[k] = (lo2 + hi2) / 2
						stretched = true
						break
					end
				end
			end
			if not stretched then
				newPos[k] = grow(c)
			end
		end
	end
	p.Size = Vector3.new(dims[1], dims[2], dims[3])
	p.CFrame = CFrame.new(newPos[1] - pos.X, 0, newPos[2] - pos.Z) * cf
end

-- Lo que se queda en su z (se acomoda a mano despues) aunque quede del lado del fondo
local PIN_Z = {BackDoorMat = true}
local function growTree(root)
	local list = {}
	if root:IsA("BasePart") then
		table.insert(list, root)
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	for _, p in ipairs(list) do
		local pin = false
		local a = p.Parent
		while a and a ~= root.Parent do
			if PIN_Z[a.Name] then
				pin = true
			end
			a = a.Parent
		end
		growPart(p, pin)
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
-- La tienda (se arma en medidas viejas y growTree la agranda al final): interior FINAL x -25 a 25, z -7.5 a 26.5, techo a 12.
-- El frente sigue en z -8 (la calle, la ventanilla y los clientes no se mueven).
-- Coordenadas clave finales: Sign (0, 10.55, -9); Counter (0, 1.1, -6.5); Spawn (0, 0.1, -2.8); CustomerSpot (0, 0.2, -10);
--   puerta de la bodega x -25.5, z 8.25 a 15.25 (cuarto x -38.5 a -26, z 8 a 26.5); puerta del cuarto frio x 25.5, z 11.25 a 18.25
--   (cuarto x 26 a 38.5, z 11 a 26.5); oficina x 14 a 25, z -7.5 a 0; ventana lateral x -25.5, z -1.3 a 3.3; puerta de servicio
--   x 17 a 22, z 26.5 a 27.5; estante del fondo z 24.9 a 26.5 (x -24.5 a 15.5); gondolas fila de adelante z 1.5 a 9.5
--   (x -18, -9.5, 0, 9.5, 17.5) y de atras z 15.5 a 21.5 (x -18, -9.5, 0, 9.5); fachada en Workspace.Street.Facade.
-- Cuartos: bodega a la izquierda (atras), cuarto frio a la derecha (atras), oficina en la esquina del frente a la derecha.
---------------------------------------------------------------------
local H = 12
local store = model(workspace, "Store")

do
local FLOORC = Color3.fromRGB(150, 146, 136)
slab(store, "Floor", -21, 21, -1, 0, -8.5, 21.5, FLOORC, {Material = TILES})

-- Techo con el hueco de la rejilla de ventilacion (x -6 a -4, z 3.5 a 5.5): por ahi puede bajar The Hollow Man
local ROOF = Color3.fromRGB(62, 58, 54)
slab(store, "Roof", -21, -6, H, H + 1, -8.5, 21.5, ROOF, {Material = CONCRETE})
slab(store, "RoofRight", -4, 21, H, H + 1, -8.5, 21.5, ROOF, {Material = CONCRETE})
slab(store, "RoofVentFront", -6, -4, H, H + 1, -8.5, 3.5, ROOF, {Material = CONCRETE})
slab(store, "RoofVentBack", -6, -4, H, H + 1, 5.5, 21.5, ROOF, {Material = CONCRETE})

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
slab(store, "OfficeWallWest", 8, 9, 0, H, -7.5, 0, OFFICE_WALL, {Material = PLASTER})
slab(store, "OfficeWallSouthWest", 8, 9.25, 0, H, 0, 1, OFFICE_WALL, {Material = PLASTER})
slab(store, "OfficeWallSouthEast", 16.25, 20, 0, H, 0, 1, OFFICE_WALL, {Material = PLASTER})
slab(store, "OfficeLintel", 9.25, 16.25, 9, H, 0, 1, OFFICE_WALL, {Material = PLASTER})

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
		put("Crown", 11.55, 12, 0.14, Color3.fromRGB(196, 186, 160), {Material = PLASTER})
	end
end
wainscot("x", 20.5, -1, {{-20, 12}, {17, 20}})
wainscot("z", -20, 1, {{-7.5, -1.3}, {3.3, 8.25}, {15.25, 20.5}})
wainscot("z", 20, -1, {{-7.5, 11.25}, {18.25, 20.5}})
wainscot("x", -7.5, 1, {{-20, -5}, {5, 20}})
wainscot("x", 1, 1, {{8, 9.25}, {16.25, 20}}) -- oficina: pared del sur por el lado de la tienda
wainscot("z", 8, -1, {{-7.5, 1}})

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
-- Marco de madera por dentro de la ventanilla
for _, f in ipairs({
	{-5.1, -4.9, 1.5, 7.8, "FrameL"}, {4.9, 5.1, 1.5, 7.8, "FrameR"},
}) do
	dslab(store, "WindowTrim" .. f[5], f[1], f[2], f[3], f[4], -7.5, -7.35, TRIM, {Material = Enum.Material.Wood})
end
dslab(store, "WindowTrimTop", -5.1, 5.1, 7.8, 8.05, -7.5, -7.35, TRIM, {Material = Enum.Material.Wood})

-- Repisa de afuera: ahi se suben las mascotas de los clientes para que se vean
part(store, "WindowSill", Vector3.new(10.8, 0.3, 1.0), Vector3.new(0, 1.35, -9.0), Color3.fromRGB(120, 116, 108), {Material = CONCRETE})
for _, x in ipairs({-4.6, 4.6}) do
	deco(store, "SillBracket", Vector3.new(0.2, 0.6, 0.8), Vector3.new(x, 0.95, -8.95), METAL, {Material = Enum.Material.Metal})
end

-- Cortina metalica enrollable. Se arma cerrada (cubre la ventanilla); StoreService la enrolla al empezar.
deco(store, "ShutterBox", Vector3.new(11, 0.7, 0.5), Vector3.new(0, 8.0, -8.78), Color3.fromRGB(80, 84, 88), {Material = Enum.Material.Metal})
part(store, "Shutter", Vector3.new(10.6, 6.45, 0.12), Vector3.new(0, 4.725, -8.6), Color3.fromRGB(105, 108, 112), {Material = Enum.Material.CorrodedMetal})

-- Mostrador largo (16) y bajo (2.2) para que no tape al cliente; cuaderno y nota (la caja y el gato se arman mas abajo)
part(store, "Counter", Vector3.new(16, 2.2, 2), Vector3.new(0, 1.1, -6.5), WOOD, {Material = Enum.Material.Wood})
deco(store, "CounterTop", Vector3.new(16.2, 0.12, 2.2), Vector3.new(0, 2.26, -6.5), Color3.fromRGB(70, 62, 55), {Material = Enum.Material.Granite})
for i, x in ipairs({-6, -2, 2, 6}) do
	dslab(store, "CounterPanel" .. i, x - 1.6, x + 1.6, 0.45, 2.0, -5.52, -5.47, Color3.fromRGB(80, 56, 38), {Material = Enum.Material.Wood})
end
part(store, "TabBookProp", Vector3.new(1.2, 0.15, 1.6), Vector3.new(2.5, 2.395, -6.5), Color3.fromRGB(196, 170, 100), {Material = Enum.Material.Fabric})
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

-- (Estantes del fondo, productos y gondolas: se arman mas abajo, con las medidas nuevas, despues de agrandar la tienda)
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
-- Pieza delgada de a hasta b (palos, cables)
local function rod(parent, name, a, b, thick, color, props)
	local d = b - a
	local mid = (a + b) / 2
	local cf = if math.abs(d.X) + math.abs(d.Z) < 1e-3 then CFrame.new(mid) else CFrame.lookAt(mid, b) * CFrame.Angles(math.rad(90), 0, 0)
	return piece(parent, name, Vector3.new(thick, d.Magnitude, thick), cf, color, props)
end

---------------------------------------------------------------------
-- Reloj de pared de agujas (aro de madera, bronce, numeros 1-12, tres agujas con forma y vidrio rajado).
-- StoreService.SetWallClock mueve "HourHand", "MinuteHand" y "SecondHand" a partir de la pieza "Face".
---------------------------------------------------------------------
do
local clock = model(store, "WallClock")
local clockCF = facing(Vector3.new(-10, 8.9, -7.42), INSIDE)
local rim = piece(clock, "Rim", Vector3.new(0.2, 3.5, 3.5), clockCF * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(45, 32, 24), {Material = Enum.Material.Wood})
rim.Shape = Enum.PartType.Cylinder
local brass = piece(clock, "Brass", Vector3.new(0.08, 3.15, 3.15), clockCF * CFrame.new(0, 0, -0.1) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(150, 118, 58), {Material = Enum.Material.Metal})
brass.Shape = Enum.PartType.Cylinder
local face = piece(clock, "Face", Vector3.new(0.06, 2.95, 2.95), clockCF * CFrame.new(0, 0, -0.07) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(206, 194, 160))
face.Shape = Enum.PartType.Cylinder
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
guiFrame(dialGui, "Stain", UDim2.fromScale(0.55, 0.58), UDim2.fromScale(0.3, 0.22), Color3.fromRGB(110, 82, 45), 0.78, 1)
guiFrame(dialGui, "Stain2", UDim2.fromScale(0.15, 0.2), UDim2.fromScale(0.18, 0.14), Color3.fromRGB(90, 70, 40), 0.82, 1)

-- Agujas: la pieza es invisible y la forma (rombo en la punta, cola) va dibujada en su cara
local function clockHand(name, w, len, z, shape)
	local p = piece(clock, name, Vector3.new(w, len, 0.03), clockCF, Color3.fromRGB(20, 16, 14), {Transparency = 1})
	local g = frontGui(p, 150, 0.7)
	local ink = Color3.fromRGB(20, 16, 14)
	shape(g, ink)
	return p
end
local hourHand = clockHand("HourHand", 0.42, 1.0, -0.15, function(g, ink)
	guiFrame(g, "Shaft", UDim2.new(0.5, -5, 0.2, 0), UDim2.new(0, 10, 0.78, 0), ink)
	local d = guiFrame(g, "Leaf", UDim2.new(0.5, -15, 0.22, -15), UDim2.fromOffset(30, 30), ink, 0, nil, 45)
	d.Position = UDim2.new(0.5, -15, 0.2, 0)
end)
local minuteHand = clockHand("MinuteHand", 0.3, 1.4, -0.17, function(g, ink)
	guiFrame(g, "Shaft", UDim2.new(0.5, -3, 0.12, 0), UDim2.new(0, 6, 0.86, 0), ink)
	guiFrame(g, "Tip", UDim2.new(0.5, -9, 0.05, 0), UDim2.fromOffset(18, 18), ink, 0, nil, 45)
end)
local secondHand = clockHand("SecondHand", 0.14, 1.5, -0.19, function(g)
	local red = Color3.fromRGB(165, 30, 25)
	guiFrame(g, "Needle", UDim2.new(0.5, -1, 0, 0), UDim2.new(0, 2, 1, 0), red)
	guiFrame(g, "Weight", UDim2.new(0.5, -4, 0.9, 0), UDim2.fromOffset(8, 8), red, 0, 1)
end)
-- Mismas cuentas que StoreService.SetWallClock: arranca en 10:00
hourHand.CFrame = clockCF * CFrame.Angles(0, 0, 10 / 12 * math.pi * 2) * CFrame.new(0, hourHand.Size.Y / 2 - 0.04, -0.15)
minuteHand.CFrame = clockCF * CFrame.new(0, minuteHand.Size.Y / 2 - 0.04, -0.17)
secondHand.CFrame = clockCF * CFrame.new(0, secondHand.Size.Y / 2 - 0.2, -0.19)
local cap = piece(clock, "Cap", Vector3.new(0.05, 0.2, 0.2), clockCF * CFrame.new(0, 0, -0.21) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(150, 118, 58), {Material = Enum.Material.Metal})
cap.Shape = Enum.PartType.Cylinder
local clockGlass = piece(clock, "Glass", Vector3.new(0.03, 3.0, 3.0), clockCF * CFrame.new(0, 0, -0.24) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(220, 230, 235),
	{Material = Enum.Material.Glass, Transparency = 0.86})
clockGlass.Shape = Enum.PartType.Cylinder
piece(clock, "Crack", Vector3.new(0.02, 1.5, 0.02), clockCF * CFrame.new(0.45, 0.35, -0.26) * CFrame.Angles(0, 0, math.rad(35)), Color3.fromRGB(230, 235, 240), {Transparency = 0.4})
piece(clock, "Crack2", Vector3.new(0.02, 0.8, 0.02), clockCF * CFrame.new(0.08, 0.85, -0.26) * CFrame.Angles(0, 0, math.rad(-20)), Color3.fromRGB(230, 235, 240), {Transparency = 0.4})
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
-- Pared izquierda: pizarra de precios, foto y vela (miran hacia +X). El calendario va en la pared derecha.
---------------------------------------------------------------------
do
	local snap = snapshot({store})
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
	moveNew(snap, Vector3.new(-8, 1.2, -0.3))
end

-- Calendario en la pared derecha, encima del refri (mira hacia -X)
do
	local snap = snapshot({store})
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
	moveNew(snap, Vector3.new(8, 3.9, 7.4))
end

do
	local snap = snapshot({store})
	local photo = part(store, "Photo", Vector3.new(0.2, 2, 1.6), Vector3.new(-11.9, 6.2, 3.4), Color3.fromRGB(80, 55, 38), {Material = Enum.Material.Wood})
	surfaceText(photo, Enum.NormalId.Right, "Ms. Alice :)", Color3.fromRGB(205, 192, 162), Color3.fromRGB(55, 38, 28))
	moveNew(snap, Vector3.new(-8, 0, 3.6))
end

local FR_Z0, FR_Z1 = 4.6, 11.2
local FR_LEN = FR_Z1 - FR_Z0
local FR_ZC = (FR_Z0 + FR_Z1) / 2
-- Refri de bebidas contra la pared derecha, con tres puertas de vidrio (el frente mira hacia -X). "Fridge" es el volumen
-- de vidrio (las anomalias lo usan); alrededor va el gabinete, adentro repisas con botellas y latas.
do
local fridge = part(store, "Fridge", Vector3.new(2.6, 7.2, FR_LEN), Vector3.new(18.7, 3.7, FR_ZC), Color3.fromRGB(185, 210, 225),
	{Material = Enum.Material.Glass, Transparency = 0.72, CanCollide = true, CastShadow = false})
fridge.Reflectance = 0.12
local fridgeAsset = nil
for k = 0, 2 do
	local zc = FR_Z0 + FR_LEN / 6 + k * FR_LEN / 3
	local m = assetProp(store, "FridgeModel" .. (k + 1), "Fridge", Vector3.new(2.5, 7.4, FR_LEN / 3 - 0.1), facing(Vector3.new(18.7, 0, zc), Vector3.new(-1, 0, 0)), false)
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
	-- Marco de las tres puertas de vidrio y sus jaladeras
	for k = 0, 3 do
		piece(cab, "DoorFrame", Vector3.new(0.12, 6.2, 0.16), CFrame.new(17.47, 3.6, FR_Z0 + k * FR_LEN / 3), TRIMC, {Material = Enum.Material.Metal})
	end
	for _, y in ipairs({0.55, 6.65}) do
		piece(cab, "DoorFrame", Vector3.new(0.12, 0.16, FR_LEN), CFrame.new(17.47, y, FR_ZC), TRIMC, {Material = Enum.Material.Metal})
	end
	for k = 0, 2 do
		local zc = FR_Z0 + FR_LEN / 6 + k * FR_LEN / 3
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
	local n = math.floor((FR_LEN - 0.8) / 0.6)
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

do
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
part(store, "Hook", Vector3.new(0.15, 0.4, 0.15), Vector3.new(5.5, 7.6, -7.4), METAL, {Material = Enum.Material.Metal})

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

-- Cajas de carton apiladas en la esquina del frente, con cinta y letreros
if not assetProp(clutter, "BoxStack1", "Boxes", Vector3.new(2.0, 2.8, 1.8), facing(Vector3.new(11.0, 0, -6.5), Vector3.new(-1, 0, 0)), true) then
	local boxes = model(clutter, "BoxStack1")
	local b1 = propPiece(boxes, "Box", Vector3.new(1.8, 1.6, 2), CFrame.new(11.0, 0.8, -6.5), CARDBOARD, {Material = Enum.Material.Cardboard, CanCollide = true})
	boxes.PrimaryPart = b1
	local b2CF = CFrame.new(10.95, 2.2, -6.6) * CFrame.Angles(0, math.rad(14), 0)
	local b2 = propPiece(boxes, "Box", Vector3.new(1.4, 1.2, 1.5), b2CF, Color3.fromRGB(135, 100, 65), {Material = Enum.Material.Cardboard, CanCollide = true})
	piece(boxes, "Tape", Vector3.new(1.81, 0.02, 0.3), CFrame.new(11.0, 1.61, -6.5), Color3.fromRGB(196, 170, 120), {Transparency = 0.2})
	piece(boxes, "Tape", Vector3.new(1.41, 0.02, 0.28), b2CF * CFrame.new(0, 0.61, 0), Color3.fromRGB(196, 170, 120), {Transparency = 0.2})
	local l1, g1 = surfaceText(b1, Enum.NormalId.Right, "FRAGILE\nHANDLE WITH CARE", CARDBOARD, Color3.fromRGB(150, 30, 25), SIGN_FONT)
	l1.BackgroundTransparency = 1
	l1.Size = UDim2.fromScale(0.7, 0.35)
	l1.Position = UDim2.fromScale(0.15, 0.2)
	set(g1, "LightInfluence", 1)
	local l2, g2 = surfaceText(b2, Enum.NormalId.Right, "THIS SIDE UP", Color3.fromRGB(135, 100, 65), Color3.fromRGB(40, 30, 20), TAG_FONT)
	l2.BackgroundTransparency = 1
	l2.Size = UDim2.fromScale(0.8, 0.25)
	l2.Position = UDim2.fromScale(0.1, 0.1)
	set(g2, "LightInfluence", 1)
	deco(clutter, "FlatBox", Vector3.new(0.1, 1.6, 1.9), Vector3.new(11.8, 0.7, -4.75), CARDBOARD, {Material = Enum.Material.Cardboard, Size = Vector3.new(0.1, 1.4, 1.4), CFrame = CFrame.new(11.8, 0.7, -4.75) * CFrame.Angles(0, 0, math.rad(-8))})
end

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
moveTree(rack, Vector3.new(-8, 0, 3.6))
end

-- Tele vieja en la pared derecha, sin señal (AtmosphereController anima la estatica). Su luz esta en Store.Lights.
local tvCF
do
local tv = model(clutter, "WallTV")
tvCF = facing(Vector3.new(11.45, 7.7, -5.8), Vector3.new(-1, -0.2, 0).Unit)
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
moveTree(tv, Vector3.new(8, 1.6, 8.4))
tvCF = CFrame.new(8, 1.6, 8.4) * tvCF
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
pointLight(lamp, 26, 1.0, Color3.fromRGB(255, 226, 180))
end

local lights = folder(store, "Lights")
local fixture -- se usa tambien despues de agrandar la tienda
do

-- Luminaria fluorescente con carcasa de metal; si trae luz, va en el tubo (que es la pieza que se apaga)
function fixture(name, pos, len, light)
	deco(lights, name .. "Housing", Vector3.new(len + 0.3, 0.2, 0.8), pos + Vector3.new(0, 0.2, 0), Color3.fromRGB(70, 72, 74), {Material = Enum.Material.Metal})
	local tube = deco(lights, name, Vector3.new(len, 0.12, 0.45), pos, Color3.fromRGB(236, 242, 250), {Material = Enum.Material.Neon, CastShadow = false})
	if light then
		local sl = Instance.new("SpotLight")
		sl.Face = Enum.NormalId.Bottom
		sl.Angle = light.Angle or 125
		sl.Range = light.Range or 20
		sl.Brightness = light.Brightness or 0.85
		sl.Color = light.Color or Color3.fromRGB(240, 244, 250)
		sl.Shadows = light.Shadows == true
		sl.Parent = tube
	end
	return tube
end
fixture("AisleLightA", Vector3.new(-4.75, 11.65, 9), 5, {})
fixture("AisleLightB", Vector3.new(4.75, 11.65, 9), 5, {})
fixture("LaneLightL", Vector3.new(-15, 11.65, 3), 4, {Range = 18, Brightness = 0.8})
fixture("LaneLightR", Vector3.new(15, 11.65, 4.5), 4, {Range = 18, Brightness = 0.8})
local shelfBulb = deco(lights, "ShelfBulb", Vector3.new(0.5, 0.5, 0.5), Vector3.new(9, 11.2, 14), Color3.fromRGB(255, 205, 140), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
pointLight(shelfBulb, 14, 0.45, Color3.fromRGB(255, 195, 130), false)

local counterSpot = deco(lights, "CounterSpot", Vector3.new(0.8, 0.25, 0.8), Vector3.new(0, 11.75, -4.8), Color3.fromRGB(50, 50, 52), {Material = Enum.Material.Metal, CastShadow = false})
local spot = Instance.new("SpotLight")
spot.Face = Enum.NormalId.Bottom
spot.Angle = 62
spot.Range = 17
spot.Brightness = 1.15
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
-- Tira de luz fria adentro del refri, detras de los marcos
for k = 0, 3 do
	local strip = deco(lights, if k == 1 then "FridgeGlow" else "FridgeStrip", Vector3.new(0.06, 5.9, 0.06), Vector3.new(17.56, 3.6, FR_Z0 + k * FR_LEN / 3), Color3.fromRGB(205, 232, 255), {Material = Enum.Material.Neon, CastShadow = false})
	if k == 1 then
		pointLight(strip, 8, 0.8, Color3.fromRGB(185, 218, 255), false)
	end
end
-- Tubo fluorescente viejo en la esquina del fondo (AtmosphereController lo hace fallar)
deco(lights, "FlickerTubeHousing", Vector3.new(4.3, 0.18, 0.55), Vector3.new(-15, 11.9, 14.5), Color3.fromRGB(70, 72, 74), {Material = Enum.Material.Metal})
local flickerTube = deco(lights, "FlickerTube", Vector3.new(4, 0.14, 0.14), Vector3.new(-15, 11.75, 14.5), Color3.fromRGB(225, 236, 250), {Material = Enum.Material.Neon, CastShadow = false})
local ft = Instance.new("SpotLight")
ft.Face = Enum.NormalId.Bottom
ft.Angle = 115
ft.Range = 15
ft.Brightness = 0.75
ft.Color = Color3.fromRGB(215, 230, 255)
ft.Shadows = true
ft.Parent = flickerTube
-- Letrero de salida sobre la puerta de servicio (verde, sin sombras)
local exitSign = deco(lights, "ExitSign", Vector3.new(1.1, 0.45, 0.12), Vector3.new(14.5, 10.2, 20.42), Color3.fromRGB(30, 34, 32))
local exitLabel, exitGui = surfaceText(exitSign, Enum.NormalId.Front, "EXIT", Color3.fromRGB(30, 34, 32), Color3.fromRGB(90, 255, 140), SIGN_FONT)
exitLabel.BackgroundTransparency = 1
set(exitGui, "LightInfluence", 0)
pointLight(exitSign, 7, 0.35, Color3.fromRGB(70, 255, 130), false)
-- Resplandor azulado de la tele sin señal
local tvGlow = deco(lights, "TVGlow", Vector3.new(0.2, 0.2, 0.2), (tvCF * CFrame.new(0, 0, -0.7)).Position, Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
pointLight(tvGlow, 10, 0.5, Color3.fromRGB(150, 175, 215), false)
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
slab(bodega, "Roof", -34.5, -21, H, H + 1, 7, 21.5, Color3.fromRGB(55, 52, 48), {Material = CONCRETE})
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
	deco(bodega, "UpperBox" .. i, Vector3.new(1.5, 0.8, 1.0), Vector3.new(x, 4.7, 19.9), if i % 2 == 0 then CARDBOARD else Color3.fromRGB(135, 100, 65), {Material = Enum.Material.Cardboard})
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
	deco(bodega, "RackBox" .. i, Vector3.new(1.1, 0.9 + (i % 2) * 0.3, 1.3), Vector3.new(-32.7, y + 0.55, 10 + math.floor(i / 3) * 2.4 + (i % 3) * 0.4), if i % 2 == 0 then CARDBOARD else Color3.fromRGB(135, 100, 65), {Material = Enum.Material.Cardboard})
end
for i, pos in ipairs({Vector3.new(-30, 1, 9.8), Vector3.new(-30.3, 3, 10), Vector3.new(-26.5, 1, 10)}) do
	part(bodega, "Box" .. i, Vector3.new(2, 2, 2), pos, CARDBOARD, {Material = Enum.Material.Cardboard, CFrame = CFrame.new(pos) * CFrame.Angles(0, math.rad((i * 23) % 17 - 8), 0)})
end
deco(bodega, "Sacks", Vector3.new(2.4, 1, 1.6), Vector3.new(-32, 0.5, 18), Color3.fromRGB(170, 155, 120), {Material = Enum.Material.Fabric})
deco(bodega, "Sacks2", Vector3.new(2.2, 0.9, 1.5), Vector3.new(-32.1, 1.45, 18.1), Color3.fromRGB(160, 145, 110), {Material = Enum.Material.Fabric, CFrame = CFrame.new(-32.1, 1.45, 18.1) * CFrame.Angles(0, math.rad(12), 0)})
standing(bodega, "Barrel", 2.8, 1.8, CFrame.new(-23.2, 1.4, 16.2), Color3.fromRGB(46, 62, 74), {Material = Enum.Material.Metal})
standing(bodega, "BarrelBand", 0.12, 1.84, CFrame.new(-23.2, 2.2, 16.2), Color3.fromRGB(30, 40, 48), {Material = Enum.Material.Metal})
solid(bodega, "BarrelBox", Vector3.new(1.8, 2.8, 1.8), Vector3.new(-23.2, 1.4, 16.2))
for i, x in ipairs({-29, -25.4}) do
	deco(bodega, "Pallet" .. i, Vector3.new(3.2, 0.3, 2.6), Vector3.new(x, 0.15, 14), Color3.fromRGB(150, 120, 80), {Material = Enum.Material.WoodPlanks})
	deco(bodega, "PalletBox" .. i, Vector3.new(2.6, 1.8, 2.0), Vector3.new(x, 1.2, 14), CARDBOARD, {Material = Enum.Material.Cardboard})
end
textPanel(bodega, "RackSign", Vector3.new(5, 0.9, 0.08), facing(Vector3.new(-27.5, 6.6, 20.44), Vector3.new(0, 0, -1)), Color3.fromRGB(30, 34, 38), Color3.fromRGB(240, 230, 200), "SOUP & COFFEE", SIGN_FONT)
local bodegaLamp = part(bodega, "Bulb", Vector3.new(0.6, 0.6, 0.6), Vector3.new(-27.5, 11.3, 14), Color3.fromRGB(255, 215, 150), {Material = Enum.Material.Neon, CanCollide = false, Shape = Enum.PartType.Ball, CastShadow = false})
deco(bodega, "BulbCord", Vector3.new(0.05, 1.4, 0.05), Vector3.new(-27.5, 11.9, 14), Color3.fromRGB(20, 20, 20))
pointLight(bodegaLamp, 18, 0.75, Color3.fromRGB(255, 200, 140), false)
local bodegaDoor = door(bodega, Vector3.new(-20.5, 4.5, 11.75), Color3.fromRGB(90, 62, 42))
zone(bodega, "Zone", Vector3.new(12.5, 12, 12.5), Vector3.new(-27.25, 6, 14.25))
part(bodega, "DoorPoint", Vector3.new(1, 1, 1), Vector3.new(-20.5, 0.5, 11.75), Color3.new(1, 0, 0), {Transparency = 1, CanCollide = false, CanQuery = false})
doorFrameZ(store, -20, 1, 8.25, 15.25, 9)
end

do
local cooler = folder(rooms, "Cooler")
slab(cooler, "Floor", 21, 34.5, -1, 0, 10, 21.5, Color3.fromRGB(110, 125, 135), {Material = Enum.Material.DiamondPlate})
slab(cooler, "Roof", 21, 34.5, H, H + 1, 10, 21.5, Color3.fromRGB(55, 58, 62), {Material = CONCRETE})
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
for i = 0, 5 do
	deco(cooler, "SodaCrate" .. i, Vector3.new(1.2, 0.8, 1.1), Vector3.new(23.8 + i * 1.3, if i < 3 then 1.5 else 3.1, 19.8), Color3.fromRGB(190, 60, 50), {Material = Enum.Material.Plastic})
end
textPanel(cooler, "RackSign", Vector3.new(5, 0.9, 0.08), facing(Vector3.new(33.44, 6.4, 15.9), Vector3.new(-1, 0, 0)), Color3.fromRGB(20, 60, 100), Color3.fromRGB(240, 245, 250), "MILK & EGGS", SIGN_FONT)
local coolerLamp = part(cooler, "Bulb", Vector3.new(3, 0.2, 0.5), Vector3.new(27, 11.8, 15.75), Color3.fromRGB(200, 230, 255), {Material = Enum.Material.Neon, CanCollide = false, CastShadow = false})
pointLight(coolerLamp, 18, 0.6, Color3.fromRGB(165, 205, 255), false)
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
textPanel(doorSigns, "StoreroomHide", Vector3.new(1.8, 1.2, 0.02), facing(Vector3.new(-19.95, 6.0, 17.6), Vector3.new(1, 0, 0)),
	WALL, Color3.fromRGB(185, 40, 30), "HIDE HERE\nSHUT THE DOOR", TYPE_FONT, {Transparent = true, LightInfluence = 0.5})
textPanel(doorSigns, "CoolerHide", Vector3.new(1.8, 1.2, 0.02), facing(Vector3.new(19.95, 6.0, 19.4), Vector3.new(-1, 0, 0)),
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
-- Oficina de Ms. Alice (esquina del frente a la derecha, x 9 a 20 y z -7.5 a 0). La puerta de 7 x 9 se queda abierta,
-- pegada a la pared de oeste, para no estorbar. Esta dentro de la zona "Shop": The Hollow Man y los jugadores pueden entrar.
---------------------------------------------------------------------
do
local office = folder(store, "Office")
dslab(office, "OfficeFloor", 9, 20, 0, 0.03, -7.5, 0, Color3.fromRGB(92, 66, 46), {Material = WOODP})
wainscot("z", 9, 1, {{-7.5, 0}})
wainscot("x", 0, -1, {{16.25, 20}})
do
	-- Marco de la puerta por el lado de la tienda y la hoja abierta contra la pared de oeste
	dslab(office, "OfficeJamb", 9.07, 9.25, 0, 9.2, 1, 1.14, TRIM, {Material = Enum.Material.Wood})
	dslab(office, "OfficeJamb", 16.25, 16.43, 0, 9.2, 1, 1.14, TRIM, {Material = Enum.Material.Wood})
	dslab(office, "OfficeHeader", 9.07, 16.43, 9, 9.2, 1, 1.14, TRIM, {Material = Enum.Material.Wood})
	local od = door(office, Vector3.zero, Color3.fromRGB(104, 72, 48))
	od.Name = "OfficeDoor"
	od:SetAttribute("Open", nil)
	local closedCF = CFrame.new(12.75, 4.5, 0.5) * CFrame.Angles(0, math.rad(90), 0)
	od.CFrame = closedCF * CFrame.new(0, 0, -3.5) * CFrame.Angles(0, math.rad(90), 0) * CFrame.new(0, 0, 3.5)
	od.CanCollide = false
	textPanel(office, "OfficeSign", Vector3.new(3.4, 1.1, 0.08), facing(Vector3.new(12.75, 10.5, 1.08), INSIDE),
		Color3.fromRGB(30, 34, 38), Color3.fromRGB(240, 230, 200), "OFFICE\nSTAFF ONLY", SIGN_FONT, {LightInfluence = 0.25, Brightness = 1.5})
end

-- Escritorio contra la pared del frente (el monitor de camaras mira hacia la silla)
local deskCF = facing(Vector3.new(15.2, 0, -6.2), INSIDE)
furniture(office, "OfficeDesk", "OfficeDesk", Vector3.new(6.2, 2.8, 2.6), deskCF, true, function(m, cf)
	local WOODD = Color3.fromRGB(88, 60, 40)
	piece(m, "Top", Vector3.new(6.2, 0.2, 2.6), cf * CFrame.new(0, 2.7, 0), WOODD, {Material = Enum.Material.Wood})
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
	pointLight(mg, 9, 0.4, Color3.fromRGB(130, 175, 220), false)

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
	pointLight(bulb, 11, 0.85, Color3.fromRGB(255, 205, 140), false)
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
	local frame = piece(m, "Frame", Vector3.new(4.6, 2.8, 0.14), cf * CFrame.new(0, 1.4, 0), Color3.fromRGB(86, 58, 38), {Material = Enum.Material.Wood})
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

-- Calendario de la oficina
do
	local cal = piece(office, "OfficeCalendar", Vector3.new(1.4, 1.9, 0.05), facing(Vector3.new(19.1, 5.4, -7.44), INSIDE), Color3.fromRGB(226, 218, 200))
	local cg = frontGui(cal, 90, 0.7)
	guiFrame(cg, "Top", UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.3), Color3.fromRGB(150, 28, 26))
	guiLabel(cg, "Month", "DEC", UDim2.fromScale(0.1, 0.03), UDim2.fromScale(0.8, 0.24), Color3.fromRGB(240, 232, 214), SIGN_FONT)
	for d = 0, 27 do
		guiFrame(cg, "Day", UDim2.fromScale(0.08 + (d % 7) * 0.125, 0.4 + math.floor(d / 7) * 0.14), UDim2.fromScale(0.08, 0.06), if d < 19 then Color3.fromRGB(150, 28, 26) else Color3.fromRGB(70, 66, 60))
	end
end

-- Caja de fusibles (la usa el monstruo que corta la luz). Marcador: Store.Markers.FuseBox
local fuse = model(store, "FuseBox")
local fuseCF = facing(Vector3.new(10.9, 5.3, -7.25), INSIDE)
do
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
	rod(fuse, "Conduit", fuseCF.Position + Vector3.new(0, 1.2, 0.1), Vector3.new(10.9, H - 0.02, -7.3), 0.22, Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
end

-- Sofa viejo contra la pared de la derecha (mira hacia -X)
furniture(office, "Couch", "Couch", Vector3.new(3.8, 2.8, 2.3), facing(Vector3.new(18.9, 0, -3.2), Vector3.new(-1, 0, 0)), true, function(m, cf)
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

-- Caja fuerte en la esquina del frente y archivero junto a la pared del sur
furniture(office, "Safe", "Safe", Vector3.new(1.7, 2.6, 1.7), facing(Vector3.new(19.1, 0, -6.6), INSIDE), true, function(m, cf)
	local S = Color3.fromRGB(46, 50, 56)
	piece(m, "Body", Vector3.new(1.7, 2.6, 1.7), cf * CFrame.new(0, 1.3, 0), S, {Material = Enum.Material.Metal})
	piece(m, "Door", Vector3.new(1.45, 2.35, 0.08), cf * CFrame.new(0, 1.3, -0.88), Color3.fromRGB(64, 68, 76), {Material = Enum.Material.Metal})
	frontDisc(m, "Dial", 0.1, 0.55, cf * CFrame.new(0, 1.55, -0.95), Color3.fromRGB(190, 192, 196), {Material = Enum.Material.Metal})
	piece(m, "Handle", Vector3.new(0.12, 0.7, 0.12), cf * CFrame.new(0.4, 0.8, -0.96), Color3.fromRGB(185, 160, 90), {Material = Enum.Material.Metal})
end)
furniture(office, "FilingCabinet", "FilingCabinet", Vector3.new(1.9, 4.2, 1.5), facing(Vector3.new(18.5, 0, -0.85), Vector3.new(0, 0, -1)), true, function(m, cf)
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
	local tcf = facing(Vector3.new(10.7, 0, -1.3), Vector3.new(1, 0, 0))
	local t = model(office, "CoffeeTable")
	piece(t, "Top", Vector3.new(1.8, 0.15, 2.4), tcf * CFrame.new(0, 1.6, 0), Color3.fromRGB(84, 60, 42), {Material = Enum.Material.Wood})
	for _, o in ipairs({{-0.75, -1.05}, {0.75, -1.05}, {-0.75, 1.05}, {0.75, 1.05}}) do
		piece(t, "Leg", Vector3.new(0.14, 1.55, 0.14), tcf * CFrame.new(o[1], 0.78, o[2]), Color3.fromRGB(70, 50, 36), {Material = Enum.Material.Wood})
	end
	solidAt(t, "Collision", Vector3.new(1.8, 1.7, 2.4), CFrame.new(10.7, 0.85, -1.3))
	furniture(office, "OfficeCoffee", "CoffeeMachine", Vector3.new(0.9, 1.4, 0.9), facing(Vector3.new(10.6, 1.68, -1.8), Vector3.new(1, 0, 0)), false, function(m, cf)
		local BLACK = Color3.fromRGB(28, 28, 30)
		piece(m, "Base", Vector3.new(0.85, 0.12, 0.85), cf * CFrame.new(0, 0.06, 0), BLACK)
		piece(m, "Tower", Vector3.new(0.85, 1.0, 0.35), cf * CFrame.new(0, 0.6, 0.25), BLACK)
		piece(m, "Head", Vector3.new(0.85, 0.3, 0.85), cf * CFrame.new(0, 1.2, 0), BLACK)
		piece(m, "Carafe", Vector3.new(0.46, 0.55, 0.46), cf * CFrame.new(0, 0.4, -0.1), Color3.fromRGB(200, 215, 220), {Material = Enum.Material.Glass, Transparency = 0.55})
		m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
	end)
	standing(office, "OfficeMug", 0.35, 0.28, CFrame.new(10.7, 1.85, -0.6), Color3.fromRGB(186, 60, 50))
end

-- Luz de la oficina (foco con cable) y alfombra
local officeBulb = deco(lights, "OfficeBulb", Vector3.new(0.6, 0.6, 0.6), Vector3.new(14.5, 10.9, -3.5), Color3.fromRGB(255, 214, 150), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
deco(office, "OfficeBulbCord", Vector3.new(0.05, 1.2, 0.05), Vector3.new(14.5, 11.5, -3.5), Color3.fromRGB(20, 20, 20))
pointLight(officeBulb, 17, 0.8, Color3.fromRGB(255, 200, 140), false)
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
rug("OfficeRug", 14.5, -3.6, 7, 4.6, Color3.fromRGB(46, 70, 66), Color3.fromRGB(176, 150, 96))
rug("LaneRug", -4.75, -1.0, 3.2, 2, Color3.fromRGB(70, 56, 46), Color3.fromRGB(150, 130, 96))

-- Letrero de "wet floor" (A-frame amarillo con charco)
furniture(decor, "WetFloorSign", "WetFloorSign", Vector3.new(1.3, 2.2, 1.1), CFrame.new(-4.6, 0, 10.9) * CFrame.Angles(0, math.rad(25), 0), false, function(m, cf)
	local YELLOW = Color3.fromRGB(235, 200, 30)
	for _, s in ipairs({-1, 1}) do
		local p = piece(m, "Panel", Vector3.new(1.2, 2.1, 0.06), cf * CFrame.new(0, 1.05, s * 0.28) * CFrame.Angles(math.rad(-s * 10), 0, 0), YELLOW, {Material = Enum.Material.Plastic})
		local l, g = surfaceText(p, if s < 0 then Enum.NormalId.Front else Enum.NormalId.Back, "CAUTION\nWET FLOOR", YELLOW, Color3.fromRGB(30, 28, 20), SIGN_FONT)
		set(g, "LightInfluence", 0.6)
	end
	standing(m, "Spill", 0.03, 3.4, cf * CFrame.new(0, 0.02, -0.4), Color3.fromRGB(20, 24, 30), {Material = Enum.Material.Glass, Transparency = 0.2})
	m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
end)

-- Balde amarillo con trapeador, junto a la pared izquierda
furniture(decor, "MopBucket", "MopBucket", Vector3.new(1.6, 4.8, 1.6), CFrame.new(-17.4, 0, 4.2), false, function(m, cf)
	local P = cf.Position
	standing(m, "Bucket", 1.3, 1.5, cf * CFrame.new(0, 0.65, 0), Color3.fromRGB(215, 175, 40), {Material = Enum.Material.Plastic})
	standing(m, "Water", 0.04, 1.3, cf * CFrame.new(0, 1.2, 0), Color3.fromRGB(26, 34, 40), {Material = Enum.Material.Glass, Transparency = 0.2})
	piece(m, "Wringer", Vector3.new(0.9, 0.5, 0.4), cf * CFrame.new(0, 1.45, 0.65), Color3.fromRGB(190, 150, 30))
	rod(m, "MopStick", P + Vector3.new(0.1, 1.0, 0.2), P + Vector3.new(0.9, 4.6, 1.5), 0.12, Color3.fromRGB(150, 115, 70), {Material = Enum.Material.Wood})
	piece(m, "MopHead", Vector3.new(0.9, 0.5, 0.5), CFrame.new(P + Vector3.new(0.1, 1.1, 0.2)) * CFrame.Angles(0.3, 0.3, 0), Color3.fromRGB(205, 202, 190), {Material = Enum.Material.Fabric})
	m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart")
end)

-- Cajero automatico contra la pared del fondo, a la derecha de la puerta de servicio
furniture(decor, "ATM", "ATM", Vector3.new(1.8, 4.0, 1.5), facing(Vector3.new(18.8, 0, 19.7), Vector3.new(0, 0, -1)), true, function(m, cf)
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
	local g = deco(lights, "ATMGlow", Vector3.new(0.2, 0.2, 0.2), Vector3.new(18.8, 3.2, 18.4), Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
	pointLight(g, 7, 0.35, Color3.fromRGB(120, 210, 190), false)
end

-- Maquina de hielo en la pared derecha (mira hacia -X)
furniture(decor, "IceMachine", "IceMachine", Vector3.new(2.3, 3.8, 1.5), facing(Vector3.new(19.2, 0, 3.0), Vector3.new(-1, 0, 0)), true, function(m, cf)
	local body = piece(m, "Body", Vector3.new(2.2, 3.7, 1.4), cf * CFrame.new(0, 1.85, 0.05), Color3.fromRGB(196, 202, 208), {Material = Enum.Material.Metal})
	m.PrimaryPart = body
	piece(m, "Hopper", Vector3.new(2.0, 1.3, 0.08), cf * CFrame.new(0, 2.95, -0.7), Color3.fromRGB(150, 195, 225), {Material = Enum.Material.Glass, Transparency = 0.35})
	piece(m, "Chute", Vector3.new(0.9, 0.5, 0.3), cf * CFrame.new(0, 1.65, -0.78), Color3.fromRGB(60, 62, 66), {Material = Enum.Material.Metal})
	piece(m, "Handle", Vector3.new(1.4, 0.1, 0.12), cf * CFrame.new(0, 1.1, -0.78), Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
	textPanel(m, "IceSign", Vector3.new(1.8, 0.5, 0.04), cf * CFrame.new(0, 3.55, -0.72), Color3.fromRGB(28, 80, 150), Color3.fromRGB(240, 245, 250), "PACKAGED ICE", SIGN_FONT)
end)

-- Congelador horizontal de helados, pegado a la pared izquierda (mira hacia +X)
furniture(decor, "Freezer", "Freezer", Vector3.new(4.2, 3.1, 2.6), facing(Vector3.new(-18.45, 0, 17.4), Vector3.new(1, 0, 0)), true, function(m, cf)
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

-- Revistero de alambre giratorio
furniture(decor, "MagazineRack", "MagazineRack", Vector3.new(1.6, 4.8, 1.6), CFrame.new(-16.8, 0, 7.0), true, function(m, cf)
	standing(m, "RackBase", 0.15, 1.5, cf * CFrame.new(0, 0.08, 0), Color3.fromRGB(46, 48, 52), {Material = Enum.Material.Metal})
	standing(m, "RackColumn", 4.4, 0.16, cf * CFrame.new(0, 2.3, 0), Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
	local COVER = {Color3.fromRGB(200, 50, 50), Color3.fromRGB(240, 200, 60), Color3.fromRGB(60, 120, 200), Color3.fromRGB(60, 160, 90), Color3.fromRGB(235, 235, 225), Color3.fromRGB(150, 70, 160)}
	for t = 0, 2 do
		local y = 1.1 + t * 1.2
		standing(m, "RackRing", 0.05, 1.3, cf * CFrame.new(0, y - 0.25, 0), Color3.fromRGB(150, 152, 156), {Material = Enum.Material.Metal})
		for k = 0, 3 do
			local a = k * math.pi / 2 + t * 0.4
			piece(m, "Magazine", Vector3.new(0.85, 0.95, 0.04), cf * CFrame.Angles(0, a, 0) * CFrame.new(0, y + 0.2, -0.62) * CFrame.Angles(math.rad(-10), 0, 0), COVER[(t * 4 + k) % 6 + 1])
		end
	end
end)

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
securityCamera(4, Vector3.new(19.2, 11.0, 1.8), Vector3.new(0, 4, 8))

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
wallSign("AtmFee", Vector3.new(18.8, 6.0, 20.43), Vector3.new(0, 0, -1), Vector3.new(1.6, 0.6, 0.04), Color3.fromRGB(28, 80, 150), Color3.fromRGB(240, 245, 250), "ATM  FEE $2.50", TAG_FONT)
wallSign("IceCreamAd", Vector3.new(-19.93, 8.2, 17.4), Vector3.new(1, 0, 0), Vector3.new(3.4, 1.4, 0.04), Color3.fromRGB(220, 60, 100), Color3.fromRGB(255, 245, 240), "ICE CREAM\nALL FLAVORS", SIGN_FONT)

---------------------------------------------------------------------
-- Navidad vieja en la ventanilla: guirnalda reseca y luces de colores, la mitad fundidas
---------------------------------------------------------------------
local xmas = folder(store, "Christmas")
local lightsAsset = assetProp(xmas, "ChristmasLights", "ChristmasLights", Vector3.new(10, 0.9, 0.3), facing(Vector3.new(0, 6.8, -7.4), INSIDE), false)
if not lightsAsset then
	local COLORS = {Color3.fromRGB(255, 50, 40), Color3.fromRGB(60, 220, 80), Color3.fromRGB(70, 130, 255), Color3.fromRGB(255, 200, 50)}
	local OFF = Color3.fromRGB(70, 66, 58)
	local prev = nil
	local litCount = 0
	for i = 0, 16 do
		local x = -4.9 + i * 0.6125
		local loop = (i % 6) / 6
		local y = 7.55 - math.sin(loop * math.pi) * 0.5
		local pos = Vector3.new(x, y, -7.36)
		if prev then
			rod(xmas, "XmasWire", prev, pos, 0.03, Color3.fromRGB(20, 40, 24))
		end
		prev = pos
		local dead = (i * 5 + 2) % 5 < 2
		local parent = xmas
		local bulb = piece(parent, "XmasBulb", Vector3.new(0.2, 0.28, 0.2), CFrame.new(pos + Vector3.new(0, -0.16, 0)), if dead then OFF else COLORS[i % 4 + 1], {Shape = Enum.PartType.Ball, Material = if dead then Enum.Material.Plastic else Enum.Material.Neon})
		if not dead then
			litCount += 1
			if litCount % 3 == 1 then
				-- Unas pocas llevan luz; van en Store.Lights para que se apaguen con el resto
				bulb.Parent = lights
				bulb.Name = "XmasBulbLit"
				pointLight(bulb, 6, 0.28, bulb.Color, false)
			end
		end
	end
end
local garlandAsset = assetProp(xmas, "Garland", "Garland", Vector3.new(10.6, 1.4, 0.7), facing(Vector3.new(0, 7.9, -7.3), INSIDE), false)
if not garlandAsset then
	local G1, G2 = Color3.fromRGB(30, 78, 40), Color3.fromRGB(46, 100, 52)
	local prev = nil
	for i = 0, 14 do
		local x = -5.2 + i * 0.743
		local y = 8.3 - math.sin(i / 14 * math.pi) * 0.55
		local pos = Vector3.new(x, y, -7.28)
		if prev then
			rod(xmas, "Garland", prev, pos, 0.42, if i % 2 == 0 then G1 else G2, {Material = Enum.Material.Fabric})
		end
		prev = pos
		if i % 3 == 1 then
			local berry = piece(xmas, "Berry", Vector3.new(0.22, 0.22, 0.22), CFrame.new(pos + Vector3.new(0, -0.1, -0.22)), Color3.fromRGB(170, 28, 26), {Shape = Enum.PartType.Ball})
		end
	end
	-- Colgajos por los lados y un moño de listón dorado
	for _, sx in ipairs({-1, 1}) do
		rod(xmas, "GarlandDrop", Vector3.new(sx * 5.2, 8.3, -7.28), Vector3.new(sx * 5.25, 5.6, -7.28), 0.4, G1, {Material = Enum.Material.Fabric})
	end
	piece(xmas, "Bow", Vector3.new(0.7, 0.45, 0.12), CFrame.new(0, 8.45, -7.2), Color3.fromRGB(205, 170, 70), {Material = Enum.Material.Fabric})
	piece(xmas, "BowKnot", Vector3.new(0.22, 0.22, 0.16), CFrame.new(0, 8.45, -7.16), Color3.fromRGB(170, 28, 26))
end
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
-- (La caja de fusibles es el modelo Store.FuseBox de la oficina; SmilerService la usa tal cual, sin marcador)
-- Lugares libres del piso (en medio de los pasillos): ahi caen charcos, velas, la escoba o la silla de las anomalias
for i, p in ipairs({
	Vector3.new(-4.75, 0, 7), Vector3.new(4.75, 0, 7), Vector3.new(-4.75, 0, 15.8),
	Vector3.new(4.75, 0, 15.8), Vector3.new(3, 0, -1.2), Vector3.new(-14.5, 0, 0.8),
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
-- Las barreras invisibles no dejan salir a los jugadores cuando el vidrio o la puerta ya no estan.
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
	barrier(back, Vector3.new(5.2, 8.6, 0.3), Vector3.new(14.5, 4.3, 21.9))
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
	local top = H + 1 -- cara de arriba del techo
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

growTree(store)
-- NEWFRAME_BEGIN
do
---------------------------------------------------------------------
-- Estante largo contra la pared del fondo (z 24.9 a 26.5): cuatro secciones de 10 studs con letrero colgante.
-- La puerta de servicio ocupa x 17 a 22, asi que el estante va de x -24.5 a 15.5.
---------------------------------------------------------------------
local BZ = 25.7 -- centro del estante del fondo (la pared mira desde z 26.5)
local PLANK_Y = {2.2, 4.4, 6.6}
local SEC = {-19.5, -9.5, 0.5, 10.5} -- centro de cada seccion
local shelves = model(store, "Shelves")
part(shelves, "ShelfLow", Vector3.new(40, 0.3, 1.6), Vector3.new(-4.5, PLANK_Y[1], BZ), SHELF, {Material = Enum.Material.Metal})
part(shelves, "ShelfMid", Vector3.new(40, 0.3, 1.6), Vector3.new(-4.5, PLANK_Y[2], BZ), SHELF, {Material = Enum.Material.Metal})
-- La de arriba va en tres tramos: la anomalia de la repisa (AnomalyService.ShelfTilt) vuelca "ShelfTop"
part(shelves, "ShelfTopL", Vector3.new(10, 0.3, 1.6), Vector3.new(-19.5, PLANK_Y[3], BZ), SHELF, {Material = Enum.Material.Metal})
part(shelves, "ShelfTop", Vector3.new(20, 0.3, 1.6), Vector3.new(-4.5, PLANK_Y[3], BZ), SHELF, {Material = Enum.Material.Metal})
part(shelves, "ShelfTopR", Vector3.new(10, 0.3, 1.6), Vector3.new(10.5, PLANK_Y[3], BZ), SHELF, {Material = Enum.Material.Metal})
for i, x in ipairs({-24.5, -14.5, -4.5, 5.5, 15.5}) do
	part(shelves, "Upright" .. i, Vector3.new(0.22, 7.3, 1.6), Vector3.new(x, 3.65, BZ), Color3.fromRGB(70, 74, 80), {Material = Enum.Material.Metal})
end
for i, x in ipairs(SEC) do
	dslab(shelves, "ShelfBrace" .. i, x - 4.6, x + 4.6, 0.15, 0.55, BZ - 0.78, BZ + 0.78, Color3.fromRGB(46, 48, 52), {Material = Enum.Material.Metal})
end
deco(shelves, "BackPanel", Vector3.new(40, 7.3, 0.1), Vector3.new(-4.5, 3.8, 26.43), Color3.fromRGB(58, 60, 64), {Material = Enum.Material.DiamondPlate})

local SECTIONS = {
	{"SignDrinks", "DRINKS", SEC[1], Color3.fromRGB(30, 78, 140)},
	{"SignBread", "BREAD & SWEETS", SEC[2], Color3.fromRGB(165, 105, 28)},
	{"SignSnacks", "SNACKS", SEC[3], Color3.fromRGB(155, 35, 30)},
	{"SignPantry", "PANTRY", SEC[4], Color3.fromRGB(52, 110, 60)},
}
for _, s in ipairs(SECTIONS) do
	local pos = Vector3.new(s[3], 9.7, 25.1)
	textPanel(shelves, s[1], Vector3.new(8.6, 1.4, 0.12), facing(pos, Vector3.new(0, 0, -1)), s[4], Color3.fromRGB(250, 246, 235), s[2], SIGN_FONT, {LightInfluence = 0.25, Brightness = 1.6})
	for _, dx in ipairs({-3.6, 3.6}) do
		deco(shelves, s[1] .. "Wire", Vector3.new(0.04, 1.6, 0.04), Vector3.new(s[3] + dx, 11.2, 25.1), Color3.fromRGB(20, 20, 20))
	end
end

---------------------------------------------------------------------
-- Productos nuevos armados con piezas (si hay modelo real en ReplicatedStorage.Assets.Products se usa ese)
---------------------------------------------------------------------
local function buildJuice(parent, cf, withLabel)
	local orange = Color3.fromRGB(240, 142, 28)
	local cream = Color3.fromRGB(250, 238, 205)
	piece(parent, "Carton", Vector3.new(0.46, 0.82, 0.46), cf * CFrame.new(0, 0.41, 0), orange)
	piece(parent, "Band", Vector3.new(0.47, 0.22, 0.47), cf * CFrame.new(0, 0.62, 0), cream)
	for _, s in ipairs({-1, 1}) do
		piece(parent, "Gable", Vector3.new(0.46, 0.03, 0.34), cf * CFrame.new(0, 0.94, s * 0.115) * CFrame.Angles(math.rad(45 * s), 0, 0), cream)
	end
	piece(parent, "Ridge", Vector3.new(0.46, 0.1, 0.04), cf * CFrame.new(0, 1.08, 0), cream)
	if withLabel then
		sticker(parent, Vector3.new(0.36, 0.3, 0.02), cf * CFrame.new(0, 0.4, -0.235), cream, Color3.fromRGB(200, 90, 10), "ORANGE\nJUICE")
	end
end

local function buildPizza(parent, cf, withLabel)
	local box = Color3.fromRGB(196, 44, 36)
	piece(parent, "Box", Vector3.new(1.0, 1.0, 0.12), cf * CFrame.new(0, 0.5, 0), box, {Material = Enum.Material.Cardboard})
	frontDisc(parent, "Pizza", 0.02, 0.62, cf * CFrame.new(0, 0.62, -0.07), Color3.fromRGB(236, 182, 72))
	for i, o in ipairs({{-0.12, 0.7}, {0.14, 0.62}, {-0.02, 0.5}}) do
		frontDisc(parent, "Pepperoni", 0.02, 0.15, cf * CFrame.new(o[1], o[2], -0.085), Color3.fromRGB(168, 38, 30))
	end
	if withLabel then
		sticker(parent, Vector3.new(0.86, 0.2, 0.02), cf * CFrame.new(0, 0.15, -0.07), Color3.fromRGB(32, 60, 128), Color3.fromRGB(255, 246, 225), "FROZEN PIZZA")
	end
end

local function buildToiletPaper(parent, cf, withLabel)
	local paper = Color3.fromRGB(242, 240, 232)
	piece(parent, "Sleeve", Vector3.new(1.15, 0.6, 0.56), cf * CFrame.new(0, 0.3, 0), Color3.fromRGB(235, 242, 248), {Transparency = 0.7})
	for _, x in ipairs({-0.28, 0.28}) do
		frontDisc(parent, "Roll", 0.52, 0.54, cf * CFrame.new(x, 0.29, 0), paper, {Material = Enum.Material.Fabric})
		frontDisc(parent, "Core", 0.02, 0.2, cf * CFrame.new(x, 0.29, -0.265), Color3.fromRGB(150, 118, 78))
	end
	if withLabel then
		sticker(parent, Vector3.new(0.7, 0.16, 0.02), cf * CFrame.new(0, 0.12, -0.285), Color3.fromRGB(70, 150, 210), Color3.fromRGB(255, 255, 255), "SOFT ROLLS")
	end
end

local function buildPeanutButter(parent, cf, withLabel)
	standing(parent, "Jar", 0.62, 0.52, cf * CFrame.new(0, 0.31, 0), Color3.fromRGB(176, 114, 52), {Material = Enum.Material.Glass, Transparency = 0.1})
	standing(parent, "Lid", 0.1, 0.54, cf * CFrame.new(0, 0.67, 0), Color3.fromRGB(196, 40, 34))
	if withLabel then
		sticker(parent, Vector3.new(0.4, 0.3, 0.02), cf * CFrame.new(0, 0.32, -0.265), Color3.fromRGB(242, 226, 186), Color3.fromRGB(120, 66, 24), "PEANUT\nBUTTER")
	end
end

-- Frasco de mermelada: relleno de la seccion "PANTRY"
local function buildJam(parent, cf)
	local c = rndPick({Color3.fromRGB(150, 30, 60), Color3.fromRGB(120, 40, 120), Color3.fromRGB(200, 90, 30), Color3.fromRGB(60, 120, 50)})
	standing(parent, "Jam", 0.5, 0.42, cf * CFrame.new(0, 0.25, 0), c, {Material = Enum.Material.Glass, Transparency = 0.2})
	standing(parent, "JamLid", 0.08, 0.44, cf * CFrame.new(0, 0.54, 0), Color3.fromRGB(225, 220, 205))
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
local CX = 37.7 -- anaquel del cuarto frio (la pared de la puerta esta en x 25)
local SLOTS = {
	{Id = "BubbleSoda", Name = "Bubble Soda", Price = "$1.99", Surface = Vector3.new(SEC[1], LOW, BZ), Front = TO_SHOP, Width = 6.4, Depth = 1.5, TagZ = 0.86,
		Build = buildSoda, Unit = Vector3.new(0.5, 1.25, 0.5), Across = 6, Rows = 2, Stack = 1},
	{Id = "Bread", Name = "White Bread", Price = "$2.99", Surface = Vector3.new(SEC[2], LOW, BZ), Front = TO_SHOP, Width = 6.8, Depth = 1.5, TagZ = 0.86,
		Build = buildBread, Unit = Vector3.new(1.2, 0.62, 0.56), Across = 4, Rows = 2, Stack = 1},
	{Id = "Donuts", Name = "Donuts", Price = "$1.50", Surface = Vector3.new(SEC[2], MID, BZ), Front = TO_SHOP, Width = 6.4, Depth = 1.5, TagZ = 0.86,
		Build = buildDonuts, Unit = Vector3.new(1.1, 0.4, 0.85), Across = 3, Rows = 1, Stack = 2},
	{Id = "CrunchyChips", Name = "Crunchy Chips", Price = "$2.49", Surface = Vector3.new(SEC[3], LOW, BZ), Front = TO_SHOP, Width = 6.4, Depth = 1.5, TagZ = 0.86,
		Build = buildChips, Unit = Vector3.new(0.75, 1.0, 0.32), Across = 6, Rows = 2, Stack = 1},
	{Id = "Cookies", Name = "Choco Cookies", Price = "$3.49", Surface = Vector3.new(SEC[3], MID, BZ), Front = TO_SHOP, Width = 6.4, Depth = 1.5, TagZ = 0.86,
		Build = buildCookies, Unit = Vector3.new(0.95, 0.6, 0.4), Across = 4, Rows = 2, Stack = 2},
	{Id = "PeanutButter", Name = "Peanut Butter", Price = "$3.75", Surface = Vector3.new(SEC[4], LOW, BZ), Front = TO_SHOP, Width = 6.4, Depth = 1.5, TagZ = 0.86,
		Build = buildPeanutButter, Unit = Vector3.new(0.55, 0.8, 0.55), Across = 6, Rows = 2, Stack = 1},
	-- Cuarto frio (puerta en x 25, anaquel contra la pared de x 39)
	{Id = "Milk", Name = "Milk", Price = "$2.50", Surface = Vector3.new(CX, 2.7, 14.4), Front = TO_COOLER_DOOR, Width = 2.8, Depth = 1.5, TagZ = 0.86,
		Build = buildMilk, Unit = Vector3.new(0.5, 1.2, 0.5), Across = 4, Rows = 2, Stack = 1},
	{Id = "Eggs", Name = "Eggs", Price = "$3.00", Surface = Vector3.new(CX, 2.7, 17.4), Front = TO_COOLER_DOOR, Width = 2.6, Depth = 1.5, TagZ = 0.86,
		Build = buildEggs, Unit = Vector3.new(1.15, 0.65, 0.55), Across = 2, Rows = 2, Stack = 1},
	{Id = "OrangeJuice", Name = "Orange Juice", Price = "$3.25", Surface = Vector3.new(CX, 2.7, 20.6), Front = TO_COOLER_DOOR, Width = 2.8, Depth = 1.5, TagZ = 0.86,
		Build = buildJuice, Unit = Vector3.new(0.5, 1.2, 0.5), Across = 4, Rows = 2, Stack = 1},
	{Id = "FrozenPizza", Name = "Frozen Pizza", Price = "$6.99", Surface = Vector3.new(CX, 2.7, 23.9), Front = TO_COOLER_DOOR, Width = 2.6, Depth = 1.5, TagZ = 0.86,
		Build = buildPizza, Unit = Vector3.new(1.05, 1.05, 0.2), Across = 2, Rows = 4, Stack = 1},
	-- Bodega (anaquel contra la pared del fondo, x -36.7 a -28.3)
	{Id = "Soup", Name = "Tomato Soup", Price = "$1.79", Surface = Vector3.new(-34.6, 2.7, 25.9), Front = TO_SHOP, Width = 3.2, Depth = 1.1, TagZ = 0.66,
		Build = buildSoup, Unit = Vector3.new(0.42, 0.55, 0.42), Across = 6, Rows = 2, Stack = 2},
	{Id = "Coffee", Name = "Morning Coffee", Price = "$6.99", Surface = Vector3.new(-30.4, 2.7, 25.9), Front = TO_SHOP, Width = 3.2, Depth = 1.1, TagZ = 0.66,
		Build = buildCoffee, Unit = Vector3.new(0.62, 0.95, 0.38), Across = 4, Rows = 2, Stack = 1},
	{Id = "ToiletPaper", Name = "Toilet Paper", Price = "$4.50", Surface = Vector3.new(-32.5, 1.1, 25.9), Front = TO_SHOP, Width = 7.0, Depth = 1.1, TagZ = 0.66,
		Build = buildToiletPaper, Unit = Vector3.new(1.15, 0.6, 0.55), Across = 5, Rows = 2, Stack = 1},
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

-- Mercaderia de relleno (solo adorno): agua en la seccion de bebidas, mermelada en la despensa y cajas arriba.
-- Las "TopBox" caen al piso cuando la anomalia de la repisa las tira (AnomalyService.ShelfTilt).
local stock = folder(store, "Stock")
fillSlot(stock, {Surface = Vector3.new(SEC[1], MID, BZ), Front = TO_SHOP, Width = 6.4, Depth = 1.5, Unit = Vector3.new(0.5, 1.25, 0.5), Across = 6, Rows = 2, Stack = 1}, buildWater, nil)
fillSlot(stock, {Surface = Vector3.new(SEC[4], MID, BZ), Front = TO_SHOP, Width = 6.4, Depth = 1.5, Unit = Vector3.new(0.45, 0.6, 0.45), Across = 6, Rows = 2, Stack = 1}, buildJam, nil)
for i, x in ipairs({-23, -20.2, -17.6, -14, -11.2, -8.4, -5, -2, 1.6, 4.6, 8, 11, 14}) do
	local w, h = 1.5 + (i % 3) * 0.3, 0.9 + (i % 2) * 0.35
	deco(stock, "TopBox" .. i, Vector3.new(w, h, 1.1), Vector3.new(x, PLANK_Y[3] + 0.15 + h / 2, BZ + 0.1), if i % 2 == 0 then CARDBOARD else Color3.fromRGB(135, 100, 65), {Material = Enum.Material.Cardboard})
end

---------------------------------------------------------------------
-- Gondolas en el piso de venta: fila de adelante (z 1.5 a 9.5, cinco) y fila de atras (z 15.5 a 21.5, cuatro).
-- Entre las dos queda el pasillo de los cuartos (z 9.5 a 15.5: las puertas de la bodega y del cuarto frio dan ahi).
-- Todo lo de adentro es relleno de adorno: nada se puede agarrar ni se llama como un producto vendible.
---------------------------------------------------------------------
local gondolas = folder(store, "Gondolas")
local PACK = {
	Color3.fromRGB(200, 40, 35), Color3.fromRGB(225, 170, 35), Color3.fromRGB(40, 110, 190), Color3.fromRGB(60, 150, 70),
	Color3.fromRGB(235, 232, 222), Color3.fromRGB(120, 60, 150), Color3.fromRGB(230, 110, 30), Color3.fromRGB(30, 140, 150),
}
local PALE_PACK = {Color3.fromRGB(240, 236, 220), Color3.fromRGB(250, 214, 120), Color3.fromRGB(190, 215, 235)}

-- Cada funcion pone un tipo de mercaderia en una repisa: pos = base del centro de la unidad, s = hacia donde mira (+1 o -1 en X)
local FILL = {}
FILL.Cereal = {Step = 1.15, Build = function(parent, pos, s)
	local h = 1.2 + rnd() * 0.25
	local c = rndPick(PACK)
	piece(parent, "Cereal", Vector3.new(0.5, h, 0.8), CFrame.new(pos + Vector3.new(0, h / 2, 0)), c)
end}
FILL.Cans = {Step = 1.0, Build = function(parent, pos, s)
	local c = rndPick(PACK)
	standing(parent, "CanGood", 0.8, 0.7, CFrame.new(pos + Vector3.new(0, 0.4, 0)), c, {Material = Enum.Material.Metal})
end}
FILL.Snacks = {Step = 1.05, Build = function(parent, pos, s)
	local h = 0.8 + rnd() * 0.3
	local c = rndPick(PACK)
	piece(parent, "SnackBox", Vector3.new(0.4, h, 0.72), CFrame.new(pos + Vector3.new(0, h / 2, 0)), c)
end}
FILL.Bottles = {Step = 0.95, Build = function(parent, pos, s)
	local c = rndPick({Color3.fromRGB(190, 90, 30), Color3.fromRGB(70, 150, 70), Color3.fromRGB(200, 170, 50), Color3.fromRGB(120, 50, 40)})
	standing(parent, "JarBottle", 1.15, 0.52, CFrame.new(pos + Vector3.new(0, 0.58, 0)), c, {Material = Enum.Material.Glass, Transparency = 0.2})
end}
FILL.Clean = {Step = 1.0, Build = function(parent, pos, s)
	local c = rndPick({Color3.fromRGB(40, 110, 190), Color3.fromRGB(60, 160, 90), Color3.fromRGB(230, 200, 60), Color3.fromRGB(235, 235, 235)})
	if rnd() < 0.5 then
		piece(parent, "JugClean", Vector3.new(0.55, 1.1, 0.7), CFrame.new(pos + Vector3.new(0, 0.55, 0)), c)
	else
		standing(parent, "SprayBottle", 1.0, 0.38, CFrame.new(pos + Vector3.new(0, 0.5, 0)), c, {Material = Enum.Material.Glass, Transparency = 0.15})
	end
end}
FILL.Paper = {Step = 1.15, Build = function(parent, pos, s)
	piece(parent, "PaperRoll", Vector3.new(0.9, 0.9, 0.9), CFrame.new(pos + Vector3.new(0, 0.45, 0)), rndPick({Color3.fromRGB(240, 238, 230), Color3.fromRGB(60, 140, 200), Color3.fromRGB(220, 90, 130), Color3.fromRGB(80, 170, 100)}), {Shape = Enum.PartType.Cylinder})
end}
-- Relleno nuevo (una sola pieza por unidad: el piso ya tiene muchas gondolas)
FILL.Pasta = {Step = 0.62, Build = function(parent, pos, s)
	local h = 1.0 + rnd() * 0.15
	piece(parent, "PastaBox", Vector3.new(0.34, h, 0.8), CFrame.new(pos + Vector3.new(0, h / 2, 0)), rndPick({Color3.fromRGB(40, 90, 170), Color3.fromRGB(200, 60, 40), Color3.fromRGB(235, 190, 60), Color3.fromRGB(70, 140, 70)}))
end}
FILL.Candy = {Step = 0.55, Build = function(parent, pos, s)
	piece(parent, "CandyBox", Vector3.new(0.4, 0.5, 0.55), CFrame.new(pos + Vector3.new(0, 0.25, 0)), rndPick({Color3.fromRGB(230, 70, 120), Color3.fromRGB(80, 170, 230), Color3.fromRGB(250, 200, 50), Color3.fromRGB(120, 200, 90), Color3.fromRGB(160, 90, 200)}))
end}
FILL.Pet = {Step = 1.15, Build = function(parent, pos, s)
	local bag = rnd() < 0.5
	if bag then
		piece(parent, "PetBag", Vector3.new(0.5, 1.2, 0.85), CFrame.new(pos + Vector3.new(0, 0.6, 0)), rndPick({Color3.fromRGB(150, 98, 52), Color3.fromRGB(60, 120, 70), Color3.fromRGB(190, 60, 40)}), {Material = Enum.Material.Fabric})
	else
		standing(parent, "PetCan", 0.5, 0.62, CFrame.new(pos + Vector3.new(0, 0.25, 0)), rndPick({Color3.fromRGB(200, 140, 40), Color3.fromRGB(80, 130, 190)}), {Material = Enum.Material.Metal})
	end
end}
FILL.Juice = {Step = 0.62, Build = function(parent, pos, s)
	piece(parent, "JuiceCarton", Vector3.new(0.5, 1.05, 0.5), CFrame.new(pos + Vector3.new(0, 0.525, 0)), rndPick({Color3.fromRGB(240, 142, 28), Color3.fromRGB(190, 40, 70), Color3.fromRGB(110, 60, 150), Color3.fromRGB(90, 160, 60), Color3.fromRGB(250, 220, 70)}))
end}
FILL.Soap = {Step = 0.62, Build = function(parent, pos, s)
	standing(parent, "SoapBottle", 1.0, 0.46, CFrame.new(pos + Vector3.new(0, 0.5, 0)), rndPick({Color3.fromRGB(120, 190, 230), Color3.fromRGB(240, 170, 200), Color3.fromRGB(150, 210, 150), Color3.fromRGB(235, 235, 235), Color3.fromRGB(250, 220, 120)}), {Material = Enum.Material.Plastic})
end}

local GONDOLA_LEVELS = {0.75, 2.15, 3.55}
local function gondola(index, cx, z0, z1, leftKind, rightKind)
	local g = model(gondolas, "Gondola" .. index)
	local len = z1 - z0
	local mid = (z0 + z1) / 2
	solid(g, "Collision", Vector3.new(2.4, 5.2, len), Vector3.new(cx, 2.6, mid))
	dslab(g, "Kick", cx - 1.2, cx + 1.2, 0, 0.5, z0, z1, Color3.fromRGB(40, 42, 46), {Material = Enum.Material.Metal})
	dslab(g, "BackPanel", cx - 0.07, cx + 0.07, 0.5, 5.2, z0, z1, Color3.fromRGB(120, 124, 128), {Material = Enum.Material.Metal})
	for _, s in ipairs({-1, 1}) do
		local kind = if s < 0 then leftKind else rightKind
		for k = 0, 3 do
			dslab(g, "Post", cx + s * 1.2 - 0.06, cx + s * 1.2 + 0.06, 0.5, 5.2, z0 + k * len / 3 - 0.06, z0 + k * len / 3 + 0.06, Color3.fromRGB(70, 74, 80), {Material = Enum.Material.Metal})
		end
		dslab(g, "TopRail", cx + s * 1.2 - 0.06, cx + s * 1.2 + 0.06, 5.1, 5.25, z0, z1, Color3.fromRGB(70, 74, 80), {Material = Enum.Material.Metal})
		local fill = FILL[kind]
		for _, y in ipairs(GONDOLA_LEVELS) do
			local x0, x1 = if s < 0 then cx - 1.2 else cx + 0.07, if s < 0 then cx - 0.07 else cx + 1.2
			dslab(g, "Plank", x0, x1, y - 0.1, y, z0, z1, SHELF, {Material = Enum.Material.Metal})
			local lipX = cx + s * 1.17
			dslab(g, "PriceRail", lipX - 0.03, lipX + 0.03, y - 0.14, y + 0.03, z0, z1, Color3.fromRGB(235, 200, 50))
			local z = z0 + 0.45
			while z < z1 - 0.4 do
				if rnd() < 0.9 then
					fill.Build(g, Vector3.new(cx + s * 0.62, y, z), s)
				end
				z += fill.Step * 1.12
			end
		end
	end
	return g
end

local AISLES = {
	-- {x, z0, z1, izquierda, derecha, letrero, color}
	{-18, 1.5, 9.5, "Cereal", "Cans", "1  BREAKFAST & CANNED", Color3.fromRGB(150, 70, 30)},
	{-9.5, 1.5, 9.5, "Pasta", "Snacks", "2  PASTA & SNACKS", Color3.fromRGB(150, 35, 30)},
	{0, 1.5, 9.5, "Juice", "Bottles", "3  JUICE & PANTRY", Color3.fromRGB(190, 100, 20)},
	{9.5, 1.5, 9.5, "Candy", "Pet", "4  CANDY & PET FOOD", Color3.fromRGB(110, 40, 120)},
	{17.5, 1.5, 9.5, "Clean", "Soap", "5  HOME & CARE", Color3.fromRGB(30, 90, 130)},
	{-18, 15.5, 21.5, "Snacks", "Candy", "6  SWEETS & SNACKS", Color3.fromRGB(160, 40, 80)},
	{-9.5, 15.5, 21.5, "Cans", "Pasta", "7  CANNED & PASTA", Color3.fromRGB(40, 100, 60)},
	{0, 15.5, 21.5, "Cereal", "Juice", "8  BREAKFAST", Color3.fromRGB(180, 110, 30)},
	{9.5, 15.5, 21.5, "Paper", "Clean", "9  PAPER & CLEANING", Color3.fromRGB(30, 80, 120)},
}
for i, a in ipairs(AISLES) do
	gondola(i, a[1], a[2], a[3], a[4], a[5])
	-- Letrero colgado del techo en cada punta del pasillo (se lee desde lejos)
	for _, e in ipairs({{a[2] - 0.2, -1}, {a[3] + 0.2, 1}}) do
		local pos = Vector3.new(a[1], 8.4, e[1])
		textPanel(gondolas, "AisleSign" .. i, Vector3.new(4.2, 1.1, 0.1), facing(pos, Vector3.new(0, 0, e[2])), a[7], Color3.fromRGB(250, 246, 235), a[6], SIGN_FONT, {LightInfluence = 0.25, Brightness = 1.5})
		for _, dx in ipairs({-1.8, 1.8}) do
			deco(gondolas, "AisleWire", Vector3.new(0.04, 3.1, 0.04), Vector3.new(a[1] + dx, 10.5, e[1]), Color3.fromRGB(20, 20, 20))
		end
	end
end
end

---------------------------------------------------------------------
-- Ajustes despues de agrandar: lo que quedo pegado a la pared vieja, y relleno para los huecos nuevos
---------------------------------------------------------------------
do
local function at(path)
	local node = store
	for name in string.gmatch(path, "[^%.]+") do
		node = node and node:FindFirstChild(name)
	end
	return node
end
local function nudge(path, delta)
	local inst = at(path)
	if inst then
		moveTree(inst, delta)
	end
end
nudge("Decor.BackDoorMat", Vector3.new(0, 0, 6)) -- el tapete se queda junto a la puerta de servicio
nudge("Lights.ATMGlow", Vector3.new(0, 0, 6))
nudge("DoorSigns.CoolerHide", Vector3.new(0, 0, -6)) -- junto a la puerta del cuarto frio, no en la esquina de atras
local function setPos(path, pos)
	local p = at(path)
	if p and p:IsA("BasePart") then
		p.CFrame = CFrame.new(pos)
	end
end
setPos("Markers.ShelfFloorSpot", Vector3.new(-4.75, 0, 23.2))
setPos("Entries.BackDoor.Inside", Vector3.new(19.5, 0.5, 23.5))
-- La luz de afuera de la ventanilla queda debajo del toldo nuevo
setPos("Lights.WindowLight", Vector3.new(0, 8.25, -9.9))

---------------------------------------------------------------------
-- Cuarto frio y bodega: mas fondo, mas cosas
---------------------------------------------------------------------
local cooler = at("Rooms.Cooler")
if cooler then
	local coldShelf = cooler:FindFirstChild("ColdShelf")
	if coldShelf then
		part(coldShelf, "Upright", Vector3.new(1.6, 5.4, 0.15), Vector3.new(37.7, 2.7, 22.3), Color3.fromRGB(110, 118, 126), {Material = Enum.Material.Metal})
	end
	for i, z in ipairs({21.2, 24.2}) do
		deco(cooler, "Crate" .. (i + 5), Vector3.new(1.3, 0.8, 1.3), Vector3.new(37.7, 1.5, z), Color3.fromRGB(50, 95, 160), {Material = Enum.Material.Plastic})
	end
	for i, z in ipairs({21.4, 24.4}) do
		deco(cooler, "UpperCrate" .. (i + 5), Vector3.new(1.3, 0.8, 1.3), Vector3.new(37.7, 4.7, z), Color3.fromRGB(180, 70, 50), {Material = Enum.Material.Plastic})
	end
	-- Tarimas con cajas frias en el piso, del lado de la pared de enfrente
	for i, z in ipairs({13.2, 16.6}) do
		deco(cooler, "ColdPallet" .. i, Vector3.new(2.8, 0.3, 2.6), Vector3.new(29.5, 0.15, z), Color3.fromRGB(150, 120, 80), {Material = Enum.Material.WoodPlanks})
		deco(cooler, "ColdPalletBox" .. i, Vector3.new(2.4, 1.8, 2.2), Vector3.new(29.5, 1.2, z), Color3.fromRGB(190, 200, 210), {Material = Enum.Material.Cardboard})
	end
	local lamp2 = part(cooler, "Bulb2", Vector3.new(3, 0.2, 0.5), Vector3.new(32, 11.8, 22), Color3.fromRGB(200, 230, 255), {Material = Enum.Material.Neon, CanCollide = false, CastShadow = false})
	pointLight(lamp2, 14, 0.5, Color3.fromRGB(165, 205, 255), false)
end

local bodega = at("Rooms.Bodega")
if bodega then
	-- Tarimas con cajas, costales y un diablito en la parte nueva del fondo
	for i, o in ipairs({{-33.5, 21.5}, {-29.8, 21.5}, {-36.3, 23.8}}) do
		deco(bodega, "Pallet" .. (i + 2), Vector3.new(3.2, 0.3, 2.6), Vector3.new(o[1], 0.15, o[2]), Color3.fromRGB(150, 120, 80), {Material = Enum.Material.WoodPlanks})
		deco(bodega, "PalletBox" .. (i + 2), Vector3.new(2.6, 1.8 + (i % 2) * 0.5, 2.0), Vector3.new(o[1], 1.2 + (i % 2) * 0.25, o[2]), CARDBOARD, {Material = Enum.Material.Cardboard})
	end
	for i, z in ipairs({19.2, 20.4}) do
		deco(bodega, "WallBox" .. i, Vector3.new(1.4, 1.2, 1.4), Vector3.new(-37.7, 0.6 + (i - 1) * 1.2, z), if i % 2 == 0 then CARDBOARD else Color3.fromRGB(135, 100, 65), {Material = Enum.Material.Cardboard})
	end
	local cart = model(bodega, "HandTruck")
	deco(cart, "Frame", Vector3.new(0.15, 3.6, 0.15), Vector3.new(-27.2, 1.8, 23.6), METAL, {Material = Enum.Material.Metal})
	deco(cart, "Frame", Vector3.new(0.15, 3.6, 0.15), Vector3.new(-26.4, 1.8, 23.6), METAL, {Material = Enum.Material.Metal})
	deco(cart, "Shovel", Vector3.new(1.1, 0.1, 0.8), Vector3.new(-26.8, 0.15, 23.2), METAL, {Material = Enum.Material.Metal})
	deco(cart, "Handle", Vector3.new(1.0, 0.1, 0.1), Vector3.new(-26.8, 3.6, 23.6), METAL, {Material = Enum.Material.Metal})
	local bulb2 = part(bodega, "Bulb2", Vector3.new(0.6, 0.6, 0.6), Vector3.new(-32.5, 11.3, 22), Color3.fromRGB(255, 215, 150), {Material = Enum.Material.Neon, CanCollide = false, Shape = Enum.PartType.Ball, CastShadow = false})
	deco(bodega, "Bulb2Cord", Vector3.new(0.05, 1.4, 0.05), Vector3.new(-32.5, 11.9, 22), Color3.fromRGB(20, 20, 20))
	pointLight(bulb2, 16, 0.6, Color3.fromRGB(255, 200, 140), false)
end

---------------------------------------------------------------------
-- Luces del piso de venta nuevo (poquitas con foco de verdad: el juego corre en celulares)
---------------------------------------------------------------------
for i, x in ipairs({-19.5, -9.5, 0.5, 10.5}) do
	-- Tubo sobre las repisas del fondo para leer las etiquetas
	fixture("ShelfTube" .. i, Vector3.new(x, 11.55, 24.3), 6, {Angle = 120, Range = 12, Brightness = 0.9})
end
fixture("AisleLightC", Vector3.new(-13.75, 11.65, 5.5), 5, {Range = 18, Brightness = 0.7})
fixture("AisleLightD", Vector3.new(13.5, 11.65, 5.5), 5, {Range = 18, Brightness = 0.7})
fixture("AisleLightE", Vector3.new(-4.75, 11.65, 18.5), 5, {Range = 16, Brightness = 0.7})
fixture("AisleLightF", Vector3.new(4.75, 11.65, 18.5), 5, {})
fixture("AisleLightG", Vector3.new(-14, 11.65, 18.5), 4, {})
fixture("AisleLightH", Vector3.new(14, 11.65, 12.5), 4, {})
fixture("RoomLightL", Vector3.new(-20, 11.65, 12.5), 4, {Range = 18, Brightness = 0.7})
local bulbBack = deco(lights, "BackBulb", Vector3.new(0.5, 0.5, 0.5), Vector3.new(0, 11.2, 13), Color3.fromRGB(255, 205, 140), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
pointLight(bulbBack, 18, 0.45, Color3.fromRGB(255, 195, 130), false)

---------------------------------------------------------------------
-- Relleno para las tiras nuevas de pared (x -13.5 a -8.5 y 8.5 a 13.5, frente), la esquina de atras y la pared derecha
---------------------------------------------------------------------
local decor = at("Decor") or folder(store, "Decor")

-- Corcho con avisos, en la pared del frente (izquierda del reloj)
do
	local cf = facing(Vector3.new(-11.4, 6.3, -7.43), INSIDE)
	local frame = piece(decor, "BoardFrame", Vector3.new(4.5, 3.2, 0.12), cf, Color3.fromRGB(84, 58, 38), {Material = Enum.Material.Wood})
	local cork = piece(decor, "BoardCork", Vector3.new(4.2, 2.9, 0.06), cf * CFrame.new(0, 0, -0.07), Color3.fromRGB(172, 128, 82), {Material = mat("Sand", Enum.Material.Fabric)})
	local g = frontGui(cork, 80, 0.6)
	local NOTE = {Color3.fromRGB(245, 225, 120), Color3.fromRGB(235, 235, 225), Color3.fromRGB(240, 170, 150), Color3.fromRGB(170, 215, 235)}
	local TXT = {"LOST CAT\nAnswers to Biscuit", "GUITAR\nLESSONS", "ROOM FOR\nRENT", "BAKE SALE\nSATURDAY", "FREE\nFIREWOOD", "CHOIR\nPRACTICE"}
	for i = 0, 5 do
		local n = guiFrame(g, "Note", UDim2.fromScale(0.04 + (i % 3) * 0.32 + (i * 7 % 3) * 0.01, 0.08 + math.floor(i / 3) * 0.46), UDim2.fromScale(0.28, 0.38), NOTE[i % 4 + 1], 0, nil, (i * 13) % 11 - 5)
		guiLabel(n, "T", TXT[i + 1], UDim2.fromScale(0.08, 0.1), UDim2.fromScale(0.84, 0.8), Color3.fromRGB(40, 32, 26), TYPE_FONT)
		guiFrame(n, "Pin", UDim2.fromScale(0.46, 0.02), UDim2.fromOffset(6, 6), Color3.fromRGB(190, 30, 30), 0, 0.5)
	end
end

-- Extintor con su letrero
do
	local base = Vector3.new(-9.7, 0, -6.9)
	standing(decor, "Extinguisher", 1.7, 0.55, CFrame.new(base + Vector3.new(0, 2.6, 0)), Color3.fromRGB(190, 30, 28), {Material = Enum.Material.Metal})
	standing(decor, "ExtinguisherNeck", 0.3, 0.22, CFrame.new(base + Vector3.new(0, 3.6, 0)), Color3.fromRGB(40, 40, 42), {Material = Enum.Material.Metal})
	piece(decor, "ExtinguisherHandle", Vector3.new(0.5, 0.08, 0.1), CFrame.new(base + Vector3.new(0.1, 3.78, 0)), Color3.fromRGB(40, 40, 42))
	rod(decor, "ExtinguisherHose", base + Vector3.new(0.2, 3.7, 0), base + Vector3.new(0.35, 2.7, -0.15), 0.07, Color3.fromRGB(20, 20, 22))
	textPanel(decor, "ExtinguisherSign", Vector3.new(1.1, 1.1, 0.04), facing(Vector3.new(-9.7, 5.4, -7.45), INSIDE), Color3.fromRGB(190, 30, 28), Color3.fromRGB(255, 250, 240), "FIRE\nEXIT", SIGN_FONT, {LightInfluence = 0.3})
end

-- Paragüero con paraguas (llueve) y tablero de turnos, junto a la oficina
do
	local base = Vector3.new(11.2, 0, -6.7)
	standing(decor, "UmbrellaStand", 1.7, 1.0, CFrame.new(base + Vector3.new(0, 0.85, 0)), Color3.fromRGB(46, 50, 56), {Material = Enum.Material.Metal})
	for i, c in ipairs({Color3.fromRGB(30, 36, 70), Color3.fromRGB(150, 30, 34), Color3.fromRGB(30, 30, 32)}) do
		local o = Vector3.new((i - 2) * 0.28, 0, (i % 2) * 0.12 - 0.05)
		rod(decor, "Umbrella", base + o + Vector3.new(0, 1.0, 0), base + o + Vector3.new(0.05 * (i - 2), 3.0, 0), 0.07, c)
		piece(decor, "UmbrellaHandle", Vector3.new(0.18, 0.18, 0.5), CFrame.new(base + o + Vector3.new(0.05 * (i - 2), 3.05, 0.2)), c)
	end
	textPanel(decor, "ScheduleBoard", Vector3.new(3.0, 2.2, 0.06), facing(Vector3.new(11.2, 6.2, -7.44), INSIDE), PAPER, INK,
		"STAFF SCHEDULE\nMon  Ms. Alice\nTue  Ms. Alice\nWed  Ms. Alice\nFri  ???", TYPE_FONT, {LightInfluence = 0.7})
end

-- Arbolito de Navidad en la esquina de atras a la izquierda, con luces
do
	local xmas2 = at("Christmas") or folder(store, "Christmas")
	local c = Vector3.new(-22.8, 0, 23.4)
	standing(xmas2, "TreeTrunk", 1.0, 0.5, CFrame.new(c + Vector3.new(0, 0.5, 0)), Color3.fromRGB(80, 56, 36), {Material = Enum.Material.Wood})
	local GREEN = {Color3.fromRGB(28, 78, 40), Color3.fromRGB(36, 92, 48), Color3.fromRGB(44, 104, 54)}
	for i, t in ipairs({{3.6, 1.2, 4.4}, {2.9, 2.6, 3.4}, {2.2, 3.9, 2.5}, {1.5, 5.0, 1.6}}) do
		standing(xmas2, "TreeTier", t[1] * 0.9, t[3], CFrame.new(c + Vector3.new(0, t[2] + t[1] * 0.35, 0)), GREEN[i % 3 + 1], {Material = Enum.Material.Fabric})
	end
	piece(xmas2, "TreeStar", Vector3.new(0.5, 0.5, 0.2), CFrame.new(c + Vector3.new(0, 6.6, 0)) * CFrame.Angles(0, 0, math.rad(45)), Color3.fromRGB(255, 220, 110), {Material = Enum.Material.Neon})
	local ORN = {Color3.fromRGB(255, 50, 40), Color3.fromRGB(70, 130, 255), Color3.fromRGB(255, 200, 50), Color3.fromRGB(60, 220, 80)}
	local lit = 0
	for i = 1, 14 do
		local y = 1.5 + (i % 5) * 0.95
		local r = (2.2 - y * 0.3) * 0.9
		local a = i * 2.4
		local dead = i % 3 == 0
		local bulb = piece(xmas2, "TreeBulb", Vector3.new(0.26, 0.26, 0.26), CFrame.new(c + Vector3.new(math.cos(a) * r, y, math.sin(a) * r)), if dead then Color3.fromRGB(70, 66, 58) else ORN[i % 4 + 1],
			{Shape = Enum.PartType.Ball, Material = if dead then Enum.Material.Plastic else Enum.Material.Neon})
		if not dead then
			lit += 1
			if lit % 4 == 1 then
				bulb.Parent = lights
				bulb.Name = "XmasBulbLit"
				pointLight(bulb, 6, 0.3, bulb.Color, false)
			end
		end
	end
	for i, a in ipairs({0.4, 2.2, 4.0}) do
		piece(xmas2, "Present", Vector3.new(0.9, 0.7, 0.9), CFrame.new(c + Vector3.new(math.cos(a) * 2.6, 0.35, math.sin(a) * 2.6)) * CFrame.Angles(0, a, 0), ORN[i + 1], {Material = Enum.Material.Cardboard})
	end
	solid(xmas2, "TreeCollision", Vector3.new(2.4, 6, 2.4), c + Vector3.new(0, 3, 0))
end

-- Maquina de golosinas contra la pared derecha, atras (mira hacia -X)
do
	local cx, cz = 23.55, 21.8
	local vend = model(decor, "VendingMachine")
	local body = part(vend, "Body", Vector3.new(2.7, 6.4, 3.3), Vector3.new(cx, 3.2, cz), Color3.fromRGB(150, 28, 32), {Material = Enum.Material.Metal})
	vend.PrimaryPart = body
	local glass = deco(vend, "Glass", Vector3.new(0.1, 4.6, 2.3), Vector3.new(cx - 1.36, 3.9, cz - 0.3), Color3.fromRGB(190, 215, 225), {Material = Enum.Material.Glass, Transparency = 0.55, CastShadow = false})
	local inner = deco(vend, "Shelves", Vector3.new(0.06, 4.4, 2.2), Vector3.new(cx - 1.3, 3.9, cz - 0.3), Color3.fromRGB(26, 28, 32))
	local g = frontGui(inner, 60, 0.3)
	g.Face = Enum.NormalId.Left
	local COLS = {Color3.fromRGB(230, 70, 60), Color3.fromRGB(240, 190, 50), Color3.fromRGB(70, 140, 220), Color3.fromRGB(90, 180, 90), Color3.fromRGB(235, 235, 225), Color3.fromRGB(160, 90, 190)}
	for row = 0, 4 do
		guiFrame(g, "Row", UDim2.fromScale(0.04, 0.06 + row * 0.19), UDim2.fromScale(0.92, 0.015), Color3.fromRGB(170, 174, 178))
		for col = 0, 5 do
			guiFrame(g, "Item", UDim2.fromScale(0.07 + col * 0.15, 0.085 + row * 0.19), UDim2.fromScale(0.1, 0.1), COLS[(row + col) % 6 + 1], 0, 0.15)
		end
	end
	local panel = deco(vend, "Panel", Vector3.new(0.08, 4.6, 0.6), Vector3.new(cx - 1.36, 3.9, cz + 1.4), Color3.fromRGB(60, 62, 66), {Material = Enum.Material.Metal})
	local pl, pg = surfaceText(panel, Enum.NormalId.Left, "SNACKS\n$1.50", Color3.fromRGB(60, 62, 66), Color3.fromRGB(245, 235, 200), SIGN_FONT)
	set(pg, "LightInfluence", 0.2)
	local slot = deco(vend, "Slot", Vector3.new(0.1, 0.9, 2.0), Vector3.new(cx - 1.36, 0.85, cz - 0.3), Color3.fromRGB(10, 10, 12))
	local glow = deco(lights, "VendingGlow", Vector3.new(0.2, 0.2, 0.2), Vector3.new(cx - 1.8, 4.2, cz - 0.3), Color3.new(1, 1, 1), {Transparency = 1, CastShadow = false})
	pointLight(glow, 9, 0.45, Color3.fromRGB(255, 190, 150), false)
	solid(vend, "Collision", Vector3.new(2.7, 6.4, 3.3), Vector3.new(cx, 3.2, cz))
end

-- Mas manchas de mugre en el piso nuevo
for i, spot in ipairs({{-11, 3}, {11, 4}, {-12, 18}, {12, 19}, {-6, 23}, {7, 23}, {-21, 14}, {22, 6}}) do
	dslab(at("Wear") or store, "FloorGrimeNew" .. i, spot[1] - 1.6, spot[1] + 1.6, 0, 0.02, spot[2] - 1.1, spot[2] + 1.1, GRIME, {Transparency = 0.82})
end
end

-- NEWFRAME_END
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

---------------------------------------------------------------------
-- Fachada: ladrillo con zocalo de piedra, toldo de rayas, letrero de neon, vitrinas con ofertas, luces de Navidad medio
-- fundidas, banqueta con juntas, poste, buzon, hidrante, bote de basura, auto viejo y los edificios de los lados.
-- Todo es adorno (no choca). El letrero "Sign" vive en Store y "OpenSign" en Street: otros scripts los parpadean.
---------------------------------------------------------------------
local assetRoot = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
-- Modelo real de la Creator Store (Assets.Lobby o Assets.Props) puesto en el suelo y escalado a una altura; nil si no hay
local function streetAsset(name, parent, cf, height)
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
			pcall(function()
				clone:ScaleTo(height / size.Y)
			end)
		end
		clone.Name = name
		clone.Parent = parent
		local bb, bs = clone:GetBoundingBox()
		clone:PivotTo(clone:GetPivot() + Vector3.new(cf.X - bb.X, cf.Y - (bb.Y - bs.Y / 2), cf.Z - bb.Z))
		return clone
	end)
	return if ok then m else nil
end

local F = model(street, "Facade")
local STONE = Color3.fromRGB(104, 100, 94)
local STONE2 = Color3.fromRGB(156, 148, 130)
local BRICKS = {Color3.fromRGB(122, 62, 46), Color3.fromRGB(110, 56, 42), Color3.fromRGB(134, 70, 50), Color3.fromRGB(118, 66, 52)}
local GRANITE = Enum.Material.Granite
local BRICKM = Enum.Material.Brick
local FZ = -8.5 -- cara de afuera de la pared del frente

-- Ladrillo a los dos lados de la ventanilla y encima (paneles de tono distinto para que no se vea parejo)
for i = 0, 4 do
	dslab(F, "Brick", -26 + i * 4.08, -26 + (i + 1) * 4.08, 1.7, 12, FZ - 0.22, FZ, BRICKS[i % 4 + 1], {Material = BRICKM})
	dslab(F, "Brick", 26 - (i + 1) * 4.08, 26 - i * 4.08, 1.7, 12, FZ - 0.22, FZ, BRICKS[(i + 2) % 4 + 1], {Material = BRICKM})
end
dslab(F, "BrickAbove", -5.7, 5.7, 7.8, 8.35, FZ - 0.22, FZ, BRICKS[2], {Material = BRICKM})
dslab(F, "BrickAbove", -5.7, 5.7, 8.9, 12, FZ - 0.22, FZ, BRICKS[3], {Material = BRICKM})
-- Zocalo de piedra, esquinas, marco y dintel de la ventanilla
for _, side in ipairs({-1, 1}) do
	local a, b = if side < 0 then -26.6 else 5.7, if side < 0 then -5.7 else 26.6
	dslab(F, "Plinth", a, b, 0, 1.75, FZ - 0.4, FZ, STONE, {Material = GRANITE})
	local ca, cb = if side < 0 then -26.6 else 25.4, if side < 0 then -25.4 else 26.6
	dslab(F, "Pilaster", ca, cb, 0, 12, FZ - 0.5, FZ, STONE, {Material = GRANITE})
	dslab(F, "WindowJamb", if side < 0 then -5.8 else 5.0, if side < 0 then -5.0 else 5.8, 1.75, 8.35, FZ - 0.36, FZ, STONE, {Material = GRANITE})
end
dslab(F, "BelowWindow", -5.8, 5.8, 0, 1.35, FZ - 0.36, FZ, STONE, {Material = GRANITE})
dslab(F, "Lintel", -6.2, 6.2, 8.35, 8.9, FZ - 0.4, FZ, STONE2, {Material = GRANITE})
-- Cornisa, friso y parapeto de arriba
dslab(F, "CorniceLow", -26.6, 26.6, 11.55, 12, FZ - 0.45, FZ, STONE2, {Material = GRANITE})
dslab(F, "Cornice", -26.8, 26.8, 12, 12.7, FZ - 0.8, FZ, STONE2, {Material = GRANITE})
dslab(F, "Parapet", -26, 26, 12.7, 14.4, FZ - 0.3, FZ + 0.3, BRICKS[1], {Material = BRICKM})
dslab(F, "Coping", -26.3, 26.3, 14.4, 14.7, FZ - 0.5, FZ + 0.5, STONE2, {Material = GRANITE})
-- Bajantes de agua en las esquinas
for _, x in ipairs({-26.1, 26.1}) do
	local pipe = deco(F, "Downspout", Vector3.new(12, 0.45, 0.45), Vector3.new(x, 6.2, FZ - 0.75), Color3.fromRGB(60, 62, 64), {Material = Enum.Material.Metal})
	pipe.CFrame = CFrame.new(x, 6.2, FZ - 0.75) * CFrame.Angles(0, 0, math.rad(90))
	pipe.Shape = Enum.PartType.Cylinder
end

-- Rotulo grande de neon (la pieza "Sign" va en Store; el neon parpadea apenas con FacadeNeon.client.lua)
local sign = part(store, "Sign", Vector3.new(19, 2.8, 0.45), Vector3.new(0, 10.55, FZ - 0.5), Color3.fromRGB(18, 22, 26), {Material = Enum.Material.Metal, CanCollide = false, CanQuery = false})
local signLabel, signGui = surfaceText(sign, Enum.NormalId.Front, "ALICE'S CORNER STORE", Color3.fromRGB(18, 22, 26), Color3.fromRGB(255, 232, 188), SIGN_FONT)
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
local openSign = part(street, "OpenSign", Vector3.new(3.4, 1.3, 0.2), Vector3.new(9.3, 5.5, FZ - 0.5), Color3.fromRGB(14, 10, 10), {Material = Enum.Material.Metal, CanCollide = false, CanQuery = false})
local openLabel, openGui = surfaceText(openSign, Enum.NormalId.Front, "OPEN 24H", Color3.fromRGB(14, 10, 10), Color3.fromRGB(255, 70, 62), SIGN_FONT)
set(openGui, "LightInfluence", 0)
openLabel.BackgroundTransparency = 1
openLabel.TextStrokeColor3 = Color3.fromRGB(255, 40, 30)
openLabel.TextStrokeTransparency = 0.5
pointLight(openSign, 9, 0.6, Color3.fromRGB(255, 70, 60), false)
for _, y in ipairs({4.8, 6.2}) do
	deco(F, "OpenNeon", Vector3.new(3.5, 0.08, 0.08), Vector3.new(9.3, y, FZ - 0.62), Color3.fromRGB(255, 60, 50), {Material = Enum.Material.Neon, CastShadow = false})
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
vitrina(-16, 13, {
	{"2 FOR $5\nSODA", Color3.fromRGB(240, 220, 100), Color3.fromRGB(180, 30, 30)},
	{"ICE COLD\nDRINKS", Color3.fromRGB(30, 80, 150), Color3.fromRGB(240, 245, 250)},
	{"FRESH\nBREAD", Color3.fromRGB(235, 220, 190), Color3.fromRGB(110, 60, 30)},
})
vitrina(16, 13, {
	{"BIG\nSALE", Color3.fromRGB(190, 40, 40), Color3.fromRGB(255, 240, 200)},
	{"OPEN\nLATE", Color3.fromRGB(28, 60, 48), Color3.fromRGB(235, 220, 170)},
	{"HOT\nCOFFEE", Color3.fromRGB(70, 44, 30), Color3.fromRGB(240, 225, 190)},
})

-- Luces de Navidad a lo largo de la cornisa (la mitad fundidas) y dos lamparas que alumbran el letrero
do
	local COLORS = {Color3.fromRGB(255, 60, 50), Color3.fromRGB(70, 230, 90), Color3.fromRGB(80, 140, 255), Color3.fromRGB(255, 205, 60)}
	local n = 0
	for i = 0, 40 do
		local x = -26 + i * 1.3
		if math.abs(x) > 10.2 then
			n += 1
			local dead = (n * 7 + 3) % 5 < 2
			piece(F, "XmasBulb", Vector3.new(0.2, 0.28, 0.2), CFrame.new(x, 11.3 - math.abs(math.sin(n * 0.8)) * 0.15, FZ - 0.75),
				if dead then Color3.fromRGB(64, 60, 54) else COLORS[n % 4 + 1], {Shape = Enum.PartType.Ball, Material = if dead then Enum.Material.Plastic else Enum.Material.Neon})
		end
	end
	rod(F, "XmasWire", Vector3.new(-26, 11.45, FZ - 0.75), Vector3.new(-10.3, 11.45, FZ - 0.75), 0.03, Color3.fromRGB(20, 40, 24))
	rod(F, "XmasWire", Vector3.new(10.3, 11.45, FZ - 0.75), Vector3.new(26, 11.45, FZ - 0.75), 0.03, Color3.fromRGB(20, 40, 24))
	for _, x in ipairs({-20, 20}) do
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
	rod(F, "PowerDrop", Vector3.new(2, 16.4, -16.5), Vector3.new(-12, 11.2, FZ - 0.5), 0.05, WIRE)
	rod(F, "Conduit", Vector3.new(-12, 11.2, FZ - 0.35), Vector3.new(-12, 3, FZ - 0.35), 0.18, Color3.fromRGB(110, 112, 114), {Material = Enum.Material.Metal})
	local meter = piece(F, "Meter", Vector3.new(0.9, 1.4, 0.5), CFrame.new(-12, 3.4, FZ - 0.5), Color3.fromRGB(150, 154, 158), {Material = Enum.Material.Metal})
	piece(F, "MeterGlass", Vector3.new(0.6, 0.6, 0.08), CFrame.new(-12, 3.6, FZ - 0.78), Color3.fromRGB(200, 220, 225), {Material = Enum.Material.Glass, Transparency = 0.4})
end

-- Azotea: unidades de aire, ducto y antena (se ven desde los planos altos de la cinematica)
do
	local GREY = Color3.fromRGB(120, 124, 126)
	for i, x in ipairs({-12, 8, 17}) do
		piece(F, "RoofUnit", Vector3.new(4, 2.2, 3.2), CFrame.new(x, 14.1, 8 + i * 3), GREY, {Material = Enum.Material.Metal})
		standing(F, "RoofFan", 0.15, 2.2, CFrame.new(x, 15.3, 8 + i * 3), Color3.fromRGB(40, 42, 44), {Material = Enum.Material.Metal})
	end
	standing(F, "RoofVent", 2.6, 0.9, CFrame.new(-18, 14.3, 20), Color3.fromRGB(110, 112, 114), {Material = Enum.Material.Metal})
	standing(F, "RoofVentCap", 0.2, 1.4, CFrame.new(-18, 15.7, 20), Color3.fromRGB(110, 112, 114), {Material = Enum.Material.Metal})
	rod(F, "Antenna", Vector3.new(22, 13, 4), Vector3.new(22, 19, 4), 0.14, Color3.fromRGB(70, 72, 74), {Material = Enum.Material.Metal})
	for k = 0, 2 do
		piece(F, "AntennaBar", Vector3.new(0.1, 0.1, 2.6 - k * 0.5), CFrame.new(22, 18.4 - k * 1.1, 4), Color3.fromRGB(70, 72, 74), {Material = Enum.Material.Metal})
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
neighbor("NeighborLeft", -76, -44, 18, Color3.fromRGB(92, 72, 62), "WASH & DRY", Color3.fromRGB(34, 46, 62), Color3.fromRGB(60, 90, 120), -48, {[2] = true})
neighbor("NeighborRight", 44, 76, 18, Color3.fromRGB(78, 70, 74), "OLD BOOKS", Color3.fromRGB(52, 34, 30), Color3.fromRGB(110, 60, 40), 48, {[14] = true}, true)
-- Mas atras: dos edificios bajos de fondo (modelo real "Building" si existe)
for i, x in ipairs({-100, 100}) do
	local placed = streetAsset("Building" .. (i % 2 + 1), F, CFrame.new(x, 0, 8), 20) or streetAsset("Building", F, CFrame.new(x, 0, 8), 20)
	if not placed then
		local m = model(F, "FarBuilding" .. i)
		dslab(m, "Body", x - 14, x + 14, 0, 15, FZ, 24, Color3.fromRGB(70, 62, 64), {Material = BRICKM, CastShadow = true})
		dslab(m, "Cap", x - 14.4, x + 14.4, 15, 15.8, FZ - 0.5, 24.4, STONE, {Material = GRANITE})
		for c = 0, 4 do
			for r = 0, 1 do
				local w = dslab(m, "Window", x - 11 + c * 5.4, x - 8.6 + c * 5.4, 6 + r * 4.6, 9.2 + r * 4.6, FZ - 0.2, FZ, Color3.fromRGB(16, 20, 26), {Material = Enum.Material.Glass})
				w.Reflectance = 0.2
			end
		end
	end
end

-- Callejon de la ventana lateral: cajas, bote y una escalera de incendios vieja en la pared del vecino
do
	local alley = model(F, "AlleyProps")
	for i, o in ipairs({{-31, -6.4, 2.2, 1.6}, {-32.8, -6.9, 1.6, 1.4}, {-31.6, -6.2, 1.4, 1.2}}) do
		piece(alley, "AlleyBox", Vector3.new(o[3], o[4], o[3]), CFrame.new(o[1], -0.06 + o[4] / 2 + (if i == 3 then 1.6 else 0), o[2]) * CFrame.Angles(0, i * 0.5, 0), CARDBOARD, {Material = Enum.Material.Cardboard})
	end
	standing(alley, "AlleyBin", 3.0, 1.9, CFrame.new(-40, 1.5, -3), Color3.fromRGB(46, 62, 50), {Material = Enum.Material.Metal})
	standing(alley, "AlleyBinLid", 0.2, 2.0, CFrame.new(-40, 3.1, -3), Color3.fromRGB(34, 46, 38), {Material = Enum.Material.Metal})
	-- Escalera de incendios en la pared de la derecha (lado del callejon de la izquierda)
	for k = 0, 2 do
		piece(alley, "FireLanding", Vector3.new(1.8, 0.2, 4.5), CFrame.new(-43.1, 5.5 + k * 4.4, 1.5), Color3.fromRGB(40, 42, 44), {Material = Enum.Material.DiamondPlate})
		piece(alley, "FireRail", Vector3.new(0.12, 0.12, 4.5), CFrame.new(-42.2, 6.6 + k * 4.4, 1.5), Color3.fromRGB(40, 42, 44), {Material = Enum.Material.Metal})
	end
	rod(alley, "FireLadder", Vector3.new(-43.1, 5.5, 3.3), Vector3.new(-42.3, 0.4, 3.3), 0.2, Color3.fromRGB(40, 42, 44), {Material = Enum.Material.Metal})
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
part(street, "SideAlleyLeft", Vector3.new(18, 0.4, 15.5), Vector3.new(-35, -0.26, -0.75), Color3.fromRGB(58, 58, 62), {Material = Enum.Material.Concrete})
part(street, "SideAlleyRight", Vector3.new(18, 0.4, 18.5), Vector3.new(35, -0.26, 0.75), Color3.fromRGB(58, 58, 62), {Material = Enum.Material.Concrete})
-- (La pared de ladrillo del vecino ahora es el edificio NeighborLeft de la fachada)
part(street, "AlleyLampBox", Vector3.new(0.5, 0.4, 0.3), Vector3.new(-27.5, 9.4, 6.78), Color3.fromRGB(40, 40, 42), {Material = Enum.Material.Metal})
local alleyBulb = deco(street, "AlleyLamp", Vector3.new(0.3, 0.3, 0.3), Vector3.new(-27.5, 9.05, 6.5), Color3.fromRGB(255, 200, 130), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
pointLight(alleyBulb, 14, 0.45, Color3.fromRGB(255, 185, 115))
part(street, "BackPad", Vector3.new(9, 0.2, 9), Vector3.new(14.5, -0.1, 26), Color3.fromRGB(92, 92, 94), {Material = Enum.Material.Concrete})
part(street, "BackStep", Vector3.new(5.4, 0.3, 1.2), Vector3.new(14.5, 0, 22.1), Color3.fromRGB(110, 108, 104), {Material = Enum.Material.Concrete})
part(street, "BackLampBox", Vector3.new(0.5, 0.4, 0.3), Vector3.new(14.5, 10.4, 21.65), Color3.fromRGB(40, 40, 42), {Material = Enum.Material.Metal})
local backBulb = deco(street, "BackLamp", Vector3.new(0.28, 0.28, 0.28), Vector3.new(14.5, 10.0, 21.9), Color3.fromRGB(255, 205, 140), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CastShadow = false})
pointLight(backBulb, 13, 0.4, Color3.fromRGB(255, 190, 120))
local dumpster = model(street, "Dumpster")
part(dumpster, "Bin", Vector3.new(4, 3, 2.4), Vector3.new(23, 1.5, 27), Color3.fromRGB(38, 66, 48), {Material = Enum.Material.Metal})
deco(dumpster, "Lid", Vector3.new(4.1, 0.15, 2.5), Vector3.new(23, 3.1, 27), Color3.fromRGB(30, 50, 38), {Material = Enum.Material.Metal, CFrame = CFrame.new(23, 3.12, 27) * CFrame.Angles(math.rad(-6), 0, 0)})
for i, pos in ipairs({Vector3.new(20.7, 0.45, 26.2), Vector3.new(21.1, 0.4, 25.3)}) do
	deco(dumpster, "TrashBag" .. i, Vector3.new(0.9, 0.9, 0.9), pos, Color3.fromRGB(18, 18, 20), {Material = Enum.Material.Fabric, Shape = Enum.PartType.Ball})
end
deco(street, "MopBucket", Vector3.new(0.9, 0.9, 0.9), Vector3.new(19.0, 0.45, 24.4), Color3.fromRGB(190, 150, 40), {Material = Enum.Material.Plastic, Shape = Enum.PartType.Cylinder, CFrame = upright(Vector3.new(19.0, 0.45, 24.4))})
deco(street, "MopStick", Vector3.new(0.15, 4.5, 0.15), Vector3.new(18.6, 2.4, 24.6), Color3.fromRGB(120, 110, 95), {CFrame = CFrame.new(18.6, 2.4, 24.6) * CFrame.Angles(math.rad(8), 0, math.rad(10))})
-- Todo lo que estaba pegado a la bodega o a la puerta de servicio se corre con la tienda agrandada
for _, n in ipairs({"AlleyLampBox", "AlleyLamp", "BackPad", "BackStep", "BackLampBox", "BackLamp", "MopBucket", "MopStick"}) do
	local p = street:FindFirstChild(n)
	if p then
		growPart(p)
	end
end
growTree(dumpster)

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
spill("SideSpill", Vector3.new(-41, 14, -4), Vector3.new(-22, 1, 1), 0.9, 28, 34)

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
end
