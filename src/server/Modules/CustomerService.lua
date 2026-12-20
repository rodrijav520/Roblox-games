-- CustomerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > CustomerService
-- Arma a los clientes (vecinos reales o Copycats), los hace caminar, respirar y hablar.
-- Los vecinos son R15 realistas (ver NeighborRig). Los reales parpadean y se mueven un poco; los Copycats nunca parpadean y se quedan mirando.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local NeighborRig = require(script.Parent:WaitForChild("NeighborRig"))

local CustomerService = {}

local markers = workspace:WaitForChild("Store"):WaitForChild("Markers")

-- Precalienta los modelos R15 de los vecinos y sus retratos para el cuaderno (en segundo plano)
NeighborRig.Init()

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

-- Cambios que se ven a simple vista y cambios dificiles (para las noches avanzadas)
local CLEAR_CHANGES = {"Shirt", "Hat", "Glasses", "Pet", "FakeOrder"}
local SUBTLE_CHANGES = {"Owes", "Pants", "Order"}

local function shuffled(list)
	local t = table.clone(list)
	for i = #t, 2, -1 do
		local j = math.random(1, i)
		t[i], t[j] = t[j], t[i]
	end
	return t
end

-- Cambia de 1 a 2 detalles del vecino para crear un Copycat.
-- subtleChance: probabilidad de que cada cambio sea de los dificiles (deuda, pantalon, pedido cambiado)
local function makeCopycat(neighbor, howMany, subtleChance)
	local fake = copyTable(neighbor)
	local clear = shuffled(CLEAR_CHANGES)
	local subtle = shuffled(SUBTLE_CHANGES)
	local changes = {}
	local function take(pool)
		local change = table.remove(pool, 1)
		-- Pedido raro y pedido cambiado no van juntos
		if change == "FakeOrder" or change == "Order" then
			local other = if change == "FakeOrder" then "Order" else "FakeOrder"
			for _, p in ipairs({clear, subtle}) do
				local idx = table.find(p, other)
				if idx then
					table.remove(p, idx)
				end
			end
		end
		return change
	end
	for _ = 1, howMany do
		local pool = if (math.random() < (subtleChance or 0) and #subtle > 0) or #clear == 0 then subtle else clear
		local change = take(pool)
		if change then
			applyChange(fake, neighbor, change)
			table.insert(changes, change)
		end
	end
	return fake, changes
end

-- Bolsa barajada: todos los vecinos pasan antes de que alguno repita, y nunca el mismo dos veces seguidas
local bag = {}
local lastNeighbor = nil
local copycatStreak, realStreak = 0, 0

local function drawNeighbor()
	if #bag == 0 then
		bag = shuffled(Config.Neighbors)
		if bag[#bag] == lastNeighbor and #bag > 1 then
			bag[1], bag[#bag] = bag[#bag], bag[1]
		end
	end
	local n = table.remove(bag)
	lastNeighbor = n
	return n
end

-- Empieza una partida nueva: bolsa y rachas en cero
function CustomerService.ResetRun()
	bag = {}
	lastNeighbor = nil
	copycatStreak, realStreak = 0, 0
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

local function standCFrame(position, lookAtPosition)
	local p = position + Vector3.new(0, 3, 0)
	local l = Vector3.new(lookAtPosition.X, p.Y, lookAtPosition.Z)
	return CFrame.lookAt(p, l)
end

---------------------------------------------------------------------
-- Movimiento: el modelo y su animacion viven en NeighborRig (R15 o piezas); aqui solo se mueve la raiz
---------------------------------------------------------------------
-- Camina (o gira) hasta targetCFrame en "seconds" segundos
local function moveTo(visit, targetCFrame, seconds, walking)
	local rig = visit.Rig
	local startCF = visit.Root
	local distance = (targetCFrame.Position - startCF.Position).Magnitude
	rig:SetMoving(walking == true, if seconds > 0 then distance / seconds else 0)
	local value = Instance.new("CFrameValue")
	value.Value = startCF
	local conn = value.Changed:Connect(function(cf)
		visit.Root = cf
		rig:SetRoot(cf)
	end)
	local tween = TweenService:Create(value, TweenInfo.new(seconds, Enum.EasingStyle.Linear), {Value = targetCFrame})
	tween:Play()
	tween.Completed:Wait()
	conn:Disconnect()
	value:Destroy()
	visit.Root = targetCFrame
	rig:SetRoot(targetCFrame)
	rig:SetMoving(false)
end

local function orderLine(name, orderName, owes)
	local line = "Evening! I'm " .. name .. ". Can I get " .. orderName .. ", please?"
	if owes > 0 then
		line = line .. " Put it on my tab, I owe $" .. owes .. "."
	else
		line = line .. " I don't owe anything."
	end
	return line
end

-- Segundo producto de un pedido doble: uno comun, de preferencia de otro lugar de la tienda
-- (Cooler, Storeroom, Shelf) para que el grupo se reparta. avoidId: producto que no puede salir
local function pickSecondItem(firstId, avoidId)
	local first = firstId and Config.GetProduct(firstId)
	local otherPlace, any = {}, {}
	for _, p in ipairs(Config.Products) do
		if p.Id ~= firstId and p.Id ~= avoidId then
			table.insert(any, p.Id)
			if not first or p.Location ~= first.Location then
				table.insert(otherPlace, p.Id)
			end
		end
	end
	local pool = if #otherPlace > 0 then otherPlace else any
	return pool[math.random(1, #pool)]
end

local function newVisitRecord(neighbor, look, isCopycat, rig)
	local visit = {
		Neighbor = neighbor,
		Look = look,
		IsCopycat = isCopycat,
		Rig = rig,
		Model = rig.Model,
		Root = rig.Model.PrimaryPart.CFrame,
		Speech = buildSpeech(rig.Head),
		Decided = false,
	}
	return visit
end

---------------------------------------------------------------------
-- API
---------------------------------------------------------------------
-- Crea una visita: elige vecino, decide si es Copycat, arma el modelo
-- nightParams: lo que devuelve Config.Difficulty(modo, noche)
function CustomerService.NewVisit(nightParams)
	local neighbor = drawNeighbor()
	local isCopycat = math.random() < nightParams.CopycatChance
	-- Sin rachas raras: nunca mas de 2 Copycats seguidos ni mas de 4 vecinos reales seguidos
	if copycatStreak >= 2 then
		isCopycat = false
	elseif realStreak >= 4 and nightParams.CopycatChance > 0 then
		isCopycat = true
	end
	if isCopycat then
		copycatStreak, realStreak = copycatStreak + 1, 0
	else
		copycatStreak, realStreak = 0, realStreak + 1
	end
	local look, changes = neighbor, nil
	if isCopycat then
		look, changes = makeCopycat(neighbor, math.random(nightParams.Changes[1], nightParams.Changes[2]), nightParams.SubtleChance)
	end

	-- Productos del pedido (1 o 2). Un pedido raro (FakeOrderName) no se puede entregar
	local items = {}
	if look.FakeOrderName then
		table.insert(items, {Name = look.FakeOrderName, Fake = true})
	else
		local product = Config.GetProduct(look.Order)
		table.insert(items, {Id = look.Order, Name = product and product.Name or "something", Location = product and product.Location})
	end
	local forceDouble = CustomerService.ForceDouble
	CustomerService.ForceDouble = false
	if forceDouble or math.random() < (nightParams.DoubleOrderChance or 0) then
		-- Un Copycat que cambio su producto de siempre no puede pedir justo el de siempre como segundo
		local avoid = nil
		if isCopycat and changes and (table.find(changes, "Order") or table.find(changes, "FakeOrder")) then
			avoid = neighbor.Order
		end
		local secondId = pickSecondItem(items[1].Id, avoid)
		local second = Config.GetProduct(secondId)
		if second then
			table.insert(items, {Id = second.Id, Name = second.Name, Location = second.Location})
			if math.random() < 0.5 then
				items[1], items[2] = items[2], items[1]
			end
		end
	end
	local names, hasFake, fakeName = {}, false, nil
	for _, it in ipairs(items) do
		table.insert(names, it.Name)
		if it.Fake then
			hasFake, fakeName = true, it.Name
		end
	end
	local orderName = table.concat(names, " and ")

	local visit = newVisitRecord(neighbor, look, isCopycat, NeighborRig.Create(look, isCopycat))
	visit.Changes = changes
	visit.Items = items
	visit.Delivered = {}
	visit.HasFake = hasFake
	visit.FakeName = fakeName
	visit.OrderId = items[1].Id          -- compatibilidad: primer producto (nil si es un pedido raro)
	visit.OrderName = orderName
	visit.DecisionTime = Config.DecisionTime + (if #items > 1 then Config.DoubleOrderExtraTime else 0)
	visit.Line = orderLine(neighbor.Name, orderName, look.Owes)
	return visit
end

-- Lo que ve la interfaz: state.Order = {Items, Names, Delivered, Locations, Double, Fake, Time}
-- Items: ids de producto (o el nombre si es un pedido raro); Delivered/Locations van por id
function CustomerService.OrderPayload(visit)
	if not visit or visit.IsLicha or not visit.Items or #visit.Items == 0 then
		return nil
	end
	local items, names, delivered, locations = {}, {}, {}, {}
	for _, it in ipairs(visit.Items) do
		table.insert(items, it.Id or it.Name)
		table.insert(names, it.Name)
		if it.Id then
			locations[it.Id] = it.Location
			if visit.Delivered[it.Id] then
				delivered[it.Id] = true
			end
		end
	end
	return {Items = items, Names = names, Delivered = delivered, Locations = locations,
		Double = #items > 1, Fake = visit.HasFake == true, Time = visit.DecisionTime}
end

-- Nombres de lo que todavia falta entregar
function CustomerService.MissingNames(visit)
	local list = {}
	for _, it in ipairs(visit.Items or {}) do
		if not (it.Id and visit.Delivered[it.Id]) then
			table.insert(list, it.Name)
		end
	end
	return list
end

-- Lugares donde todavia hay que buscar ("Cooler + Storeroom"), sin repetir; nil si no falta nada
function CustomerService.MissingPlaces(visit)
	local places = {}
	for _, it in ipairs(visit.Items or {}) do
		if it.Location and not visit.Delivered[it.Id] and not table.find(places, it.Location) then
			table.insert(places, it.Location)
		end
	end
	if #places == 0 then
		return nil
	end
	return table.concat(places, " + ")
end

function CustomerService.IsComplete(visit)
	if not visit.Items or #visit.Items == 0 or visit.HasFake then
		return false
	end
	for _, it in ipairs(visit.Items) do
		if not visit.Delivered[it.Id] then
			return false
		end
	end
	return true
end

-- Entrega los productos que lleva un jugador (lista de ids) y devuelve los ids que sirvieron
function CustomerService.Deliver(visit, heldIds)
	local given = {}
	if visit.HasFake then
		return given
	end
	for _, id in ipairs(heldIds) do
		for _, it in ipairs(visit.Items or {}) do
			if it.Id == id and not visit.Delivered[id] then
				visit.Delivered[id] = true
				table.insert(given, id)
				break
			end
		end
	end
	return given
end

-- La visita final de la noche 5: Mr. Bag disfrazado de Ms. Alice
function CustomerService.NewLichaVisit()
	local look = Config.Licha
	local visit = newVisitRecord(look, look, true, NeighborRig.Create(look, true))
	visit.IsLicha = true
	visit.Items = {}
	visit.Delivered = {}
	visit.DecisionTime = Config.DecisionTime
	visit.OrderId = nil
	visit.OrderName = ""
	visit.Line = look.Line
	visit.SellText = "Open the gate"
	return visit
end

function CustomerService.WalkIn(visit)
	local spawnPos = markers.CustomerSpawn.Position
	local spotPos = markers.CustomerSpot.Position
	visit.Root = standCFrame(spawnPos, spotPos)
	visit.Rig:SetRoot(visit.Root)
	visit.Rig:Snap()
	-- La mascota va sentada en la repisa de la ventanilla: mientras su dueno camina por la banqueta no se muestra
	visit.Rig:SetPetVisible(false)
	visit.Model.Parent = workspace
	moveTo(visit, standCFrame(spotPos, spotPos + (spotPos - spawnPos)), Config.WalkTime, true)
	moveTo(visit, standCFrame(spotPos, spotPos + Vector3.new(0, 0, 5)), 0.3, false)
	visit.Rig:SetPetVisible(true)
	visit.Rig:SetAtWindow(true)
	Sounds.Play("CustomerBell", visit.Model.PrimaryPart)
	CustomerService.Say(visit, visit.Line)
end

function CustomerService.Say(visit, text)
	if visit and visit.Speech and visit.Speech.Parent then
		visit.Speech.Text = text
		visit.Speech.Visible = text ~= ""
	end
end

local IMPATIENT_REAL = {
	"Hello? I don't have all night.",
	"Could you hurry up a little?",
	"It's cold out here...",
	"Is anyone working tonight?",
}
local IMPATIENT_COPY = {
	"I can wait. I can wait a long time.",
	"Open up. Open up. Open up.",
	"Why are you looking at me like that?",
}

-- El cliente se queja cuando se le acaba la paciencia. Devuelve la frase.
function CustomerService.Impatient(visit)
	local line
	if visit.IsLicha then
		line = "Sweetie, it's freezing. Please open the gate."
	elseif visit.IsCopycat then
		line = IMPATIENT_COPY[math.random(1, #IMPATIENT_COPY)]
	else
		line = IMPATIENT_REAL[math.random(1, #IMPATIENT_REAL)]
	end
	CustomerService.Say(visit, line)
	return line
end

function CustomerService.WalkOut(visit)
	if not visit.Model.Parent then
		visit.Rig:Destroy()
		return
	end
	local spotPos = markers.CustomerSpot.Position
	local exitPos = markers.CustomerExit.Position
	task.wait(1.2)
	CustomerService.Say(visit, "")
	visit.Rig:SetAtWindow(false)
	visit.Rig:SetPetVisible(false)
	moveTo(visit, standCFrame(spotPos, exitPos), 0.3, false)
	moveTo(visit, standCFrame(exitPos, exitPos + (exitPos - spotPos)), Config.WalkTime, true)
	visit.Rig:Destroy()
end

function CustomerService.Remove(visit)
	if visit then
		if visit.Rig then
			visit.Rig:Destroy()
		elseif visit.Model then
			visit.Model:Destroy()
		end
	end
end

return CustomerService
