-- CharacterBuilder (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > CharacterBuilder
-- Arma un vecino de bloques. Lo usa el servidor (clientes en la ventanilla) y el cliente (dibujo del cuaderno).
-- El modelo mira hacia -Z, los pies quedan en y = 0 y el torso (PrimaryPart) en y = 3.

local Config = require(script.Parent:WaitForChild("Config"))

local CharacterBuilder = {}

local EYE = Color3.fromRGB(20, 20, 20)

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
	p.CanQuery = false
	p.CastShadow = false
	p.CFrame = CFrame.new(offset)
	p.Parent = model
	return p
end

local function addPet(model, pet)
	if pet == "Cat" then
		local c = Config.Colors.Orange
		newPart(model, "CatBody", Vector3.new(0.8, 0.7, 1.4), c, Vector3.new(2, 0.35, 0))
		newPart(model, "CatHead", Vector3.new(0.7, 0.6, 0.6), c, Vector3.new(2, 0.9, -0.8))
		newPart(model, "CatEarL", Vector3.new(0.15, 0.25, 0.15), c, Vector3.new(1.8, 1.3, -0.8))
		newPart(model, "CatEarR", Vector3.new(0.15, 0.25, 0.15), c, Vector3.new(2.2, 1.3, -0.8))
		newPart(model, "CatTail", Vector3.new(0.15, 0.15, 0.9), c, Vector3.new(2, 0.6, 1.1))
	elseif pet == "Dog" then
		newPart(model, "DogBody", Vector3.new(1, 1, 1.8), Config.Colors.Brown, Vector3.new(2, 0.6, 0))
		newPart(model, "DogHead", Vector3.new(0.9, 0.8, 0.8), Config.Colors.Brown, Vector3.new(2, 1.3, -1.1))
		newPart(model, "DogEar", Vector3.new(1.1, 0.4, 0.3), Config.Colors.Black, Vector3.new(2, 1.6, -1.0))
	elseif pet == "Bird" then
		newPart(model, "BirdBody", Vector3.new(0.45, 0.6, 0.45), Color3.fromRGB(46, 170, 90), Vector3.new(1.5, 4.35, 0))
		newPart(model, "BirdHead", Vector3.new(0.35, 0.35, 0.35), Color3.fromRGB(230, 70, 60), Vector3.new(1.5, 4.8, -0.05))
		newPart(model, "BirdBeak", Vector3.new(0.12, 0.12, 0.2), Color3.fromRGB(250, 190, 40), Vector3.new(1.5, 4.78, -0.3))
	end
end

-- look: tabla con Skin, Shirt, Pants, Glasses, Hat, Pet (y Special = "Licha" para la visita final)
-- isCopycat: la boca del Copycat es un poco mas ancha (pista muy sutil)
function CharacterBuilder.Build(look, isCopycat)
	local model = Instance.new("Model")
	model.Name = "Customer"

	local skin = look.Skin or Color3.fromRGB(200, 150, 110)
	local shirt = Config.Colors[look.Shirt] or Color3.new(1, 1, 1)
	local pants = Config.Colors[look.Pants] or Color3.new(0.2, 0.2, 0.2)

	newPart(model, "LeftLeg", Vector3.new(1, 2, 1), pants, Vector3.new(-0.5, 1, 0))
	newPart(model, "RightLeg", Vector3.new(1, 2, 1), pants, Vector3.new(0.5, 1, 0))
	local torso = newPart(model, "Torso", Vector3.new(2, 2, 1), shirt, Vector3.new(0, 3, 0))
	newPart(model, "LeftArm", Vector3.new(1, 2, 1), skin, Vector3.new(-1.5, 3, 0))
	newPart(model, "RightArm", Vector3.new(1, 2, 1), skin, Vector3.new(1.5, 3, 0))
	local head = newPart(model, "Head", Vector3.new(1.3, 1.3, 1.3), skin, Vector3.new(0, 4.65, 0))

	newPart(model, "EyeL", Vector3.new(0.18, 0.18, 0.05), EYE, Vector3.new(-0.28, 4.8, -0.66))
	newPart(model, "EyeR", Vector3.new(0.18, 0.18, 0.05), EYE, Vector3.new(0.28, 4.8, -0.66))
	local mouthWidth = isCopycat and 0.75 or 0.45
	newPart(model, "Mouth", Vector3.new(mouthWidth, 0.1, 0.05), EYE, Vector3.new(0, 4.35, -0.66))

	if look.Glasses then
		newPart(model, "Glasses", Vector3.new(1.0, 0.3, 0.08), Color3.fromRGB(15, 15, 15), Vector3.new(0, 4.8, -0.7))
	end
	if look.Hat then
		newPart(model, "HatTop", Vector3.new(1.4, 0.5, 1.4), Config.Colors.Red, Vector3.new(0, 5.55, 0))
		newPart(model, "HatBrim", Vector3.new(1.4, 0.12, 0.7), Config.Colors.Red, Vector3.new(0, 5.36, -0.95))
	end

	if look.Special == "Licha" then
		local shawl = Color3.fromRGB(120, 40, 70)
		newPart(model, "Shawl", Vector3.new(2.3, 0.9, 1.25), shawl, Vector3.new(0, 3.65, 0))
		newPart(model, "ShawlTail", Vector3.new(0.6, 1.4, 0.2), shawl, Vector3.new(-0.6, 2.9, 0.6))
		newPart(model, "Bun", Vector3.new(0.7, 0.6, 0.6), Color3.fromRGB(190, 190, 190), Vector3.new(0, 5.4, 0.45))
		newPart(model, "HairTop", Vector3.new(1.35, 0.3, 1.35), Color3.fromRGB(170, 170, 170), Vector3.new(0, 5.35, 0))
		-- La pista: una bolsa blanca que se asoma por debajo del reboso
		local bag = newPart(model, "BagCorner", Vector3.new(0.5, 0.7, 0.5), Color3.fromRGB(240, 240, 232), Vector3.new(1.05, 2.1, 0.45))
		bag.Material = Enum.Material.Fabric
	end

	addPet(model, look.Pet)

	model.PrimaryPart = torso
	return model, head
end

return CharacterBuilder
