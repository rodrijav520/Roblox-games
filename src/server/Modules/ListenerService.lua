-- ListenerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > ListenerService
-- Creaky Carla: ciega. Entra por el ducto del techo, la ventana o la puerta de atras y caza por el ruido.
--   * Cada 0.15 s oye a los jugadores (PlayerService.NoiseOf), mas debil con la distancia y con paredes de por medio,
--     y va hacia el ultimo ruido. Si fue fuerte y cerca, corre.
--   * Sin ruidos se detiene, ladea la cabeza y olfatea hacia sitios cercanos.
--   * Un jugador quieto no queda atrapado aunque le pase al lado: a menos de 2.5 studs se oye su respiracion
--     1.2 s y se aparta.
--   * Se distrae con ruidos del mundo: telefono, radio, tele (ListenerService.Hear(pos, amount)).
--   * Cruje al moverse, para ubicarla de oido. Se va al acabar su tiempo o si no oye nada 10 s seguidos
--     (el modelo lleva el atributo QuietLeft con los segundos que faltan).

local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared:WaitForChild("Sounds"))
local ListenerModel = require(Shared:WaitForChild("ListenerModel"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local GameRandom = require(Modules:WaitForChild("GameRandom"))
local MonsterNav = require(Modules:WaitForChild("MonsterNav"))
local DoorSiege = require(Modules:WaitForChild("DoorSiege"))
local Config = require(Shared:WaitForChild("Config"))
local math = GameRandom.Math

local ListenerService = {}

local HEAR_EVERY = 0.15
local HEAR_RANGE = 45          -- a esta distancia un ruido ya no le llega
local HEARD = 0.1              -- lo minimo que nota
local LOUD = 0.65              -- ruido fuerte y cerca: corre (alguien caminando a unos 15 studs)
local MOVING_NOISE = 0.15      -- con mas que esto un jugador no esta quieto
local CATCH_DISTANCE = 3.2
local SNIFF_DISTANCE = 2.5
local SNIFF_TIME = 1.2
local SILENCE_LIMIT = 10       -- segundos sin oir nada para que se vaya (la interfaz muestra la cuenta)
local ACCEL = 5                -- que tan rapido alcanza la velocidad que quiere
local ENTRY_KINDS = {"Vent", "SideWindow", "BackDoor"}

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local worldNoises = {}
local running = false

-- Un ruido del mundo (telefono, radio, tele, algo que se cae). amount 0 a 1.
function ListenerService.Hear(pos, amount)
	if running and typeof(pos) == "Vector3" then
		table.insert(worldNoises, {Pos = pos, Amount = math.clamp(tonumber(amount) or 0.5, 0, 1)})
	end
end

function ListenerService.SpeedFor(night, mode)
	return math.min(10.5, 6 + 0.45 * math.max(0, (night or 4) - 3) + 0.4 * ((mode or 1) - 1))
end

-- El telefono, la radio y la tele se oyen solos mientras suenan
local PROPS = {{"Radio"}, {"Phone"}, {"TV"}}

local function hearProps()
	for _, path in ipairs(PROPS) do
		local prop = workspace:FindFirstChild("Store")
		for _, name in ipairs(path) do
			prop = prop and prop:FindFirstChild(name)
		end
		for _, d in ipairs(if prop then prop:GetDescendants() else {}) do
			if d:IsA("Sound") and d.IsPlaying and d.Parent:IsA("BasePart") then
				ListenerService.Hear(d.Parent.Position, 0.7)
				break
			end
		end
	end
	-- Tambien lo que suena en las tareas (telefono) y en los sustos de arranque
	local loose = {}
	local chores = workspace:FindFirstChild("ChoreProps")
	if chores then
		for _, d in ipairs(chores:GetDescendants()) do
			table.insert(loose, d)
		end
	end
	for _, c in ipairs(workspace:GetChildren()) do
		if c.Name == "ScareAnchor" then
			table.insert(loose, c:FindFirstChildOfClass("Sound"))
		end
	end
	for _, d in ipairs(loose) do
		if d:IsA("Sound") and d.IsPlaying and d.Parent and d.Parent:IsA("BasePart") then
			ListenerService.Hear(d.Parent.Position, 0.7)
		end
	end
end

-- Cuanto de un ruido en pos le llega desde donde esta (menos con la distancia, las paredes y las puertas cerradas)
local function loudnessAt(ear, pos, amount, ignore)
	local d = (flat(pos) - flat(ear)).Magnitude
	local k = amount * math.clamp(1 - d / HEAR_RANGE, 0, 1)
	if k <= 0 then
		return 0
	end
	if StoreService.IsHidden(pos, ear) then
		k *= 0.3
	elseif not MonsterNav.LineOfSight(ear, pos, ignore) then
		k *= 0.6
	end
	return k
end

-- Bloquea hasta que se va. opts: {Duration, Speed, Night, Mode, OnCatch(player), ShouldStop()}
-- Devuelve "quiet" (no oyo nada), "gaveup" (no pudo con la puerta), "timeout" o "stopped".
function ListenerService.Run(opts)
	local model, rig = ListenerModel.Build()
	model:SetAttribute("MonsterRun", true)
	model:SetAttribute("Kind", "Listener")
	CollectionService:AddTag(model, "Monster")

	local function stopped()
		return opts.ShouldStop ~= nil and opts.ShouldStop() == true
	end
	local tilt = 0
	local function anchor()
		return rig.HeadPart or (rig.Parts[1] and rig.Parts[1].Part)
	end
	local actor = {
		Model = model,
		Pose = function(cf, st)
			st.Tilt = tilt
			ListenerModel.Pose(rig, cf, st)
		end,
		Show = function()
			model.Parent = workspace
		end,
		Anchor = anchor,
		Stop = stopped,
		Stance = {Crawl = 1}, -- siempre anda a cuatro patas
	}
	local fix = MonsterNav.NewFix()
	local result = "timeout"
	local breath = nil

	local ok, err = pcall(function()
		local pos, heading = MonsterNav.Enter(actor, MonsterNav.PickEntry(ENTRY_KINDS), fix)
		running = true
		table.clear(worldNoises)

		local nav = MonsterNav.new(MonsterNav.CanStand, {Ignore = {model}})
		local speed = opts.Speed or ListenerService.SpeedFor(opts.Night, opts.Mode)
		local started = os.clock()
		local canCatchAt = started + 2
		local lastHeard = started
		local nextHear, nextProps = 0, 0
		local target, rushing = nil, false
		local idleUntil = started + 1.5
		local sniffing = nil          -- {Player, Until} mientras avisa junto a alguien quieto
		local sniffed = {}            -- [player] = cuando puede volver a avisarle
		local giveUpAt = 0
		local tiltGoal, nextTilt = 0.2, 0
		local nextCreak, stride = 0, 0
		local vel = Vector3.zero       -- arranca y frena de a poco
		local crawl, crawlGoal = 1, 1
		local shownQuiet = nil
		local nextSiege = started + 3
		local noPlayersFor = 0
		breath = Sounds.Loop("CarlaChatter", anchor(), {Volume = 0.35})

		while os.clock() - started < opts.Duration do
			local dt = RunService.Heartbeat:Wait()
			local now = os.clock()
			if stopped() then
				result = "stopped"
				break
			end
			local alive = PlayerService.Alive()
			noPlayersFor = if #alive == 0 then noPlayersFor + dt else 0
			if noPlayersFor > 4 then
				break
			end

			-- Oido (y lo que toca): pocas veces por segundo
			if now >= nextHear then
				nextHear = now + HEAR_EVERY
				if now >= nextProps then
					nextProps = now + 1
					hearProps()
				end
				local ear = pos + Vector3.new(0, 3, 0)
				local ignore = {model}
				local best, bestPos = HEARD, nil
				for _, entry in ipairs(alive) do
					local root = entry.Root.Position
					local noise = PlayerService.NoiseOf(entry.Player)
					local d = (flat(root) - pos).Magnitude
					-- Sin paredes ni estantes de por medio
					if now >= canCatchAt and d <= CATCH_DISTANCE and noise > MOVING_NOISE and not StoreService.IsHidden(root, pos)
						and MonsterNav.LineOfSight(ear, root, ignore) then
						opts.OnCatch(entry.Player)
					end
					local k = loudnessAt(ear, root + Vector3.new(0, 1, 0), noise, ignore)
					if k > best then
						best, bestPos = k, root
					end
					-- Alguien quieto a su lado: avisa con la respiracion y despues se aparta
					if not sniffing and d < SNIFF_DISTANCE and noise <= MOVING_NOISE and now >= (sniffed[entry.Player] or 0)
						and not StoreService.IsHidden(root, pos) then
						sniffed[entry.Player] = now + 6
						sniffing = {Player = entry.Player, Root = entry.Root, Until = now + SNIFF_TIME}
						Sounds.Play("TomasBreath", anchor(), {Volume = 0.9, PlaybackSpeed = 1.7, Duration = SNIFF_TIME})
					end
				end
				for _, n in ipairs(worldNoises) do
					local k = loudnessAt(ear, n.Pos, n.Amount, ignore)
					if k > best then
						best, bestPos = k, n.Pos
					end
				end
				table.clear(worldNoises)
				if bestPos then
					lastHeard = now
					target = flat(bestPos)
					rushing = best >= LOUD
					idleUntil = 0
					giveUpAt = now + 6
				end
			end
			-- Todos encerrados: sabe por donde se fueron y pega la oreja a la puerta
			local room = if #alive > 0 and now >= nextSiege and not sniffing then DoorSiege.Find(pos) else nil
			if room then
				local outcome
				outcome, pos, heading = DoorSiege.Run(room, {
					Kind = "Listener", Actor = actor, Pos = pos, Heading = heading, Speed = speed * 1.25, Night = opts.Night,
					Stopped = stopped,
				})
				vel, target = Vector3.zero, nil
				nav:Reset()
				if outcome == "held" then
					result = "gaveup"
					break
				end
				now = os.clock()
				nextSiege, lastHeard, idleUntil = now + 3, now, now + 0.6
				if outcome == "broke" then
					canCatchAt = now + Config.Siege.BreakGrace
					started = math.max(started, now - opts.Duration + 12)
				end
				continue
			end
			if now - lastHeard > SILENCE_LIMIT then
				result = "quiet"
				break
			end

			local step = Vector3.zero
			local look = heading
			crawlGoal = 1
			if sniffing then
				-- Quieta, la cabeza pegada a quien sea
				look = flat(sniffing.Root.Position) - pos
				crawlGoal = 0.9
				tiltGoal = 0.5
				nav:Idle(pos)
				if now >= sniffing.Until then
					local away = flat(pos - sniffing.Root.Position)
					away = if away.Magnitude > 0.1 then away.Unit else -heading
					target = MonsterNav.OpenFloor(pos + away * 6, MonsterNav.CanStand, {Radius = 8, Body = 1.4, Ignore = {model}})
					rushing, idleUntil, giveUpAt = false, 0, now + 3
					sniffing = nil
				end
			elseif now < idleUntil then
				-- Escucha: se detiene, ladea la cabeza y olfatea
				crawlGoal = 0.8 -- se alza un poco para escuchar
				nav:Idle(pos)
				if now >= nextTilt then
					nextTilt = now + 0.6 + math.random() * 0.8
					tiltGoal = (math.random() - 0.5) * 1.1
					if math.random() < 0.5 then
						Sounds.Play("CarlaChatter", anchor(), {Volume = 0.6, PlaybackSpeed = 1.2, Duration = 0.9})
					end
				end
			elseif target then
				local to = target - pos
				if to.Magnitude < 1.5 or now > giveUpAt then
					target, rushing = nil, false
					idleUntil = now + 1.2 + math.random() * 1.4
				else
					local v = if rushing then math.min(15, speed * 1.7) else speed
					local dir = nav:Steer(pos, target, dt, {Moving = true, Repath = 0.8, Via = MonsterNav.YardWay(pos, target)})
					step = dir * math.min(v * dt, to.Magnitude)
					if dir.Magnitude > 0.05 then
						look = dir
					end
					tiltGoal = 0
				end
			else
				-- Elige un sitio cercano para olfatear; a veces tira hacia donde hay alguien, sin saberlo del todo
				local near = if #alive > 0 and math.random() < 0.5 then GameRandom.Pick(alive).Root.Position else pos
				local angle = math.random() * math.pi * 2
				local guess = flat(near) + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (4 + math.random() * 6)
				target = MonsterNav.OpenFloor(guess, MonsterNav.CanStand, {Radius = 10, Body = 1.4, Ignore = {model}})
				giveUpAt = now + 4
			end

			crawl += (crawlGoal - crawl) * math.min(1, dt * 4)
			vel = vel:Lerp(step / math.max(dt, 1 / 240), 1 - math.exp(-dt * ACCEL))
			local before = pos
			pos = nav:Step(pos, vel * dt)
			vel = (pos - before) / math.max(dt, 1 / 240)
			local speedNow = vel.Magnitude
			local quietLeft = math.max(0, math.ceil(SILENCE_LIMIT - (now - lastHeard)))
			if quietLeft ~= shownQuiet then
				shownQuiet = quietLeft
				model:SetAttribute("QuietLeft", quietLeft)
			end
			if look.Magnitude > 0.05 then
				local goal = look.Unit
				local blended = heading:Lerp(goal, math.min(1, dt * 6))
				heading = if blended.Magnitude > 0.1 then blended.Unit else goal
			end
			tilt += (tiltGoal - tilt) * math.min(1, dt * 5)

			-- Crujidos: se le oye venir
			stride += speedNow * dt
			if stride >= 2.6 then
				stride -= 2.6
				Sounds.Play("SpiderSteps", anchor(), {Volume = 0.6, PlaybackSpeed = 0.9 + math.random() * 0.2, Duration = 0.75})
				if now >= nextCreak then
					nextCreak = now + 0.7 + math.random() * 0.8
					Sounds.Play("DoorOpen", anchor(), {Volume = 0.35, PlaybackSpeed = 1.6 + math.random() * 0.5, Duration = 0.6})
				end
			end
			StoreService.HauntLights(pos, 9)

			ListenerModel.Pose(rig, CFrame.lookAt(pos, pos + heading), {
				Time = now,
				Crawl = crawl,
				Speed = speedNow,
				Walk = math.clamp(speedNow / math.max(1, speed), 0, 1),
				Agitation = if rushing then 1 else 0.3,
				Tilt = tilt,
				Nod = if now < idleUntil then math.sin(now * 5) * 0.25 else 0,
			})
		end
		nav:Destroy()
		running = false

		if breath then
			breath:Destroy()
			breath = nil
		end
		Sounds.Play("CarlaChatter", anchor(), {Volume = 0.8, PlaybackSpeed = 0.9, Duration = 1.6})
		MonsterNav.Leave(actor, pos, heading, fix, {
			Speed = speed * 1.2, Kinds = ENTRY_KINDS, Pose = {Crawl = 1},
		})
	end)

	running = false
	table.clear(worldNoises)
	if breath then
		breath:Destroy()
	end
	StoreService.HauntLights(nil)
	model:Destroy()
	MonsterNav.Restore(fix)
	if not ok then
		error(err, 0)
	end
	return result
end

return ListenerService
