-- MonsterNav (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > MonsterNav
-- Lo que comparten los tres monstruos para moverse: por donde caminar, que se ve y como entran y salen de la tienda.
-- Se mueven por codigo (no por fisica), asi que este modulo les dice HACIA DONDE ir:
--   * PathfindingService (AgentRadius 2, altura 6, sin saltar ni trepar) con waypoints suavizados: se salta hasta
--     3 waypoints si hay linea libre (rayos a dos alturas y tres anchos), asi no hace zigzag en las esquinas.
--   * Se vuelve a calcular el camino cada ~1 s o cuando la meta se mueve, y de inmediato si choca.
--   * Esquiva paredes y muebles: si la direccion esta bloqueada prueba a los lados (se desliza, no se pega).
--   * Detector de atasco: sin avanzar 1.5 s -> camino nuevo; otros 1.5 s -> salta al siguiente waypoint;
--     otros 1.5 s -> camina al punto libre mas cercano (sin atravesar nada) y vuelve a empezar.
--   * Si Pathfinding no encuentra camino (por ejemplo el jugador esta sobre un mueble) camina directo, siempre
--     pasando por CanStand (nunca atraviesa paredes ni puertas cerradas).
--   * Los rayos se tiran a 12 veces por segundo, no en cada cuadro (celulares).
--
-- Entradas y salidas (nunca aparecen ni se desvanecen a la vista): ventana lateral, puerta de atras, ducto del techo,
-- y ventanilla. Cada monstruo pasa un "actor" y este modulo hace la coreografia:
--   actor = {Model, Pose = fn(cf de los pies, estado), Show = fn(), Anchor = fn() -> pieza para sonidos,
--            Stop = fn() -> bool (la noche termino: todo se hace mas rapido, pero se hace)}
-- Nada va en coordenadas fijas: todo sale de lo que hay en el workspace.
--
-- Uso:
--   local nav = MonsterNav.new(MonsterNav.CanStand, {Ignore = {model}})
--   local dir = nav:Steer(pos, meta, dt, {Moving = true, Via = puntoDeRespaldo})   -- Vector3 plano unitario (o cero)
--   pos = nav:Step(pos, dir * velocidad * dt)          -- avanza sin atravesar paredes (se desliza)
--   MonsterNav.Enter(actor, MonsterNav.PickEntry(tipos), fix)   -- entra; devuelve pos y direccion
--   MonsterNav.Leave(actor, pos, direccion, fix, {Speed, Kinds, Pose})   -- camina a la salida mas cercana y sale
--   MonsterNav.Restore(fix)                            -- repone vidrios, puertas y rejillas

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local GameRandom = require(Modules:WaitForChild("GameRandom"))
local math = GameRandom.Math

local MonsterNav = {}
MonsterNav.__index = MonsterNav

local AGENT_RADIUS = 2
local AGENT_HEIGHT = 6
local REACH = 1.8              -- a esta distancia de un waypoint ya lo cuenta como alcanzado
local DIRECT_RANGE = 5         -- a menos de esto y con linea libre va directo a la meta
local REPATH_EVERY = 1.0
local STUCK_TIME = 1.5
local STUCK_MOVE = 0.8         -- si no se aleja mas de esto de donde estaba en STUCK_TIME, esta atorado
local TURN_RATE = 9            -- radianes por segundo a los que puede cambiar la direccion que devuelve
local BODY_HALF = 1.2          -- mitad del ancho que revisan los rayos (menos que AgentRadius para que quepa por las puertas)
local RAY_HEIGHTS = {1.3, 3.8}
local SLIDE_ANGLES = {0, 28, -28, 55, -55, 85, -85, 115, -115}
local PROBE = 1 / 12           -- cada cuanto se tiran los rayos al caminar
local PASS_TRANSPARENCY = 0.3  -- el vidrio y lo transparente no tapan la vista
local SEE_DISTANCE = 90
local HEIGHT = 8.6             -- alto aproximado de los monstruos (para las coreografias)

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function turnToward(cur, goal, maxRad)
	local ang = math.atan2(cur.X * goal.Z - cur.Z * goal.X, cur.X * goal.X + cur.Z * goal.Z)
	local a = math.clamp(ang, -maxRad, maxRad)
	local c, s = math.cos(a), math.sin(a)
	local v = Vector3.new(cur.X * c - cur.Z * s, 0, cur.X * s + cur.Z * c)
	return if v.Magnitude > 0.001 then v.Unit else cur
end

local function rotate(v, deg)
	local a = math.rad(deg)
	local c, s = math.cos(a), math.sin(a)
	return Vector3.new(v.X * c - v.Z * s, 0, v.X * s + v.Z * c)
end

local function hasHumanoid(inst)
	local m = inst:FindFirstAncestorOfClass("Model")
	return m ~= nil and m:FindFirstChildOfClass("Humanoid") ~= nil
end

-- Personajes de jugadores (no cuentan como paredes)
local function characters()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	return list
end

---------------------------------------------------------------------
-- Donde pueden pisar y que se ve
---------------------------------------------------------------------
-- La tienda, los cuartos con la puerta abierta y el cuarto donde ya esta (from) aunque le cierren la puerta
function MonsterNav.CanStand(p, from)
	local region = StoreService.RegionOf(p, 1)
	if region == "Shop" then
		return true
	end
	if region == "Yard" then
		return StoreService.IsYardDoorOpen() or (from ~= nil and StoreService.RegionOf(from, 1) == region)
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
	local back = StoreService.YardDoorPoint()
	return back ~= nil and StoreService.IsYardDoorOpen() and (flat(back) - p).Magnitude < 2.6
end

-- Si la presa salio al patio: por donde ir y, al llegar a la puerta de atras cerrada, la abre de un golpe.
-- Devuelve el punto de paso (o nil si no hace falta)
function MonsterNav.YardWay(pos, targetPos)
	local a, b = StoreService.RegionOf(pos), StoreService.RegionOf(targetPos)
	if a == b or (a ~= "Yard" and b ~= "Yard") then
		return nil
	end
	local door = StoreService.YardDoorPoint()
	if not door then
		return nil
	end
	if not StoreService.IsYardDoorOpen() and (flat(door) - flat(pos)).Magnitude < 5 then
		Sounds.Play("DoorBurst", StoreService.YardDoorPart(), {Volume = 0.8})
		StoreService.SetYardDoor(true)
	end
	return flat(door)
end

local function someoneInYard()
	for _, entry in ipairs(PlayerService.Alive()) do
		if StoreService.RegionOf(entry.Root.Position) == "Yard" then
			return true
		end
	end
	return false
end

-- Hay linea de vista entre dos puntos? Los vidrios, lo transparente y los modelos con Humanoid no tapan.
function MonsterNav.LineOfSight(from, to, ignore)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = table.clone(ignore or {})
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

-- Algun jugador vivo tiene a la vista alguno de estos puntos? (no importa hacia donde mire: la camara gira libre)
function MonsterNav.Watched(points, ignore)
	for _, entry in ipairs(PlayerService.Alive()) do
		local head = entry.Player.Character and entry.Player.Character:FindFirstChild("Head")
		local origin = if head then head.Position else entry.Root.Position + Vector3.new(0, 1.5, 0)
		local list = table.clone(ignore or {})
		table.insert(list, entry.Player.Character)
		for _, p in ipairs(points) do
			if (p - origin).Magnitude <= SEE_DISTANCE and MonsterNav.LineOfSight(origin, p, list) then
				return true
			end
		end
	end
	return false
end

---------------------------------------------------------------------
-- Terreno libre
---------------------------------------------------------------------
-- ¿Hay algo macizo (mueble, pared, colision invisible) en el rectangulo de p? Cuenta lo invisible si choca.
function MonsterNav.IsFree(p, radius, ignore)
	radius = radius or 1.4
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = characters()
	for _, m in ipairs(ignore or {}) do
		table.insert(list, m)
	end
	params.FilterDescendantsInstances = list
	pcall(function()
		params.RespectCanCollide = true
	end)
	local parts = workspace:GetPartBoundsInBox(CFrame.new(p.X, 3.6, p.Z), Vector3.new(radius * 2, 5.4, radius * 2), params)
	for _, part in ipairs(parts) do
		if part.CanCollide and part.Size.Y > 0.5 and not hasHumanoid(part) then
			return false
		end
	end
	return true
end

-- Punto plano libre mas cercano a p (el mismo p si ya esta libre). o: {Radius (busqueda maxima), MinR (distancia minima),
-- Toward (Vector3: entre dos iguales prefiere el que queda mas cerca de esta meta), Line (fn(a, b) -> bool: que haya paso libre),
-- Body (radio del cuerpo), Ignore (modelos)}
function MonsterNav.OpenFloor(p, canStand, o)
	o = o or {}
	local body = o.Body or 1.5
	local start = flat(p)
	local function ok(q)
		if canStand and not canStand(q, nil) then
			return false
		end
		return MonsterNav.IsFree(q, body, o.Ignore)
	end
	if (o.MinR or 0) <= 0 and ok(start) then
		return start
	end
	local maxR = o.Radius or 14
	local r = math.max(o.MinR or 0, 1.5)
	while r <= maxR do
		local best, bestScore = nil, math.huge
		local n = 16
		for i = 0, n - 1 do
			local a = i / n * math.pi * 2
			local q = start + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			if ok(q) and (not o.Line or o.Line(start, q)) then
				local score = if o.Toward then (flat(o.Toward) - q).Magnitude else 0
				if score < bestScore then
					best, bestScore = q, score
				end
			end
		end
		if best then
			return best
		end
		r = r + 1.5
	end
	return start
end

---------------------------------------------------------------------
-- Rayos
---------------------------------------------------------------------
function MonsterNav.new(canStand, opts)
	opts = opts or {}
	local self = setmetatable({}, MonsterNav)
	self.CanStand = canStand
	self.Ignore = opts.Ignore or {}
	self.Waypoints = nil
	self.Index = 1
	self.PathGoal = nil
	self.LastCompute = -10
	self.NextTry = 0
	self.Pending = false
	self.Gen = 0
	self.Dir = nil
	self.Goal = nil
	self.Ref = nil
	self.StuckT = 0
	self.Stage = 0
	self.Detour = nil
	self.DetourUntil = 0
	self.LastSmooth = 0
	self.SlideSign = 1
	self.BlockedT = 0
	self.Want = nil
	self.Acc = 0
	self.NextSteer = 0
	self.NextProbe = 0
	self.ProbeDir = nil
	self.Dead = false
	return self
end

function MonsterNav:_params()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = characters()
	for _, m in ipairs(self.Ignore) do
		table.insert(list, m)
	end
	params.FilterDescendantsInstances = list
	pcall(function()
		params.RespectCanCollide = true
	end)
	return params, list
end

-- ¿Algo macizo entre from y from + dir * dist? (dir plano unitario). Los vecinos y jugadores no bloquean.
function MonsterNav:Blocked(from, dir, dist)
	if dir.Magnitude < 0.01 then
		return false
	end
	dir = flat(dir).Unit
	local params, list = self:_params()
	local right = Vector3.new(-dir.Z, 0, dir.X)
	for _, h in ipairs(RAY_HEIGHTS) do
		for _, off in ipairs({0, BODY_HALF, -BODY_HALF}) do
			local origin = from + Vector3.new(0, h, 0) + right * off
			local pass = table.clone(list)
			for _ = 1, 3 do
				params.FilterDescendantsInstances = pass
				local hit = workspace:Raycast(origin, dir * dist, params)
				if not hit then
					break
				end
				if hasHumanoid(hit.Instance) then
					table.insert(pass, hit.Instance:FindFirstAncestorOfClass("Model"))
				else
					return true
				end
			end
		end
	end
	return false
end

-- Linea libre de a a b: sin cosas macizas y sin salirse de donde puede pararse
function MonsterNav:Clear(a, b)
	local d = flat(b - a)
	local len = d.Magnitude
	if len < 0.1 then
		return true
	end
	local dir = d.Unit
	if self:Blocked(a, dir, len) then
		return false
	end
	if self.CanStand then
		local steps = math.floor(len / 2)
		for i = 1, steps do
			if not self.CanStand(a + dir * (i * 2), a) then
				return false
			end
		end
		if not self.CanStand(b, a) then
			return false
		end
	end
	return true
end

-- La direccion libre mas cercana a dir (se desliza por paredes y esquinas). Devuelve cero si no hay ninguna.
function MonsterNav:Free(pos, dir, dist)
	if dir.Magnitude < 0.01 then
		return Vector3.zero
	end
	dir = flat(dir).Unit
	dist = dist or 2.6
	for _, ang in ipairs(SLIDE_ANGLES) do
		-- Primero el lado que ya venia usando, para no ir y venir
		local a = ang * self.SlideSign
		local d = if a == 0 then dir else rotate(dir, a)
		local canStand = not self.CanStand or self.CanStand(pos + d * math.min(dist, 1.2), pos)
		if canStand and not self:Blocked(pos, d, dist) then
			if a ~= 0 then
				self.SlideSign = if a > 0 then 1 else -1
			end
			return d
		end
	end
	return Vector3.zero
end

---------------------------------------------------------------------
-- Camino
---------------------------------------------------------------------
local COSTS = {Door = 3}

local function computePath(from, goal)
	for _, radius in ipairs({AGENT_RADIUS, 1.2}) do
		local path = PathfindingService:CreatePath({
			AgentRadius = radius,
			AgentHeight = AGENT_HEIGHT,
			AgentCanJump = false,
			AgentCanClimb = false,
			WaypointSpacing = 4,
			Costs = COSTS,
		})
		local ok = pcall(function()
			path:ComputeAsync(Vector3.new(from.X, 1, from.Z), Vector3.new(goal.X, 1, goal.Z))
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			local list = {}
			for _, wp in ipairs(path:GetWaypoints()) do
				if wp.Action == Enum.PathWaypointAction.Walk then
					table.insert(list, flat(wp.Position))
				end
			end
			if #list >= 2 then
				return list
			end
		end
	end
	return nil
end

function MonsterNav:_invalidate()
	self.Gen += 1
	self.Pending = false
	self.Waypoints = nil
	self.NextTry = 0
end

function MonsterNav:_request(pos, goal, now)
	if self.Pending or self.Dead then
		return
	end
	self.Pending = true
	local gen = self.Gen
	task.spawn(function()
		local list = computePath(pos, goal)
		if gen ~= self.Gen or self.Dead then
			return
		end
		self.Pending = false
		self.LastCompute = os.clock()
		self.PathGoal = goal
		if list then
			self.Waypoints = list
			self.Index = 2
			self.NextTry = 0
		else
			self.Waypoints = nil
			self.NextTry = os.clock() + 0.5
		end
	end)
end

function MonsterNav:_ensurePath(pos, goal, now, repath)
	if self.Pending then
		return
	end
	if not self.Waypoints then
		if now >= self.NextTry then
			self:_request(pos, goal, now)
		end
		return
	end
	local drift = if self.PathGoal then (goal - self.PathGoal).Magnitude else math.huge
	if (drift > 3 and now - self.LastCompute > 0.5) or now - self.LastCompute > (repath or REPATH_EVERY) then
		self:_request(pos, goal, now)
	end
end

function MonsterNav:_nextWaypoint(pos, goal, now)
	local wps = self.Waypoints
	if not wps then
		return nil
	end
	while self.Index < #wps and (wps[self.Index] - pos).Magnitude < REACH do
		self.Index += 1
	end
	if now - self.LastSmooth > 0.1 then
		self.LastSmooth = now
		for i = math.min(#wps, self.Index + 3), self.Index + 1, -1 do
			if self:Clear(pos, wps[i]) then
				self.Index = i
				break
			end
		end
	end
	local wp = wps[self.Index]
	if self.Index >= #wps and (wp - pos).Magnitude < REACH then
		return goal
	end
	return wp
end

---------------------------------------------------------------------
-- Atasco
---------------------------------------------------------------------
function MonsterNav:_stuck(pos, dt, now)
	if not self.Ref then
		self.Ref, self.StuckT, self.Stage = pos, 0, 0
		return
	end
	if (pos - self.Ref).Magnitude > STUCK_MOVE then
		self.Ref, self.StuckT, self.Stage = pos, 0, 0
		return
	end
	self.StuckT += dt
	if self.StuckT < STUCK_TIME then
		return
	end
	self.StuckT = 0
	self.Stage += 1
	if self.Stage == 1 then
		-- Camino nuevo desde donde esta
		self:_invalidate()
	elseif self.Stage == 2 then
		-- Un empujon hacia el siguiente waypoint
		if self.Waypoints and self.Index < #self.Waypoints then
			self.Index += 1
		else
			self:_invalidate()
		end
	else
		-- Al punto libre mas cercano (con paso libre hasta ahi): sale de la esquina y vuelve a calcular
		self.Stage = 0
		local p = MonsterNav.OpenFloor(pos, self.CanStand, {
			MinR = 2.5, Radius = 12, Toward = self.Goal, Ignore = self.Ignore,
			Line = function(a, b)
				return self:Clear(a, b)
			end,
		})
		if (p - pos).Magnitude > 1 then
			self.Detour = p
			self.DetourUntil = now + 2.5
		end
		self:_invalidate()
	end
end

---------------------------------------------------------------------
-- Direccion de este cuadro
---------------------------------------------------------------------
-- pos, goal: posiciones (se aplanan). o: {Moving (false si ahora esta quieto a proposito: no cuenta como atasco),
-- Via (a donde ir si no hay camino, por ejemplo la puerta del cuarto), Repath (segundos entre caminos)}
function MonsterNav:_want(pos, goal, dt, o)
	local now = os.clock()
	if o.Moving == false then
		self.StuckT = 0
		self.Ref = pos
	else
		self:_stuck(pos, dt, now)
	end

	local target
	if self.Detour then
		local d = self.Detour - pos
		if d.Magnitude < 1.2 or now > self.DetourUntil then
			self.Detour = nil
		else
			target = self.Detour
		end
	end
	if not target then
		if (goal - pos).Magnitude <= DIRECT_RANGE and self:Clear(pos, goal) then
			target = goal
		else
			self:_ensurePath(pos, goal, now, o.Repath)
			target = self:_nextWaypoint(pos, goal, now)
		end
	end
	if not target then
		-- Sin camino todavia o sin camino posible: directo, siempre dentro de lo que se puede pisar
		target = o.Via or goal
		if (target - pos).Magnitude < 1.5 then
			target = goal
		end
	end

	local want = flat(target - pos)
	if want.Magnitude < 0.05 then
		return self.Dir or Vector3.zero
	end
	local dir = self:Free(pos, want, 2.6)
	if dir.Magnitude < 0.01 then
		-- Encerrado: camino nuevo ya, y que el detector de atasco haga el resto
		self.BlockedT += dt
		if self.BlockedT > 0.35 then
			self.BlockedT = 0
			self:_invalidate()
		end
		return Vector3.zero
	end
	self.BlockedT = 0
	return dir.Unit
end

function MonsterNav:Steer(pos, goal, dt, o)
	pos, goal = flat(pos), flat(goal)
	self.Goal = goal
	if (goal - pos).Magnitude < 0.05 then
		return Vector3.zero
	end
	self.Acc += dt
	local now = os.clock()
	if not self.Want or now >= self.NextSteer then
		self.NextSteer = now + PROBE
		self.Want = self:_want(pos, goal, self.Acc, o or {})
		self.Acc = 0
	end
	if self.Want.Magnitude < 0.01 then
		return Vector3.zero
	end
	self.Dir = if self.Dir then turnToward(self.Dir, self.Want, TURN_RATE * dt) else self.Want
	return self.Dir
end

-- Avanza step desde pos sin atravesar paredes, muebles ni puertas cerradas; si choca, se desliza
function MonsterNav:Step(pos, step)
	local len = step.Magnitude
	if len < 0.0005 then
		return pos
	end
	local now = os.clock()
	local unit = step.Unit
	if now >= self.NextProbe or not self.ProbeDir or self.ProbeDir:Dot(unit) < 0.94 then
		self.NextProbe = now + PROBE
		self.ProbeDir = unit
		local look = math.min(len * 5, 1.6) + 1.4 -- lo que avanza hasta la siguiente revision, y el cuerpo
		self.OpenFull = not self:Blocked(pos, unit, look)
		self.OpenX = self.OpenFull or (math.abs(step.X) > 0.0005 and not self:Blocked(pos, Vector3.new(step.X, 0, 0), look))
		self.OpenZ = self.OpenFull or (math.abs(step.Z) > 0.0005 and not self:Blocked(pos, Vector3.new(0, 0, step.Z), look))
	end
	for _, try in ipairs({{step, self.OpenFull}, {Vector3.new(step.X, 0, 0), self.OpenX}, {Vector3.new(0, 0, step.Z), self.OpenZ}}) do
		local v = try[1]
		if try[2] and v.Magnitude > 0.0005 and (not self.CanStand or self.CanStand(pos + v, pos)) then
			return pos + v
		end
	end
	return pos
end

-- Esta quieto a proposito (mirado, retrocediendo, esperando): no cuenta como atasco
function MonsterNav:Idle(pos)
	self.Want = nil
	self.StuckT = 0
	self.Stage = 0
	self.Ref = flat(pos)
end

-- Olvida el camino y el atasco (cuando cambia de objetivo o vuelve a aparecer)
function MonsterNav:Reset()
	self:_invalidate()
	self.Want = nil
	self.Detour = nil
	self.Ref = nil
	self.StuckT = 0
	self.Stage = 0
	self.Dir = nil
end

function MonsterNav:Destroy()
	self.Dead = true
	self.Gen += 1
	self.Waypoints = nil
end

-- Pone una etiqueta "Door" en los umbrales de los cuartos (para el costo de Costs.Door). No cambia nada mas.
function MonsterNav.PrepareDoors()
	local store = workspace:FindFirstChild("Store")
	local rooms = store and store:FindFirstChild("Rooms")
	if not rooms then
		return
	end
	for _, room in ipairs(rooms:GetChildren()) do
		local marker = room:FindFirstChild("DoorPoint")
		if marker and marker:IsA("BasePart") and not marker:FindFirstChildOfClass("PathfindingModifier") then
			pcall(function()
				local mod = Instance.new("PathfindingModifier")
				mod.Label = "Door"
				mod.PassThrough = false
				mod.Parent = marker
			end)
		end
	end
end

---------------------------------------------------------------------
-- Movimiento de las coreografias (entradas, salidas y apariciones)
---------------------------------------------------------------------
local EASE = {
	linear = function(a)
		return a
	end,
	smooth = function(a)
		return a * a * (3 - 2 * a)
	end,
	["in"] = function(a)
		return a * a
	end,
}

-- CFrame de los pies en p mirando hacia dir
function MonsterNav.Face(p, dir)
	local d = flat(dir)
	if d.Magnitude < 0.01 then
		d = Vector3.new(0, 0, 1)
	end
	return CFrame.lookAt(p, p + d.Unit)
end
local face = MonsterNav.Face

-- Posturas de a hacia b (lo que falta en una vale 0)
local function blend(a, b, k)
	local st = {}
	for key, v in pairs(a) do
		st[key] = if type(v) == "number" then v + ((b[key] or 0) - v) * k else (if b[key] ~= nil then b[key] else v)
	end
	for key, v in pairs(b) do
		if a[key] == nil then
			st[key] = if type(v) == "number" then v * k else v
		end
	end
	return st
end

-- Lo lleva de from a to (CFrames de los pies). o: {Ease, From y To (posturas), Still (no mueve las piernas: cae o
-- cuelga)}. Siempre termina: nunca se corta a medias.
function MonsterNav.Move(actor, from, to, seconds, o)
	o = o or {}
	if actor.Stop() then
		seconds *= 0.5
	end
	seconds = math.max(seconds, 0.05)
	local ease = EASE[o.Ease or "smooth"]
	local p0 = o.From or {}
	local p1 = o.To or p0
	local started = os.clock()
	local lastT, lastP, speed = started, from.Position, 0
	while true do
		local now = os.clock()
		local a = math.clamp((now - started) / seconds, 0, 1)
		local k = ease(a)
		local cf = from:Lerp(to, k)
		local dt = math.max(now - lastT, 1 / 240)
		speed += (flat(cf.Position - lastP).Magnitude / dt - speed) * math.min(1, dt * 8)
		lastT, lastP = now, cf.Position
		local st = blend(p0, p1, k)
		st.Time = now
		st.Speed = if o.Still then 0 else speed
		st.Walk = math.clamp(st.Speed / 6, 0, 1)
		st.Agitation = 0.7
		actor.Pose(cf, st)
		if a >= 1 then
			return
		end
		RunService.Heartbeat:Wait()
	end
end

-- Recorrido continuo por varios puntos: pasa por cada uno sin frenar (Move si frena a cero en cada tramo, y encadenarlos
-- se veia a tirones). keys = {{At = CFrame, T = segundos desde el anterior, Pose, Still, Fall (cae: la altura acelera)}}
function MonsterNav.Path(actor, from, pose, keys)
	local scale = if actor.Stop() then 0.5 else 1
	local n = #keys
	local points, times, poses = {[0] = from}, {[0] = 0}, {[0] = pose or {}}
	for i, key in ipairs(keys) do
		points[i], times[i], poses[i] = key.At, times[i - 1] + math.max(key.T * scale, 0.05), key.Pose or {}
	end
	-- Velocidad al pasar por cada punto (Catmull-Rom); parte y llega quieto
	local vel = {[0] = Vector3.zero, [n] = Vector3.zero}
	for i = 1, n - 1 do
		local v = (points[i + 1].Position - points[i - 1].Position) / (times[i + 1] - times[i - 1])
		if keys[i].Fall or keys[i + 1].Fall then
			v = flat(v)
		end
		vel[i] = v
	end
	local started = os.clock()
	local lastT, lastP, speed, i = started, from.Position, 0, 1
	while true do
		local now = os.clock()
		local t = math.min(now - started, times[n])
		while i < n and t > times[i] do
			i += 1
		end
		local span = times[i] - times[i - 1]
		local a = math.clamp((t - times[i - 1]) / span, 0, 1)
		local a2, a3 = a * a, a * a * a
		local p0, p1 = points[i - 1], points[i]
		local pos = p0.Position * (2 * a3 - 3 * a2 + 1) + vel[i - 1] * span * (a3 - 2 * a2 + a)
			+ p1.Position * (3 * a2 - 2 * a3) + vel[i] * span * (a3 - a2)
		if keys[i].Fall then
			pos = Vector3.new(pos.X, p0.Position.Y + (p1.Position.Y - p0.Position.Y) * a2, pos.Z)
		end
		local k = a2 * (3 - 2 * a)
		local dt = math.max(now - lastT, 1 / 240)
		speed += (flat(pos - lastP).Magnitude / dt - speed) * math.min(1, dt * 8)
		lastT, lastP = now, pos
		local st = blend(poses[i - 1], poses[i], k)
		st.Time = now
		st.Speed = if keys[i].Still then 0 else speed
		st.Walk = math.clamp(st.Speed / 6, 0, 1)
		st.Agitation = 0.7
		actor.Pose(p0.Rotation:Lerp(p1.Rotation, k) + pos, st)
		if t >= times[n] then
			return
		end
		RunService.Heartbeat:Wait()
	end
end

-- Se queda en cf (respirando) unos segundos con la postura dada
function MonsterNav.Hold(actor, cf, seconds, pose)
	if actor.Stop() then
		seconds *= 0.3
	end
	local untilTime = os.clock() + seconds
	repeat
		local st = if pose then table.clone(pose) else {}
		st.Time = os.clock()
		st.Agitation = 0.6
		actor.Pose(cf, st)
		RunService.Heartbeat:Wait()
	until os.clock() >= untilTime
end

-- Apaga la tienda un instante: solo para quitar algo que no hay otra forma de esconder
function MonsterNav.Dark()
	StoreService.LightsOut(0.8)
	task.wait(0.15)
end

---------------------------------------------------------------------
-- Cosas del mapa que se rompen y se reponen
---------------------------------------------------------------------
local saved = setmetatable({}, {__mode = "k"}) -- [part] = estado original y cuantos monstruos la estan usando

function MonsterNav.NewFix()
	return {Parts = {}, Set = {}, Debris = {}}
end

-- Recuerda como estaba una pieza antes de moverla o romperla. Devuelve el estado original.
function MonsterNav.Touch(fix, part)
	local o = saved[part]
	if not o then
		o = {CFrame = part.CFrame, Transparency = part.Transparency, CanCollide = part.CanCollide, Anchored = part.Anchored, Users = 0}
		saved[part] = o
	end
	if not fix.Set[part] then
		fix.Set[part] = true
		o.Users += 1
		table.insert(fix.Parts, part)
	end
	return o
end

function MonsterNav.Restore(fix)
	for _, d in ipairs(fix.Debris) do
		d:Destroy()
	end
	for _, part in ipairs(fix.Parts) do
		local o = saved[part]
		if o then
			o.Users -= 1
			if o.Users <= 0 then
				saved[part] = nil
				if part.Parent then
					part.Anchored = o.Anchored
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
					part.CFrame = o.CFrame
					part.Transparency = o.Transparency
					part.CanCollide = o.CanCollide
				end
			end
		end
	end
	fix.Parts, fix.Set, fix.Debris = {}, {}, {}
end

function MonsterNav.Shake(part, seconds, amount)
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
local shake = MonsterNav.Shake

---------------------------------------------------------------------
-- Entradas y salidas del mapa
---------------------------------------------------------------------
local ENTRY_KINDS = {"SideWindow", "BackDoor", "Vent", "FrontShutter"}

local function storeFolder(name)
	local store = workspace:FindFirstChild("Store")
	return store and store:FindFirstChild(name)
end

local function markerPos(model, name)
	local m = model and model:FindFirstChild(name, true)
	return m and m:IsA("BasePart") and m.Position or nil
end

-- {Key, Kind, Model, Outside, Inside}. Debajo de las gondolas ya no hay entrada ni salida: no tienen hueco y el monstruo
-- se acostaba y atravesaba el piso.
function MonsterNav.Entries()
	local list = {}
	local folder = storeFolder("Entries")
	for _, kind in ipairs(ENTRY_KINDS) do
		local model = folder and folder:FindFirstChild(kind)
		local outside, inside = markerPos(model, "Outside"), markerPos(model, "Inside")
		if outside and inside then
			table.insert(list, {Key = kind, Kind = kind, Model = model, Outside = outside, Inside = inside})
		end
	end
	return list
end

local claimed = {}   -- [Key] = true mientras un monstruo la esta usando
local history = {}   -- ultimas entradas usadas (la mas nueva primero)
local historySeed = nil

local function allowed(entry, kinds)
	-- Con alguien en el patio nadie aparece ni desaparece delante de el
	if entry.Kind == "BackDoor" and someoneInYard() then
		return false
	end
	return not claimed[entry.Key] and (not kinds or table.find(kinds, entry.Kind) ~= nil)
end

-- Una entrada al azar de esos tipos, sin repetir las dos ultimas si quedan otras
function MonsterNav.PickEntry(kinds)
	if historySeed ~= GameRandom.Seed() then
		historySeed = GameRandom.Seed()
		history = {}
	end
	local all, fresh = {}, {}
	for _, e in ipairs(MonsterNav.Entries()) do
		if allowed(e, kinds) then
			table.insert(all, e)
			if not table.find(history, e.Kind) then
				table.insert(fresh, e)
			end
		end
	end
	local pick = GameRandom.Pick(if #fresh > 0 then fresh else all)
	if pick then
		table.insert(history, 1, pick.Kind)
		history[3] = nil
	end
	return pick
end

function MonsterNav.NearestEntry(pos, kinds)
	local best, bestDist = nil, math.huge
	for _, e in ipairs(MonsterNav.Entries()) do
		local d = (flat(e.Inside) - flat(pos)).Magnitude
		if allowed(e, kinds) and d < bestDist then
			best, bestDist = e, d
		end
	end
	return best
end

local function namedParts(model, name)
	local out = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == name then
			table.insert(out, d)
		end
	end
	return out
end

-- Pedazos de vidrio que salen volando hacia dir y caen al piso
local function spawnShards(glass, dir, fix)
	for _ = 1, math.random(10, 14) do
		local p = Instance.new("Part")
		p.Name = "GlassShard"
		p.Material = Enum.Material.Glass
		p.Color = Color3.fromRGB(200, 225, 235)
		p.Transparency = 0.35
		p.Size = Vector3.new(0.15 + math.random() * 0.45, 0.04, 0.15 + math.random() * 0.4)
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		local half = glass.Size / 2
		p.CFrame = glass.CFrame * CFrame.new((math.random() - 0.5) * 2 * half.X, (math.random() - 0.5) * 2 * half.Y, (math.random() - 0.5) * 2 * half.Z)
			* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		p.Parent = workspace
		p.AssemblyLinearVelocity = dir * (8 + math.random() * 10) + Vector3.new((math.random() - 0.5) * 8, 2 + math.random() * 5, (math.random() - 0.5) * 8)
		p.AssemblyAngularVelocity = Vector3.new(math.random() * 20, math.random() * 20, math.random() * 20)
		table.insert(fix.Debris, p)
	end
end

local function breakGlass(entry, dir, fix, actor)
	local panes = namedParts(entry.Model, "Glass")
	for _, g in ipairs(panes) do
		if g.Transparency < 1 then
			MonsterNav.Touch(fix, g)
			Sounds.Play("GlassBreak", g)
			spawnShards(g, dir, fix)
			g.Transparency = 1
			g.CanCollide = false
		end
	end
	if #panes == 0 then
		Sounds.Play("GlassBreak", actor.Anchor())
	end
	-- El parteluz y las persianas estan justo por donde pasa el cuerpo: se van con el vidrio
	for _, name in ipairs({"Mullion", "Blind", "Crack", "Grime"}) do
		for _, d in ipairs(namedParts(entry.Model, name)) do
			MonsterNav.Touch(fix, d)
			d.Transparency = 1
			d.CanCollide = false
		end
	end
end

-- Hacia que lado de la ventana se va por fuera: siempre lejos de la bodega (al otro lado queda adentro del cuarto)
local function windowSide(inward)
	local side = Vector3.new(-inward.Z, 0, inward.X)
	return if side.Z > 0 then -side else side
end

local function dropCover(cover, fix, actor)
	if not cover then
		Sounds.Play("VentRattle", actor.Anchor())
		return
	end
	MonsterNav.Touch(fix, cover)
	Sounds.Play("VentRattle", cover)
	if cover.Anchored then
		shake(cover, 0.8, 0.14)
		Sounds.Play("MetalKnock", cover, {PlaybackSpeed = 1.25, Volume = 0.8})
		cover.Anchored = false
		cover.AssemblyLinearVelocity = Vector3.new(0, -4, 0)
		cover.AssemblyAngularVelocity = Vector3.new(math.random() * 6, math.random() * 6, math.random() * 6)
	end
end

-- Altura del techo en el ducto
local function ceilingY(entry)
	local cover = entry.Model:FindFirstChild("Cover", true)
	local o = cover and saved[cover]
	if o then
		return o.CFrame.Position.Y
	end
	return if cover then cover.Position.Y else entry.Outside.Y - 2
end

-- La ventanilla: arranca la cortina si esta abajo, o dobla los barrotes del centro
local function openFront(fix, actor)
	local shutter = storeFolder("Shutter")
	Sounds.Play("MetalScreech", shutter or actor.Anchor())
	StoreService.Knock(3)
	if shutter and shutter.Size.Y > 2.5 then
		StoreService.ShutterUp()
		return
	end
	local bars = {}
	local folder = storeFolder("Bars")
	for _, d in ipairs(if folder then folder:GetDescendants() else {}) do
		if d:IsA("BasePart") and d.Size.Y > d.Size.X * 3 then
			table.insert(bars, d)
		end
	end
	table.sort(bars, function(a, b)
		return math.abs(a.Position.X) < math.abs(b.Position.X)
	end)
	for i = 1, math.min(2, #bars) do
		local bar = bars[i]
		local o = MonsterNav.Touch(fix, bar)
		local side = if bar.Position.X < 0 then -1 else 1
		TweenService:Create(bar, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			-- En ejes del mundo: cada barrote del mapa esta girado distinto sobre si mismo
			CFrame = CFrame.new(o.CFrame.Position + Vector3.new(side * 0.7, 0, 0)) * CFrame.Angles(0, 0, -side * 0.35) * o.CFrame.Rotation,
		}):Play()
	end
end

-- Pasa por un hueco alto (ventana o mostrador) de a hacia b: una pierna, luego el cuerpo gateando, y cae del otro lado.
-- barrier = donde esta el hueco; a es donde esta parado ahora (no salta).
local function climbThrough(actor, a, b, barrier, sillY)
	a, b = flat(a), flat(b)
	local whole = b - a
	local dir = whole.Unit
	local at = math.clamp(flat(barrier - a):Dot(dir), 0, whole.Magnitude)
	local edge = a + dir * math.max(0, at - 0.8)
	local mid = a + dir * math.min(whole.Magnitude, at + 1.1)
	local low = Vector3.new(0, sillY, 0)
	local beyond = a + dir * math.min(whole.Magnitude, at + 2.2)
	MonsterNav.Path(actor, face(a, dir), {}, {
		{At = face(edge, dir), T = math.clamp((edge - a).Magnitude / 5, 0.4, 1.2), Pose = {Crouch = 0.6}},
		{At = face(edge + low * 0.45, dir), T = 0.45, Pose = {Crouch = 0.7, StepL = 1, Reach = 0.25}, Still = true},
		{At = face(mid + low, dir), T = 0.6, Pose = {Crawl = 0.85, StepR = 0.6}},
		{At = face(beyond:Lerp(b, 0.35), dir), T = 0.5, Pose = {Crouch = 1, Reach = 0.2}, Fall = true},
		{At = face(b, dir), T = 0.55, Pose = {}},
	})
end

-- El vidrio de la ventana lateral y la ventanilla (por donde hay que pasar)
local function holeOf(entry, fallback)
	local part = if entry.Kind == "FrontShutter" then storeFolder("Shutter") else entry.Model:FindFirstChild("Glass", true)
	return flat(if part then part.Position else fallback)
end

local function inwardOf(entry)
	local d = flat(entry.Inside - entry.Outside)
	return if d.Magnitude > 0.05 then d.Unit else Vector3.new(0, 0, 1)
end

local function sillOf(entry)
	local glass = entry.Model:FindFirstChild("Glass", true)
	return if glass then glass.Position.Y - glass.Size.Y / 2 - 0.4 else 3.2
end

-- Donde aterriza adentro: el punto libre mas cercano al marcador Inside (nunca en una esquina ni dentro de un estante)
function MonsterNav.Landing(entry)
	local zone = storeFolder("Zones") and storeFolder("Zones"):FindFirstChild("Shop")
	return MonsterNav.OpenFloor(flat(entry.Inside), MonsterNav.CanStand, {
		Radius = 14, Body = 1.6, Toward = if zone then flat(zone.Position) else nil,
	})
end

---------------------------------------------------------------------
-- Las entradas. Cada una empieza fuera de la vista y devuelve (pos, direccion) parado adentro.
---------------------------------------------------------------------
local function appearAt(actor, cf, pose)
	local st = if pose then table.clone(pose) else {}
	st.Time = os.clock()
	actor.Pose(cf, st)
	actor.Show()
	actor.Pose(cf, st)
end

local ENTER = {}

function ENTER.SideWindow(actor, entry, fix)
	local inward = inwardOf(entry)
	local side = windowSide(inward)
	local outside = flat(entry.Outside)
	local from = outside + side * 9 -- detras de la pared: llega caminando
	appearAt(actor, face(from, -side))
	MonsterNav.Move(actor, face(from, -side), face(outside, -side), 1.6, {Ease = "linear"})
	MonsterNav.Move(actor, face(outside, -side), face(outside, inward), 0.35)
	-- Se queda mirando por el vidrio, que tiembla, y lo revienta
	for _, g in ipairs(namedParts(entry.Model, "Glass")) do
		task.spawn(shake, g, 0.6, 0.08)
	end
	MonsterNav.Hold(actor, face(outside, inward), 0.8)
	breakGlass(entry, inward, fix, actor)
	StoreService.Flicker(6)
	local landing = MonsterNav.Landing(entry)
	climbThrough(actor, outside, landing, holeOf(entry, outside + inward * 3.5), sillOf(entry))
	return landing, inward
end

function ENTER.BackDoor(actor, entry, fix)
	local inward = inwardOf(entry)
	local outside = flat(entry.Outside)
	appearAt(actor, face(outside, inward)) -- detras de la puerta cerrada
	local door = StoreService.YardDoorPart()
	if door and not StoreService.IsYardDoorOpen() then
		-- Golpea, cede un poco, y la abre de par en par
		for i = 1, 3 do
			Sounds.Play("PoundOne", door, {PlaybackSpeed = 1 - i * 0.05, Volume = 0.7 + i * 0.12})
			task.spawn(shake, door, 0.22, 0.1 + i * 0.07)
			MonsterNav.Hold(actor, face(outside, inward), if i == 3 then 0.55 else 0.4, {Push = 1})
		end
		Sounds.Play("DoorBurst", door)
		StoreService.SetYardDoor(true)
		task.delay(4, function()
			if not someoneInYard() then
				StoreService.SetYardDoor(false)
			end
		end)
	else
		Sounds.Play("DoorBurst", actor.Anchor(), {Volume = 0.6})
	end
	StoreService.Flicker(6)
	local landing = MonsterNav.Landing(entry)
	MonsterNav.Move(actor, face(outside, inward), face(landing, inward), 1.4, {From = {Crouch = 0.35}, To = {}})
	return landing, inward
end

function ENTER.Vent(actor, entry, fix)
	local land = flat(entry.Inside)
	if not MonsterNav.IsFree(land, 1.2) then
		land = MonsterNav.Landing(entry)
	end
	local ceiling = ceilingY(entry)
	local zone = storeFolder("Zones") and storeFolder("Zones"):FindFirstChild("Shop")
	local dir = if zone then flat(zone.Position - land) else Vector3.new(0, 0, -1)
	dir = if dir.Magnitude > 0.5 then dir.Unit else Vector3.new(0, 0, -1)
	-- De cabeza, con los brazos colgando: primero asoman las manos, luego la cabeza
	local function flipped(feetY)
		return face(land + Vector3.new(0, feetY, 0), -dir) * CFrame.Angles(math.pi, 0, 0)
	end
	local hidden, hanging = flipped(ceiling + HEIGHT + 3.2), flipped(ceiling + HEIGHT * 0.65)
	appearAt(actor, hidden, {Reach = 1})
	dropCover(entry.Model:FindFirstChild("Cover", true), fix, actor)
	StoreService.Flicker(8)
	-- Baja a jalones: se asoma, se detiene un instante y sigue
	local half = hidden:Lerp(hanging, 0.55)
	MonsterNav.Path(actor, hidden, {Reach = 1}, {
		{At = half, T = 0.8, Pose = {Reach = 1}, Still = true},
		{At = half * CFrame.new(0, 0.15, 0), T = 0.25, Pose = {Reach = 0.8}, Still = true},
		{At = hanging, T = 0.75, Pose = {Reach = 0.9}, Still = true},
	})
	Sounds.Play("Whisper", actor.Anchor())
	MonsterNav.Hold(actor, hanging, 0.6, {Reach = 0.8})
	-- Se suelta, gira en el aire, cae agachado, se hunde con el golpe y se levanta
	local standing = face(land, dir)
	MonsterNav.Path(actor, hanging, {Reach = 0.8}, {
		{At = standing, T = 0.55, Pose = {Crouch = 0.8, Air = 0.4}, Still = true, Fall = true},
	})
	Sounds.Play("HeavyStep", actor.Anchor(), {Volume = 0.9, PlaybackSpeed = 0.85})
	MonsterNav.Path(actor, standing, {Crouch = 0.8}, {
		{At = standing, T = 0.14, Pose = {Crouch = 1, Cower = 0.15}, Still = true},
		{At = standing, T = 0.25, Pose = {Crouch = 0.95}, Still = true},
		{At = standing, T = 0.65, Pose = actor.Stance or {}, Still = true},
	})
	return land, dir
end

function ENTER.FrontShutter(actor, entry, fix)
	local inward = inwardOf(entry)
	local side = Vector3.new(-inward.Z, 0, inward.X) * (if math.random() < 0.5 then 1 else -1)
	local outside = flat(entry.Outside)
	local from = actor.From -- ya venia parado afuera (detras del vecino)
	if not from then
		from = outside + side * 11
		appearAt(actor, face(from, -side))
	end
	local way = flat(outside - from)
	way = if way.Magnitude > 0.1 then way else inward
	MonsterNav.Move(actor, face(from, way), face(outside, way), math.clamp(way.Magnitude / 6, 0.4, 1.8), {Ease = "linear"})
	MonsterNav.Move(actor, face(outside, way), face(outside, inward), 0.3)
	openFront(fix, actor)
	MonsterNav.Hold(actor, face(outside, inward), 0.6)
	StoreService.Flicker(6)
	local landing = MonsterNav.Landing(entry)
	climbThrough(actor, outside, landing, holeOf(entry, outside + inward * 3), 3.2)
	return landing, inward
end

---------------------------------------------------------------------
-- Las salidas: el actor llega parado en el punto de adentro. Al terminar ya no se le ve.
---------------------------------------------------------------------
local EXIT = {}

-- Se acomoda en el punto exacto de salida sin dejar de caminar
local function approach(actor, pos, spot)
	local way = flat(spot - pos)
	if way.Magnitude < 0.35 then
		return
	end
	MonsterNav.Move(actor, face(pos, if actor.Heading then actor.Heading else way), face(spot, way), math.clamp(way.Magnitude / 7, 0.2, 0.8), {
		From = actor.Stance, To = actor.Stance,
	})
	actor.Heading = way.Unit
end

-- Giro corto y con peso antes de salir: primero voltea, luego se agacha para tomar impulso
local function brace(actor, pos, dir, pose, seconds)
	local stance = actor.Stance or {}
	local from = if actor.Heading then face(pos, actor.Heading) else face(pos, dir)
	MonsterNav.Move(actor, from, face(pos, dir), 0.28, {From = stance, To = stance})
	MonsterNav.Move(actor, face(pos, dir), face(pos, dir), seconds or 0.25, {From = stance, To = pose, Still = true})
end

function EXIT.SideWindow(actor, entry, fix, pos)
	local inward = inwardOf(entry)
	local side = windowSide(inward)
	local outside = flat(entry.Outside)
	local hole = holeOf(entry, outside + inward * 3.5)
	local sill = sillOf(entry)
	-- Se cuadra frente a la ventana (nunca la cruza en diagonal) y toma impulso
	local front = Vector3.new(hole.X, 0, hole.Z) + inward * 3
	front = Vector3.new(front.X, 0, flat(entry.Outside).Z)
	approach(actor, pos, front)
	brace(actor, front, -inward, {Crouch = 0.8, Reach = 0.3}, 0.22)
	local out = -inward
	task.delay(0.2, function()
		breakGlass(entry, out, fix, actor)
	end)
	-- Un solo envion: manos al marco, el cuerpo pasa encogido, cae afuera y sigue corriendo sin frenar
	local low = Vector3.new(0, sill, 0)
	local far = outside + side * 13
	MonsterNav.Path(actor, face(front, out), {Crouch = 0.8, Reach = 0.3}, {
		{At = face(hole + inward * 1.2 + low * 0.55, out), T = 0.26, Pose = {Crouch = 0.6, Reach = 0.7, StepL = 0.8}},
		{At = face(hole + low, out), T = 0.2, Pose = {Crawl = 0.8, Reach = 0.4}},
		{At = face(hole + out * 1.8 + low * 0.7, out), T = 0.2, Pose = {Crouch = 0.7, Air = 0.6}},
		{At = face(outside + out * 0.4, (out + side * 0.7).Unit), T = 0.28, Pose = {Crouch = 0.9}, Fall = true},
		{At = face(outside + side * 3.5 + out * 0.6, side), T = 0.35, Pose = {Crouch = 0.35}},
		{At = face(far, side), T = 0.75, Pose = {}},
	})
end

-- Sale al patio y se pierde en la esquina oscura del fondo
function EXIT.BackDoor(actor, entry, fix, pos)
	local out = -inwardOf(entry)
	local outside = flat(entry.Outside)
	local door = StoreService.YardDoorPart()
	local before = outside - out * 5.6
	approach(actor, pos, before)
	brace(actor, before, out, {Push = 0.9, Crouch = 0.2}, 0.3)
	local wasOpen = StoreService.IsYardDoorOpen()
	if door and not wasOpen then
		Sounds.Play("DoorBurst", door, {Volume = 0.8})
		StoreService.SetYardDoor(true)
	end
	local exit, hide = StoreService.Marker("YardExit"), StoreService.Marker("YardExitHide")
	local keys = {
		{At = face(outside - out * 2.4, out), T = 0.4, Pose = {Push = 0.5, Crouch = 0.3}},
		{At = face(outside + out * 0.5, out), T = 0.35, Pose = {Crouch = 0.15}},
	}
	local last = outside + out * 0.5
	for _, m in ipairs({exit, hide}) do
		if m then
			local at = flat(m.Position)
			local way = at - last
			if way.Magnitude > 0.5 then
				table.insert(keys, {At = face(at, way), T = math.clamp(way.Magnitude / 15, 0.25, 1.6), Pose = {}})
				last = at
			end
		end
	end
	if #keys == 2 then
		local side = Vector3.new(-out.Z, 0, out.X)
		table.insert(keys, {At = face(last + side * 14, side), T = 1, Pose = {}})
	end
	MonsterNav.Path(actor, face(before, out), {Push = 0.9, Crouch = 0.2}, keys)
	if door and not wasOpen then
		StoreService.SetYardDoor(false) -- la puerta se cierra sola con el viento
	end
end

function EXIT.Vent(actor, entry, fix, pos)
	local land = flat(entry.Inside)
	local ceiling = ceilingY(entry)
	local dir = flat(land - pos)
	dir = if dir.Magnitude > 0.1 then dir.Unit else Vector3.new(0, 0, 1)
	MonsterNav.Move(actor, face(pos, dir), face(land, dir), 0.3, {From = actor.Stance, To = actor.Stance})
	dropCover(entry.Model:FindFirstChild("Cover", true), fix, actor)
	-- Se agacha, salta a la boca del ducto y sube las piernas al final
	MonsterNav.Move(actor, face(land, dir), face(land, dir), 0.35, {From = actor.Stance, To = {Crouch = 1, Reach = 1}, Still = true})
	local hang = face(land + Vector3.new(0, ceiling - HEIGHT * 0.75, 0), dir)
	task.delay(0.45, function()
		Sounds.Play("VentRattle", actor.Anchor(), {Volume = 0.6})
	end)
	MonsterNav.Path(actor, face(land, dir), {Crouch = 1, Reach = 1}, {
		{At = hang, T = 0.45, Pose = {Reach = 1}, Still = true},
		{At = hang * CFrame.new(0, 0.5, 0), T = 0.25, Pose = {Reach = 1, Crouch = 0.3}, Still = true},
		{At = face(land + Vector3.new(0, ceiling + 2, 0), dir), T = 0.75, Pose = {Crawl = 0.8, Reach = 1}, Still = true},
	})
end

function EXIT.FrontShutter(actor, entry, fix, pos)
	local inward = inwardOf(entry)
	local side = Vector3.new(-inward.Z, 0, inward.X) * (if math.random() < 0.5 then 1 else -1)
	local outside = flat(entry.Outside)
	local front = Vector3.new(outside.X, 0, pos.Z)
	approach(actor, pos, front)
	brace(actor, front, -inward, {Push = 0.9}, 0.35)
	openFront(fix, actor)
	MonsterNav.Hold(actor, face(front, -inward), 0.55, {Push = 1}) -- que la cortina alcance a subir
	climbThrough(actor, front, outside, holeOf(entry, outside + inward * 3), 3.2)
	MonsterNav.Path(actor, face(outside, -inward), {}, {
		{At = face(outside + side * 2.5 - inward * 0.6, side), T = 0.4, Pose = {}},
		{At = face(outside + side * 15, side), T = 1.05, Pose = {}},
	})
end

-- Entra por esa entrada. Devuelve (pos plana, direccion) donde quedo parado. Sin entrada, aparece a oscuras.
function MonsterNav.Enter(actor, entry, fix)
	if not entry then
		local spot = StoreService.Marker("BagEntry") or StoreService.Marker("CustomerSpot")
		local pos = MonsterNav.OpenFloor(flat(spot.Position), MonsterNav.CanStand, {Radius = 14, Body = 1.6})
		MonsterNav.Dark()
		appearAt(actor, face(pos, Vector3.new(0, 0, 1)))
		return pos, Vector3.new(0, 0, 1)
	end
	claimed[entry.Key] = true
	local ok, pos, dir = pcall(ENTER[entry.Kind], actor, entry, fix)
	claimed[entry.Key] = nil
	if not ok then
		error(pos, 0)
	end
	return pos, dir
end

-- Camina por el camino hasta goal. o: {Pose (postura al caminar), Time (tope de segundos)}
-- Devuelve (pos, direccion, llego)
function MonsterNav.Walk(actor, from, facing, goal, speed, o)
	o = o or {}
	local nav = MonsterNav.new(MonsterNav.CanStand, {Ignore = {actor.Model}})
	local pos, goalFlat = flat(from), flat(goal)
	local heading = flat(facing)
	heading = if heading.Magnitude > 0.05 then heading.Unit else Vector3.new(0, 0, 1)
	local untilTime = os.clock() + (o.Time or 12)
	local arrived = false
	local nextStep = 0
	while os.clock() < untilTime do
		local dt = RunService.Heartbeat:Wait()
		local to = goalFlat - pos
		if o.Abort and o.Abort() then
			break
		end
		if to.Magnitude < (o.Reach or 1.8) then
			arrived = true
			break
		end
		local before = pos
		-- El ultimo tramo va directo: el punto de salida ya es piso libre
		local dir = if to.Magnitude < 3 then to.Unit else nav:Steer(pos, goalFlat, dt, {Moving = true, Repath = 0.8})
		pos = nav:Step(pos, dir * math.min(speed * dt, to.Magnitude))
		if dir.Magnitude > 0.05 then
			heading = turnToward(heading, dir, 9 * dt)
		end
		local speedNow = (pos - before).Magnitude / math.max(dt, 1 / 240)
		local st = if o.Pose then table.clone(o.Pose) else {}
		st.Time = os.clock()
		st.Speed = speedNow
		st.Walk = math.clamp(speedNow / 6, 0, 1)
		st.Agitation = 0.9
		actor.Pose(face(pos, heading), st)
		if speedNow > 1 and os.clock() >= nextStep then
			nextStep = os.clock() + math.clamp(3.6 / speedNow, 0.2, 0.6)
			Sounds.Play("HeavyStep", actor.Anchor(), {Volume = 0.45, PlaybackSpeed = 1 + math.random() * 0.2})
		end
	end
	nav:Destroy()
	return pos, heading, arrived
end

---------------------------------------------------------------------
-- El techo de la tienda: Carla salta del piso, lo cruza boca abajo y se deja caer
---------------------------------------------------------------------
local CEILING = 11.75

-- Pies en el techo, mirando hacia dir
local function hang(p, dir)
	local look = flat(dir).Unit
	local up = Vector3.new(0, -1, 0)
	return CFrame.fromMatrix(Vector3.new(p.X, CEILING, p.Z), look:Cross(up), up, -look)
end

-- Hay algo colgando del techo (ventiladores, tele, paredes de los cuartos) entre a y b?
function MonsterNav.CeilingClear(a, b)
	a, b = flat(a), flat(b)
	local way = b - a
	if way.Magnitude < 3 then
		return false
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = characters()
	local mid = (a + b) / 2 + Vector3.new(0, 9.9, 0)
	for _, part in ipairs(workspace:GetPartBoundsInBox(CFrame.lookAt(mid, mid + way), Vector3.new(5, 2.6, way.Magnitude + 4), params)) do
		if part.Transparency < 0.9 and part.Size.Magnitude > 1.2 and part.Name ~= "Lamp" and not hasHumanoid(part) then
			return false
		end
	end
	return true
end

-- Cruza de from a to por el techo. No se corta a la mitad (con la tienda cerrando va al doble). Devuelve donde quedo y hacia donde mira.
-- o: {Speed, Pause (segundos quieta a medio camino), OnTop() al llegar arriba}
function MonsterNav.CrossCeiling(actor, from, heading, to, o)
	o = o or {}
	from, to = flat(from), flat(to)
	local dir = (to - from).Unit
	local speed = o.Speed or 15
	local side = dir:Cross(Vector3.new(0, 1, 0))
	local up1, down1 = from + dir * 1.6, to - dir * 1.6
	-- Media vuelta de costado: de pie, de lado y boca abajo (dos giros de 90 grados; uno solo de 180 no sabe para donde ir)
	local rollUp = CFrame.fromMatrix(from + dir * 0.8 + Vector3.new(0, 6.5, 0), Vector3.new(0, -1, 0), side, -dir)
	local rollDown = CFrame.fromMatrix(to - dir * 0.8 + Vector3.new(0, 7, 0), Vector3.new(0, 1, 0), -side, -dir)
	MonsterNav.Path(actor, face(from, heading), {}, {
		{At = face(from, dir), T = 0.28, Pose = {Crouch = 1, Cower = 0.25}},
		{At = rollUp, T = 0.2, Pose = {Air = 1}, Still = true},
		{At = hang(up1, dir), T = 0.2, Pose = {Air = 0.4, Cling = 1}, Still = true},
	})
	Sounds.Play("SpiderSteps", actor.Anchor(), {Volume = 0.9, PlaybackSpeed = 1.2, Duration = 0.6})
	if o.OnTop then
		o.OnTop()
	end
	local mid = (up1 + down1) / 2
	local half = (mid - up1).Magnitude / speed
	local steps = Sounds.Loop("SpiderSteps", actor.Anchor(), {Volume = 0.85, PlaybackSpeed = 1.15})
	local clinging = {Cling = 1}
	if (o.Pause or 0) > 0 then
		MonsterNav.Move(actor, hang(up1, dir), hang(mid, dir), math.max(0.3, half * 1.2), {From = clinging, To = clinging})
		if steps then
			steps:Pause()
		end
		-- Se queda colgada, con la cabeza dando la vuelta
		MonsterNav.Hold(actor, hang(mid, dir), o.Pause, {Cling = 1, Tilt = 1, Nod = -0.3})
		if steps then
			steps:Resume()
		end
		MonsterNav.Move(actor, hang(mid, dir), hang(down1, dir), math.max(0.3, half * 1.2), {From = clinging, To = clinging})
	else
		MonsterNav.Move(actor, hang(up1, dir), hang(down1, dir), math.max(0.4, half * 2), {From = clinging, To = clinging})
	end
	if steps then
		steps:Destroy()
	end
	MonsterNav.Path(actor, hang(down1, dir), clinging, {
		{At = rollDown, T = 0.16, Pose = {Air = 1}, Still = true},
		{At = face(to, dir), T = 0.24, Pose = {Crouch = 0.9, Air = 0.3}, Still = true},
		{At = face(to, dir), T = 0.16, Pose = {Crouch = 0.3}},
	})
	Sounds.Play("HeavyStep", actor.Anchor(), {Volume = 0.9})
	return to, dir
end

---------------------------------------------------------------------
-- La cerca del patio: por ahi llegan y se van sin abrir ninguna puerta
---------------------------------------------------------------------
local FENCE_Z, FENCE_TOP = 37.3, 9.7
local CLIMB_X = {11.5, 14.5} -- tramos de cerca sin muebles delante

-- Cae dentro del patio en land mirando hacia dir. Empieza escondido detras de la cerca. Devuelve su CFrame final.
function MonsterNav.ClimbIn(actor, land, dir, o)
	o = o or {}
	local inward = Vector3.new(0, 0, -1)
	local behind = face(Vector3.new(land.X, -1.5, 41), inward)
	actor.Pose(behind, {Crouch = 0.9})
	actor.Show()
	if not o.Quiet then
		Sounds.Play("MetalKnock", actor.Anchor(), {Volume = 0.5, PlaybackSpeed = 0.7, Duration = 0.7})
	end
	MonsterNav.Path(actor, behind, {Crouch = 0.9}, {
		{At = face(Vector3.new(land.X, 4.5, 39.4), inward), T = 0.4, Pose = {Reach = 0.9, Air = 0.6}, Still = true},
		{At = face(Vector3.new(land.X, FENCE_TOP, FENCE_Z), inward), T = 0.5, Pose = {Crouch = 0.8, Air = 0.7}, Still = true},
		{At = face(flat(land), inward), T = 0.45, Pose = {Crouch = 0.7, Air = 0.5}, Still = true, Fall = true},
	})
	Sounds.Play("HeavyStep", actor.Anchor(), {Volume = if o.Quiet then 0.35 else 0.8})
	local goal = face(flat(land), dir)
	MonsterNav.Path(actor, face(flat(land), inward), {Crouch = 0.7}, {
		{At = face(flat(land), inward), T = 0.12, Pose = {Crouch = 1, Cower = 0.1}, Still = true},
		{At = goal, T = 0.4, Pose = {Crouch = 0.2}},
	})
	return goal
end

-- Se va por encima de la cerca desde donde este. speed 1 = normal
function MonsterNav.ClimbOut(actor, pos, facing, speed, pose)
	speed = speed or 1
	local outward = Vector3.new(0, 0, 1)
	pos = flat(pos)
	local x, heading = pos.X, facing
	if pos.Z < 33.2 then
		-- Lejos de la cerca: camina al tramo libre mas cercano
		local best = CLIMB_X[1]
		for _, c in ipairs(CLIMB_X) do
			if math.abs(c - pos.X) < math.abs(best - pos.X) then
				best = c
			end
		end
		pos, heading = MonsterNav.Walk(actor, pos, facing, Vector3.new(best, 0, 34.4), 11 * speed, {Time = 7, Reach = 1.2, Pose = pose})
		x = pos.X
	end
	local top = face(Vector3.new(x, FENCE_TOP, FENCE_Z), outward)
	MonsterNav.Path(actor, face(pos, heading), {Crouch = 0.3}, {
		{At = face(Vector3.new(x, 0, math.max(pos.Z, 34.6)), outward), T = 0.4 / speed, Pose = {Crouch = 0.9}},
		{At = top, T = 0.55 / speed, Pose = {Reach = 0.8, Air = 0.8, Crouch = 0.5}, Still = true},
		{At = face(Vector3.new(x, -3, 41.2), outward), T = 0.5 / speed, Pose = {Crouch = 0.9, Air = 0.4}, Still = true, Fall = true},
	})
	Sounds.Play("HeavyStep", actor.Anchor(), {Volume = 0.6})
end

-- Camina a la salida mas cercana y sale con su animacion. No se interrumpe: cuando devuelve, ya se puede borrar.
-- o: {Speed, Kinds (tipos de salida), Pose (postura al caminar)}
function MonsterNav.Leave(actor, pos, facing, fix, o)
	-- Si le cerraron la puerta del cuarto, la revienta para salir
	local region = StoreService.RegionOf(pos)
	if region == "Yard" then
		-- Se quedo afuera (le cerraron la puerta): se va por la cerca. Antes se desvanecia en un apagon
		MonsterNav.ClimbOut(actor, pos, facing, math.clamp((o.Speed or 12) / 12, 0.8, 1.6), o.Pose)
		return
	end
	if region and region ~= "Shop" and region ~= "Yard" and not StoreService.IsDoorOpen(region) then
		Sounds.Play("DoorBurst", actor.Anchor(), {Volume = 0.7})
		StoreService.OpenAllDoors()
		task.wait(0.35)
	end
	local entry = MonsterNav.NearestEntry(pos, o.Kinds)
	if not entry then
		MonsterNav.Dark()
		return
	end
	claimed[entry.Key] = true
	local ok, err = pcall(function()
		local goal = MonsterNav.Landing(entry)
		local at, heading, arrived = MonsterNav.Walk(actor, pos, facing, goal, o.Speed, {Pose = o.Pose})
		if arrived or (at - goal).Magnitude < 3 then
			actor.Heading = heading -- la salida empieza girando desde donde venia mirando
			EXIT[entry.Kind](actor, entry, fix, at)
		else
			-- Se atoro lejos de la salida: se va en un apagon
			MonsterNav.Dark()
		end
	end)
	claimed[entry.Key] = nil
	if not ok then
		error(err, 0)
	end
end

---------------------------------------------------------------------
-- Apariciones de lejos: sale de un escondite, se deja ver y vuelve por donde vino
---------------------------------------------------------------------
local function bodyPoints(p, pose)
	if pose and ((pose.Crawl or 0) > 0.5 or (pose.Crouch or 0) > 0.5) then
		return {p + Vector3.new(0, 1.5, 0), p + Vector3.new(0, 3.6, 0)}
	end
	return {p + Vector3.new(0, 3, 0), p + Vector3.new(0, 6, 0), p + Vector3.new(0, 8, 0)}
end

-- o: {From (escondite), Spot (donde se deja ver), Face (hacia donde mira), Keep(), Seen() -> bool, Hold (segundos),
--     HidePose (postura en el escondite), Pose (postura al dejarse ver), Speed, Further (mas lejos, por si aun lo ven),
--     OnArrive()}
-- Devuelve false si no pudo salir sin que lo vieran aparecer. El que llama borra el modelo.
function MonsterNav.Glimpse(actor, o)
	local ignore = {actor.Model}
	if not o.Keep() or MonsterNav.Watched(bodyPoints(o.From, o.HidePose), ignore) then
		return false
	end
	local hidePose, showPose = o.HidePose or {}, o.Pose or {}
	local way = flat(o.Spot - o.From)
	way = if way.Magnitude > 0.3 then way.Unit else flat(o.Face).Unit
	local seconds = math.max(0.9, flat(o.Spot - o.From).Magnitude / (o.Speed or 4))
	local spot = face(o.Spot, o.Face)
	appearAt(actor, face(o.From, way), hidePose)
	MonsterNav.Move(actor, face(o.From, way), face(o.Spot, way), seconds, {From = hidePose, To = showPose})
	MonsterNav.Move(actor, face(o.Spot, way), spot, 0.3, {From = showPose, To = showPose})
	if o.OnArrive then
		o.OnArrive()
	end
	local started, seen = os.clock(), 0
	while os.clock() - started < o.Hold and o.Keep() do
		local dt = RunService.Heartbeat:Wait()
		if o.Seen() then
			seen += dt
			if seen > 0.6 then
				break
			end
		else
			seen = math.max(0, seen - dt)
		end
		local st = table.clone(showPose)
		st.Time = os.clock()
		st.Agitation = 0.1
		actor.Pose(spot, st)
	end
	-- Se va por donde vino, mas rapido si lo vieron
	local back = face(o.From, -way)
	MonsterNav.Move(actor, spot, face(o.Spot, -way), 0.25, {From = showPose, To = showPose})
	MonsterNav.Move(actor, face(o.Spot, -way), back, seconds * (if seen > 0.6 then 0.55 else 0.8), {From = showPose, To = hidePose})
	if MonsterNav.Watched(bodyPoints(o.From, o.HidePose), ignore) then
		if o.Further then
			MonsterNav.Move(actor, back, face(o.Further, -way), math.max(0.6, (o.Further - o.From).Magnitude / 6), {From = hidePose, To = hidePose})
		end
		if not o.Further or MonsterNav.Watched(bodyPoints(o.Further, o.HidePose), ignore) then
			MonsterNav.Dark()
		end
	end
	return true
end

return MonsterNav
