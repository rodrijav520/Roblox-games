-- MrBagService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > MrBagService
-- Tall Tomas (kind "MrBag"): entra por la ventana lateral, la puerta trasera, el ducto del techo o la ventanilla,
-- persigue al jugador mas cercano y no entra a un cuarto con la puerta cerrada. Durante la noche tambien acecha.
-- Linterna: al primer golpe de luz se cubre la cara y sigue avanzando despacio. Al segundo y pico grita y sale disparado a
-- cuatro patas a un lugar sin luz (detras de una gondola, de un estante o a un costado del rayo): hay que seguirlo con la
-- linterna. La luz se acumula por tramos, uno por escape, hasta el ultimo (LIGHT_NEED segundos en total; con 2 o mas luces sube mas rapido; cada noche
-- aguanta un poco mas). Al llenarse, ruge, se da vuelta y huye. El modelo lleva LightExposure (0 a 1) para la interfaz.
-- A oscuras caza a rachas: ruge y embiste cada tantos segundos.
-- Entradas y salidas: ver MonsterNav (nunca aparece ni se desvanece a la vista).

local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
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
local MonsterNav = require(Modules:WaitForChild("MonsterNav"))
local DoorSiege = require(Modules:WaitForChild("DoorSiege"))
-- Todo el azar sale del Random de la partida (semilla nueva en cada partida), no del math.random global
local math = GameRandom.Math

local MrBagService = {}

local HAUNT_RADIUS = 12
local EXITS = {"SideWindow", "BackDoor", "Vent", "FrontShutter"}
local TURN_RATE = 4.2     -- radianes por segundo al perseguir
local TURN_RATE_FAST = 7  -- al abalanzarse o girarse hacia la luz
local ACCEL = 6           -- que tan rapido alcanza la velocidad que quiere (mayor = mas brusco)
local STRIDE = 3.8        -- studs entre pisadas
local LIGHT_CHECK = 1 / 12
local LIGHT_NEED = 3.2    -- segundos de luz para que huya en la noche 1
local LIGHT_PER_NIGHT = 0.2
local LIGHT_DECAY = 0.14  -- lo que se recupera por segundo a oscuras (poco: escaparse no le borra lo que ya aguanto)
local DODGES = {2, 2, 3, 3, 3} -- por noche: cuantas veces se escapa antes de rendirse. La barra se llena por tramos
local DODGE_SPEED = 25
local RUSH_EVERY = {4, 7.5} -- segundos entre embestidas a oscuras
local RUSH_TIME = 1.3
local LIGHT_RATE = {1, 1.6, 2} -- con 1, 2 o mas linternas encima

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Los modelos de las apariciones de lejos se anotan aqui para borrarlos si algo falla a medias
local batch = nil

local function build()
	local model, rig = MrBagModel.Build(math.random(1, 1000000))
	model:SetAttribute("Kind", "MrBag")
	CollectionService:AddTag(model, "Monster")
	return model, rig
end

-- Una pieza del cuerpo para colgarle sonidos 3D
local function soundAnchor(rig)
	return rig.Parts[1] and rig.Parts[1].Part
end

-- Gira un vector plano hacia otro, a lo mucho maxRad radianes (giro suave en vez de volteo instantaneo)
local function turnToward(cur, goal, maxRad)
	local ang = math.atan2(cur.X * goal.Z - cur.Z * goal.X, cur.X * goal.X + cur.Z * goal.Z)
	local a = math.clamp(ang, -maxRad, maxRad)
	local c, s = math.cos(a), math.sin(a)
	local v = Vector3.new(cur.X * c - cur.Z * s, 0, cur.X * s + cur.Z * c)
	return if v.Magnitude > 0.001 then v.Unit else cur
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

