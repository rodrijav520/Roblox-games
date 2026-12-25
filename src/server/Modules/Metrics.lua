-- Metrics (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > Metrics
-- Lo que se ve en Creator Hub > Analytics: embudos, economia de monedas y eventos sueltos. En Studio no manda nada.

local AnalyticsService = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")

local Metrics = {}

local FIRST = {"In the lobby", "Arrived at the store", "Intro finished", "Night 1 started", "First neighbor served", "Night 1 survived"}

local function send(name, method, ...)
	if RunService:IsStudio() then
		return
	end
	local ok, err = pcall(method, AnalyticsService, ...)
	if not ok then
		warn("[Metrics] " .. name .. ": " .. tostring(err))
	end
end

-- Primera visita paso a paso. La llave es el jugador: repetir un paso no cuenta doble.
function Metrics.FirstSession(player, step)
	send("embudo", AnalyticsService.LogFunnelStepEvent, player, "FirstSession", tostring(player.UserId), step, FIRST[step])
end

-- kind: "Gameplay", "TimedReward", "IAP" o "Shop". amount positivo = entra, negativo = sale.
function Metrics.Coins(player, amount, balance, kind, sku)
	if amount == 0 then
		return
	end
	local flow = if amount > 0 then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink
	send("monedas", AnalyticsService.LogEconomyEvent, player, flow, "Coins", math.abs(amount), balance,
		Enum.AnalyticsEconomyTransactionType[kind].Name, sku)
end

-- Hasta tres datos para filtrar (monstruo, noche, jugadores...)
function Metrics.Event(player, name, a, b, c)
	local keys = Enum.AnalyticsCustomFieldKeys
	send(name, AnalyticsService.LogCustomEvent, player, name, 1, {
		[keys.CustomField01.Name] = a and tostring(a),
		[keys.CustomField02.Name] = b and tostring(b),
		[keys.CustomField03.Name] = c and tostring(c),
	})
end

return Metrics
