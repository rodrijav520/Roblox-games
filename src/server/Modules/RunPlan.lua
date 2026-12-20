-- RunPlan (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > RunPlan
-- El plan de una partida. Se arma al empezar con una semilla nueva (GameRandom.Reseed) y decide, para cada noche:
-- el clima, que susto de arranque toca y cuando, que tan cargada viene de Copycats; y para toda la partida,
-- cual de los finales de la noche 5 se juega. Nada de esto se repite igual de una partida a otra.
--
--   RunPlan.New(mode) -> plan {Seed, Mode, Weather[n], FirstScare[n] = {Kind, Delay}, CopycatMult[n], Ending}
--   RunPlan.Describe(plan, night?) -> texto corto para DebugGame "seed"

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local GameRandom = require(ServerScriptService:WaitForChild("Modules"):WaitForChild("GameRandom"))

local RunPlan = {}

-- Que tan seguido sale cada clima (la niebla es la menos comun)
local WEATHER_WEIGHT = {Drizzle = 1, Heavy = 0.9, Fog = 0.75}

local function without(list, value)
	local out = {}
	for _, v in ipairs(list) do
		if v ~= value then
			table.insert(out, v)
		end
	end
	return if #out > 0 then out else list
end

function RunPlan.New(mode, forcedSeed)
	local seed = GameRandom.Reseed(forcedSeed)
	local nights = Config.TotalNights
	local plan = {Seed = seed, Mode = mode, Weather = {}, FirstScare = {}, CopycatMult = {}}

	-- Clima: nunca el mismo dos noches seguidas
	local lastWeather = nil
	for n = 1, nights do
		local options = without(Config.Weathers, lastWeather)
		local pick = GameRandom.Weighted(options, function(w)
			return WEATHER_WEIGHT[w] or 1
		end)
		plan.Weather[n] = pick
		lastWeather = pick
	end

	-- Susto de arranque: variante distinta a la de la noche anterior, y en un momento al azar dentro de una ventana
	-- (la noche 1 despues de la apertura tranquila y antes del minuto 1; las demas hasta el minuto y medio)
	local lastKind = nil
	for n = 1, nights do
		local kind = GameRandom.Pick(without(Config.FirstScareKinds, lastKind))
		local base = Config.GetNight(n).FirstScare
		local delay = base * GameRandom.Number(0.6, 1.35)
		if n == 1 then
			delay = math.clamp(delay, 40, 58)
		else
			delay = math.clamp(delay, 16, 85)
		end
		plan.FirstScare[n] = {Kind = kind, Delay = math.floor(delay)}
		lastKind = kind
	end

	-- Noches mas o menos cargadas de Copycats (promedio 1, asi la dificultad se queda igual en promedio)
	for n = 1, nights do
		plan.CopycatMult[n] = GameRandom.Number(0.78, 1.22)
	end

	plan.Ending = GameRandom.Pick(Config.LichaVariants)
	return plan
end

function RunPlan.Describe(plan, night)
	if not plan then
		return "plan=none"
	end
	local parts = {string.format("seed=%d mode=%d ending=%s", plan.Seed, plan.Mode or 1, plan.Ending and plan.Ending.Id or "?")}
	for n = 1, Config.TotalNights do
		local scare = plan.FirstScare[n]
		table.insert(parts, string.format("%sN%d: %s, scare=%s@%ds, copycats x%.2f", if n == night then ">" else "", n,
			plan.Weather[n], scare.Kind, scare.Delay, plan.CopycatMult[n]))
	end
	return table.concat(parts, "\n")
end

return RunPlan
