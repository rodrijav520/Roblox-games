-- ListenerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > ListenerService
-- Creaky Carla: ciega. Entra por el ducto del techo, la ventana o la puerta de atras y caza por el ruido.
--   * Cada 0.15 s oye a los jugadores (PlayerService.NoiseOf), mas debil con la distancia y con paredes de por medio,
--     y va hacia el ultimo ruido. Si fue fuerte y cerca, grita y corre.
--   * Sin ruidos recorre toda la tienda: va de punta a punta, se detiene a escuchar y a veces salta al techo, lo cruza
--     boca abajo y se deja caer en otro lado (MonsterNav.CrossCeiling). Nunca atrapa desde arriba.
--   * Un jugador quieto no queda atrapado aunque le pase al lado. Una vez por cada cuenta va a comprobar: se le pega, le
--     respira 1.4 s y se larga lejos.
--   * Se distrae con ruidos del mundo: telefono, radio, tele (ListenerService.Hear(pos, amount)). La distraen, pero no
--     reinician la cuenta: antes una radio o un telefono sonando la devolvia a 10 cada segundo y no se iba nunca.
--   * Se va al acabar su tiempo o si no oye a ningun jugador 10 s seguidos (atributo QuietLeft: segundos que faltan).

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
local SNIFF_TIME = 1.4
local SNIFF_AT = 4.5              -- a cuantos segundos de silencio va a comprobar si hay alguien
local PROP_AGAIN = 16              -- segundos sin hacerle caso otra vez al mismo aparato
local CEILING_EVERY = {7, 14}      -- segundos entre una pasada por el techo y otra
local SILENCE_LIMIT = 10       -- segundos sin oir nada para que se vaya (la interfaz muestra la cuenta)
local ACCEL = 7                -- que tan rapido alcanza la velocidad que quiere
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
	return math.min(12, 7.2 + 0.5 * math.max(0, (night or 4) - 3) + 0.4 * ((mode or 1) - 1))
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

