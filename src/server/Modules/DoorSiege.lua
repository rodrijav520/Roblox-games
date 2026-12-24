-- DoorSiege (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > DoorSiege
-- "Aguanta la puerta": si todos los que quedan se encerraron en la bodega o en el cuarto frio, el monstruo ya no se queda parado:
-- va hasta esa puerta y trata de entrar. Los de adentro la detienen con un minijuego:
--   Push   (Tomas y Pete): tocar rapido para empujar. Tomas embiste de golpe; Pete empuja parejo y se rie.
--   Breath (Carla): pega la oreja a la puerta. Mientras escucha hay que MANTENER presionado (aguantar la respiracion) y soltar
--          para respirar cuando se aparta. Si alguien respira mientras escucha, golpea.
-- Si aguantan hasta el final, se rinde y se va. Si la barra llega a cero, revienta la puerta y sigue la persecucion.
--
-- Lo que ven los clientes (SiegeClient) va en atributos de la puerta: Siege (kind o nil), SiegeMode, SiegeHold (0 a 1),
-- SiegeHit (contador de golpes), SiegeCue ("listen" | "rest"), SiegeLeft (segundos). El cliente solo manda "presione" y "solte"
-- por Remotes.DoorHold; aqui se comprueba que este vivo, adentro de ese cuarto y sin pasarse de rapido.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local GameRandom = require(Modules:WaitForChild("GameRandom"))
local MonsterNav = require(Modules:WaitForChild("MonsterNav"))
local math = GameRandom.Math

local DoorSiege = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local holdEvent = remotes:FindFirstChild("DoorHold")
if not holdEvent then
	holdEvent = Instance.new("RemoteEvent")
	holdEvent.Name = "DoorHold"
	holdEvent.Parent = remotes
end

local MIN_TAP = 0.075    -- segundos minimos entre dos toques que cuentan (unos 13 por segundo)
local AIR = 4.8          -- segundos de aire (el cliente corta a los 4.2: el margen es para el retraso de la red)
local active = {}        -- [cuarto] = asedio en curso

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

holdEvent.OnServerEvent:Connect(function(player, down)
	if type(down) ~= "boolean" or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local siege = root and active[StoreService.RegionOf(root.Position) or ""]
	if not siege then
		return
	end
	local now = os.clock()
	local mine = siege.Players[player] or {LastTap = 0, Held = false, Air = AIR}
	siege.Players[player] = mine
	local fresh = down and not mine.Held -- un toque es apretar despues de haber soltado
	mine.Held = down
	if fresh and now - mine.LastTap >= MIN_TAP then
		mine.LastTap = now
		siege.Taps += 1
	end
end)

Players.PlayerRemoving:Connect(function(player)
	for _, siege in pairs(active) do
		siege.Players[player] = nil
	end
end)

-- Vivos dentro de ese cuarto
local function inside(room)
	local list = {}
	for _, entry in ipairs(PlayerService.Alive()) do
		if StoreService.RegionOf(entry.Root.Position) == room then
			table.insert(list, entry)
		end
	end
	return list
end

-- El cuarto cerrado con gente mas cercano a pos, solo si NO queda nadie a la vista afuera
function DoorSiege.Find(pos)
	local best, bestDist = nil, math.huge
	for _, entry in ipairs(PlayerService.Alive()) do
		if not StoreService.IsHidden(entry.Root.Position, pos) then
			return nil
		end
		local room = StoreService.RegionOf(entry.Root.Position)
		local door = room and StoreService.DoorPoint(room)
		if door and not active[room] then
			local d = (flat(door) - flat(pos)).Magnitude
			if d < bestDist then
				best, bestDist = room, d
			end
		end
	end
	return best
end

function DoorSiege.Active(room)
	return active[room] ~= nil
end

local function finish(room, door)
	active[room] = nil
	for _, name in ipairs({"Siege", "SiegeMode", "SiegeHold", "SiegeCue", "SiegeLeft"}) do
		door:SetAttribute(name, nil)
	end
end

-- o: {Kind, Actor, Pos, Heading, Speed, Night, Stopped() -> bool, Rescue(pos) -> bool (alguien de afuera lo espanta o lo distrae),
--     Paused() -> bool (Pete mientras lo miran)}
-- Bloquea. Devuelve (resultado, pos, direccion): "held" (se rinde), "broke" (entro), "left" (ya no hay a quien esperar), "rescued"
function DoorSiege.Run(room, o)
	local cfg = Config.Siege
	local actor = o.Actor
	local doorPoint, door = StoreService.DoorPoint(room), StoreService.DoorPart(room)
	local pos, heading = flat(o.Pos), o.Heading
	if not doorPoint or not door then
		return "left", pos, heading
	end
	local doorAt = flat(doorPoint)
	local shop = StoreService.ShopCenter()
	local toShop = if math.abs(shop.X - doorAt.X) > math.abs(shop.Z - doorAt.Z)
		then Vector3.new(math.sign(shop.X - doorAt.X), 0, 0) else Vector3.new(0, 0, math.sign(shop.Z - doorAt.Z))
	local spot = doorAt + toShop * (if o.Kind == "Listener" then 4.2 else 2.7)

	local function over()
		return o.Stopped() or StoreService.IsDoorOpen(room) or #inside(room) == 0 or DoorSiege.Find(pos) == nil and not active[room]
	end

	-- Donde esta el cuerpo en este momento (Walk no avisa por donde va)
	local function bodyAt()
		local rootPart = actor.Model and actor.Model.PrimaryPart
		return if rootPart then flat(rootPart.Position) else pos
	end

	-- 1. Llega a la puerta
	local arrived
	pos, heading, arrived = MonsterNav.Walk(actor, pos, heading, spot, o.Speed, {
		Time = 9, Pose = o.Pose, Reach = 0.7,
		Abort = function()
			return o.Stopped() or StoreService.IsDoorOpen(room) or #inside(room) == 0 or DoorSiege.Find(pos) == nil or (o.Rescue ~= nil and o.Rescue(bodyAt()))
		end,
	})
	if not arrived or over() then
		return "left", pos, heading
	end
	local at = MonsterNav.Face(spot, -toShop)
	MonsterNav.Move(actor, MonsterNav.Face(pos, heading), at, 0.35, {From = o.Pose, To = o.Pose})
	pos, heading = spot, -toShop

	-- 2. Asedio (si otro monstruo llego primero a esta puerta, se la deja)
	if active[room] then
		return "left", pos, heading
	end
	local siege = {Players = {}, Taps = 0}
	active[room] = siege
	local mode = if o.Kind == "Listener" then "Breath" else "Push"
	local night = math.clamp(o.Night or 1, 1, 8)
	local length = math.min(cfg.MaxTime, cfg.Time + cfg.TimePerNight * (night - 1))
	local hold = cfg.Start
	local hits = door:GetAttribute("SiegeHit") or 0
	door:SetAttribute("SiegeMode", mode)
	door:SetAttribute("SiegeHold", hold)
	door:SetAttribute("SiegeLeft", math.ceil(length))
	door:SetAttribute("SiegeCue", "rest")
	door:SetAttribute("Siege", o.Kind)
	local function hit(damage, volume)
		hits += 1
		hold -= damage
		door:SetAttribute("SiegeHit", hits)
		Sounds.Play("MetalKnock", door, {PlaybackSpeed = 0.8 + math.random() * 0.15, Volume = (volume or 1) * 0.8})
		Sounds.Play("DoorBurst", door, {PlaybackSpeed = 0.75, Volume = (volume or 1) * 0.35, Duration = 1})
		StoreService.Flicker(3)
	end

	local started, last = os.clock(), os.clock()
	local result = nil
	local push, lunge = 1, 0            -- postura
	local nextSlam = started + 1.6
	local cue, cueStart, cueEnds = "rest", started, started + 2.2
	local breathing = {}                -- [jugador] = desde cuando no aguanta en esta ronda; "heard" si ya lo oyo
	local nextGiggle = started + 2
	hit(0.04, 0.8)

	-- pcall: si algo falla, la puerta nunca se queda marcada como sitiada
	local ok, err = pcall(function()
		while not result do
			RunService.Heartbeat:Wait()
			local now = os.clock()
			local dt = now - last
			last = now
			local people = inside(room)
			if o.Stopped() then
				result = "left"
				break
			elseif StoreService.IsDoorOpen(room) then
				result = "broke"
				break
			elseif #people == 0 then
				result = "left"
				break
			elseif o.Rescue and o.Rescue(spot) then
				result = "rescued"
				break
			end
			local paused = o.Paused ~= nil and o.Paused()
			if paused then
				started += dt
				nextSlam += dt
				cueStart += dt
				cueEnds += dt
			end

			if mode == "Push" then
				-- Entre mas gente empuja, cada toque vale un poco menos (pero juntos siguen aguantando mas)
				hold = math.min(1, hold + siege.Taps * cfg.Tap / ((#people) ^ 0.55))
				siege.Taps = 0
				if not paused then
					local kind = if o.Kind == "Smiler" then cfg.Pete else cfg.Tomas
					hold -= (kind.Drain + cfg.DrainPerNight * (night - 1)) * dt
					if now >= nextSlam - 0.45 and lunge == 0 then
						lunge = 1 -- se echa hacia atras: aviso de que viene el golpe
					end
					if now >= nextSlam then
						lunge = 0
						hit(kind.Slam)
						nextSlam = now + kind.Every[1] + math.random() * (kind.Every[2] - kind.Every[1])
					end
					if o.Kind == "Smiler" and now >= nextGiggle then
						nextGiggle = now + 2.5 + math.random() * 2
						Sounds.Play("SmilerLaugh", door, {Volume = 0.4, PlaybackSpeed = 0.95 + math.random() * 0.1})
					end
				end
			else
				siege.Taps = 0
				for _, mine in pairs(siege.Players) do
					mine.Air = math.clamp(mine.Air + (if mine.Held then -dt else dt * AIR / 1.1), 0, AIR)
					if mine.Air <= 0 then
						mine.Held = false
					end
				end
				if now >= cueEnds then
					if cue == "rest" then
						cue, cueEnds = "listen", now + cfg.Carla.Listen[1] + math.random() * (cfg.Carla.Listen[2] - cfg.Carla.Listen[1])
						table.clear(breathing)
						Sounds.Play("CarlaChatter", door, {Volume = 1, PlaybackSpeed = 0.8, Duration = 1.8})
					else
						cue, cueEnds = "rest", now + cfg.Carla.Rest[1] + math.random() * (cfg.Carla.Rest[2] - cfg.Carla.Rest[1])
						hold = math.min(1, hold + cfg.Carla.Recover)
						Sounds.Play("SpiderSteps", door, {Volume = 0.7, Duration = 1})
					end
					cueStart = now
					door:SetAttribute("SiegeCue", cue)
				end
				if cue == "listen" and now - cueStart > cfg.Carla.Grace then
					for _, entry in ipairs(people) do
						local mine = siege.Players[entry.Player]
						local since = breathing[entry.Player]
						if since == "heard" then
							continue
						elseif mine and mine.Held then
							breathing[entry.Player] = nil
						elseif since == nil then
							breathing[entry.Player] = now
						elseif now - since > cfg.Carla.Grace * 0.5 then
							-- Lo oyo respirar: un golpe por persona en cada ronda
							breathing[entry.Player] = "heard"
							hit(cfg.Carla.Slam / math.max(1, (#people) ^ 0.5))
						end
					end
				end
			end

			hold = math.clamp(hold, 0, 1)
			local shown = math.floor(hold * 50 + 0.5) / 50
			if shown ~= siege.Shown then
				siege.Shown = shown
				door:SetAttribute("SiegeHold", shown)
			end
			local left = math.max(0, math.ceil(length - (now - started)))
			if left ~= siege.Left then
				siege.Left = left
				door:SetAttribute("SiegeLeft", left)
			end
			if hold <= 0 then
				result = "broke"
			elseif now - started >= length then
				result = "held"
			end

			-- El cuerpo: pegado a la puerta, se echa atras y embiste
			local goal = if lunge == 1 then 0.45 else (if mode == "Breath" and cue == "listen" then 0.55 else 1)
			push += (goal - push) * math.min(1, dt * (if goal > push then 22 else 7))
			local back = if mode == "Push" then (1 - push) * 1.5 else 0
			actor.Pose(MonsterNav.Face(spot + toShop * back, -toShop), {
				Time = now, Speed = 0, Walk = 0, Push = push, Agitation = 0.7, Frozen = paused,
				Tilt = if mode == "Breath" and cue == "listen" then 0.9 else math.sin(now * 2.2) * 0.2,
				LookAt = doorAt - toShop * 3 + Vector3.new(0, 4.5, 0),
			})
			StoreService.HauntLights(spot, 13)
		end
	end)
	finish(room, door)
	if not ok then
		error(err, 0)
	end

	if result == "broke" then
		hits += 1
		door:SetAttribute("SiegeHit", hits)
		StoreService.BreakDoor(room, cfg.BrokenTime)
		StoreService.LightsOut(0.7)
		for _, entry in ipairs(inside(room)) do
			PlayerService.Shield(entry.Player, cfg.BreakGrace)
		end
		MonsterNav.Hold(actor, at, 0.5, {Push = 0.4, Crouch = 0.3})
	elseif result == "held" then
		-- Un ultimo golpe de coraje y se aparta
		Sounds.Play("MetalPound", door, {PlaybackSpeed = 0.85, Volume = 0.7, Duration = 0.7})
		MonsterNav.Hold(actor, at, 0.4, {Push = 1})
		MonsterNav.Move(actor, at, at * CFrame.new(0, 0, 1.6), 0.5, {From = {Push = 0.6}, To = {}})
		pos = flat((at * CFrame.new(0, 0, 1.6)).Position)
	end
	return result, pos, heading
end

return DoorSiege
