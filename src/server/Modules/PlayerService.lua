-- PlayerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > PlayerService
-- Perfil guardado (monedas, descubrimientos, compras, cosmeticos, racha diaria, banderas, record de noches), linterna,
-- ruido, limites de frecuencia, quien esta en la partida, atrapados (espectadores), revivir y quien tiene el cuaderno.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))

local PlayerService = {}

local store = workspace:WaitForChild("Store")
local limbo = store:WaitForChild("Markers"):WaitForChild("Limbo")

local profiles = {}   -- [player] = perfil (ver newProfile)
local inMatch = {}    -- [player] = true si juega la partida actual (los demas esperan en la sala)
local spawnResolver = nil
local caught = {}     -- [player] = true
local shielded = {}   -- [player] = os.clock() hasta cuando no se le puede atrapar (recien revivido)
local lights = {}     -- [player] = {On, Battery, Max, Aim, Cone, Range}
local bookOpen = {}   -- [player] = true mientras tiene el cuaderno abierto (todos pueden a la vez)
local limits = {}     -- [player] = {[clave] = os.clock() de la ultima vez que se le dejo pasar}
local noises = {}     -- [player] = lista de ruidos cortos {Amount, Until}
local lastWrite = {}  -- [player] = os.clock() de su ultima escritura en el DataStore
local scheduled = {}  -- [player] = avisos pendientes del guardado agrupado
local batteryScale = 1 -- regla "WeakBattery" del modo infinito
local caughtCallbacks = {}
local revivedCallbacks = {}
local loadedCallbacks = {}

local DATA_VERSION = 2
local AUTOSAVE_EVERY = 60
local SAVE_EVERY = 7       -- guardado agrupado: como maximo una escritura cada tantos segundos por jugador
local MAX_RECEIPTS = 300
local REVEAL_REFUND = 50   -- "Reveal an anomaly" ya no existe: cada uno guardado se vuelve monedas
local NOISE_STILL = 1.5    -- velocidad por debajo de la cual no se hace ruido
local NOISE_RUN = 16       -- velocidad que ya hace todo el ruido

---------------------------------------------------------------------
-- Remotes (tambien estan en default.project.json; aqui se crean si faltan)
---------------------------------------------------------------------
local function remote(name)
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	local r = folder:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = folder
	end
	return r
end
PlayerService.Remote = remote

---------------------------------------------------------------------
-- Perfil guardado (DataStore)
---------------------------------------------------------------------
local dataStore = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		dataStore = result
	else
		warn("DataStore no disponible, los datos no se guardan: " .. tostring(result))
	end
end

-- Record de noches del modo infinito (para una tabla global). Si no se puede, el record queda solo en el perfil.
local nightStore = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(Config.DataStoreName .. "_Nights")
	end)
	if ok then
		nightStore = result
	else
		warn("Tabla de noches no disponible: " .. tostring(result))
	end
end

local function key(player)
	return "p_" .. player.UserId
end

local function emptyDiscovered()
	return {Customers = {}, Anomalies = {}}
end

local function defaultBoosts()
	local b = {Coins2xUntil = 0, ExtraLives = 0, FriendRevives = 0, TipsNights = 0, BatteryNights = 0,
		ParkourDay = 0} -- dia UTC del ultimo premio del parkour (es una fecha, no un contador)
	-- Un contador por consumible: un perfil viejo no los trae y empiezan en 0
	for _, item in ipairs(Config.Shop.Supplies) do
		b[item.Key] = 0
	end
	return b
end

-- Lo que lleva puesto. "Use<Id>" = si ese consumible se gasta solo al empezar la noche ("On" u "Off").
local function defaultEquipped()
	local e = {FlashColor = "Default", Hat = "None", Uniform = "None", Companion = "None", Title = "None"}
	for _, item in ipairs(Config.Shop.Supplies) do
		if item.Auto then
			e["Use" .. item.Id] = "On"
		end
	end
	return e
end

local function newProfile()
	return {
		Coins = 0,
		Pending = 0,          -- monedas ganadas o gastadas que faltan por guardar
		Loaded = false,       -- true = se leyo del DataStore y es seguro guardar
		Ready = false,        -- true = ya se puede jugar (aunque no se haya podido cargar)
		Saving = false,
		Dirty = {},           -- campos que cambiaron: Discovered, Owned, Equipped, Daily, Boosts, Flags, Receipts
		Discovered = emptyDiscovered(),
		Owned = {},           -- [idDeLaMejoraOCosmetico] = true
		Equipped = defaultEquipped(),
		DailyStreak = 0,
		LastDaily = 0,        -- numero de dia UTC del ultimo premio reclamado
		Boosts = defaultBoosts(),
		BoostsBase = defaultBoosts(), -- lo que hay en el DataStore: se guarda la diferencia, no la tabla entera
		BestNights = 0,       -- record de noches superadas en el modo infinito
		-- Seen*: temas que ya se explicaron completos (la interfaz despues usa la version corta)
		Flags = {SeenIntro = false, TutorialDone = false, SeenMrBag = false, SeenSmiler = false, SeenListener = false, SeenChores = false},
		Receipts = {},        -- [PurchaseId] = os.time()
		Passes = {},          -- [clave] = true (cache de UserOwnsGamePassAsync, lo llena MonetizationService)
		NightTips = false,    -- +10% esta noche (premio diario)
		NightBattery = false, -- bateria extra esta noche (premio diario)
		NightSupplies = {},   -- [idDeConsumible] = true: los que estan activos esta noche
	}
end

