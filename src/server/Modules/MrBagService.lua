-- MrBagService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > MrBagService
-- The Hollow Man irrumpe en la tienda por una entrada al azar (rompe la ventana lateral, revienta la puerta trasera,
-- cae del ducto del techo o arranca la cortina), persigue al jugador mas cercano, retrocede con la linterna
-- y no entra a un cuarto si tiene la puerta cerrada. Durante la noche tambien acecha y desaparece.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local MrBagModel = require(Shared:WaitForChild("MrBagModel"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local GameRandom = require(Modules:WaitForChild("GameRandom"))
-- Todo el azar de The Hollow Man sale del Random de la partida (semilla nueva en cada partida), no del math.random global
local math = GameRandom.Math

local MrBagService = {}

local HAUNT_RADIUS = 12
local ENTRY_NAMES = {"SideWindow", "BackDoor", "Vent", "FrontShutter"}
local ENTRY_MESSAGES = {
	SideWindow = "Something smashed through the side window!",
	BackDoor = "Something kicked in the back door!",
	Vent = "Something crawled out of the ceiling vent!",
	FrontShutter = "Something tore through the front gate!",
}

local lastEntries = {}   -- ultimas entradas usadas (la mas nueva primero), para no repetir
local planSeed = nil      -- semilla de la partida a la que pertenecen lastEntries, lastGlimpse y glimpseBias

-- Una partida nueva (semilla distinta) empieza sin historial y con otros gustos de apariciones
local function syncMatch()
	local seed = GameRandom.Seed()
	if planSeed ~= seed then
		planSeed = seed
		lastEntries = {}
		MrBagService.ResetMatchState()
	end
end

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

-- Aparece de a poco (en vez de pegarse de golpe). Lo deja invisible ahora y lo funde en segundo plano.
local function appear(rig, seconds)
	MrBagModel.SetFade(rig, 1)
	task.spawn(function()
		local steps = math.max(1, math.floor(seconds / 0.04))
		for i = 1, steps do
			if not rig.Model.Parent then
				return
			end
			MrBagModel.SetFade(rig, 1 - i / steps)
			task.wait(0.04)
		end
	end)
end

-- Gira un vector plano hacia otro, a lo mucho maxRad radianes (giro suave en vez de volteo instantaneo)
local function turnToward(cur, goal, maxRad)
	local ang = math.atan2(cur.X * goal.Z - cur.Z * goal.X, cur.X * goal.X + cur.Z * goal.Z)
	local a = math.clamp(ang, -maxRad, maxRad)
	local c, s = math.cos(a), math.sin(a)
	local v = Vector3.new(cur.X * c - cur.Z * s, 0, cur.X * s + cur.Z * c)
	return if v.Magnitude > 0.001 then v.Unit else cur
end

local function easeCurve(kind, t)
	if kind == "smooth" then
		return t * t * (3 - 2 * t)
	elseif kind == "in" then
		return t * t
	end
	return t
end

local TURN_RATE = 4.2     -- radianes por segundo al perseguir
local TURN_RATE_FAST = 7  -- al abalanzarse o retroceder por la linterna
local ACCEL = 6           -- que tan rapido alcanza la velocidad que quiere (mayor = mas brusco)
local STRIDE = 4.4        -- studs entre pisadas

local function notifyAll(text)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local notify = remotes and remotes:FindFirstChild("Notify")
	if notify then
		notify:FireAllClients(text)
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

-- Cabeza del jugador vivo mas cercano (para que la mire)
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

-- Lo deja quieto (respira, mira al jugador) mientras keep() sea true.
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

-- Mueve el modelo de a hasta b (con y) mirando hacia donde va. arc = cuanto sube a la mitad del camino.
-- opts.Ease: "smooth" (arranca y frena suave), "in" (acelera como cayendo) o nada (velocidad constante).
-- Devuelve la velocidad y la direccion con que termino, para que la persecucion siga sin tirones.
local function travel(rig, a, b, seconds, opts)
	opts = opts or {}
	local started = os.clock()
	local dir = flat(b - a)
	local face = if dir.Magnitude > 0.05 then dir.Unit else (opts.Face or Vector3.new(0, 0, 1))
	local heading = opts.StartFace or face
	local lastP, lastT = a, started
	local speed = 0
	while true do
		local now = os.clock()
		local e = (now - started) / seconds
		local t = math.clamp(e, 0, 1)
		local k = easeCurve(opts.Ease, t)
		local p = a:Lerp(b, k) + Vector3.new(0, math.sin(t * math.pi) * (opts.Arc or 0), 0)
		local dt = math.max(now - lastT, 1 / 240)
		-- Velocidad real sobre el piso, suavizada (con ella se sincroniza el caminado)
		speed = speed + ((flat(p - lastP).Magnitude / dt) - speed) * math.min(1, dt * 8)
		lastP, lastT = p, now
		heading = turnToward(heading, face, TURN_RATE_FAST * dt)
		-- Si no avanza por el piso (cae del ducto) la velocidad no cuenta para las piernas
		local legSpeed = if (opts.Walk or 1) <= 0 then 0 else speed
		MrBagModel.Pose(rig, CFrame.lookAt(p, p + heading), {
			Time = now,
			Agitation = opts.Agitation or 0.7,
			Walk = opts.Walk or 1,
			Speed = legSpeed,
			Lean = (opts.Lean or 0) * math.sin(t * math.pi),
			Tilt = opts.Tilt or 0,
			LookAt = nearestHead(p),
		})
		if t >= 1 or (opts.ShouldStop and opts.ShouldStop()) then
			break
		end
		RunService.Heartbeat:Wait()
	end
	return speed, heading
end

---------------------------------------------------------------------
-- Entradas (Store.Entries las arma el mapa)
---------------------------------------------------------------------
local originals = setmetatable({}, {__mode = "k"}) -- [part] = {CFrame, Transparency, CanCollide, Anchored}

local function remember(part)
	if not originals[part] then
		originals[part] = {CFrame = part.CFrame, Transparency = part.Transparency, CanCollide = part.CanCollide, Anchored = part.Anchored}
	end
	return originals[part]
end

local function restorePart(part)
	local o = originals[part]
	if o and part.Parent then
		part.Anchored = o.Anchored
		part.AssemblyLinearVelocity = Vector3.zero
		part.AssemblyAngularVelocity = Vector3.zero
		part.CFrame = o.CFrame
		part.Transparency = o.Transparency
		part.CanCollide = o.CanCollide
	end
end

local function markerPos(model, name)
	local m = model and model:FindFirstChild(name, true)
	return m and m:IsA("BasePart") and m.Position or nil
end

-- Devuelve las entradas disponibles: {Name, Model, Outside (Vector3), Inside (Vector3)}
local function entries()
	local list = {}
	local store = workspace:FindFirstChild("Store")
	local folder = store and store:FindFirstChild("Entries")
	if folder then
		for _, name in ipairs(ENTRY_NAMES) do
			local model = folder:FindFirstChild(name)
			local outside, inside = markerPos(model, "Outside"), markerPos(model, "Inside")
			if model and outside and inside then
				table.insert(list, {Name = name, Model = model, Outside = outside, Inside = inside})
			end
		end
	end
	if #list == 0 then
		-- Sin entradas en el mapa: entra por la ventanilla, como antes
		local spot = StoreService.Marker("CustomerSpot")
		local entry = StoreService.Marker("BagEntry")
		if spot and entry then
			table.insert(list, {Name = "FrontShutter", Outside = spot.Position, Inside = entry.Position})
		end
	end
	return list
end

local function pickEntry()
	syncMatch()
	local list = entries()
	-- No repite ninguna de las dos ultimas entradas si quedan otras (con 4 entradas siempre quedan 2)
	local options = {}
	for _, e in ipairs(list) do
		if not table.find(lastEntries, e.Name) then
			table.insert(options, e)
		end
	end
	if #options == 0 then
		for _, e in ipairs(list) do
			if e.Name ~= lastEntries[1] then
				table.insert(options, e)
			end
		end
	end
	if #options == 0 then
		options = list
	end
	local pick = GameRandom.Pick(options)
	if pick then
		table.insert(lastEntries, 1, pick.Name)
		lastEntries[3] = nil
	end
	return pick
end

local function namedParts(model, name)
	local out = {}
	if model then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == name then
				table.insert(out, d)
			end
		end
	end
	return out
end

local function shake(part, seconds, amount)
	local o = remember(part)
	local stop = os.clock() + seconds
	while os.clock() < stop and part.Parent do
		part.CFrame = o.CFrame * CFrame.new((math.random() - 0.5) * amount, (math.random() - 0.5) * amount * 0.5, (math.random() - 0.5) * amount)
		task.wait(0.04)
	end
	if part.Parent then
		part.CFrame = o.CFrame
	end
end

-- Pedazos de vidrio que salen volando hacia adentro y caen al piso
local function spawnShards(glass, inward, debris)
	for _ = 1, math.random(12, 18) do
		local s = Instance.new("Part")
		s.Name = "GlassShard"
		s.Material = Enum.Material.Glass
		s.Color = Color3.fromRGB(200, 225, 235)
		s.Transparency = 0.35
		s.Size = Vector3.new(0.15 + math.random() * 0.45, 0.04, 0.15 + math.random() * 0.4)
		s.CanQuery = false
		s.CanTouch = false
		s.CanCollide = true
		s.Massless = true
		local half = glass.Size / 2
		s.CFrame = glass.CFrame * CFrame.new((math.random() - 0.5) * 2 * half.X, (math.random() - 0.5) * 2 * half.Y, (math.random() - 0.5) * 2 * half.Z)
			* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		s.Parent = workspace
		s.AssemblyLinearVelocity = inward * (8 + math.random() * 10) + Vector3.new((math.random() - 0.5) * 8, 2 + math.random() * 5, (math.random() - 0.5) * 8)
		s.AssemblyAngularVelocity = Vector3.new(math.random() * 20, math.random() * 20, math.random() * 20)
		table.insert(debris, s)
	end
end

-- La puerta gira desde su orilla -Z; elige el sentido que la abre hacia adentro de la tienda
local function doorOpenCF(door, insidePos)
	local closed = remember(door).CFrame
	local half = door.Size.Z / 2
	local best, bestDist = closed, math.huge
	for _, sign in ipairs({1, -1}) do
		local cf = closed * CFrame.new(0, 0, -half) * CFrame.Angles(0, math.rad(105) * sign, 0) * CFrame.new(0, 0, half)
		local d = (cf.Position - insidePos).Magnitude
		if d < bestDist then
			best, bestDist = cf, d
		end
	end
	return best
end

local function windowBars()
	local store = workspace:FindFirstChild("Store")
	local bars = store and store:FindFirstChild("Bars")
	local list = {}
	if bars then
		for _, d in ipairs(bars:GetDescendants()) do
			if d:IsA("BasePart") and d.Size.Y > d.Size.X * 3 then
				table.insert(list, d)
			end
		end
		table.sort(list, function(a, b)
			return math.abs(a.Position.X) < math.abs(b.Position.X)
		end)
	end
	return {list[1], list[2]}
end

-- La secuencia de irrupcion. Deja a The Hollow Man parado en entry.Inside. Devuelve la lista de cosas a restaurar.
local function breakIn(entry, rig, shouldStop)
	local restore = {Parts = {}, Debris = {}}
	local inside = flat(entry.Inside)
	local outside = entry.Outside
	local inward = flat(entry.Inside - entry.Outside)
	inward = if inward.Magnitude > 0.05 then inward.Unit else Vector3.new(0, 0, 1)
	local outsideFeet = Vector3.new(outside.X, 0, outside.Z)

	StoreService.Flicker(12)
	notifyAll(ENTRY_MESSAGES[entry.Name] or "Something got in...")

	if entry.Name == "SideWindow" then
		-- Se ve su silueta detras del vidrio, se queda un instante y lo revienta
		MrBagModel.Pose(rig, CFrame.lookAt(outsideFeet, outsideFeet + inward), {Time = os.clock(), Agitation = 0.8})
		rig.Model.Parent = workspace
		appear(rig, 0.7)
		local glasses = namedParts(entry.Model, "Glass")
		for _, g in ipairs(glasses) do
			task.spawn(shake, g, 0.5, 0.08)
		end
		linger(rig, CFrame.lookAt(outsideFeet, outsideFeet + inward), 0.9, function()
			return not shouldStop()
		end, false)
		for _, g in ipairs(glasses) do
			remember(g)
			table.insert(restore.Parts, g)
			Sounds.Play("GlassBreak", g)
			spawnShards(g, inward, restore.Debris)
			g.Transparency = 1
			g.CanCollide = false
		end
		if #glasses == 0 then
			Sounds.Play("GlassBreak", soundAnchor(rig))
		end
		StoreService.Flicker(6)
		-- Trepa por el hueco: sube un poco, se inclina y cae adentro
		-- (se agacha, se apoya en el marco y se deja caer: el arco y la inclinacion van suaves de punta a punta)
		restore.EndSpeed, restore.EndFace = travel(rig, outsideFeet, inside, 1.6, {Arc = 1.4, Lean = 0.8, Walk = 0.6, Ease = "smooth", ShouldStop = shouldStop})
	elseif entry.Name == "BackDoor" then
		local door = entry.Model:FindFirstChild("Door", true)
		MrBagModel.Pose(rig, CFrame.lookAt(outsideFeet, outsideFeet + inward), {Time = os.clock(), Agitation = 0.9})
		rig.Model.Parent = workspace
		appear(rig, 0.5)
		if door then
			remember(door)
			table.insert(restore.Parts, door)
			for _ = 1, 2 do
				if shouldStop() then
					break
				end
				Sounds.Play("Knock", door, {PlaybackSpeed = 0.7, Volume = 1})
				shake(door, 0.35, 0.25)
				task.wait(0.45)
			end
			Sounds.Play("DoorBurst", door)
			door.CanCollide = false -- reventada: no estorba el paso (restorePart la devuelve al reponer)
			TweenService:Create(door, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {CFrame = doorOpenCF(door, entry.Inside)}):Play()
		else
			Sounds.Play("DoorBurst", soundAnchor(rig))
		end
		StoreService.Flicker(6)
		restore.EndSpeed, restore.EndFace = travel(rig, outsideFeet, inside, 1.3, {Walk = 1, Lean = 0.15, Ease = "smooth", ShouldStop = shouldStop})
	elseif entry.Name == "Vent" then
		local cover = entry.Model:FindFirstChild("Cover", true)
		if cover then
			remember(cover)
			table.insert(restore.Parts, cover)
			Sounds.Play("VentRattle", cover)
			shake(cover, 1.1, 0.12)
			Sounds.Play("Knock", cover, {PlaybackSpeed = 1.4, Volume = 0.8})
			cover.Anchored = false
			cover.AssemblyAngularVelocity = Vector3.new(math.random() * 6, math.random() * 6, math.random() * 6)
		else
			Sounds.Play("VentRattle", soundAnchor(rig))
		end
		StoreService.Flicker(6)
		-- Cae del techo con los pies por delante, despacio al principio
		local top = Vector3.new(inside.X, math.max(outside.Y, 10), inside.Z)
		MrBagModel.Pose(rig, CFrame.lookAt(top, top + inward), {Time = os.clock(), Agitation = 1})
		rig.Model.Parent = workspace
		appear(rig, 0.35)
		-- Primero se asoma y se deja colgar, luego cae acelerando (como cayendo de verdad)
		travel(rig, top, top - Vector3.new(0, 0.8, 0), 0.5, {Walk = 0, Agitation = 1, Face = inward, Lean = 0.3, Ease = "smooth", ShouldStop = shouldStop})
		restore.EndSpeed, restore.EndFace = travel(rig, top - Vector3.new(0, 0.8, 0), inside, 0.9, {Walk = 0, Agitation = 1, Face = inward, Ease = "in", ShouldStop = shouldStop})
		Sounds.Play("Footstep", soundAnchor(rig), {Volume = 0.8, PlaybackSpeed = 0.5})
		restore.EndSpeed = 0
	else
		-- FrontShutter: si la cortina esta abajo la arranca; si no, dobla los barrotes y se mete por encima del mostrador
		local shutter = workspace.Store:FindFirstChild("Shutter")
		MrBagModel.Pose(rig, CFrame.lookAt(outsideFeet, outsideFeet + inward), {Time = os.clock(), Agitation = 0.9})
		rig.Model.Parent = workspace
		appear(rig, 0.5)
		Sounds.Play("MetalScreech", shutter or soundAnchor(rig))
		StoreService.Knock(4)
		if shutter and shutter.Size.Y > 2.5 then
			task.wait(0.6)
			StoreService.ShutterUp()
		else
			-- Los dos barrotes del centro se separan hacia los lados
			local bars = windowBars()
			local firstSide = if bars[1] and bars[1].Position.X < 0 then -1 else 1
			for i, bar in ipairs(bars) do
				remember(bar)
				table.insert(restore.Parts, bar)
				local side = if i == 1 then firstSide else -firstSide
				TweenService:Create(bar, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					CFrame = remember(bar).CFrame * CFrame.new(side * 0.7, 0, 0) * CFrame.Angles(0, 0, -side * 0.35),
				}):Play()
			end
		end
		task.wait(0.6)
		StoreService.Flicker(6)
		restore.EndSpeed, restore.EndFace = travel(rig, outsideFeet, inside, 1.8, {Arc = 2.3, Lean = 0.9, Walk = 0.5, Ease = "smooth", ShouldStop = shouldStop})
	end
	return restore
end

local function restoreEntry(restore)
	if not restore then
		return
	end
	for _, d in ipairs(restore.Debris) do
		d:Destroy()
	end
	for _, p in ipairs(restore.Parts) do
		restorePart(p)
	end
end

---------------------------------------------------------------------
-- Persecucion
---------------------------------------------------------------------
-- The Hollow Man se asoma por la ventanilla un momento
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

local function chase(opts, rig, startPos, startFace, startSpeed)
	local pos = flat(startPos)
	local facing = if startFace and flat(startFace).Magnitude > 0.05 then flat(startFace).Unit else Vector3.new(0, 0, 1)
	local heading = facing           -- hacia donde mira el cuerpo (gira suave hacia lo que quiere)
	local vel = facing * (startSpeed or 0) -- velocidad real sobre el piso (sube y baja sin saltos)
	local stepDist = 0

	local moving = true
	local phaseEnds = os.clock() + 1.2
	local tilt, tiltGoal, nod = 0, 0.25, 0
	local nextRustle = os.clock() + 1.5
	local seenTarget = false
	local stareUntil = 0
	local breath = Sounds.Loop("BagBreath", soundAnchor(rig), {Volume = 0.5, PlaybackSpeed = 0.7})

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
			if dist > 0.1 and dist < (light.Range or Config.Flashlight.Range) then
				local dir = toBag.Unit
				local cone = light.Cone or Config.Flashlight.Cone -- con Pro Flashlight el cono es mas ancho
				if light.Aim:Dot(dir) > cone or light.Facing:Dot(dir) > cone + 0.1 then
					push = push + dir
				end
			end
		end

		local step = Vector3.zero
		local lit = push.Magnitude > 0
		local lookAt = nil
		local agitation = if moving then 0.5 else 0.2
		if lit then
			step = push.Unit * opts.Speed * 1.1 * dt
			nod = -0.25
			tilt = tilt + math.sin(now * 40) * 0.05
			agitation = 1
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
				-- La primera vez que ve a alguien se congela y lo mira fijo
				if not seenTarget then
					seenTarget = true
					stareUntil = now + 0.9
					tilt = (if math.random() < 0.5 then -1 else 1) * 0.6
					tiltGoal = tilt
					Sounds.Play("BagBreath", soundAnchor(rig), {Volume = 0.9, PlaybackSpeed = 0.55})
				end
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
					if now < stareUntil then
						agitation = 0.8
					else
						-- En los ultimos metros se abalanza
						local lunge = bestDist < 6
						if moving or lunge then
							local speed = opts.Speed * (if lunge then 1.6 else 1.15)
							step = facing * math.min(speed * dt, toGoal.Magnitude)
						end
						if lunge then
							agitation = 1
						end
					end
				end
				if bestDist < Config.MrBag.CatchDistance then
					opts.OnCatch(best.Player)
				end
			else
				lookAt = nearestHead(pos)
			end
		end

		-- La velocidad sube y baja de a poco (arranca, frena y retrocede deslizando, sin saltos)
		local wantVel = step / math.max(dt, 1 / 240)
		vel = vel:Lerp(wantVel, 1 - math.exp(-dt * ACCEL))
		step = vel * dt

		-- No atraviesa paredes ni puertas cerradas; si choca, se desliza por la pared
		local before = pos
		for _, try in ipairs({step, Vector3.new(step.X, 0, 0), Vector3.new(0, 0, step.Z)}) do
			if try.Magnitude > 0 and MrBagService.CanStand(pos + try, pos) then
				pos = pos + try
				break
			end
		end
		vel = (pos - before) / math.max(dt, 1 / 240)
		local speedNow = vel.Magnitude
		local walk = math.clamp(speedNow / math.max(1, opts.Speed * 0.5), 0, 1)

		-- Cada paso cruje el plastico; las pisadas salen segun lo que avanza (no por reloj)
		stepDist = stepDist + speedNow * dt
		if stepDist >= STRIDE then
			stepDist = stepDist - STRIDE
			Sounds.Play("Footstep", soundAnchor(rig), {Volume = 0.25, PlaybackSpeed = 0.6 + math.random() * 0.2})
			if math.random() < 0.35 then
				Sounds.Play("BagRustle", soundAnchor(rig), {Volume = 0.3, PlaybackSpeed = 1.1 + math.random() * 0.2})
			end
		end

		StoreService.HauntLights(pos, HAUNT_RADIUS)

		if now >= nextRustle then
			nextRustle = now + 1.4 + math.random() * 1.8
			Sounds.Play("BagRustle", soundAnchor(rig), {PlaybackSpeed = 0.85 + math.random() * 0.3, Volume = if moving then 0.7 else 0.4})
		end
		-- La respiracion suena mas fuerte y rapida cuanto mas cerca esta alguien
		if breath then
			local _, d = nearestHead(pos)
			local near = math.clamp(1 - (d - 3) / 25, 0, 1)
			breath.Volume = 0.25 + near * 0.6
			breath.PlaybackSpeed = 0.65 + near * 0.3
		end

		-- El cuerpo gira de a poco hacia donde quiere mirar; con la linterna encima se queda mirando la luz
		local look = if lit then -push.Unit else facing
		local lunging = agitation >= 1
		heading = turnToward(heading, look, (if lunging or lit then TURN_RATE_FAST else TURN_RATE) * dt)
		-- Camina de espaldas (velocidad negativa) cuando retrocede con la linterna encima
		local signedSpeed = if vel:Dot(heading) < 0 then -speedNow else speedNow
		MrBagModel.Pose(rig, CFrame.lookAt(pos, pos + heading), {
			Time = now,
			Agitation = agitation,
			Walk = walk,
			Speed = signedSpeed,
			Tilt = tilt,
			Nod = nod,
			LookAt = lookAt,
			Lit = lit,
		})
	end
	if breath then
		breath:Destroy()
	end
end

-- Persecucion. Bloquea hasta que termina.
-- opts: {Duration, Speed, OnCatch = function(player), ShouldStop = function() -> bool}
function MrBagService.Run(opts)
	local function shouldStop()
		return opts.ShouldStop ~= nil and opts.ShouldStop()
	end
	local entry = pickEntry()
	local model, rig = build()
	local restore = nil
	local ok, err = pcall(function()
		if entry then
			restore = breakIn(entry, rig, shouldStop)
		else
			local fallback = StoreService.Marker("BagEntry").Position
			MrBagModel.Pose(rig, CFrame.new(flat(fallback)), {Time = os.clock()})
			model.Parent = workspace
		end
		if shouldStop() then
			return
		end
		Sounds.Play("BagRustle", soundAnchor(rig))
		chase(opts, rig, if entry then entry.Inside else StoreService.Marker("BagEntry").Position,
			restore and restore.EndFace, restore and restore.EndSpeed)
	end)

	-- Se va: se desvanece, las luces vuelven y la entrada queda como estaba
	StoreService.Flicker(4)
	Sounds.Play("BagRustle", soundAnchor(rig), {PlaybackSpeed = 0.7})
	if model.Parent then
		fadeOut(rig, 0.7)
	end
	StoreService.HauntLights(nil)
	model:Destroy()
	restoreEntry(restore)
	if not ok then
		error(err, 0)
	end
end

---------------------------------------------------------------------
-- Acecho: apariciones cortas durante la noche
---------------------------------------------------------------------
local function streetLamp()
	local street = workspace:FindFirstChild("Street")
	local head = street and street:FindFirstChild("LampHead")
	return head, head and head:FindFirstChildWhichIsA("Light")
end

local function findEntry(name)
	for _, e in ipairs(entries()) do
		if e.Name == name and e.Model then
			return e
		end
	end
	return nil
end

-- Golpes en la reja y no hay nadie
local function glimpseKnock()
	StoreService.Knock(3)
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

-- Parado detras de la ventana lateral, tocando el vidrio con los dedos
local function glimpseSideWindow(keep)
	local e = findEntry("SideWindow")
	if not e then
		glimpseStreet(keep)
		return
	end
	local inward = flat(e.Inside - e.Outside)
	inward = if inward.Magnitude > 0.05 then inward.Unit else Vector3.new(1, 0, 0)
	local feet = Vector3.new(e.Outside.X, 0, e.Outside.Z) - inward * 0.6
	local model, rig = build()
	local root = CFrame.lookAt(feet, feet + inward)
	MrBagModel.Pose(rig, root, {Time = os.clock()})
	model.Parent = workspace
	local glass = namedParts(e.Model, "Glass")[1]
	if glass then
		task.delay(0.6, function()
			if model.Parent then
				Sounds.Play("Knock", glass, {Volume = 0.35, PlaybackSpeed = 1.6})
			end
		end)
	end
	linger(rig, root, 3 + math.random() * 3, keep, true)
	fadeOut(rig, 0.3)
	model:Destroy()
end

-- Tocan la puerta trasera y no hay nadie (o una sombra detras, si la puerta tiene ventanita)
local function glimpseBackDoor(keep)
	local e = findEntry("BackDoor")
	if not e then
		glimpseKnock()
		return
	end
	local door = e.Model:FindFirstChild("Door", true)
	if not door then
		glimpseKnock()
		return
	end
	for i = 1, 3 do
		if not keep() then
			return
		end
		Sounds.Play("Knock", door, {PlaybackSpeed = 0.8 + i * 0.05, Volume = 0.7})
		shake(door, 0.2, 0.12)
		task.wait(0.6 + math.random() * 0.4)
	end
end

-- El ducto del techo traquetea y se escucha un susurro arriba
local function glimpseVent(keep)
	local e = findEntry("Vent")
	if not e then
		glimpseKnock()
		return
	end
	local cover = e.Model:FindFirstChild("Cover", true)
	if not cover or not keep() then
		return
	end
	Sounds.Play("VentRattle", cover, {Volume = 0.5})
	shake(cover, 0.8, 0.06)
	if keep() then
		Sounds.Play("Whisper", cover)
	end
end

-- Su cara en el fondo de la bodega o del cuarto frio, vista por la puerta abierta
local function glimpseRoom(keep)
	local options = {}
	local spots = {
		Bodega = Vector3.new(-36.5, 0, 14.25),
		Cooler = Vector3.new(36.5, 0, 14.75),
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
	{Name = "Knock", Fn = glimpseKnock, MinNight = 1, Weight = 1},
	{Name = "Street", Fn = glimpseStreet, MinNight = 1, Weight = 3},
	{Name = "Whisper", Fn = glimpseWhisper, MinNight = 1, Weight = 2},
	{Name = "BackDoor", Fn = glimpseBackDoor, MinNight = 1, Weight = 2},
	{Name = "SideWindow", Fn = glimpseSideWindow, MinNight = 2, Weight = 3},
	{Name = "WindowPass", Fn = glimpseWindowPass, MinNight = 2, Weight = 2},
	{Name = "Vent", Fn = glimpseVent, MinNight = 2, Weight = 2},
	{Name = "Room", Fn = glimpseRoom, MinNight = 3, Weight = 3},
}

local lastGlimpses = {}   -- las dos ultimas apariciones (no se repiten)
local glimpseBias = {}     -- gusto de esta partida: cada tipo de aparicion pesa entre 0.5 y 1.6 veces su peso base

function MrBagService.ResetMatchState()
	lastGlimpses = {}
	glimpseBias = {}
	for _, g in ipairs(GLIMPSES) do
		glimpseBias[g.Name] = GameRandom.Number(0.5, 1.6)
	end
end

local function pickGlimpse(nightNumber)
	syncMatch()
	local options = {}
	for _, g in ipairs(GLIMPSES) do
		if nightNumber >= g.MinNight and not table.find(lastGlimpses, g.Name) then
			table.insert(options, g)
		end
	end
	local g = GameRandom.Weighted(options, function(item)
		return item.Weight * (glimpseBias[item.Name] or 1)
	end)
	if not g then
		return glimpseKnock
	end
	table.insert(lastGlimpses, 1, g.Name)
	lastGlimpses[3] = nil
	return g.Fn
end

-- Corre toda la noche. Cada noche las apariciones son mas seguidas. Nunca durante una persecucion.
-- Los tiempos varian: a veces vienen dos seguidas y a veces hay un rato largo de calma.
function MrBagService.Ambient(nightNumber, isRunning, isChasing)
	local function keep()
		return isRunning() and not isChasing()
	end
	syncMatch()
	-- La primera tarda un poco (para no pisar el primer susto), pero cuanto cambia cada noche
	local gap = 14 + math.random() * 28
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
				warn("The Hollow Man glimpse failed: " .. tostring(err))
			end
		end
		local base = math.max(8, 32 - nightNumber * 5)
		gap = base + math.random() * 12
		local roll = math.random()
		if roll < 0.15 then
			gap = gap * 0.6   -- dos casi seguidas
		elseif roll > 0.85 then
			gap = gap * 1.6   -- un rato de calma
		end
	end
end

return MrBagService
