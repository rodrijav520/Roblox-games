-- MrBagService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > MrBagService
-- Mr. Bag: hombre altisimo envuelto en bolsas plasticas con un solo ojo. Camina a tirones, persigue al jugador mas cercano,
-- retrocede con la linterna y no entra a un cuarto si tiene la puerta cerrada.
-- Durante la noche tambien acecha: se deja ver un momento y desaparece.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local MrBagModel = require(Shared:WaitForChild("MrBagModel"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))

local MrBagService = {}

local HAUNT_RADIUS = 12

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function build()
	local model, rig = MrBagModel.Build(math.random(1, 1000000))
	return model, rig
end

-- Una pieza del cuerpo para colgarle sonidos 3D
local function soundAnchor(rig)
	return rig.Parts[1] and rig.Parts[1].Part
end

local function fadeOut(rig, seconds)
	local steps = math.max(1, math.floor(seconds / 0.05))
	for i = 1, steps do
		MrBagModel.SetFade(rig, i / steps)
		task.wait(0.05)
	end
end

function MrBagService.CanStand(p, from)
	local region = StoreService.RegionOf(p, 1)
	if region == "Shop" then
		return true
	end
	if region ~= nil then
		return StoreService.IsDoorOpen(region) or (from ~= nil and StoreService.RegionOf(from, 1) == region)
	end
	for _, room in ipairs({"Bodega", "Cooler"}) do
		local doorPos = StoreService.DoorPoint(room)
		if doorPos and StoreService.IsDoorOpen(room) and (flat(doorPos) - p).Magnitude < 2.2 then
			return true
		end
	end
	return false
end

-- Cabeza del jugador vivo mas cercano (para que el ojo lo siga)
local function nearestHead(pos)
	local best, bestDist = nil, math.huge
	for _, entry in ipairs(PlayerService.Alive()) do
		local d = (flat(entry.Root.Position) - flat(pos)).Magnitude
		if d < bestDist then
			best, bestDist = entry.Root.Position + Vector3.new(0, 1.5, 0), d
		end
	end
	return best, bestDist
end

-- ¿Alguien lo esta viendo de frente? (lo usa el acecho para desaparecer)
local function beingWatched(pos)
	for _, entry in ipairs(PlayerService.Alive()) do
		local to = flat(pos - entry.Root.Position)
		if to.Magnitude > 0.1 then
			local look = flat(entry.Root.CFrame.LookVector)
			if look.Magnitude > 0.1 and look.Unit:Dot(to.Unit) > 0.88 then
				return true
			end
		end
	end
	for _, light in ipairs(PlayerService.LitFlashlights()) do
		local to = flat(pos - light.Position)
		if to.Magnitude > 0.1 and light.Aim:Dot(to.Unit) > 0.9 then
			return true
		end
	end
	return false
end

-- Lo deja quieto (respira, se mecen las tiras, el ojo sigue al jugador) mientras keep() sea true.
-- Devuelve cuando keep() es false, se acaba el tiempo o alguien lo mira (si vanishWhenSeen).
local function linger(rig, root, seconds, keep, vanishWhenSeen)
	local started = os.clock()
	local seen = 0
	local tilt = (math.random() - 0.5) * 0.6
	while os.clock() - started < seconds and keep() do
		local dt = RunService.Heartbeat:Wait()
		local head = nearestHead(root.Position)
		if math.random() < 0.01 then
			tilt = (math.random() - 0.5) * 0.9
		end
		MrBagModel.Pose(rig, root, {Time = os.clock(), Agitation = 0.1, Tilt = tilt, LookAt = head})
		if vanishWhenSeen then
			if beingWatched(root.Position) then
				seen = seen + dt
				if seen > 0.7 then
					return "seen"
				end
			else
				seen = math.max(0, seen - dt * 0.5)
			end
		end
	end
	return "done"
end

-- Mr. Bag se asoma por la ventanilla un momento
function MrBagService.PeekWindow(seconds)
	local spot = StoreService.Marker("CustomerSpot").Position
	local model, rig = build()
	local base = Vector3.new(spot.X, 0, spot.Z - 1)
	local root = CFrame.lookAt(base, base + Vector3.new(0, 0, 1))
	MrBagModel.Pose(rig, root, {Time = os.clock(), Agitation = 0.6, Tilt = 0.35})
	model.Parent = workspace
	StoreService.Flicker(8)
	Sounds.Play("BagRustle", soundAnchor(rig))
	Sounds.Play("BagBreath", soundAnchor(rig), {PlaybackSpeed = 0.85})
	task.spawn(function()
		local stop = os.clock() + (seconds or 1.6)
		linger(rig, root, seconds or 1.6, function()
			return os.clock() < stop
		end, false)
		model:Destroy()
	end)