local function copyMap(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = v
	end
	return c
end

-- Rellena el perfil con lo que haya guardado; los campos que falten quedan en su valor por defecto
local function applySaved(profile, data)
	if type(data) ~= "table" then
		return
	end
	profile.Coins = math.max(0, math.floor(tonumber(data.Coins) or 0))
	local saved = type(data.Discovered) == "table" and data.Discovered or {}
	for _, kind in ipairs({"Customers", "Anomalies"}) do
		if type(saved[kind]) == "table" then
			for id, v in pairs(saved[kind]) do
				if type(id) == "string" and v == true then
					profile.Discovered[kind][id] = true
				end
			end
		end
	end
	if type(data.Owned) == "table" then
		for id, v in pairs(data.Owned) do
			if type(id) == "string" and v == true then
				profile.Owned[id] = true
			end
		end
	end
	if type(data.Equipped) == "table" then
		for slot in pairs(profile.Equipped) do
			if type(data.Equipped[slot]) == "string" then
				profile.Equipped[slot] = data.Equipped[slot]
			end
		end
	end
	profile.DailyStreak = math.clamp(math.floor(tonumber(data.DailyStreak) or 0), 0, 7)
	profile.LastDaily = math.max(0, math.floor(tonumber(data.LastDaily) or 0))
	if type(data.Boosts) == "table" then
		for k in pairs(profile.Boosts) do
			profile.Boosts[k] = math.max(0, math.floor(tonumber(data.Boosts[k]) or 0))
		end
		profile.BoostsBase = copyMap(profile.Boosts)
	end
	profile.BestNights = math.max(0, math.floor(tonumber(data.BestNights) or 0))
	if type(data.Flags) == "table" then
		for k in pairs(profile.Flags) do
			profile.Flags[k] = data.Flags[k] == true
		end
	end
	if type(data.Receipts) == "table" then
		for id, t in pairs(data.Receipts) do
			if type(id) == "string" then
				profile.Receipts[id] = tonumber(t) or 0
			end
		end
	end
end

-- Pasa los cambios del perfil a lo que ya hay guardado (solo los campos marcados como cambiados).
-- Monedas e impulsos van como diferencia: asi dos servidores (sala y partida) no se pisan.
local function mergeInto(old, profile, delta, dirty, boosts, base, receipts)
	old = if type(old) == "table" then old else {}
	old.Version = DATA_VERSION
	old.Coins = math.max(0, (tonumber(old.Coins) or 0) + delta)
	if dirty.Discovered then
		old.Discovered = if type(old.Discovered) == "table" then old.Discovered else {}
		for kind, set in pairs(profile.Discovered) do
			old.Discovered[kind] = if type(old.Discovered[kind]) == "table" then old.Discovered[kind] else {}
			for id in pairs(set) do
				old.Discovered[kind][id] = true
			end
		end
	end
	if dirty.Owned then
		old.Owned = if type(old.Owned) == "table" then old.Owned else {}
		for id in pairs(profile.Owned) do
			old.Owned[id] = true
		end
	end
	if dirty.Equipped then
		old.Equipped = copyMap(profile.Equipped)
	end
	if dirty.Daily then
		if profile.LastDaily >= (tonumber(old.LastDaily) or 0) then
			old.LastDaily = profile.LastDaily
			old.DailyStreak = profile.DailyStreak
		end
	end
	if dirty.Boosts then
		old.Boosts = if type(old.Boosts) == "table" then old.Boosts else {}
		for k, value in pairs(boosts) do
			local saved = math.max(0, tonumber(old.Boosts[k]) or 0)
			if k == "Coins2xUntil" or k == "ParkourDay" then
				old.Boosts[k] = math.max(saved, value) -- es una fecha, no un contador
			else
				old.Boosts[k] = math.max(0, saved + value - (base[k] or 0))
			end
		end
	end
	if dirty.BestNights then
		old.BestNights = math.max(tonumber(old.BestNights) or 0, profile.BestNights)
	end
	if dirty.Flags then
		old.Flags = if type(old.Flags) == "table" then old.Flags else {}
		for k, v in pairs(profile.Flags) do
			old.Flags[k] = (old.Flags[k] == true) or v
		end
	end
	if dirty.Receipts then
		old.Receipts = if type(old.Receipts) == "table" then old.Receipts else {}
		for id, t in pairs(receipts) do
			old.Receipts[id] = t
		end
		-- Se guardan solo los mas nuevos
		local count, oldestId, oldestT = 0, nil, math.huge
		for id, t in pairs(old.Receipts) do
			count += 1
			if (tonumber(t) or 0) < oldestT then
				oldestId, oldestT = id, tonumber(t) or 0
			end
		end
		while count > MAX_RECEIPTS and oldestId do
			old.Receipts[oldestId] = nil
			count -= 1
			oldestId, oldestT = nil, math.huge
			for id, t in pairs(old.Receipts) do
				if (tonumber(t) or 0) < oldestT then
					oldestId, oldestT = id, tonumber(t) or 0
				end
			end
		end
	end
	return old
end

local function retry(attempts, fn)
	local ok, result
	for i = 1, attempts do
		ok, result = pcall(fn)
		if ok then
			return true, result
		end
		if i < attempts then
			task.wait(1.5 * i + math.random())
		end
	end
	return false, result
end

-- Flags como atributos del jugador (para que el cliente los lea sin pedir nada)
local function spawnCharacter(player)
	local ok, err = pcall(player.LoadCharacter, player)
	if not ok and player.Parent then
		warn("No se pudo cargar el personaje de " .. player.Name .. ": " .. tostring(err))
	end
end

local function replicateFlags(player)
	local profile = profiles[player]
	if not profile then
		return
	end
	for k, v in pairs(profile.Flags) do
		player:SetAttribute(k, v)
	end
end

local function fireLoaded(player)
	for _, fn in ipairs(loadedCallbacks) do
		task.spawn(fn, player)
	end
end

-- Transaccion de una sola vez: borra los Reveal guardados y suma las monedas en la misma escritura.
-- Devolver nil cancela la escritura (ya no hay nada que convertir).
local function refundReveal(old)
	if type(old) ~= "table" or type(old.Boosts) ~= "table" then
		return nil
	end
	local n = math.floor(tonumber(old.Boosts.Reveal) or 0)
	if n <= 0 then
		return nil
	end
	old.Coins = math.max(0, tonumber(old.Coins) or 0) + n * REVEAL_REFUND
	old.Boosts.Reveal = nil
	return old
end

-- Si Roblox no respondio al entrar, se sigue intentando: lo guardado se suma a lo ganado mientras tanto.
local function keepLoading(player, profile)
	while player.Parent and profiles[player] == profile and not profile.Loaded do
		task.wait(20)
		local ok, data = pcall(function()
			return dataStore:GetAsync(key(player))
		end)
		if ok and player.Parent and profiles[player] == profile then
			local boosts, flags, best = copyMap(profile.Boosts), copyMap(profile.Flags), profile.BestNights
			-- Desde cero: un jugador sin datos guardados no debe sumar dos veces lo ganado
			profile.Coins, profile.Boosts, profile.BoostsBase = 0, defaultBoosts(), defaultBoosts()
			applySaved(profile, data)
			profile.Coins = math.max(0, profile.Coins + profile.Pending)
			for k, v in pairs(boosts) do
				if k == "Coins2xUntil" or k == "ParkourDay" then
					profile.Boosts[k] = math.max(profile.Boosts[k], v)
				else
					profile.Boosts[k] += v
				end
			end
			for k, v in pairs(flags) do
				profile.Flags[k] = profile.Flags[k] or v
			end
			profile.BestNights = math.max(profile.BestNights, best)
			profile.Loaded = true
			replicateFlags(player)
			player:SetAttribute("BestNights", profile.BestNights)
			PlayerService.RefreshAppearance(player)
			fireLoaded(player)
			PlayerService.SaveSoon(player)
		end
	end
end

local function loadProfile(player)
	local profile = newProfile()
	profiles[player] = profile
	if dataStore then
		local ok, data = retry(3, function()
			return dataStore:GetAsync(key(player))
		end)
		if ok then
			local reveals = if type(data) == "table" and type(data.Boosts) == "table" then math.floor(tonumber(data.Boosts.Reveal) or 0) else 0
			if reveals > 0 then
				local okRefund, updated = retry(3, function()
					return dataStore:UpdateAsync(key(player), function(old)
						local changed = refundReveal(old)
						if changed == nil then
							return nil
						end
						return changed, {player.UserId}
					end)
				end)
				if not okRefund then
					warn("No se pudieron convertir los Reveal de " .. player.Name .. ": " .. tostring(updated))
				elseif type(updated) == "table" then
					data = updated
					remote("Notify"):FireClient(player, string.format("Reveals are gone. You got %d coins back.", reveals * REVEAL_REFUND))
				end
			end
			applySaved(profile, data)
			profile.Loaded = true
		else
			warn("No se pudo cargar el perfil de " .. player.Name .. ": " .. tostring(data))
			task.spawn(keepLoading, player, profile)
		end
	end
	if not player.Parent or profiles[player] ~= profile then
		return
	end
	profile.Ready = true
	replicateFlags(player)
	player:SetAttribute("BestNights", profile.BestNights)
	player:SetAttribute("ProfileLoaded", true)
	if player.Character then
		PlayerService.RefreshAppearance(player)
	end
	fireLoaded(player)
end

-- Guarda con UpdateAsync y reintentos. Devuelve true si quedo guardado (o no habia nada que guardar).
local function flush(player)
	local profile = profiles[player]
	if not profile or not dataStore or not profile.Loaded then
		return not profile or not dataStore
	end
	local waited = 0
	while profile.Saving and waited < 20 do
		task.wait(0.25)
		waited += 0.25
	end
	if profile.Saving then
		return false
	end
	if profile.Pending == 0 and next(profile.Dirty) == nil then
		return true
	end
	profile.Saving = true
	lastWrite[player] = os.clock()
	local delta = profile.Pending
	local dirty = profile.Dirty
	local boosts = copyMap(profile.Boosts)
	-- Copia, como lo demas: un recibo que entre mientras se guarda no puede escribirse sin su entrega
	local receipts = copyMap(profile.Receipts)
	local base = copyMap(profile.BoostsBase)
	profile.Dirty = {}
	local ok, result = retry(3, function()
		return dataStore:UpdateAsync(key(player), function(old)
			-- El segundo dato marca de quien es la llave (borrado de datos a pedido)
			return mergeInto(old, profile, delta, dirty, boosts, base, receipts), {player.UserId}
		end)
	end)
	profile.Saving = false
	if ok then
		profile.Pending = profile.Pending - delta
		if dirty.Boosts and type(result) == "table" and type(result.Boosts) == "table" then
			-- Lo guardado puede traer cambios de otro servidor; encima van los hechos mientras se guardaba
			for k in pairs(profile.Boosts) do
				local merged = math.max(0, tonumber(result.Boosts[k]) or 0)
				if k == "Coins2xUntil" or k == "ParkourDay" then
					profile.Boosts[k] = math.max(merged, profile.Boosts[k])
				else
					profile.Boosts[k] = math.max(0, merged + profile.Boosts[k] - boosts[k])
				end
				profile.BoostsBase[k] = merged
			end
		end
		return true
	end
	for k in pairs(dirty) do
		profile.Dirty[k] = true
	end
	warn("No se pudo guardar el perfil de " .. player.Name .. ": " .. tostring(result))
	return false
end

-- Guardado inmediato (recibos de Robux, salida del jugador, viaje entre servidores)
function PlayerService.SaveNow(player)
	return flush(player)
end

-- Guardado agrupado: junta los cambios de los proximos segundos en una sola escritura.
-- onDone(ok) se llama cuando esa escritura termina.
function PlayerService.SaveSoon(player, onDone)
	local waiting = scheduled[player]
	if waiting then
		table.insert(waiting, onDone)
		return
	end
	waiting = {onDone}
	scheduled[player] = waiting
	local delay = math.max(0, (lastWrite[player] or -SAVE_EVERY) + SAVE_EVERY - os.clock())
	task.delay(delay, function()
		scheduled[player] = nil
		local ok = flush(player)
		for _, fn in ipairs(waiting) do
			task.spawn(fn, ok)
		end
	end)
end

function PlayerService.SaveAll()
	for _, player in ipairs(Players:GetPlayers()) do
		PlayerService.SaveSoon(player)
	end
end

-- Antes de un TeleportAsync: guarda a todos ya y espera, para que el otro servidor lea los datos nuevos.
-- Devuelve true si todos quedaron guardados.
function PlayerService.FlushForTeleport(players)
	local pending, allOk = 0, true
	for _, player in ipairs(players) do
		pending += 1
		task.spawn(function()
			if not flush(player) then
				allOk = false
			end
			pending -= 1
		end)
	end
	local started = os.clock()
	while pending > 0 and os.clock() - started < 25 do
		task.wait(0.1)
	end
	return allOk and pending == 0
end

-- Perfil de un jugador (nil si aun no existe). Quien lo cambie debe llamar MarkDirty con el campo.
function PlayerService.GetProfile(player)
	return profiles[player]
end

function PlayerService.IsReady(player)
	local profile = profiles[player]
	return profile ~= nil and profile.Ready
end

-- Se puede cambiar y guardar el perfil (cargo bien, o estamos en Studio sin acceso a la API)
function PlayerService.CanTransact(player)
	local profile = profiles[player]
	if not profile or not profile.Ready then
		return false
	end
	return profile.Loaded or game:GetService("RunService"):IsStudio()
end

function PlayerService.MarkDirty(player, field)
	local profile = profiles[player]
	if profile then
		profile.Dirty[field] = true
	end
end

-- Espera a que el perfil este listo. Devuelve el perfil o nil.
function PlayerService.WaitReady(player, timeout)
	local t = 0
	while t < (timeout or 15) do
		local profile = profiles[player]
		if profile and profile.Ready then
			return profile
		end
		if not player.Parent then
			return nil
		end
		task.wait(0.25)
		t += 0.25
	end
	return nil
end

-- fn(player) cuando el perfil de alguien queda listo
function PlayerService.OnProfileLoaded(fn)
	table.insert(loadedCallbacks, fn)
end

function PlayerService.HasPass(player, name)
	local profile = profiles[player]
	return profile ~= nil and profile.Passes[name] == true
end

function PlayerService.Owns(player, id)
	local profile = profiles[player]
	return profile ~= nil and profile.Owned[id] == true
end

-- Multiplicador de monedas: 1 + VIP (1) + impulso 2x (1) + propinas de la racha diaria (0.1) + frasco de propinas (0.1)
function PlayerService.CoinMultiplier(player)
	local profile = profiles[player]
	if not profile then
		return 1
	end
	local m = 1
	if profile.Passes.VIP then
		m += 1
	end
	if os.time() < profile.Boosts.Coins2xUntil then
		m += 1
	end
	if profile.NightTips then
		m += 0.1
	end
	if profile.Owned.TipJar then
		m += Config.Monetization.TipJar
	end
	return m
end

-- Suma monedas. Las ganancias (positivas) llevan el multiplicador salvo que raw sea true.
function PlayerService.AddCoins(player, amount, raw)
	local profile = profiles[player]
	if not profile or amount == 0 then
		return 0
	end
	if amount > 0 and not raw then
		amount = math.floor(amount * PlayerService.CoinMultiplier(player) + 0.5)
	end
	profile.Coins = math.max(0, profile.Coins + amount)
	profile.Pending = profile.Pending + amount
	return amount
end

function PlayerService.GetCoins(player)
	local profile = profiles[player]
	return profile and profile.Coins or 0
end

-- Gasta monedas del perfil. Devuelve true si alcanzaban.
function PlayerService.SpendCoins(player, amount)
	local profile = profiles[player]
	amount = math.floor(tonumber(amount) or 0)
	if not profile or amount <= 0 or profile.Coins < amount then
		return false
	end
	profile.Coins -= amount
	profile.Pending -= amount
	return true
end

-- Limite de frecuencia reutilizable: true = puede pasar (y queda anotado)
function PlayerService.Allow(player, name, seconds)
	local mine = limits[player]
	if not mine then
		mine = {}
		limits[player] = mine
	end
	local now = os.clock()
	if mine[name] and now - mine[name] < seconds then
		return false
	end
	mine[name] = now
	return true
end

-- Banderas del jugador (SeenIntro, TutorialDone, temas vistos). Solo claves que ya existen y valores booleanos.
function PlayerService.SetFlag(player, name, value)
	local profile = profiles[player]
	if not profile or profile.Flags[name] == nil or type(value) ~= "boolean" then
		return false
	end
	if profile.Flags[name] ~= value then
		profile.Flags[name] = value
		profile.Dirty.Flags = true
	end
	player:SetAttribute(name, value)
	return true
end

local PrefEvent = remote("Pref")
PrefEvent.OnServerEvent:Connect(function(player, data)
	if type(data) ~= "table" or type(data.Key) ~= "string" then
		return
	end
	local profile = profiles[player]
	-- Primero la clave (solo las que existen), despues el limite: asi no se llena la tabla con claves inventadas
	if not profile or profile.Flags[data.Key] == nil or not PlayerService.Allow(player, "Pref:" .. data.Key, 1) then
		return
	end
	PlayerService.SetFlag(player, data.Key, data.Value)
end)

---------------------------------------------------------------------
-- Record de noches (modo infinito)
---------------------------------------------------------------------
-- Anota las noches superadas. Devuelve true si es record personal.
function PlayerService.RecordNights(player, nights)
	local profile = profiles[player]
	nights = math.floor(tonumber(nights) or 0)
	if not profile or nights <= profile.BestNights then
		return false
	end
	profile.BestNights = nights
	profile.Dirty.BestNights = true
	player:SetAttribute("BestNights", nights)
	PlayerService.SaveSoon(player)
	if nightStore and profile.Loaded then
		task.spawn(function()
			local ok, err = pcall(function()
				nightStore:UpdateAsync(tostring(player.UserId), function(old)
					return math.max(tonumber(old) or 0, nights)
				end)
			end)
			if not ok then
				warn("No se pudo anotar el record de " .. player.Name .. ": " .. tostring(err))
			end
		end)
	end
	return true
end

function PlayerService.BestNights()
	local t = {}
	for player, profile in pairs(profiles) do
		t[tostring(player.UserId)] = profile.BestNights
	end
	return t
end

-- Marca a un vecino ("Customers") o una anomalia ("Anomalies") como vista. Devuelve true si era nueva.
function PlayerService.Discover(player, kind, id)
	local profile = profiles[player]
	if not profile or type(id) ~= "string" then
		return false
	end
	local set = profile.Discovered[kind]
	if not set or set[id] then
		return false
	end
	set[id] = true
	profile.Dirty.Discovered = true
	return true
end

function PlayerService.DiscoveredState()
	local t = {}
	for player, profile in pairs(profiles) do
		t[tostring(player.UserId)] = profile.Discovered
	end
	return t
end

function PlayerService.Bank()
	local t = {}
	for player, profile in pairs(profiles) do
		t[tostring(player.UserId)] = profile.Coins
	end
	return t
end


---------------------------------------------------------------------
-- Linterna
---------------------------------------------------------------------
local function rootOf(player)
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Linterna de verdad en la mano derecha: cuerpo, cabeza, lente, foco fuerte y un haz que todos ven.
-- Mientras esta prendida el brazo derecho se levanta hacia el frente.
local function handOf(char)
	return char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
end

-- El brazo se levanta con la animacion de sostener algo (la de Roblox): sirve con las articulaciones viejas (Motor6D)
-- y con las nuevas (AnimationConstraint). Solo mueve el brazo derecho.
local HOLD_R15, HOLD_R6 = "rbxassetid://507768375", "rbxassetid://182393478"
local holdTracks = setmetatable({}, {__mode = "k"}) -- [personaje] = pista

local function raiseArm(char, on)
	local track = holdTracks[char]
	if not on then
		if track then
			track:Stop(0.15)
			track:Destroy()
			holdTracks[char] = nil
		end
		return
	end
	if track then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not animator then
		warn("Linterna: " .. char.Name .. " no tiene Animator, el brazo no se levanta")
		return
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = if hum.RigType == Enum.HumanoidRigType.R15 then HOLD_R15 else HOLD_R6
	track = animator:LoadAnimation(anim)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = true
	track:Play(0.15)
	holdTracks[char] = track
end

local function buildFlashlight(char, hand, look)
	look = look or {Color = Color3.fromRGB(255, 244, 214), Wide = 1}
	local model = Instance.new("Model")
	model.Name = "Flashlight"
	-- El cuerpo de la linterna sigue al brazo (el -Y de la mano); la luz va aparte (Emitter, mas abajo)
	local tipOffset = if hand.Name == "RightHand" then CFrame.new(0, -0.2, -0.05) else CFrame.new(0, -0.9, -0.05)
	local grip = hand.CFrame * tipOffset * CFrame.Angles(-math.pi / 2, 0, 0)

	local function piece(name, size, color, material, offset, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = material
		p.Shape = shape or Enum.PartType.Block
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p.CFrame = grip * offset
		p.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hand
		weld.Part1 = p
		weld.Parent = p
		return p
	end

	local along = CFrame.Angles(0, math.pi / 2, 0) -- los cilindros van a lo largo de -Z
	piece("Body", Vector3.new(0.95, 0.26, 0.26), Color3.fromRGB(25, 25, 28), Enum.Material.Metal, CFrame.new(0, 0, -0.15) * along, Enum.PartType.Cylinder)
	piece("Grip", Vector3.new(0.5, 0.29, 0.29), Color3.fromRGB(45, 45, 48), Enum.Material.Rubber, CFrame.new(0, 0, 0.05) * along, Enum.PartType.Cylinder)
	piece("Head", Vector3.new(0.32, 0.4, 0.4), Color3.fromRGB(60, 60, 64), Enum.Material.Metal, CFrame.new(0, 0, -0.75) * along, Enum.PartType.Cylinder)
	piece("Lens", Vector3.new(0.04, 0.34, 0.34), look.Color, Enum.Material.Neon, CFrame.new(0, 0, -0.92) * along, Enum.PartType.Cylinder)
	piece("Switch", Vector3.new(0.08, 0.06, 0.14), Color3.fromRGB(150, 40, 35), Enum.Material.SmoothPlastic, CFrame.new(0, 0.14, -0.2))
	-- La luz no cuelga de la mano: va pegada al cuerpo mirando al frente, asi nunca apunta al piso aunque el brazo baje.
	-- FlashlightController la lleva a la punta de la linterna y la inclina hacia donde mira cada quien.
	local root = char:FindFirstChild("HumanoidRootPart") or hand
	local emitter = Instance.new("Part")
	emitter.Name = "Emitter"
	emitter.Size = Vector3.new(0.1, 0.1, 0.1)
	emitter.Transparency = 1
	emitter.CanCollide, emitter.CanQuery, emitter.CanTouch = false, false, false
	emitter.Massless = true
	emitter.CastShadow = false
	emitter.CFrame = root.CFrame * CFrame.new(0.9, 0.5, -2.2)
	emitter.Parent = model
	local aimWeld = Instance.new("Weld")
	aimWeld.Name = "Aim"
	aimWeld.Part0 = root
	aimWeld.Part1 = emitter
	aimWeld.C0 = CFrame.new(0.9, 0.5, -2.2)
	aimWeld.Parent = emitter
	if look.Rainbow then
		model:SetAttribute("Rainbow", true)
	end

	local spot = Instance.new("SpotLight")
	spot.Name = "Beam"
	spot.Face = Enum.NormalId.Front
	spot.Brightness = 8
	spot.Range = math.max(40, Config.Flashlight.Range + (look.Wide > 1 and 6 or 0))
	spot.Angle = math.min(80, 40 * look.Wide)
	spot.Color = look.Color
	spot.Shadows = true
	spot.Parent = emitter

	local glow = Instance.new("PointLight")
	glow.Range = 3
	glow.Brightness = 1.2
	glow.Color = look.Color
	glow.Parent = emitter

	-- Haz visible: una franja de luz que se abre y se desvanece
	local a0 = Instance.new("Attachment")
	a0.Parent = emitter
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, 0, -14)
	a1.Parent = emitter
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Width0 = 0.35
	beam.Width1 = 6 * look.Wide
	beam.FaceCamera = true
	beam.Segments = 12
	-- Bordes que se desvanecen: sin esto se veia un triangulo plano de luz
	beam.Texture = "rbxassetid://127842324129984"
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.TextureLength = 1
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Brightness = 1.2
	beam.Color = ColorSequence.new(look.Color)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(0.6, 0.86),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Parent = emitter

	model.Parent = char
	return model
end

local function setBeam(player, on)
	local char = player.Character
	if not char then
		return
	end
	local existing = char:FindFirstChild("Flashlight")
	if on then
		local hand = handOf(char)
		if not hand then
			return
		end
		raiseArm(char, true)
		if not existing then
			buildFlashlight(char, hand, PlayerService.FlashlightLook(player))
		end
	else
		if existing then
			existing:Destroy()
		end
		raiseArm(char, false)
	end
end

local function clickSound(player)
	local char = player.Character
	local at = char and (handOf(char) or char:FindFirstChild("HumanoidRootPart"))
	if at then
		Sounds.Play("FlashClick", at)
	end
end

-- Bateria, ancho del cono y alcance segun mejoras (monedas), Pro Flashlight y premios diarios
function PlayerService.FlashlightStats(player)
	local profile = profiles[player]
	local base = Config.Flashlight
	local battery, cone, range = base.Battery, base.Cone, base.Range
	if profile then
		local bonus = 0
		for _, up in ipairs(Config.Shop.BatteryUpgrades) do
			if profile.Owned[up.Id] then
				bonus += up.Bonus
			end
		end
		if profile.Passes.ProFlashlight then
			bonus += Config.Monetization.ProFlashlight.BatteryBonus
			cone = cone - Config.Monetization.ProFlashlight.ConeWider
			range = range + Config.Monetization.ProFlashlight.RangeBonus
		end
		if profile.NightBattery then
			bonus += Config.Monetization.DailyBatteryBonus
		end
		if profile.NightSupplies.SupplyBattery then
			bonus += Config.Monetization.Supplies.BatteryBonus
		end
		battery = battery * (1 + bonus)
	end
	return {Battery = battery * batteryScale, Cone = cone, Range = range}
end

-- Color y ancho del haz para dibujar la linterna
function PlayerService.FlashlightLook(player)
	local profile = profiles[player]
	local color = Color3.fromRGB(255, 244, 214)
	local wide, rainbow = 1, false
	if profile then
		local chosen = profile.Equipped.FlashColor
		local item = chosen ~= "Default" and Config.Shop.Items[chosen] or nil
		if item and item.Color and (not item.Pass or profile.Passes[item.Pass]) then
			color = item.Color
			rainbow = item.Rainbow == true
		elseif chosen == "Default" and profile.Passes.VIP then
			color = Config.Monetization.VipFlashColor
		end
		if profile.Passes.ProFlashlight then
			wide = 1.35
		end
	end
	return {Color = color, Wide = wide, Rainbow = rainbow}
end

local function freshLight(player)
	local stats = PlayerService.FlashlightStats(player)
	return {On = false, Battery = stats.Battery, Max = stats.Battery, Aim = nil, Cone = stats.Cone, Range = stats.Range}
end

-- Cambia cuanto dura la bateria (1 = normal). Sirve antes o despues de ResetFlashlights.
function PlayerService.SetBatteryScale(k)
	batteryScale = math.clamp(tonumber(k) or 1, 0.1, 3)
	for player, l in pairs(lights) do
		local max = PlayerService.FlashlightStats(player).Battery
		if l.Max and l.Max > 0 then
			l.Battery = l.Battery / l.Max * max
		end
		l.Max = max
	end
end

---------------------------------------------------------------------
-- Consumibles activos esta noche (los enciende MonetizationService)
---------------------------------------------------------------------
function PlayerService.UsingSupply(player, id)
	local profile = profiles[player]
	return profile ~= nil and profile.NightSupplies[id] == true
end

-- Velocidad al caminar: la normal del juego, o un poco mas con cafe
local function applySpeed(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		local k = if PlayerService.UsingSupply(player, "SupplyCoffee") then Config.Monetization.Supplies.CoffeeSpeed else 1
		hum.WalkSpeed = StarterPlayer.CharacterWalkSpeed * k
	end
end

-- active: {[idDeConsumible] = true}. Tabla vacia = se acabo la noche.
-- Premio del parkour: una vez por dia (UTC), guardado en el perfil. Devuelve lo que se pago (0 si ya lo cobro hoy).
function PlayerService.ClaimParkour(player, amount)
	local profile = profiles[player]
	local today = os.time() // 86400
	if not profile or not PlayerService.CanTransact(player) or profile.Boosts.ParkourDay >= today then
		return 0
	end
	profile.Boosts.ParkourDay = today
	profile.Dirty.Boosts = true
	local paid = PlayerService.AddCoins(player, amount, true) or 0
	PlayerService.SaveSoon(player)
	return paid
end

function PlayerService.SetNightSupplies(player, active)
	local profile = profiles[player]
	if profile then
		profile.NightSupplies = active
		applySpeed(player)
	end
end

---------------------------------------------------------------------
-- Ruido (Creaky Carla caza por el oido)
---------------------------------------------------------------------
-- Ruido corto: amount de 0 a 1 durante unos segundos (linterna, agarrar cosas)
function PlayerService.AddNoise(player, amount, seconds)
	local list = noises[player]
	if not list then
		list = {}
		noises[player] = list
	end
	local now = os.clock()
	for i = #list, 1, -1 do
		if now >= list[i].Until then
			table.remove(list, i)
		end
	end
	table.insert(list, {Amount = math.clamp(tonumber(amount) or 0, 0, 1), Until = now + (tonumber(seconds) or 0.5)})
end

-- Ruido que hace ahora, de 0 a 1: la velocidad horizontal o el ruido corto mas fuerte
function PlayerService.NoiseOf(player)
	local root = rootOf(player)
	if not root or caught[player] then
		return 0
	end
	local v = root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local noise = math.clamp((speed - NOISE_STILL) / (NOISE_RUN - NOISE_STILL), 0, 1)
	if PlayerService.UsingSupply(player, "SupplySlippers") then
		noise *= Config.Monetization.Supplies.SlippersNoise
	end
	local now = os.clock()
	for _, n in ipairs(noises[player] or {}) do
		if now < n.Until then
			noise = math.max(noise, n.Amount)
		end
	end
	return noise
end

function PlayerService.ResetFlashlights()
	for _, player in ipairs(Players:GetPlayers()) do
		lights[player] = freshLight(player)
		setBeam(player, false)
	end
end

function PlayerService.ToggleFlashlight(player)
	local l = lights[player]
	if not l or caught[player] then
		return
	end
	local was = l.On
	if l.On then
		l.On = false
	elseif l.Battery > 0 then
		l.On = true
	end
	setBeam(player, l.On)
	if l.On ~= was or l.Battery <= 0 then
		clickSound(player)
		PlayerService.AddNoise(player, 0.45, 0.6)
	end
end

function PlayerService.SetAim(player, v)
	local l = lights[player]
	if not l or typeof(v) ~= "Vector3" then
		return
	end
	local flat = Vector3.new(v.X, 0, v.Z)
	if flat.Magnitude > 0.01 and flat.Magnitude == flat.Magnitude then
		l.Aim = flat.Unit
		-- La inclinacion la leen los demas clientes para dibujar la luz de este jugador
		local char = player.Character
		local pitch = math.clamp(math.asin(math.clamp(v.Unit.Y, -1, 1)), -1.2, 1.2)
		if char and math.abs((char:GetAttribute("AimPitch") or 9) - pitch) > 0.03 then
			char:SetAttribute("AimPitch", pitch)
		end
	end
end

-- Gasta bateria. Se llama en cada vuelta del bucle de la noche.
function PlayerService.DrainFlashlights(dt)
	for player, l in pairs(lights) do
		if l.On then
			l.Battery = math.max(0, l.Battery - dt)
			if l.Battery <= 0 then
				l.On = false
				setBeam(player, false)
				clickSound(player)
			end
		end
	end
end

-- Lista de linternas encendidas: {Position, Aim}
function PlayerService.LitFlashlights()
	local list = {}
	for player, l in pairs(lights) do
		local root = rootOf(player)
		if l.On and root and not caught[player] then
			local look = root.CFrame.LookVector
			table.insert(list, {
				Player = player,
				Position = root.Position,
				Aim = l.Aim or Vector3.new(look.X, 0, look.Z).Unit,
				Facing = Vector3.new(look.X, 0, look.Z).Unit,
				Cone = l.Cone or Config.Flashlight.Cone,
				Range = l.Range or Config.Flashlight.Range,
			})
		end
	end
	return list
end

function PlayerService.LightState()
	local battery, on = {}, {}
	for player, l in pairs(lights) do
		battery[tostring(player.UserId)] = math.floor(l.Battery / (l.Max or Config.Flashlight.Battery) * 100)
		on[tostring(player.UserId)] = l.On
	end
	return battery, on
end

---------------------------------------------------------------------
-- Atrapados y espectadores
---------------------------------------------------------------------
function PlayerService.IsCaught(player)
	return caught[player] == true
end

function PlayerService.Alive()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local root = rootOf(player)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if inMatch[player] and not caught[player] and root and hum and hum.Health > 0 then
			table.insert(list, {Player = player, Root = root})
		end
	end
	return list
end

-- fn(player) cuando alguien queda atrapado (aqui se ofrece la vida extra)
function PlayerService.OnCaught(fn)
	table.insert(caughtCallbacks, fn)
end

-- fn(player) cuando alguien revive a media noche (vida extra o un amigo)
function PlayerService.OnRevived(fn)
	table.insert(revivedCallbacks, fn)
end

-- Alarga la proteccion de quien acaba de revivir
function PlayerService.Shield(player, seconds)
	shielded[player] = math.max(shielded[player] or 0, os.clock() + seconds)
end

-- Atrapa al jugador. Devuelve false si ya estaba atrapado o si acaba de revivir y aun esta protegido.
function PlayerService.Catch(player)
	if caught[player] then
		return false
	end
	if shielded[player] and os.clock() < shielded[player] then
		return false
	end
	caught[player] = true
	if lights[player] then
		lights[player].On = false
	end
	setBeam(player, false)
	bookOpen[player] = nil
	local root = rootOf(player)
	if root then
		root.Anchored = true
		root.CFrame = limbo.CFrame
	end
	for _, fn in ipairs(caughtCallbacks) do
		task.spawn(fn, player)
	end
	return true
end

-- Lugar seguro donde reaparece quien revive: el SpawnLocation de la tienda (o el marcador CustomerSpot)
local function safeSpot()
	local spawn = store:FindFirstChild("Spawn")
	if spawn and spawn:IsA("BasePart") then
		return spawn.CFrame * CFrame.new(0, 3.5, 0)
	end
	local markers = store:FindFirstChild("Markers")
	local spot = markers and (markers:FindFirstChild("SpawnSafe") or markers:FindFirstChild("CustomerSpot"))
	if spot and spot:IsA("BasePart") then
		return spot.CFrame * CFrame.new(0, 4, 0)
	end
	return nil
end

-- Saca a un jugador atrapado del limbo y lo pone en un lugar seguro de la tienda, con unos segundos de proteccion.
function PlayerService.Revive(player)
	if not caught[player] or not player.Parent then
		return false
	end
	caught[player] = nil
	shielded[player] = os.clock() + (Config.Monetization.ReviveShield or 5)
	local char = player.Character
	local root = rootOf(player)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and hum and hum.Health > 0 then
		root.Anchored = false
		local cf = safeSpot()
		if cf then
			char:PivotTo(cf)
		end
		root.AssemblyLinearVelocity = Vector3.zero
	else
		-- Sin personaje vivo: se vuelve a cargar y el resolvedor lo pone en la tienda
		spawnCharacter(player)
	end
	for _, fn in ipairs(revivedCallbacks) do
		task.spawn(fn, player)
	end
	return true
end

function PlayerService.CaughtState()
	local t = {}
	for player in pairs(caught) do
		t[tostring(player.UserId)] = true
	end
	return t
end

function PlayerService.ReviveAll()
	for player in pairs(caught) do
		caught[player] = nil
		if player.Parent then
			spawnCharacter(player)
		end
	end
	shielded = {}
end

---------------------------------------------------------------------
-- El cuaderno: todos pueden tenerlo abierto a la vez
---------------------------------------------------------------------
-- Devuelve true si quedo abierto para este jugador (un atrapado no puede)
function PlayerService.SetBook(player, open)
	local now = open == true and not caught[player] and player.Parent ~= nil
	bookOpen[player] = now or nil
	return now
end

function PlayerService.BookState()
	local t = {}
	for player in pairs(bookOpen) do
		t[tostring(player.UserId)] = true
	end
	return t
end

function PlayerService.CloseBooks()
	table.clear(bookOpen)
end

---------------------------------------------------------------------
-- Partida y lugar donde aparece cada uno
---------------------------------------------------------------------
function PlayerService.SetInMatch(player, on)
	inMatch[player] = if on then true else nil
end

function PlayerService.InMatch(player)
	return inMatch[player] == true
end

function PlayerService.MatchPlayers()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if inMatch[player] then
			table.insert(list, player)
		end
	end
	return list
end

function PlayerService.ClearMatch()
	inMatch = {}
end

-- fn(player) -> CFrame o nil (nil = SpawnLocation de la tienda)
function PlayerService.SetSpawnResolver(fn)
	spawnResolver = fn
end

-- Vuelve a cargar al personaje para que aparezca donde le toca (tienda o sala)
function PlayerService.Respawn(player)
	if player.Parent then
		caught[player] = nil
		spawnCharacter(player)
	end
end

---------------------------------------------------------------------
-- Cosmeticos: gorra, uniforme, titulo y etiqueta VIP (la mascota companera la mueve MonetizationService)
-- Las prendas son modelos de ReplicatedStorage.Assets.Wear (MeshPart mirando hacia -Z), escaladas al cuerpo de cada
-- avatar y soldadas. Las gorras comparten el modelo "Cap" y se tinen con el color del articulo.
---------------------------------------------------------------------
local function wearModel(name)
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Wear")
	local source = folder and folder:FindFirstChild(name)
	if not source then
		warn("[PlayerService] falta el modelo Assets.Wear." .. name)
		return nil
	end
	return source:Clone()
end

local function wear(char, base, part, name, size, cf)
	part.Name = name
	part.Size = size
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CFrame = cf
	local w = Instance.new("WeldConstraint")
	w.Part0 = base
	w.Part1 = part
	w.Parent = part
	part.Parent = char
end

-- El avatar trae sombrero o ropa por capas: el sombrero se esconde bajo la gorra y el chaleco se hace mas holgado
local function hideHats(char, hide)
	for _, a in ipairs(char:GetChildren()) do
		if a:IsA("Accessory") and a.AccessoryType == Enum.AccessoryType.Hat then
			local handle = a:FindFirstChild("Handle")
			if handle and hide and handle.Transparency < 1 then
				handle:SetAttribute("UnderCap", handle.Transparency)
				handle.Transparency = 1
			elseif handle and not hide and handle:GetAttribute("UnderCap") then
				handle.Transparency = handle:GetAttribute("UnderCap")
				handle:SetAttribute("UnderCap", nil)
			end
		end
	end
end

local THICK_CLOTHES = {
	[Enum.AccessoryType.Jacket] = 0.34, [Enum.AccessoryType.Sweater] = 0.3, [Enum.AccessoryType.Shirt] = 0.18,
	[Enum.AccessoryType.TShirt] = 0.14, [Enum.AccessoryType.DressSkirt] = 0.12,
}
local function clothesThickness(char)
	local most = 0
	for _, a in ipairs(char:GetChildren()) do
		if a:IsA("Accessory") and a:FindFirstChildWhichIsA("WrapLayer", true) then
			most = math.max(most, THICK_CLOTHES[a.AccessoryType] or 0)
		end
	end
	return most
end

local debugWear = {} -- [player] = {[slot] = id}: solo para probar en Studio

-- El articulo que lleva puesto en ese espacio (o nil). Cuenta lo que se prueba con DebugWear.
function PlayerService.Worn(player, slot)
	local profile = profiles[player]
	if not profile then
		return nil
	end
	local trying = debugWear[player] and rawget(debugWear[player], slot)
	local item = Config.Shop.Items[trying or profile.Equipped[slot]]
	if item and item.Slot == slot and (trying or profile.Owned[item.Id]) then
		return item
	end
	return nil
end

-- Letrero sobre la cabeza: una placa con el titulo y, encima, la etiqueta VIP. Van en un solo cartel para no encimarse.
local PLATE_FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local BRASS = Color3.fromRGB(226, 188, 104)
local function plate(parent, text, size, color, order)
	local back = Instance.new("Frame")
	back.Name = "Plate"
	back.AutomaticSize = Enum.AutomaticSize.XY
	back.LayoutOrder = order
	back.BackgroundColor3 = Color3.new(1, 1, 1)
	back.BorderSizePixel = 0
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.12), color:Lerp(Color3.new(), 0.35))
	shade.Parent = back
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	pad.Parent = back
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = back
	local edge = Instance.new("UIStroke")
	edge.Color = BRASS
	edge.Thickness = 1.5
	edge.Parent = back
	local label = Instance.new("TextLabel")
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, size + 9)
	label.BackgroundTransparency = 1
	label.FontFace = PLATE_FONT
	label.TextSize = size
	label.TextColor3 = Color3.fromRGB(255, 240, 206)
	label.Text = text
	label.Parent = back
	back.Parent = parent
