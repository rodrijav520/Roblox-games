-- GameManager (Script)
-- Lugar en Studio: ServerScriptService > GameManager
-- Controla la partida: sala, espera del grupo, lectura de las reglas, las noches (rapido: 5 con final; infinito: sin tope),
-- el ritmo (clientes, anomalias, tareas, monstruos, rayos), los reportes, las monedas y el resumen de cada noche.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")
local AnalyticsService = game:GetService("AnalyticsService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local CustomerService = require(Modules:WaitForChild("CustomerService"))
local AnomalyService = require(Modules:WaitForChild("AnomalyService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local Metrics = require(Modules:WaitForChild("Metrics"))
local Badges = require(Modules:WaitForChild("Badges"))
local MonsterDirector = require(Modules:WaitForChild("MonsterDirector"))
local MonetizationService = require(Modules:WaitForChild("MonetizationService"))
local LobbyService = require(Modules:WaitForChild("LobbyService"))
local GameRandom = require(Modules:WaitForChild("GameRandom"))
local RunPlan = require(Modules:WaitForChild("RunPlan"))
local FirstScare = require(Modules:WaitForChild("FirstScare"))
local ChoreService = require(Modules:WaitForChild("ChoreService"))
local Dread = require(Modules:WaitForChild("Dread"))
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

local REPORT_RANGE = 22 -- studs: mas lejos que esto no se puede reportar
local RECAP_MAX = 3     -- fallos que muestra el resumen de cada lista

local NIGHT_INTROS = {
	"Don't trust the neighbors.",
	"The dog outside seems nervous tonight.",
	"The store feels different tonight.",
	"Ms. Alice left in a hurry.",
	"Last night. Remember her note.",
}

local ENDING_TITLES = {Keys = "The Real Keys", Lost = "Her Voice", Count = "The Last Count"}

-- Que detalle del Copycat estaba mal (para el resumen)
local WHY = {
	Shirt = "the shirt", Pants = "the pants", Glasses = "the glasses", Hat = "the hat", Pet = "the pet",
	Order = "the order", FakeOrder = "the order", Request = "the favor they asked for", Owes = "the debt",
}

local state = {
	Phase = "Lobby",   -- Lobby, Arriving, Briefing, Night, Intermission, Won, Lost
	Mode = 1,          -- 1 a 4 jugadores (elegido en la sala)
	GameMode = Config.DefaultGameMode, -- "Quick" | "Endless"
	Night = 0,
	BriefingLeft = 0,
	Ready = {},        -- [userId] = true durante la lectura de reglas
	TotalNights = Config.GameModes.Quick.Nights, -- 0 en infinito
	NightsDone = 0,    -- noches superadas en esta partida
	Rules = {},        -- reglas de la noche (infinito): {Id, Name, Desc}
	Clock = "",
	Coins = 0,         -- monedas del equipo
	CoinsBy = {},      -- [userId] = lo que le toca a cada quien (las del equipo menos sus multas)
	Customer = nil,    -- {Name, Line, SellText}
	Message = "",
	Held = {},         -- [userId] = nombres de lo que lleva ("Milk, Tomato Soup"); nil si no lleva nada
	HeldItems = {},    -- [userId] = {ids de producto} (hasta Config.MaxHeld)
	Order = nil,       -- pedido del cliente: {Items, Names, Delivered, Locations, Double, Fake, Time} (ver CustomerService.OrderPayload)
	Chores = {},       -- tareas de la noche: {Id, Name, Done}
	Chase = false,
	Paused = false,    -- con un monstruo adentro (y unos segundos despues) el turno se detiene: reloj, clientes, tareas y reportes
	Weather = nil,     -- "Drizzle" | "Heavy" | "Fog" (clima de la noche; el cliente lo usa para la lluvia y la niebla)
	GuidePath = false, -- GuideController dibuja el camino en el piso hasta el producto y la ventanilla
	Recap = nil,       -- resumen de la noche (entre noches y al terminar)
	Ending = nil,      -- {Id, Title, Won} cuando Phase == "Won"
	Arriving = nil,    -- {Here, Expected} mientras se espera al grupo
	Best = {},         -- [userId] = record de noches del modo infinito
	NewRecord = nil,   -- al perder en infinito: si alguien supero su record
}

local nightRunning = false
local nightId = 0
local nightStart = 0
local currentMode = 1
local params = Config.Difficulty(1, 1)
local nightLength = Config.NightLength -- segundos de la noche en curso
local matchPlan = nil           -- el plan de la partida en curso (ver RunPlan)
local currentVisit = nil
local recentAnomalies = {}      -- ultimas anomalias (para no repetir ni amontonarlas en el mismo lugar)
local usedThisNight = {}        -- anomalias que ya salieron esta noche
local usedLastNight = {}        -- y las de la noche anterior (no se repiten seguidas)
local chaseActive = false
local chaseEndedAt = 0
local lastEvent = 0             -- os.clock() de lo ultimo que paso (el director mira cuanto lleva todo quieto)
local lastCatcher = nil         -- el ultimo monstruo que atrapo a alguien
local barked = false
local lichaDone = false
local blackoutExplained = false
-- Monedas: state.Coins es el total del equipo; las multas son de quien se equivoco
local coinsAtStart = 0
local fines = {}                -- [userId] = multas de la noche
local excused = {}              -- [userId] = true si ya uso su error gratis de esta noche
local coinCarry = 0             -- fraccion de moneda pendiente (ver addCoins)
local paid = {}                 -- [userId] = lo ya repartido en noches anteriores
local nightStats = nil          -- conteos para el resumen
local function workedTonight()
	return nightStats ~= nil and nightStats.Sold + nightStats.CopycatsCaught + nightStats.AnomaliesFound > 0
end
-- Pruebas en Studio
local debugStartNight = nil
local debugForceLicha = false
local debugMode = nil
local debugGameMode = nil
local debugSeed = nil

local resumeAt = 0              -- cuando sigue el turno despues de una persecucion

-- El turno esta en pausa mientras hay un monstruo adentro y un respiro despues
local function shiftPaused()
	return chaseActive or os.clock() < resumeAt
end

local function stillRunning(id)
	return nightRunning and id == nightId
end

---------------------------------------------------------------------
-- Estado hacia los clientes
---------------------------------------------------------------------
local function broadcast()
	state.Caught = PlayerService.CaughtState()
	state.Battery, state.Light = PlayerService.LightState()
	state.Bank = PlayerService.Bank()
	state.BookOpen = PlayerService.BookState()
	state.Best = PlayerService.BestNights()
	state.Discovered = PlayerService.DiscoveredState()
	state.Chores = ChoreService.List()
	state.Paused = nightRunning and shiftPaused()
	-- Que monstruo hay adentro (o nil) y que hacer contra el
	local monster = MonsterDirector.Current()
	state.Monster = monster
	state.MonsterHint = monster and Config.Monsters[monster] and Config.Monsters[monster].Hint or nil
	local coinsBy = {}
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		local key = tostring(player.UserId)
		coinsBy[key] = (paid[key] or 0) + math.max(0, state.Coins - coinsAtStart - (fines[key] or 0))
	end
	state.CoinsBy = coinsBy
	StateEvent:FireAllClients(state)
end

-- Junta en un solo envio lo que provocan los mensajes de los clientes
local broadcastPending = false
local function requestBroadcast()
	if broadcastPending then
		return
	end
	broadcastPending = true
	task.delay(0.1, function()
		broadcastPending = false
		broadcast()
	end)
end

ChoreService.OnChanged(requestBroadcast)

local function setMessage(text)
	state.Message = text
	broadcast()
end

local function notify(player, text)
	NotifyEvent:FireClient(player, text)
end

local function markEvent()
	lastEvent = os.clock()
end

-- Ganancias del equipo. Entre mas jugadores, un poco menos por cosa (Rewards.TeamScale): lo que sobra de redondear
-- se guarda para la siguiente, asi las monedas en pantalla siempre son las que se cobran.
-- kind = renglon del resumen ("Sales", "Copycats", "Reports", "Tasks", "Night"). Devuelve lo que cambio de verdad.
local function addCoins(amount, kind)
	if amount > 0 then
		coinCarry += amount * (Config.Rewards.TeamScale[currentMode] or 1)
		amount = math.floor(coinCarry + 0.001)
		coinCarry -= amount
	end
	local before = state.Coins
	state.Coins = math.max(0, state.Coins + amount)
	local delta = state.Coins - before
	if delta > 0 and kind then
		nightStats.Coins[kind] += delta
	elseif delta < 0 then
		nightStats.TeamFines -= delta
	end
	return delta
end

-- Multa de una sola persona: sale de su parte, no de la de los demas
-- Devuelve false si no costo nada (mejora "Good Excuse": la primera de la noche se perdona)
local function fine(player, amount)
	local key = tostring(player.UserId)
	if not excused[key] and PlayerService.Owns(player, "Excuse") then
		excused[key] = true
		return false
	end
	fines[key] = (fines[key] or 0) + math.abs(amount)
	return true
end

local function lostText(amount)
	return "-" .. amount .. (if amount == 1 then " coin." else " coins.")
end

-- Multa y le dice a esa persona por que y cuanto. Con multa 0 (noche 1) no pasa nada ni gasta la excusa.
local function penalize(player, amount, why)
	if amount <= 0 then
		return
	end
	if fine(player, amount) then
		notify(player, why .. " " .. lostText(amount))
	else
		notify(player, why .. " Your excuse worked: no coins lost.")
	end
end

local function resetCoins()
	state.Coins = 0
	state.CoinsBy = {}
	coinsAtStart = 0
	fines, paid = {}, {}
	coinCarry = 0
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
-- Resumen de la noche
---------------------------------------------------------------------
local function anomalyName(id)
	for _, a in ipairs(Config.Anomalies) do
		if a.Id == id then
			return a.Name
		end
	end
	return id
end

local function newStats()
	return {
		Sold = 0, CopycatsCaught = 0, CopycatsSold = {}, AnomaliesFound = 0, TasksDone = 0, Missed = {},
		Coins = {Sales = 0, Copycats = 0, Reports = 0, Tasks = 0, Night = 0}, -- lo que entro al equipo
		TeamFines = 0,     -- lo que salio del equipo (vecinos sin atender)
		CaughtFined = {},  -- [userId] = true: ser atrapado se cobra una vez por noche
	}
end
nightStats = newStats()

-- Anota como no vistas las que sigan activas (se llama antes de cada ClearAll que no sea un reporte)
local function recordMissed()
	for _, a in ipairs(Config.Anomalies) do
		if AnomalyService.IsActive(a.Id) and not table.find(nightStats.Missed, a.Name) then
			table.insert(nightStats.Missed, a.Name)
		end
	end
end

local function recordCopycatSold(visit)
	if #nightStats.CopycatsSold >= RECAP_MAX then
		return
	end
	if visit.IsLicha then
		table.insert(nightStats.CopycatsSold, {Name = visit.Neighbor.Name, Why = "she never comes at night"})
		return
	end
	local reasons = {}
	for _, change in ipairs(visit.Changes or {}) do
		local why = WHY[change]
		if why and not table.find(reasons, why) then
			table.insert(reasons, why)
		end
	end
	table.insert(nightStats.CopycatsSold, {
		Name = visit.Neighbor.Name,
		Why = if #reasons > 0 then table.concat(reasons, " and ") else "something was off",
	})
end

-- pay = {[userId] = {Fines, Floor, Bonus, Total}}: la cuenta de cada quien
local function buildRecap(pay)
	local missed = {}
	for i = 1, math.min(RECAP_MAX, #nightStats.Missed) do
		missed[i] = nightStats.Missed[i]
	end
	return {
		Sold = nightStats.Sold,
		CopycatsCaught = nightStats.CopycatsCaught,
		CopycatsSold = nightStats.CopycatsSold,
		AnomaliesFound = nightStats.AnomaliesFound,
		AnomaliesMissed = missed,
		TasksDone = nightStats.TasksDone,
		Coins = nightStats.Coins,
		Pay = pay,
	}
end

---------------------------------------------------------------------
-- Monstruos
---------------------------------------------------------------------
local function monsterCatch(kind)
	return function(player)
		-- false = ya estaba atrapado o acaba de revivir (unos segundos de proteccion)
		if PlayerService.Catch(player) == false then
			return
		end
		lastCatcher = kind
		Metrics.Event(player, "Caught", kind, state.Night, #PlayerService.MatchPlayers())
		-- Solo una multa por noche: revivir pagando y caer otra vez no cobra de nuevo
		local key = tostring(player.UserId)
		if nightRunning and not nightStats.CaughtFined[key] then
			nightStats.CaughtFined[key] = true
			penalize(player, params.Fines.Caught, "You were caught.")
		end
		-- Un espectador no se queda con productos en la mano
		StoreService.ClearHeld(player)
		syncHeld(player)
		-- El segundo dato dice quien lo atrapo (la interfaz puede usarlo para el susto)
		ScareEvent:FireClient(player, "caught", kind)
		setMessage(player.DisplayName .. " was taken by " .. Config.MonsterName(kind) .. "!")
	end
end

-- Trae a un monstruo. MonsterDirector decide cual segun la noche (forced = kind para el final y las pruebas).
-- reason: el aviso (nil = entro sin que nadie hiciera nada). Devuelve true si llego alguno.
local function startChase(reason, duration, speed, forced)
	if not nightRunning then
		return false
	end
	local players = #PlayerService.MatchPlayers()
	local kind = MonsterDirector.Pick(state.Night, players, forced, state.GameMode)
	if not kind then
		return false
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
			chaseEndedAt = os.clock()
			resumeAt = os.clock() + Config.ResumeTime
			-- En una noche de "Lights out" la tienda se queda a media luz
			StoreService.SetDim(nightRunning and params.Dim == true, true)
		end
		markEvent()
		if stillRunning(myId) then
			local name = Config.MonsterName(doneKind)
			if result == "restored" then
				setMessage("The power is back. " .. name .. " is gone.")
			elseif result == "gaveup" then
				setMessage("The door held. " .. name .. " gave up.")
			else
				setMessage(name .. " left... for now.")
			end
		else
			requestBroadcast()
		end
	end)
	if not started then
		return false
	end
	chaseActive = true
	state.Chase = true
	ChoreService.SetPaused(true)
	markEvent()
	local name = Config.MonsterName(kind)
	if kind == "Smiler" then
		setMessage("The lights are dying... " .. name .. " is inside!")
	elseif kind == "Listener" then
		setMessage("Don't move... " .. name .. " is inside!")
	else
		setMessage(reason or (name .. " got in. Nobody let them in."))
	end
	if kind ~= "Smiler" then
		ScareEvent:FireAllClients("enter")
	end
	StoreService.SetDim(true)
	return true
end

-- Revivir cuesta Robux: el monstruo que lo atrapo se va, y nadie puede volver a atraparlo mientras sale. Si no, lo
-- atrapaba otra vez con la ventana de "compra completada" todavia en pantalla.
PlayerService.OnRevived(function(player)
	MonsterDirector.DismissAll()
	local id, started = nightId, os.clock()
	while stillRunning(id) and MonsterDirector.Any() and os.clock() - started < 30 do
		PlayerService.Shield(player, 3)
		task.wait(0.5)
	end
end)

---------------------------------------------------------------------
-- Remotes
---------------------------------------------------------------------
StoreService.SetupProducts(function(player, product, dropped)
	syncHeld(player)
	PlayerService.AddNoise(player, 0.5, 0.8)
	if dropped then
		notify(player, "Your hands are full. You put back " .. dropped.Name .. ".")
	end
	requestBroadcast()
end, function(player)
	-- Solo agarra quien juega la partida y no es espectador
	-- Con el turno en pausa nadie anda surtiendo pedidos
	return (state.Phase == "Night" or state.Phase == "Briefing") and not (nightRunning and shiftPaused()) and PlayerService.InMatch(player) and not PlayerService.IsCaught(player)
end, MonetizationService.HeldLimit, {
	Allow = PlayerService.Allow,
	Repeat = function(player)
		if PlayerService.Allow(player, "GrabRepeat", 1.5) then
			notify(player, "You already have it.")
		end
	end,
})
-- Toque o clic directo sobre el producto (ProductPicker): mismas comprobaciones que el aviso
PlayerService.Remote("GrabProduct").OnServerEvent:Connect(StoreService.Grab)
StoreService.SetupDoors()
StoreService.SetupYardDoor(function(player)
	return not PlayerService.IsCaught(player)
end)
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
	task.defer(requestBroadcast)
end)

DecisionEvent.OnServerEvent:Connect(function(player, action)
	if not PlayerService.Allow(player, "Decision", 0.4) then
		return
	end
	if state.Phase ~= "Night" or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
		return
	end
	local visit = currentVisit
	if not visit or visit.Decided then
		notify(player, "There is no one at the window.")
		return
	end
	-- Desde el patio no se atiende la ventanilla
	local decider = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if decider and StoreService.RegionOf(decider.Position) == "Yard" then
		notify(player, "You can't reach the window from out here.")
		return
	end

	-- Todo se detiene con un monstruo adentro: ni se vende ni se cierra la cortina (los botones estan ocultos)
	if shiftPaused() and (action == "Sell" or action == "Shutter") then
		if chaseActive then
			notify(player, "Not now! " .. Config.MonsterName((MonsterDirector.Current())) .. " is inside the store.")
		end
		return
	end
	if visit.IsLicha and action == "Sell" and chaseActive then
		notify(player, "Not now! " .. Config.MonsterName((MonsterDirector.Current())) .. " is inside the store.")
		return
	end
	if visit.IsLicha then
		if action ~= "Sell" and action ~= "Shutter" then
			return
		end
		visit.Decided = true
		if action == "Sell" then
			recordCopycatSold(visit)
			penalize(player, params.Fines.CopycatSold, "You sold to a Copycat.")
			CustomerService.Say(visit, "Thank you, sweetie...")
			startChase("That was NOT Ms. Alice!", Config.MrBag.FinaleChaseTime, Config.MrBag.FinaleSpeed, "MrBag")
		else
			StoreService.ShutterDown()
			nightStats.CopycatsCaught += 1
			addCoins(Config.Rewards.LichaCaught, "Copycats")
			CustomerService.Say(visit, "...")
			setMessage("Ms. Alice never comes at night. Good call.")
		end
		return
	end

	if action == "Sell" then
		-- Con un monstruo adentro nadie atiende la ventanilla (si no, un Copycat saldria gratis)
		if chaseActive then
			notify(player, "Not now! " .. Config.MonsterName(MonsterDirector.Current()) .. " is inside the store.")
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
			setMessage("Still missing: " .. still .. ".")
			return
		end
		visit.Decided = true
		refreshOrder()
		if visit.IsCopycat then
			recordCopycatSold(visit)
			penalize(player, params.Fines.CopycatSold, "You sold to a Copycat.")
			CustomerService.Say(visit, CustomerService.ThanksLine(visit))
			startChase("That was not " .. visit.Neighbor.Name .. "! Something got in...")
		else
			nightStats.Sold += 1
			addCoins(Config.Rewards.GoodSale + (if #visit.Items > 1 then Config.Rewards.DoubleSaleBonus else 0), "Sales")
			CustomerService.Say(visit, CustomerService.ThanksLine(visit))
			setMessage("Sold to " .. visit.Neighbor.Name .. ".")
			Metrics.FirstSession(player, 5)
		end
	elseif action == "Shutter" then
		visit.Decided = true
		StoreService.ShutterDown()
		if visit.IsCopycat then
			nightStats.CopycatsCaught += 1
			addCoins(Config.Rewards.CaughtCopycat, "Copycats")
			Badges.Award(player, "SeenThrough")
			Metrics.FirstSession(player, 5)
			CustomerService.Say(visit, CustomerService.RefuseLine(visit))
			setMessage("Good call. That was a Copycat.")
		else
			penalize(player, params.Fines.WrongShutter, "That was a real neighbor.")
			CustomerService.Say(visit, CustomerService.RefuseLine(visit))
			setMessage("Oops. That was the real " .. visit.Neighbor.Name .. ".")
		end
	end
end)

-- Distancia del jugador a una pieza o modelo (al punto mas cercano de su caja)
local function distanceTo(inst, from)
	local cf, size
	if inst:IsA("BasePart") then
		cf, size = inst.CFrame, inst.Size
	elseif inst:IsA("Model") then
		cf, size = inst:GetBoundingBox()
	else
		return 0
	end
	local p = cf:PointToObjectSpace(from)
	local h = size / 2
	local near = Vector3.new(math.clamp(p.X, -h.X, h.X), math.clamp(p.Y, -h.Y, h.Y), math.clamp(p.Z, -h.Z, h.Z))
	return (p - near).Magnitude
end

-- Reporte: el cliente hace clic en algo de la tienda (instancia y/o punto) o, por compatibilidad, manda el id
ReportEvent.OnServerEvent:Connect(function(player, target, position)
	if state.Phase ~= "Night" or shiftPaused() or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
		return
	end
	if not PlayerService.Allow(player, "Report", Config.ReportCooldown) then
		return
	end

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
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root then
			return
		end
		local from = root.Position
		if (pos and (pos - from).Magnitude > REPORT_RANGE) or (hit and distanceTo(hit, from) > REPORT_RANGE) then
			notify(player, "Get closer to report it.")
			return
		end
		reportedId = AnomalyService.ReportAt(hit, pos, from)
	end

	if reportedId then
		nightStats.AnomaliesFound += 1
		Badges.Award(player, "SharpEye")
		addCoins(Config.Rewards.ReportOk, "Reports")
		discoverForMatch("Anomalies", reportedId)
		setMessage(player.DisplayName .. " reported: " .. anomalyName(reportedId) .. ".")
	else
		penalize(player, params.Fines.FalseReport, "Nothing strange there.")
		requestBroadcast()
	end
end)

local introWatching = {} -- [userId] = true: todavia ve la cinematica inicial (modo rapido)
ReadyEvent.OnServerEvent:Connect(function(player, what)
	if what == "Intro" then
		if state.Phase == "Briefing" and PlayerService.Allow(player, "ReadyIntro", 0.5) then
			introWatching[tostring(player.UserId)] = nil
			Metrics.FirstSession(player, 3)
		end
		return
	end
	if not PlayerService.Allow(player, "Ready", 0.5) then
		return
	end
	if state.Phase == "Briefing" and PlayerService.InMatch(player) then
		state.Ready[tostring(player.UserId)] = true
		requestBroadcast()
	end
end)

FlashlightEvent.OnServerEvent:Connect(function(player, action, value)
	if not PlayerService.InMatch(player) then
		return
	end
	-- "aim" llega seguido: tiene su propio limite para no tapar el boton de prender
	if action == "toggle" and state.Phase == "Night" then
		if PlayerService.Allow(player, "Flashlight", 0.2) then
			PlayerService.ToggleFlashlight(player)
			requestBroadcast()
		end
	elseif action == "aim" then
		if PlayerService.Allow(player, "FlashlightAim", 0.05) then
			PlayerService.SetAim(player, value)
		end
	end
end)

BookEvent.OnServerEvent:Connect(function(player, open)
	open = open == true
	-- Cerrar nunca se ignora (si no, se quedaria "leyendo")
	if open and (not PlayerService.InMatch(player) or not PlayerService.Allow(player, "Book", 0.2)) then
		return
	end
	if not open and not PlayerService.BookState()[tostring(player.UserId)] then
		return
	end
	PlayerService.SetBook(player, open)
	requestBroadcast()
end)

---------------------------------------------------------------------
-- La noche
---------------------------------------------------------------------
-- Espera sin seguir si la noche termino. Devuelve false en ese caso.
local function sleep(id, seconds)
	local untilTime = os.clock() + seconds
	while os.clock() < untilTime do
		if not stillRunning(id) then
			return false
		end
		task.wait(0.25)
	end
	return stillRunning(id)
end

-- Nada nuevo durante una persecucion ni justo despues (para que no se amontone todo)
local function busy()
	return chaseActive or os.clock() - chaseEndedAt < 9
end

local function waitWhileBusy(id)
	while stillRunning(id) and busy() do
		task.wait(0.5)
	end
	return stillRunning(id)
end

local function customerLoop(id)
	local firstVisit = true
	while stillRunning(id) do
		local gap = params.CustomerGap
		local pause = R.Number(gap[1], gap[2])
		-- Apertura tranquila: el primer cliente no llega hasta que pasa OpeningCalm (la noche 1 sirve para caminar y mirar)
		if firstVisit then
			pause = math.max(pause, params.OpeningCalm or 0)
			firstVisit = false
		end
		if not sleep(id, pause) or not waitWhileBusy(id) then
			break
		end

		local visit
		local progress = (os.clock() - nightStart) / nightLength
		local ending = matchPlan and matchPlan.Ending
		if debugForceLicha or (params.Licha and not lichaDone and progress >= math.min(ending and ending.At or Config.LichaAt, 0.65)) then
			lichaDone = true
			debugForceLicha = false
			visit = CustomerService.NewLichaVisit(ending)
		else
			visit = CustomerService.NewVisit(params)
			-- Paciencia segun la noche (el pedido doble conserva su tiempo extra)
			visit.DecisionTime = (params.Patience or Config.DecisionTime) + (if #visit.Items > 1 then Config.DoubleOrderExtraTime else 0)
			visit.DecisionTime *= MonetizationService.PatienceScale() -- caramelos de la tienda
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

		markEvent()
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

		-- La paciencia no corre mientras hay un monstruo adentro
		local totalTime = visit.DecisionTime or Config.DecisionTime
		local remaining = totalTime
		local complained = false
		local clued = false
		local arrivedAt = os.clock()
		local last = arrivedAt
		local wasPaused, pausedSince = false, 0
		-- A veces el vecino comenta algo raro que ve en la tienda (una pista, una sola vez). AnomalyRemark ya deja
		-- pasar solo a 6 de cada 10 vecinos: con esta mitad queda en ~30% de las visitas
		local remarkAt = if not visit.IsLicha and not visit.Request and R.Chance(0.5) then R.Number(8, 16) else nil
		local requestAt = if visit.Request then arrivedAt + 6 else nil
		while stillRunning(id) and not visit.Decided and remaining > 0 do
			task.wait(0.2)
			local now = os.clock()
			if not shiftPaused() then
				remaining = remaining - (now - last)
				if wasPaused then
					-- Vuelve todo a la normalidad: el vecino da un poco de aire a quien viene de correr
					wasPaused = false
					remaining = math.max(remaining, totalTime * 0.4)
					arrivedAt += math.max(0, now - pausedSince)
					if requestAt then
						requestAt += math.max(0, now - pausedSince)
					end
				end
			elseif not wasPaused then
				wasPaused, pausedSince = true, now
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
			-- El Copycat que pide entrar o un favor lo dice despues del saludo y lo repite, por si nadie lo leyo
			if customer and requestAt and now >= requestAt and not chaseActive then
				requestAt = now + 15
				CustomerService.Say(visit, visit.Request)
				customer.Aside = visit.Request
				broadcast()
			end
			if customer and remarkAt and now - arrivedAt >= remarkAt and not complained and not chaseActive then
				local anomaly = AnomalyService.HintSubject()
				if anomaly then
					remarkAt = nil
					local remark = CustomerService.AnomalyRemark(visit, anomaly)
					if remark then
						CustomerService.Say(visit, remark)
						customer.Aside = remark
						markEvent()
						broadcast()
					end
				end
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
				local lost = -addCoins(-params.Fines.IgnoredNeighbor)
				CustomerService.Say(visit, "Nobody is attending? I'll come back later.")
				setMessage(visit.Neighbor.Name .. " got tired of waiting." .. (if lost > 0 then " " .. lostText(lost) else ""))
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
		-- En las noches de aprendizaje solo salen las anomalias mas evidentes.
		-- La del telefono no sale mientras el telefono esta sonando por una tarea.
		local allowed = (not params.EasyOnly or a.Easy == true) and not (id == "Phone" and ChoreService.IsActive("Phone"))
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

-- Saca una anomalia. El aviso y las flechas de las primeras noches los pone el cliente (Config.AnomalyHints).
local function spawnAnomaly()
	local id = chooseAnomaly()
	local got = if id then AnomalyService.Trigger(id) else nil
	if not got then
		got = AnomalyService.TriggerRandom(params.EasyOnly, {Phone = ChoreService.IsActive("Phone")})
	end
	if not got then
		return false
	end
	markEvent()
	table.insert(recentAnomalies, 1, got)
	recentAnomalies[3] = nil
	usedThisNight[got] = true
	if not chaseActive and AnomalyService.CountActive() >= params.MaxActiveAnomalies then
		recordMissed()
		AnomalyService.ClearAll()
		startChase("Too many strange things. Something got in!")
	end
	return true
end

-- Las anomalias van con su propio reloj, sin depender de los clientes: a veces dos casi juntas, a veces un silencio largo
local function anomalyLoop(id)
	local wait = R.Number(params.AnomalyStart[1], params.AnomalyStart[2])
	while sleep(id, wait) and waitWhileBusy(id) do
		spawnAnomaly()
		if R.Chance(params.AnomalyBurst) and sleep(id, R.Number(2, 5)) and not busy() then
			spawnAnomaly()
		end
		wait = R.Number(params.AnomalyGap[1], params.AnomalyGap[2])
		if R.Chance(params.Lull) then
			wait *= R.Number(1.7, 2.4)
		end
	end
end

-- El susto de arranque de la noche: la variante y el momento salen del plan de la partida (ver RunPlan y FirstScare)
local function firstScare(id, plan)
	local kind = plan.FirstScare.Kind
	if not sleep(id, plan.FirstScare.Delay) or chaseActive then
		return
	end
	markEvent()
	local scareText = FirstScare.Message(kind)
	if scareText then
		setMessage(scareText)
	end
	FirstScare.Run(kind, function()
		return stillRunning(id) and not chaseActive
	end)
end

-- Infinito, noche 6 en adelante y con companeros: puede sumarse un segundo monstruo (MonsterDirector limita a dos)
local function canDouble()
	return state.GameMode == "Endless" and state.Night >= 6 and #PlayerService.MatchPlayers() >= 2
end

local function intrude(id)
	-- Espera a que no haya persecucion y a que la falsa Ms. Alice no este en la ventanilla
	while stillRunning(id) and ((busy() and not canDouble()) or (currentVisit and currentVisit.IsLicha)) do
		task.wait(1)
	end
	if stillRunning(id) and os.clock() - nightStart < nightLength * 0.92 then
		startChase(nil)
	end
end

-- Un monstruo entra sin motivo, en un momento al azar de la noche
local function intrusionLoop(id)
	local times = {}
	for _ = 1, params.Intrusions do
		if R.Chance(params.Intrusion) then
			table.insert(times, R.Number(0.25, 0.85) * nightLength)
		end
	end
	table.sort(times)
	for _, at in ipairs(times) do
		-- Se mira el reloj de la noche (asi "skip" tambien las adelanta)
		while stillRunning(id) and os.clock() - nightStart < at do
			task.wait(1)
		end
		intrude(id)
	end
end

local function blackout(seconds)
	markEvent()
	-- Con monstruo adentro o a media luz solo cae el rayo (devuelve false): ahi no hay nada que explicar
	local wentDark = StoreService.Blackout(seconds or R.Number(2, 4))
	if wentDark and not blackoutExplained then
		blackoutExplained = true
		setMessage("Lightning! The power will be back soon.")
	end
end

-- Rayos que apagan la luz unos segundos
local function blackoutLoop(id)
	local times = {}
	for _ = 1, params.Blackouts do
		if R.Chance(params.Blackout) then
			table.insert(times, R.Number(0.15, 0.9) * nightLength)
		end
	end
	table.sort(times)
	for _, at in ipairs(times) do
		while stillRunning(id) and os.clock() - nightStart < at do
			task.wait(1)
		end
		if waitWhileBusy(id) then
			blackout()
		end
	end
end

---------------------------------------------------------------------
-- Director: si todo lleva mucho quieto, mete algo (una tarea, un ruido, un susto o una anomalia)
---------------------------------------------------------------------
local NOISES = {
	{"Footstep", {Volume = 0.55, PlaybackSpeed = 0.6}},
	{"Knock", {Volume = 0.3}},
	{"Whisper", {Volume = 0.3}},
	{"VentRattle", {Volume = 0.25, PlaybackSpeed = 0.75}},
	{"BagRustle", {Volume = 0.35}},
	{"DoorClose", {Volume = 0.3, PlaybackSpeed = 0.7}},
}

local function randomNoise()
	local zones = workspace.Store:FindFirstChild("Zones")
	local shop = zones and zones:FindFirstChild("Shop")
	local center = if shop then shop.Position else Vector3.new(0, 6, 6.5)
	local size = if shop then shop.Size else Vector3.new(40, 12, 28)
	local anchor = Instance.new("Part")
	anchor.Name = "NoiseAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = Vector3.new(center.X + R.Number(-0.45, 0.45) * size.X, R.Number(1, 8), center.Z + R.Number(-0.45, 0.45) * size.Z)
	anchor.Parent = workspace
	local noise = R.Pick(NOISES)
	Sounds.Play(noise[1], anchor, noise[2])
	task.delay(5, function()
		anchor:Destroy()
	end)
end

local function directorLoop(id, plan)
	local limit = R.Number(32, 44)
	local lastScare = plan.FirstScare.Delay
	while sleep(id, 1) do
		if chaseActive then
			markEvent()
		elseif os.clock() - lastEvent >= limit then
			local elapsed = os.clock() - nightStart
			local options = {{Kind = "Noise", Weight = 3}}
			if ChoreService.CanNudge() then
				table.insert(options, {Kind = "Chore", Weight = 3})
			end
			-- Nunca provoca por su cuenta la que llenaria la tienda
			if elapsed >= params.AnomalyStart[1] and AnomalyService.CountActive() < params.MaxActiveAnomalies - 1 then
				table.insert(options, {Kind = "Anomaly", Weight = 2})
			end
			if elapsed - lastScare >= 70 and elapsed >= (params.OpeningCalm or 0) then
				table.insert(options, {Kind = "Scare", Weight = 1})
			end
			local action = R.Weighted(options).Kind
			markEvent()
			local done = false
			if action == "Chore" then
				done = ChoreService.Nudge()
			elseif action == "Anomaly" then
				done = spawnAnomaly()
			elseif action == "Scare" then
				lastScare = elapsed
				done = true
				local kinds = {}
				for _, kind in ipairs(Config.FirstScareKinds) do
					-- El telefono ya esta sonando si hay tarea de contestar
					if not (kind == "Phone" and ChoreService.IsActive("Phone")) then
						table.insert(kinds, kind)
					end
				end
				local kind = R.Pick(kinds)
				task.spawn(FirstScare.Run, kind, function()
					return stillRunning(id) and not chaseActive
				end)
			end
			if not done then
				randomNoise()
			end
			limit = R.Number(32, 44)
		end
	end
end

if ChoreService.OnOutdoor then
	ChoreService.OnOutdoor(function(player, choreId, pos)
		Dread.Outdoor(player, choreId, pos)
	end)
end

local function onChoreDone(player, chore)
	nightStats.TasksDone += 1
	addCoins(chore.Coins or 0, "Tasks")
	PlayerService.AddNoise(player, 0.5, 1)
	markEvent()
	requestBroadcast()
end

-- Verdadero si nadie puede seguir: cada quien atrapado o muerto. El segundo valor dice si hay muertos sin atrapar.
local function everyoneOut()
	local players = PlayerService.MatchPlayers()
	local anyDead = false
	for _, player in ipairs(players) do
		if not PlayerService.IsCaught(player) then
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 and char:FindFirstChild("HumanoidRootPart") then
				return false, false
			end
			anyDead = true
		end
	end
	return #players > 0, anyDead
end

local function ruleList(rules)
	local list = {}
	for _, rule in ipairs(rules) do
		table.insert(list, {Id = rule.Id, Name = rule.Name, Desc = rule.Desc})
	end
	return list
end

-- Embudo de la primera partida (Creator Hub > Analytics > Funnels): muestra en que paso se va la gente nueva
local FUNNEL = {"Joined", "Entered the store", "Night 1 started", "Night 1 survived", "Night 2 survived"}
local function funnel(player, step)
	if RunService:IsStudio() then
		return
	end
	local ok, err = pcall(AnalyticsService.LogOnboardingFunnelStepEvent, AnalyticsService, player, step, FUNNEL[step])
	if not ok then
		warn("[GameManager] embudo: " .. tostring(err))
	end
end
local function firstAll(step)
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		Metrics.FirstSession(player, step)
	end
end
local function funnelAll(step)
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		funnel(player, step)
	end
end

local function runNight(n)
	if n == 1 then
		funnelAll(3)
		firstAll(4)
	end
	local plan = RunPlan.Night(matchPlan, n)
	-- La dificultad es la de quienes estan, no la de quienes eligieron el aro (alguien pudo irse o no llegar)
	currentMode = math.clamp(#PlayerService.MatchPlayers(), 1, Config.MaxPlayers)
	params = Config.Difficulty(currentMode, n, state.GameMode, plan.Rules)
	nightLength = params.Length or Config.NightLength
	state.GuidePath = params.Path == true
	AnomalyService.Configure({
		ReportSlack = if params.EasyOnly then 2.5 else 1,
		CanReveal = function(player)
			return nightRunning and not chaseActive and PlayerService.InMatch(player) and not PlayerService.IsCaught(player)
		end,
	})
	-- Cada noche viene mas o menos cargada de Copycats segun el plan (en promedio queda igual)
	params.CopycatChance = math.min(0.62, params.CopycatChance * plan.CopycatMult)
	usedLastNight, usedThisNight = usedThisNight, {}
	state.Weather = params.Weather or plan.Weather
	state.Rules = ruleList(plan.Rules)
	state.Night = n
	state.Phase = "Night"
	state.Customer = nil
	state.Order = nil
	state.Held = {}
	state.HeldItems = {}
	state.Recap = nil
	nightStats = newStats()
	StoreService.ClearAllHeld()
	AnomalyService.ClearAll()
	StoreService.ShutterUp()
	StoreService.OpenAllDoors()
	-- La puerta de atras empieza cerrada; a quien siga en el patio se le mete a la tienda
	StoreService.SetYardDoor(false)
	local backIn = workspace.Store.Entries.BackDoor:FindFirstChild("Inside")
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if backIn and root and StoreService.RegionOf(root.Position) == "Yard" then
			char:PivotTo(CFrame.new(backIn.Position.X, 3.5, backIn.Position.Z))
		end
	end
	StoreService.SetDim(params.Dim == true, true) -- penumbra de la regla: los rayos todavia pueden apagarla
	MonetizationService.OnNightStart(n)
	PlayerService.SetBatteryScale(params.Battery)
	PlayerService.ResetFlashlights()
	PlayerService.CloseBooks()
	barked = false
	lichaDone = false
	lastCatcher = nil
	nightId = nightId + 1
	nightRunning = true
	coinsAtStart = state.Coins
	fines, excused = {}, {}
	chaseActive = MonsterDirector.Any()
	state.Chase = chaseActive
	nightStart = os.clock()
	markEvent()
	local thisNight = nightId
	ChoreService.StartNight(R.Int(params.Chores[1], params.Chores[2]), onChoreDone, {
		Night = n,
		Length = nightLength,
		Paused = shiftPaused,
	})
	-- En infinito las reglas de la noche las anuncia la interfaz (state.Rules)
	setMessage("Night " .. n .. "." .. (if state.GameMode ~= "Endless" and NIGHT_INTROS[n] then " " .. NIGHT_INTROS[n] else ""))

	task.spawn(customerLoop, thisNight)
	task.spawn(anomalyLoop, thisNight)
	task.spawn(firstScare, thisNight, plan)
	task.spawn(intrusionLoop, thisNight)
	task.spawn(blackoutLoop, thisNight)
	task.spawn(directorLoop, thisNight, plan)
	-- Apariciones de lejos
	MonsterDirector.Ambient(n, function()
		return stillRunning(thisNight)
	end, function()
		return chaseActive
	end, function()
		return currentVisit ~= nil and not currentVisit.Decided
	end, state.GameMode)

	ChoreService.SetPaused(chaseActive)
	Dread.SetContext({
		Night = n,
		Keep = function()
			return stillRunning(thisNight)
		end,
		Calm = function()
			-- Nada de sustos sueltos encima de una persecucion, de la falsa Ms. Alice ni recien salidos de una
			return not busy() and not (currentVisit and currentVisit.IsLicha)
		end,
		OnEvent = markEvent,
	})
	task.spawn(Dread.Night, Dread.Context())

	local result = nil
	local last = os.clock()
	local outSince = nil
	local wasPaused = false
	while true do
		local now = os.clock()
		-- El reloj de la noche no corre mientras el turno esta en pausa
		if shiftPaused() then
			nightStart += now - last
			wasPaused = true
		elseif wasPaused then
			wasPaused = false
			ChoreService.SetPaused(false)
			setMessage("Back to work.")
		end
		local elapsed = now - nightStart
		StoreService.SetNightLevel(math.max(Config.Light.Min, Config.Light.Start
			+ (Config.Light.End - Config.Light.Start) * math.clamp(elapsed / nightLength, 0, 1) - Config.Light.PerNight * (math.min(n, 6) - 1)))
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
		-- Se pierde cuando nadie queda en pie: atrapados o muertos. Un muerto sin atrapar reaparece solo en unos
		-- segundos, y un atrapado puede tener unos segundos para comprar una vida extra.
		local out, anyDead = everyoneOut()
		if out and not MonetizationService.CanStillRevive() then
			outSince = outSince or now
			if now - outSince >= (if anyDead then 6 else 0) then
				result = "Lost"
				break
			end
		else
			outSince = nil
		end
		if elapsed >= nightLength then
			result = "Won"
			break
		end
		broadcast()
		task.wait(0.5)
	end

	nightRunning = false
	resumeAt = 0
	Dread.SetContext(nil)
	StoreService.SetNightLevel(1)
	ChoreService.Stop()
	-- Nadie queda encerrado afuera al terminar la noche
	StoreService.SetYardDoor(true)
	if currentVisit then
		CustomerService.Remove(currentVisit)
		currentVisit = nil
	end
	recordMissed()
	AnomalyService.ClearAll()
	StoreService.ShutterUp()
	StoreService.SetDim(false)
	state.Customer = nil
	state.Order = nil
	state.Held = {}
	state.HeldItems = {}
	StoreService.ClearAllHeld()

	if result == "Won" then
		if state.GameMode == "Endless" then
			-- Esconderse toda la noche sin atender no paga ni cuenta para el record
			if workedTonight() then
				addCoins(Config.Endless.NightBonus + Config.Endless.NightBonusPerTier * params.Tier, "Night")
			end
		else
			addCoins(Config.Rewards.NightSurvived, "Night")
		end
	end
	-- Cada quien recibe lo que gano el equipo menos sus propias multas. Si la noche se supero y el equipo trabajo,
	-- hay una paga minima para que un mal turno no se vaya en cero.
	local earned = state.Coins - coinsAtStart
	local gross = 0
	for _, amount in pairs(nightStats.Coins) do
		gross += amount
	end
	local floor = if result == "Won" and workedTonight() then Config.Rewards.NightFloor else 0
	local pay = {}
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		local key = tostring(player.UserId)
		local personal = fines[key] or 0
		local share = math.max(0, earned - personal)
		local due = math.max(share, floor)
		local total = 0
		if due > 0 then
			paid[key] = (paid[key] or 0) + due
			total = PlayerService.AddCoins(player, due) -- con su multiplicador
			Metrics.Coins(player, total, PlayerService.GetCoins(player), "Gameplay", "NightPay")
		end
		pay[key] = {
			Fines = math.min(gross, nightStats.TeamFines + personal), -- lo que de verdad se le desconto
			Floor = due - share,
			Bonus = math.max(0, total - due),
			Total = total,
		}
	end
	coinsAtStart = state.Coins
	fines = {}
	state.Recap = buildRecap(pay)
	MonetizationService.OnNightEnd()
	PlayerService.SaveAll()
	PlayerService.ReviveAll()
	PlayerService.CloseBooks()
	return result
end

---------------------------------------------------------------------
-- Comandos de prueba (solo en Studio)
---------------------------------------------------------------------
if RunService:IsStudio() then
	local debugFn = Instance.new("BindableFunction")
	debugFn.Name = "DebugGame"
	local function forced(kind, arg)
		local name = Config.MonsterName(kind)
		return if startChase("Debug chase", arg, nil, kind) then name .. " is in" else "no night running or " .. name .. " already inside"
	end
	debugFn.OnInvoke = function(cmd, arg)
		if cmd == "chase" then
			return forced("MrBag", arg)
		elseif cmd == "smiler" then
			return forced("Smiler", arg)
		elseif cmd == "listener" then
			return forced("Listener", arg)
		elseif cmd == "intrusion" then
			if not nightRunning then
				return "no night running"
			end
			return if startChase(nil) then "intrusion" else "no monster available"
		elseif cmd == "monster" then
			return MonsterDirector.Describe() .. string.format(" night=%d players=%d", state.Night, #PlayerService.MatchPlayers())
		elseif cmd == "anomaly" then
			return (if arg then AnomalyService.Trigger(arg) else AnomalyService.TriggerRandom()) or "none"
		elseif cmd == "reveal" then
			-- La pista completa de la lupa para el primer jugador
			local first = PlayerService.MatchPlayers()[1]
			return if first and AnomalyService.RevealNearest(first) then "revealed" else "nothing to reveal"
		elseif cmd == "chore" then
			-- DebugGame:Invoke("chore", "Mop"|"Restock"|"Trash"|"Coffee"|"Lamp"|"Phone"|"Window"|"Freezer"|"Ice"|"Delivery"|"Meter" o nada)
			return if ChoreService.Nudge(arg) then "chore spawned" else "no chore (no night, limit reached or already active)"
		elseif cmd == "blackout" then
			blackout(tonumber(arg))
			return "blackout"
		elseif cmd == "dread" then
			-- DebugGame:Invoke("dread", "Blackout" | "Brownout" | "Walk" | "Peek" | "Steps" | "Door" | "Yard:Fence" | "Yard:Lamp" | "Yard:Crawl" ...)
			return Dread.Play(arg)
		elseif cmd == "skip" then
			nightStart = os.clock() - nightLength * (arg or 0.95)
			return "skip"
		elseif cmd == "night" then
			debugStartNight = arg
			return "next run starts at night " .. tostring(arg)
		elseif cmd == "mode" then
			debugMode = math.clamp(math.floor(tonumber(arg) or 1), 1, Config.MaxPlayers)
			return "next match: mode " .. debugMode .. " (skips the lobby)"
		elseif cmd == "endless" then
			-- DebugGame:Invoke("endless", jugadores): la proxima partida es infinita (se salta la sala)
			debugGameMode = "Endless"
			debugMode = math.clamp(math.floor(tonumber(arg) or debugMode or 1), 1, Config.MaxPlayers)
			return "next match: endless, " .. debugMode .. " player(s)"
		elseif cmd == "ready" then
			for _, player in ipairs(PlayerService.MatchPlayers()) do
				state.Ready[tostring(player.UserId)] = true
			end
			return "everyone ready"
		elseif cmd == "licha" then
			debugForceLicha = true
			return "next visit is Licha"
		elseif cmd == "wear" then
			-- DebugGame:Invoke("wear", "VestOrange" | "CapRed" | ... | nil): lo pone (o quita todo) sin comprarlo ni guardarlo
			for _, player in ipairs(Players:GetPlayers()) do
				PlayerService.DebugWear(player, arg)
			end
			return "wearing " .. tostring(arg)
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
				local scareText = FirstScare.Message(kind)
				if scareText then
					setMessage(scareText)
				end
				local id = nightId
				FirstScare.Run(kind, function()
					return stillRunning(id)
				end)
			end)
			return "scare: " .. kind
		elseif cmd == "state" then
			local rules = {}
			for _, rule in ipairs(state.Rules) do
				table.insert(rules, rule.Id)
			end
			return string.format("phase=%s %s mode=%d night=%d clock=%s coins=%d chase=%s anomalies=%d alive=%d chores=%d rules=[%s] weather=%s",
				state.Phase, state.GameMode, state.Mode, state.Night, state.Clock, state.Coins, tostring(state.Chase),
				AnomalyService.CountActive(), #PlayerService.Alive(), #ChoreService.List(), table.concat(rules, ","), tostring(state.Weather))
		end
		return "unknown"
	end
	debugFn.Parent = ServerScriptService
end

---------------------------------------------------------------------
-- Una partida: lectura de reglas y las noches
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

-- Notas del mostrador: las primeras en orden; en infinito, despues se repiten las paginas sueltas
local function noteFor(n)
	return if n <= 5 then n else 2 + (n - 6) % 4
end

local function runMatch(mode, gameMode)
	local endless = gameMode == "Endless"
	currentMode = mode
	state.Mode = mode
	state.GameMode = if endless then "Endless" else "Quick"
	state.TotalNights = if endless then 0 else Config.GameModes.Quick.Nights
	state.Night = 0
	state.NightsDone = 0
	state.Clock = ""
	state.Rules = {}
	state.Recap = nil
	state.Ending = nil
	state.NewRecord = nil
	resetCoins()
	recentAnomalies = {}
	usedThisNight, usedLastNight = {}, {}
	blackoutExplained = false
	-- Semilla nueva y plan nuevo: clima, sustos, finales y orden de todo cambian en cada partida
	matchPlan = RunPlan.New(mode, debugSeed, state.GameMode)
	debugSeed = nil
	state.Weather = nil
	-- Los modelos de los vecinos y sus retratos del cuaderno (solo los arma el servidor que juega)
	CustomerService.Prepare()
	CustomerService.ResetRun()
	FirstScare.Reset()
	Dread.Reset()
	PlayerService.CloseBooks()
	print(string.format("[GameManager] partida nueva (%s), semilla %d, final %s", state.GameMode, matchPlan.Seed,
		matchPlan.Ending and matchPlan.Ending.Id or "?"))

	-- Antes de la primera noche: tiempo para leer la carta y el cuaderno
	funnelAll(2)
	firstAll(2)
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		Metrics.Event(player, "MatchStarted", state.GameMode, #PlayerService.MatchPlayers())
	end
	state.Phase = "Briefing"
	state.Ready = {}
	StoreService.ShowNote(1)
	local left = Config.BriefingTime
	-- Modo rapido: todos ven la historia y la cuenta espera a que termine el ultimo (o a que pase el tope)
	table.clear(introWatching)
	local seen = {}
	local function addWatchers() -- tambien quien entra a media cuenta: su pantalla pone la cinematica igual
		if endless then
			return
		end
		for _, player in ipairs(PlayerService.MatchPlayers()) do
			local key = tostring(player.UserId)
			if not seen[key] then
				seen[key], introWatching[key] = true, true
			end
		end
	end
	local introUntil = os.clock() + Config.IntroMaxTime
	local function watching()
		if os.clock() >= introUntil then
			return false
		end
		for _, player in ipairs(PlayerService.MatchPlayers()) do
			if introWatching[tostring(player.UserId)] then
				return true
			end
		end
		return false
	end
	while left > 0 and not allReady() do
		if #PlayerService.MatchPlayers() == 0 then
			return
		end
		addWatchers()
		state.WaitingIntro = watching()
		state.BriefingLeft = math.ceil(left)
		state.PlayerCount = #PlayerService.MatchPlayers()
		state.Message = "Read the rules and the tab book, then press Ready."
		broadcast()
		task.wait(0.5)
		if not watching() then
			left = left - 0.5
		end
	end
	state.BriefingLeft = 0
	state.WaitingIntro = false
	state.Ready = {}

	local n = debugStartNight or 1
	debugStartNight = nil
	if not endless then
		n = math.clamp(n, 1, Config.GameModes.Quick.Nights)
	end
	local finalResult = "Lost"
	local newRecord = false
	while true do
		StoreService.ShowNote(noteFor(n))
		local result = runNight(n)
		if result ~= "Won" then
			break
		end
		if workedTonight() then
			state.NightsDone += 1
			for _, player in ipairs(PlayerService.MatchPlayers()) do
				Badges.Award(player, "FirstShift")
			end
		end
		if n <= 2 then
			funnelAll(3 + n)
		end
		if n == 1 then
			firstAll(6)
		end
		if endless then
			-- Se guarda noche a noche, por si alguien se desconecta antes de perder
			for _, player in ipairs(PlayerService.MatchPlayers()) do
				if PlayerService.RecordNights(player, state.NightsDone) then
					newRecord = true
				end
			end
		elseif n >= Config.GameModes.Quick.Nights then
			finalResult = "Won"
			break
		end
		state.Phase = "Intermission"
		StoreService.ShowNote(noteFor(n + 1))
		-- La cuenta atras va al pie del resumen. Empieza siempre igual para que el aviso se actualice y no se apile.
		for i = Config.TimeBetweenNights, 1, -1 do
			setMessage("Next night starts in " .. i .. ".")
			task.wait(1)
		end
		if #PlayerService.MatchPlayers() == 0 then
			return
		end
		n = n + 1
	end

	state.Phase = finalResult
	state.Weather = nil
	state.Rules = {}
	local ending = matchPlan and matchPlan.Ending
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		Metrics.Event(player, if finalResult == "Won" then "MatchWon" else "MatchLost", lastCatcher or "none", n, #PlayerService.MatchPlayers())
		if finalResult == "Won" then
			Badges.Award(player, "FullWeek")
		end
	end
	if finalResult == "Won" then
		state.Ending = if ending then {Id = ending.Id, Title = ENDING_TITLES[ending.Id] or "Dawn", Won = true} else nil
		setMessage("You made it through all 5 nights! Coins: " .. state.Coins)
		-- Ms. Alice deja una ultima nota en el mostrador; cual depende del final de esta partida
		if ending and ending.EndNote then
			local index = Config.GameModes.Quick.Nights + 1
			Config.Notes[index] = ending.EndNote
			StoreService.ShowNote(index)
			-- Si la cinematica final sigue, la interfaz la guarda para despues
			task.delay(3, function()
				if state.Phase ~= "Won" then
					return
				end
				for _, player in ipairs(PlayerService.MatchPlayers()) do
					NoteEvent:FireClient(player, ending.EndNote.Title, ending.EndNote.Text)
				end
			end)
		end
		-- Cinematica final (unos 40 s con la voz) y despues el resumen
		task.wait(62)
	else
		if endless then
			state.NewRecord = newRecord
			setMessage("The store is lost. Nights survived: " .. state.NightsDone .. ".")
		else
			setMessage((if lastCatcher then Config.MonsterName(lastCatcher) else "Something") .. " took over the store. Try again.")
		end
		task.wait(15)
	end
	state.Ending = nil
	PlayerService.SetBatteryScale(1)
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

-- Cuantos del grupo ya llegaron y cuantos se esperan
local function arrivals(info)
	local ids = info.UserIds
	if type(ids) == "table" and #ids > 0 then
		local here = 0
		for _, id in ipairs(ids) do
			if Players:GetPlayerByUserId(tonumber(id) or 0) then
				here += 1
			end
		end
		return here, #ids
	end
	return #Players:GetPlayers(), info.Mode
end

-- Nadie empieza hasta que llega todo el grupo (o se acaba la espera)
local function waitForGroup(info)
	local deadline = os.clock() + Config.ArrivalWait
	while os.clock() < deadline do
		local here, expected = arrivals(info)
		if here >= expected then
			break
		end
		state.Phase = "Arriving"
		state.Arriving = {Here = here, Expected = expected}
		state.Message = "Waiting for your group..."
		broadcast()
		task.wait(0.5)
	end
	state.Arriving = nil
end

print("GameManager listo")

local role = LobbyService.GetRole()
if role == "Lobby" then
	local function arrived(player)
		funnel(player, 1)
		Metrics.FirstSession(player, 1)
	end
	Players.PlayerAdded:Connect(arrived)
	for _, player in ipairs(Players:GetPlayers()) do
		arrived(player)
	end
end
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
	-- Servidor reservado creado desde la sala: todos juegan, con lo que eligieron
	-- (si entraron directo al place de partida y no hay sala, se juega con 1)
	state.Phase = "Arriving"
	-- Quien llegue tarde entra a la partida y recibe el estado
	Players.PlayerAdded:Connect(function(player)
		PlayerService.SetInMatch(player, true)
		requestBroadcast()
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		PlayerService.SetInMatch(player, true)
	end
	CustomerService.Prepare() -- mientras llega el grupo se van armando los vecinos
	local info = LobbyService.IncomingMatch(30, if role == "Orphan" then 1 else nil)
	waitForGroup(info)
	for _, player in ipairs(Players:GetPlayers()) do
		PlayerService.SetInMatch(player, true)
		PlayerService.Respawn(player)
	end
	runMatch(info.Mode, info.GameMode)
	PlayerService.FlushForTeleport(Players:GetPlayers())
	-- Todos a la sala. A quien le falle el viaje se le vuelve a mandar; nadie se queda encerrado aqui.
	for _ = 1, 5 do
		LobbyService.ReturnToLobby(Players:GetPlayers())
		local deadline = os.clock() + 20
		while #Players:GetPlayers() > 0 and os.clock() < deadline do
			task.wait(1)
		end
		if #Players:GetPlayers() == 0 then
			break
		end
	end
	local function finish(player)
		player:Kick("The night is over and your progress is saved. Join again to keep playing.")
	end
	Players.PlayerAdded:Connect(finish)
	for _, player in ipairs(Players:GetPlayers()) do
		finish(player)
	end
else
	LobbyService.Build()
	while true do
		state.Phase = "Lobby"
		state.Night = 0
		state.Clock = ""
		state.Recap = nil
		resetCoins()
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

		local mode, group, gameMode = LobbyService.WaitForMatch(function(player)
			return not PlayerService.InMatch(player)
		end, nil, function()
			return debugMode
		end)
		gameMode = debugGameMode or gameMode or Config.DefaultGameMode
		debugMode, debugGameMode = nil, nil

		PlayerService.FlushForTeleport(group)
		if not LobbyService.TeleportToMatch(group, mode, gameMode) then
			if LobbyService.CanTeleport() then
				-- Publicado: nunca se juega encima de la sala, donde hay mas gente
				for _, player in ipairs(group) do
					if player.Parent then
						Remotes.Notify:FireClient(player, "The trip to the store failed. Step on a pad to try again.")
					end
				end
				continue
			end
			-- En Studio la partida se juega en este servidor
			LobbyService.SetBusy(true)
			PlayerService.ClearMatch()
			for _, player in ipairs(group) do
				PlayerService.SetInMatch(player, true)
				task.spawn(PlayerService.Respawn, player)
			end
			task.wait(1)
			runMatch(mode, gameMode)
			for _, player in ipairs(group) do
				PlayerService.SetInMatch(player, false)
				if player.Parent then
					task.spawn(PlayerService.Respawn, player)
				end
			end
			PlayerService.ClearMatch()
			PlayerService.CloseBooks()
			LobbyService.SetBusy(false)
		end
	end
end