end

-- Persecucion. Bloquea hasta que termina.
-- opts: {Duration, Speed, OnCatch = function(player), ShouldStop = function() -> bool}
function MrBagService.Run(opts)
	MrBagService.PeekWindow(Config.MrBag.WindowTime)
	task.wait(Config.MrBag.WindowTime)
	if opts.ShouldStop and opts.ShouldStop() then
		return
	end

	local model, rig = build()
	local pos = flat(StoreService.Marker("BagEntry").Position)
	local facing = Vector3.new(0, 0, 1)
	MrBagModel.Pose(rig, CFrame.lookAt(pos, pos + facing), {Time = os.clock()})
	model.Parent = workspace
	StoreService.Flicker(10)
	Sounds.Play("BagRustle", soundAnchor(rig))

	-- Se mueve a tirones: avanza rapido, se congela, ladea la cabeza y vuelve a avanzar
	local moving = true
	local phaseEnds = os.clock() + 1.2
	local tilt, tiltGoal, nod = 0, 0.25, 0
	local nextRustle = os.clock() + 1.5
	local nextBreath = os.clock() + 3
	local walk = 0
	local lastStep = 0

	local started = os.clock()
	while os.clock() - started < opts.Duration do
		local dt = RunService.Heartbeat:Wait()
		local now = os.clock()
		if opts.ShouldStop and opts.ShouldStop() then
			break
		end

		if now >= phaseEnds then
			moving = not moving
			if moving then
				phaseEnds = now + 1.0 + math.random() * 1.2
				tiltGoal = (math.random() - 0.5) * 0.4
			else
				phaseEnds = now + 0.25 + math.random() * 0.3
				-- Tic: la cabeza se ladea de golpe
				tiltGoal = (if math.random() < 0.5 then -1 else 1) * (0.35 + math.random() * 0.35)
				tilt = tiltGoal
			end
		end
		tilt = tilt + (tiltGoal - tilt) * math.min(1, dt * 6)

		-- Linterna: si alguien lo alumbra, retrocede
		local push = Vector3.zero
		for _, light in ipairs(PlayerService.LitFlashlights()) do
			local toBag = flat(pos - light.Position)
			local dist = toBag.Magnitude
			if dist > 0.1 and dist < Config.Flashlight.Range then
				local dir = toBag.Unit
				if light.Aim:Dot(dir) > Config.Flashlight.Cone or light.Facing:Dot(dir) > Config.Flashlight.Cone + 0.1 then
					push = push + dir
				end
			end
		end

		local step = Vector3.zero
		local lit = push.Magnitude > 0
		local lookAt = nil
		if lit then
			step = push.Unit * opts.Speed * 1.1 * dt
			nod = -0.25
			tilt = tilt + math.sin(now * 40) * 0.05
		else
			nod = nod * 0.9
			-- Busca al jugador visible mas cercano
			local best, bestDist = nil, math.huge
			for _, entry in ipairs(PlayerService.Alive()) do
				local p = flat(entry.Root.Position)
				if not StoreService.IsHidden(entry.Root.Position, pos) then
					local dist = (p - pos).Magnitude
					if dist < bestDist then
						best, bestDist = entry, dist
					end
				end
			end
			if best then
				lookAt = best.Root.Position + Vector3.new(0, 1.5, 0)
				local targetPos = flat(best.Root.Position)
				local myRegion = StoreService.RegionOf(pos) or "Door"
				local targetRegion = StoreService.RegionOf(targetPos)
				local goal = targetPos
				if targetRegion and myRegion ~= "Door" and targetRegion ~= myRegion then
					-- Pasar por la puerta del cuarto (el del jugador o el suyo)
					local room = if targetRegion ~= "Shop" then targetRegion else myRegion
					local doorPos = StoreService.DoorPoint(room)
					if doorPos then
						goal = flat(doorPos)
					end
				end
				local toGoal = goal - pos
				if toGoal.Magnitude > 0.05 then
					facing = toGoal.Unit
					if moving then
						step = facing * math.min(opts.Speed * 1.15 * dt, toGoal.Magnitude)
					end
				end
				if bestDist < Config.MrBag.CatchDistance then
					opts.OnCatch(best.Player)
				end
			else
				lookAt = nearestHead(pos)
			end
		end

		-- No atraviesa paredes ni puertas cerradas; si choca, se desliza por la pared
		local moved = false
		for _, try in ipairs({step, Vector3.new(step.X, 0, 0), Vector3.new(0, 0, step.Z)}) do
			if try.Magnitude > 0 and MrBagService.CanStand(pos + try, pos) then
				pos = pos + try
				moved = try.Magnitude > 0.001
				break
			end
		end

		-- Las piernas solo se mueven cuando avanza; cada paso cruje el plastico
		walk = walk + ((if moved then 1 else 0) - walk) * math.min(1, dt * 8)
		local stepIndex = math.floor(now * MrBagModel.StepRate / math.pi)
		if stepIndex ~= lastStep then
			lastStep = stepIndex
			if walk > 0.5 then
				Sounds.Play("Footstep", soundAnchor(rig), {Volume = 0.25, PlaybackSpeed = 0.6 + math.random() * 0.2})
				if math.random() < 0.35 then
					Sounds.Play("BagRustle", soundAnchor(rig), {Volume = 0.3, PlaybackSpeed = 1.1 + math.random() * 0.2})
				end
			end
		end

		StoreService.HauntLights(pos, HAUNT_RADIUS)

		if now >= nextRustle then
			nextRustle = now + 1.4 + math.random() * 1.8
			Sounds.Play("BagRustle", soundAnchor(rig), {PlaybackSpeed = 0.85 + math.random() * 0.3, Volume = if moving then 0.7 else 0.4})
		end
		if now >= nextBreath then
			nextBreath = now + 3 + math.random() * 2.5
			Sounds.Play("BagBreath", soundAnchor(rig), {PlaybackSpeed = 0.75 + math.random() * 0.2})
		end

		-- Ya no flota: camina sobre el piso (el sube y baja lo pone el caminado)
		local look = if lit then -push.Unit else facing
		local base = pos
		MrBagModel.Pose(rig, CFrame.lookAt(base, base + look), {
			Time = now,
			Agitation = if lit then 1 else (if moving then 0.5 else 0.2),
			Walk = walk,
			Tilt = tilt,
			Nod = nod,
			LookAt = lookAt,
			Lit = lit,
		})
	end

	-- Se va: se desvanece y las luces vuelven
	StoreService.Flicker(4)
	Sounds.Play("BagRustle", soundAnchor(rig), {PlaybackSpeed = 0.7})
	fadeOut(rig, 0.7)
	StoreService.HauntLights(nil)
	model:Destroy()
