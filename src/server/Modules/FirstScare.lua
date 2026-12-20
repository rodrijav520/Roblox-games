-- FirstScare (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > FirstScare
-- El susto de arranque de cada noche. Hay 4 variantes y RunPlan elige cual toca y en que momento:
--   Gate  : se va la luz y golpean la reja (el de siempre)
--   Phone : suena el telefono de la pared y nadie habla
--   Radio : la radio se prende sola con estatica y un susurro
--   Roof  : alguien camina en el techo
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
	Gate = "The lights went out... someone is banging on the gate.",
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

local function gate(keep)
	if not keep() then
		return
	end
	StoreService.LightsOut(4)
	StoreService.Knock(GameRandom.Int(4, 7))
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
			Sounds.Play("CustomerBell", anchor, {PlaybackSpeed = 1.55, Volume = 0.85, Duration = 1.2})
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
	local hiss = Sounds.Loop("SmilerStatic", anchor, {Volume = 0.35})
	if wait(GameRandom.Number(2.5, 4), keep) then
		StoreService.Flicker(3)
		Sounds.Play("Whisper", anchor, {Volume = 0.5})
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
		Sounds.Play("Footstep", anchor, {Volume = 0.9, PlaybackSpeed = GameRandom.Number(0.5, 0.65)})
		task.wait(GameRandom.Number(0.7, 1.0))
		if i == stopAt then
			-- Se queda quieto un momento, justo encima
			StoreService.Flicker(2)
			if not wait(GameRandom.Number(1.8, 2.8), keep) then
				break
			end
			Sounds.Play("MetalScreech", anchor, {Volume = 0.35, PlaybackSpeed = 0.8})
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
