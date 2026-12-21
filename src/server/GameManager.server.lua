-- GameManager (Script)
-- Lugar en Studio: ServerScriptService > GameManager
-- Controla la partida: sala de espera con modos de 1 a 4 jugadores, lectura de las reglas, las 5 noches,
-- clientes, anomalias, The Hollow Man, monedas y descubrimientos.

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
local MonsterDirector = require(Modules:WaitForChild("MonsterDirector"))
local MonetizationService = require(Modules:WaitForChild("MonetizationService"))
local LobbyService = require(Modules:WaitForChild("LobbyService"))
local GameRandom = require(Modules:WaitForChild("GameRandom"))
local RunPlan = require(Modules:WaitForChild("RunPlan"))
local FirstScare = require(Modules:WaitForChild("FirstScare"))
-- Todo el azar de la partida (clientes, anomalias, sustos, finales) sale de GameRandom: semilla nueva en cada partida
local math = GameRandom.Math
local R = GameRandom

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateEvent = Remotes:WaitForChild("State")
local DecisionEvent = Remotes:WaitForChild("Decision")
local ReportEvent = Remotes:WaitForChild("ReportAnomaly")
local NotifyEvent = Remotes:WaitForChild("Notify")
local ScareEvent = Remotes:WaitForChild("Scare")
local FlashlightEvent = Remotes:WaitForChild("Flashlight")
local BookEvent = Remotes:WaitForChild("Book")
local NoteEvent = Remotes:WaitForChild("Note")
local ReadyEvent = Remotes:WaitForChild("Ready")

local NIGHT_INTROS = {
	"Don't trust the neighbors.",
	"The dog outside seems nervous tonight.",
	"The store feels different tonight.",
	"Ms. Alice left in a hurry.",
	"Last night. Remember her note.",
}

local state = {
	Phase = "Lobby",   -- Lobby, Briefing, Night, Intermission, Won, Lost
	Mode = 1,          -- 1 a 4 jugadores (elegido en la sala)
	Night = 0,
	BriefingLeft = 0,
	Ready = {},        -- [userId] = true durante la lectura de reglas
	TotalNights = Config.TotalNights,
	Clock = "",
	Coins = 0,
	Customer = nil,    -- {Name, Line, SellText}
	Message = "",
	Held = {},         -- [userId] = nombres de lo que lleva ("Milk, Tomato Soup"); nil si no lleva nada
	HeldItems = {},    -- [userId] = {ids de producto} (hasta Config.MaxHeld)
	Order = nil,       -- pedido del cliente: {Items, Names, Delivered, Locations, Double, Fake, Time} (ver CustomerService.OrderPayload)
	Chase = false,
	Weather = nil,     -- "Drizzle" | "Heavy" | "Fog" (clima de la noche; el cliente lo usa para la lluvia y la niebla)
	GuidePath = false, -- true en las noches de aprendizaje: GuideController dibuja el camino en el piso hasta el producto y la ventanilla
}

-- Aviso de clima al empezar la noche
local WEATHER_TEXT = {
	Drizzle = "A light drizzle tonight.",
	Heavy = "The rain is coming down hard.",
	Fog = "Thick fog is rolling in.",
}

local nightRunning = false
local nightId = 0
local nightStart = 0
local currentMode = 1
local params = Config.Difficulty(1, 1)
local nightLength = Config.NightLength -- segundos de la noche en curso (Config.Nights[n].Length)
local currentVisit = nil
local recentAnomalies = {} -- ultimas anomalias (para no repetir ni amontonarlas en el mismo lugar)
local lastReport = {}      -- [player] = os.clock()
local chaseActive = false
local barked = false
local lichaDone = false
local debugStartNight = nil
local debugForceLicha = false
local debugMode = nil
local debugSeed = nil
local matchPlan = nil           -- el plan de la partida en curso (ver RunPlan)
local usedThisNight = {}        -- anomalias que ya salieron esta noche
local usedLastNight = {}        -- y las de la noche anterior (no se repiten seguidas)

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
	state.Discovered = PlayerService.DiscoveredState()
	-- Que monstruo hay adentro ("MrBag" | "Smiler" | nil) y que hacer contra el (la interfaz lo muestra)
	state.Monster, state.MonsterHint = MonsterDirector.Current()
	StateEvent:FireAllClients(state)
end

local function setMessage(text)
	state.Message = text
	broadcast()
end

