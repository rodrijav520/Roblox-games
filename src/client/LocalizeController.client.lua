-- LocalizeController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > LocalizeController
-- Si el jugador usa Roblox en espanol, cambia al espanol todos los textos que se ven (el juego esta escrito en ingles):
--   * TextLabel, TextButton y el PlaceholderText de los TextBox en PlayerGui (reloj, cuaderno, carta, tienda...)
--   * TextLabel y TextButton dentro de SurfaceGui y BillboardGui del Workspace (letreros de la tienda y del lobby,
--     burbujas de los vecinos, carteles de las anomalias)
--   * ProximityPrompt del Workspace (ActionText y ObjectText)
-- Todo pasa por Locale.T (ReplicatedStorage > Shared > Locale). Los textos que el servidor manda o cambia despues
-- tambien se traducen: cada objeto de texto vigila su propiedad y no hay nada que corra por cuadro.
-- Si el jugador no esta en espanol, el script no hace nada.
--
-- Probar en Studio: game.Players.LocalPlayer:SetAttribute("Language", "es")   ("en" lo apaga y devuelve los textos)
-- Para ver en la salida los textos que faltan por traducir: LocalPlayer:SetAttribute("LocaleDebug", true)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locale = require(Shared:WaitForChild("Locale"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Propiedades de texto por clase. En un TextBox solo se traduce el placeholder: lo que escribe el jugador no se toca.
local TEXT_PROPS = {
	TextLabel = {"Text"},
	TextButton = {"Text"},
	TextBox = {"PlaceholderText"},
	ProximityPrompt = {"ActionText", "ObjectText"},
}

-- [objeto] = {Conns = {[propiedad] = conexion}, [propiedad] = {In = original, Out = traducido}}
local records = setmetatable({}, {__mode = "k"})
local running = false
local globalConns = {}
local reported = {}

local function debugOn()
	return player:GetAttribute("LocaleDebug") == true
end

-- Traduce una propiedad. Si el texto actual es el que pusimos nosotros, no hace nada (asi no hay bucles).
local function apply(inst, prop, rec)
	local ok, current = pcall(function()
		return inst[prop]
	end)
	if not ok or type(current) ~= "string" or current == "" then
		rec[prop] = nil
		return
	end
	local last = rec[prop]
	if last and current == last.Out then
		return
	end
	local out = Locale.T(current)
	if out ~= current then
		rec[prop] = {In = current, Out = out}
		pcall(function()
			inst[prop] = out
		end)
		if not rec.NoAuto then
			rec.NoAuto = true
			-- Que Roblox no vuelva a traducir encima de la nuestra
			pcall(function()
				inst.AutoLocalize = false
			end)
		end
	else
		rec[prop] = nil
		if debugOn() and not reported[current] and not Locale.IsKnown(current) then
			reported[current] = true
			warn("[Locale] sin traduccion: " .. string.gsub(current, "\n", "\\n") .. "  (" .. inst:GetFullName() .. ")")
		end
	end
end

local function track(inst)
	local props = TEXT_PROPS[inst.ClassName]
	if not props or records[inst] then
		return
	end
	local rec = {Conns = {}}
	records[inst] = rec
	for _, prop in ipairs(props) do
		apply(inst, prop, rec)
		rec.Conns[prop] = inst:GetPropertyChangedSignal(prop):Connect(function()
			apply(inst, prop, rec)
		end)
	end
end

local function trackTree(root)
	local list = root:GetDescendants()
	for i, inst in ipairs(list) do
		track(inst)
		if i % 1500 == 0 then
			task.wait() -- el Workspace puede tener miles de piezas; se revisa por tandas
		end
	end
end

local function start()
	if running then
		return
	end
	running = true
	table.insert(globalConns, playerGui.DescendantAdded:Connect(track))
	table.insert(globalConns, workspace.DescendantAdded:Connect(track))
	task.spawn(function()
		trackTree(playerGui)
		trackTree(workspace)
	end)
end

-- Vuelve al ingles (solo si el jugador cambia el atributo Language a "en" con el juego ya abierto)
local function stop()
	if not running then
		return
	end
	running = false
	for _, conn in ipairs(globalConns) do
		conn:Disconnect()
	end
	table.clear(globalConns)
	for inst, rec in pairs(records) do
		for prop, conn in pairs(rec.Conns) do
			conn:Disconnect()
			local last = rec[prop]
			if last and inst.Parent then
				pcall(function()
					if inst[prop] == last.Out then
						inst[prop] = last.In
					end
				end)
			end
		end
		records[inst] = nil
	end
end

local function refresh()
	if Locale.IsSpanish() then
		start()
	else
		stop()
	end
end

player:GetAttributeChangedSignal("Language"):Connect(refresh)
refresh()
