-- GameRandom (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > GameRandom
-- El azar de cada partida. Al empezar una partida se hace una semilla nueva (hora + id del servidor + reloj) y
-- todo lo que elige el juego (vecinos, Copycats, anomalias, sustos, entradas de The Hollow Man, final, clima) sale de
-- este Random, no del math.random global. Asi dos partidas nunca arrancan ni terminan igual.
--
--   GameRandom.Reseed(seed?)   semilla nueva (o la que se pida, para repetir una partida). Devuelve la semilla.
--   GameRandom.Seed()          la semilla actual
--   GameRandom.Random(a, b)    igual que math.random (sin argumentos: 0 a 1; un argumento: 1 a n; dos: a a b)
--   GameRandom.Int(a, b)  Number(a, b)  Chance(p)  Pick(lista)  Shuffle(lista)  Weighted(lista, pesoFn)
--   GameRandom.Fork(salt)      Random aparte, derivado de la semilla: lo que se planea con el no se corre con el resto del juego.
--                              Tiene Number(a, b), Int(a, b), Chance(p), Pick(lista) y Weighted(lista, pesoFn).
--   GameRandom.Math            copia de "math" con random cambiado: en un modulo se pone
--                              "local math = GameRandom.Math" y todos sus math.random usan el azar de la partida.

local GameRandom = {}

local rng = Random.new()
local currentSeed = 0

local function hashString(s)
	local h = 5381
	for i = 1, #s do
		h = (h * 33 + string.byte(s, i)) % 2147483647
	end
	return h
end

local function newSeed()
	local ms = DateTime.now().UnixTimestampMillis % 2147483647
	local clock = math.floor((os.clock() * 1000000) % 2147483647)
	local job = hashString(game.JobId or "")
	-- Un Random sin semilla aporta lo suyo para que dos servidores en el mismo milisegundo tampoco coincidan
	local extra = Random.new():NextInteger(1, 1000000)
	return (ms + clock * 31 + job * 7 + extra * 13) % 2147483647 + 1
end

function GameRandom.Reseed(seed)
	currentSeed = if type(seed) == "number" then math.floor(seed) % 2147483647 else newSeed()
	rng = Random.new(currentSeed)
	return currentSeed
end

function GameRandom.Seed()
	return currentSeed
end

function GameRandom.Number(a, b)
	if a == nil then
		return rng:NextNumber()
	end
	return rng:NextNumber(a, b)
end

function GameRandom.Int(a, b)
	if a > b then
		a, b = b, a
	end
	return rng:NextInteger(a, b)
end

-- Igual que math.random
function GameRandom.Random(a, b)
	if a == nil then
		return rng:NextNumber()
	elseif b == nil then
		return rng:NextInteger(1, math.max(1, math.floor(a)))
	end
	return GameRandom.Int(math.floor(a), math.floor(b))
end

function GameRandom.Chance(p)
	return rng:NextNumber() < p
end

function GameRandom.Pick(list)
	if #list == 0 then
		return nil
	end
	return list[rng:NextInteger(1, #list)]
end

-- Copia barajada (Fisher-Yates)
function GameRandom.Shuffle(list)
	local t = table.clone(list)
	for i = #t, 2, -1 do
		local j = rng:NextInteger(1, i)
		t[i], t[j] = t[j], t[i]
	end
	return t
end

-- Elige un elemento con peso. weightFn(item) -> numero >= 0 (o la lista puede traer .Weight)
local function weighted(gen, list, weightFn)
	local total = 0
	local weights = {}
	for i, item in ipairs(list) do
		local w = if weightFn then weightFn(item) else (item.Weight or 1)
		w = math.max(0, w or 0)
		weights[i] = w
		total += w
	end
	if total <= 0 then
		return if #list > 0 then list[gen:NextInteger(1, #list)] else nil
	end
	local r = gen:NextNumber() * total
	for i, item in ipairs(list) do
		r -= weights[i]
		if r <= 0 then
			return item
		end
	end
	return list[#list]
end

function GameRandom.Weighted(list, weightFn)
	return weighted(rng, list, weightFn)
end

function GameRandom.Fork(salt)
	local gen = Random.new((currentSeed + hashString(tostring(salt or ""))) % 2147483647)
	local fork = {}
	function fork.Number(a, b)
		if a == nil then
			return gen:NextNumber()
		end
		return gen:NextNumber(a, b)
	end
	function fork.Int(a, b)
		if a > b then
			a, b = b, a
		end
		return gen:NextInteger(a, b)
	end
	function fork.Chance(p)
		return gen:NextNumber() < p
	end
	function fork.Pick(list)
		if #list == 0 then
			return nil
		end
		return list[gen:NextInteger(1, #list)]
	end
	function fork.Weighted(list, weightFn)
		return weighted(gen, list, weightFn)
	end
	return fork
end

-- Para los modulos que ya usan math.random por todos lados
GameRandom.Math = setmetatable({
	random = GameRandom.Random,
	randomseed = function() end,
}, {__index = math})

GameRandom.Reseed()

return GameRandom