local function notify(player, text)
	NotifyEvent:FireClient(player, text)
end

-- Aviso corto a todos los que juegan la partida
local function notifyAll(text)
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		NotifyEvent:FireClient(player, text)
	end
end

local function addCoins(amount)
	state.Coins = math.max(0, state.Coins + amount)
end

-- Copia lo que lleva un jugador al estado que ve la interfaz
local function syncHeld(player)
	local key = tostring(player.UserId)
	local list = StoreService.GetHeldList(player)
	if #list == 0 then
		state.Held[key] = nil
		state.HeldItems[key] = nil
		return
	end
	local names = {}
	for _, id in ipairs(list) do
		local product = Config.GetProduct(id)
		table.insert(names, product and product.Name or id)
	end
	state.Held[key] = table.concat(names, ", ")
	state.HeldItems[key] = list
end

-- Vuelve a armar el pedido del cliente actual (lo que falta entregar y donde buscarlo)
local function refreshOrder()
	local visit, customer = currentVisit, state.Customer
	if not visit or not customer then
		state.Order = nil
		return
	end
	state.Order = CustomerService.OrderPayload(visit)
	if not visit.IsLicha then
		customer.Location = CustomerService.MissingPlaces(visit)
	end
end

-- Todos los que juegan la partida ven lo mismo
local function discoverForMatch(kind, id)
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		PlayerService.Discover(player, kind, id)
	end
end

local function formatClock(elapsed)
	local hoursPassed = (elapsed / nightLength) * Config.NightHours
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
-- The Hollow Man
---------------------------------------------------------------------
local function monsterName(kind)
	return if kind == "Smiler" then "The Smiler" else "The Hollow Man"
end

local function monsterCatch(kind)
	return function(player)
		-- false = ya estaba atrapado o acaba de revivir (unos segundos de proteccion)
		if PlayerService.Catch(player) == false then
			return
		end
		-- Un espectador no se queda con productos en la mano
		StoreService.ClearHeld(player)
		syncHeld(player)
		-- El segundo dato dice quien lo atrapo (la interfaz puede usarlo para el susto)
		ScareEvent:FireClient(player, "caught", kind)
		setMessage(player.DisplayName .. " was taken by " .. monsterName(kind) .. "!")
	end
end

-- Trae a un monstruo. MonsterDirector decide cual segun la noche (forced = "MrBag" | "Smiler" para el final y las pruebas).
-- Devuelve true si llego alguno.
local function startChase(reason, duration, speed, forced)
	if not nightRunning then
		return false
	end
	local players = #PlayerService.MatchPlayers()
	local kind = MonsterDirector.Pick(state.Night, players, forced)
	if not kind then
		return false
	end
	-- Con un solo jugador nunca estan los dos a la vez: si se pidio uno a la fuerza, el otro se va
	if players <= 1 then
		MonsterDirector.Dismiss(if kind == "Smiler" then "MrBag" else "Smiler")
	end
	local myId = nightId
	local started = MonsterDirector.Start(kind, {
		Night = state.Night,
		Mode = currentMode,
		Duration = duration or params.ChaseTime,
		Speed = speed or params.BagSpeed,
		OnCatch = monsterCatch(kind),
		ShouldStop = function()
			return not stillRunning(myId)
		end,
	}, function(doneKind, _, result)
		chaseActive = MonsterDirector.Any()
		state.Chase = chaseActive
		if not chaseActive then
			StoreService.SetDim(false)
		end
		if stillRunning(myId) then
			if doneKind == "Smiler" then
				setMessage(if result == "restored" then "The power is back. The Smiler is gone." else "The Smiler left... for now.")
			else
				setMessage("The Hollow Man left... for now.")
			end
		end
	end)
	if not started then
		return false
	end
	chaseActive = true
	state.Chase = true
	if kind == "Smiler" then
		setMessage("The lights are dying... The Smiler is in the store!")
	else
		setMessage(reason)
		ScareEvent:FireAllClients("enter")
	end
	StoreService.SetDim(true)
	return true
end

---------------------------------------------------------------------
-- Remotes
---------------------------------------------------------------------
StoreService.SetupProducts(function(player, product, dropped)
	syncHeld(player)
	if dropped then
		notify(player, "Your hands are full. You put back " .. dropped.Name .. ".")
	end
	broadcast()
end, function(player)
	-- Solo agarra quien juega la partida y no es espectador
	return (state.Phase == "Night" or state.Phase == "Briefing") and PlayerService.InMatch(player) and not PlayerService.IsCaught(player)
end)
StoreService.SetupDoors()
StoreService.SetupNote(function(player, index)
	local note = Config.Notes[index]
	if note then
		NoteEvent:FireClient(player, note.Title, note.Text)
	end
end)

