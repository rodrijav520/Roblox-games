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
	gui.StudsOffset = Vector3.new(0, 2.2, 0)
	gui.MaxDistance = 40
	gui.AlwaysOnTop = true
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

	local line = "Good evening! I'm " .. neighbor.Name .. ". Can I get " .. orderName .. ", please?"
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
		OrderId = if look.FakeOrderName then nil else look.Order,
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
