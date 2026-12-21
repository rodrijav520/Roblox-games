-- MonsterNav (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > MonsterNav
-- Guia a los monstruos (The Hollow Man y The Smiler) por la tienda sin que se atoren.
-- Los monstruos se mueven por codigo (no por fisica), asi que este modulo les dice HACIA DONDE ir cada cuadro:
--   * PathfindingService (AgentRadius 2, altura 6, sin saltar ni trepar) con waypoints suavizados: se salta hasta
--     3 waypoints si hay linea libre (rayos a dos alturas y tres anchos), asi no hace zigzag en las esquinas.
--   * Se vuelve a calcular el camino cada ~1 s o cuando la meta se mueve, y de inmediato si choca.
--   * Esquiva paredes y muebles: si la direccion esta bloqueada prueba a los lados (se desliza, no se pega).
--   * Detector de atasco: sin avanzar 1.5 s -> camino nuevo; otros 1.5 s -> salta al siguiente waypoint;
--     otros 1.5 s -> camina al punto libre mas cercano (sin atravesar nada) y vuelve a empezar.
--   * Si Pathfinding no encuentra camino (por ejemplo el jugador esta sobre un mueble) camina directo, siempre
--     pasando por canStand (nunca atraviesa paredes ni puertas cerradas).
-- Nada va en coordenadas fijas: todo sale de lo que hay en el workspace.
--
-- Uso:
--   local nav = MonsterNav.new(canStand, {Ignore = {model}})
--   local dir = nav:Steer(pos, meta, dt, {Moving = true, Via = puntoDeRespaldo})   -- Vector3 plano unitario (o cero)
--   MonsterNav.OpenFloor(p, canStand) -> punto libre del piso mas cercano a p (para donde aterrizan las entradas)
--   MonsterNav.IsFree(p, radio)       -> true si no hay muebles, paredes ni colisiones invisibles en p

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")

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
function MonsterNav:Steer(pos, goal, dt, o)
	o = o or {}
	local now = os.clock()
	pos, goal = flat(pos), flat(goal)
	self.Goal = goal
	if (goal - pos).Magnitude < 0.05 then
		return Vector3.zero
	end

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
	if self.Dir then
		self.Dir = turnToward(self.Dir, dir.Unit, TURN_RATE * dt)
	else
		self.Dir = dir.Unit
	end
	return self.Dir
end

-- Esta quieto a proposito (mirado, retrocediendo, esperando): no cuenta como atasco
function MonsterNav:Idle(pos)
	self.StuckT = 0
	self.Stage = 0
	self.Ref = flat(pos)
end

-- Olvida el camino y el atasco (cuando cambia de objetivo o vuelve a aparecer)
function MonsterNav:Reset()
	self:_invalidate()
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

return MonsterNav
