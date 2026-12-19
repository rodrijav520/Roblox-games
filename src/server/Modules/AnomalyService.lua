-- AnomalyService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > AnomalyService
-- Activa y quita las anomalias de la tienda, y revisa los reportes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local AnomalyService = {}

local store = workspace:WaitForChild("Store")
local active = {} -- [id] = funcion para deshacerla

local MONTHS = {"JANUARY", "MARCH", "MAY", "JULY", "OCTOBER", "OCTEMBER", "SMILE"}

local definitions = {}

definitions.Calendar = function()
	local label = store.Calendar:FindFirstChild("Label", true)
	local original = label.Text
	label.Text = MONTHS[math.random(1, #MONTHS)]
	return function()
		label.Text = original
	end
end

definitions.Photo = function()
	local photo = store.Photo
	local original = photo.CFrame
	photo.CFrame = original * CFrame.Angles(math.pi, 0, 0)
	return function()
		photo.CFrame = original
	end
end

definitions.ExtraSoda = function()
	local fridge = store.Fridge
	local soda = Instance.new("Part")
	soda.Name = "StrangeSoda"
	soda.Size = Vector3.new(0.5, 0.9, 0.5)
	soda.Color = Color3.fromRGB(80, 255, 120)
	soda.Material = Enum.Material.Neon
	soda.Anchored = true
	soda.CanCollide = false
	soda.CFrame = fridge.CFrame * CFrame.new(-0.4, -0.6, 0.6)
	soda.Parent = store
	return function()
		soda:Destroy()
	end
end

definitions.RedLight = function()
	local lamp = store.Lamp
	local light = lamp:FindFirstChildOfClass("PointLight")
	local originalLight = light.Color
	local originalLamp = lamp.Color
	light.Color = Color3.fromRGB(255, 60, 60)
	lamp.Color = Color3.fromRGB(255, 90, 90)
	return function()
		light.Color = originalLight
		lamp.Color = originalLamp
	end
end

definitions.MovedProduct = function()
	local products = store.Products:GetChildren()
	local part = products[math.random(1, #products)]
	local original = part.CFrame
	part.CFrame = original + Vector3.new(0, 2, 0) -- sube a la repisa de arriba
	return function()
		part.CFrame = original
	end
end

function AnomalyService.IsActive(id)
	return active[id] ~= nil
end

function AnomalyService.CountActive()
	local n = 0
	for _ in pairs(active) do
		n = n + 1
	end
	return n
end

-- Activa una anomalia al azar que no este activa. Devuelve su id o nil.
function AnomalyService.TriggerRandom()
	local options = {}
	for _, a in ipairs(Config.Anomalies) do
		if not active[a.Id] and definitions[a.Id] then
			table.insert(options, a.Id)
		end
	end
	if #options == 0 then
		return nil
	end
	local id = options[math.random(1, #options)]
	local ok, undo = pcall(definitions[id])
	if ok and undo then
		active[id] = undo
		return id
	end
	warn("Anomaly failed: " .. id .. " " .. tostring(undo))
	return nil
end

-- Reporte de un jugador. Devuelve true si la anomalia estaba activa.
function AnomalyService.Report(id)
	local undo = active[id]
	if undo then
		active[id] = nil
		pcall(undo)
		return true
	end
	return false
end

function AnomalyService.ClearAll()
	for id, undo in pairs(active) do
		pcall(undo)
		active[id] = nil
	end
end

return AnomalyService
