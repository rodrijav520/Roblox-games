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
-- Perros y gatos se arman en el piso junto al dueno y luego se suben, de perfil, a la repisa de afuera
-- de la ventanilla (unos 1.3 studs sobre los pies del dueno y 0.9 hacia la ventanilla) para que se vean desde adentro.
local PET_PIVOT = CFrame.new(2.1, 0, 0.1)
local PET_ON_SILL = CFrame.new(3.0, 1.32, -0.9) * CFrame.Angles(0, math.rad(90), 0)

local function liftPet(model)
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and p:GetAttribute("Seg") == "Pet" then
			p.CFrame = PET_ON_SILL * PET_PIVOT:ToObjectSpace(p.CFrame)
		end
	end
end

local function addPet(model, pet)
	if pet == "Cat" then
		local fur = Color3.fromRGB(215, 130, 55)
		local stripe = darker(fur, 0.25)
		newPart(model, "CatBody", Vector3.new(0.6, 0.55, 1.25), fur, Vector3.new(2.1, 0.6, 0.1), "Pet", {Material = Enum.Material.Fabric})
		newPart(model, "CatStripe", Vector3.new(0.62, 0.12, 0.9), stripe, Vector3.new(2.1, 0.86, 0.15), "Pet", {Material = Enum.Material.Fabric})
		ball(model, "CatHead", 0.62, fur, Vector3.new(2.1, 1.02, -0.62), "Pet", {Material = Enum.Material.Fabric})
		for _, side in ipairs({-1, 1}) do
			newPart(model, "CatEar", Vector3.new(0.14, 0.24, 0.14), stripe,
				CFrame.new(2.1 + side * 0.18, 1.36, -0.6) * CFrame.Angles(0, 0, math.rad(-12 * side)), "Pet")
			newPart(model, "CatEye", Vector3.new(0.1, 0.08, 0.03), Color3.fromRGB(200, 220, 80), Vector3.new(2.1 + side * 0.12, 1.08, -0.92), "Pet",
				{Material = Enum.Material.Neon})
			newPart(model, "CatLegFront", Vector3.new(0.15, 0.4, 0.15), fur, Vector3.new(2.1 + side * 0.18, 0.2, -0.35), "Pet")
			newPart(model, "CatLegBack", Vector3.new(0.15, 0.4, 0.15), fur, Vector3.new(2.1 + side * 0.18, 0.2, 0.55), "Pet")
		end
		newPart(model, "CatNose", Vector3.new(0.08, 0.06, 0.03), Color3.fromRGB(200, 110, 110), Vector3.new(2.1, 0.98, -0.94), "Pet")
		newPart(model, "CatTail", Vector3.new(0.12, 0.12, 0.85), fur,
			CFrame.new(2.1, 1.05, 0.95) * CFrame.Angles(math.rad(-50), 0, 0), "Pet")
		liftPet(model)
	elseif pet == "Dog" then
		local fur = Color3.fromRGB(125, 85, 50)
		local dark = darker(fur, 0.35)
		newPart(model, "DogBody", Vector3.new(0.85, 0.75, 1.6), fur, Vector3.new(2.15, 0.85, 0.1), "Pet", {Material = Enum.Material.Fabric})
		newPart(model, "DogChest", Vector3.new(0.8, 0.7, 0.4), fur, CFrame.new(2.15, 1.05, -0.65) * CFrame.Angles(math.rad(15), 0, 0), "Pet", {Material = Enum.Material.Fabric})
		newPart(model, "DogHead", Vector3.new(0.7, 0.65, 0.7), fur, Vector3.new(2.15, 1.55, -0.95), "Pet", {Material = Enum.Material.Fabric})
		newPart(model, "DogSnout", Vector3.new(0.4, 0.32, 0.4), darker(fur, 0.15), Vector3.new(2.15, 1.42, -1.42), "Pet")
		newPart(model, "DogNose", Vector3.new(0.18, 0.12, 0.08), BLACK, Vector3.new(2.15, 1.52, -1.64), "Pet")
		newPart(model, "DogCollar", Vector3.new(0.76, 0.14, 0.72), Color3.fromRGB(190, 40, 40), Vector3.new(2.15, 1.22, -0.92), "Pet")
		for _, side in ipairs({-1, 1}) do
			newPart(model, "DogEar", Vector3.new(0.14, 0.45, 0.32), dark,
				CFrame.new(2.15 + side * 0.4, 1.5, -0.9) * CFrame.Angles(0, 0, math.rad(10 * side)), "Pet")
			newPart(model, "DogEye", Vector3.new(0.09, 0.09, 0.03), BLACK, Vector3.new(2.15 + side * 0.17, 1.65, -1.31), "Pet")
			newPart(model, "DogLegFront", Vector3.new(0.2, 0.55, 0.2), fur, Vector3.new(2.15 + side * 0.25, 0.28, -0.5), "Pet")
			newPart(model, "DogLegBack", Vector3.new(0.2, 0.55, 0.2), fur, Vector3.new(2.15 + side * 0.25, 0.28, 0.7), "Pet")
		end
		newPart(model, "DogTail", Vector3.new(0.12, 0.12, 0.7), dark,
			CFrame.new(2.15, 1.25, 1.1) * CFrame.Angles(math.rad(-35), 0, 0), "Pet")
		liftPet(model)
	elseif pet == "Bird" then
		-- Perico en el hombro derecho
		local green = Color3.fromRGB(46, 160, 80)
		newPart(model, "BirdBody", Vector3.new(0.4, 0.55, 0.45), green, CFrame.new(1.45, 4.3, 0.05) * CFrame.Angles(math.rad(-10), 0, 0), "Torso")
		ball(model, "BirdHead", 0.36, Color3.fromRGB(220, 60, 50), Vector3.new(1.45, 4.72, -0.05), "Head")
		newPart(model, "BirdBeak", Vector3.new(0.1, 0.12, 0.18), Color3.fromRGB(240, 190, 50), Vector3.new(1.45, 4.68, -0.27), "Head")
		newPart(model, "BirdEye", Vector3.new(0.38, 0.06, 0.06), BLACK, Vector3.new(1.45, 4.76, -0.12), "Head")
		for _, side in ipairs({-1, 1}) do
			newPart(model, "BirdWing", Vector3.new(0.08, 0.42, 0.38), darker(green, 0.2), Vector3.new(1.45 + side * 0.22, 4.28, 0.08), "Torso")
		end
		newPart(model, "BirdTail", Vector3.new(0.22, 0.08, 0.55), Color3.fromRGB(50, 90, 200),
			CFrame.new(1.45, 4.05, 0.4) * CFrame.Angles(math.rad(35), 0, 0), "Torso")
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
