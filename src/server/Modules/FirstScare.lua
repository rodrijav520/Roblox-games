-- FirstScare (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > FirstScare
-- El susto de arranque de cada noche. Hay 7 variantes y RunPlan elige cual toca y en que momento (Config.FirstScareKinds):
--   Gate  : las luces parpadean, pasa una sombra frente a la ventana, se va la luz un momento y tocan la reja
--   Phone : suena el telefono de la pared y nadie habla
--   Radio : la radio se prende sola con estatica y un susurro
--   Roof  : alguien camina en el techo
--   Window: tocan con los dedos en el vidrio de la ventana lateral y una sombra pasa por afuera
--   Roll  : una lata rueda sola por el piso y se detiene
--   Dog   : Canelo le ladra a algo que no esta y se calla de golpe
-- Clasificacion suave (para todo publico): nada de gritos ni golpes fuertes; es inquietante, no violento.
-- Solo usa sonidos que ya estan en Sounds.lua. Si falta un objeto del mapa, cae en el centro de la tienda.
--
--   FirstScare.Message(kind) -> texto del aviso SOLO la primera vez (despues nil: ya se sabe que pasa)
--   FirstScare.Reset()       -> vuelve a mostrar el texto (al empezar una partida nueva)
--   FirstScare.Run(kind, keep): bloquea hasta que termina el susto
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
	Window = "Someone is tapping on the side window.",
	Roll = "Something rolled across the floor.",
	Dog = "Canelo is barking at something.",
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

local function window(keep)
	local s = store()
	local entries = s and s:FindFirstChild("Entries")
	local side = entries and entries:FindFirstChild("SideWindow")
	local at = if side then side:GetPivot().Position else Vector3.new(-20.5, 5.8, 1)
	local anchor = anchorAt(at)
	-- Tres golpecitos, silencio, tres mas
	for round = 1, 2 do
		for _ = 1, 3 do
			if not keep() then
				break
			end
			Sounds.Play("FlashClick", anchor, {Volume = 1, PlaybackSpeed = 0.45})
			task.wait(0.28)
		end
		if not wait(GameRandom.Number(1.4, 2.4), keep) then
			break
		end
		if round == 1 then
			StoreService.Flicker(2)
		end
	end
	-- Una sombra baja por afuera del vidrio
	if keep() then
		local shadow = anchorAt(at + Vector3.new(-2.2, -0.4, -4))
		shadow.Size = Vector3.new(0.4, 4.2, 1.4)
		shadow.Color = Color3.fromRGB(6, 6, 8)
		shadow.Transparency = 0.2
		for i = 1, 30 do
			if not keep() then
				break
			end
			shadow.Position = at + Vector3.new(-2.2, -0.4, -4 + i * 0.27)
			task.wait(0.09)
		end
		shadow:Destroy()
		Sounds.Play("BagRustle", anchor, {Volume = 0.35, PlaybackSpeed = 0.7})
	end
	anchor:Destroy()
end

local function roll(keep)
	local z = GameRandom.Pick({-0.6, 0.6, 14.6, 15.6}) -- pasillos libres de gondolas
	local dir = if GameRandom.Chance(0.5) then 1 else -1
	local from = -7 * dir
	local can = anchorAt(Vector3.new(from, 0.3, z))
	can.Shape = Enum.PartType.Cylinder
	can.Size = Vector3.new(0.75, 0.55, 0.55)
	can.Color = Color3.fromRGB(176, 60, 52)
	can.Material = Enum.Material.Metal
	can.Transparency = 0
	-- El eje del cilindro queda atravesado y gira mientras avanza cada vez mas despacio
	can.CFrame = CFrame.new(from, 0.3, z) * CFrame.Angles(0, math.rad(90), 0)
	Sounds.Play("MetalScreech", can, {Volume = 0.25, PlaybackSpeed = 2.2, Duration = 0.5})
	local steps = 40
	for i = 1, steps do
		if not keep() then
			break
		end
		local a = 1 - (1 - i / steps) ^ 2
		local travel = 11 * a
		can.CFrame = CFrame.new(from + dir * travel, 0.3, z) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(-dir * travel / 0.28, 0, 0)
		if i % 6 == 0 and i < 32 then
			Sounds.Play("FlashClick", can, {Volume = 0.7, PlaybackSpeed = 0.55})
		end
		task.wait(0.09)
	end
	-- Se queda ahi un rato: hay que verla
	wait(6, keep)
	can:Destroy()
end

local function dog(keep)
	local street = workspace:FindFirstChild("Street")
	local canelo = street and street:FindFirstChild("Canelo")
	local anchor = anchorAt(if canelo then canelo:GetPivot().Position else Vector3.new(-6.5, 1, -12))
	local function bark(volume, speed)
		local snd = Sounds.Play("Bark", anchor, {Volume = volume, PlaybackSpeed = speed, Duration = 2})
		if snd then
			snd.RollOffMinDistance = 14
		end
	end
	-- Ladra con ganas (el grunido lento se deja para cuando hay cambios en la tienda)
	bark(0.6, 1.12)
	if wait(2.2, keep) then
		bark(0.9, 1)
		if wait(1.6, keep) then
			bark(0.9, 1.08)
			-- Se calla de golpe
			if wait(2.5, keep) then
				StoreService.Flicker(2)
				Sounds.Play("Footstep", anchor, {Volume = 0.6, PlaybackSpeed = 0.6})
			end
		end
	end
	anchor:Destroy()
end

local SCARES = {Gate = gate, Phone = phone, Radio = radio, Roof = roof, Window = window, Roll = roll, Dog = dog}

-- Corre el susto (bloquea hasta que termina)
function FirstScare.Run(kind, keep)
	local fn = SCARES[kind] or gate
	local ok, err = pcall(fn, keep)
	if not ok then
		warn("FirstScare " .. tostring(kind) .. " fallo: " .. tostring(err))
	end
end

-- El texto se muestra solo en el primer susto; despues basta con verlo y oirlo
local told = false
function FirstScare.Message(kind)
	if told then
		return nil
	end
	told = true
	return MESSAGES[kind] or MESSAGES.Gate
end

function FirstScare.Reset()
	told = false
end

return FirstScare
