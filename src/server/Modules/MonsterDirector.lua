-- MonsterDirector (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > MonsterDirector
-- Decide que monstruo viene cuando hay un castigo (vender a un Copycat o juntar anomalias) y lleva la cuenta de
-- cuales estan en la tienda:
--   noches 1 y 2: The Hollow Man
--   noches 3 y 4: The Smiler
--   noche 5: cualquiera de los dos. Con 2 o mas jugadores, un segundo castigo mientras hay uno adentro trae al otro
--            (pueden coincidir). Con 1 jugador nunca estan los dos a la vez.
-- Las apariciones de lejos: The Hollow Man todas las noches, The Smiler en las noches 3 a 5.
-- El Smiler entra con una escena al azar (ver SmilerService); opts.SmilerScene fuerza una ("lights", "vent", "door", "window", "corridor").
-- Los dos caminan guiados por MonsterNav (Pathfinding + deteccion de atascos) y se van solos si termina la noche
-- (ShouldStop) o si no queda nadie vivo; Sweep() borra cualquier modelo de monstruo que haya quedado perdido.

local ServerScriptService = game:GetService("ServerScriptService")

local Modules = ServerScriptService:WaitForChild("Modules")
local MrBagService = require(Modules:WaitForChild("MrBagService"))
local SmilerService = require(Modules:WaitForChild("SmilerService"))

local MonsterDirector = {}

local HINTS = {
	MrBag = "HIDE in the storeroom or cooler and shut the door, or push him back with your flashlight (F)!",
	Smiler = "It only moves when nobody is looking. Keep your eyes on it and restore power at the fuse box!",
}

local active = {}   -- [kind] = true
local order = {}    -- kinds activos, el ultimo en llegar va al final
local stopFlags = {} -- [kind] = true para que se vaya
local lastKind = nil

-- Borra los modelos de persecucion que hayan quedado en el workspace cuando no hay ningun monstruo activo
-- (los dos servicios ya limpian al irse; esto es un seguro por si algo fallo a medias)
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

local function other(kind)
	return if kind == "MrBag" then "Smiler" else "MrBag"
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
		return kind, HINTS[kind]
	end
	return nil, nil
end

-- Quien viene ahora. forced = "MrBag" | "Smiler" para pruebas y el final. Devuelve nil si no corresponde ninguno.
function MonsterDirector.Pick(night, playerCount, forced)
	if forced then
		return if active[forced] then nil else forced
	end
	local kind
	if night <= 2 then
		kind = "MrBag"
	elseif night <= 4 then
		kind = "Smiler"
	else
		kind = if math.random() < 0.5 then "MrBag" else "Smiler"
		-- Para que se sienta variado, evita repetir el mismo dos veces seguidas
		if kind == lastKind and math.random() < 0.6 then
			kind = other(kind)
		end
	end
	if MonsterDirector.Any() then
		-- Ya hay uno adentro: solo se suma el otro, en la noche 5 y con 2 o mas jugadores
		if night >= 5 and playerCount >= 2 then
			kind = other((next(active)))
			if active[kind] then
				return nil
			end
			return kind
		end
		return nil
	end
	return kind
end

-- Hace que se vaya (su Run termina pronto)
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

-- Lo trae. opts = {Night, Mode, Duration, Speed, OnCatch(player), ShouldStop() -> bool}. onDone(kind, ok, result)
-- Marca al monstruo como activo en el acto (antes de que arranque el hilo) y devuelve true.
function MonsterDirector.Start(kind, opts, onDone)
	if active[kind] then
		return false
	end
	active[kind] = true
	stopFlags[kind] = nil
	table.insert(order, kind)
	lastKind = kind
	task.spawn(function()
		local function shouldStop()
			return stopFlags[kind] == true or (opts.ShouldStop ~= nil and opts.ShouldStop())
		end
		local ok, result
		if kind == "Smiler" then
			ok, result = pcall(SmilerService.Run, {
				Speed = SmilerService.SpeedFor(opts.Night, opts.Mode),
				Duration = opts.SmilerDuration,
				Scene = opts.SmilerScene,
				OnCatch = opts.OnCatch,
				ShouldStop = shouldStop,
			})
		else
			ok, result = pcall(MrBagService.Run, {
				Duration = opts.Duration,
				Speed = opts.Speed,
				OnCatch = opts.OnCatch,
				ShouldStop = shouldStop,
			})
		end
		active[kind] = nil
		stopFlags[kind] = nil
		for i = #order, 1, -1 do
			if order[i] == kind then
				table.remove(order, i)
			end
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
function MonsterDirector.Ambient(night, isRunning, isChasing, hasCustomer)
	if MrBagService.Ambient then
		task.spawn(MrBagService.Ambient, night, isRunning, isChasing)
	end
	if night >= 3 and SmilerService.Ambient then
		task.spawn(SmilerService.Ambient, night, isRunning, isChasing, hasCustomer)
	end
end

function MonsterDirector.Describe()
	local names = {}
	for _, kind in ipairs(order) do
		table.insert(names, kind)
	end
	local current, hint = MonsterDirector.Current()
	return string.format("monster=%s active=[%s] hint=%s", tostring(current), table.concat(names, ","), tostring(hint))
end

return MonsterDirector
