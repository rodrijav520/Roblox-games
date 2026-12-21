-- SmilerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > SmilerService
-- The Smiler: un hombre palido y altisimo con una sonrisa enorme. Solo se mueve cuando NADIE lo esta mirando
-- (luz roja, luz verde). Se acerca al jugador mas cercano; si lo toca, ese jugador queda atrapado.
-- Se va cuando alguien restaura la luz en la caja de fusibles (aviso "Restore power", 3 segundos sosteniendo)
-- mientras los demas lo vigilan. Con un solo jugador se puede: camina de espaldas mirandolo hasta la caja.
--
-- Cada visita empieza con una escena de aparicion al azar (nunca la misma dos veces seguidas): luces que parpadean y
-- lo acercan, el ducto del techo, la puerta de la bodega o del cuarto frio, detras del vecino de la ventanilla o un
-- pasillo oscuro. Despues empieza la persecucion de siempre. Las apariciones de lejos (noches 3 a 5) tambien varian:
-- detras de una gondola, en el monitor de camaras, reflejado en la ventana, bajo el poste de la calle...
--
-- "Mirarlo": MonsterClient manda cada 0.2 s si la camara lo ve (RemoteEvent Remotes.MonsterLook). El servidor
-- no se fia: comprueba la distancia, que lo que dice la camara coincida con donde esta y tira un rayo desde la
-- cabeza del jugador. Si un cliente no manda nada, se usa hacia donde mira el cuerpo del jugador.
--
-- Camina con animaciones reales (ver AvatarRig) y se guia con MonsterNav (Pathfinding + deteccion de atascos).
-- Los puntos donde termina cada escena se comprueban: si quedan en una esquina o junto a un estante, se corre al piso libre.
--
-- Guia de la caja de fusibles (la dibuja MonsterClient en cada jugador). Cuando The Smiler esta adentro y se puede restaurar:
--   * workspace atributo "FuseBoxActive" (bool): true mientras hay que restaurar la luz. Es el interruptor de toda la guia.
--   * la caja (Store.FuseBox, o el modelo que arma este modulo si el mapa no la trae) lleva la etiqueta "FuseBoxTarget".
--   * un zumbido y chispas salen de la caja mientras tanto, y su lamparita se pone roja.
--   Al restaurar (o si The Smiler se va) el atributo vuelve a false, se quita la etiqueta y todo se apaga.

local Players = game:GetService("Players")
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
local MonsterNav = require(Modules:WaitForChild("MonsterNav"))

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

-- Gira un vector plano hacia otro, a lo mucho maxRad radianes
local function turnToward(cur, goal, maxRad)
	local ang = math.atan2(cur.X * goal.Z - cur.Z * goal.X, cur.X * goal.X + cur.Z * goal.Z)
	local a = math.clamp(ang, -maxRad, maxRad)
	local c, s = math.cos(a), math.sin(a)
	local v = Vector3.new(cur.X * c - cur.Z * s, 0, cur.X * s + cur.Z * c)
	return if v.Magnitude > 0.001 then v.Unit else cur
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