end

---------------------------------------------------------------------
-- Acecho: apariciones cortas durante la noche
---------------------------------------------------------------------
local function streetLamp()
	local street = workspace:FindFirstChild("Street")
	local head = street and street:FindFirstChild("LampHead")
	return head, head and head:FindFirstChildWhichIsA("Light")
end

-- Parado lejos, al otro lado de la calle, mirando la tienda
local function glimpseStreet(keep)
	local model, rig = build()
	local spot = Vector3.new(math.random(-16, 16), 0, -38 - math.random() * 6)
	local root = CFrame.lookAt(spot, Vector3.new(0, 0, -8))
	MrBagModel.Pose(rig, root, {Time = os.clock()})
	model.Parent = workspace
	local lampHead, lampLight = streetLamp()
	task.spawn(function()
		-- El poste de la calle titubea mientras esta ahi
		local stopAt = os.clock() + 4
		while model.Parent and os.clock() < stopAt and lampLight do
			lampLight.Enabled = math.random() > 0.3
			task.wait(0.1 + math.random() * 0.25)
		end
		if lampLight then
			lampLight.Enabled = true
		end
	end)
	if lampHead then
		Sounds.Play("LightZap", lampHead, {Volume = 0.3})
	end
	linger(rig, root, 4 + math.random() * 4, keep, true)
	-- Cuando lo ven, se apaga el ojo y se esfuma
	MrBagModel.SetEyeGlow(rig, false)
	fadeOut(rig, 0.4)
	model:Destroy()
end

