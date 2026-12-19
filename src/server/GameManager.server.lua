-- GameManager (Script)
-- Lugar en Studio: ServerScriptService > GameManager
-- Controla la partida: lobby, las 5 noches, clientes, anomalias, Mr. Bag y monedas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local CustomerService = require(Modules:WaitForChild("CustomerService"))
local AnomalyService = require(Modules:WaitForChild("AnomalyService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local MrBagService = require(Modules:WaitForChild("MrBagService"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateEvent = Remotes:WaitForChild("State")
local DecisionEvent = Remotes:WaitForChild("Decision")
local ReportEvent = Remotes:WaitForChild("ReportAnomaly")
local NotifyEvent = Remotes:WaitForChild("Notify")
local ScareEvent = Remotes:WaitForChild("Scare")
local FlashlightEvent = Remotes:WaitForChild("Flashlight")
local BookEvent = Remotes:WaitForChild("Book")
local NoteEvent = Remotes:WaitForChild("Note")

local NIGHT_INTROS = {
	"Don't trust the neighbors.",
	"The dog outside seems nervous tonight.",
	"The store feels different tonight.",
	"Ms. Alice left in a hurry.",
	"Last night. Remember her note.",
}

local state = {
	Phase = "Lobby",   -- Lobby, Night, Intermission, Won, Lost
	Night = 0,
	TotalNights = Config.TotalNights,
	Clock = "",
	Coins = 0,
	Customer = nil,    -- {Name, Line, SellText}
	Message = "",
	Held = {},         -- [userId] = nombre del producto
	Chase = false,
}

local nightRunning = false
local nightId = 0
local nightStart = 0
local params = Config.GetNight(1)
local currentVisit = nil
local chaseActive = false
local barked = false
local lichaDone = false
local debugStartNight = nil
local debugForceLicha = false

local function stillRunning(id)
	return nightRunning and id == nightId
end

local function broadcast()
	state.Caught = PlayerService.CaughtState()
	state.Battery, state.Light = PlayerService.LightState()
	state.Bank = PlayerService.Bank()
	local holder = PlayerService.BookHolder()
	state.BookHolder = holder and tostring(holder.UserId) or nil
	state.BookHolderName = holder and holder.DisplayName or nil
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

---------------------------------------------------------------------
-- Mr. Bag
---------------------------------------------------------------------
local function startChase(reason, duration, speed)
	if chaseActive or not nightRunning then
		return
	end
	chaseActive = true
	state.Chase = true
	setMessage(reason)
	ScareEvent:FireAllClients("enter")
	StoreService.SetDim(true)
	local myId = nightId
	task.spawn(function()
		local ok, err = pcall(MrBagService.Run, {
			Duration = duration or params.ChaseTime,
			Speed = speed or params.BagSpeed,
			OnCatch = function(player)
				PlayerService.Catch(player)
				ScareEvent:FireClient(player, "caught")
				setMessage(player.DisplayName .. " was taken by Mr. Bag!")
			end,
			ShouldStop = function()
				return not stillRunning(myId)
			end,
		})
		if not ok then
			warn("Mr. Bag failed: " .. tostring(err))
		end
		chaseActive = false
		state.Chase = false
		StoreService.SetDim(false)
		if stillRunning(myId) then
			setMessage("Mr. Bag left... for now.")
		end
	end)
end

---------------------------------------------------------------------
-- Remotes
---------------------------------------------------------------------
StoreService.SetupProducts(function(player, product)
	state.Held[tostring(player.UserId)] = product.Name
	broadcast()
end)
StoreService.SetupDoors()
StoreService.SetupNote(function(player, index)
	local note = Config.Notes[index]
	if note then
		NoteEvent:FireClient(player, note.Title, note.Text)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	StoreService.ClearHeld(player)
	state.Held[tostring(player.UserId)] = nil
end)

DecisionEvent.OnServerEvent:Connect(function(player, action)
	if state.Phase ~= "Night" or PlayerService.IsCaught(player) then
		return
	end
	local visit = currentVisit
	if not visit or visit.Decided then
		notify(player, "There is no one at the window.")
		return
	end

	if visit.IsLicha then
		visit.Decided = true
		if action == "Sell" then
			CustomerService.Say(visit, "Thank you, sweetie...")
			startChase("That was NOT Ms. Alice!", Config.MrBag.FinaleChaseTime, Config.MrBag.FinaleSpeed)
		elseif action == "Shutter" then
			StoreService.ShutterDown()
			addCoins(Config.Rewards.LichaCaught)
			CustomerService.Say(visit, "...")
			setMessage("Ms. Alice never comes at night. Good call.")
		end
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
			startChase("That was not " .. visit.Neighbor.Name .. "! Something got in...")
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

ReportEvent.OnServerEvent:Connect(function(player, anomalyId)
	if state.Phase ~= "Night" or type(anomalyId) ~= "string" or PlayerService.IsCaught(player) then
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

FlashlightEvent.OnServerEvent:Connect(function(player, action, value)
	if action == "toggle" and state.Phase == "Night" then
		PlayerService.ToggleFlashlight(player)
		broadcast()
	elseif action == "aim" then
		PlayerService.SetAim(player, value)
	end
end)

BookEvent.OnServerEvent:Connect(function(player, open)
	local granted, holderName = PlayerService.RequestBook(player, open == true)
	if open == true and not granted and holderName then
		notify(player, holderName .. " has the tab book. Ask them to check it!")
	end
	broadcast()
end)

---------------------------------------------------------------------
-- La noche
---------------------------------------------------------------------
local function customerLoop(id)
	while stillRunning(id) do
		task.wait(math.random(Config.GapMin, Config.GapMax))
		while chaseActive and stillRunning(id) do
			task.wait(0.5)
		end
		if not stillRunning(id) then
			break
		end

		local visit
		local progress = (os.clock() - nightStart) / Config.NightLength
		if debugForceLicha or (params.Licha and not lichaDone and progress >= Config.LichaAt) then
			lichaDone = true
			debugForceLicha = false
			visit = CustomerService.NewLichaVisit()
		else
			visit = CustomerService.NewVisit(params)
		end

		if visit.IsCopycat and not visit.IsLicha and not barked and math.random() < 0.8 then
			barked = true
			task.delay(1, StoreService.CaneloBark)
		end

		CustomerService.WalkIn(visit)
		if not stillRunning(id) then
			CustomerService.Remove(visit)
			break
		end

		currentVisit = visit
		local product = visit.OrderId and Config.GetProduct(visit.OrderId)
		state.Customer = {
			Name = visit.Neighbor.Name,
			Line = visit.Line,
			SellText = visit.SellText,
			Location = if product and not visit.IsLicha then product.Location else nil,
			Patience = 1,
			Aside = nil,
		}
		broadcast()

		-- La paciencia no corre mientras Mr. Bag esta adentro
		local remaining = Config.DecisionTime
		local complained = false
		local last = os.clock()
		while stillRunning(id) and not visit.Decided and remaining > 0 do
			task.wait(0.2)
			local now = os.clock()
			if not chaseActive then
				remaining = remaining - (now - last)
			end
			last = now
			local customer = state.Customer
			if customer then
				customer.Patience = math.clamp(remaining / Config.DecisionTime, 0, 1)
				if not complained and customer.Patience <= Config.ImpatientAt then
					complained = true
					customer.Aside = CustomerService.Impatient(visit)
					broadcast()
				end
			end
		end

		if stillRunning(id) and not visit.Decided then
			visit.Decided = true
			if visit.IsLicha then
				CustomerService.Say(visit, "Sweetie? ...Fine. I'll wait.")
			elseif visit.IsCopycat then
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
		task.wait(math.random(params.AnomalyGap[1], params.AnomalyGap[2]))
		while chaseActive and stillRunning(id) do
			task.wait(0.5)
		end
		if not stillRunning(id) then
			break
		end
		AnomalyService.TriggerRandom()
		if AnomalyService.CountActive() >= Config.MaxActiveAnomalies then
			AnomalyService.ClearAll()
			startChase("Too many strange things in the store. Mr. Bag got in!")
		end
	end
end

local function firstScare(id)
	task.wait(params.FirstScare)
	if not stillRunning(id) or chaseActive then
		return
	end
	StoreService.LightsOut(4)
	StoreService.Knock(6)
	setMessage("The lights went out... someone is banging on the gate.")
end

local function runNight(n)
	params = Config.GetNight(n)
	state.Night = n
	state.Phase = "Night"
	state.Customer = nil
	state.Held = {}
	StoreService.ClearAllHeld()
	AnomalyService.ClearAll()
	StoreService.ShutterUp()
	StoreService.OpenAllDoors()
	PlayerService.ResetFlashlights()
	PlayerService.ReleaseBook()
	barked = false
	lichaDone = false
	nightId = nightId + 1
	nightRunning = true
	local coinsAtStart = state.Coins
	setMessage("Night " .. n .. ". " .. (NIGHT_INTROS[n] or ""))

	nightStart = os.clock()
	local thisNight = nightId
	task.spawn(customerLoop, thisNight)
	task.spawn(anomalyLoop, thisNight)
	task.spawn(firstScare, thisNight)
	if MrBagService.Ambient then
		task.spawn(MrBagService.Ambient, n, function()
			return stillRunning(thisNight)
		end, function()
			return chaseActive
		end)
	end

	local result = nil
	local last = os.clock()
	while true do
		local now = os.clock()
		local elapsed = now - nightStart
		PlayerService.DrainFlashlights(now - last)
		last = now
		state.Clock = formatClock(math.min(elapsed, Config.NightLength))
		if not workspace.Store.WallClock:GetAttribute("Frozen") then
			StoreService.SetWallClock((state.Clock:gsub(" [AP]M", "")))
		end
		if #Players:GetPlayers() == 0 then
			result = "Lost"
			break
		end
		if next(PlayerService.CaughtState()) ~= nil and #PlayerService.Alive() == 0 then
			result = "Lost"
			break
		end
		if elapsed >= Config.NightLength then
			result = "Won"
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

	if result == "Won" then
		addCoins(Config.Rewards.NightSurvived)
	end
	local earned = state.Coins - coinsAtStart
	if earned > 0 then
		for _, player in ipairs(Players:GetPlayers()) do
			PlayerService.AddCoins(player, earned)
		end
	end
	PlayerService.SaveAll()
	PlayerService.ReviveAll()
	PlayerService.ReleaseBook()
	return result
end

---------------------------------------------------------------------
-- Comandos de prueba (solo en Studio)
---------------------------------------------------------------------
if RunService:IsStudio() then
	local debugFn = Instance.new("BindableFunction")
	debugFn.Name = "DebugGame"
	debugFn.OnInvoke = function(cmd, arg)
		if cmd == "chase" then
			startChase("Debug: Mr. Bag", arg, nil)
			return "chase"
		elseif cmd == "anomaly" then
			return (if arg then AnomalyService.Trigger(arg) else AnomalyService.TriggerRandom()) or "none"
		elseif cmd == "skip" then
			nightStart = os.clock() - Config.NightLength * (arg or 0.95)
			return "skip"
		elseif cmd == "night" then
			debugStartNight = arg
			return "next run starts at night " .. tostring(arg)
		elseif cmd == "licha" then
			debugForceLicha = true
			return "next visit is Licha"
		elseif cmd == "customer" then
			return if currentVisit then currentVisit.Neighbor.Name else "none"
		elseif cmd == "state" then
			return string.format("phase=%s night=%d clock=%s coins=%d chase=%s anomalies=%d alive=%d",
				state.Phase, state.Night, state.Clock, state.Coins, tostring(state.Chase), AnomalyService.CountActive(), #PlayerService.Alive())
		end
		return "unknown"
	end
	debugFn.Parent = ServerScriptService
end

---------------------------------------------------------------------
-- Bucle principal
---------------------------------------------------------------------
print("GameManager listo")
while true do
	state.Phase = "Lobby"
	state.Night = 0
	state.Clock = ""
	state.Coins = 0
	StoreService.ShowNote(1)
	broadcast()
	while #Players:GetPlayers() == 0 do
		task.wait(1)
	end
	for i = Config.LobbyCountdown, 1, -1 do
		setMessage("Your shift starts in " .. i .. "... Read Ms. Alice's note on the counter.")
		task.wait(1)
	end

	local n = debugStartNight or 1
	debugStartNight = nil
	local finalResult = "Lost"
	while n <= Config.TotalNights do
		StoreService.ShowNote(n)
		local result = runNight(n)
		if result ~= "Won" then
			break
		end
		if n == Config.TotalNights then
			finalResult = "Won"
			break
		end
		state.Phase = "Intermission"
		StoreService.ShowNote(n + 1)
		for i = Config.TimeBetweenNights, 1, -1 do
			setMessage("5:00 AM. Night " .. n .. " done! Night " .. (n + 1) .. " starts in " .. i .. ". There's a new note on the counter.")
			task.wait(1)
		end
		n = n + 1
	end

	state.Phase = finalResult
	if finalResult == "Won" then
		setMessage("You made it through all 5 nights! Coins: " .. state.Coins)
	else
		setMessage("Mr. Bag took over the store. Try again.")
	end
	task.wait(10)
end