Players.PlayerRemoving:Connect(function(player)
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

-- Desvanece (o aparece) con una curva suave: nunca de golpe
local function fade(rig, model, from, to, seconds)
	local steps = math.max(1, math.floor(seconds / 0.04))
	for i = 1, steps do
		if not model.Parent then
			return
		end
		local a = i / steps
		a = a * a * (3 - 2 * a)
		SmilerModel.SetFade(rig, from + (to - from) * a)
		task.wait(0.04)
	end
end

-- La risa nunca pasa de un volumen moderado (el juego es para todo publico)
local function laugh(anchor, volume, speed)
	Sounds.Play("SmilerLaugh", anchor, {Volume = math.min(volume, 0.5), PlaybackSpeed = speed or 0.8})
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

	-- Lo que el cliente resalta y señala: la caja del mapa si es una caja de verdad, si no la que armamos nosotros
	local target
	if found and (part.Transparency < 0.9 or (found:IsA("Model") and #found:GetDescendants() > 3)) then
		target = found
	else
		target = store:FindFirstChild("FuseBoxModel") or part
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RestorePowerPrompt"
	prompt.ActionText = "Restore power"
	prompt.ObjectText = "Fuse box"
	prompt.HoldDuration = HOLD_TIME
	prompt.MaxActivationDistance = 10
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
	fuse = {Part = part, Prompt = prompt, Lamp = lamp, Light = light, Target = target}
	return fuse
end

local FUSE_TAG = "FuseBoxTarget"

local function setFuseActive(on)
	local f = ensureFuse()
	if not f then
		workspace:SetAttribute("FuseBoxActive", false)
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
	-- Guia para los jugadores: la etiqueta marca la caja y el atributo enciende todo en MonsterClient
	if f.Target then
		if on then
			CollectionService:AddTag(f.Target, FUSE_TAG)
		else
			CollectionService:RemoveTag(f.Target, FUSE_TAG)
		end
	end
	if on and not f.Buzz then
		f.Buzz = Sounds.Loop("LampBuzz", f.Part, {Volume = 0.6, PlaybackSpeed = 1.5})
	elseif not on and f.Buzz then
		f.Buzz:Destroy()
		f.Buzz = nil
	end
	workspace:SetAttribute("FuseBoxActive", on)
end

-- Chispas de vez en cuando mientras hay que restaurar la luz (para que la caja se oiga desde lejos)
local function fuseSpark()
	local f = fuse
	if f and f.Part and f.Part.Parent then
		Sounds.Play("LightZap", f.Part, {Volume = 0.35, PlaybackSpeed = 1.2 + math.random() * 0.5})
	end
end


---------------------------------------------------------------------
-- Mapa: todo se busca por nombre (Workspace.Store: Entries, Rooms, Markers, Zones...) y nada va en coordenadas fijas
---------------------------------------------------------------------
local function storeFolder(name)
	local s = workspace:FindFirstChild("Store")
	return s and s:FindFirstChild(name)
end

local function shopZone()
	local z = storeFolder("Zones")
	return z and z:FindFirstChild("Shop")
end

local function inShop(p, margin)
	return StoreService.RegionOf(p, margin or 1) == "Shop"
end

-- Sin muebles, paredes ni colisiones invisibles (las de los estantes) en p, para parar ahi a alguien de 9 studs
local function clearSpot(p)
	return MonsterNav.IsFree(p, 1.1)
end

local function nearestDist(p)
	local _, d = nearestHead(p)
	return d
end

-- Primer punto valido (dentro de la tienda y libre) sobre el rayo origin + dir * d, bajando d hasta minD
local function rayPoint(origin, dir, d, minD)
	local dd = d
	while dd >= minD do
		local p = origin + dir * dd
		if inShop(p, 1) and clearSpot(p) then
			return p, dd
		end
		dd = dd - 1
	end
	return nil, nil
end

local function cfFacing(p, dir)
	local d = flat(dir)
	if d.Magnitude < 0.01 then
		d = Vector3.new(0, 0, 1)
	end
	return CFrame.lookAt(p, p + d.Unit)
end

local function entryList()
	local list = {}
	local folder = storeFolder("Entries")
	if folder then
		for _, name in ipairs({"SideWindow", "BackDoor", "Vent", "FrontShutter"}) do
			local model = folder:FindFirstChild(name)
			local o = model and model:FindFirstChild("Outside", true)
			local i = model and model:FindFirstChild("Inside", true)
			if o and i and o:IsA("BasePart") and i:IsA("BasePart") then
				table.insert(list, {Name = name, Model = model, Outside = o.Position, Inside = i.Position})
			end
		end
	end
	return list
end

local function findEntry(name)
	for _, e in ipairs(entryList()) do
		if e.Name == name then
			return e
		end
	end
	return nil
end

---------------------------------------------------------------------
-- Donde aparece (si no hay escena)
---------------------------------------------------------------------
-- Entra por el punto de entrada mas lejano a los jugadores (nadie lo ve llegar)
local function pickSpawn()
	local points = {}
	for _, e in ipairs(entryList()) do
		table.insert(points, flat(e.Inside))
	end
	local bagEntry = StoreService.Marker("BagEntry")
	if bagEntry then
		table.insert(points, flat(bagEntry.Position))
	end
	local best, bestDist = nil, -1
	for _, p in ipairs(points) do
		local _, d = nearestHead(p)
		d = if d == math.huge then 50 else d
		if d > bestDist then
			best, bestDist = p, d
		end
	end
	return MonsterNav.OpenFloor(best or Vector3.new(0, 0, 0), MrBagService.CanStand, {Radius = 12, Body = 1.6})
end

function SmilerService.SpeedFor(night, mode)
	return 6.5 + 0.5 * math.max(0, (night or 3) - 3) + 0.3 * ((mode or 1) - 1)
end

---------------------------------------------------------------------
-- Ayudas de las escenas de aparicion
-- ctx = {Model, Rig, Stop() -> bool, AnimT, Cleanups}
---------------------------------------------------------------------
local function anchorOf(ctx)
	return soundAnchor(ctx.Rig)
end

local function onCleanup(ctx, fn)
	table.insert(ctx.Cleanups, fn)
end

-- Un sonido en bucle que dura lo que la escena (se apaga en cuanto empieza la persecucion)
local function introLoop(ctx, name, volume)
	local s = Sounds.Loop(name, anchorOf(ctx), {Volume = volume})
	if s then
		table.insert(ctx.Sounds, s)
	end
	return s
end

local function dropIntroSounds(ctx)
	for _, s in ipairs(ctx.Sounds) do
		s:Destroy()
	end
	ctx.Sounds = {}
end

-- Cambia la transparencia del Smiler y se acuerda de cuanto es (para no hacerlo aparecer de golpe sin querer)
local function setFade(ctx, a, keep)
	ctx.Fade = a
	SmilerModel.SetFade(ctx.Rig, a, keep)
end

-- Una pose del Smiler en cf. extra pisa o completa el estado.
local function pose(ctx, cf, extra)
	local st = {Time = ctx.AnimT, LookAt = (nearestHead(cf.Position)), Agitation = 0.15}
	if extra then
		for k, v in pairs(extra) do
			st[k] = v
		end
	end
	SmilerModel.Pose(ctx.Rig, cf, st)
end

-- Se queda en cf (animandose) unos segundos. Devuelve false si la noche termino.
local function stay(ctx, cf, seconds, extra)
	local t0 = os.clock()
	repeat
		if ctx.Stop() then
			return false
		end
		pose(ctx, cf, extra)
		RunService.Heartbeat:Wait()
	until os.clock() - t0 >= seconds
	return true
end

local EASE = {
	linear = function(a)
		return a
	end,
	smooth = function(a)
		return a * a * (3 - 2 * a)
	end,
	["in"] = function(a)
		return a * a * a
	end,
	out = function(a)
		return 1 - (1 - a) ^ 3
	end,
}

-- Lo mueve de from a to (CFrames de los pies). o: {Ease, Speed (studs/s para el paso; 0 si cae o flota), Frozen, Stare, Lean,
-- Shake, Fade = {de, a}, KeepEyes, Haunt (radio de las luces), Steps (false = sin pisadas)}
local function glide(ctx, from, to, seconds, o)
	o = o or {}
	local ease = EASE[o.Ease or "linear"]
	local speed = o.Speed or (to.Position - from.Position).Magnitude / math.max(seconds, 0.05)
	local t0 = os.clock()
	local last = t0
	local stride = 0
	while true do
		if ctx.Stop() then
			return false
		end
		local now = os.clock()
		local dt = now - last
		last = now
		local a = math.clamp((now - t0) / math.max(seconds, 0.05), 0, 1)
		local cf = from:Lerp(to, ease(a))
		if speed > 0.4 and not o.Frozen then
			ctx.AnimT = ctx.AnimT + dt
		end
		if o.Fade then
			local fa = a * a * (3 - 2 * a) -- curva suave: ni arranca ni termina de golpe
			setFade(ctx, o.Fade[1] + (o.Fade[2] - o.Fade[1]) * fa, o.KeepEyes)
		end
		pose(ctx, cf, {
			Speed = speed, Walk = math.clamp(speed / 6.5, 0, 1), Frozen = o.Frozen, Stare = o.Stare, Lean = o.Lean, Shake = o.Shake,
		})
		if speed > 0.4 and o.Steps ~= false then
			stride = stride + speed * dt
			if stride >= 3.8 then
				stride = stride - 3.8
				Sounds.Play("Footstep", anchorOf(ctx), {Volume = 0.3, PlaybackSpeed = 0.85 + math.random() * 0.2})
			end
		end
		if o.Haunt then
			StoreService.HauntLights(cf.Position, o.Haunt)
		end
		if a >= 1 then
			return true
		end
		RunService.Heartbeat:Wait()
	end
end

local function shakePart(part, seconds, amount)
	local base = part.CFrame
	local stop = os.clock() + seconds
	while os.clock() < stop and part.Parent do
		part.CFrame = base * CFrame.new((math.random() - 0.5) * amount, (math.random() - 0.5) * amount * 0.5, (math.random() - 0.5) * amount)
		task.wait(0.04)
	end
	if part.Parent then
		part.CFrame = base
	end
end

-- Pone al Smiler (invisible) en el workspace en cf, sin que se vea el salto
local function place(ctx, cf, fade)
	setFade(ctx, fade or 1)
	pose(ctx, cf, {Frozen = true})
	ctx.Model.Parent = workspace
end

-- Atenua las luces de la tienda poco a poco (en vez de apagarlas de golpe) mientras el Smiler sigue en cf.
-- Devuelve nil si la noche termino. Despues se llama LightsOut y al volver la luz, obj.Restore(segundos) la sube de a poco.
local function dimLights(ctx, factor, seconds, cf)
	StoreService.HauntLights(nil) -- asegura que StoreService ya guardo el brillo normal de cada luz antes de tocarlo
	local lights = {}
	local store = workspace:FindFirstChild("Store")
	local function collect(root)
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("Light") then
					lights[d] = d.Brightness
				end
			end
		end
	end
	collect(store and store:FindFirstChild("Lamp"))
	collect(store and store:FindFirstChild("Lights"))
	local obj = {}
	local function setAll(k)
		for l, base in pairs(lights) do
			if l.Parent then
				l.Brightness = base * k
			end
		end
	end
	function obj.Force()
		setAll(1)
	end
	function obj.Restore(secs)
		task.spawn(function()
			local t0 = os.clock()
			repeat
				local a = math.clamp((os.clock() - t0) / math.max(secs, 0.05), 0, 1)
				setAll(factor + (1 - factor) * a * a * (3 - 2 * a))
				RunService.Heartbeat:Wait()
			until os.clock() - t0 >= secs
			setAll(1)
		end)
	end
	table.insert(ctx.Cleanups, obj.Force)
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		if ctx.Stop() then
			obj.Force()
			return nil
		end
		local a = (os.clock() - t0) / seconds
		setAll(1 + (factor - 1) * a * a * (3 - 2 * a))
		if cf then
			pose(ctx, cf, {Frozen = true, Stare = true})
		end
		RunService.Heartbeat:Wait()
	end
	setAll(factor)
	return obj
end

local function facePlayer(p)
	local head = nearestHead(p)
	return if head then flat(head - p) else Vector3.new(0, 0, 1)
end

---------------------------------------------------------------------
-- Escenas de aparicion. Cada una devuelve (pos plana, direccion) donde queda al terminar, o nil si no se pudo.
---------------------------------------------------------------------

-- a) Las luces bajan de a poco y se apagan tres veces; cada vez que vuelven esta mas cerca. En la ultima ya esta adentro.
local function sceneLights(ctx)
	local start = pickSpawn()
	local head = nearestHead(start)
	if not head then
		return nil
	end
	local target = flat(head)
	local away = flat(start - target)
	away = if away.Magnitude > 0.5 then away.Unit else Vector3.new(0, 0, 1)
	-- La ultima parada queda a 14 studs del jugador mas cercano, nunca mas cerca
	local p2, d2 = rayPoint(target, away, 14, 12)
	if not p2 then
		return nil
	end
	local p0, d0 = rayPoint(target, away, math.clamp((start - target).Magnitude, 22, 34), d2 + 6)
	p0 = p0 or p2
	d0 = d0 or d2
	local p1 = rayPoint(target, away, (d0 + d2) / 2, d2 + 1) or p2
	local stages = {{p0, 1.8}, {p1, 1.6}, {p2, 2.0}}

	local startCF = cfFacing(p0, target - p0)
	place(ctx, startCF, 1)
	introLoop(ctx, "SmilerStatic", 0.2)
	StoreService.Flicker(8)
	if not stay(ctx, startCF, 1.6, {Frozen = true}) then
		return nil
	end
	local lastCF = startCF
	for i, st in ipairs(stages) do
		local p, dark = st[1], st[2]
		local cf = cfFacing(p, target - p)
		-- Las luces bajan de a poco, se apagan y vuelven despacio
		local dim = dimLights(ctx, 0.15, 0.9, lastCF)
		if not dim then
			return nil
		end
		StoreService.LightsOut(dark)
		-- A oscuras se desvanece donde estaba y reaparece mas cerca: primero los ojos, luego el resto
		if (ctx.Fade or 1) < 0.99 then
			if not glide(ctx, lastCF, lastCF, 0.3, {Speed = 0, Frozen = true, Fade = {ctx.Fade, 1}, KeepEyes = 0.3}) then
				return nil
			end
		end
		place(ctx, cf, 1)
		laugh(anchorOf(ctx), 0.2 + i * 0.1, 0.8)
		if not glide(ctx, cf, cf, 0.8, {Speed = 0, Frozen = true, Stare = true, Fade = {1, 0}, KeepEyes = 0.35}) then
			return nil
		end
		lastCF = cf
		if not stay(ctx, cf, math.max(0.1, dark - 1.1), {Frozen = true, Stare = true}) then
			return nil
		end
		-- Vuelve la luz (poco a poco) y ahi esta, clavado, mirando
		dim.Restore(0.9)
		if not stay(ctx, cf, 1.2, {Frozen = true, Stare = true}) then
			return nil
		end
		if i < #stages then
			StoreService.Flicker(4)
			if not stay(ctx, cf, 0.8, {Frozen = true, Stare = true}) then
				return nil
			end
		end
	end
	return flat(p2), target - p2
end

-- b) Se arrastra por el ducto del techo, cuelga de los pies, se queda mirando y cae de forma antinatural
local function sceneVent(ctx)
	local e = findEntry("Vent")
	if not e then
		return nil
	end
	local cover = e.Model:FindFirstChild("Cover", true)
	local holeY = if cover then cover.Position.Y else e.Outside.Y - 2
	local land = Vector3.new(e.Inside.X, 0, e.Inside.Z)
	-- Cae justo bajo el ducto; si ahi hay un estante o una esquina, en el punto libre mas cercano
	if not clearSpot(land) then
		land = MonsterNav.OpenFloor(land, MrBagService.CanStand, {Radius = 12, Body = 1.6})
	end
	local near, nearD = nearestHead(land)
	if not near then
		return nil
	end
	-- Que no caiga encima de alguien
	if nearD < 9 then
		local out = flat(land - near)
		out = if out.Magnitude > 0.1 then out.Unit else Vector3.new(1, 0, 0)
		local moved = rayPoint(land, out, 9 - nearD + 3, 1)
		if moved then
			land = moved
		end
	end
	local face = flat(near - land)
	face = if face.Magnitude > 0.1 then face.Unit else Vector3.new(0, 0, 1)
	local function flipped(y)
		local p = Vector3.new(land.X, y, land.Z)
		return CFrame.lookAt(p, p - face) * CFrame.Angles(math.pi, 0, 0)
	end
	local standing = cfFacing(land, face)

	place(ctx, flipped(holeY + 9.8), 0)
	-- El ducto traquetea y la tapa se sacude
	local anchor = anchorOf(ctx)
	if cover then
		local origCF, origAnchored = cover.CFrame, cover.Anchored
		onCleanup(ctx, function()
			if cover.Parent then
				cover.Anchored = origAnchored
				cover.AssemblyLinearVelocity = Vector3.zero
				cover.AssemblyAngularVelocity = Vector3.zero
				cover.CFrame = origCF
			end
		end)
		Sounds.Play("VentRattle", cover)
		StoreService.Flicker(10)
		shakePart(cover, 1.3, 0.14)
		Sounds.Play("Whisper", cover)
		if ctx.Stop() then
			return nil
		end
		Sounds.Play("Knock", cover, {PlaybackSpeed = 1.3, Volume = 0.8})
		cover.Anchored = false
		cover.AssemblyLinearVelocity = Vector3.new(0, -4, 0)
		cover.AssemblyAngularVelocity = Vector3.new(math.random() * 6, math.random() * 6, math.random() * 6)
	else
		Sounds.Play("VentRattle", anchor)
		StoreService.Flicker(10)
		task.wait(1.4)
	end
	-- Asoma la cabeza y baja muy despacio, colgado de los pies
	if not glide(ctx, flipped(holeY + 9.8), flipped(holeY + 0.6), 4.2, {Ease = "smooth", Speed = 0, Steps = false, Shake = 0.5}) then
		return nil
	end
	laugh(anchor, 0.45, 0.75)
	if not stay(ctx, flipped(holeY + 0.6), 1.5, {Speed = 0, Stare = true}) then
		return nil
	end
	-- Se suelta y cae girando (la caida acelera, pero no es un golpe seco)
	StoreService.Flicker(4)
	if not glide(ctx, flipped(holeY + 0.6), standing, 0.95, {Ease = "in", Speed = 0, Steps = false, Stare = true}) then
		return nil
	end
	Sounds.Play("Footstep", anchor, {Volume = 0.7, PlaybackSpeed = 0.45})
	Sounds.Play("Knock", anchor, {Volume = 0.5, PlaybackSpeed = 0.5})
	-- Cae encogido y se estira de a poco
	if not stay(ctx, standing, 0.6, {Speed = 0, Lean = 0.8, Stare = true}) then
		return nil
	end
	if not glide(ctx, standing, standing, 1.5, {Ease = "smooth", Speed = 0, Steps = false, Stare = true, Lean = 0.5}) then
		return nil
	end
	return flat(land), face
end

-- Geometria de un cuarto: la puerta, hacia donde se entra y cuanto fondo tiene
local function roomGeometry(name)
	local rooms = storeFolder("Rooms")
	local room = rooms and rooms:FindFirstChild(name)
	local zone = room and room:FindFirstChild("Zone")
	local doorPos = StoreService.DoorPoint(name)
	if not zone or not doorPos then
		return nil
	end
	local door = flat(doorPos)
	local inward = flat(zone.Position - door)
	if inward.Magnitude < 1 then
		return nil
	end
	if math.abs(inward.X) >= math.abs(inward.Z) then
		inward = Vector3.new(if inward.X >= 0 then 1 else -1, 0, 0)
	else
		inward = Vector3.new(0, 0, if inward.Z >= 0 then 1 else -1)
	end
	local depth = if inward.X ~= 0 then zone.Size.X else zone.Size.Z
	return {Door = door, Inward = inward, Depth = depth}
end

-- Cuartos con la puerta abierta y nadie adentro
local function doorOptions()
	local list = {}
	for _, room in ipairs({"Bodega", "Cooler"}) do
		if StoreService.IsDoorOpen(room) then
			local occupied = false
			for _, entry in ipairs(PlayerService.Alive()) do
				if StoreService.RegionOf(entry.Root.Position) == room then
					occupied = true
				end
			end
			local geo = roomGeometry(room)
			if geo and not occupied then
				table.insert(list, {Room = room, Geo = geo})
			end
		end
	end
	return list
end

-- c) Se asoma despacio por la puerta de la bodega o del cuarto frio con la cabeza ladeada, y luego sale
local function sceneDoor(ctx)
	local options = doorOptions()
	if #options == 0 then
		return nil
	end
	local pick = options[math.random(1, #options)]
	local g = pick.Geo
	local lateral = Vector3.new(-g.Inward.Z, 0, g.Inward.X) * (if math.random() < 0.5 then 1 else -1)
	local deep = g.Door + g.Inward * math.min(g.Depth * 0.55, 7)
	local peek = g.Door + g.Inward * 1.4 + lateral * 0.5
	local out = g.Door - g.Inward * 2.2
	for _, d in ipairs({3.6, 3.0, 2.4}) do
		local p = g.Door - g.Inward * d
		if inShop(p, 0.5) and clearSpot(p) then
			out = p
			break
		end
	end
	local toShop = -g.Inward
	local anchor = anchorOf(ctx)

	place(ctx, cfFacing(deep, toShop), 1)
	introLoop(ctx, "SmilerStatic", 0.15)
	Sounds.Play("Whisper", anchor, {Volume = 0.5})
	-- Primero solo se le ven los ojos en lo oscuro; viene hacia la puerta casi sin moverse
	local walk = math.clamp((deep - peek).Magnitude / 1.7, 2.5, 5.5)
	if not glide(ctx, cfFacing(deep, toShop), cfFacing(peek, toShop), walk, {Ease = "smooth", Lean = 0.4, Fade = {1, 0.15}, KeepEyes = 0.2, Shake = 0.6}) then
		return nil
	end
	-- Asomado en el marco, congelado, la cabeza girada hacia quien este
	laugh(anchor, 0.45, 0.7)
	StoreService.Flicker(3)
	if not glide(ctx, cfFacing(peek, toShop), cfFacing(peek, toShop), 0.5, {Speed = 0, Frozen = true, Stare = true, Fade = {ctx.Fade or 0.15, 0}}) then
		return nil
	end
	if not stay(ctx, cfFacing(peek, toShop), 1.5, {Frozen = true, Stare = true}) then
		return nil
	end
	if not glide(ctx, cfFacing(peek, toShop), cfFacing(out, toShop), 2.3, {Ease = "smooth", Lean = 0.3, Shake = 0.4}) then
		return nil
	end
	return flat(out), toShop
end

-- ¿Hay un vecino parado en la ventanilla? (cualquier modelo con Humanoid que no sea jugador ni monstruo)
local function customerNear(pos, except)
	local params = OverlapParams.new()
	for _, part in ipairs(workspace:GetPartBoundsInRadius(pos, 4.5, params)) do
		local m = part:FindFirstAncestorOfClass("Model")
		if m and m ~= except and m:FindFirstChildOfClass("Humanoid") and not Players:GetPlayerFromCharacter(m)
			and not CollectionService:HasTag(m, TAG) then
			return true
		end
	end
	return false
end

-- d) Aparece de pie detras del vecino de la ventanilla; cuando el vecino se va, atraviesa la reja hecho sombra y se materializa adentro
local function sceneWindow(ctx)
	local spot = StoreService.Marker("CustomerSpot")
	local zone = shopZone()
	if not spot or not zone then
		return nil
	end
	local spotPos = flat(spot.Position)
	local toShop = flat(zone.Position - spotPos)
	toShop = if toShop.Magnitude > 0.1 then toShop.Unit else Vector3.new(0, 0, 1)
	local side = Vector3.new(-toShop.Z, 0, toShop.X) * (if math.random() < 0.5 then 1 else -1)
	local behind = spotPos - toShop * 3.4 + side * 1.3
	local shutter = workspace:FindFirstChild("Store") and workspace.Store:FindFirstChild("Shutter")
	local gatePos = if shutter then flat(shutter.Position) else spotPos + toShop * 3
	local anchor = anchorOf(ctx)
	local standCF = cfFacing(behind, toShop)

	place(ctx, standCF, 1)
	-- Una silueta que se va formando tras el vecino
	Sounds.Play("LightZap", anchor, {Volume = 0.3, PlaybackSpeed = 0.6})
	if not glide(ctx, standCF, standCF, 1.6, {Speed = 0, Frozen = true, Fade = {1, 0.4}, KeepEyes = 0.25}) then
		return nil
	end
	-- Se queda quieto mientras haya vecino (de 3 a 8 segundos), siempre mirando hacia la tienda
	local t0 = os.clock()
	while os.clock() - t0 < 8 do
		if ctx.Stop() then
			return nil
		end
		if os.clock() - t0 > 3 and not customerNear(spotPos, ctx.Model) then
			break
		end
		pose(ctx, standCF, {Frozen = true, Stare = true})
		RunService.Heartbeat:Wait()
	end
	-- Hecho sombra, atraviesa la reja
	local gateCF = cfFacing(gatePos + toShop * 0.8, toShop)
	StoreService.Knock(2)
	Sounds.Play("MetalScreech", shutter or anchor, {Volume = 0.35, PlaybackSpeed = 1.2})
	local static = introLoop(ctx, "SmilerStatic", 0.35)
	if not glide(ctx, standCF, gateCF, 1.8, {Ease = "smooth", Speed = 2.2, Fade = {0.4, 1}, KeepEyes = 0.3, Shake = 0.7}) then
		return nil
	end
	-- Se materializa adentro, a buena distancia de los jugadores
	local dest = nil
	for d = 9, 24 do
		local p = spotPos + toShop * d
		if inShop(p, 1) and clearSpot(p) and nearestDist(p) >= 10 then
			dest = p
			break
		end
	end
	if not dest then
		dest = pickSpawn()
	end
	StoreService.Flicker(8)
	setFade(ctx, 1)
	task.wait(0.35)
	local destCF = cfFacing(dest, facePlayer(dest))
	pose(ctx, destCF, {Frozen = true, Stare = true})
	if static then
		static:Destroy()
		static = nil
	end
	Sounds.Play("LightZap", anchor, {Volume = 0.5, PlaybackSpeed = 0.7})
	laugh(anchor, 0.5, 0.8)
	if not glide(ctx, destCF, destCF, 1.0, {Speed = 0, Frozen = true, Stare = true, Fade = {1, 0}}) then
		return nil
	end
	if not stay(ctx, destCF, 0.8, {Frozen = true, Stare = true}) then
		return nil
	end
	return flat(dest), facePlayer(dest)
end

-- Una calle entre las gondolas (el mapa pone las gondolas en Store.Gondolas; cada una trae una pieza "Collision")
local function aislesX()
	local list = {}
	local folder = storeFolder("Gondolas")
	local xs = {}
	if folder then
		for _, g in ipairs(folder:GetChildren()) do
			local col = g:FindFirstChild("Collision")
			if col and col:IsA("BasePart") then
				table.insert(xs, col.Position.X)
			end
		end
	end
	table.sort(xs)
	for i = 2, #xs do
		table.insert(list, (xs[i - 1] + xs[i]) / 2)
	end
	return list
end

-- e) Sale de la oscuridad al fondo de un pasillo, caminando muy despacio con la cabeza temblando
local function sceneCorridor(ctx)
	local zone = shopZone()
	if not zone then
		return nil
	end
	local players = PlayerService.Alive()
	if #players == 0 then
		return nil
	end
	local viewer = players[math.random(1, #players)].Root.Position
	local half = zone.Size / 2
	local center = zone.Position
	-- X: el pasillo entre gondolas mas cercano al jugador (o su propia X)
	local x = viewer.X
	local bestD = math.huge
	for _, ax in ipairs(aislesX()) do
		if math.abs(ax - viewer.X) < bestD then
			bestD, x = math.abs(ax - viewer.X), ax
		end
	end
	x = math.clamp(x, center.X - half.X + 2, center.X + half.X - 2)
	-- Z: el extremo de la tienda mas lejano al jugador; camina hacia el
	local sign = if viewer.Z < center.Z then 1 else -1
	local startZ = center.Z + sign * (half.Z - 2.4)
	local dirZ = Vector3.new(0, 0, -sign)
	local start = Vector3.new(x, 0, startZ)
	local tries = 0
	while (not inShop(start, 1) or not clearSpot(start)) and tries < 8 do
		start = start + dirZ * 1
		tries = tries + 1
	end
	local total = (start - flat(viewer)).Magnitude
	local length = math.clamp(total - 13, 4, 11)
	local stop = start + dirZ * length
	-- Que no termine metido en un mueble ni a menos de 12 studs de nadie
	while length > 3 and (not clearSpot(stop) or nearestDist(stop) < 12) do
		length = length - 1
		stop = start + dirZ * length
	end
	if length < 3 then
		return nil
	end
	local anchor = anchorOf(ctx)
	local startCF, stopCF = cfFacing(start, dirZ), cfFacing(stop, dirZ)

	place(ctx, startCF, 1)
	introLoop(ctx, "SmilerStatic", 0.15)
	-- La luz baja de a poco; vuelve y alla al fondo ya viene caminando
	StoreService.Flicker(6)
	if not stay(ctx, startCF, 1.2, {Frozen = true}) then
		return nil
	end
	local dim = dimLights(ctx, 0.2, 0.8, startCF)
	if not dim then
		return nil
	end
	StoreService.LightsOut(2.8)
	task.delay(2.8, function()
		dim.Restore(1.2)
	end)
	if not stay(ctx, startCF, 0.4, {Frozen = true}) then
		return nil
	end
	if not glide(ctx, startCF, cfFacing(start + dirZ * 0.6, dirZ), 1.0, {Speed = 1.2, Fade = {1, 0.2}, KeepEyes = 0.1, Shake = 1}) then
		return nil
	end
	local walkTime = length / 1.25
	if not glide(ctx, cfFacing(start + dirZ * 0.6, dirZ), stopCF, walkTime, {Speed = 1.25, Lean = 0.2, Shake = 1, Fade = {0.2, 0}, Haunt = 16}) then
		return nil
	end
	StoreService.HauntLights(nil)
	laugh(anchor, 0.45, 0.75)
	if not stay(ctx, stopCF, 1.0, {Frozen = true, Stare = true}) then
		return nil
	end
	return flat(stop), dirZ
end

-- La de siempre: se forma de golpe con las luces parpadeando (por si el mapa no trae lo que pide una escena)
local function sceneDefault(ctx)
	local pos = pickSpawn()
	local face = facePlayer(pos)
	local cf = cfFacing(pos, face)
	place(ctx, cf, 1)
	StoreService.Flicker(10)
	Sounds.Play("LightZap", anchorOf(ctx), {PlaybackSpeed = 0.6})
	glide(ctx, cf, cf, 0.9, {Speed = 0, Frozen = true, Fade = {1, 0}})
	return pos, face
end

local SCENES = {
	{Name = "lights", Fn = sceneLights, Can = function()
		return #entryList() > 0 or StoreService.Marker("BagEntry") ~= nil
	end},
	{Name = "vent", Fn = sceneVent, Can = function()
		return findEntry("Vent") ~= nil
	end},
	{Name = "door", Fn = sceneDoor, Can = function()
		return #doorOptions() > 0
	end},
	{Name = "window", Fn = sceneWindow, Can = function()
		return StoreService.Marker("CustomerSpot") ~= nil and shopZone() ~= nil
	end},
	{Name = "corridor", Fn = sceneCorridor, Can = function()
		return shopZone() ~= nil
	end},
}

local lastScene = nil

-- Elige una escena al azar y nunca la misma dos veces seguidas. forced = nombre (para probar).
local function chooseScene(forced)
	if type(forced) == "string" and forced ~= "" then
		for _, s in ipairs(SCENES) do
			if s.Name == forced then
				lastScene = s.Name
				return s
			end
		end
		if forced == "default" then
			return nil
		end
	end
	local options = {}
	for _, s in ipairs(SCENES) do
		local ok, can = pcall(s.Can)
		if ok and can and s.Name ~= lastScene then
			table.insert(options, s)
		end
	end
	if #options == 0 then
		return nil
	end
	local pick = options[math.random(1, #options)]
	lastScene = pick.Name
	return pick
end

-- Toca la escena y devuelve (pos plana, direccion). Si falla, entra como siempre.
local function playIntro(ctx, forced)
	local scene = chooseScene(forced)
	local pos, heading = nil, nil
	if scene then
		local ok, p, h = pcall(scene.Fn, ctx)
		if ok and p then
			pos, heading = p, h
		elseif not ok then
			warn("Smiler scene '" .. scene.Name .. "' failed: " .. tostring(p))
		end
	end
	if ctx.Stop() then
		return nil, nil
	end
	if not pos or not inShop(pos, 0.5) then
		pos, heading = sceneDefault(ctx)
	end
	heading = flat(heading)
	heading = if heading.Magnitude > 0.05 then heading.Unit else Vector3.new(0, 0, 1)
	-- Entrega a la persecucion en un punto libre del piso (nunca en una esquina ni pegado a un estante)
	if not clearSpot(pos) then
		local free = MonsterNav.OpenFloor(pos, MrBagService.CanStand, {Radius = 12, Body = 1.6})
		if (free - flat(pos)).Magnitude > 0.5 then
			local from, to = cfFacing(pos, heading), cfFacing(free, heading)
			glide(ctx, from, to, math.max(0.8, (free - flat(pos)).Magnitude / 2.5), {Ease = "smooth", Speed = 2.5, Stare = true})
			pos = free
		end
	end
	if ctx.Stop() then
		return nil, nil
	end
	if (ctx.Fade or 0) > 0.01 then
		glide(ctx, cfFacing(pos, heading), cfFacing(pos, heading), 0.5, {Speed = 0, Frozen = true, Fade = {ctx.Fade or 1, 0}})
	end
	setFade(ctx, 0)
	return pos, heading
end

---------------------------------------------------------------------
-- Visita: se queda hasta que le restauran la luz
---------------------------------------------------------------------
-- opts: {Speed, Duration, OnCatch = function(player), ShouldStop = function() -> bool, Scene = nombre de escena (opcional)}
-- Devuelve "restored", "timeout" o "stopped". Bloquea hasta que se va.
-- Para probar una escena: workspace:SetAttribute("SmilerScene", "lights" | "vent" | "door" | "window" | "corridor") y luego DebugGame "smiler".
function SmilerService.Run(opts)
	local model, rig = build()
	model:SetAttribute("MonsterRun", true) -- MonsterDirector.Sweep lo borra si algo falla y queda perdido
	local run = {Restored = false}
	currentRun = run
	local speed = opts.Speed or SmilerService.SpeedFor(3, 1)
	local duration = opts.Duration or MAX_DURATION
	local ctx = {
		Model = model, Rig = rig, AnimT = 0, Cleanups = {}, Sounds = {},
		Stop = function()
			return opts.ShouldStop ~= nil and opts.ShouldStop() == true
		end,
	}

	local forced = opts.Scene or workspace:GetAttribute("SmilerScene")
	if workspace:GetAttribute("SmilerScene") ~= nil then
		workspace:SetAttribute("SmilerScene", nil)
	end

	local staticSound = nil
	local result = "timeout"
	local pos = Vector3.zero

	local ok, err = pcall(function()
		local p, heading = playIntro(ctx, forced)
		if not p then
			result = "stopped"
			return
		end
		pos = p
		dropIntroSounds(ctx)
		setFuseActive(true)

		local lastStatic = 0.5
		staticSound = Sounds.Loop("SmilerStatic", soundAnchor(rig), {Volume = lastStatic})
		local staticOn = true
		local started = os.clock()
		local vel = Vector3.zero
		local animT = ctx.AnimT
		local stepDist = 0
		local nextGiggle = started + 3
		local nextSpark = started + 2
		local lastHaunt = false
		local noPlayersFor = 0
		-- Guia: Pathfinding + esquivar paredes + detector de atasco
		local nav = MonsterNav.new(MrBagService.CanStand, {Ignore = {model}})
		table.insert(ctx.Cleanups, function()
			nav:Destroy()
		end)

		while true do
			local dt = RunService.Heartbeat:Wait()
			local now = os.clock()
			if ctx.Stop() then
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

			local alive = PlayerService.Alive()
			if #alive == 0 then
				-- Nadie vivo en la tienda: no se queda para siempre
				noPlayersFor = noPlayersFor + dt
				if noPlayersFor > 4 then
					result = "timeout"
					return
				end
			else
				noPlayersFor = 0
			end

			local watched = watchers(model, rig) > 0
			local canMove = not watched and now - started >= GRACE

			-- Jugador visible mas cercano (los que estan tras una puerta cerrada se salvan)
			local best, bestDist = nil, math.huge
			for _, entry in ipairs(alive) do
				if not StoreService.IsHidden(entry.Root.Position, pos) then
					local d = (flat(entry.Root.Position) - pos).Magnitude
					if d < bestDist then
						best, bestDist = entry, d
					end
				end
			end

			local want = Vector3.zero
			local dir = Vector3.zero
			if canMove and best then
				local targetPos = flat(best.Root.Position)
				local myRegion = StoreService.RegionOf(pos) or "Door"
				local targetRegion = StoreService.RegionOf(targetPos)
				-- Respaldo si Pathfinding no encuentra camino: pasar por la puerta del cuarto (el del jugador o el suyo)
				local via = nil
				if targetRegion and myRegion ~= "Door" and targetRegion ~= myRegion then
					local room = if targetRegion ~= "Shop" then targetRegion else myRegion
					local doorPos = StoreService.DoorPoint(room)
					if doorPos then
						via = flat(doorPos)
					end
				end
				dir = nav:Steer(pos, targetPos, dt, {Moving = true, Via = via})
				if dir.Magnitude > 0.05 then
					-- Va mas despacio mientras gira (curvas abiertas, nunca un giro en seco)
					local turnFactor = math.clamp(0.25 + heading:Dot(dir) * 0.75, 0.2, 1)
					want = dir * math.min(speed * turnFactor, (targetPos - pos).Magnitude / math.max(dt, 1 / 240))
				end
			else
				nav:Idle(pos)
			end

			-- Luz roja: si lo miran se queda clavado donde esta. Luz verde: arranca rapido pero no de golpe.
			if watched then
				vel = Vector3.zero
			else
				vel = vel:Lerp(want, 1 - math.exp(-dt * 8))
			end
			local before = pos
			local step = vel * dt
			if step.Magnitude > 0.0005 then
				local blocked = nav:Blocked(pos, step.Unit, step.Magnitude + 1.4)
				for _, try in ipairs({step, Vector3.new(step.X, 0, 0), Vector3.new(0, 0, step.Z)}) do
					if try.Magnitude > 0.0005 and MrBagService.CanStand(pos + try, pos)
						and (not blocked or not nav:Blocked(pos, try.Unit, try.Magnitude + 1.4)) then
						pos = pos + try
						break
					end
				end
			end
			local speedNow = (pos - before).Magnitude / math.max(dt, 1 / 240)
			local moving = speedNow > 0.4 and not watched
			if moving then
				animT = animT + dt
			end
			-- El cuerpo gira de a poco hacia donde camina
			if dir.Magnitude > 0.05 and not watched then
				heading = turnToward(heading, dir, 5 * dt)
			end

			-- Sonido: estatica y risitas solo mientras se mueve; congelado, silencio total.
			-- Cuanto mas cerca esta, mas fuerte la estatica y mas seguidas las risitas.
			local closeness = math.clamp(1 - (bestDist - 4) / 30, 0, 1)
			if staticSound then
				if moving ~= staticOn then
					staticOn = moving
					if moving then
						staticSound:Resume()
					else
						staticSound:Pause()
					end
				end
				local vol = 0.25 + closeness * 0.4
				if math.abs(vol - lastStatic) > 0.03 then
					lastStatic = vol
					staticSound.Volume = vol
				end
			end
			if moving then
				stepDist = stepDist + speedNow * dt
				if stepDist >= 3.8 then
					stepDist = stepDist - 3.8
					Sounds.Play("Footstep", soundAnchor(rig), {Volume = 0.3, PlaybackSpeed = 1.15})
				end
				if now >= nextGiggle then
					nextGiggle = now + (2.6 + math.random() * 2.5) * (1 - closeness * 0.4)
					laugh(soundAnchor(rig), 0.4 + closeness * 0.1, 0.9 + math.random() * 0.15)
				end
				StoreService.HauntLights(pos, 14)
				lastHaunt = true
			elseif lastHaunt then
				lastHaunt = false
				StoreService.HauntLights(nil)
			end
			-- Chispas de la caja de fusibles (se oyen aunque no la veas)
			if now >= nextSpark then
				nextSpark = now + 3 + math.random() * 4
				fuseSpark()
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
				Tilt = math.sin(animT * 1.9) * 0.15,
				Agitation = 0.15,
				Shake = closeness * 0.5,
			})
		end
	end)

	-- Se va
	if staticSound then
		staticSound:Destroy()
	end
	dropIntroSounds(ctx)
	for _, fn in ipairs(ctx.Cleanups) do
		pcall(fn)
	end
	setFuseActive(false)
	currentRun = nil
	StoreService.HauntLights(nil)
	if result == "restored" then
		StoreService.Flicker(8)
		if fuse and fuse.Part and fuse.Part.Parent then
			Sounds.Play("Breaker", fuse.Part, {Volume = 0.7})
		end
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
local glimpseBatch = nil -- modelos de la aparicion en curso: se borran si algo falla a medias

-- Lo deja parado en pos mirando a faceDir hasta que lo vean, keep() sea false o pasen maxSeconds.
-- o: {Ghost = transparencia final (0 a 1), Tilt, Lean}
local function glimpse(pos, faceDir, keep, maxSeconds, o)
	o = o or {}
	local ghost = o.Ghost or 0
	local model, rig = build()
	if glimpseBatch then
		table.insert(glimpseBatch, model)
	end
	local root = CFrame.lookAt(pos, pos + faceDir)
	SmilerModel.SetFade(rig, 1)
	SmilerModel.Pose(rig, root, {Time = 0, Frozen = true})
	model.Parent = workspace
	task.spawn(fade, rig, model, 1, ghost, 0.9)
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
		-- Quieto como una estatua; la cabeza se clava en el jugador mas cercano
		SmilerModel.Pose(rig, root, {Time = 0, LookAt = nearestHead(pos), Frozen = os.clock() - started > 0.5, Stare = true, Tilt = o.Tilt, Lean = o.Lean})
	end
	if seenIt then
		-- Se esfuma en cuanto lo miran
		Sounds.Play("LightZap", soundAnchor(rig), {Volume = 0.5, PlaybackSpeed = 1.4})
		StoreService.Flicker(3)
		fade(rig, model, ghost, 1, 0.3)
	else
		fade(rig, model, ghost, 1, 0.6)
	end
	model:Destroy()
	return true
end

-- Algun jugador vivo lo veria en p (a la altura de la cabeza)?
local function visibleToSomeone(p, minD, maxD)
	for _, entry in ipairs(PlayerService.Alive()) do
		local d = (flat(entry.Root.Position) - flat(p)).Magnitude
		if d >= minD and d <= maxD and lineOfSight(entry.Root.Position + Vector3.new(0, 1.5, 0), p + Vector3.new(0, 8, 0), {entry.Player.Character}) then
			return entry
		end
	end
	return nil
end

-- Parado detras del vecino que esta en la ventanilla
local function glimpseWindow(keep)
	local spot = StoreService.Marker("CustomerSpot")
	local shop = shopZone()
	if not spot then
		return false
	end
	local toShop = if shop then flat(shop.Position - spot.Position) else Vector3.new(0, 0, 1)
	toShop = if toShop.Magnitude > 0.1 then toShop.Unit else Vector3.new(0, 0, 1)
	local side = Vector3.new(-toShop.Z, 0, toShop.X) * (if math.random() < 0.5 then 1 else -1)
	local pos = flat(spot.Position) - toShop * 3.4 + side * 1.7
	return glimpse(pos, toShop, keep, 6, {Tilt = 0.3, Ghost = 0.15})
end

-- Al fondo de la tienda, lejos pero a la vista de alguien
local function glimpseHall(keep)
	local zone = shopZone()
	if not zone then
		return false
	end
	local players = PlayerService.Alive()
	if #players == 0 then
		return false
	end
	local half = zone.Size / 2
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
		if okPoint and clearSpot(p) then
			local face = flat(viewer.Root.Position - p)
			return glimpse(p, if face.Magnitude > 0.1 then face.Unit else Vector3.new(0, 0, 1), keep, 7, {Tilt = 0.3})
		end
	end
	return false
end

-- Asomado detras de una gondola: se le ve la cabeza y los hombros por encima de la repisa, ladeado
local function glimpseGondola(keep)
	local folder = storeFolder("Gondolas")
	local players = PlayerService.Alive()
	if not folder or #players == 0 then
		return false
	end
	local options = {}
	for _, g in ipairs(folder:GetChildren()) do
		local col = g:FindFirstChild("Collision")
		if col and col:IsA("BasePart") then
			for _, entry in ipairs(players) do
				local dx = col.Position.X - entry.Root.Position.X
				local dist = (flat(col.Position) - flat(entry.Root.Position)).Magnitude
				-- Del otro lado de la gondola respecto del jugador, ni muy cerca ni muy lejos
				if math.abs(dx) > 3.5 and dist > 8 and dist < 38 then
					local sign = if dx >= 0 then 1 else -1
					local p = Vector3.new(col.Position.X + sign * (col.Size.X / 2 + 0.7), 0, col.Position.Z + (math.random() - 0.5) * col.Size.Z * 0.6)
					table.insert(options, {Pos = p, Viewer = entry})
				end
			end
		end
	end
	for _ = 1, math.min(#options, 8) do
		local i = math.random(1, #options)
		local o = table.remove(options, i)
		if clearSpot(o.Pos) and lineOfSight(o.Viewer.Root.Position + Vector3.new(0, 1.5, 0), o.Pos + Vector3.new(0, 8.2, 0), {o.Viewer.Player.Character}) then
			local face = flat(o.Viewer.Root.Position - o.Pos)
			return glimpse(o.Pos, face.Unit, keep, 7, {Tilt = 0.45, Lean = 0.3})
		end
	end
	return false
end

-- En el monitor de camaras de la oficina: una silueta con la sonrisa en uno de los cuadros, entre la estatica
local function glimpseMonitor(keep)
	local store = workspace:FindFirstChild("Store")
	local monitor = store and store:FindFirstChild("SecurityMonitor", true)
	local screen = monitor and monitor:FindFirstChild("Screen")
	if not screen or not screen:IsA("BasePart") or not keep() then
		return false
	end
	local near = nearestDist(screen.Position)
	if near > 45 then
		return false
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SmilerFeed"
	gui.Face = Enum.NormalId.Back -- el mismo lado que la cuadricula del mapa
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 100
	gui.LightInfluence = 0
	gui.Parent = screen

	local q = math.random(0, 3)
	local qx, qy = (q % 2) * 0.5, math.floor(q / 2) * 0.5
	local function frame(parent, pos, size, color, transparency)
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.Position = UDim2.fromScale(pos[1], pos[2])
		f.Size = UDim2.fromScale(size[1], size[2])
		f.BackgroundColor3 = color
		f.BackgroundTransparency = transparency or 0
		f.Parent = parent
		return f
	end
	local cell = frame(gui, {qx + 0.012, qy + 0.012}, {0.476, 0.476}, Color3.fromRGB(10, 14, 16))
	local tag = Instance.new("TextLabel")
	tag.BackgroundTransparency = 1
	tag.Position = UDim2.fromScale(0.05, 0.04)
	tag.Size = UDim2.fromScale(0.4, 0.14)
	tag.Text = "CAM " .. (q + 1)
	tag.TextColor3 = Color3.fromRGB(120, 200, 140)
	tag.Font = Enum.Font.Code
	tag.TextScaled = true
	tag.TextXAlignment = Enum.TextXAlignment.Left
	tag.Parent = cell
	-- La figura: delgada y palida, con la cabeza ladeada y una sonrisa de dientes
	local figure = Instance.new("Frame")
	figure.BackgroundTransparency = 1
	figure.Position = UDim2.fromScale(0.3, 0.12)
	figure.Size = UDim2.fromScale(0.4, 0.86)
	figure.Rotation = 0
	figure.Parent = cell
	frame(figure, {0.4, 0.34}, {0.2, 0.62}, Color3.fromRGB(34, 34, 40))
	frame(figure, {0.32, 0.36}, {0.07, 0.5}, Color3.fromRGB(34, 34, 40))
	frame(figure, {0.61, 0.36}, {0.07, 0.5}, Color3.fromRGB(34, 34, 40))
	local headHolder = Instance.new("Frame")
	headHolder.BackgroundTransparency = 1
	headHolder.Position = UDim2.fromScale(0.36, 0.06)
	headHolder.Size = UDim2.fromScale(0.28, 0.3)
	headHolder.Rotation = (if math.random() < 0.5 then -1 else 1) * (14 + math.random() * 10)
	headHolder.Parent = figure
	local skull = frame(headHolder, {0, 0}, {1, 1}, Color3.fromRGB(205, 208, 204))
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = skull
	frame(headHolder, {0.22, 0.28}, {0.14, 0.08}, Color3.fromRGB(10, 10, 12))
	frame(headHolder, {0.64, 0.28}, {0.14, 0.08}, Color3.fromRGB(10, 10, 12))
	for i = 0, 6 do
		local u = i / 6 * 2 - 1
		frame(headHolder, {0.5 + u * 0.3 - 0.035, 0.62 - (1 - u * u) * -0.08 - 0.08}, {0.07, 0.07}, Color3.fromRGB(245, 242, 230))
	end
	local noise = {}
	for i = 1, 5 do
		noise[i] = frame(cell, {math.random() * 0.8, math.random()}, {0.2 + math.random() * 0.3, 0.012}, Color3.fromRGB(180, 180, 180), 0.35)
	end

	Sounds.Play("SmilerStatic", screen, {Volume = 0.35, Duration = 3.5})
	task.delay(1.2, function()
		if gui.Parent then
			Sounds.Play("SmilerLaugh", screen, {Volume = 0.2, PlaybackSpeed = 0.8})
		end
	end)
	-- Parpadea y se corta: la figura aparece y desaparece entre la estatica
	local t0 = os.clock()
	local total = 3.5 + math.random() * 1.5
	while os.clock() - t0 < total and keep() do
		figure.Visible = math.random() > 0.18
		for _, n in ipairs(noise) do
			n.Position = UDim2.fromScale(math.random() * 0.8, math.random())
		end
		task.wait(0.08 + math.random() * 0.12)
	end
	gui:Destroy()
	return true
end

-- Reflejado en el vidrio de la ventana lateral: aparece detras de quien esta cerca, como en el reflejo
local function glimpseReflection(keep)
	local e = findEntry("SideWindow")
	local glass = e and e.Model:FindFirstChild("Glass", true)
	if not glass or not glass:IsA("BasePart") then
		return false
	end
	local s = glass.Size
	local axis
	if s.X <= s.Y and s.X <= s.Z then
		axis = glass.CFrame.RightVector
	elseif s.Y <= s.Z then
		axis = glass.CFrame.UpVector
	else
		axis = glass.CFrame.LookVector
	end
	local n = flat(axis)
	if n.Magnitude < 0.2 then
		return false
	end
	n = n.Unit
	for _, entry in ipairs(PlayerService.Alive()) do
		local rel = flat(entry.Root.Position - glass.Position)
		local d = rel.Magnitude
		if d > 4 and d < 18 then
			-- n apunta hacia el lado donde esta el jugador
			local inward = if rel:Dot(n) >= 0 then n else -n
			-- Detras del jugador, mas adentro de la tienda; su reflejo queda del otro lado del vidrio, a la misma distancia
			local behindPlayer = flat(entry.Root.Position) + inward * 6
			local dist = (behindPlayer - flat(glass.Position)):Dot(inward)
			local image = behindPlayer - inward * (2 * dist)
			if lineOfSight(entry.Root.Position + Vector3.new(0, 1.5, 0), image + Vector3.new(0, 8, 0), {entry.Player.Character, glass}) then
				Sounds.Play("Knock", glass, {Volume = 0.25, PlaybackSpeed = 1.7})
				return glimpse(image, inward, keep, 5, {Ghost = 0.55, Tilt = 0.4})
			end
		end
	end
	return false
end

-- En la calle, bajo el poste de luz que parpadea
local function glimpseStreet(keep)
	local street = workspace:FindFirstChild("Street")
	local lampHead = street and street:FindFirstChild("LampHead")
	if not lampHead then
		return false
	end
	-- Bajo el poste, un poco mas lejos de la tienda que el, mirando hacia la tienda (sin depender de hacia donde cae la calle)
	local shop = shopZone()
	local toStore = if shop then flat(shop.Position - lampHead.Position) else Vector3.new(0, 0, 1)
	toStore = if toStore.Magnitude > 0.5 then toStore.Unit else Vector3.new(0, 0, 1)
	local pos = flat(lampHead.Position) - toStore * 3.2
	if not visibleToSomeone(pos, 4, 70) then
		return false
	end
	local light = lampHead:FindFirstChildWhichIsA("Light")
	local face = toStore
	task.spawn(function()
		local stop = os.clock() + 3
		while os.clock() < stop and light and lampHead.Parent do
			light.Enabled = math.random() > 0.35
			task.wait(0.1 + math.random() * 0.25)
		end
		if light then
			light.Enabled = true
		end
	end)
	Sounds.Play("LightZap", lampHead, {Volume = 0.3})
	return glimpse(pos, face, keep, 6, {Tilt = 0.35})
end

local GLIMPSES = {
	{Name = "window", Fn = glimpseWindow, Weight = 3, NeedsCustomer = true},
	{Name = "hall", Fn = glimpseHall, Weight = 2},
	{Name = "gondola", Fn = glimpseGondola, Weight = 3},
	{Name = "monitor", Fn = glimpseMonitor, Weight = 2},
	{Name = "reflection", Fn = glimpseReflection, Weight = 2},
	{Name = "street", Fn = glimpseStreet, Weight = 2},
}
local lastGlimpse = nil

-- Elige una aparicion al azar con peso, distinta de la anterior. exclude = nombres que ya fallaron esta vez.
local function pickGlimpse(hasCustomer, exclude)
	local options, total = {}, 0
	for _, g in ipairs(GLIMPSES) do
		if g.Name ~= lastGlimpse and not exclude[g.Name] and (not g.NeedsCustomer or (hasCustomer and hasCustomer())) then
			table.insert(options, g)
			total = total + g.Weight
		end
	end
	if total == 0 then
		return nil
	end
	local r = math.random() * total
	for _, g in ipairs(options) do
		r = r - g.Weight
		if r <= 0 then
			return g
		end
	end
	return options[#options]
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
			-- Si el lugar elegido no sirve ahora (nadie lo veria), prueba otro
			local tried = {}
			for _ = 1, 4 do
				local g = pickGlimpse(hasCustomer, tried)
				if not g or not keep() then
					break
				end
				glimpseBatch = {}
				local mine = glimpseBatch
				local ok, shown = pcall(g.Fn, keep)
				glimpseBatch = nil
				if not ok then
					warn("Smiler glimpse '" .. g.Name .. "' failed: " .. tostring(shown))
				end
				for _, m in ipairs(mine) do
					if m.Parent then
						m:Destroy()
					end
				end
				if ok and shown then
					lastGlimpse = g.Name
					break
				end
				tried[g.Name] = true
			end
		end
		gap = math.max(16, 44 - (nightNumber - 3) * 8) + math.random() * 14
	end
end

return SmilerService
