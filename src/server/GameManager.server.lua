-- GameManager (Script)
-- Lugar en Studio: ServerScriptService > GameManager
-- Controla la partida: lobby, la noche, clientes, anomalias, errores y monedas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local CustomerService = require(Modules:WaitForChild("CustomerService"))
local AnomalyService = require(Modules:WaitForChild("AnomalyService"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateEvent = Remotes:WaitForChild("State")
local DecisionEvent = Remotes:WaitForChild("Decision")
local ReportEvent = Remotes:WaitForChild("ReportAnomaly")
local NotifyEvent = Remotes:WaitForChild("Notify")
local ScareEvent = Remotes:WaitForChild("Scare")

local state = {
	Phase = "Lobby",   -- Lobby, Night, Won, Lost
	Clock = "",
	Strikes = 0,
	MaxStrikes = Config.MaxStrikes,
	Coins = 0,
	Customer = nil,    -- {Line = "...", Name = "..."}
	Message = "",
	Held = {},         -- [userId] = nombre del producto
}

local nightRunning = false
local nightId = 0

local function stillRunning(id)
	return nightRunning and id == nightId
end
local currentVisit = nil

local function broadcast()
	StateEvent:FireAllClients(state)
end

local function setMessage(text)
	state.Message = text
	broadcast()
end

local function notify(player, text)
	NotifyEvent:FireClient(player, text)
end

local function addCoins(amount)
	state.Coins = math.max(0, state.Coins + amount)
end

local function formatClock(elapsed)
	local hoursPassed = (elapsed / Config.NightLength) * Config.NightHours
	local hour24 = (Config.StartHour + math.floor(hoursPassed)) % 24
	local minutes = math.floor(((hoursPassed % 1) * 60) / 10) * 10
	local suffix = hour24 >= 12 and "PM" or "AM"
	local hour12 = hour24 % 12
	if hour12 == 0 then
		hour12 = 12
	end
	return string.format("%d:%02d %s", hour12, minutes, suffix)
end

local function strike(reason)
	state.Strikes = state.Strikes + 1
	setMessage(reason)
	ScareEvent:FireAllClients()
	StoreService.ShowMrBag(2.5)
end

-- Productos: al agarrar uno, se guarda y se avisa
StoreService.SetupProducts(function(player, product)
	state.Held[tostring(player.UserId)] = product.Name
	broadcast()
end)

Players.PlayerRemoving:Connect(function(player)
	StoreService.ClearHeld(player)
	state.Held[tostring(player.UserId)] = nil
end)

-- Decision en la ventanilla: "Sell" o "Shutter"
DecisionEvent.OnServerEvent:Connect(function(player, action)
	if state.Phase ~= "Night" then
		return
	end
	local visit = currentVisit
	if not visit or visit.Decided then
		notify(player, "There is no one at the window.")
		return
	end

	if action == "Sell" then
		if not visit.OrderId then
			notify(player, "We don't sell " .. visit.OrderName .. "...")
			return
		end
		local heldId = StoreService.GetHeld(player)
		if heldId ~= visit.OrderId then
			notify(player, "Grab " .. visit.OrderName .. " from the shelf first.")
			return
		end
		visit.Decided = true
		StoreService.ClearHeld(player)
		state.Held[tostring(player.UserId)] = nil
		if visit.IsCopycat then
			CustomerService.Say(visit, "Thank youuuu...")
			strike("That was not " .. visit.Neighbor.Name .. "! Something got in...")
		else
			addCoins(Config.Rewards.GoodSale)
			CustomerService.Say(visit, "Thanks, see you tomorrow!")
			setMessage("Sold to " .. visit.Neighbor.Name .. ".")
		end
	elseif action == "Shutter" then
		visit.Decided = true
		StoreService.ShutterDown()
		if visit.IsCopycat then
			addCoins(Config.Rewards.CaughtCopycat)
			CustomerService.Say(visit, "...")
			setMessage("Good call. That was a Copycat.")
		else
			addCoins(Config.Rewards.WrongShutter)
			CustomerService.Say(visit, "Hey! It's really me...")
			setMessage("Oops. That was the real " .. visit.Neighbor.Name .. ".")
		end
	end
end)

-- Reporte de anomalia
ReportEvent.OnServerEvent:Connect(function(player, anomalyId)
	if state.Phase ~= "Night" or type(anomalyId) ~= "string" then
		return
	end
	if AnomalyService.Report(anomalyId) then
		addCoins(Config.Rewards.ReportOk)
		setMessage(player.DisplayName .. " fixed an anomaly.")
	else
		addCoins(Config.Rewards.FalseReport)
		notify(player, "Nothing strange there. You lost a few coins.")
		broadcast()
	end
end)

local function customerLoop(id)
	while stillRunning(id) do
		task.wait(math.random(Config.GapMin, Config.GapMax))
		if not stillRunning(id) then
			break
		end

		local visit = CustomerService.NewVisit()
		CustomerService.WalkIn(visit)
		if not stillRunning(id) then
			CustomerService.Remove(visit)
			break
		end

		currentVisit = visit
		state.Customer = {Name = visit.Neighbor.Name, Line = visit.Line}
		broadcast()

		local deadline = os.clock() + Config.DecisionTime
		while stillRunning(id) and not visit.Decided and os.clock() < deadline do
			task.wait(0.2)
		end

		if stillRunning(id) and not visit.Decided then
			visit.Decided = true
			if visit.IsCopycat then
				CustomerService.Say(visit, "...")
			else
				addCoins(Config.Rewards.IgnoredNeighbor)
				CustomerService.Say(visit, "Nobody is attending? I'll come back later.")
				setMessage(visit.Neighbor.Name .. " got tired of waiting.")
			end
		end

		currentVisit = nil
		state.Customer = nil
		broadcast()

		if stillRunning(id) then
			CustomerService.WalkOut(visit)
		else
			CustomerService.Remove(visit)
		end
		StoreService.ShutterUp()
	end
end

local function anomalyLoop(id)
	while stillRunning(id) do
		task.wait(math.random(Config.AnomalyGapMin, Config.AnomalyGapMax))
		if not stillRunning(id) then
			break
		end
		AnomalyService.TriggerRandom()
		if AnomalyService.CountActive() >= Config.MaxActiveAnomalies then
			AnomalyService.ClearAll()
			strike("Too many strange things in the store. Mr. Bag got in!")
		end
	end
end

local function runNight()
	state.Phase = "Night"
	state.Strikes = 0
	state.Customer = nil
	state.Held = {}
	StoreService.ClearAllHeld()
	AnomalyService.ClearAll()
	StoreService.ShutterUp()
	nightId = nightId + 1
	nightRunning = true
	setMessage("Night 1. Don't trust the neighbors.")

	task.spawn(customerLoop, nightId)
	task.spawn(anomalyLoop, nightId)

	local start = os.clock()
	local result = nil
	while true do
		local elapsed = os.clock() - start
		state.Clock = formatClock(math.min(elapsed, Config.NightLength))
		if state.Strikes >= Config.MaxStrikes then
			result = "Lost"
			break
		end
		if elapsed >= Config.NightLength then
			result = "Won"
			break
		end
		if #Players:GetPlayers() == 0 then
			result = "Lost"
			break
		end
		broadcast()
		task.wait(0.5)
	end

	nightRunning = false
	if currentVisit then
		CustomerService.Remove(currentVisit)
		currentVisit = nil
	end
	AnomalyService.ClearAll()
	StoreService.ShutterUp()
	state.Customer = nil
	state.Phase = result

	if result == "Won" then
		setMessage("5:00 AM. You survived the night! Coins: " .. state.Coins)
	else
		setMessage("Mr. Bag took over the store. Try again.")
	end
end

-- Bucle principal
print("GameManager listo")
while true do
	state.Phase = "Lobby"
	state.Clock = ""
	broadcast()
	while #Players:GetPlayers() == 0 do
		task.wait(1)
	end
	for i = Config.LobbyCountdown, 1, -1 do
		setMessage("Your shift starts in " .. i .. "...")
		task.wait(1)
	end
	runNight()
	task.wait(Config.TimeBetweenNights)
end