-- Una silueta pasa por la banqueta, detras de la ventanilla
local function glimpseWindowPass(keep)
	local model, rig = build()
	MrBagModel.SetEyeGlow(rig, false)
	local dirSign = if math.random() < 0.5 then 1 else -1
	local from = Vector3.new(-12 * dirSign, 0, -13)
	local to = Vector3.new(12 * dirSign, 0, -13)
	local duration = 3.4
	local started = os.clock()
	model.Parent = workspace
	Sounds.Play("BagRustle", soundAnchor(rig), {Volume = 0.5})
	while keep() do
		local a = (os.clock() - started) / duration
		if a >= 1 then
			break
		end
		local p = from:Lerp(to, a)
		MrBagModel.Pose(rig, CFrame.lookAt(p, p + (to - from).Unit), {Time = os.clock(), Agitation = 0.3, Tilt = 0.4, Walk = 1})
		RunService.Heartbeat:Wait()
	end
	model:Destroy()
end

-- Golpes en la reja y no hay nadie
local function glimpseKnock()
	StoreService.Knock(3)
end

-- Su cara en el fondo de la bodega o del cuarto frio, vista por la puerta abierta
local function glimpseRoom(keep)
	local options = {}
	local spots = {
		Bodega = Vector3.new(-20.5, 0, 6.5),
		Cooler = Vector3.new(20.3, 0, -2.3),
	}
	for room, spot in pairs(spots) do
		if StoreService.IsDoorOpen(room) then
			local someoneInside = false
			for _, entry in ipairs(PlayerService.Alive()) do
				if StoreService.RegionOf(entry.Root.Position) == room then
					someoneInside = true
				end
			end
			if not someoneInside then
				table.insert(options, {Room = room, Spot = spot})
			end
		end
	end
	if #options == 0 then
		glimpseKnock()
		return
	end
	local pick = options[math.random(1, #options)]
	local model, rig = build()
	local door = StoreService.DoorPoint(pick.Room)
	local root = CFrame.lookAt(pick.Spot, Vector3.new(door.X, 0, door.Z))
	MrBagModel.Pose(rig, root, {Time = os.clock()})
	model.Parent = workspace
	Sounds.Play("BagBreath", soundAnchor(rig), {Volume = 0.35})
	linger(rig, root, 1.5 + math.random() * 1.5, function()
		return keep() and StoreService.IsDoorOpen(pick.Room)
	end, true)
	fadeOut(rig, 0.25)
	model:Destroy()
end

-- Un susurro detras de alguien
local function glimpseWhisper()
	local alive = PlayerService.Alive()
	if #alive == 0 then
		return
	end
	local target = alive[math.random(1, #alive)].Root
	local p = Instance.new("Part")
	p.Name = "Whisper"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = target.CFrame * CFrame.new(0, 1.2, 2.5)
	p.Parent = workspace
	Sounds.Play("Whisper", p)
	task.delay(5, function()
		p:Destroy()
	end)
end

local GLIMPSES = {
	{Fn = glimpseKnock, MinNight = 1, Weight = 2},
	{Fn = glimpseStreet, MinNight = 1, Weight = 3},
	{Fn = glimpseWhisper, MinNight = 1, Weight = 2},
	{Fn = glimpseWindowPass, MinNight = 2, Weight = 3},
	{Fn = glimpseRoom, MinNight = 3, Weight = 3},
}

local function pickGlimpse(nightNumber)
	local total = 0
	for _, g in ipairs(GLIMPSES) do
		if nightNumber >= g.MinNight then
			total = total + g.Weight
		end
	end
	local r = math.random() * total
	for _, g in ipairs(GLIMPSES) do
		if nightNumber >= g.MinNight then
			r = r - g.Weight
			if r <= 0 then
				return g.Fn
			end
		end
	end
	return glimpseKnock
end

-- Corre toda la noche. Cada noche las apariciones son mas seguidas. Nunca durante una persecucion.
function MrBagService.Ambient(nightNumber, isRunning, isChasing)
	local function keep()
		return isRunning() and not isChasing()
	end
	-- La primera tarda un poco, para no pisar el primer susto
	local gap = 20 + math.random() * 10
	while isRunning() do
		local untilTime = os.clock() + gap
		while os.clock() < untilTime and isRunning() do
			task.wait(0.5)
		end
		if not isRunning() then
			break
		end
		if not isChasing() then
			local ok, err = pcall(pickGlimpse(nightNumber), keep)
			if not ok then
				warn("Mr. Bag glimpse failed: " .. tostring(err))
			end
		end
		local base = math.max(8, 32 - nightNumber * 5)
		gap = base + math.random() * 12
	end
end

return MrBagService