-- Si alguien se desconecta suelta lo que llevaba; el cuaderno lo libera PlayerService
Players.PlayerRemoving:Connect(function(player)
	StoreService.ClearHeld(player)
	state.Held[tostring(player.UserId)] = nil
	state.HeldItems[tostring(player.UserId)] = nil
	state.Ready[tostring(player.UserId)] = nil
	task.defer(broadcast)
end)

DecisionEvent.OnServerEvent:Connect(function(player, action)
	if state.Phase ~= "Night" or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
		return
	end
	local visit = currentVisit
	if not visit or visit.Decided then
		notify(player, "There is no one at the window.")
		return
	end

	if visit.IsLicha then
		if action ~= "Sell" and action ~= "Shutter" then
			return
		end
		visit.Decided = true
		if action == "Sell" then
			CustomerService.Say(visit, "Thank you, sweetie...")
			startChase("That was NOT Ms. Alice!", Config.MrBag.FinaleChaseTime, Config.MrBag.FinaleSpeed, "MrBag")
		elseif action == "Shutter" then
			StoreService.ShutterDown()
			addCoins(Config.Rewards.LichaCaught)
			CustomerService.Say(visit, "...")
			setMessage("Ms. Alice never comes at night. Good call.")
		end
		return
	end

	if action == "Sell" then
		-- Con The Hollow Man adentro nadie atiende la ventanilla (si no, un Copycat saldria gratis)
		if chaseActive then
			notify(player, "Not now! " .. monsterName(state.Monster) .. " is inside the store.")
			return
		end
		if visit.HasFake then
			notify(player, "We don't sell " .. (visit.FakeName or visit.OrderName) .. "...")
			return
		end
		-- Entrega lo que lleva y sirve para el pedido; en un pedido doble otro jugador puede traer el otro producto
		local given = CustomerService.Deliver(visit, StoreService.GetHeldList(player))
		if #given == 0 then
			local missing = CustomerService.MissingNames(visit)
			if #missing > 1 then
				notify(player, "This order needs " .. table.concat(missing, " and ") .. ". Grab them first.")
			else
				notify(player, "Grab " .. (missing[1] or visit.OrderName) .. " from the shelf first.")
			end
			return
		end
		for _, id in ipairs(given) do
			StoreService.RemoveHeld(player, id)
		end
		syncHeld(player)
		if not CustomerService.IsComplete(visit) then
			local still = table.concat(CustomerService.MissingNames(visit), " and ")
			CustomerService.Say(visit, "Thanks! I still need " .. still .. ".")
			refreshOrder()
			setMessage(player.DisplayName .. " handed over part of the order. Still missing: " .. still .. ".")
			return
		end
		visit.Decided = true
		refreshOrder()
		if visit.IsCopycat then
			CustomerService.Say(visit, CustomerService.ThanksLine(visit))
			startChase("That was not " .. visit.Neighbor.Name .. "! Something got in...")
		else
			addCoins(Config.Rewards.GoodSale + (if #visit.Items > 1 then Config.Rewards.DoubleSaleBonus else 0))
			CustomerService.Say(visit, CustomerService.ThanksLine(visit))
			setMessage("Sold to " .. visit.Neighbor.Name .. ".")
		end
	elseif action == "Shutter" then
		visit.Decided = true
		StoreService.ShutterDown()
		if visit.IsCopycat then
			addCoins(Config.Rewards.CaughtCopycat)
			CustomerService.Say(visit, CustomerService.RefuseLine(visit))
			setMessage("Good call. That was a Copycat.")
		else
			addCoins(Config.Rewards.WrongShutter)
			CustomerService.Say(visit, CustomerService.RefuseLine(visit))
			setMessage("Oops. That was the real " .. visit.Neighbor.Name .. ".")
		end
	end
end)

-- Reporte: el cliente hace clic en algo de la tienda (instancia y/o punto) o, por compatibilidad, manda el id
ReportEvent.OnServerEvent:Connect(function(player, target, position)
	if state.Phase ~= "Night" or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
		return
	end
	local now = os.clock()
	if lastReport[player] and now - lastReport[player] < Config.ReportCooldown then
		return
	end
	lastReport[player] = now

	local reportedId = nil
	if type(target) == "string" then
		-- Reportar por id solo sirve para probar en Studio; en el juego real el cliente siempre manda el objeto
		reportedId = if RunService:IsStudio() and AnomalyService.Report(target) then target else nil
	else
		local hit = if typeof(target) == "Instance" and target:IsDescendantOf(workspace) then target else nil
		local pos = nil
		if typeof(position) == "Vector3" and position == position and position.Magnitude < 5000 then
			pos = position
		elseif hit and hit:IsA("BasePart") then
			pos = hit.Position
		end
		if not hit and not pos then
			return
		end
		if AnomalyService.ReportAt then
			reportedId = AnomalyService.ReportAt(hit, pos)
		end
	end

	if reportedId then
		addCoins(Config.Rewards.ReportOk)
		discoverForMatch("Anomalies", reportedId)
		local anomalyName = reportedId
		for _, a in ipairs(Config.Anomalies) do
			if a.Id == reportedId then
				anomalyName = a.Name
			end
		end
		setMessage(player.DisplayName .. " reported: " .. anomalyName .. ".")
	else
		addCoins(params.FalseReport or Config.Rewards.FalseReport)
		notify(player, "Nothing strange there. You lost a few coins.")
		broadcast()
	end
end)

ReadyEvent.OnServerEvent:Connect(function(player)
	if state.Phase == "Briefing" and PlayerService.InMatch(player) then
		state.Ready[tostring(player.UserId)] = true
		broadcast()
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastReport[player] = nil
end)

FlashlightEvent.OnServerEvent:Connect(function(player, action, value)
	if not PlayerService.InMatch(player) then
		return
	end
	if action == "toggle" and state.Phase == "Night" then
		PlayerService.ToggleFlashlight(player)
		broadcast()
	elseif action == "aim" then
		PlayerService.SetAim(player, value)
	end
end)

BookEvent.OnServerEvent:Connect(function(player, open)
	if open == true and not PlayerService.InMatch(player) then
		return
	end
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
	local firstVisit = true
	while stillRunning(id) do
		local gap = params.CustomerGap or {Config.GapMin, Config.GapMax}
		local pause = R.Number(gap[1], gap[2])
		-- Apertura tranquila: el primer cliente no llega hasta que pasa OpeningCalm (la noche 1 sirve para caminar y mirar)
		if firstVisit then
			pause = math.max(pause, params.OpeningCalm or 0)
			firstVisit = false
		end
		task.wait(pause)
		while chaseActive and stillRunning(id) do
			task.wait(0.5)
		end
		if not stillRunning(id) then
			break
		end

		local visit
		local progress = (os.clock() - nightStart) / nightLength
		local ending = matchPlan and matchPlan.Ending
		if debugForceLicha or (params.Licha and not lichaDone and progress >= (ending and ending.At or Config.LichaAt)) then
			lichaDone = true
			debugForceLicha = false
			visit = CustomerService.NewLichaVisit(ending)
		else
			visit = CustomerService.NewVisit(params)
			-- Paciencia segun la noche (el pedido doble conserva su tiempo extra)
			visit.DecisionTime = (params.Patience or Config.DecisionTime) + (if #visit.Items > 1 then Config.DoubleOrderExtraTime else 0)
		end

		if visit.IsCopycat and not visit.IsLicha and not barked and R.Chance(0.8) then
			barked = true
			task.delay(1, StoreService.CaneloBark)
		end

		MonetizationService.CustomerComing(visit.Neighbor.Name)
		CustomerService.WalkIn(visit)
		if not stillRunning(id) then
			CustomerService.Remove(visit)
			break
		end

		currentVisit = visit
		if not visit.IsLicha then
			discoverForMatch("Customers", visit.Neighbor.Id)
		end
		state.Customer = {
			Name = visit.Neighbor.Name,
			Line = visit.Line,
			SellText = visit.SellText,
			Location = nil,    -- refreshOrder lo llena (lugares que faltan)
			Patience = 1,
			Aside = nil,
		}
		refreshOrder()
		broadcast()

		-- La paciencia no corre mientras The Hollow Man esta adentro
		local totalTime = visit.DecisionTime or Config.DecisionTime
		local remaining = totalTime
		local complained = false
		local clued = false
		local arrivedAt = os.clock()
		local last = arrivedAt
		while stillRunning(id) and not visit.Decided and remaining > 0 do
			task.wait(0.2)
			local now = os.clock()
			if not chaseActive then
				remaining = remaining - (now - last)
			end
			last = now
			local customer = state.Customer
			-- La falsa Ms. Alice se delata unos segundos despues de llegar (la pista cambia segun el final)
			if customer and visit.IsLicha and visit.Clue and not clued and now - arrivedAt >= 9 and not complained then
				clued = true
				CustomerService.Say(visit, visit.Clue)
				customer.Aside = visit.Clue
				broadcast()
			end
			if customer then
				customer.Patience = math.clamp(remaining / totalTime, 0, 1)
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

		-- Solo se limpia si sigue siendo esta visita (otra noche pudo empezar)
		if currentVisit == visit then
			currentVisit = nil
			state.Customer = nil
			state.Order = nil
		end
		broadcast()

		if stillRunning(id) then
			CustomerService.WalkOut(visit)
		else
			CustomerService.Remove(visit)
		end
		StoreService.ShutterUp()
	end
end

-- Elige una anomalia al azar entre las mejores opciones. De mejor a peor:
--   1. que no haya salido esta noche ni la anterior y que sea de otra zona de la tienda que la ultima
--   2. igual, sin importar la zona
--   3. que no haya salido esta noche
--   4. cualquiera
-- Nunca elige una activa ni una de las dos ultimas.
local function chooseAnomaly()
	local lastArea = recentAnomalies[1] and Config.AnomalyAreas[recentAnomalies[1]]
	local tiers = {{}, {}, {}, {}}
	for _, a in ipairs(Config.Anomalies) do
		local id = a.Id
		-- En las noches de aprendizaje solo salen las anomalias mas evidentes
		local allowed = not params.EasyOnly or a.Easy == true
		if allowed and not AnomalyService.IsActive(id) and id ~= recentAnomalies[1] and id ~= recentAnomalies[2] then
			local newTonight = not usedThisNight[id]
			local notLastNight = not usedLastNight[id]
			local tier
			if newTonight and notLastNight and Config.AnomalyAreas[id] ~= lastArea then
				tier = 1
			elseif newTonight and notLastNight then
				tier = 2
			elseif newTonight then
				tier = 3
			else
				tier = 4
			end
			table.insert(tiers[tier], id)
		end
	end
	for _, list in ipairs(tiers) do
		if #list > 0 then
			return R.Pick(list)
		end
	end
	return nil
end

local function spawnAnomaly()
	local id = chooseAnomaly()
	local got = if id then AnomalyService.Trigger(id) else nil
	if not got then
		got = AnomalyService.TriggerRandom(params.EasyOnly)
	end
	if got then
		table.insert(recentAnomalies, 1, got)
		recentAnomalies[3] = nil
		usedThisNight[got] = true
		-- Aviso de donde cambio algo: la zona exacta en las noches de aprendizaje, algo vago despues
		local assist = params.Assist or {}
		if assist.Zone == "exact" then
			local text = Config.AreaHints[AnomalyService.AreaOf(got) or ""] or Config.VagueHint
			notifyAll(text)
			setMessage(text)
		elseif assist.Zone == "vague" then
			notifyAll(Config.VagueHint)
		end
	end
	return got
end

local function anomalyLoop(id)
	local first = true
	while stillRunning(id) do
		local range = if first then params.AnomalyStart or params.AnomalyGap else params.AnomalyGap
		first = false
		task.wait(R.Number(range[1], range[2]))
		while chaseActive and stillRunning(id) do
			task.wait(0.5)
		end
		-- Noches de aprendizaje: solo una anomalia sin reportar a la vez. Se espera a que la reporten
		-- (o a que acabe la noche) y se deja un respiro antes de la siguiente.
		if params.SingleAnomaly and AnomalyService.CountActive() > 0 then
			while stillRunning(id) and AnomalyService.CountActive() > 0 do
				task.wait(1)
			end
			if stillRunning(id) then
				task.wait(R.Number(6, 10))
			end
		end
		if not stillRunning(id) then
			break
		end
		spawnAnomaly()
		-- Con 3 o 4 jugadores a veces aparecen dos juntas
		if R.Chance(params.DoubleAnomalyChance or 0) then
			task.wait(R.Number(2, 5))
			if stillRunning(id) and not chaseActive then
				spawnAnomaly()
			end
		end
		if not params.SingleAnomaly and AnomalyService.CountActive() >= (params.MaxActiveAnomalies or Config.MaxActiveAnomalies) then
			AnomalyService.ClearAll()
			startChase("Too many strange things in the store. Something got in!")
		end
	end
end

-- El susto de arranque de la noche: la variante y el momento salen del plan de la partida (ver RunPlan y FirstScare)
local function firstScare(id, n)
	local plan = matchPlan and matchPlan.FirstScare[n]
	local kind = plan and plan.Kind or "Gate"
	task.wait(plan and plan.Delay or params.FirstScare)
	if not stillRunning(id) or chaseActive then
		return
	end
	setMessage(FirstScare.Message(kind))
	FirstScare.Run(kind, function()
		return stillRunning(id) and not chaseActive
	end)
end

local function runNight(n)
	params = Config.Difficulty(currentMode, n)
	nightLength = params.Length or Config.NightLength
	-- Ayudas para principiantes: el camino al producto (cliente) y el destello y brillo de las anomalias (servidor)
	local assist = params.Assist or {}
	state.GuidePath = assist.Path == true
	AnomalyService.Configure({Flash = assist.Zone == "exact", ShimmerAfter = assist.Shimmer, ReportSlack = if assist.Zone == "exact" then 3 else 0.8})
	-- Cada noche viene mas o menos cargada de Copycats segun el plan (en promedio queda igual)
	local plan = matchPlan
	if plan and plan.CopycatMult[n] then
		params.CopycatChance = math.min(0.62, params.CopycatChance * plan.CopycatMult[n])
	end
	usedLastNight, usedThisNight = usedThisNight, {}
	state.Weather = plan and plan.Weather[n] or nil
	state.Night = n
	state.Phase = "Night"
	state.Customer = nil
	state.Order = nil
	state.Held = {}
	state.HeldItems = {}
	StoreService.ClearAllHeld()
	AnomalyService.ClearAll()
	StoreService.ShutterUp()
	StoreService.OpenAllDoors()
	MonetizationService.OnNightStart(n)
	PlayerService.ResetFlashlights()
	PlayerService.ReleaseBook()
	barked = false
	lichaDone = false
	nightId = nightId + 1
	nightRunning = true
	local coinsAtStart = state.Coins
	setMessage("Night " .. n .. ". " .. (NIGHT_INTROS[n] or "") .. (if state.Weather and WEATHER_TEXT[state.Weather] then " " .. WEATHER_TEXT[state.Weather] else ""))

	nightStart = os.clock()
	local thisNight = nightId
	task.spawn(customerLoop, thisNight)
	task.spawn(anomalyLoop, thisNight)
	task.spawn(firstScare, thisNight, n)
	-- Apariciones de lejos: The Hollow Man todas las noches, The Smiler de la 3 a la 5
	MonsterDirector.Ambient(n, function()
		return stillRunning(thisNight)
	end, function()
		return chaseActive
	end, function()
		return currentVisit ~= nil and not currentVisit.Decided
	end)

	local result = nil
	local last = os.clock()
	while true do
		local now = os.clock()
		local elapsed = now - nightStart
		PlayerService.DrainFlashlights(now - last)
		last = now
		state.Clock = formatClock(math.min(elapsed, nightLength))
		if not workspace.Store.WallClock:GetAttribute("Frozen") then
			StoreService.SetWallClock((state.Clock:gsub(" [AP]M", "")))
		end
		if #PlayerService.MatchPlayers() == 0 then
			result = "Lost"
			break
		end
		-- Si todos cayeron, unos segundos para comprar una vida extra antes de perder la noche
		if next(PlayerService.CaughtState()) ~= nil and #PlayerService.Alive() == 0 and not MonetizationService.CanStillRevive() then
			result = "Lost"
			break
		end
		if elapsed >= nightLength then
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
	state.Order = nil
	state.Held = {}
	state.HeldItems = {}
	StoreService.ClearAllHeld()

	if result == "Won" then
		addCoins(Config.Rewards.NightSurvived)
	end
	local earned = state.Coins - coinsAtStart
	if earned > 0 then
		for _, player in ipairs(PlayerService.MatchPlayers()) do
			PlayerService.AddCoins(player, earned)
		end
	end
	MonetizationService.OnNightEnd()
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
			return if startChase("Debug: The Hollow Man", arg, nil, "MrBag") then "chase (The Hollow Man)" else "no night running or The Hollow Man already inside"
		elseif cmd == "smiler" then
			return if startChase("Debug: The Smiler", nil, nil, "Smiler") then "The Smiler is in (fuse box: Restore power)" else "no night running or The Smiler already inside"
		elseif cmd == "monster" then
			return MonsterDirector.Describe() .. string.format(" night=%d players=%d", state.Night, #PlayerService.MatchPlayers())
		elseif cmd == "anomaly" then
			return (if arg then AnomalyService.Trigger(arg) else AnomalyService.TriggerRandom()) or "none"
		elseif cmd == "skip" then
			nightStart = os.clock() - nightLength * (arg or 0.95)
			return "skip"
		elseif cmd == "night" then
			debugStartNight = arg
			return "next run starts at night " .. tostring(arg)
		elseif cmd == "mode" then
			debugMode = math.clamp(math.floor(tonumber(arg) or 1), 1, Config.MaxPlayers)
			return "next match: mode " .. debugMode .. " (skips the lobby)"
		elseif cmd == "ready" then
			for _, player in ipairs(PlayerService.MatchPlayers()) do
				state.Ready[tostring(player.UserId)] = true
			end
			return "everyone ready"
		elseif cmd == "licha" then
			debugForceLicha = true
			return "next visit is Licha"
		elseif cmd == "double" then
			CustomerService.ForceDouble = true
			return "next customer orders 2 products"
		elseif cmd == "customer" then
			if not currentVisit then
				return "none"
			end
			return currentVisit.Neighbor.Name .. " | " .. (if currentVisit.IsCopycat then "COPYCAT" else "real") .. " | order: " .. currentVisit.OrderName
		elseif cmd == "seed" then
			-- Con un numero: la proxima partida usa esa semilla (para repetir una). Sin argumento: plan de la partida actual.
			if tonumber(arg) then
				debugSeed = tonumber(arg)
				return "next match uses seed " .. debugSeed
			end
			return RunPlan.Describe(matchPlan, state.Night) .. string.format("\nneighbors left in the bag: %d, weather now: %s",
				CustomerService.BagLeft(), tostring(state.Weather))
		elseif cmd == "scare" then
			-- DebugGame:Invoke("scare", "Gate" | "Phone" | "Radio" | "Roof")
			local kind = if table.find(Config.FirstScareKinds, arg) then arg else R.Pick(Config.FirstScareKinds)
			task.spawn(function()
				setMessage(FirstScare.Message(kind))
				local id = nightId
				FirstScare.Run(kind, function()
					return stillRunning(id)
				end)
			end)
			return "scare: " .. kind
		elseif cmd == "state" then
			return string.format("phase=%s mode=%d night=%d clock=%s coins=%d chase=%s anomalies=%d alive=%d doubleChance=%.2f weather=%s",
				state.Phase, state.Mode, state.Night, state.Clock, state.Coins, tostring(state.Chase), AnomalyService.CountActive(), #PlayerService.Alive(), params.DoubleOrderChance or 0, tostring(state.Weather))
		end
		return "unknown"
	end
	debugFn.Parent = ServerScriptService
end

---------------------------------------------------------------------
-- Una partida: lectura de reglas y las 5 noches
---------------------------------------------------------------------
local function allReady()
	local players = PlayerService.MatchPlayers()
	if #players == 0 then
		return false
	end
	for _, player in ipairs(players) do
		if not state.Ready[tostring(player.UserId)] then
			return false
		end
	end
	return true
end

local function runMatch(mode)
	currentMode = mode
	state.Mode = mode
	state.Night = 0
	state.Clock = ""
	state.Coins = 0
	recentAnomalies = {}
	usedThisNight, usedLastNight = {}, {}
	-- Semilla nueva y plan nuevo: clima, sustos, finales y orden de todo cambian en cada partida
	matchPlan = RunPlan.New(mode, debugSeed)
	debugSeed = nil
	state.Weather = nil
	CustomerService.ResetRun()
	print("[GameManager] partida nueva, semilla " .. matchPlan.Seed .. ", final " .. (matchPlan.Ending and matchPlan.Ending.Id or "?"))

	-- Antes de la primera noche: tiempo para leer la carta y el cuaderno
	state.Phase = "Briefing"
	state.Ready = {}
	StoreService.ShowNote(1)
	local left = Config.BriefingTime
	while left > 0 and not allReady() do
		if #PlayerService.MatchPlayers() == 0 then
			return
		end
		state.BriefingLeft = math.ceil(left)
		state.Message = "Read the rules and the tab book. The shift starts when everyone is ready."
		broadcast()
		task.wait(0.5)
		left = left - 0.5
	end
	state.BriefingLeft = 0
	state.Ready = {}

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
	state.Weather = nil
	if finalResult == "Won" then
		setMessage("You made it through all 5 nights! Coins: " .. state.Coins)
		-- Ms. Alice deja una ultima nota en el mostrador; cual depende del final de esta partida
		local ending = matchPlan and matchPlan.Ending
		if ending and ending.EndNote then
			local index = Config.TotalNights + 1
			Config.Notes[index] = ending.EndNote
			StoreService.ShowNote(index)
			task.delay(3, function()
				if state.Phase ~= "Won" then
					return
				end
				for _, player in ipairs(PlayerService.MatchPlayers()) do
					NoteEvent:FireClient(player, ending.EndNote.Title, ending.EndNote.Text)
				end
			end)
		end
	else
		setMessage("The Hollow Man took over the store. Try again.")
	end
	task.wait(10)
end

---------------------------------------------------------------------
-- Bucle principal
---------------------------------------------------------------------
-- Los que juegan aparecen en la tienda; los demas, en la sala
PlayerService.SetSpawnResolver(function(player)
	if PlayerService.InMatch(player) then
		return nil
	end
	return LobbyService.SpawnCFrame()
end)

print("GameManager listo")

local role = LobbyService.GetRole()
if role == "Orphan" and LobbyService.RedirectOrphans() then
	-- Entraron directo al place de partida sin pasar por la sala: se mandan a la sala y aqui no se juega
	print("Place de partida sin TeleportData: mandando a los jugadores a la sala")
	-- Mientras viajan aparecen en la tienda (en este place no se construye la plaza)
	Players.PlayerAdded:Connect(function(player)
		PlayerService.SetInMatch(player, true)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		PlayerService.SetInMatch(player, true)
	end
elseif role ~= "Lobby" then
	-- Servidor reservado creado desde la sala: todos juegan, con el modo que eligieron
	-- (si entraron directo al place de partida y no hay sala, se juega en modo 1)
	Players.PlayerAdded:Connect(function(player)
		PlayerService.SetInMatch(player, true)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		PlayerService.SetInMatch(player, true)
	end
	local mode = LobbyService.IncomingMode(30, if role == "Orphan" then 1 else nil)
	while true do
		for _, player in ipairs(Players:GetPlayers()) do
			PlayerService.SetInMatch(player, true)
			PlayerService.Respawn(player)
		end
		runMatch(mode)
		if LobbyService.ReturnToLobby(Players:GetPlayers()) then
			break
		end
		task.wait(5)
	end
else
	LobbyService.Build()
	while true do
		state.Phase = "Lobby"
		state.Night = 0
		state.Clock = ""
		state.Coins = 0
		state.Message = "Pick a pad with your group to start the night shift."
		state.Weather = nil
		StoreService.ShowNote(nil)
		broadcast()
		-- Quien quedo en la tienda (por ejemplo, entro antes de que la sala existiera) pasa a la sala
		for _, player in ipairs(Players:GetPlayers()) do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not PlayerService.InMatch(player) and root and (root.Position - Config.Lobby.Origin).Magnitude > (Config.Lobby.Radius or 110) then
				player.Character:PivotTo(LobbyService.SpawnCFrame())
			end
		end

		local mode, group = LobbyService.WaitForMatch(function(player)
			return not PlayerService.InMatch(player)
		end, nil, function()
			return debugMode
		end)
		debugMode = nil

		if not LobbyService.TeleportToMatch(group, mode) then
			-- En Studio (o si fallo el viaje) la partida se juega en este servidor
			LobbyService.SetBusy(true)
			PlayerService.ClearMatch()
			for _, player in ipairs(group) do
				PlayerService.SetInMatch(player, true)
				task.spawn(PlayerService.Respawn, player)
			end
			task.wait(1)
			runMatch(mode)
			for _, player in ipairs(group) do
				PlayerService.SetInMatch(player, false)
				if player.Parent then
					task.spawn(PlayerService.Respawn, player)
				end
			end
			PlayerService.ClearMatch()
			PlayerService.ReleaseBook()
			LobbyService.SetBusy(false)
		end
	end
end
