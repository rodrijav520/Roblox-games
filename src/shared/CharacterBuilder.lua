-- CharacterBuilder (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > CharacterBuilder
-- Arma un vecino con piezas. Lo usa el servidor (clientes en la ventanilla) y el cliente (dibujo del cuaderno).
-- El modelo mira hacia -Z, los pies quedan en y = 0 y el torso (PrimaryPart) en y = 3.
-- Cada pieza lleva el atributo "Seg" (Torso, Head, ArmL, ArmR, LegL, LegR, Pet) para poder animarla.

local Config = require(script.Parent:WaitForChild("Config"))

local CharacterBuilder = {}

local BLACK = Color3.fromRGB(18, 18, 20)
local WHITE = Color3.fromRGB(245, 245, 240)
local SHOE = Color3.fromRGB(45, 38, 34)
local BELT = Color3.fromRGB(60, 42, 30)
local LIPS = Color3.fromRGB(120, 55, 50)
local HAT = Color3.fromRGB(170, 40, 35)

local HAIR_COLORS = {
	Color3.fromRGB(30, 24, 20),
	Color3.fromRGB(70, 45, 28),
	Color3.fromRGB(110, 75, 45),
	Color3.fromRGB(190, 150, 90),
	Color3.fromRGB(150, 150, 150),
}

local function darker(c, f)
	return c:Lerp(Color3.new(0, 0, 0), f)
end

local function hairColorFor(look)
	if look.Special == "Licha" then
		return Color3.fromRGB(185, 185, 185)
	end
	local name = look.Name or look.Id or ""
	local sum = 0
	for i = 1, #name do
		sum = sum + string.byte(name, i)
	end
	return HAIR_COLORS[(sum % #HAIR_COLORS) + 1]
end

local function newPart(model, name, size, color, offset, seg, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.CFrame = if typeof(offset) == "CFrame" then offset else CFrame.new(offset)
	p:SetAttribute("Seg", seg or "Torso")
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = model
	return p
end

local function ball(model, name, size, color, offset, seg, props)
	local p = newPart(model, name, Vector3.new(size, size, size), color, offset, seg, props)
	p.Shape = Enum.PartType.Ball
	return p
end

---------------------------------------------------------------------
-- Cara: ojos con parpados (para parpadear), cejas, nariz, boca
---------------------------------------------------------------------
local function buildFace(model, skin, hair, isCopycat)
	local eyeX = 0.27
	local hasBrows = true
	if isCopycat then
		-- Pistas muy sutiles: o los ojos un poco mas separados, o sin cejas
		if math.random() < 0.5 then
			eyeX = 0.33
		else
			hasBrows = false
		end
	end
	for _, side in ipairs({-1, 1}) do
		local tag = if side < 0 then "L" else "R"
		newPart(model, "EyeWhite" .. tag, Vector3.new(0.24, 0.17, 0.05), WHITE, Vector3.new(side * eyeX, 4.98, -0.69), "Head")
		newPart(model, "Pupil" .. tag, Vector3.new(0.12, 0.13, 0.04), BLACK, Vector3.new(side * eyeX, 4.98, -0.715), "Head")
		newPart(model, "Lid" .. tag, Vector3.new(0.27, 0.2, 0.05), darker(skin, 0.08), Vector3.new(side * eyeX, 4.98, -0.735), "Head", {Transparency = 1})
		if hasBrows then
			newPart(model, "Brow" .. tag, Vector3.new(0.3, 0.07, 0.05), darker(hair, 0.1), Vector3.new(side * eyeX, 5.15, -0.68), "Head")
		end
	end
	newPart(model, "Nose", Vector3.new(0.18, 0.3, 0.2), darker(skin, 0.06), Vector3.new(0, 4.78, -0.72), "Head")
	if isCopycat then
		-- Sonrisa un poco demasiado ancha
		newPart(model, "Mouth", Vector3.new(0.6, 0.07, 0.05), LIPS, Vector3.new(0, 4.55, -0.68), "Head")
		for _, side in ipairs({-1, 1}) do
			newPart(model, "MouthCorner", Vector3.new(0.1, 0.07, 0.05), LIPS,
				CFrame.new(side * 0.33, 4.59, -0.665) * CFrame.Angles(0, 0, math.rad(35 * side)), "Head")
		end
	else
		newPart(model, "Mouth", Vector3.new(0.42, 0.07, 0.05), LIPS, Vector3.new(0, 4.55, -0.68), "Head")
	end
	return eyeX
end

local function buildGlasses(model, eyeX)
	local frame = BLACK
	for _, side in ipairs({-1, 1}) do
		local cx = side * eyeX
		newPart(model, "GlassesTop", Vector3.new(0.42, 0.07, 0.04), frame, Vector3.new(cx, 5.11, -0.77), "Head")
		newPart(model, "GlassesBottom", Vector3.new(0.42, 0.05, 0.04), frame, Vector3.new(cx, 4.86, -0.77), "Head")
		newPart(model, "GlassesSideOut", Vector3.new(0.05, 0.3, 0.04), frame, Vector3.new(cx + side * 0.19, 4.985, -0.77), "Head")
		newPart(model, "GlassesSideIn", Vector3.new(0.05, 0.3, 0.04), frame, Vector3.new(cx - side * 0.19, 4.985, -0.77), "Head")
		newPart(model, "Lens", Vector3.new(0.34, 0.2, 0.02), Color3.fromRGB(190, 215, 235), Vector3.new(cx, 4.985, -0.765), "Head",
			{Material = Enum.Material.Glass, Transparency = 0.55})
		newPart(model, "GlassesArm", Vector3.new(0.04, 0.05, 0.75), frame, Vector3.new(side * 0.69, 5.05, -0.4), "Head")
	end
	newPart(model, "GlassesBridge", Vector3.new(2 * eyeX - 0.38, 0.05, 0.04), frame, Vector3.new(0, 5.05, -0.77), "Head")
end

---------------------------------------------------------------------
-- Mascotas
---------------------------------------------------------------------
-- Cada mascota se describe como una lista de piezas en su propio marco: el origen queda en el piso, bajo el centro
-- del cuerpo (el pajaro: en el centro de su cuerpo), el frente es -Z. CharacterBuilder.CreatePet() las convierte en
-- piezas sin anclar ni padre; el que las use (este builder o NeighborRig) las coloca con el CFrame de "placement".
-- Perros y gatos se suben, de perfil, a la repisa de afuera de la ventanilla (unos 1.3 studs sobre los pies del dueno
-- y 0.9 hacia la ventanilla) para que se vean desde adentro. El perico va en el hombro derecho.
local PET_ON_SILL = CFrame.new(3.0, 1.32, -0.9) * CFrame.Angles(0, math.rad(90), 0)
local PET_ON_SHOULDER = CFrame.new(1.45, 4.3, 0.05)

local V = Vector3.new
local FABRIC = Enum.Material.Fabric

local function dogSpecs()
	local fur = Color3.fromRGB(125, 85, 50)
	local tan = Color3.fromRGB(196, 158, 108)
	local dark = darker(fur, 0.35)
	local list = {}
	local function add(name, size, color, cf, opts)
		table.insert(list, {Name = name, Size = size, Color = color, CFrame = cf, Opts = opts or {}})
	end
	local body = {Mesh = "Sphere", Material = FABRIC}
	add("DogBody", V(0.85, 0.8, 1.6), fur, CFrame.new(0, 0.95, 0.1), body)
	add("DogChest", V(0.8, 0.85, 0.75), fur, CFrame.new(0, 1.0, -0.5), body)
	add("DogNeck", V(0.5, 0.65, 0.5), fur, CFrame.new(0, 1.35, -0.8) * CFrame.Angles(math.rad(-30), 0, 0), body)
	add("DogHead", V(0.7, 0.65, 0.72), fur, CFrame.new(0, 1.62, -1.0), body)
	add("DogMuzzle", V(0.38, 0.3, 0.5), tan, CFrame.new(0, 1.5, -1.4), body)
	add("DogNose", V(0.17, 0.12, 0.13), BLACK, CFrame.new(0, 1.57, -1.64), {Mesh = "Sphere"})
	add("DogCollar", V(0.62, 0.13, 0.55), Color3.fromRGB(190, 40, 40), CFrame.new(0, 1.3, -0.84) * CFrame.Angles(math.rad(-30), 0, 0), {})
	add("DogTag", V(0.1, 0.1, 0.05), Color3.fromRGB(215, 185, 80), CFrame.new(0, 1.12, -1.1), {Mesh = "Sphere", Material = Enum.Material.Metal})
	for _, side in ipairs({-1, 1}) do
		add("DogEye", V(0.12, 0.12, 0.07), BLACK, CFrame.new(side * 0.17, 1.72, -1.31), {Mesh = "Sphere"})
		-- Brillo apenas visible en el ojo
		add("DogEyeGlint", V(0.04, 0.04, 0.03), WHITE, CFrame.new(side * 0.15, 1.75, -1.345), {Mesh = "Sphere", Material = Enum.Material.Neon, Shadow = false})
		add("DogEar", V(0.16, 0.5, 0.32), dark, CFrame.new(side * 0.38, 1.55, -0.95) * CFrame.Angles(0, 0, math.rad(18 * side)), body)
		add("DogLegFront", V(0.2, 0.7, 0.22), fur, CFrame.new(side * 0.25, 0.38, -0.55), {Material = FABRIC})
		add("DogLegBack", V(0.24, 0.7, 0.34), fur, CFrame.new(side * 0.27, 0.38, 0.75), {Mesh = "Sphere", Material = FABRIC})
		add("DogPawFront", V(0.24, 0.12, 0.34), tan, CFrame.new(side * 0.25, 0.06, -0.6), {Mesh = "Sphere"})
		add("DogPawBack", V(0.24, 0.12, 0.34), tan, CFrame.new(side * 0.27, 0.06, 0.7), {Mesh = "Sphere"})
	end
	add("DogTail", V(0.13, 0.13, 0.5), dark, CFrame.new(0, 1.32, 1.12) * CFrame.Angles(math.rad(-40), 0, 0), body)
	add("DogTailTip", V(0.15, 0.15, 0.3), tan, CFrame.new(0, 1.6, 1.38) * CFrame.Angles(math.rad(-60), 0, 0), body)
	return list, PET_ON_SILL
end

local function catSpecs()
	local fur = Color3.fromRGB(215, 130, 55)
	local stripe = darker(fur, 0.28)
	local cream = Color3.fromRGB(240, 220, 190)
	local list = {}
	local function add(name, size, color, cf, opts)
		table.insert(list, {Name = name, Size = size, Color = color, CFrame = cf, Opts = opts or {}})
	end
	local body = {Mesh = "Sphere", Material = FABRIC}
	add("CatBody", V(0.62, 0.6, 1.3), fur, CFrame.new(0, 0.68, 0.1), body)
	add("CatChest", V(0.5, 0.45, 0.4), cream, CFrame.new(0, 0.66, -0.42), body)
	add("CatHead", V(0.66, 0.58, 0.6), fur, CFrame.new(0, 1.05, -0.65), body)
	add("CatMuzzle", V(0.28, 0.2, 0.2), cream, CFrame.new(0, 0.95, -0.92), body)
	add("CatNose", V(0.08, 0.06, 0.05), Color3.fromRGB(205, 110, 115), CFrame.new(0, 1.0, -1.02), {Mesh = "Sphere"})
	for i = -1, 1 do
		add("CatStripe", V(0.64, 0.1, 0.12), stripe, CFrame.new(0, 0.97, 0.1 + i * 0.3) * CFrame.Angles(math.rad(-i * 8), 0, 0), {Material = FABRIC, Shadow = false})
	end
	for _, side in ipairs({-1, 1}) do
		add("CatEar", V(0.2, 0.26, 0.1), stripe, CFrame.new(side * 0.2, 1.4, -0.6) * CFrame.Angles(0, 0, math.rad(-14 * side)), {Class = "WedgePart", Material = FABRIC})
		add("CatEye", V(0.12, 0.1, 0.04), Color3.fromRGB(200, 225, 80), CFrame.new(side * 0.15, 1.1, -0.93), {Mesh = "Sphere", Material = Enum.Material.Neon, Shadow = false})
		-- Pupila vertical
		add("CatPupil", V(0.03, 0.09, 0.03), BLACK, CFrame.new(side * 0.15, 1.1, -0.955), {Shadow = false})
		for w = -1, 1 do
			add("CatWhisker", V(0.01, 0.01, 0.4), WHITE, CFrame.new(side * 0.3, 0.95 + w * 0.04, -0.9) * CFrame.Angles(0, math.rad(side * (18 + w * 8)), 0), {Shadow = false})
		end
		add("CatLegFront", V(0.16, 0.45, 0.16), fur, CFrame.new(side * 0.18, 0.24, -0.38), {Material = FABRIC})
		add("CatLegBack", V(0.2, 0.45, 0.3), fur, CFrame.new(side * 0.2, 0.26, 0.6), {Mesh = "Sphere", Material = FABRIC})
		add("CatPaw", V(0.18, 0.1, 0.24), cream, CFrame.new(side * 0.18, 0.05, -0.42), {Mesh = "Sphere", Shadow = false})
	end
	add("CatTail", V(0.12, 0.12, 0.7), fur, CFrame.new(0, 0.95, 0.95) * CFrame.Angles(math.rad(-40), 0, 0), body)
	add("CatTailTip", V(0.13, 0.13, 0.45), stripe, CFrame.new(0, 1.42, 1.2) * CFrame.Angles(math.rad(-75), 0, 0), body)
	return list, PET_ON_SILL
end

local function birdSpecs()
	local green = Color3.fromRGB(46, 160, 80)
	local list = {}
	local function add(name, size, color, cf, opts)
		table.insert(list, {Name = name, Size = size, Color = color, CFrame = cf, Opts = opts or {}})
	end
	add("BirdBody", V(0.4, 0.55, 0.45), green, CFrame.Angles(math.rad(-10), 0, 0), {Mesh = "Sphere"})
	add("BirdHead", V(0.36, 0.36, 0.36), Color3.fromRGB(220, 60, 50), CFrame.new(0, 0.42, -0.1), {Mesh = "Sphere"})
	add("BirdBeak", V(0.1, 0.12, 0.18), Color3.fromRGB(240, 190, 50), CFrame.new(0, 0.38, -0.3), {})
	for _, side in ipairs({-1, 1}) do
		add("BirdEye", V(0.07, 0.07, 0.05), BLACK, CFrame.new(side * 0.13, 0.47, -0.21), {Mesh = "Sphere", Shadow = false})
		add("BirdWing", V(0.08, 0.42, 0.38), darker(green, 0.2), CFrame.new(side * 0.22, -0.02, 0.03), {Mesh = "Sphere"})
	end
	add("BirdTail", V(0.22, 0.08, 0.55), Color3.fromRGB(50, 90, 200), CFrame.new(0, -0.25, 0.35) * CFrame.Angles(math.rad(35), 0, 0), {})
	return list, PET_ON_SHOULDER
end

-- Devuelve (lista de piezas sin padre, CFrame de colocacion en el marco del dueno con los pies en y = 0, nombre del segmento).
-- Las piezas ya traen su CFrame local; el que las use multiplica placement * part.CFrame. kind: "Cat" | "Dog" | "Bird"
function CharacterBuilder.CreatePet(kind)
	local specs, placement
	if kind == "Cat" then
		specs, placement = catSpecs()
	elseif kind == "Dog" then
		specs, placement = dogSpecs()
	elseif kind == "Bird" then
		specs, placement = birdSpecs()
	else
		return {}, CFrame.identity, "Pet"
	end
	local seg = if kind == "Bird" then "Torso" else "Pet"
	local parts = {}
	for _, s in ipairs(specs) do
		local o = s.Opts
		local p = Instance.new(o.Class or "Part")
		p.Name = s.Name
		p.Size = s.Size
		p.Color = s.Color
		p.Material = o.Material or Enum.Material.SmoothPlastic
		if p:IsA("Part") then
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
		end
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = o.Shadow ~= false and s.Size.Magnitude > 0.5
		p.CFrame = s.CFrame
		if o.Mesh then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType[o.Mesh]
			mesh.Parent = p
		end
		p:SetAttribute("Seg", seg)
		table.insert(parts, p)
	end
	return parts, placement, seg
end

local function addPet(model, pet)
	local parts, placement = CharacterBuilder.CreatePet(pet)
	for _, p in ipairs(parts) do
		p.CFrame = placement * p.CFrame
		p.Parent = model
	end
end

---------------------------------------------------------------------
-- look: tabla con Skin, Shirt, Pants, Glasses, Hat, Pet (y Special = "Licha" para la visita final)
-- isCopycat: pistas muy sutiles en la cara
---------------------------------------------------------------------
function CharacterBuilder.Build(look, isCopycat)
	local model = Instance.new("Model")
	model.Name = "Customer"

	local skin = look.Skin or Color3.fromRGB(200, 150, 110)
	local shirt = Config.Colors[look.Shirt] or Color3.new(1, 1, 1)
	local pants = Config.Colors[look.Pants] or Color3.new(0.2, 0.2, 0.2)
	local hair = hairColorFor(look)
	local cloth = {Material = Enum.Material.SmoothPlastic}  -- liso: el color de la ropa es la pista y la tela tejida lo oscurece
	local isAlice = look.Special == "Licha"

	-- Piernas y zapatos
	for _, side in ipairs({-1, 1}) do
		local seg = if side < 0 then "LegL" else "LegR"
		newPart(model, "Leg", Vector3.new(0.9, 1.75, 0.95), pants, Vector3.new(side * 0.5, 1.225, 0), seg, cloth)
		newPart(model, "Shoe", Vector3.new(0.92, 0.35, 1.25), SHOE, Vector3.new(side * 0.5, 0.175, -0.13), seg, {Material = Enum.Material.Leather})
	end

	-- Torso con cuello, botones y cinturon
	local torso = newPart(model, "Torso", Vector3.new(2, 2, 1), shirt, Vector3.new(0, 3, 0), "Torso", cloth)
	newPart(model, "Collar", Vector3.new(1.05, 0.2, 1.06), darker(shirt, 0.22), Vector3.new(0, 3.92, 0), "Torso", cloth)
	for i = 0, 2 do
		newPart(model, "Button", Vector3.new(0.12, 0.12, 0.05), darker(shirt, 0.35), Vector3.new(0, 3.5 - i * 0.4, -0.52), "Torso")
	end
	newPart(model, "Belt", Vector3.new(2.03, 0.22, 1.05), BELT, Vector3.new(0, 2.08, 0), "Torso", {Material = Enum.Material.Leather})
	newPart(model, "Buckle", Vector3.new(0.3, 0.2, 0.05), Color3.fromRGB(190, 170, 110), Vector3.new(0, 2.08, -0.54), "Torso", {Material = Enum.Material.Metal})

	-- Brazos: manga, puño, antebrazo y mano
	for _, side in ipairs({-1, 1}) do
		local seg = if side < 0 then "ArmL" else "ArmR"
		local x = side * 1.43
		newPart(model, "Sleeve", Vector3.new(0.85, 1.1, 0.92), shirt, Vector3.new(x, 3.4, 0), seg, cloth)
		newPart(model, "Cuff", Vector3.new(0.88, 0.15, 0.95), darker(shirt, 0.22), Vector3.new(x, 2.86, 0), seg, cloth)
		newPart(model, "Forearm", Vector3.new(0.72, 0.85, 0.78), skin, Vector3.new(x, 2.42, 0), seg)
		ball(model, "Hand", 0.62, skin, Vector3.new(x, 1.9, 0), seg)
	end

	-- Cabeza
	newPart(model, "Neck", Vector3.new(0.5, 0.3, 0.5), skin, Vector3.new(0, 4.1, 0), "Head")
	local head = ball(model, "Head", 1.4, skin, Vector3.new(0, 4.85, 0), "Head")
	for _, side in ipairs({-1, 1}) do
		newPart(model, "Ear", Vector3.new(0.15, 0.32, 0.25), darker(skin, 0.05), Vector3.new(side * 0.7, 4.85, 0.05), "Head")
	end
	local eyeX = buildFace(model, skin, hair, isCopycat)

	-- Pelo
	newPart(model, "HairTop", Vector3.new(1.42, 0.42, 1.32), hair, Vector3.new(0, 5.4, 0.08), "Head", cloth)
	newPart(model, "HairBack", Vector3.new(1.32, 0.85, 0.36), hair, Vector3.new(0, 4.98, 0.55), "Head", cloth)
	newPart(model, "Fringe", Vector3.new(1.22, 0.18, 0.22), hair, Vector3.new(0, 5.27, -0.58), "Head", cloth)
	for _, side in ipairs({-1, 1}) do
		newPart(model, "Sideburn", Vector3.new(0.14, 0.5, 0.5), hair, Vector3.new(side * 0.66, 5.1, 0.2), "Head", cloth)
	end

	if look.Glasses then
		buildGlasses(model, eyeX)
	end
	if look.Hat then
		newPart(model, "HatTop", Vector3.new(1.52, 0.48, 1.52), HAT, Vector3.new(0, 5.64, 0.03), "Head", cloth)
		newPart(model, "HatBand", Vector3.new(1.54, 0.12, 1.54), darker(HAT, 0.4), Vector3.new(0, 5.45, 0.03), "Head", cloth)
		newPart(model, "HatBrim", Vector3.new(1.5, 0.1, 0.8), HAT, Vector3.new(0, 5.42, -0.98), "Head", cloth)
	end

	if isAlice then
		-- Ms. Alice: reboso sobre los hombros, falda larga y chongo gris
		local shawl = Color3.fromRGB(115, 38, 62)
		newPart(model, "Shawl", Vector3.new(2.6, 1.05, 1.28), shawl, Vector3.new(0, 3.62, 0), "Torso", cloth)
		for _, side in ipairs({-1, 1}) do
			newPart(model, "ShawlDrape", Vector3.new(0.6, 1.5, 0.15), shawl, Vector3.new(side * 0.55, 2.9, -0.6), "Torso", cloth)
		end
		newPart(model, "Skirt", Vector3.new(2.15, 1.5, 1.2), pants, Vector3.new(0, 1.35, 0), "Torso", cloth)
		ball(model, "Bun", 0.62, hair, Vector3.new(0, 5.42, 0.55), "Head", cloth)
		-- La pista: una esquina de bolsa plastica blanca asomando por debajo del reboso
		newPart(model, "BagCorner", Vector3.new(0.45, 0.6, 0.45), Color3.fromRGB(240, 240, 232), Vector3.new(1.05, 2.25, 0.5), "Torso",
			{Material = Enum.Material.Fabric, Transparency = 0.1})
		newPart(model, "BagKnot", Vector3.new(0.15, 0.25, 0.15), Color3.fromRGB(230, 230, 222), Vector3.new(1.05, 2.65, 0.55), "Torso",
			{Material = Enum.Material.Fabric})
	end

	addPet(model, look.Pet)

	model.PrimaryPart = torso
	return model, head
end

return CharacterBuilder
