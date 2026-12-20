-- FirstScare (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > FirstScare
-- El susto de arranque de cada noche. Hay 4 variantes y RunPlan elige cual toca y en que momento:
--   Gate  : las luces parpadean, pasa una sombra frente a la ventana, se va la luz un momento y tocan la reja
--   Phone : suena el telefono de la pared y nadie habla
--   Radio : la radio se prende sola con estatica y un susurro
--   Roof  : alguien camina en el techo
-- Clasificacion suave (para todo publico): nada de gritos ni golpes fuertes; es inquietante, no violento.
-- Solo usa sonidos que ya estan en Sounds.lua. Si falta un objeto del mapa, cae en el centro de la tienda.
--
--   FirstScare.Run(kind, keep) -> texto del aviso (o nil si no se pudo)
--   keep() devuelve false cuando la noche termino o ya hay un monstruo adentro: el susto se corta.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared:WaitForChild("Sounds"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local GameRandom = require(Modules:WaitForChild("GameRandom"))

local FirstScare = {}

local MESSAGES = {
	Gate = "The lights flickered... someone is knocking on the gate.",
	Phone = "The phone rang and rang... then it went quiet.",
	Radio = "The radio turned itself on. Only static... and a whisper.",
	Roof = "Someone is walking on the roof.",
}

local function store()
	return workspace:FindFirstChild("Store")
end

-- Posicion de un objeto del mapa por nombre (modelo o pieza), o nil
local function propPosition(name)
	local s = store()
	local inst = s and s:FindFirstChild(name, true)
	if inst then
		if inst:IsA("Model") then
			return inst:GetPivot().Position
		elseif inst:IsA("BasePart") then
			return inst.Position
		end
	end
	return nil
end

local function shopCenter()
	local s = store()
	local lamp = s and s:FindFirstChild("Lamp")
	if lamp and lamp:IsA("BasePart") then
		return lamp.Position
	end
	local spot = StoreService.Marker("CustomerSpot")
	return if spot then spot.Position else Vector3.new(0, 8, 0)
end

-- Pieza invisible para colgarle sonidos 3D
local function anchorAt(position)
	local p = Instance.new("Part")
	p.Name = "ScareAnchor"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = position
	p.Parent = workspace
	return p
end

local function wait(seconds, keep)
	local untilTime = os.clock() + seconds
	while os.clock() < untilTime do
		if not keep() then
			return false
		end
		task.wait(0.1)
	end
	return keep()
end

-- Una sombra alta cruza frente a la ventana de la calle, sin ruido de mas
local function shadowPasses(keep)
	local dir = if GameRandom.Chance(0.5) then 1 else -1
	local y = 3.4
	local z = -10.5
	local model = Instance.new("Model")
	model.Name = "PassingShadow"
	local function piece(size, offset, shape)
		local p = Instance.new("Part")
		p.Size = size
		p.Color = Color3.fromRGB(8, 8, 10)
		p.Material = Enum.Material.SmoothPlastic
		p.Transparency = 0.15
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		if shape then
			p.Shape = shape
		end
		p.CFrame = CFrame.new(offset)
		p.Parent = model
		return p
	end
	local body = piece(Vector3.new(1.5, 4.2, 0.6), Vector3.new(0, 0, 0))
	local head = piece(Vector3.new(1, 1, 1), Vector3.new(0, 2.6, 0), Enum.PartType.Ball)
	model.Parent = workspace
	local fromX, toX = -14 * dir, 14 * dir
	local steps = 40
	for i = 0, steps do
		if not keep() then
			break
		end
		local x = fromX + (toX - fromX) * (i / steps)
		body.Position = Vector3.new(x, y, z)
		head.Position = Vector3.new(x, y + 2.6, z)
		if i % 10 == 0 then
			Sounds.Play("Footstep", body, {Volume = 0.35, PlaybackSpeed = 0.7})
		end
		task.wait(0.08)
	end
	model:Destroy()
end

local function gate(keep)
	if not keep() then
		return
	end
	-- Parpadean las luces, pasa una sombra por la ventana, se va la luz unos segundos y alguien toca la reja con suavidad
	StoreService.Flicker(3)
	if not wait(2.5, keep) then
		return
	end
	shadowPasses(keep)
	if not keep() then
		return
	end
	StoreService.LightsOut(2.5)
	if not wait(1.2, keep) then
		return
	end
	StoreService.Knock(GameRandom.Int(2, 3), 0.45)
end

local function phone(keep)
	local anchor = anchorAt(propPosition("Phone") or shopCenter())
	local rings = GameRandom.Int(3, 5)
	for _ = 1, rings do
		if not keep() then
			break
		end
		-- Cada timbrazo son dos campanazos rapidos
		for _ = 1, 2 do
			Sounds.Play("CustomerBell", anchor, {PlaybackSpeed = 1.55, Volume = 0.6, Duration = 1.2})
			task.wait(0.22)
		end
		if not wait(1.3, keep) then
			break
		end
	end
	if keep() then
		StoreService.Flicker(2)
		task.wait(0.8)
		-- Alguien respira del otro lado
		Sounds.Play("BagBreath", anchor, {Volume = 0.3, PlaybackSpeed = 0.9})
		wait(3, keep)
	end
	anchor:Destroy()
end

local function radio(keep)
	local anchor = anchorAt(propPosition("Radio") or shopCenter())
	Sounds.Play("FlashClick", anchor, {Volume = 0.8, PlaybackSpeed = 0.7})
	local hiss = Sounds.Loop("SmilerStatic", anchor, {Volume = 0.25})
	if wait(GameRandom.Number(2.5, 4), keep) then
		StoreService.Flicker(3)
		Sounds.Play("Whisper", anchor, {Volume = 0.35})
		wait(GameRandom.Number(2.5, 3.5), keep)
	end
	if hiss then
		hiss:Destroy()
	end
	Sounds.Play("FlashClick", anchor, {Volume = 0.8, PlaybackSpeed = 0.6})
	task.wait(0.3)
	anchor:Destroy()
end

local function roof(keep)
	local s = store()
	local zone = s and s:FindFirstChild("Zones") and s.Zones:FindFirstChild("Shop")
	local center, size = shopCenter(), Vector3.new(30, 8, 20)
	if zone and zone:IsA("BasePart") then
		center, size = zone.Position, zone.Size
	end
	local y = center.Y + size.Y / 2 + 1
	local dir = if GameRandom.Chance(0.5) then 1 else -1
	local z = center.Z + GameRandom.Number(-size.Z * 0.2, size.Z * 0.2)
	local fromX, toX = center.X - dir * size.X * 0.4, center.X + dir * size.X * 0.4
	local steps = GameRandom.Int(7, 10)
	local stopAt = GameRandom.Int(3, steps - 2)
	local anchor = anchorAt(Vector3.new(fromX, y, z))
	for i = 1, steps do
		if not keep() then
			break
		end
		anchor.Position = Vector3.new(fromX + (toX - fromX) * (i / steps), y, z)
		Sounds.Play("Footstep", anchor, {Volume = 0.7, PlaybackSpeed = GameRandom.Number(0.5, 0.65)})
		task.wait(GameRandom.Number(0.7, 1.0))
		if i == stopAt then
			-- Se queda quieto un momento, justo encima
			StoreService.Flicker(2)
			if not wait(GameRandom.Number(1.8, 2.8), keep) then
				break
			end
			-- Un crujido bajito (nada de chirridos)
			Sounds.Play("VentRattle", anchor, {Volume = 0.22, PlaybackSpeed = 0.7})
		end
	end
	anchor:Destroy()
end

local SCARES = {Gate = gate, Phone = phone, Radio = radio, Roof = roof}

-- Corre el susto (bloquea hasta que termina). Devuelve el aviso para mostrar al principio.
function FirstScare.Run(kind, keep)
	local fn = SCARES[kind] or gate
	local name = if SCARES[kind] then kind else "Gate"
	local ok, err = pcall(fn, keep)
	if not ok then
		warn("FirstScare " .. name .. " fallo: " .. tostring(err))
	end
	return MESSAGES[name]
end

function FirstScare.Message(kind)
	return MESSAGES[kind] or MESSAGES.Gate
end

return FirstScare