-- Lo que MonsterNav usa para hacer las entradas y salidas
local function actorFor(model, rig, stop, tilt)
	return {
		Model = model,
		Pose = function(cf, st)
			st.LookAt = st.LookAt or (nearestHead(cf.Position))
			st.Tilt = tilt or st.Tilt
			MrBagModel.Pose(rig, cf, st)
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
-- Persecucion
---------------------------------------------------------------------
-- Cuantas linternas le pegan de verdad (dentro del cono y sin paredes; los vidrios no tapan) y desde donde
local function lightsOn(pos, model)
	local count, from = 0, Vector3.zero
	for _, light in ipairs(PlayerService.LitFlashlights()) do
		local to = flat(pos - light.Position)
		local dist = to.Magnitude
		local cone = light.Cone or Config.Flashlight.Cone -- con Pro Flashlight el cono es mas ancho
		if dist > 0.1 and dist < (light.Range or Config.Flashlight.Range)
			and (light.Aim:Dot(to.Unit) > cone or light.Facing:Dot(to.Unit) > cone + 0.1) then
			local eye = light.Position + Vector3.new(0, 1.5, 0)
			local ignore = {model, light.Player.Character}
			if MonsterNav.LineOfSight(eye, pos + Vector3.new(0, 6.5, 0), ignore)
				or MonsterNav.LineOfSight(eye, pos + Vector3.new(0, 3.5, 0), ignore) then
				count += 1
				from += light.Position
			end
		end
	end
	return count, if count > 0 then from / count else nil
end

-- A donde se escapa de la luz: un lugar libre, sin linternas encima, lejos de la gente y a un costado del rayo.
-- Vale mas si algo macizo lo tapa. Devuelve nil si no hay.
local function darkSpot(nav, pos, from, model)
	local beam = flat(pos - from)
	beam = if beam.Magnitude > 0.1 then beam.Unit else Vector3.new(0, 0, 1)
	local home = StoreService.RegionOf(pos)
	local best, bestScore = nil, -math.huge
	local turn = math.random() * math.pi * 2
	for i = 0, 13 do
		local a = turn + i / 14 * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		for _, r in ipairs({7, 11}) do
			local q = pos + dir * r
			if StoreService.RegionOf(q) == home and MonsterNav.CanStand(q, pos) and MonsterNav.IsFree(q, 1.4, {model}) then
				local near = math.huge
				for _, entry in ipairs(PlayerService.Alive()) do
					near = math.min(near, (flat(entry.Root.Position) - q).Magnitude)
				end
				if near > 6 then
					local score = math.random() * 1.5 - math.abs(dir:Dot(beam)) * 1.6
					if lightsOn(q, model) == 0 then
						score += 2
					end
					if not MonsterNav.LineOfSight(from + Vector3.new(0, 1.5, 0), q + Vector3.new(0, 4, 0), {model}) then
						score += 3
					end
					if nav:Clear(pos, q) then
						score += 1.5
					end
					if score > bestScore then
						best, bestScore = q, score
					end
				end
			end
		end
	end
	return best
end

-- Devuelve (resultado, pos, direccion, desde donde lo alumbraron): "fled", "gaveup" (no pudo con la puerta), "timeout" o "stopped"
local function chase(opts, rig, model, actor, startPos, startFace, stopped)
	local pos = flat(startPos)
	local facing = if startFace and flat(startFace).Magnitude > 0.05 then flat(startFace).Unit else Vector3.new(0, 0, 1)
	local heading = facing           -- hacia donde mira el cuerpo (gira suave hacia lo que quiere)
	local vel = Vector3.zero         -- velocidad real sobre el piso (sube y baja sin saltos)
	local stepDist = 0

	-- Guia: Pathfinding + esquivar paredes + detector de atasco
	local nav = MonsterNav.new(MonsterNav.CanStand, {Ignore = {model}})
	local moving = true
	local phaseEnds = os.clock() + 1.2
	local tilt, tiltGoal = 0, 0.25
	local seenTarget = false
	local stareUntil = 0
	local noPlayersFor = 0
	local breath = Sounds.Loop("TomasBreath", soundAnchor(rig), {Volume = 0.5, PlaybackSpeed = 0.9})

	local need = LIGHT_NEED + LIGHT_PER_NIGHT * math.clamp((opts.Night or 1) - 1, 0, 6)
	local exposure, shown = 0, 0
	local lastLit, nextLightCheck = -10, 0
	local litSince = nil                 -- desde cuando le pega la luz sin parar
	local dodgesLeft = DODGES[math.clamp(opts.Night or 1, 1, #DODGES)]
	local stints = dodgesLeft + 1        -- en cuantos tramos se parte la luz que necesita
	local dodge = nil                    -- {Goal, Until} mientras corre a lo oscuro
	local lurkUntil = 0                  -- escondido un momento antes de volver
	local rushUntil, nextRush = 0, os.clock() + 3.5
	local litCount, litFrom, lastFrom = 0, nil, nil

	local started = os.clock()
	local canCatchAt = started + 2 -- recien entra: un momento para reaccionar
	local result = "timeout"
	local nextSiege = started + 1.5
	while os.clock() - started < opts.Duration do
		local dt = RunService.Heartbeat:Wait()
		local now = os.clock()
		if stopped() then
			result = "stopped"
			break
		end

		if now >= phaseEnds then
			moving = not moving
			if moving then
				phaseEnds = now + 1.0 + math.random() * 1.2
				tiltGoal = (math.random() - 0.5) * 0.4
			else
				phaseEnds = now + 0.25 + math.random() * 0.3
				-- Tic: la cabeza se ladea (rapido pero no de golpe)
				tiltGoal = (if math.random() < 0.5 then -1 else 1) * (0.35 + math.random() * 0.35)
			end
		end
		tilt = tilt + (tiltGoal - tilt) * math.min(1, dt * 7)

		-- Linterna
		if now >= nextLightCheck then
			nextLightCheck = now + LIGHT_CHECK
			litCount, litFrom = lightsOn(pos, model)
		end
		if litCount > 0 then
			if now - lastLit > 1 then
				Sounds.Play("TomasBreath", soundAnchor(rig), {Volume = 0.8, PlaybackSpeed = 1.5, Duration = 1})
			end
			if now - lastLit > 0.35 then
				litSince = now
			end
			lastLit, lastFrom = now, litFrom
			-- Hasta que no se escape no pasa del tramo en el que va
			exposure = math.min(exposure + dt * LIGHT_RATE[math.min(litCount, #LIGHT_RATE)], need * (stints - dodgesLeft) / stints)
		elseif now - lastLit > 0.35 then
			exposure = math.max(0, exposure - dt * LIGHT_DECAY)
		end
		local level = math.floor(math.min(1, exposure / need) * 50 + 0.5) / 50
		if level ~= shown then
			shown = level
			model:SetAttribute("LightExposure", level)
		end
		if exposure >= need - 0.001 and dodgesLeft <= 0 then
			result = "fled"
			break
		end
		local cowering = now - lastLit < 0.35 and not dodge
		-- Ya aguanto bastante: grita y se escapa a lo oscuro
		if cowering and litSince and now - litSince > 0.45 and lastFrom and dodgesLeft > 0 and exposure >= need * (stints - dodgesLeft) / stints - 0.001 then
			dodgesLeft -= 1
			local goal = darkSpot(nav, pos, lastFrom, model)
			litSince = now -- si no hay a donde, se queda aguantando y cuenta igual
			if goal then
				dodge = {Goal = goal, Until = now + 1.5}
				cowering = false
				rushUntil = 0
				nav:Reset()
				Sounds.Play("TomasDodge", soundAnchor(rig), {PlaybackSpeed = 0.9 + math.random() * 0.25})
			end
		end

		local step = Vector3.zero
		local lookAt = nil
		local agitation = if moving then 0.5 else 0.2
		local alive = PlayerService.Alive()
		if #alive == 0 then
			-- Nadie vivo en la tienda: no se queda para siempre
			noPlayersFor = noPlayersFor + dt
			if noPlayersFor > 4 then
				break
			end
		else
			noPlayersFor = 0
		end

		-- Busca al jugador visible mas cercano
		local best, bestDist = nil, math.huge
		for _, entry in ipairs(alive) do
			if not StoreService.IsHidden(entry.Root.Position, pos) then
				local dist = (flat(entry.Root.Position) - pos).Magnitude
				if dist < bestDist then
					best, bestDist = entry, dist
				end
			end
		end
		if dodge then
			-- A toda velocidad hacia lo oscuro. No atrapa a nadie mientras huye
			lookAt = if lastFrom then lastFrom + Vector3.new(0, 2, 0) else nil
			agitation = 1
			local to = dodge.Goal - pos
			if to.Magnitude < 1.2 or now > dodge.Until then
				dodge = nil
				litSince = now
				lurkUntil = now + 0.35 + math.random() * 0.9
				nextRush = math.min(nextRush, lurkUntil + 0.3) -- y vuelve embistiendo
				nav:Reset()
			else
				local dir = nav:Steer(pos, dodge.Goal, dt, {Moving = true, Repath = 0.6})
				if dir.Magnitude > 0.05 then
					facing = dir
				end
				step = facing * math.min(DODGE_SPEED * dt, to.Magnitude)
			end
		elseif now < lurkUntil and litCount == 0 then
			-- Agazapado en lo oscuro, mirando
			lookAt = nearestHead(pos)
			agitation = 0.3
			nav:Idle(pos)
		elseif best then
			lookAt = best.Root.Position + Vector3.new(0, 1.5, 0)
			-- La primera vez que ve a alguien se congela y lo mira fijo
			if not seenTarget then
				seenTarget = true
				stareUntil = now + 0.9
				tilt = (if math.random() < 0.5 then -1 else 1) * 0.6
				tiltGoal = tilt
				Sounds.Play("TomasRoar", soundAnchor(rig))
			end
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
			via = MonsterNav.YardWay(pos, targetPos) or via
			-- Racha: ruge y embiste. Entre una y otra camina como siempre
			if now >= nextRush and now >= stareUntil and not cowering and bestDist > 7 then
				rushUntil = now + RUSH_TIME
				nextRush = now + RUSH_TIME + RUSH_EVERY[1] + math.random() * (RUSH_EVERY[2] - RUSH_EVERY[1])
				Sounds.Play(if math.random() < 0.5 then "TomasRoar" else "TomasDodge", soundAnchor(rig), {Volume = 0.8, PlaybackSpeed = 0.95 + math.random() * 0.2})
			end
			local lunge = (bestDist < 6 or now < rushUntil) and not cowering
			local walking = now >= stareUntil and (moving or lunge or cowering)
			local dir = nav:Steer(pos, targetPos, dt, {Moving = walking and not cowering, Via = via, Repath = if lunge then 0.5 else 1})
			if dir.Magnitude > 0.05 then
				facing = dir
			end
			if now < stareUntil then
				agitation = 0.8
			elseif walking and dir.Magnitude > 0.05 then
				-- Va mas despacio cuando tiene que girar mucho (curvas abiertas, no giros en seco sobre los pies)
				local align = heading:Dot(facing)
				local turnFactor = math.clamp((if lunge then 0.6 else 0.3) + align * (if lunge then 0.4 else 0.7), 0.25, 1)
				-- Tapandose de la luz sigue acercandose, despacio
				local speed = opts.Speed * (if cowering then 0.34 elseif lunge then 1.6 else 1.15) * turnFactor
				step = facing * math.min(speed * dt, (targetPos - pos).Magnitude)
				if lunge then
					agitation = 1
				end
			end
			if bestDist < Config.MrBag.CatchDistance and now >= canCatchAt and not cowering then
				opts.OnCatch(best.Player)
			end
		else
			lookAt = nearestHead(pos)
			nav:Idle(pos)
			-- Todos encerrados: va por la puerta (minijuego de aguantarla)
			local room = if #alive > 0 and now >= nextSiege then DoorSiege.Find(pos) else nil
			if room then
				local outcome
				outcome, pos, heading = DoorSiege.Run(room, {
					Kind = "MrBag", Actor = actor, Pos = pos, Heading = heading, Speed = opts.Speed * 1.15, Night = opts.Night,
					Stopped = stopped,
					Rescue = function(where)
						-- Un companero afuera puede espantarlo con la linterna (donde esta ahora, no donde empezo a caminar)
						local n, from = lightsOn(where or pos, model)
						lastFrom = from or lastFrom
						return n > 0
					end,
				})
				facing, vel = heading, Vector3.zero
				nav:Reset()
				if outcome == "held" then
					result = "gaveup"
					break
				end
				now = os.clock()
				nextSiege = now + 3
				if outcome == "broke" then
					-- Entro: queda tiempo de sobra para salir corriendo o alumbrarlo
					canCatchAt = now + Config.Siege.BreakGrace
					started = math.max(started, now - opts.Duration + 9)
				end
				continue
			end
		end

		-- La velocidad sube y baja de a poco (arranca y frena sin saltos)
		local wantVel = step / math.max(dt, 1 / 240)
		vel = vel:Lerp(wantVel, 1 - math.exp(-dt * (if dodge then 14 else ACCEL)))
		local before = pos
		pos = nav:Step(pos, vel * dt)
		vel = (pos - before) / math.max(dt, 1 / 240)
		local speedNow = vel.Magnitude
		local walk = math.clamp(speedNow / math.max(1, opts.Speed * 0.5), 0, 1)

		-- Las pisadas salen segun lo que avanza (no por reloj)
		stepDist = stepDist + speedNow * dt
		if stepDist >= STRIDE then
			stepDist = stepDist - STRIDE
			Sounds.Play("HeavyStep", soundAnchor(rig), {Volume = 0.55, PlaybackSpeed = 0.95 + math.random() * 0.15})
		end

		StoreService.HauntLights(pos, HAUNT_RADIUS)

		-- La respiracion suena mas fuerte y rapida cuanto mas cerca esta alguien (sin pasar de un volumen moderado)
		if breath then
			local _, d = nearestHead(pos)
			local near = math.clamp(1 - (d - 3) / 25, 0, 1)
			breath.Volume = 0.25 + near * 0.45
			breath.PlaybackSpeed = 0.65 + near * 0.3
		end

		-- El cuerpo gira de a poco hacia donde quiere mirar; con la linterna encima encara la luz, tapandose
		local look = facing
		if cowering and lastFrom then
			local toLight = flat(lastFrom - pos)
			look = if toLight.Magnitude > 0.1 then toLight.Unit else facing
		end
		heading = turnToward(heading, look, (if dodge then 14 elseif agitation >= 1 or cowering then TURN_RATE_FAST else TURN_RATE) * dt)
		MrBagModel.Pose(rig, CFrame.lookAt(pos, pos + heading), {
			Time = now,
			Agitation = if cowering then 1 else agitation,
			Walk = walk,
			Speed = speedNow,
			Tilt = if cowering then tilt + math.sin(now * 40) * 0.08 else tilt,
			LookAt = lookAt,
			Lit = cowering,
			Crawl = if dodge then 1 elseif now < lurkUntil then 0.8 else 0,
			Cower = if cowering then 0.75 + 0.25 * level else 0,
		})
	end
	nav:Destroy()
	if breath then
		breath:Destroy()
	end
	return result, pos, heading, lastFrom
end

-- Visita completa: entra, persigue y sale. Bloquea hasta que ya no esta.
-- opts: {Duration, Speed, Night, Mode, OnCatch = function(player), ShouldStop = function() -> bool}
-- Devuelve "fled" (lo corrio la linterna), "timeout" o "stopped".
function MrBagService.Run(opts)
	local function stopped()
		return opts.ShouldStop ~= nil and opts.ShouldStop() == true
	end
	local model, rig = build()
	model:SetAttribute("MonsterRun", true) -- MonsterDirector.Sweep lo borra si algo falla y queda perdido
	model:SetAttribute("LightExposure", 0)
	local actor = actorFor(model, rig, stopped)
	local fix = MonsterNav.NewFix()
	local result = "stopped"
	local ok, err = pcall(function()
		local pos, heading = MonsterNav.Enter(actor, MonsterNav.PickEntry(EXITS), fix)
		local from = nil
		if not stopped() then
			Sounds.Play("TomasBreath", soundAnchor(rig), {Volume = 0.9, PlaybackSpeed = 0.8})
			result, pos, heading, from = chase(opts, rig, model, actor, pos, heading, stopped)
		end

		if result == "fled" then
			-- Grito corto, se tapa, se da vuelta y sale corriendo
			model:SetAttribute("LightExposure", 1)
			local away = if from then flat(pos - from) else -heading
			away = if away.Magnitude > 0.1 then away.Unit else -heading
			Sounds.Play("TomasRoar", soundAnchor(rig), {PlaybackSpeed = 1.25})
			Sounds.Play("MetalScreech", soundAnchor(rig), {PlaybackSpeed = 1.9, Volume = 0.45, Duration = 0.9})
			MonsterNav.Hold(actor, MonsterNav.Face(pos, -away), 0.4, {Cower = 1})
			StoreService.Flicker(6)
			MonsterNav.Move(actor, MonsterNav.Face(pos, -away), MonsterNav.Face(pos, away), 0.3, {From = {Cower = 0.8}, To = {Crouch = 0.3}, Still = true})
			MonsterNav.Leave(actor, pos, away, fix, {Speed = opts.Speed * 1.9, Kinds = EXITS, Pose = {Crouch = 0.3}})
		else
			MonsterNav.Leave(actor, pos, heading, fix, {Speed = opts.Speed * 0.9, Kinds = EXITS})
		end
	end)

	StoreService.HauntLights(nil)
	model:Destroy()
	MonsterNav.Restore(fix)
	if not ok then
		error(err, 0)
	end
	return result
end

---------------------------------------------------------------------
-- Acecho: apariciones cortas durante la noche (sale de donde no se ve y vuelve por donde vino)
---------------------------------------------------------------------
local function streetLamp()
	local street = workspace:FindFirstChild("Street")
	local head = street and street:FindFirstChild("LampHead")
	return head, head and head:FindFirstChildWhichIsA("Light")
end

local function findEntry(name)
	for _, e in ipairs(MonsterNav.Entries()) do
		if e.Kind == name then
			return e
		end
	end
	return nil
end

-- Hacia donde queda la calle (desde el centro de la tienda hasta la ventanilla) y la ventanilla misma
local function streetFrame()
	local spot = StoreService.Marker("CustomerSpot")
	local store = workspace:FindFirstChild("Store")
	local zones = store and store:FindFirstChild("Zones")
	local zone = zones and zones:FindFirstChild("Shop")
	if not spot then
		return nil
	end
	local out = if zone then flat(spot.Position - zone.Position) else Vector3.new(0, 0, -1)
	out = if out.Magnitude > 0.5 then out.Unit else Vector3.new(0, 0, -1)
	return {Spot = flat(spot.Position), Out = out, Side = Vector3.new(-out.Z, 0, out.X)}
end

-- Alguien lo esta viendo de frente? (ahi se va)
local function beingWatched(pos, model)
	local head = pos + Vector3.new(0, 7, 0)
	for _, entry in ipairs(PlayerService.Alive()) do
		local to = flat(pos - entry.Root.Position)
		local look = flat(entry.Root.CFrame.LookVector)
		if to.Magnitude > 0.1 and look.Magnitude > 0.1 and look.Unit:Dot(to.Unit) > 0.88
			and MonsterNav.LineOfSight(entry.Root.Position + Vector3.new(0, 1.5, 0), head, {model, entry.Player.Character}) then
			return true
		end
	end
	return lightsOn(pos, model) > 0
end

local function glimpseModel()
	local model, rig = build()
	if batch then
		table.insert(batch, model)
	end
	return model, rig
end

-- Arma a Tomas y lo hace salir de from, dejarse ver en spot y volver. Devuelve false si no habia donde esconderlo.
local function peek(keep, from, spot, faceDir, hold, extra)
	local model, rig = glimpseModel()
	local o = {
		From = from, Spot = spot, Face = faceDir, Hold = hold, Keep = keep, Speed = 6,
		Seen = function()
			return beingWatched(spot, model)
		end,
	}
	for k, v in pairs(extra or {}) do
		o[k] = v
	end
	local shown = MonsterNav.Glimpse(actorFor(model, rig, function()
		return false
	end, (math.random() - 0.5) * 0.7), o)
	model:Destroy()
	return shown
end

-- Golpes en la reja y no hay nadie
local function glimpseKnock()
	StoreService.Knock(3)
end

-- Parado lejos, al otro lado de la calle, mirando la tienda
local function glimpseStreet(keep)
	local frame = streetFrame()
	if not frame then
		glimpseKnock()
		return
	end
	-- Al otro lado de la calle, frente a la ventanilla (la calle queda del lado de afuera del mapa)
	local spot = frame.Spot + frame.Out * (26 + math.random() * 6) + frame.Side * (math.random() * 28 - 14)
	local lampHead, lampLight = streetLamp()
	local function flickerLamp()
		if lampHead then
			Sounds.Play("LightZap", lampHead, {Volume = 0.3})
		end
		task.spawn(function()
			local stopAt = os.clock() + 4
			while lampLight and os.clock() < stopAt do
				lampLight.Enabled = math.random() > 0.3
				task.wait(0.1 + math.random() * 0.25)
			end
			if lampLight then
				lampLight.Enabled = true
			end
		end)
	end
	local first = if math.random() < 0.5 then -1 else 1
	for _, side in ipairs({first, -first}) do
		if peek(keep, spot + frame.Side * 18 * side, spot, frame.Spot - spot, 4 + math.random() * 4,
			{Further = spot + frame.Side * 30 * side, OnArrive = flickerLamp}) then
			return
		end
	end
	glimpseKnock()
end

-- Una silueta pasa por la banqueta, detras de la ventanilla
local function glimpseWindowPass(keep)
	local frame = streetFrame()
	if not frame then
		glimpseKnock()
		return
	end
	-- Camina por la banqueta (la linea de CustomerSpawn a CustomerExit), frente a la ventanilla
	local lane = frame.Side
	local origin = frame.Spot + frame.Out * 3
	local spawnAt, exitAt = StoreService.Marker("CustomerSpawn"), StoreService.Marker("CustomerExit")
	if spawnAt and exitAt then
		local laneDir = flat(exitAt.Position - spawnAt.Position)
		if laneDir.Magnitude > 1 then
			lane = laneDir.Unit
			local t = (frame.Spot - flat(spawnAt.Position)):Dot(lane)
			origin = flat(spawnAt.Position) + lane * t
		end
	end
	local model, rig = glimpseModel()
	MrBagModel.SetEyeGlow(rig, false)
	local function seen(p)
		return MonsterNav.Watched({p + Vector3.new(0, 4, 0), p + Vector3.new(0, 7, 0)}, {model})
	end
	local dirSign = if math.random() < 0.5 then 1 else -1
	if seen(origin - lane * 18 * dirSign) then
		dirSign = -dirSign
	end
	local from = origin - lane * 18 * dirSign
	local to = origin + lane * 18 * dirSign
	if seen(from) or not keep() then
		model:Destroy()
		glimpseKnock()
		return
	end
	local actor = actorFor(model, rig, function()
		return false
	end, 0.4)
	actor.Pose(MonsterNav.Face(from, to - from), {Time = os.clock()})
	actor.Show()
	Sounds.Play("HeavyStep", soundAnchor(rig), {Volume = 0.5})
	MonsterNav.Move(actor, MonsterNav.Face(from, to - from), MonsterNav.Face(to, to - from), 5, {Ease = "linear"})
	if seen(to) then
		local far = to + lane * 12 * dirSign
		MonsterNav.Move(actor, MonsterNav.Face(to, to - from), MonsterNav.Face(far, to - from), 1.6, {Ease = "linear"})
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
	-- Siempre del lado de la calle: el otro queda adentro de la bodega
	local side = Vector3.new(-inward.Z, 0, inward.X)
	side = if side.Z > 0 then -side else side
	local feet = flat(e.Outside) + inward * 1.4
	local glass = e.Model:FindFirstChild("Glass", true)
	peek(keep, feet + side * 9, feet, inward, 3 + math.random() * 3, {
		Further = feet + side * 18,
		OnArrive = function()
			if glass then
				Sounds.Play("GlassTap", glass, {Volume = 0.5})
			end
		end,
	})
end

-- Tocan la puerta trasera y no hay nadie
local function glimpseBackDoor(keep)
	local e = findEntry("BackDoor")
	local door = e and e.Model:FindFirstChild("Door", true)
	if not door then
		glimpseKnock()
		return
	end
	for i = 1, 3 do
		if not keep() then
			return
		end
		Sounds.Play("PoundOne", door, {PlaybackSpeed = 0.9 + i * 0.05, Volume = 0.8})
		MonsterNav.Shake(door, 0.2, 0.12)
		task.wait(0.6 + math.random() * 0.4)
	end
end

-- El ducto del techo traquetea y se escucha un susurro arriba
local function glimpseVent(keep)
	local e = findEntry("Vent")
	local cover = e and e.Model:FindFirstChild("Cover", true)
	if not cover then
		glimpseKnock()
		return
	end
	if not keep() then
		return
	end
	Sounds.Play("VentRattle", cover, {Volume = 0.5})
	MonsterNav.Shake(cover, 0.8, 0.06)
	if keep() then
		Sounds.Play("Whisper", cover)
	end
end

-- Su cara en el fondo de la bodega o del cuarto frio, vista por la puerta abierta
local function glimpseRoom(keep)
	local roomsFolder = workspace:FindFirstChild("Store") and workspace.Store:FindFirstChild("Rooms")
	for _, name in ipairs(GameRandom.Shuffle({"Bodega", "Cooler"})) do
		local roomModel = roomsFolder and roomsFolder:FindFirstChild(name)
		local zone = roomModel and roomModel:FindFirstChild("Zone")
		local doorPos = StoreService.DoorPoint(name)
		local occupied = false
		for _, entry in ipairs(PlayerService.Alive()) do
			if StoreService.RegionOf(entry.Root.Position) == name then
				occupied = true
			end
		end
		if zone and doorPos and StoreService.IsDoorOpen(name) and not occupied then
			local inward = flat(zone.Position - doorPos)
			if inward.Magnitude > 1 then
				inward = inward.Unit
				local alongX = math.abs(inward.X) >= math.abs(inward.Z)
				local half = if alongX then zone.Size.X / 2 else zone.Size.Z / 2
				local wide = if alongX then zone.Size.Z / 2 else zone.Size.X / 2
				-- El fondo del cuarto; se esconde a un lado, donde la puerta no deja ver
				local spot = flat(zone.Position) + inward * math.max(0, half - 2)
				local side = Vector3.new(-inward.Z, 0, inward.X) * (wide - 1.2)
				for _, hide in ipairs({spot + side, spot - side}) do
					local shown = peek(function()
						return keep() and StoreService.IsDoorOpen(name)
					end, hide, spot, flat(doorPos) - spot, 1.5 + math.random() * 1.5, {Speed = 3})
					if shown then
						return
					end
				end
			end
		end
	end
	glimpseKnock()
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

local planSeed = nil       -- semilla de la partida a la que pertenecen lastGlimpses y glimpseBias
local lastGlimpses = {}    -- las dos ultimas apariciones (no se repiten)
local glimpseBias = {}     -- gusto de esta partida: cada tipo de aparicion pesa entre 0.5 y 1.6 veces su peso base

local function pickGlimpse(nightNumber)
	-- Una partida nueva empieza sin historial y con otros gustos
	if planSeed ~= GameRandom.Seed() then
		planSeed = GameRandom.Seed()
		lastGlimpses = {}
		for _, g in ipairs(GLIMPSES) do
			glimpseBias[g.Name] = GameRandom.Number(0.5, 1.6)
		end
	end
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
			batch = {}
			local mine = batch
			local ok, err = pcall(pickGlimpse(nightNumber), keep)
			batch = nil
			if not ok then
				warn("Tall Tomas glimpse failed: " .. tostring(err))
			end
			-- Si algo fallo a medias, no queda ningun monstruo parado en la tienda
			for _, m in ipairs(mine) do
				if m.Parent then
					m:Destroy()
				end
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
