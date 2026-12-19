-- CustomerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > CustomerService
-- Arma a los clientes (vecinos reales o Copycats), los hace caminar, respirar y hablar.
-- Los vecinos reales parpadean y se mueven un poco; los Copycats nunca parpadean y se quedan mirando.

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CharacterBuilder = require(Shared:WaitForChild("CharacterBuilder"))
local Sounds = require(Shared:WaitForChild("Sounds"))

local CustomerService = {}

local markers = workspace:WaitForChild("Store"):WaitForChild("Markers")

local UPDATE_RATE = 1 / 30
local STEP_CADENCE = 11

-- Articulaciones relativas al torso (el torso queda en y = 3 al construir)
local JOINTS = {
	Head = CFrame.new(0, 1.0, 0),
	ArmL = CFrame.new(-1.43, 0.9, 0),
	ArmR = CFrame.new(1.43, 0.9, 0),
	LegL = CFrame.new(-0.5, -0.95, 0),
	LegR = CFrame.new(0.5, -0.95, 0),
}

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
-- Animacion: cada visita tiene un "esqueleto" simple y una sola conexion a Heartbeat
---------------------------------------------------------------------
local function nearestPlayerPos(from)
	local best, bestDist = nil, math.huge
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and root.Position.Y < 100 then
			local d = (root.Position - from).Magnitude
			if d < bestDist then
				best, bestDist = root.Position, d
			end
		end
	end
	return best
end

local function setLids(visit, closed)
	for _, lid in ipairs(visit.Lids) do
		lid.Transparency = if closed then 0 else 1
	end
end

local function applyPose(visit)
	local pose = visit.Pose
	local root = visit.Root
	local t = pose.Time
	local swing = if pose.Moving then math.sin(pose.Phase) else 0

	local body = root
	if pose.Moving then
		body = root * CFrame.new(0, math.abs(swing) * 0.12, 0)
	else
		-- Respiracion y balanceo leve
		body = root * CFrame.new(0, math.sin(t * 1.7) * 0.03, 0) * CFrame.Angles(0, 0, math.sin(t * 0.8) * 0.012)
	end

	local idleArm = if pose.Moving then 0 else math.sin(t * 1.7) * 0.04
	local segs = {
		Torso = CFrame.identity,
		Pet = CFrame.identity,
		Head = CFrame.Angles(pose.HeadPitch, pose.HeadYaw, 0) * CFrame.Angles(0, 0, pose.HeadTilt),
		ArmL = CFrame.Angles(swing * 0.6 + idleArm, 0, 0),
		ArmR = CFrame.Angles(-swing * 0.6 - idleArm, 0, 0),
		LegL = CFrame.Angles(-swing * 0.5, 0, 0),
		LegR = CFrame.Angles(swing * 0.5, 0, 0),
	}
	local segCF = {}
	for seg, rot in pairs(segs) do
		local j = JOINTS[seg]
		segCF[seg] = if j then j * rot * j:Inverse() else rot
	end

	local parts, cfs = {}, {}
	for _, entry in ipairs(visit.Rig) do
		local base = if entry.Seg == "Pet" then root else body
		table.insert(parts, entry.Part)
		table.insert(cfs, base * (segCF[entry.Seg] or CFrame.identity) * entry.Base)
	end
	if visit.Model:IsDescendantOf(workspace) then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	else
		for i, p in ipairs(parts) do
			p.CFrame = cfs[i]
		end
	end
end

