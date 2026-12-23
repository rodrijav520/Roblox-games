-- RunPlan (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > RunPlan
-- El plan de una partida. Se arma al empezar con una semilla nueva (GameRandom.Reseed) y decide cada noche cuando hace
-- falta (asi el modo infinito no tiene tope): el clima, el susto de arranque y cuando toca, que tan cargada viene de
-- Copycats y, en infinito, las reglas de la noche. Nunca repite clima, susto ni reglas de la noche anterior.
-- En el modo rapido tambien elige cual de los finales de la noche 5 se juega.
-- Usa su propio azar derivado de la semilla: con la misma semilla sale el mismo plan, pase lo que pase en la partida.
--
--   RunPlan.New(mode, seed?, gameMode) -> plan {Seed, Mode, GameMode, Ending, Nights}
--   RunPlan.Night(plan, n) -> {Weather, FirstScare = {Kind, Delay}, CopycatMult, Rules, Special}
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

function RunPlan.New(mode, forcedSeed, gameMode)
	local seed = GameRandom.Reseed(forcedSeed)
	local rng = GameRandom.Fork("plan")
	return {
		Seed = seed,
		Mode = mode,
		GameMode = gameMode or Config.DefaultGameMode,
		Rng = rng,
		Nights = {},
		Ending = rng.Pick(Config.LichaVariants),
	}
end

-- Dos reglas chocan si tocan el mismo valor (por ejemplo, dos climas, o "mas anomalias" con "menos anomalias")
local function clash(a, b)
	for _, field in ipairs({"Mult", "Set"}) do
		for key in pairs(a[field] or {}) do
			if (b.Mult and b.Mult[key] ~= nil) or (b.Set and b.Set[key] ~= nil) then
				return true
			end
		end
	end
	return false
end

-- Reglas de una noche del modo infinito. previous: el plan de la noche anterior (o nil).
local function pickRules(rng, n, previous, lastSpecial)
	local endless = Config.Endless
	if n % endless.SpecialEvery == 0 then
		local options = {}
		for _, rule in ipairs(endless.Specials) do
			if rule.Id ~= lastSpecial then
				table.insert(options, rule)
			end
		end
		return {rng.Pick(options)}, true
	end

	local used = {}
	for _, rule in ipairs(previous and previous.Rules or {}) do
		used[rule.Id] = true
	end
	local options = {}
	for _, rule in ipairs(endless.Modifiers) do
		local weather = rule.Set and rule.Set.Weather
		local repeatsWeather = weather ~= nil and previous ~= nil and previous.Weather == weather
		-- La primera noche no empieza con nadie metiendose sin avisar
		local tooSoon = n == 1 and rule.Set ~= nil and (rule.Set.Intrusion or 0) > 0
		if not used[rule.Id] and not repeatsWeather and not tooSoon then
			table.insert(options, rule)
		end
	end

	local rules = {}
	local count = if n >= endless.TwoModifiersFrom then 2 else 1
	while #rules < count and #options > 0 do
		local rule = table.remove(options, rng.Int(1, #options))
		local fits = true
		for _, other in ipairs(rules) do
			if clash(rule, other) then
				fits = false
			end
		end
		if fits then
			table.insert(rules, rule)
		end
	end
	return rules, false
end

local function buildNight(plan, n)
	local rng = plan.Rng
	local previous = plan.Nights[n - 1]
	local rules, special = {}, false
	if plan.GameMode == "Endless" then
		rules, special = pickRules(rng, n, previous, plan.LastSpecial)
		if special then
			plan.LastSpecial = rules[1].Id
		end
	end

	-- Clima: el que fije una regla, o uno al azar distinto al de anoche
	local weather = nil
	for _, rule in ipairs(rules) do
		weather = (rule.Set and rule.Set.Weather) or weather
	end
	if not weather then
		weather = rng.Weighted(without(Config.Weathers, previous and previous.Weather), function(w)
			return WEATHER_WEIGHT[w] or 1
		end)
	end

	-- Susto de arranque: variante distinta a la de anoche y en un momento al azar
	-- (la noche 1 despues de la apertura tranquila y antes del minuto 1; las demas hasta el minuto y medio)
	local kind = rng.Pick(without(Config.FirstScareKinds, previous and previous.FirstScare.Kind))
	local delay = Config.GetNight(n).FirstScare * rng.Number(0.6, 1.35)
	delay = if n == 1 then math.clamp(delay, 40, 58) else math.clamp(delay, 16, 85)

	return {
		Weather = weather,
		FirstScare = {Kind = kind, Delay = math.floor(delay)},
		-- Noches mas o menos cargadas de Copycats (promedio 1, asi la dificultad queda igual en promedio)
		CopycatMult = rng.Number(0.78, 1.22),
		Rules = rules,
		Special = special,
	}
end

-- Las noches se arman en orden para que "no repetir la de anoche" valga aunque se empiece en una noche avanzada
function RunPlan.Night(plan, n)
	for i = #plan.Nights + 1, n do
		plan.Nights[i] = buildNight(plan, i)
	end
	return plan.Nights[n]
end

function RunPlan.Describe(plan, night)
	if not plan then
		return "plan=none"
	end
	local parts = {string.format("seed=%d players=%d %s ending=%s", plan.Seed, plan.Mode or 1, plan.GameMode,
		plan.Ending and plan.Ending.Id or "?")}
	for n, info in ipairs(plan.Nights) do
		local rules = {}
		for _, rule in ipairs(info.Rules) do
			table.insert(rules, rule.Id)
		end
		table.insert(parts, string.format("%sN%d: %s, scare=%s@%ds, copycats x%.2f%s", if n == night then ">" else "", n,
			info.Weather, info.FirstScare.Kind, info.FirstScare.Delay, info.CopycatMult,
			if #rules > 0 then ", rules=" .. table.concat(rules, "+") else ""))
	end
	return table.concat(parts, "\n")
end

return RunPlan
