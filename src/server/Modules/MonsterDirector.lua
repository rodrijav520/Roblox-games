-- MonsterDirector (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > MonsterDirector
-- Decide que monstruo viene cuando hay un castigo (vender a un Copycat o juntar anomalias), ajusta cuanto dura y cuan
-- rapido va cada uno, y lleva la cuenta de cuales estan en la tienda. Los nombres visibles estan en Config.Monsters.
--   Kinds: "MrBag" (Tall Tomas), "Smiler" (Peekaboo Pete), "Listener" (Creaky Carla).
--   Rapido:   noches 1 y 2 Tomas; noche 3 Pete; noche 4 cualquiera de los tres; noche 5 los tres en orden al azar sin
--             repetir. Nunca dos a la vez.
--   Infinito: noches 1 y 2 Tomas; desde la 3 los tres (sin repetir hasta que salgan todos). Desde la noche 6, con 2 o
--             mas jugadores, un segundo castigo puede traer a otro mientras el primero sigue adentro (maximo dos).
-- Todos entran y salen con animacion (ver MonsterNav) y se van solos si termina la noche (ShouldStop) o si no queda
-- nadie vivo. Sweep() borra cualquier modelo de monstruo que haya quedado perdido.
-- Sin injusticias: cada monstruo da 2 s al entrar, y nadie queda atrapado 1.5 s despues de que se abre una puerta a
-- su lado.

local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local GameRandom = require(Modules:WaitForChild("GameRandom"))
local MrBagService = require(Modules:WaitForChild("MrBagService"))
local SmilerService = require(Modules:WaitForChild("SmilerService"))
local ListenerService = require(Modules:WaitForChild("ListenerService"))

local MonsterDirector = {}

local KINDS = {"MrBag", "Smiler", "Listener"}
local DEFAULT_DURATION = 18
local DOOR_SAFE = 1.5         -- segundos sin atrapar a quien esta junto a una puerta recien abierta
local DOOR_REACH = 10

local active = {}    -- [kind] = true
local order = {}     -- kinds activos, el ultimo en llegar va al final
local stopFlags = {} -- [kind] = true para que se vaya
local bag = {}       -- kinds que faltan por salir antes de repetir
local bagSeed = nil

---------------------------------------------------------------------
-- Cuanto dura y que tan rapido va cada uno. base = opts.Duration (segun noche y jugadores, ver Config.Difficulty)
---------------------------------------------------------------------
local RUNNERS = {
	MrBag = {
		Service = MrBagService,
		Duration = function(base)
			return base
		end,
		Speed = function(opts)
			return opts.Speed or 10
		end,
	},
	Smiler = {
		Service = SmilerService,
		-- Se mueve a ratos, asi que necesita mas tiempo; con tope para que no se haga eterno
		Duration = function(base, night)
			return math.min(base * 2.2, if night <= 3 then 75 else 95)
		end,
		Speed = function(opts)
			return SmilerService.SpeedFor(opts.Night, opts.Mode)
		end,
	},
	Listener = {
		Service = ListenerService,
		-- Se le puede esperar quieto, asi que dura algo mas que una persecucion
		Duration = function(base)
			return math.clamp(base * 1.8, 25, 60)
		end,
		Speed = function(opts)
			return ListenerService.SpeedFor(opts.Night, opts.Mode)
		end,
	},
}

---------------------------------------------------------------------
-- Puertas recien abiertas
---------------------------------------------------------------------
local openedAt = {}  -- [cuarto] = cuando se abrio
local watched = setmetatable({}, {__mode = "k"})

local function watchDoors()
	local store = workspace:FindFirstChild("Store")
	local rooms = store and store:FindFirstChild("Rooms")
	for _, room in ipairs(if rooms then rooms:GetChildren() else {}) do
		local door = room:FindFirstChild("Door")
		if door and not watched[door] then
			watched[door] = true
			door:GetAttributeChangedSignal("Open"):Connect(function()
				if door:GetAttribute("Open") then
					openedAt[room.Name] = os.clock()
				end
			end)
		end
	end
end

local function justOpenedDoor(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	for room, t in pairs(openedAt) do
		if os.clock() - t < DOOR_SAFE then
			local door = StoreService.DoorPoint(room)
			if StoreService.RegionOf(root.Position) == room or (door and (door - root.Position).Magnitude < DOOR_REACH) then
				return true
			end
		end
	end
	return false
end

---------------------------------------------------------------------
-- Estado
---------------------------------------------------------------------
-- Borra los modelos de persecucion que hayan quedado en el workspace cuando no hay ningun monstruo activo
-- (los servicios ya limpian al irse; esto es un seguro por si algo fallo a medias)
local function sweep()
	if next(active) ~= nil then
		return 0
	end
	local n = 0
	for _, d in ipairs(workspace:GetChildren()) do
		if d:IsA("Model") and d:GetAttribute("MonsterRun") == true then
			d:Destroy()
			n += 1
		end
	end
	return n
end

function MonsterDirector.IsActive(kind)
	return active[kind] == true
end

function MonsterDirector.Sweep()
	return sweep()
end

function MonsterDirector.Any()
	return next(active) ~= nil
end

-- El monstruo que la interfaz debe mostrar (el ultimo que llego) y que hacer contra el
function MonsterDirector.Current()
	local kind = order[#order]
	if kind then
		return kind, Config.Monsters[kind].Hint
	end
	return nil, nil
end

-- Hace que se vaya (camina a la salida)
function MonsterDirector.Dismiss(kind)
	if active[kind] then
		stopFlags[kind] = true
	end
end

function MonsterDirector.DismissAll()
	for kind in pairs(active) do
		stopFlags[kind] = true
	end
end

---------------------------------------------------------------------
-- Quien viene
---------------------------------------------------------------------
-- El siguiente de la bolsa que no este ya adentro. La bolsa se llena otra vez cuando no queda ninguno util.
local function fromBag()
	if bagSeed ~= GameRandom.Seed() then
		bagSeed = GameRandom.Seed()
		bag = {}
	end
	for _ = 1, 2 do
		for _, kind in ipairs(bag) do
			if not active[kind] then
				return kind
			end
		end
		bag = GameRandom.Shuffle(KINDS)
	end
	return nil
end

-- forced = un kind (pruebas y el final). Devuelve nil si no corresponde ninguno.
function MonsterDirector.Pick(night, playerCount, forced, gameMode)
	if forced then
		if active[forced] then
			return nil
		end
		-- Con un solo jugador nunca estan dos a la vez
		if (playerCount or 1) <= 1 then
			MonsterDirector.DismissAll()
		end
		return forced
	end
	local endless = gameMode == "Endless"
	if MonsterDirector.Any() then
		-- Ya hay uno adentro: solo se suma otro en Infinito, desde la noche 6 y con 2 o mas jugadores
		local count = 0
		for _ in pairs(active) do
			count += 1
		end
		if endless and night >= 6 and playerCount >= 2 and count < 2 then
			return fromBag()
		end
		return nil
	end
	if night <= 2 then
		return "MrBag"
	end
	if endless or night >= 5 then
		return fromBag()
	end
	return if night == 3 then "Smiler" else GameRandom.Pick(KINDS)
end

-- Lo trae. opts = {Night, Mode, Duration, Speed, OnCatch(player), ShouldStop() -> bool, SmilerScene (opcional)}.
-- onDone(kind, ok, result). Marca al monstruo como activo en el acto (antes de que arranque el hilo) y devuelve true.
function MonsterDirector.Start(kind, opts, onDone)
	local runner = RUNNERS[kind]
	if not runner then
		warn("MonsterDirector: monstruo desconocido " .. tostring(kind))
		return false
	end
	if active[kind] then
		return false
	end
	watchDoors()
	active[kind] = true
	stopFlags[kind] = nil
	table.insert(order, kind)
	local at = table.find(bag, kind)
	if at then
		table.remove(bag, at)
	end
	task.spawn(function()
		local night = opts.Night or 1
		local ok, result = pcall(runner.Service.Run, {
			Night = night,
			Mode = opts.Mode,
			Duration = runner.Duration(opts.Duration or DEFAULT_DURATION, night),
			Speed = runner.Speed(opts),
			Scene = opts.SmilerScene,
			OnCatch = function(player)
				if not justOpenedDoor(player) then
					opts.OnCatch(player)
				end
			end,
			ShouldStop = function()
				return stopFlags[kind] == true or (opts.ShouldStop ~= nil and opts.ShouldStop())
			end,
		})
		active[kind] = nil
		stopFlags[kind] = nil
		local i = table.find(order, kind)
		if i then
			table.remove(order, i)
		end
		if not ok then
			warn(kind .. " failed: " .. tostring(result))
		end
		sweep()
		if onDone then
			onDone(kind, ok, result)
		end
	end)
	return true
end

-- Apariciones de lejos de toda la noche. hasCustomer() dice si hay un vecino en la ventanilla.
-- Tomas acecha desde la noche 1 y Pete desde la 3, igual en los dos modos.
function MonsterDirector.Ambient(night, isRunning, isChasing, hasCustomer)
	task.spawn(MrBagService.Ambient, night, isRunning, isChasing)
	if night >= 3 then
		task.spawn(SmilerService.Ambient, night, isRunning, isChasing, hasCustomer)
	end
end

function MonsterDirector.Describe()
	local current, hint = MonsterDirector.Current()
	return string.format("monster=%s active=[%s] hint=%s", tostring(current), table.concat(order, ","), tostring(hint))
end

return MonsterDirector