end

local function headTag(char, head, vip, title)
	local tag = Instance.new("BillboardGui")
	tag.Name = "HeadTag"
	tag.Size = UDim2.fromOffset(260, 54)
	tag.StudsOffset = Vector3.new(0, 2.1, 0)
	tag.SizeOffset = Vector2.new(0, 0.5) -- crece hacia arriba: nunca baja sobre el nombre
	tag.AlwaysOnTop = false
	tag.MaxDistance = 60
	tag.Adornee = head
	local list = Instance.new("UIListLayout")
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = tag
	if vip then
		plate(tag, "VIP", 13, Color3.fromRGB(150, 108, 28), 1)
	end
	if title then
		plate(tag, title.Name, 15, title.Color, 2)
	end
	tag.Parent = char
end

local function applyCosmetics(player, char)
	local profile = profiles[player]
	if not profile then
		return
	end
	local trying = debugWear[player]
	if trying then
		-- Copia: lo que se prueba nunca toca el perfil guardado
		profile = {Equipped = setmetatable(trying, {__index = profile.Equipped}), Passes = profile.Passes,
			Owned = setmetatable({}, {__index = function() return true end})}
	end
	-- Primero se espera y despues se quita y se pone de un tiron: dos llamadas seguidas no dejan letreros ni gorras dobles
	local turn = (char:GetAttribute("CosmeticTurn") or 0) + 1
	char:SetAttribute("CosmeticTurn", turn)
	local head = char:WaitForChild("Head", 5)
	local humanoid = char:WaitForChild("Humanoid", 5)
	local r6 = humanoid ~= nil and humanoid.RigType == Enum.HumanoidRigType.R6
	local torso = char:WaitForChild(if r6 then "Torso" else "UpperTorso", 3)
	if char:GetAttribute("CosmeticTurn") ~= turn then
		return
	end
	for _, old in ipairs(char:GetChildren()) do
		if old.Name == "CosmeticCap" or old.Name == "CosmeticUniform" or old.Name == "HeadTag" then
			old:Destroy()
		end
	end
	local hat = Config.Shop.Items[profile.Equipped.Hat]
	local wearsCap = head ~= nil and hat ~= nil and hat.Slot == "Hat" and profile.Owned[hat.Id] == true
	local cap = if wearsCap then wearModel("Cap") else nil
	hideHats(char, cap ~= nil)
	do
		if cap then
			local tint = cap:FindFirstChildOfClass("SurfaceAppearance")
			if tint then
				tint.Color = hat.Color
			end
			-- Mas ancha que la cabeza para que el pelo quede adentro; la visera sale hacia el frente
			local natural = cap.Size
			local k = head.Size.X * 1.2 / natural.X
			local size = natural * k
			local top = head.Size.Y / 2
			wear(char, head, cap, "CosmeticCap", size, head.CFrame * CFrame.new(0, top + size.Y * 0.08, -(size.Z - head.Size.Z * 1.16) / 2))
		end
	end
	local uniform = Config.Shop.Items[profile.Equipped.Uniform]
	if torso and uniform and uniform.Slot == "Uniform" and profile.Owned[uniform.Id] then
		local vest = wearModel(uniform.Id)
		if vest then
			local lower = char:FindFirstChild("LowerTorso")
			local drop = if lower then lower.Size.Y * 0.55 else 0 -- el borde llega a la cintura
			local thick = clothesThickness(char)
			local height = torso.Size.Y + drop + 0.12
			-- Hasta donde empiezan los brazos: hay torsos con forma cuya medida es mas angosta que los hombros
			local shoulder = torso:FindFirstChild("LeftShoulderRigAttachment")
			local width = math.max(torso.Size.X, if shoulder then math.abs(shoulder.Position.X) * 2 else 0)
			wear(char, torso, vest, "CosmeticUniform",
				Vector3.new(width + 0.42 + thick, height, torso.Size.Z + 0.58 + thick),
				torso.CFrame * CFrame.new(0, (0.12 - drop) / 2, 0))
		end
	end
	local title = PlayerService.Worn(player, "Title")
	if head and (profile.Passes.VIP or title) then
		headTag(char, head, profile.Passes.VIP == true, title)
	end
