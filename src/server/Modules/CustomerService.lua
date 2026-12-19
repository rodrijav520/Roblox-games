-- CustomerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > CustomerService
-- Arma a los clientes (vecinos reales o Copycats), los hace caminar y hablar.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CharacterBuilder = require(Shared:WaitForChild("CharacterBuilder"))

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

local CHANGES = {"Shirt", "Pants", "Glasses", "Hat", "Pet", "Order", "FakeOrder", "Owes"}

local function applyChange(fake, neighbor, change)
	if change == "Shirt" then
		fake.Shirt = pickOther(Config.ShirtColors, neighbor.Shirt)
	elseif change == "Pants" then
		fake.Pants = pickOther(Config.PantsColors, neighbor.Pants)
	elseif change == "Glasses" then
		fake.Glasses = not neighbor.Glasses
	elseif change == "Hat" then
		fake.Hat = not neighbor.Hat
	elseif change == "Pet" then
		fake.Pet = pickOther(Config.Pets, neighbor.Pet)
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
end

-- Cambia de 1 a 2 detalles del vecino para crear un Copycat
local function makeCopycat(neighbor, howMany)
	local fake = copyTable(neighbor)
	local pool = table.clone(CHANGES)
	local changes = {}
	for _ = 1, howMany do
		local i = math.random(1, #pool)
		local change = table.remove(pool, i)
		-- Pedido raro y pedido cambiado no van juntos
		if change == "FakeOrder" or change == "Order" then
			local other = table.find(pool, if change == "FakeOrder" then "Order" else "FakeOrder")
			if other then
				table.remove(pool, other)
			end
		end
		applyChange(fake, neighbor, change)
		table.insert(changes, change)
	end
	return fake, changes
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
	label.Visible = false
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
	local p = position + Vector3.new(0, 3, 0)
	local l = Vector3.new(lookAtPosition.X, p.Y, lookAtPosition.Z)
	return CFrame.lookAt(p, l)
end

local function orderLine(name, look)
	local line = "Good evening! I'm " .. name .. ". Can I get " .. look.OrderName .. ", please?"
	if look.Owes > 0 then
		line = line .. " Put it on my tab, I owe " .. look.Owes .. "."
	else
		line = line .. " I don't owe anything."
	end
	return line
end

-- Crea una visita: elige vecino, decide si es Copycat, arma el modelo
-- nightParams: la fila de Config.Nights de esta noche
function CustomerService.NewVisit(nightParams)
	local neighbor = Config.Neighbors[math.random(1, #Config.Neighbors)]
	local isCopycat = math.random() < nightParams.CopycatChance
	local look, changes = neighbor, nil
	if isCopycat then
		look, changes = makeCopycat(neighbor, math.random(nightParams.Changes[1], nightParams.Changes[2]))
	end

	local orderName
	if look.FakeOrderName then
		orderName = look.FakeOrderName
	else
		local product = Config.GetProduct(look.Order)
		orderName = product and product.Name or "something"
	end

	local model, head = CharacterBuilder.Build(look, isCopycat)
	local line = orderLine(neighbor.Name, {OrderName = orderName, Owes = look.Owes})

	return {
		Neighbor = neighbor,
		Look = look,
		IsCopycat = isCopycat,
		Changes = changes,
		OrderId = if look.FakeOrderName then nil else look.Order,
		OrderName = orderName,
		Line = line,
		Model = model,
		Speech = buildSpeech(head),
		Decided = false,
	}
end

-- La visita final de la noche 5: Mr. Bag disfrazado de Doña Licha
function CustomerService.NewLichaVisit()
	local look = Config.Licha
	local model, head = CharacterBuilder.Build(look, true)
	return {
		Neighbor = look,
		Look = look,
		IsCopycat = true,
		IsLicha = true,
		OrderId = nil,
		OrderName = "",
		Line = look.Line,
		SellText = "Open the gate",
		Model = model,
		Speech = buildSpeech(head),
		Decided = false,
	}
end

function CustomerService.WalkIn(visit)
	local spawnPos = markers.CustomerSpawn.Position
	local spotPos = markers.CustomerSpot.Position
	visit.Model:PivotTo(standCFrame(spawnPos, spotPos))
	visit.Model.Parent = workspace
	moveTo(visit.Model, standCFrame(spotPos, spotPos + (spotPos - spawnPos)), Config.WalkTime)
	moveTo(visit.Model, standCFrame(spotPos, spotPos + Vector3.new(0, 0, 5)), 0.3)
	CustomerService.Say(visit, visit.Line)
end

function CustomerService.Say(visit, text)
	if visit and visit.Speech and visit.Speech.Parent then
		visit.Speech.Text = text
		visit.Speech.Visible = text ~= ""
	end
end

function CustomerService.WalkOut(visit)
	if not visit.Model.Parent then
		return
	end
	local spotPos = markers.CustomerSpot.Position
	local exitPos = markers.CustomerExit.Position
	task.wait(1.2)
	CustomerService.Say(visit, "")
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
