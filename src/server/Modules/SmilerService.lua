-- SmilerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > SmilerService
-- The Smiler: un hombre palido y altisimo con una sonrisa enorme. Solo se mueve cuando NADIE lo esta mirando
-- (luz roja, luz verde). Se acerca al jugador mas cercano; si lo toca, ese jugador queda atrapado.
-- Se va cuando alguien restaura la luz en la caja de fusibles (aviso "Restore power", 3 segundos sosteniendo)
-- mientras los demas lo vigilan. Con un solo jugador se puede: camina de espaldas mirandolo hasta la caja.
--
-- "Mirarlo": MonsterClient manda cada 0.2 s si la camara lo ve (RemoteEvent Remotes.MonsterLook). El servidor
-- no se fia: comprueba la distancia, que lo que dice la camara coincida con donde esta y tira un rayo desde la
-- cabeza del jugador. Si un cliente no manda nada, se usa hacia donde mira el cuerpo del jugador.

local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared:WaitForChild("Sounds"))
local SmilerModel = require(Shared:WaitForChild("SmilerModel"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local MrBagService = require(Modules:WaitForChild("MrBagService"))

local SmilerService = {}

local TAG = "Smiler"
local CATCH_DISTANCE = 2.8
local MAX_WATCH_DISTANCE = 90
local REPORT_FRESH = 1.0         -- segundos que vale el ultimo reporte de un cliente
local MIN_LOOK_DOT = 0.3         -- lo que dice la camara tiene que apuntar mas o menos hacia el
local PASS_TRANSPARENCY = 0.3    -- el vidrio y lo transparente no tapan la vista
local HOLD_TIME = 3
local GRACE = 2.5                -- tras aparecer se queda quieto un momento
local MAX_DURATION = 100

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

---------------------------------------------------------------------
-- Quien lo esta mirando
---------------------------------------------------------------------
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local lookEvent = remotes:FindFirstChild("MonsterLook")
if not lookEvent then
	lookEvent = Instance.new("RemoteEvent")
	lookEvent.Name = "MonsterLook"
	lookEvent.Parent = remotes
end

local reports = {} -- [player] = {T, Visible, Look}

lookEvent.OnServerEvent:Connect(function(player, visible, look)
	if type(visible) ~= "boolean" then
		return
	end
	local dir = nil
	if typeof(look) == "Vector3" and look.Magnitude > 0.5 and look.Magnitude < 1.5 and look == look then
		dir = look.Unit
	end
	reports[player] = {T = os.clock(), Visible = visible, Look = dir}
end)

game:GetService("Players").PlayerRemoving:Connect(function(player)
	reports[player] = nil
end)

-- ¿Hay linea de vista entre dos puntos? Los vidrios y los modelos con Humanoid no tapan.
local function lineOfSight(from, to, ignore)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = table.clone(ignore)
	local origin = from
	for _ = 1, 6 do
		params.FilterDescendantsInstances = list
		local dir = to - origin
		if dir.Magnitude < 0.6 then
			return true
		end
		local hit = workspace:Raycast(origin, dir, params)
		if not hit then
			return true
		end
		local inst = hit.Instance
		local passable = inst.Transparency >= PASS_TRANSPARENCY
		if not passable then
			local m = inst:FindFirstAncestorOfClass("Model")
			passable = m ~= nil and m:FindFirstChildOfClass("Humanoid") ~= nil
		end
		if not passable then
			return false
		end
		table.insert(list, inst)
		origin = hit.Position + dir.Unit * 0.05
	end
	return false
end

-- ¿Este jugador lo ve ahora?
local function watchedBy(entry, model, rig)
	local player, root = entry.Player, entry.Root
	local char = player.Character
	local headPart = char and char:FindFirstChild("Head")
	local origin = if headPart and headPart:IsA("BasePart") then headPart.Position else root.Position + Vector3.new(0, 1.5, 0)
	local head = SmilerModel.HeadPosition(rig)
	local chest = head - Vector3.new(0, 3.2, 0)
	local toHead = head - origin
	if toHead.Magnitude > MAX_WATCH_DISTANCE or toHead.Magnitude < 0.1 then
		return toHead.Magnitude < 0.1
	end
	local rep = reports[player]
	if rep and os.clock() - rep.T < REPORT_FRESH and rep.Look then
		if not rep.Visible then
			return false
		end
		if rep.Look:Dot(toHead.Unit) < MIN_LOOK_DOT then
			return false
		end
	else
		-- Sin reporte del cliente: cuenta hacia donde mira el cuerpo
		local look = flat(root.CFrame.LookVector)
		local to = flat(toHead)
		if look.Magnitude < 0.1 or to.Magnitude < 0.1 or look.Unit:Dot(to.Unit) < 0.55 then
			return false
		end
	end
	local ignore = {model}
	if char then
		table.insert(ignore, char)
	end
	return lineOfSight(origin, head, ignore) or lineOfSight(origin, chest, ignore)
end

-- Devuelve cuantos jugadores vivos lo estan mirando
local function watchers(model, rig)
	local n = 0
	for _, entry in ipairs(PlayerService.Alive()) do
		if watchedBy(entry, model, rig) then
			n = n + 1
		end
	end
	return n
end

---------------------------------------------------------------------
-- Ayudas
---------------------------------------------------------------------
local function build()
	local model, rig = SmilerModel.Build()
	model.Name = "TheSmiler"
	CollectionService:AddTag(model, TAG)
	return model, rig
end

local function soundAnchor(rig)
	if rig.HeadPart then
		return rig.HeadPart
	end
	return rig.Parts[1] and rig.Parts[1].Part
end

local function notifyAll(text)
	local notify = remotes:FindFirstChild("Notify")
	if notify then
		notify:FireAllClients(text)
	end
end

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

local function fade(rig, model, from, to, seconds)
	local steps = math.max(1, math.floor(seconds / 0.04))
	for i = 1, steps do
		if not model.Parent then
			return
		end
		SmilerModel.SetFade(rig, from + (to - from) * i / steps)
		task.wait(0.04)
	end
end

---------------------------------------------------------------------
-- La caja de fusibles
---------------------------------------------------------------------
local fuse = nil -- {Part, Prompt, Lamp}
local currentRun = nil

local function firstPart(inst)
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") and inst.PrimaryPart then
		return inst.PrimaryPart
	end
	return inst:FindFirstChildWhichIsA("BasePart", true)
end

-- Caja con puerta, palanca roja y una lucecita; mira hacia dentro del cuarto (-Z local)
local function buildFuseVisual(parent, cf)
	local model = Instance.new("Model")
	model.Name = "FuseBoxModel"
	local function piece(name, size, offset, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf * offset
		p.Color = color
		p.Material = material or Enum.Material.Metal
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Parent = model
		return p
	end
	piece("Body", Vector3.new(1.8, 2.5, 0.5), CFrame.new(), Color3.fromRGB(78, 82, 86))
	piece("Door", Vector3.new(1.55, 2.2, 0.1), CFrame.new(0, 0, -0.3), Color3.fromRGB(104, 108, 112))
	piece("Lever", Vector3.new(0.14, 0.8, 0.14), CFrame.new(0.3, 0.1, -0.42) * CFrame.Angles(0, 0, -0.5), Color3.fromRGB(170, 30, 30), Enum.Material.SmoothPlastic)
	piece("Warning", Vector3.new(0.9, 0.35, 0.03), CFrame.new(-0.2, 0.85, -0.37), Color3.fromRGB(215, 190, 40), Enum.Material.SmoothPlastic)
	local lamp = piece("Lamp", Vector3.new(0.2, 0.2, 0.1), CFrame.new(-0.55, -0.7, -0.4), Color3.fromRGB(90, 12, 12), Enum.Material.SmoothPlastic)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 50, 40)
	light.Range = 7
	light.Brightness = 0.8
	light.Enabled = false
	light.Parent = lamp
	model.Parent = parent
	return model, lamp, light
end

local function ensureFuse()
	if fuse and fuse.Part and fuse.Part.Parent then
		return fuse
	end
	fuse = nil
	local store = workspace:FindFirstChild("Store")
	if not store then
		return nil
	end
	local markers = store:FindFirstChild("Markers")
	local found = (markers and markers:FindFirstChild("FuseBox")) or store:FindFirstChild("FuseBox")
	local bodega = store:FindFirstChild("Rooms") and store.Rooms:FindFirstChild("Bodega")
	local zone = bodega and bodega:FindFirstChild("Zone")
	local part = found and firstPart(found)
	local lamp, light = nil, nil

	local function inwardFrom(pos)
		local dir = if zone then flat(zone.Position - pos) else Vector3.zero
		return if dir.Magnitude > 1 then dir.Unit else Vector3.new(0, 0, -1)
	end

	if part then
		-- La caja la puso el mapa. Si es solo un marcador invisible, se le pone una caja encima.
		local isMarker = part.Transparency >= 0.9 and not (found:IsA("Model") and #found:GetDescendants() > 3)
		if isMarker and not store:FindFirstChild("FuseBoxModel") then
			local inward = inwardFrom(part.Position)
			local _, l, lt = buildFuseVisual(store, CFrame.lookAt(part.Position, part.Position + inward))
			lamp, light = l, lt
		end
	elseif zone then
		-- Sin caja en el mapa: en la pared del fondo de la bodega (la opuesta a la puerta)
		local doorPos = StoreService.DoorPoint("Bodega")
		local half = zone.Size / 2
		local localDoor = if doorPos then zone.CFrame:PointToObjectSpace(doorPos) else Vector3.new(0, 0, half.Z)
		local alongX = math.abs(localDoor.X) / math.max(half.X, 0.1) >= math.abs(localDoor.Z) / math.max(half.Z, 0.1)
		local offset
		if alongX then
			offset = Vector3.new(-math.sign(localDoor.X == 0 and 1 or localDoor.X) * (half.X - 0.5), 0, 0)
		else
			offset = Vector3.new(0, 0, -math.sign(localDoor.Z == 0 and 1 or localDoor.Z) * (half.Z - 0.5))
		end
		local world = zone.CFrame:PointToWorldSpace(offset)
		local pos = Vector3.new(world.X, 5, world.Z)
		local _, l, lt = buildFuseVisual(store, CFrame.lookAt(pos, pos + inwardFrom(pos)))
		lamp, light = l, lt
		part = store:FindFirstChild("FuseBoxModel") and store.FuseBoxModel:FindFirstChild("Body")
	end
	if not part then
		return nil
	end
	if not light and store:FindFirstChild("FuseBoxModel") then
		lamp = store.FuseBoxModel:FindFirstChild("Lamp")
		light = lamp and lamp:FindFirstChildOfClass("PointLight")
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RestorePowerPrompt"
	prompt.ActionText = "Restore power"
	prompt.ObjectText = "Fuse box"
	prompt.HoldDuration = HOLD_TIME
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Enabled = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		local run = currentRun
		if run and not run.Restored and PlayerService.InMatch(player) and not PlayerService.IsCaught(player) then
			run.Restored = true
			run.By = player
		end
	end)
	local lastWarn = 0
	prompt.PromptButtonHoldBegan:Connect(function(player)
		local now = os.clock()
		if currentRun and now - lastWarn > 4 then
			lastWarn = now
			notifyAll(player.DisplayName .. " is restoring the power. Keep your eyes on it!")
		end
	end)
	fuse = {Part = part, Prompt = prompt, Lamp = lamp, Light = light}
	return fuse
end

local function setFuseActive(on)
	local f = ensureFuse()
	if not f then
		return
	end
	f.Prompt.Enabled = on
	if f.Light then
		f.Light.Enabled = on
	end
	if f.Lamp then
		f.Lamp.Color = if on then Color3.fromRGB(255, 50, 40) else Color3.fromRGB(90, 12, 12)
		f.Lamp.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

---------------------------------------------------------------------
-- Donde aparece
---------------------------------------------------------------------
-- Entra por el punto de entrada mas lejano a los jugadores (nadie lo ve llegar)
local function pickSpawn()
	local points = {}
	local store = workspace:FindFirstChild("Store")
	local folder = store and store:FindFirstChild("Entries")
	if folder then
		for _, e in ipairs(folder:GetChildren()) do
			local inside = e:FindFirstChild("Inside", true)
			if inside and inside:IsA("BasePart") then
				table.insert(points, flat(inside.Position))
			end
		end
	end
	local bagEntry = StoreService.Marker("BagEntry")
	if bagEntry then
		table.insert(points, flat(bagEntry.Position))
	end
	local best, bestDist = nil, -1
	for _, p in ipairs(points) do
		local _, d = nearestHead(p)
		d = d or 50
		if d > bestDist then
			best, bestDist = p, d
		end
	end
	return best or Vector3.new(0, 0, 0)
end

function SmilerService.SpeedFor(night, mode)
	return 6.5 + 0.5 * math.max(0, (night or 3) - 3) + 0.3 * ((mode or 1) - 1)
end

---------------------------------------------------------------------
-- Visita: se queda hasta que le restauran la luz
---------------------------------------------------------------------
-- opts: {Speed, Duration, OnCatch = function(player), ShouldStop = function() -> bool}
-- Devuelve "restored", "timeout" o "stopped". Bloquea hasta que se va.
function SmilerService.Run(opts)
	local model, rig = build()
	local run = {Restored = false}
	currentRun = run
	local speed = opts.Speed or SmilerService.SpeedFor(3, 1)
	local duration = opts.Duration or MAX_DURATION

	local pos = pickSpawn()
	local firstTarget = nearestHead(pos)
	local heading = if firstTarget and flat(firstTarget - pos).Magnitude > 0.1 then flat(firstTarget - pos).Unit else Vector3.new(0, 0, 1)
	SmilerModel.SetFade(rig, 1)
	SmilerModel.Pose(rig, CFrame.lookAt(pos, pos + heading), {Time = 0, Frozen = false})
	model.Parent = workspace
	setFuseActive(true)
	StoreService.Flicker(10)
	Sounds.Play("LightZap", soundAnchor(rig), {PlaybackSpeed = 0.6})
	task.spawn(fade, rig, model, 1, 0, 0.9)

	local staticSound = Sounds.Loop("SmilerStatic", soundAnchor(rig), {Volume = 0.5})
	local staticOn = true
	local started = os.clock()
	local vel = Vector3.zero
	local animT = 0
	local stepDist = 0
	local nextGiggle = started + 3
	local lastHaunt = false
	local result = "timeout"

	local ok, err = pcall(function()
		while true do
			local dt = RunService.Heartbeat:Wait()
			local now = os.clock()
			if opts.ShouldStop and opts.ShouldStop() then
				result = "stopped"
				return
			end
			if run.Restored then
				result = "restored"
				return
			end
			if now - started > duration then
				result = "timeout"
				return
			end

			local watched = watchers(model, rig) > 0
			local canMove = not watched and now - started >= GRACE

			-- Jugador visible mas cercano (los que estan tras una puerta cerrada se salvan)
			local best, bestDist = nil, math.huge
			for _, entry in ipairs(PlayerService.Alive()) do
				if not StoreService.IsHidden(entry.Root.Position, pos) then
					local d = (flat(entry.Root.Position) - pos).Magnitude
					if d < bestDist then
						best, bestDist = entry, d
					end
				end
			end

			local want = Vector3.zero
			if canMove and best then
				local targetPos = flat(best.Root.Position)
				local myRegion = StoreService.RegionOf(pos) or "Door"
				local targetRegion = StoreService.RegionOf(targetPos)
				local goal = targetPos
				if targetRegion and myRegion ~= "Door" and targetRegion ~= myRegion then
					local room = if targetRegion ~= "Shop" then targetRegion else myRegion
					local doorPos = StoreService.DoorPoint(room)
					if doorPos then
						goal = flat(doorPos)
					end
				end
				local toGoal = goal - pos
				if toGoal.Magnitude > 0.05 then
					want = toGoal.Unit * math.min(speed, toGoal.Magnitude / math.max(dt, 1 / 240))
				end
			end

			-- Luz roja: si lo miran se queda clavado donde esta. Luz verde: arranca rapido pero no de golpe.
			if watched then
				vel = Vector3.zero
			else
				vel = vel:Lerp(want, 1 - math.exp(-dt * 10))
			end
			local before = pos
			local step = vel * dt
			for _, try in ipairs({step, Vector3.new(step.X, 0, 0), Vector3.new(0, 0, step.Z)}) do
				if try.Magnitude > 0 and MrBagService.CanStand(pos + try, pos) then
					pos = pos + try
					break
				end
			end
			local speedNow = (pos - before).Magnitude / math.max(dt, 1 / 240)
			local moving = speedNow > 0.4 and not watched
			if moving then
				animT = animT + dt
				local dir = flat(pos - before)
				if dir.Magnitude > 0.0001 then
					local goalDir = dir.Unit
					local ang = math.atan2(heading.X * goalDir.Z - heading.Z * goalDir.X, heading.X * goalDir.X + heading.Z * goalDir.Z)
					local a = math.clamp(ang, -6 * dt, 6 * dt)
					local c, s = math.cos(a), math.sin(a)
					heading = Vector3.new(heading.X * c - heading.Z * s, 0, heading.X * s + heading.Z * c).Unit
				end
			end

			-- Sonido: estatica y risitas solo mientras se mueve; congelado, silencio total
			if staticSound then
				if moving ~= staticOn then
					staticOn = moving
					if moving then
						staticSound:Resume()
					else
						staticSound:Pause()
					end
				end
			end
			if moving then
				stepDist = stepDist + speedNow * dt
				if stepDist >= 3.8 then
					stepDist = stepDist - 3.8
					Sounds.Play("Footstep", soundAnchor(rig), {Volume = 0.3, PlaybackSpeed = 1.15})
				end
				if now >= nextGiggle then
					nextGiggle = now + 2.2 + math.random() * 2.5
					Sounds.Play("SmilerLaugh", soundAnchor(rig), {Volume = 0.55, PlaybackSpeed = 0.95 + math.random() * 0.1})
				end
				StoreService.HauntLights(pos, 14)
				lastHaunt = true
			elseif lastHaunt then
				lastHaunt = false
				StoreService.HauntLights(nil)
			end

			-- Lo atrapa solo si llega a tocar a alguien (y solo llega si nadie lo miraba)
			if moving and best and bestDist < CATCH_DISTANCE then
				opts.OnCatch(best.Player)
			end

			local look = nearestHead(pos)
			SmilerModel.Pose(rig, CFrame.lookAt(pos, pos + heading), {
				Time = animT,
				Walk = math.clamp(speedNow / math.max(1, speed), 0, 1),
				Speed = if moving then speedNow else 0,
				Frozen = watched,
				LookAt = look,
				Tilt = math.sin(animT * 1.9) * 0.28,
				Agitation = 0.15,
			})
		end
	end)

	-- Se va
	if staticSound then
		staticSound:Destroy()
	end
	setFuseActive(false)
	currentRun = nil
	StoreService.HauntLights(nil)
	if result == "restored" then
		StoreService.Flicker(8)
		notifyAll("Power restored! The Smiler is gone.")
	else
		StoreService.Flicker(4)
	end
	Sounds.Play("LightZap", soundAnchor(rig), {PlaybackSpeed = 0.5})
	if model.Parent then
		fade(rig, model, 0, 1, 0.6)
	end
	model:Destroy()
	if not ok then
		error(err, 0)
	end
	return result
end

---------------------------------------------------------------------
-- Apariciones de lejos: noches 3 a 5, sin atacar. Desaparece apenas lo miran.
---------------------------------------------------------------------
-- Lo deja parado en pos mirando a faceDir hasta que lo vean, keep() sea false o pasen maxSeconds
local function glimpse(pos, faceDir, keep, maxSeconds)
	local model, rig = build()
	local root = CFrame.lookAt(pos, pos + faceDir)
	SmilerModel.SetFade(rig, 1)
	SmilerModel.Pose(rig, root, {Time = 0})
	model.Parent = workspace
	task.spawn(fade, rig, model, 1, 0, 0.5)
	Sounds.Play("LightZap", soundAnchor(rig), {Volume = 0.25, PlaybackSpeed = 0.6})
	local started = os.clock()
	local seen = 0
	local seenIt = false
	while os.clock() - started < maxSeconds and keep() do
		local dt = RunService.Heartbeat:Wait()
		-- Un parpadeo no cuenta: tiene que verlo medio segundo
		if os.clock() - started > 0.6 and watchers(model, rig) > 0 then
			seen = seen + dt
			if seen > 0.35 then
				seenIt = true
				break
			end
		else
			seen = math.max(0, seen - dt)
		end
		SmilerModel.Pose(rig, root, {Time = 0, LookAt = nearestHead(pos), Tilt = 0.25})
	end
	if seenIt then
		-- Se esfuma en cuanto lo miran
		Sounds.Play("LightZap", soundAnchor(rig), {Volume = 0.5, PlaybackSpeed = 1.4})
		StoreService.Flicker(3)
		fade(rig, model, 0, 1, 0.12)
	else
		fade(rig, model, 0, 1, 0.4)
	end
	model:Destroy()
end

-- Parado detras del vecino que esta en la ventanilla
local function glimpseWindow(keep)
	local spot = StoreService.Marker("CustomerSpot")
	local store = workspace:FindFirstChild("Store")
	local shop = store and store:FindFirstChild("Zones") and store.Zones:FindFirstChild("Shop")
	if not spot then
		return
	end
	local toShop = if shop then flat(shop.Position - spot.Position) else Vector3.new(0, 0, 1)
	toShop = if toShop.Magnitude > 0.1 then toShop.Unit else Vector3.new(0, 0, 1)
	local side = Vector3.new(-toShop.Z, 0, toShop.X) * (if math.random() < 0.5 then 1 else -1)
	local pos = flat(spot.Position) - toShop * 3.4 + side * 1.7
	glimpse(pos, toShop, keep, 6)
end

-- Al fondo de la tienda, lejos pero a la vista de alguien
local function glimpseHall(keep)
	local store = workspace:FindFirstChild("Store")
	local zone = store and store:FindFirstChild("Zones") and store.Zones:FindFirstChild("Shop")
	if not zone then
		return
	end
	local players = PlayerService.Alive()
	if #players == 0 then
		return
	end
	local half = zone.Size / 2
	local overlap = OverlapParams.new()
	for _ = 1, 14 do
		local lp = Vector3.new((math.random() * 2 - 1) * (half.X - 2), 0, (math.random() * 2 - 1) * (half.Z - 2))
		local world = zone.CFrame:PointToWorldSpace(lp)
		local p = Vector3.new(world.X, 0, world.Z)
		local okPoint, viewer = false, nil
		for _, entry in ipairs(players) do
			local d = (flat(entry.Root.Position) - p).Magnitude
			if d > 14 and d < 60 and lineOfSight(entry.Root.Position + Vector3.new(0, 1.5, 0), p + Vector3.new(0, 6, 0), {entry.Player.Character}) then
				okPoint, viewer = true, entry
			end
			if d < 12 then
				okPoint = false
				break
			end
		end
		if okPoint then
			-- Que no quede metido dentro de un mueble
			local blocked = false
			for _, part in ipairs(workspace:GetPartBoundsInBox(CFrame.new(p + Vector3.new(0, 3, 0)), Vector3.new(1.4, 5, 1.4), overlap)) do
				if part.CanCollide and part.Transparency < 0.9 and part.Size.Y > 0.6 then
					blocked = true
					break
				end
			end
			if not blocked then
				local face = flat(viewer.Root.Position - p)
				glimpse(p, if face.Magnitude > 0.1 then face.Unit else Vector3.new(0, 0, 1), keep, 7)
				return
			end
		end
	end
end

-- Corre toda la noche (solo noches 3 a 5). Nunca durante una visita.
-- hasCustomer(): true si hay un vecino en la ventanilla (para aparecer detras de el)
function SmilerService.Ambient(nightNumber, isRunning, isChasing, hasCustomer)
	if nightNumber < 3 then
		return
	end
	local function keep()
		return isRunning() and not isChasing()
	end
	local gap = 28 + math.random() * 10
	while isRunning() do
		local untilTime = os.clock() + gap
		while os.clock() < untilTime and isRunning() do
			task.wait(0.5)
		end
		if not isRunning() then
			break
		end
		if not isChasing() then
			local fn = if hasCustomer and hasCustomer() and math.random() < 0.6 then glimpseWindow else glimpseHall
			local ok, err = pcall(fn, keep)
			if not ok then
				warn("Smiler glimpse failed: " .. tostring(err))
			end
		end
		gap = math.max(16, 44 - (nightNumber - 3) * 8) + math.random() * 14
	end
end

return SmilerService
