-- SmilerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > SmilerService
-- Peekaboo Pete (kind "Smiler"): un hombre palido y altisimo con una sonrisa enorme. Solo avanza cuando NADIE lo esta
-- mirando. Se acerca al jugador mas cercano; si lo toca, ese jugador queda atrapado.
-- Si lo miran mucho rato, la luz falla un instante y, cuando vuelve, esta en otro lado y mas cerca (nunca a menos de
-- BLINK_NEAR). A veces da un rodeo para llegar por la espalda, y grita al lanzarse.
-- Se va cuando alguien restaura la luz en la caja de fusibles ("Restore power", 3 segundos sosteniendo) mientras los
-- demas lo vigilan, o cuando se le acaba el tiempo. Con un solo jugador se puede: camina de espaldas mirandolo.
--
-- Cada visita empieza con una escena al azar (nunca la misma dos veces seguidas): el ducto del techo, la puerta de la
-- bodega o del cuarto frio, detras del vecino de la ventanilla, la ventana o la puerta trasera con las luces fallando,
-- Entradas y salidas: ver MonsterNav (nunca aparece ni se desvanece a la vista).
--
-- "Mirarlo": MonsterClient manda cada 0.2 s si la camara lo ve (RemoteEvent Remotes.MonsterLook). El servidor
-- no se fia: comprueba la distancia, que lo que dice la camara coincida con donde esta y tira un rayo desde la
-- cabeza del jugador. Si un cliente no manda nada, se usa hacia donde mira el cuerpo del jugador.
--
-- Guia de la caja de fusibles (la dibuja MonsterClient en cada jugador). Cuando esta adentro y se puede restaurar:
--   * workspace atributo "FuseBoxActive" (bool): true mientras hay que restaurar la luz. Es el interruptor de la guia.
--   * la caja (Store.FuseBox, o el modelo que arma este modulo si el mapa no la trae) lleva la etiqueta "FuseBoxTarget".
--   * un zumbido y chispas salen de la caja mientras tanto, y su lamparita se pone roja.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local SmilerModel = require(Shared:WaitForChild("SmilerModel"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local GameRandom = require(Modules:WaitForChild("GameRandom"))
local MonsterNav = require(Modules:WaitForChild("MonsterNav"))
local DoorSiege = require(Modules:WaitForChild("DoorSiege"))
local math = GameRandom.Math

local SmilerService = {}

local TAG = "Smiler"
local CATCH_DISTANCE = 2.8
local MAX_WATCH_DISTANCE = 90
local REPORT_FRESH = 1.0         -- segundos que vale el ultimo reporte de un cliente
local MIN_LOOK_DOT = 0.3         -- lo que dice la camara tiene que apuntar mas o menos hacia el
local WATCH_EVERY = 1 / 12       -- cada cuanto se comprueba quien lo mira
local HOLD_TIME = 3
local GRACE = 2.5                -- tras entrar se queda quieto un momento
local DEFAULT_DURATION = 60
local STARE_MAX = {5, 8}         -- segundos seguidos que aguanta que lo miren antes de hacer fallar la luz
local BLINK_GAP = 6              -- descanso minimo entre un apagon y otro
local BLINK_NEAR = 7.5           -- con la luz apagada nunca se acerca mas que esto: da tiempo de volver a mirarlo
local EXITS = {"SideWindow", "BackDoor", "Vent", "FrontShutter"}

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
	local last = reports[player]
	if last and os.clock() - last.T < 0.08 then
		return -- el cliente manda 5 por segundo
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

-- Este jugador lo ve ahora?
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
	local ignore = {model, char}
	return MonsterNav.LineOfSight(origin, head, ignore) or MonsterNav.LineOfSight(origin, chest, ignore)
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
	model:SetAttribute("Kind", "Smiler")
	CollectionService:AddTag(model, TAG)
	CollectionService:AddTag(model, "Monster")
	return model, rig
end

local function soundAnchor(rig)
	if rig.HeadPart then
		return rig.HeadPart
	end
	return rig.Parts[1] and rig.Parts[1].Part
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

-- La risa nunca pasa de un volumen moderado (el juego es para todo publico)
local function laugh(anchor, volume, speed)
	Sounds.Play("SmilerLaugh", anchor, {Volume = math.min(volume, 0.5), PlaybackSpeed = speed or 1})
end

-- Lo que MonsterNav usa para moverlo. Cuando no camina (Speed nil) clava la cabeza en quien este cerca.
local function actorFor(model, rig, stop, tilt)
	return {
		Model = model,
		Pose = function(cf, st)
			st.LookAt = st.LookAt or (nearestHead(cf.Position))
			st.Stare = st.Speed == nil or st.Speed < 0.5
			st.Tilt = tilt
			SmilerModel.Pose(rig, cf, st)
		end,
		Show = function()
			model.Parent = workspace
		end,
		Anchor = function()
			return soundAnchor(rig)
		end,
		Stop = stop,
	}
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
		if currentRun and now - lastWarn > 8 then
			lastWarn = now
			-- Solo a los companeros: quien la esta usando ya lo sabe
			local text = player.DisplayName .. " is fixing the power. Watch " .. Config.MonsterName("Smiler") .. "!"
			for _, other in ipairs(PlayerService.MatchPlayers()) do
				if other ~= player then
					remotes.Notify:FireClient(other, text)
				end
			end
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
-- Mapa: todo se busca por nombre (Workspace.Store: Rooms, Markers, Zones...) y nada va en coordenadas fijas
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

local function findEntry(kind)
	for _, e in ipairs(MonsterNav.Entries()) do
		if e.Kind == kind then
			return e
		end
	end
	return nil
end

function SmilerService.SpeedFor(night, mode)
	return math.min(11, 7.3 + 0.4 * math.max(0, (night or 3) - 3) + 0.3 * ((mode or 1) - 1))
end

---------------------------------------------------------------------
-- Escenas de entrada. ctx = {Model, Rig, Actor, Fix, Sounds}. Cada una devuelve (pos, direccion) o nil.
---------------------------------------------------------------------
local function introLoop(ctx, volume)
	local s = Sounds.Loop("SmilerStatic", soundAnchor(ctx.Rig), {Volume = volume})
	if s then
		table.insert(ctx.Sounds, s)
	end
end

local function enterBy(ctx, kinds)
	local entry = MonsterNav.PickEntry(kinds)
	if not entry then
		return nil
	end
	return MonsterNav.Enter(ctx.Actor, entry, ctx.Fix)
end

-- Se arrastra por el ducto del techo, cuelga con los brazos por delante, mira y cae
local function sceneVent(ctx)
	introLoop(ctx, 0.15)
	local pos, face = enterBy(ctx, {"Vent"})
	if pos then
		laugh(soundAnchor(ctx.Rig), 0.45, 0.75)
	end
	return pos, face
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

-- Cuartos con la puerta abierta, nadie adentro y el fondo fuera de la vista
local function doorOptions(model)
	local list = {}
	for _, room in ipairs({"Bodega", "Cooler"}) do
		local geo = StoreService.IsDoorOpen(room) and roomGeometry(room)
		if geo then
			local occupied = false
			for _, entry in ipairs(PlayerService.Alive()) do
				if StoreService.RegionOf(entry.Root.Position) == room then
					occupied = true
				end
			end
			geo.Deep = geo.Door + geo.Inward * math.min(geo.Depth * 0.55, 7)
			local hidden = not MonsterNav.Watched({geo.Deep + Vector3.new(0, 4, 0), geo.Deep + Vector3.new(0, 7.5, 0)}, {model})
			if not occupied and hidden then
				table.insert(list, geo)
			end
		end
	end
	return list
end

-- Se asoma despacio por la puerta de la bodega o del cuarto frio con la cabeza ladeada, y luego sale
local function sceneDoor(ctx)
	local options = doorOptions(ctx.Model)
	if #options == 0 then
		return nil
	end
	local g = options[math.random(1, #options)]
	local peek = g.Door + g.Inward * 1.4
	local out = g.Door - g.Inward * 2.2
	for _, d in ipairs({3.6, 3.0, 2.4}) do
		local p = g.Door - g.Inward * d
		if inShop(p, 0.5) and clearSpot(p) then
			out = p
			break
		end
	end
	local toShop = -g.Inward
	local actor = ctx.Actor
	actor.Pose(MonsterNav.Face(g.Deep, toShop), {Time = os.clock()})
	actor.Show()
	introLoop(ctx, 0.15)
	Sounds.Play("Whisper", actor.Anchor(), {Volume = 0.5})
	local walk = math.clamp((g.Deep - peek).Magnitude / 1.7, 2.5, 5.5)
	MonsterNav.Move(actor, MonsterNav.Face(g.Deep, toShop), MonsterNav.Face(peek, toShop), walk, {Ease = "linear"})
	-- Asomado en el marco, clavado, la cabeza girada hacia quien este
	laugh(actor.Anchor(), 0.45, 0.7)
	StoreService.Flicker(3)
	MonsterNav.Hold(actor, MonsterNav.Face(peek, toShop), 1.8)
	MonsterNav.Path(actor, MonsterNav.Face(peek, toShop), {}, {
		{At = MonsterNav.Face(peek:Lerp(out, 0.4), toShop), T = 0.7, Pose = {Crouch = 0.35}},
		{At = MonsterNav.Face(out, toShop), T = 1.0, Pose = {}},
	})
	return out, toShop
end

-- Hay un vecino parado en la ventanilla? (cualquier modelo con Humanoid que no sea jugador ni monstruo)
local function customerNear(pos, except)
	for _, part in ipairs(workspace:GetPartBoundsInRadius(pos, 4.5)) do
		local m = part:FindFirstAncestorOfClass("Model")
		if m and m ~= except and m:FindFirstChildOfClass("Humanoid") and not Players:GetPlayerFromCharacter(m)
			and not CollectionService:HasTag(m, "Monster") then
			return true
		end
	end
	return false
end

-- Llega caminando detras del vecino de la ventanilla, lo mira todo hasta que se va y trepa adentro
local function sceneWindow(ctx)
	local spot = StoreService.Marker("CustomerSpot")
	local entry = findEntry("FrontShutter")
	if not spot or not entry then
		return nil
	end
	local spotPos = flat(spot.Position)
	local toShop = flat(entry.Inside - entry.Outside)
	toShop = if toShop.Magnitude > 0.1 then toShop.Unit else Vector3.new(0, 0, 1)
	local side = Vector3.new(-toShop.Z, 0, toShop.X) * (if math.random() < 0.5 then 1 else -1)
	local behind = spotPos - toShop * 3.4 + side * 1.3
	local from = behind + side * 12
	local actor = ctx.Actor
	if MonsterNav.Watched({from + Vector3.new(0, 4, 0), from + Vector3.new(0, 7.5, 0)}, {ctx.Model}) then
		return nil
	end
	actor.Pose(MonsterNav.Face(from, -side), {Time = os.clock()})
	actor.Show()
	Sounds.Play("LightZap", actor.Anchor(), {Volume = 0.3, PlaybackSpeed = 0.6})
	MonsterNav.Move(actor, MonsterNav.Face(from, -side), MonsterNav.Face(behind, -side), 2.6, {Ease = "linear"})
	MonsterNav.Move(actor, MonsterNav.Face(behind, -side), MonsterNav.Face(behind, toShop), 0.6)
	-- Quieto mientras haya vecino (de 3 a 8 segundos), mirando hacia la tienda
	local t0 = os.clock()
	while os.clock() - t0 < 8 and not actor.Stop() do
		if os.clock() - t0 > 3 and not customerNear(spotPos, ctx.Model) then
			break
		end
		MonsterNav.Hold(actor, MonsterNav.Face(behind, toShop), 0.5)
	end
	introLoop(ctx, 0.3)
	actor.From = behind
	local pos, face = MonsterNav.Enter(actor, entry, ctx.Fix)
	actor.From = nil
	laugh(actor.Anchor(), 0.5, 0.8)
	return pos, face
end

-- Se va la luz un momento y entra por la ventana o por la puerta trasera
local function sceneLights(ctx)
	introLoop(ctx, 0.2)
	StoreService.Flicker(8)
	task.wait(1)
	StoreService.LightsOut(2.2)
	local pos, face = enterBy(ctx, {"SideWindow", "BackDoor"})
	if pos then
		laugh(soundAnchor(ctx.Rig), 0.4, 0.8)
		MonsterNav.Hold(ctx.Actor, MonsterNav.Face(pos, face), 0.8)
	end
	return pos, face
end

local SCENES = {
	{Name = "vent", Fn = sceneVent, Can = function()
		return findEntry("Vent") ~= nil
	end},
	{Name = "door", Fn = sceneDoor, Can = function(model)
		return #doorOptions(model) > 0
	end},
	{Name = "window", Fn = sceneWindow, Can = function()
		return StoreService.Marker("CustomerSpot") ~= nil and findEntry("FrontShutter") ~= nil
	end},
	{Name = "lights", Fn = sceneLights, Can = function()
		return findEntry("SideWindow") ~= nil or findEntry("BackDoor") ~= nil
	end},
}

local lastScene = nil

-- Elige una escena al azar y nunca la misma dos veces seguidas. forced = nombre (para probar).
local function chooseScene(forced, model)
	local options = {}
	for _, s in ipairs(SCENES) do
		if s.Name == forced then
			lastScene = s.Name
			return s
		end
		if s.Name ~= lastScene and s.Can(model) then
			table.insert(options, s)
		end
	end
	local pick = GameRandom.Pick(options)
	lastScene = pick and pick.Name
	return pick
end

-- Toca la escena y devuelve (pos plana, direccion). Si no se puede, entra por cualquier salida.
local function playIntro(ctx, forced)
	local scene = chooseScene(forced, ctx.Model)
	local pos, heading = nil, nil
	if scene then
		local ok, p, h = pcall(scene.Fn, ctx)
		if ok then
			pos, heading = p, h
		else
			warn("Smiler scene '" .. scene.Name .. "' failed: " .. tostring(p))
		end
	end
	if not pos then
		pos, heading = MonsterNav.Enter(ctx.Actor, MonsterNav.PickEntry(EXITS), ctx.Fix)
	end
	heading = flat(heading)
	heading = if heading.Magnitude > 0.05 then heading.Unit else Vector3.new(0, 0, 1)
	-- Entrega a la persecucion en un punto libre del piso (nunca en una esquina ni pegado a un estante)
	if not clearSpot(pos) then
		local free = MonsterNav.OpenFloor(pos, MonsterNav.CanStand, {Radius = 12, Body = 1.6})
		if (free - flat(pos)).Magnitude > 0.5 then
			MonsterNav.Move(ctx.Actor, MonsterNav.Face(pos, heading), MonsterNav.Face(free, heading), math.max(0.8, (free - flat(pos)).Magnitude / 2.5))
			pos = free
		end
	end
	return pos, heading
end

---------------------------------------------------------------------
-- Visita: se queda hasta que le restauran la luz o se le acaba el tiempo
---------------------------------------------------------------------
-- opts: {Speed, Duration, Night, Mode, OnCatch = function(player), ShouldStop = function() -> bool, Scene (opcional)}
-- Devuelve "restored", "gaveup", "timeout" o "stopped". Bloquea hasta que se va.
-- Para probar una escena: workspace:SetAttribute("SmilerScene", "lights" | "vent" | "door" | "window") y luego DebugGame "smiler".
function SmilerService.Run(opts)
	local model, rig = build()
	model:SetAttribute("MonsterRun", true) -- MonsterDirector.Sweep lo borra si algo falla y queda perdido
	local run = {Restored = false}
	currentRun = run
	local speed = opts.Speed or SmilerService.SpeedFor(3, 1)
	local duration = opts.Duration or DEFAULT_DURATION
	local function stopped()
		return opts.ShouldStop ~= nil and opts.ShouldStop() == true
	end
	local ctx = {Model = model, Rig = rig, Actor = actorFor(model, rig, stopped), Fix = MonsterNav.NewFix(), Sounds = {}}
	local function dropIntroSounds()
		for _, s in ipairs(ctx.Sounds) do
			s:Destroy()
		end
		table.clear(ctx.Sounds)
	end

	local forced = opts.Scene or workspace:GetAttribute("SmilerScene")
	workspace:SetAttribute("SmilerScene", nil)

	local staticSound = nil
	local result = "stopped"

	local ok, err = pcall(function()
		local pos, heading = playIntro(ctx, forced)
		dropIntroSounds()
		if not stopped() then
			setFuseActive(true)
			result = "timeout"
		end

		local lastStatic = 0.5
		staticSound = Sounds.Loop("SmilerStatic", soundAnchor(rig), {Volume = lastStatic})
		local staticOn = true
		local started = os.clock()
		local vel = Vector3.zero
		local animT = 0
		local stepDist = 0
		local nextGiggle = started + 3
		local nextSpark = started + 2
		local nextWatch = 0
		local watched = true
		local lastHaunt = false
		local noPlayersFor = 0
		local graceUntil = started + GRACE
		local nextSiege = started + GRACE + 1
		local stareFrom = nil                 -- desde cuando no le quitan la vista
		local stareMax = STARE_MAX[1] + math.random() * (STARE_MAX[2] - STARE_MAX[1])
		local nextBlink = started + GRACE + 2
		local screamed = false                -- ya grito en esta embestida
		local flank, nextFlank = nil, started + GRACE -- rodeo: punto a espaldas de alguien
		-- Guia: Pathfinding + esquivar paredes + detector de atasco
		local nav = MonsterNav.new(MonsterNav.CanStand, {Ignore = {model}})

		while os.clock() - started < duration do
			local dt = RunService.Heartbeat:Wait()
			local now = os.clock()
			if stopped() then
				result = "stopped"
				break
			end
			if run.Restored then
				result = "restored"
				break
			end

			local alive = PlayerService.Alive()
			-- Nadie vivo en la tienda: no se queda para siempre
			noPlayersFor = if #alive == 0 then noPlayersFor + dt else 0
			if noPlayersFor > 4 then
				break
			end

			if now >= nextWatch then
				nextWatch = now + WATCH_EVERY
				watched = watchers(model, rig) > 0
			end
			local canMove = not watched and now >= graceUntil
			if watched then
				stareFrom = stareFrom or now
			else
				stareFrom = nil
			end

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

			-- Se harto de que lo miren: apagon corto y aparece corrido de lugar
			if stareFrom and best and now >= nextBlink and now - stareFrom > stareMax and not StoreService.IsLightsOut()
				and #PlayerService.LitFlashlights() == 0 then -- con una linterna encendida no se atreve
				nextBlink = now + BLINK_GAP + math.random() * 4
				stareMax = STARE_MAX[1] + math.random() * (STARE_MAX[2] - STARE_MAX[1])
				stareFrom = nil
				local playerAt = flat(best.Root.Position)
				local toHim = pos - playerAt
				toHim = if toHim.Magnitude > 0.1 then toHim.Unit else -heading
				-- Aviso: la luz tiembla y se oye antes de apagarse
				Sounds.Play("LightZap", soundAnchor(rig), {Volume = 0.8})
				StoreService.Flicker(2)
				local shake = os.clock() + 0.55
				while os.clock() < shake and not run.Restored and not stopped() do
					SmilerModel.Pose(rig, CFrame.lookAt(pos, pos + heading), {Time = animT, Frozen = true, LookAt = nearestHead(pos), Shake = 1})
					RunService.Heartbeat:Wait()
				end
				if run.Restored or stopped() then
					continue
				end
				StoreService.LightsOut(0.75)
				task.wait(0.2)
				-- Corre de verdad entre los pasillos mientras nadie ve
				local side = (if math.random() < 0.5 then -1 else 1) * (0.5 + math.random() * 0.7)
				local c, s = math.cos(side), math.sin(side)
				local around = Vector3.new(toHim.X * c - toHim.Z * s, 0, toHim.X * s + toHim.Z * c)
				local reach = math.max(BLINK_NEAR, bestDist * 0.55)
				local goal = MonsterNav.OpenFloor(playerAt + around * reach, MonsterNav.CanStand, {Radius = 6, Body = 1.3, Ignore = {model}})
				-- Lejos de todos, no solo de quien lo miraba
				local clear = true
				for _, other in ipairs(PlayerService.Alive()) do
					if (flat(other.Root.Position) - goal).Magnitude < BLINK_NEAR - 0.5 then
						clear = false
					end
				end
				if clear and StoreService.RegionOf(goal) == StoreService.RegionOf(pos) then
					Sounds.Play("Footstep", soundAnchor(rig), {Volume = 0.8, PlaybackSpeed = 1.5})
					pos = goal
					heading = (playerAt - pos).Unit
					nav:Reset()
				end
				SmilerModel.Pose(rig, CFrame.lookAt(pos, pos + heading), {Time = animT, Frozen = true, LookAt = nearestHead(pos), Reach = 0.4})
				task.wait(0.35)
				laugh(soundAnchor(rig), 0.6, 0.7)
				-- Al volver la luz se queda quieto: hay que encontrarlo con la mirada
				graceUntil = os.clock() + 0.9
				vel = Vector3.zero
				continue
			end

			local want = Vector3.zero
			local dir = Vector3.zero
			if canMove and best then
				local targetPos = flat(best.Root.Position)
				-- Rodeo: a veces no va de frente, llega por la espalda
				if now >= nextFlank and bestDist > 13 then
					nextFlank = now + 7 + math.random() * 5
					if math.random() < 0.5 then
						local back = flat(best.Root.CFrame.LookVector)
						back = if back.Magnitude > 0.1 then back.Unit else heading
						flank = {At = MonsterNav.OpenFloor(targetPos - back * 7, MonsterNav.CanStand, {Radius = 5, Body = 1.3, Ignore = {model}}), Until = now + 4}
					end
				end
				if flank then
					if now > flank.Until or bestDist < 8 or (flank.At - pos).Magnitude < 2 then
						flank = nil
					else
						targetPos = flank.At
					end
				end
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
				via = MonsterNav.YardWay(pos, targetPos) or via
				dir = nav:Steer(pos, targetPos, dt, {Moving = true, Via = via})
				if dir.Magnitude > 0.05 then
					-- Va mas despacio mientras gira (curvas abiertas, nunca un giro en seco)
					local turnFactor = math.clamp(0.25 + heading:Dot(dir) * 0.75, 0.2, 1)
					want = dir * math.min(speed * (if screamed then 1.3 else 1.1) * turnFactor, (targetPos - pos).Magnitude / math.max(dt, 1 / 240))
				end
			else
				nav:Idle(pos)
				local room = if canMove and #alive > 0 and now >= nextSiege then DoorSiege.Find(pos) else nil
				if room then
					if staticSound then
						staticSound:Resume()
						staticOn = true
					end
					local outcome
					outcome, pos, heading = DoorSiege.Run(room, {
						Kind = "Smiler", Actor = ctx.Actor, Pos = pos, Heading = heading, Speed = speed, Night = opts.Night,
						Stopped = stopped,
						Rescue = function()
							return run.Restored
						end,
						Paused = function()
							return watchers(model, rig) > 0
						end,
					})
					vel = Vector3.zero
					nav:Reset()
					if outcome == "held" then
						result = "gaveup"
						break
					end
					nextSiege = os.clock() + 3
					if outcome == "broke" then
						started = math.max(started, os.clock() - duration + 15)
						graceUntil = os.clock() + Config.Siege.BreakGrace
					end
					continue
				end
			end

			-- Luz roja: si lo miran se queda clavado donde esta. Luz verde: arranca rapido pero no de golpe.
			vel = if watched then Vector3.zero else vel:Lerp(want, 1 - math.exp(-dt * 8))
			local before = pos
			pos = nav:Step(pos, vel * dt)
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
			-- El ultimo tramo lo hace gritando y mas rapido
			if moving and bestDist < 9 and not screamed then
				screamed = true
				Sounds.Play("PeteScream", soundAnchor(rig), {PlaybackSpeed = 0.95 + math.random() * 0.15})
			elseif bestDist > 14 or watched then
				screamed = screamed and bestDist < 14
			end
			if moving and best and bestDist < CATCH_DISTANCE and now >= graceUntil then
				opts.OnCatch(best.Player)
			end

			SmilerModel.Pose(rig, CFrame.lookAt(pos, pos + heading), {
				Time = animT,
				Walk = math.clamp(speedNow / math.max(1, speed), 0, 1),
				Speed = if moving then speedNow else 0,
				Frozen = watched,
				LookAt = nearestHead(pos),
				Tilt = math.sin(animT * 1.9) * 0.15,
				Agitation = 0.15,
				Shake = closeness * 0.5,
			})
		end
		nav:Destroy()

		-- Se va (mirandolo o no: ya no juega a las estatuas)
		setFuseActive(false)
		StoreService.HauntLights(nil)
		if staticSound then
			staticSound:Destroy()
			staticSound = nil
		end
		local out = speed
		if result == "restored" then
			StoreService.Flicker(8)
			if fuse and fuse.Part and fuse.Part.Parent then
				Sounds.Play("Breaker", fuse.Part, {Volume = 0.7})
			end
			-- La luz le molesta: se tapa la cara y sale corriendo
			Sounds.Play("PeteScream", soundAnchor(rig), {PlaybackSpeed = 1.25})
			MonsterNav.Hold(ctx.Actor, MonsterNav.Face(pos, heading), 0.6, {Cower = 1})
			out = speed * 2.4
		else
			laugh(soundAnchor(rig), 0.35, 0.65)
		end
		MonsterNav.Leave(ctx.Actor, pos, heading, ctx.Fix, {Speed = out, Kinds = EXITS})
	end)

	if staticSound then
		staticSound:Destroy()
	end
	dropIntroSounds()
	setFuseActive(false)
	currentRun = nil
	StoreService.HauntLights(nil)
	model:Destroy()
	MonsterNav.Restore(ctx.Fix)
	if not ok then
		error(err, 0)
	end
	return result
end

---------------------------------------------------------------------
-- Apariciones de lejos: noches 3 en adelante, sin atacar. Sale de donde no se ve y se esconde cuando lo miran.
---------------------------------------------------------------------
local glimpseBatch = nil -- modelos de la aparicion en curso: se borran si algo falla a medias

-- o: campos de MonsterNav.Glimpse, mas Tilt y Ghost (transparencia fija, para el reflejo)
local function glimpse(o)
	local model, rig = build()
	if glimpseBatch then
		table.insert(glimpseBatch, model)
	end
	if o.Ghost then
		SmilerModel.SetFade(rig, o.Ghost)
	end
	o.Seen = function()
		return watchers(model, rig) > 0
	end
	local arrive = o.OnArrive
	o.OnArrive = function()
		Sounds.Play("LightZap", soundAnchor(rig), {Volume = 0.25, PlaybackSpeed = 0.6})
		if arrive then
			arrive()
		end
	end
	local shown = MonsterNav.Glimpse(actorFor(model, rig, function()
		return false
	end, o.Tilt), o)
	model:Destroy()
	return shown
end

-- Detras del vecino que esta en la ventanilla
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
	return glimpse({From = pos + side * 11, Spot = pos, Face = toShop, Keep = keep, Hold = 6, Tilt = 0.3, Further = pos + side * 20})
end

-- Al fondo de la tienda, lejos pero a la vista de alguien: se asoma desde un rincon y vuelve a meterse
local function glimpseHall(keep)
	local zone = shopZone()
	local players = PlayerService.Alive()
	if not zone or #players == 0 then
		return false
	end
	local half = zone.Size / 2
	local nav = MonsterNav.new(MonsterNav.CanStand)
	for _ = 1, 14 do
		local lp = Vector3.new((math.random() * 2 - 1) * (half.X - 2), 0, (math.random() * 2 - 1) * (half.Z - 2))
		local p = flat(zone.CFrame:PointToWorldSpace(lp))
		local viewer = nil
		for _, entry in ipairs(players) do
			local d = (flat(entry.Root.Position) - p).Magnitude
			if d < 14 then
				viewer = nil
				break
			end
			if d < 60 and MonsterNav.LineOfSight(entry.Root.Position + Vector3.new(0, 1.5, 0), p + Vector3.new(0, 6, 0), {entry.Player.Character}) then
				viewer = entry
			end
		end
		if viewer and clearSpot(p) then
			for i = 0, 7 do
				local a = i / 8 * math.pi * 2
				local hide = p + Vector3.new(math.cos(a), 0, math.sin(a)) * 6
				if clearSpot(hide) and nav:Clear(hide, p)
					and glimpse({From = hide, Spot = p, Face = flat(viewer.Root.Position - p), Keep = keep, Hold = 7, Tilt = 0.3, Speed = 3}) then
					return true
				end
			end
		end
	end
	return false
end

-- Se levanta detras de una gondola: se le ve la cabeza y los hombros por encima de la repisa, ladeado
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
	for _, o in ipairs(GameRandom.Shuffle(options)) do
		if clearSpot(o.Pos) then
			local face = flat(o.Viewer.Root.Position - o.Pos)
			if glimpse({From = o.Pos, Spot = o.Pos, Face = face, Keep = keep, Hold = 7, Tilt = 0.45, HidePose = {Crawl = 1}}) then
				return true
			end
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
	local _, near = nearestHead(screen.Position)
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
			Sounds.Play("SmilerLaugh", screen, {Volume = 0.25})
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

-- Reflejado en el vidrio de la ventana lateral: se para detras de quien esta cerca, como en el reflejo
local function glimpseReflection(keep)
	local e = findEntry("SideWindow")
	local glass = e and e.Model:FindFirstChild("Glass", true)
	if not glass or not glass:IsA("BasePart") then
		return false
	end
	-- n = hacia adentro de la tienda, desde el vidrio
	local n = flat(e.Inside - e.Outside)
	if n.Magnitude < 0.2 then
		return false
	end
	n = n.Unit
	for _, entry in ipairs(PlayerService.Alive()) do
		local d = flat(entry.Root.Position - glass.Position):Dot(n)
		if d > 4 and d < 18 then
			-- Su imagen queda del otro lado del vidrio, a la misma distancia que un punto detras del jugador
			local behind = flat(entry.Root.Position) + n * 6
			local image = behind - n * (2 * (behind - flat(glass.Position)):Dot(n))
			local side = Vector3.new(-n.Z, 0, n.X) * (if math.random() < 0.5 then 1 else -1)
			return glimpse({
				From = image + side * 9, Spot = image, Face = n, Keep = keep, Hold = 5, Tilt = 0.4, Ghost = 0.55,
				OnArrive = function()
					Sounds.Play("GlassTap", glass, {Volume = 0.45})
				end,
			})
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
	local side = Vector3.new(-toStore.Z, 0, toStore.X) * (if math.random() < 0.5 then 1 else -1)
	local light = lampHead:FindFirstChildWhichIsA("Light")
	return glimpse({
		From = pos + side * 18, Spot = pos, Face = toStore, Keep = keep, Hold = 6, Tilt = 0.35, Speed = 6,
		Further = pos + side * 30,
		OnArrive = function()
			Sounds.Play("LightZap", lampHead, {Volume = 0.3})
			task.spawn(function()
				local stop = os.clock() + 3
				while light and os.clock() < stop and lampHead.Parent do
					light.Enabled = math.random() > 0.35
					task.wait(0.1 + math.random() * 0.25)
				end
				if light then
					light.Enabled = true
				end
			end)
		end,
	})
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

-- Corre toda la noche (desde la noche 3). Nunca durante una visita.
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