-- Puntos del recorrido: los lugares libres del piso y, si estan abiertos, los cuartos
local function patrolSpots()
	local list = {}
	local i = 1
	while true do
		local cf = StoreService.Marker("FloorSpot" .. i)
		if not cf then
			break
		end
		table.insert(list, flat(cf.Position))
		i += 1
	end
	for _, name in ipairs({"Bodega", "Cooler"}) do
		local door = StoreService.DoorPoint(name)
		if door and StoreService.IsDoorOpen(name) then
			table.insert(list, flat(door) + Vector3.new(if door.X > 0 then 5 else -5, 0, 0))
		end
	end
	return list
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
		local idleUntil = started + 1
		local sniffing = nil          -- {Root, Until} mientras le respira a alguien quieto
		local checking = nil          -- jugador al que va a comprobar
		local checked = false         -- ya comprobo en esta cuenta
		local giveUpAt = 0
		local ignoreProp = {}         -- [lugar] = hasta cuando no le hace caso
		local route = {}              -- lo que le falta por recorrer
		local nextCeiling = started + 1.5 + math.random() * 3
		local progressAt, progressFrom = started, pos -- para notar que no avanza
		local tiltGoal, nextTilt = 0.2, 0
		local nextCreak, stride = 0, 0
		local nextShriek = 0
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
				local best, bestPos, byPlayer = HEARD, nil, false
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
						best, bestPos, byPlayer = k, root, true
					end
				end
				-- Los aparatos: solo si no oyo a nadie, y no dos veces seguidas el mismo
				if not byPlayer then
					for _, n in ipairs(worldNoises) do
						local key = string.format("%d,%d", n.Pos.X // 3, n.Pos.Z // 3)
						local k = loudnessAt(ear, n.Pos, n.Amount, ignore)
						if k > best and now > (ignoreProp[key] or 0) then
							best, bestPos = k, n.Pos
							ignoreProp[key] = now + PROP_AGAIN
						end
					end
				end
				table.clear(worldNoises)
				if byPlayer then
					-- El primer ruido fuerte la enloquece: chillido y a correr
					if best >= LOUD and not rushing and now >= nextShriek then
						nextShriek = now + 7
						Sounds.Play("CarlaShriek", anchor(), {PlaybackSpeed = 0.92 + math.random() * 0.16})
					end
					lastHeard, checked, checking, sniffing = now, false, nil, nil
					rushing = best >= LOUD
				end
				if bestPos then
					if not target or (target - flat(bestPos)).Magnitude > 4 then
						progressAt, progressFrom = now, pos
					end
					target = flat(bestPos)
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
				nextSiege, lastHeard, idleUntil, checked, checking = now + 3, now, now + 0.6, false, nil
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

			-- A veces deja lo que esta haciendo y se va por el techo
			if now >= nextCeiling and not sniffing and not checking and not rushing
				and StoreService.RegionOf(pos) == "Shop" and SILENCE_LIMIT - (now - lastHeard) > 3.2 then
				local crossed = false
				for _, spot in ipairs(GameRandom.Shuffle(patrolSpots())) do
					local d = (spot - pos).Magnitude
					if d > 7 and d < 20 and MonsterNav.CeilingClear(pos, spot) and MonsterNav.IsFree(spot, 1.4, {model}) then
						nextCeiling = now + CEILING_EVERY[1] + math.random() * (CEILING_EVERY[2] - CEILING_EVERY[1])
						Sounds.Play("CarlaChatter", anchor(), {Volume = 0.9, PlaybackSpeed = 1.1, Duration = 1.2})
						local gone = os.clock()
						pos, heading = MonsterNav.CrossCeiling(actor, pos, heading, spot, {
							Speed = math.min(17, speed * 1.7), Pause = if math.random() < 0.5 then 0.7 + math.random() * 0.8 else 0,
						})
						now = os.clock()
						-- Lo que tarda arriba tambien cuenta como silencio, pero al caer da un respiro antes de atrapar
						canCatchAt = math.max(canCatchAt, now + 0.6)
						vel, idleUntil = Vector3.zero, now + 0.3
						started = math.min(started + (now - gone) * 0.5, now)
						nav:Reset()
						target, route, crossed = nil, {}, true
						progressAt, progressFrom = now, pos
						break
					end
				end
				nextCeiling = math.max(nextCeiling, now + 2)
				if crossed then
					continue
				end
			end

			local step = Vector3.zero
			local look = heading
			crawlGoal = 1
			if sniffing then
				-- Pegada a su cara, respirando. Moverse ahora es que lo atrape
				look = flat(sniffing.Root.Position) - pos
				crawlGoal = 0.9
				tiltGoal = math.sin(now * 2.2) * 0.8
				nav:Idle(pos)
				if now >= sniffing.Until then
					-- No era nadie: se larga al otro extremo de la tienda
					sniffing, checking = nil, nil
					route = {}
					target, rushing = nil, false
				end
			elseif now < idleUntil then
				-- Escucha: se detiene, ladea la cabeza y olfatea
				crawlGoal = 0.8 -- se alza un poco para escuchar
				nav:Idle(pos)
				if now >= nextTilt then
					nextTilt = now + 0.4 + math.random() * 0.6
					tiltGoal = (math.random() - 0.5) * 1.3
					if math.random() < 0.5 then
						Sounds.Play("CarlaChatter", anchor(), {Volume = 0.7, PlaybackSpeed = 1.2, Duration = 0.9})
					end
				end
			elseif target or checking then
				if checking then
					-- Va hacia quien lleva rato callado; si se mete a un cuarto cerrado, lo deja
					if not checking.Root.Parent or StoreService.IsHidden(checking.Root.Position, pos) or now > giveUpAt then
						checking, target = nil, nil
					else
						target = flat(checking.Root.Position)
					end
				end
				local to = if target then target - pos else Vector3.zero
				if checking and to.Magnitude < SNIFF_DISTANCE + 1.2 then
					sniffing = {Root = checking.Root, Until = now + SNIFF_TIME}
					Sounds.Play("TomasBreath", anchor(), {Volume = 0.9, PlaybackSpeed = 1.7, Duration = SNIFF_TIME})
				elseif not target or to.Magnitude < 1.5 or now > giveUpAt then
					local arrivedFast = rushing
					target, rushing = nil, false
					idleUntil = now + (if arrivedFast then 0.7 else 0.35) + math.random() * 0.8
				else
					-- Casi sin avanzar en un segundo: ese lugar no se puede; a otra cosa (antes se quedaba girando ahi)
					if now - progressAt > 1 then
						if (pos - progressFrom).Magnitude < 1.2 then
							target, rushing, checking = nil, false, nil
							nav:Reset()
						end
						progressAt, progressFrom = now, pos
					end
					if target then
						local v = if rushing then math.min(17, speed * 1.8) elseif checking then speed * 0.75 else speed * 1.15
						local dir = nav:Steer(pos, target, dt, {Moving = true, Repath = 0.8, Via = MonsterNav.YardWay(pos, target)})
						step = dir * math.min(v * dt, to.Magnitude)
						if dir.Magnitude > 0.05 then
							look = dir
						end
						tiltGoal = if checking then 0.6 else 0
					end
				end
			else
				local quiet = now - lastHeard
				local someone = nil
				if quiet > SNIFF_AT and not checked then
					-- Una sola vez por cuenta: va a comprobar al que tenga mas cerca
					checked = true
					local bestD = 24
					for _, entry in ipairs(alive) do
						local d = (flat(entry.Root.Position) - pos).Magnitude
						if d < bestD and StoreService.RegionOf(entry.Root.Position) ~= "Yard" and not StoreService.IsHidden(entry.Root.Position, pos) then
							someone, bestD = entry, d
						end
					end
				end
				progressAt, progressFrom = now, pos
				if someone then
					checking = someone
					giveUpAt = now + 4
				else
					-- Siguiente parada: siempre lejos de donde esta
					if #route == 0 then
						route = GameRandom.Shuffle(patrolSpots())
						table.sort(route, function(x, y)
							return (x - pos).Magnitude < (y - pos).Magnitude
						end)
					end
					local goal = table.remove(route) or pos
					target = MonsterNav.OpenFloor(goal, MonsterNav.CanStand, {Radius = 6, Body = 1.4, Ignore = {model}})
					giveUpAt = now + 6
				end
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
				-- Andando, el cuerpo sigue a lo que de verdad avanza; asi no gira en el sitio cuando duda entre dos caminos
				local goal = if speedNow > 2 and not sniffing then vel.Unit else look.Unit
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