local function updateLife(visit, dt)
	local pose = visit.Pose
	local t = pose.Time

	if pose.Moving then
		local before = math.sin(pose.Phase)
		pose.Phase = pose.Phase + dt * STEP_CADENCE
		local after = math.sin(pose.Phase)
		if (before < 0) ~= (after < 0) then
			Sounds.Play("Footstep", visit.Model.PrimaryPart, {Volume = 0.25})
		end
		pose.HeadYaw = pose.HeadYaw * 0.8
		pose.HeadTilt = pose.HeadTilt * 0.8
		pose.HeadPitch = pose.HeadPitch * 0.8
		return
	end

	if not pose.AtWindow then
		return
	end

	if visit.IsCopycat then
		-- Se queda mirando al jugador mas cercano, inclina la cabeza despacio y nunca parpadea
		local target = nearestPlayerPos(visit.Root.Position)
		local wantYaw = 0
		if target then
			local rel = visit.Root:PointToObjectSpace(target)
			wantYaw = math.clamp(math.atan2(-rel.X, -rel.Z), -0.8, 0.8)
		end
		if t > pose.NextGlance then
			-- De vez en cuando revisa el interior de la tienda, como buscando algo
			pose.GlanceYaw = (math.random() * 2 - 1) * 0.7
			pose.GlanceUntil = t + 1.5 + math.random() * 1.5
			pose.NextGlance = t + 6 + math.random() * 5
		end
		if t < pose.GlanceUntil then
			wantYaw = pose.GlanceYaw
		end
		pose.HeadYaw = pose.HeadYaw + (wantYaw - pose.HeadYaw) * math.min(1, dt * 1.2)
		pose.HeadTilt = pose.HeadTilt + (pose.MaxTilt - pose.HeadTilt) * math.min(1, dt * 0.15)
		pose.HeadPitch = pose.HeadPitch * 0.9
	else
		-- Parpadea y se mueve un poco: mira a los lados o hacia abajo
		if t > pose.NextBlink then
			setLids(visit, true)
			pose.BlinkUntil = t + 0.12
			pose.NextBlink = t + 2 + math.random() * 3
		elseif pose.BlinkUntil > 0 and t > pose.BlinkUntil then
			setLids(visit, false)
			pose.BlinkUntil = 0
		end
		if t > pose.NextFidget then
			pose.FidgetYaw = (math.random() * 2 - 1) * 0.35
			pose.FidgetPitch = if math.random() < 0.3 then 0.25 else 0
			pose.NextFidget = t + 2.5 + math.random() * 3
		end
		pose.HeadYaw = pose.HeadYaw + (pose.FidgetYaw - pose.HeadYaw) * math.min(1, dt * 3)
		pose.HeadPitch = pose.HeadPitch + (pose.FidgetPitch - pose.HeadPitch) * math.min(1, dt * 3)
		pose.HeadTilt = pose.HeadTilt * 0.9
	end
end

local function setupRig(visit)
	local model = visit.Model
	local origin = model.PrimaryPart.CFrame
	local rig, lids = {}, {}
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			table.insert(rig, {Part = p, Seg = p:GetAttribute("Seg") or "Torso", Base = origin:ToObjectSpace(p.CFrame)})
			if p.Name == "LidL" or p.Name == "LidR" then
				table.insert(lids, p)
			end
		end
	end
	visit.Rig = rig
	visit.Lids = lids
	visit.Root = origin
	visit.Pose = {
		Time = 0, Phase = 0, Moving = false, AtWindow = false,
		HeadYaw = 0, HeadTilt = 0, HeadPitch = 0,
		MaxTilt = (if math.random() < 0.5 then -1 else 1) * (0.25 + math.random() * 0.15),
		NextGlance = 4 + math.random() * 4, GlanceUntil = 0, GlanceYaw = 0,
		NextBlink = 1 + math.random() * 2, BlinkUntil = 0,
		NextFidget = 2, FidgetYaw = 0, FidgetPitch = 0,
	}

	local acc = 0
	visit.Conn = RunService.Heartbeat:Connect(function(dt)
		if not model.Parent then
			return
		end
		visit.Pose.Time = visit.Pose.Time + dt
		updateLife(visit, dt)
		acc = acc + dt
		if acc >= UPDATE_RATE then
			acc = 0
			applyPose(visit)
		end
	end)
end