end

function PlayerService.DebugWear(player, itemId)
	local item = itemId and Config.Shop.Items[itemId]
	if item and item.Slot then
		debugWear[player] = debugWear[player] or {}
		debugWear[player][item.Slot] = itemId
	else
		debugWear[player] = nil
	end
	PlayerService.RefreshAppearance(player)
end

-- Lo llama MonetizationService despues de comprar o equipar algo
function PlayerService.RefreshAppearance(player)
	local char = player.Character
	if char then
		task.spawn(applyCosmetics, player, char)
		if lights[player] and lights[player].On then
			setBeam(player, false)
			setBeam(player, true)
		end
	end
end

---------------------------------------------------------------------
-- Entrada y salida de jugadores
---------------------------------------------------------------------
Players.CharacterAutoLoads = false

local function onPlayerAdded(player)
	task.spawn(loadProfile, player)
	lights[player] = freshLight(player)
	player.CharacterAppearanceLoaded:Connect(function(char)
		applyCosmetics(player, char)
	end)
	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid")
		task.spawn(applyCosmetics, player, char)
		-- El avatar llega en dos tiempos: el cuerpo definitivo puede reemplazar al torso y la ropa se pierde. Se revisa unos
		-- segundos (CharacterAppearanceLoaded, abajo, no siempre llega despues del ultimo cambio).
		task.spawn(function()
			for _ = 1, 8 do
				task.wait(1)
				if player.Character ~= char or not char.Parent then
					return
				end
				if (PlayerService.Worn(player, "Uniform") and not char:FindFirstChild("CosmeticUniform"))
					or (PlayerService.Worn(player, "Hat") and not char:FindFirstChild("CosmeticCap")) then
					applyCosmetics(player, char)
				end
			end
		end)
		applySpeed(player)
		if spawnResolver then
			local cf = spawnResolver(player)
			if cf then
				task.defer(function()
					if char.Parent and char:WaitForChild("HumanoidRootPart", 5) then
						char:PivotTo(cf)
					end
				end)
			end
		end
		-- Si revive con la linterna prendida, se la vuelve a dar
		task.spawn(function()
			if char:WaitForChild("RightHand", 3) or char:FindFirstChild("Right Arm") then
				local l = lights[player]
				if l and l.On and player.Character == char then
					setBeam(player, true)
				end
			end
		end)
		hum.Died:Connect(function()
			task.wait(3)
			if player.Parent and not caught[player] then
				spawnCharacter(player)
			end
		end)
	end)
	spawnCharacter(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

-- Autoguardado
task.spawn(function()
	while true do
		task.wait(AUTOSAVE_EVERY)
		PlayerService.SaveAll()
	end
end)

-- Guardados de quien ya se fue: el servidor no se cierra hasta que terminen
local leaving = 0

Players.PlayerRemoving:Connect(function(player)
	bookOpen[player] = nil
	debugWear[player] = nil
	leaving += 1
	local ok, saved = pcall(flush, player)
	if not (ok and saved) then
		pcall(flush, player)
	end
	leaving -= 1
	profiles[player] = nil
	inMatch[player] = nil
	caught[player] = nil
	shielded[player] = nil
	lights[player] = nil
	limits[player] = nil
	noises[player] = nil
	lastWrite[player] = nil
end)

game:BindToClose(function()
	-- Todos a la vez, para no pasarse del tiempo que da Roblox al cerrar
	PlayerService.FlushForTeleport(Players:GetPlayers())
	local started = os.clock()
	while leaving > 0 and os.clock() - started < 25 do
		task.wait(0.1)
	end
end)

return PlayerService