local function stopRig(visit)
	if visit.Conn then
		visit.Conn:Disconnect()
		visit.Conn = nil
	end
end

local function moveTo(visit, targetCFrame, seconds, walking)
	local value = Instance.new("CFrameValue")
	value.Value = visit.Root
	local conn = value.Changed:Connect(function(cf)
		visit.Root = cf
	end)
	visit.Pose.Moving = walking == true
	local tween = TweenService:Create(value, TweenInfo.new(seconds, Enum.EasingStyle.Linear), {Value = targetCFrame})
	tween:Play()
	tween.Completed:Wait()
	conn:Disconnect()
	value:Destroy()
	visit.Root = targetCFrame
	visit.Pose.Moving = false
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

local function newVisitRecord(neighbor, look, isCopycat, model, head)
	local visit = {
		Neighbor = neighbor,
		Look = look,
		IsCopycat = isCopycat,
		Model = model,
		Speech = buildSpeech(head),
		Decided = false,
	}
	setupRig(visit)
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

	local orderName
	if look.FakeOrderName then
		orderName = look.FakeOrderName
	else
		local product = Config.GetProduct(look.Order)
		orderName = product and product.Name or "something"
	end

	local model, head = CharacterBuilder.Build(look, isCopycat)
	local visit = newVisitRecord(neighbor, look, isCopycat, model, head)
	visit.Changes = changes
	visit.OrderId = if look.FakeOrderName then nil else look.Order
	visit.OrderName = orderName
	visit.Line = orderLine(neighbor.Name, orderName, look.Owes)
	return visit
end

-- La visita final de la noche 5: Mr. Bag disfrazado de Ms. Alice
function CustomerService.NewLichaVisit()
	local look = Config.Licha
	local model, head = CharacterBuilder.Build(look, true)
	local visit = newVisitRecord(look, look, true, model, head)
	visit.IsLicha = true
	visit.OrderId = nil
	visit.OrderName = ""
	visit.Line = look.Line
	visit.SellText = "Open the gate"
	return visit
end

-- La mascota va sentada en la repisa de la ventanilla: mientras su dueno camina por la banqueta no se muestra
local function setPetVisible(visit, visible)
	for _, p in ipairs(visit.Model:GetDescendants()) do
		if p:IsA("BasePart") and p:GetAttribute("Seg") == "Pet" then
			if p:GetAttribute("BaseTransparency") == nil then
				p:SetAttribute("BaseTransparency", p.Transparency)
			end
			p.Transparency = if visible then p:GetAttribute("BaseTransparency") else 1
		end
	end
end

function CustomerService.WalkIn(visit)
	local spawnPos = markers.CustomerSpawn.Position
	local spotPos = markers.CustomerSpot.Position
	visit.Root = standCFrame(spawnPos, spotPos)
	applyPose(visit)
	setPetVisible(visit, false)
	visit.Model.Parent = workspace
	moveTo(visit, standCFrame(spotPos, spotPos + (spotPos - spawnPos)), Config.WalkTime, true)
	moveTo(visit, standCFrame(spotPos, spotPos + Vector3.new(0, 0, 5)), 0.3, false)
	setPetVisible(visit, true)
	visit.Pose.AtWindow = true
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
		stopRig(visit)
		return
	end
	local spotPos = markers.CustomerSpot.Position
	local exitPos = markers.CustomerExit.Position
	task.wait(1.2)
	CustomerService.Say(visit, "")
	visit.Pose.AtWindow = false
	setLids(visit, false)
	setPetVisible(visit, false)
	moveTo(visit, standCFrame(spotPos, exitPos), 0.3, false)
	moveTo(visit, standCFrame(exitPos, exitPos + (exitPos - spotPos)), Config.WalkTime, true)
	stopRig(visit)
	visit.Model:Destroy()
end

function CustomerService.Remove(visit)
	if visit then
		stopRig(visit)
		if visit.Model then
			visit.Model:Destroy()
		end
	end
end

return CustomerService
