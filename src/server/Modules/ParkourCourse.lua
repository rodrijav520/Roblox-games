-- ParkourCourse (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > ParkourCourse
-- Parkour navideno del lobby: dos carriles que se unen, una espiral alrededor de una torre y, desde arriba, una vuelta
-- por encima de toda la plaza que termina en un tobogan sobre el arbol. 7 checkpoints.
-- El servidor arma las piezas y lleva checkpoints, caidas y la meta. Lo que se mueve, gira o se hunde lo anima cada
-- cliente (LobbyController) a partir de atributos: no cuesta red. Validate() comprueba que no haya atajos ni saltos
-- imposibles; si se cambia una fila, correrla (en Studio corre sola al construir).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Metrics = require(script.Parent:WaitForChild("Metrics"))
local Badges = require(script.Parent:WaitForChild("Badges"))

local ParkourCourse = {}

local ORIGIN = Config.Lobby.Origin
-- La plaza necesita al menos 200x150; si Config es mas grande, el foso se corre con las esquinas
local HALF_X = math.max(Config.Lobby.Size and Config.Lobby.Size.X or 0, 200) / 2
local HALF_Z = math.max(Config.Lobby.Size and Config.Lobby.Size.Z or 0, 150) / 2

-- Foso en la esquina suroeste (coordenadas relativas al centro de la plaza). El piso se corta aqui.
local PIT = {X0 = -HALF_X + 3, Z0 = HALF_Z - 58, Depth = 6}
PIT.X1 = PIT.X0 + 72
PIT.Z1 = PIT.Z0 + 54
ParkourCourse.Pit = PIT

local TOWER = {X = 23.5, Z = 27, Height = 44}   -- centro de la espiral (coordenadas del foso)
local TOUR_FROM = 17            -- desde este paso el recorrido sale de la torre y cruza la plaza
local TOUR_Y = 20               -- fuera del foso, por encima de esta altura solo se puede estar en la vuelta
local FALL_Y = -1               -- por debajo de esta altura dentro del foso = caida (parado en el fondo se esta a ~-3)
local REWARD = 20               -- monedas por terminar, una vez por jugador y servidor
local THICK = 1.2
local BAR_TOP = 1.25            -- altura que gana quien se para sobre una barra giratoria
local WALL_TOP = 11

-- Una fila por plataforma. X, Z = centro desde la esquina del foso (el foso es 0..72, 0..54; la vuelta sale de ahi); Y = altura de la cara de arriba.
-- Stage = paso del recorrido (los dos carriles comparten paso). MX, MZ = vaiven; FX, FZ = empuje de la cinta;
-- Spin = giro (rad/s); Bar = barra. Drop = lo que baja el tobogan (empieza en Y por el oeste y baja hacia el este);
-- Flow = empuje cuesta abajo. Light = lleva luz propia.
local PLATFORMS = {
	{Id = "A1", Stage = 1, Lane = "A", Kind = "Gift", X = 68.5, Y = 1.5, Z = 19, SX = 6.5, SZ = 6.5},
	{Id = "B1", Stage = 1, Lane = "B", Kind = "Gift", X = 68.5, Y = 1.5, Z = 35, SX = 6.5, SZ = 6.5},
	{Id = "A2", Stage = 2, Lane = "A", Kind = "Snow", X = 55.3, Y = 3.5, Z = 19, SX = 7, SZ = 7},
	{Id = "B2", Stage = 2, Lane = "B", Kind = "Candy", X = 55.3, Y = 3.5, Z = 35, SX = 7, SZ = 7},
	{Id = "CP1", Stage = 3, Kind = "Check", Check = 1, X = 40.3, Y = 6, Z = 27, SX = 11, SZ = 11},
	{Id = "P04", Stage = 4, Kind = "Gift", X = 33.9, Y = 8, Z = 41.7, SX = 6.5, SZ = 6.5},
	{Id = "P05", Stage = 5, Kind = "Snow", X = 21.2, Y = 10, Z = 44.9, SX = 6.5, SZ = 6.5},
	{Id = "P06", Stage = 6, Kind = "Candy", X = 8.9, Y = 12.5, Z = 37.5, SX = 6, SZ = 6},
	{Id = "P07", Stage = 7, Kind = "Spinner", X = 5.9, Y = 14.5, Z = 23.2, SX = 10, SZ = 10, Bar = 1.3},
	{Id = "P08", Stage = 8, Kind = "Gift", X = 17.8, Y = 16.5, Z = 9.9, SX = 6, SZ = 6},
	{Id = "P09", Stage = 9, Kind = "Snow", X = 30.5, Y = 19, Z = 10.4, SX = 6, SZ = 6},
	{Id = "CP2", Stage = 10, Kind = "Check", Check = 2, X = 41.3, Y = 21, Z = 24.3, SX = 10, SZ = 10},
	{Id = "P11", Stage = 11, Kind = "Ice", X = 36.6, Y = 23, Z = 39.4, SX = 7, SZ = 7},
	{Id = "P12", Stage = 12, Kind = "Move", X = 23.5, Y = 24.5, Z = 45, SX = 6, SZ = 6, MX = 0, MZ = 3.5, Period = 4.6},
	{Id = "P13", Stage = 13, Kind = "Candy", X = 11.1, Y = 28, Z = 40.1, SX = 6, SZ = 6},
	{Id = "P14", Stage = 14, Kind = "Sink", X = 5.5, Y = 30, Z = 27.1, SX = 6, SZ = 6},
	{Id = "P15", Stage = 15, Kind = "Gift", X = 10.6, Y = 32.5, Z = 14.4, SX = 5.5, SZ = 5.5},
	{Id = "P16", Stage = 16, Kind = "Conveyor", X = 24.3, Y = 34, Z = 9, SX = 9, SZ = 9, FX = 1.7, FZ = -5.8},
	{Id = "CP3", Stage = 17, Kind = "Check", Check = 3, X = 40.3, Y = 36, Z = 20.4, SX = 10, SZ = 10},
	-- Desde aqui sale de la torre y da la vuelta por encima de toda la plaza: al norte, al este y de regreso al sur
	{Id = "P18", Stage = 18, Kind = "Wall", X = 49, Y = 37.5, Z = 2.9, SX = 11, SZ = 11, WallAxis = "X"},
	{Id = "P19", Stage = 19, Kind = "Ice", X = 46, Y = 39, Z = -12.6, SX = 6.5, SZ = 6.5},
	{Id = "P20", Stage = 20, Kind = "Move", X = 47, Y = 40, Z = -25.4, SX = 6, SZ = 6, MX = 3.5, MZ = 0, Period = 4.4},
	{Id = "P21", Stage = 21, Kind = "Beam", X = 45, Y = 41.5, Z = -38.2, SX = 11, SZ = 3.4, Spin = 0.7},
	{Id = "CP4", Stage = 22, Kind = "Check", Check = 4, X = 43, Y = 43, Z = -54, SX = 10, SZ = 10},
	{Id = "P23", Stage = 23, Kind = "Conveyor", X = 57, Y = 44.5, Z = -59, SX = 9, SZ = 9, FX = 1, FZ = 5},
	{Id = "P24", Stage = 24, Kind = "Gift", X = 71, Y = 46, Z = -57, SX = 5.5, SZ = 5.5},
	{Id = "P25", Stage = 25, Kind = "Sink", X = 83.6, Y = 47.5, Z = -62, SX = 6, SZ = 6},
	{Id = "P26", Stage = 26, Kind = "Ice", X = 96.4, Y = 49, Z = -60, SX = 6, SZ = 6},
	{Id = "P27", Stage = 27, Kind = "Move", X = 108.6, Y = 50, Z = -60, SX = 6, SZ = 6, MX = 0, MZ = 3.5, Period = 4.2},
	{Id = "CP5", Stage = 28, Kind = "Check", Check = 5, X = 123.2, Y = 51.5, Z = -60, SX = 10, SZ = 10},
	{Id = "P29", Stage = 29, Kind = "Spinner", X = 140.2, Y = 53, Z = -61, SX = 10, SZ = 10, Bar = 1.6},
	{Id = "P30", Stage = 30, Kind = "Snow", X = 155, Y = 55, Z = -58, SX = 5.5, SZ = 5.5},
	{Id = "P31", Stage = 31, Kind = "Candy", X = 167.6, Y = 57, Z = -53, SX = 6, SZ = 6},
	{Id = "P32", Stage = 32, Kind = "BigGift", X = 172, Y = 58.5, Z = -38.2, SX = 9.5, SZ = 9.5, Light = true},
	{Id = "P33", Stage = 33, Kind = "Sink", X = 170, Y = 60, Z = -23.4, SX = 6, SZ = 6},
	{Id = "P34", Stage = 34, Kind = "Beam", X = 172, Y = 61.5, Z = -10.6, SX = 11, SZ = 3.4, Spin = -0.8},
	{Id = "CP6", Stage = 35, Kind = "Check", Check = 6, X = 172, Y = 63, Z = 4.4, SX = 10, SZ = 10},
	{Id = "P36", Stage = 36, Kind = "Move", X = 171, Y = 64, Z = 18.4, SX = 5.5, SZ = 5.5, MX = 3.4, MZ = 0, Period = 3.8},
	-- Esquina sureste y regreso al oeste: troncos nevados y barquillas que se mecen
	{Id = "P37", Stage = 37, Kind = "Ginger", X = 170, Y = 65.5, Z = 31.4, SX = 7, SZ = 7, Light = true},
	{Id = "P38", Stage = 38, Kind = "Log", X = 152, Y = 67, Z = 35, SX = 16, SZ = 4},
	{Id = "P39", Stage = 39, Kind = "Log", X = 135.8, Y = 68.5, Z = 41, SX = 4, SZ = 15},
	{Id = "P40", Stage = 40, Kind = "Gondola", X = 124, Y = 70, Z = 45, SX = 7, SZ = 7, MX = 0, MZ = 3.5, Period = 5},
	{Id = "CP7", Stage = 41, Kind = "Check", Check = 7, X = 109, Y = 71.5, Z = 45, SX = 10, SZ = 10},
	{Id = "P42", Stage = 42, Kind = "BigGift", X = 93.5, Y = 73, Z = 46, SX = 8, SZ = 8},
	{Id = "P43", Stage = 43, Kind = "Gondola", X = 80.5, Y = 74.5, Z = 43, SX = 7, SZ = 7, MX = 3, MZ = 0, Period = 5.4},
	{Id = "P44", Stage = 44, Kind = "Ginger", X = 80, Y = 76, Z = 29.5, SX = 7, SZ = 7, Light = true},
	{Id = "P45", Stage = 45, Kind = "Log", X = 80, Y = 77.5, Z = 11.5, SX = 4, SZ = 16},
	{Id = "P46", Stage = 46, Kind = "Snow", X = 85, Y = 79, Z = -7, SX = 13, SZ = 8, Light = true},
	-- Tobogan por encima del arbol: se entra caminando y desemboca en la meta
	{Id = "P47", Stage = 47, Kind = "Slide", X = 113.8, Y = 79, Z = -7, SX = 44, SZ = 6, Drop = 18, Flow = 12},
	{Id = "FIN", Stage = 48, Kind = "Finish", X = 144.1, Y = 61, Z = -7, SX = 16, SZ = 12},
}
ParkourCourse.Platforms = PLATFORMS

local CHECKS = {}     -- [indice] = fila del checkpoint
local FINISH = nil
for _, d in ipairs(PLATFORMS) do
	if d.Check then
		CHECKS[d.Check] = d
	elseif d.Kind == "Finish" then
		FINISH = d
	end
end

-- Pared con ventanas: cruza la plataforma a lo ancho del camino
local function wallOf(d)
	local alongX = d.WallAxis == "X"
	return {Id = d.Id .. "Wall", X = d.X, Z = d.Z, SX = if alongX then d.SX else 0.8, SZ = if alongX then 0.8 else d.SZ,
		Top = d.Y + WALL_TOP}
end

---------------------------------------------------------------------
-- Validacion fisica (WalkSpeed 16, JumpPower 50, gravedad 196.2)
---------------------------------------------------------------------
local G, V, WALK = 196.2, 50, 16
local OVER = 2            -- pies que sobresalen: 1 stud al despegar y 1 al aterrizar
local MARGIN = 0.15
local STEP_UP = 8.5       -- subida maxima imaginable (salto de 6.4 mas un escalon, con margen)
local CHAR = 5.2
local APEX = V * V / (2 * G)
local ICE_SPEED = 13      -- sobre hielo no se llega a toda velocidad (supuesto: probar jugando)

local function reach(dy, speed)
	return speed * (V + math.sqrt(math.max(0, V * V - 2 * G * math.min(dy, APEX)))) / G + OVER
end
-- Salto obligatorio: con 15% de sobra. Atajo: se asume 15% mas de lo que se puede.
local function canJump(gap, dy, speed)
	return dy <= APEX * (1 - MARGIN) and gap <= reach(dy, speed) * (1 - MARGIN)
end
local function canCheat(gap, dy, speed)
	return dy <= STEP_UP and gap <= reach(dy, speed) * (1 + MARGIN)
end
-- Velocidad al despegar: el hielo frena el arranque; la cinta solo cuenta si estorba
local function takeoffSpeed(d, from, to)
	if d.Kind == "Ice" then
		return ICE_SPEED
	elseif d.Kind == "Conveyor" and (to - from).Magnitude > 0 then
		return WALK + math.min(0, Vector2.new(d.FX, d.FZ):Dot((to - from).Unit))
	end
	return WALK
end
-- Para buscar atajos se toma lo mas rapido posible (saltando a favor de la cinta)
local function topSpeed(d)
	return if d.Kind == "Conveyor" then WALK + Vector2.new(d.FX, d.FZ).Magnitude else WALK + (d.Flow or 0)
end
-- El tobogan se revisa en rebanadas, cada una a su altura. Solo se entra por la primera y se sale por la ultima
local SLICES = 8
local RAIL = 1.4          -- alto de las barandas: tambien se puede saltar desde ellas
local function slicesOf(d)
	local out = {}
	local w = d.SX / SLICES
	for i = 1, SLICES do
		local k = if i == 1 then 0 elseif i == SLICES then 1 else (i - 0.5) / SLICES
		table.insert(out, {Id = d.Id, Stage = d.Stage, Kind = d.Kind, Flow = d.Flow, Part = i,
			X = d.X - d.SX / 2 + (i - 0.5) * w, Y = d.Y - d.Drop * k, Z = d.Z, SX = w, SZ = d.SZ + 1.4})
	end
	return out
end

local function rect(cx, cz, sx, sz, ang)
	local c, s = math.cos(ang or 0), math.sin(ang or 0)
	local out = {}
	for i, k in ipairs({{-1, -1}, {1, -1}, {1, 1}, {-1, 1}}) do
		local x, z = k[1] * sx / 2, k[2] * sz / 2
		out[i] = Vector2.new(cx + x * c - z * s, cz + x * s + z * c)
	end
	return out
end

local function posesOf(d)
	if d.MX then
		local out = {}
		for i = 0, 8 do
			local k = -1 + i / 4
			table.insert(out, rect(d.X + d.MX * k, d.Z + d.MZ * k, d.SX, d.SZ))
		end
		return out
	elseif d.Spin then
		local out = {}
		for i = 0, 17 do
			table.insert(out, rect(d.X, d.Z, d.SX, d.SZ, i * math.pi / 18))
		end
		return out
	end
	return {rect(d.X, d.Z, d.SX, d.SZ)}
end

local function segPoint(p, a, b)
	local ab = b - a
	local len = ab:Dot(ab)
	return a + ab * math.clamp((p - a):Dot(ab) / (if len > 0 then len else 1), 0, 1)
end
local function side(p, q, r)
	return math.sign((q.X - p.X) * (r.Y - p.Y) - (q.Y - p.Y) * (r.X - p.X))
end
local function inside(p, poly)
	local sign = 0
	for i = 1, 4 do
		local s = side(poly[i], poly[i % 4 + 1], p)
		if s ~= 0 then
			if sign ~= 0 and s ~= sign then
				return false
			end
			sign = s
		end
	end
	return true
end
-- Distancia horizontal entre dos rectangulos y sus puntos mas cercanos
local function closest(P, Q)
	for _, p in ipairs(P) do
		if inside(p, Q) then
			return 0, p, p
		end
	end
	for _, q in ipairs(Q) do
		if inside(q, P) then
			return 0, q, q
		end
	end
	local best, ba, bb = math.huge, P[1], Q[1]
	for i = 1, 4 do
		local a, b = P[i], P[i % 4 + 1]
		for j = 1, 4 do
			local c, d = Q[j], Q[j % 4 + 1]
			if side(a, b, c) * side(a, b, d) < 0 and side(c, d, a) * side(c, d, b) < 0 then
				return 0, a, a
			end
		end
	end
	for _, p in ipairs(P) do
		for j = 1, 4 do
			local q = segPoint(p, Q[j], Q[j % 4 + 1])
			if (p - q).Magnitude < best then
				best, ba, bb = (p - q).Magnitude, p, q
			end
		end
	end
	for _, q in ipairs(Q) do
		for i = 1, 4 do
			local p = segPoint(q, P[i], P[i % 4 + 1])
			if (p - q).Magnitude < best then
				best, ba, bb = (p - q).Magnitude, p, q
			end
		end
	end
	return best, ba, bb
end
local function minGap(A, B)
	local m = math.huge
	for _, a in ipairs(A) do
		for _, b in ipairs(B) do
			m = math.min(m, (closest(a, b)))
		end
	end
	return m
end

-- Devuelve ok, problemas (lista de textos). Sin efectos: se puede llamar en cualquier momento.
function ParkourCourse.Validate()
	local problems, seen = {}, {}
	local function bad(text)
		if not seen[text] then
			seen[text] = true
			table.insert(problems, text)
		end
	end
	local list, walls = {}, {}
	for _, d in ipairs(PLATFORMS) do
		if d.Drop then
			for _, slice in ipairs(slicesOf(d)) do
				table.insert(list, {d = slice, poses = posesOf(slice), top = slice.Y + RAIL})
			end
			continue
		end
		table.insert(list, {d = d, poses = posesOf(d), top = d.Y + (if d.Kind == "Spinner" then BAR_TOP else 0)})
		if d.Kind == "Wall" then
			local w = wallOf(d)
			table.insert(walls, {d = {Id = w.Id, Y = w.Top}, poses = {rect(w.X, w.Z, w.SX, w.SZ)}, top = w.Top})
		end
	end
	local solids = table.clone(list)
	for _, w in ipairs(walls) do
		table.insert(solids, w)
	end

	-- Cada salto obligatorio se puede hacer y no hay nada en el camino
	for _, a in ipairs(list) do
		for _, b in ipairs(list) do
			if b.d.Stage ~= a.d.Stage + 1 or not (a.d.Lane == b.d.Lane or not a.d.Lane or not b.d.Lane) then
				continue
			end
			if (a.d.Part and a.d.Part < SLICES) or (b.d.Part and b.d.Part > 1) then
				continue
			end
			local dy = b.d.Y - a.d.Y
			local total, good, best, from, to = 0, 0, math.huge, nil, nil
			for _, pa in ipairs(a.poses) do
				for _, pb in ipairs(b.poses) do
					local gap, p, q = closest(pa, pb)
					total += 1
					if canJump(gap, dy, takeoffSpeed(a.d, p, q)) then
						good += 1
					end
					if gap < best then
						best, from, to = gap, p, q
					end
				end
			end
			local moving = #a.poses > 1 or #b.poses > 1
			if good / total < (if moving then 0.3 else 1) then
				bad(`imposible {a.d.Id}->{b.d.Id} (hueco {string.format("%.1f", best)}, sube {dy})`)
			end
			local delta = to - from
			local len = delta.Magnitude
			local dir = if len > 0 then delta / len else Vector2.zero
			for s = -1, len + 1, 0.5 do
				local pt = from + dir * s
				for _, k in ipairs(solids) do
					if k == a or k == b then
						continue
					end
					if k.d.Y - THICK < a.d.Y + APEX + CHAR and k.d.Y > math.min(a.d.Y, b.d.Y) + 0.3 then
						for _, pose in ipairs(k.poses) do
							if inside(pt, pose) then
								bad(`cabeza {a.d.Id}->{b.d.Id} contra {k.d.Id}`)
								break
							end
						end
					end
				end
			end
		end
	end

	for _, a in ipairs(list) do
		-- Saltar parado en cualquier punto sin pegar con la de arriba
		for _, k in ipairs(list) do
			local bottom = k.d.Y - THICK
			if k ~= a and k.d.Id ~= a.d.Id and bottom > a.d.Y - 0.5 and bottom < a.d.Y + APEX + CHAR and minGap(a.poses, k.poses) < 1 then
				bad(`techo bajo: {k.d.Id} sobre {a.d.Id}`)
			end
		end
		-- Atajo desde el suelo (afuera del foso)
		if a.d.Stage >= 2 then
			local d = math.huge
			for _, pose in ipairs(a.poses) do
				for _, p in ipairs(pose) do
					d = math.min(d, p.X, p.Y, PIT.X1 - PIT.X0 - p.X, PIT.Z1 - PIT.Z0 - p.Y)
				end
			end
			if canCheat(math.max(0, d), a.d.Y, WALK) then
				bad(`atajo suelo->{a.d.Id}`)
			end
		end
		-- Atajo entre plataformas (saltarse un paso o un nivel)
		for _, b in ipairs(list) do
			if b.d.Stage >= a.d.Stage + 2 and canCheat(minGap(a.poses, b.poses), b.d.Y - a.top, topSpeed(a.d)) then
				bad(`atajo {a.d.Id}->{b.d.Id}`)
			end
		end
	end
	-- Las paredes tampoco sirven de puente
	for _, w in ipairs(walls) do
		for _, a in ipairs(list) do
			if canCheat(minGap(a.poses, w.poses), w.top - a.top, topSpeed(a.d)) then
				for _, b in ipairs(list) do
					if b.d.Stage >= a.d.Stage + 2 and canCheat(minGap(w.poses, b.poses), b.d.Y - w.top, WALK) then
						bad(`atajo {a.d.Id}->{w.d.Id}->{b.d.Id}`)
					end
				end
			end
		end
	end
	return #problems == 0, problems
end

---------------------------------------------------------------------
-- Construccion. kit = ayudantes de LobbyService: part, disc, ball, label, signPart, lightAt
---------------------------------------------------------------------
local SNOW = Color3.fromRGB(234, 240, 249)
local RED = Color3.fromRGB(200, 40, 48)
local WHITE = Color3.fromRGB(240, 240, 240)
local GOLD = Color3.fromRGB(255, 214, 110)
local GIFT_PAIRS = {
	{Color3.fromRGB(190, 40, 48), Color3.fromRGB(240, 220, 130)},
	{Color3.fromRGB(34, 110, 62), WHITE},
	{Color3.fromRGB(50, 90, 180), Color3.fromRGB(240, 220, 130)},
	{Color3.fromRGB(150, 70, 170), WHITE},
}

local kit = nil
local finishPart = nil

local function world(x, y, z)
	return ORIGIN + Vector3.new(PIT.X0 + x, y, PIT.Z0 + z)
end

local function topGui(p)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0.3
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.Parent = p
	return sg
end

local function stripe(sg, color, size, position)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.Size = size
	f.Position = position
	f.Parent = sg
	return f
end

-- Marco dibujado arriba (para las piezas que se mueven o se hunden: son una sola pieza)
local function border(sg, color, width)
	for _, k in ipairs({
		{UDim2.new(1, 0, width, 0), UDim2.new()},
		{UDim2.new(1, 0, width, 0), UDim2.new(0, 0, 1 - width, 0)},
		{UDim2.new(width, 0, 1, 0), UDim2.new()},
		{UDim2.new(width, 0, 1, 0), UDim2.new(1 - width, 0, 0, 0)},
	}) do
		stripe(sg, color, k[1], k[2])
	end
end

-- Franjas de neon en el borde de arriba
local function edges(m, d, color, material)
	local props = {Material = material or Enum.Material.Neon, CastShadow = false}
	local hx, hz = d.SX / 2 - 0.2, d.SZ / 2 - 0.2
	for _, s in ipairs({-1, 1}) do
		kit.part(m, "Edge", Vector3.new(d.SX - 0.4, 0.12, 0.22), CFrame.new(world(d.X, d.Y + 0.02, d.Z + s * hz)), color, props)
		kit.part(m, "Edge", Vector3.new(0.22, 0.12, d.SZ - 0.9), CFrame.new(world(d.X + s * hx, d.Y + 0.02, d.Z)), color, props)
	end
end

local function candyPole(m, pos, height)
	local n = math.max(4, math.floor(height / 1.2))
	for i = 1, n do
		kit.disc(m, "Pole", 0.35, height / n, CFrame.new(pos + Vector3.new(0, (i - 0.5) * height / n, 0)),
			if i % 2 == 0 then WHITE else RED, {Material = Enum.Material.Plaster})
	end
	kit.ball(m, "PoleTop", 0.9, CFrame.new(pos + Vector3.new(0, height + 0.2, 0)), GOLD, {Material = Enum.Material.Neon})
end

local function beamBetween(m, from, to, thickness, color)
	kit.part(m, "Strut", Vector3.new(thickness, thickness, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to), color,
		{Material = Enum.Material.Wood, CastShadow = false})
end

local function buildWall(m, d)
	local alongX = d.WallAxis == "X"
	local length = if alongX then d.SX else d.SZ
	local center = CFrame.new(world(d.X, d.Y, d.Z)) * CFrame.Angles(0, if alongX then 0 else math.pi / 2, 0)
	local brick = Color3.fromRGB(126, 66, 56)
	local solid = {Material = Enum.Material.Brick, Solid = true}
	local function piece(name, x, y, w, h)
		kit.part(m, name, Vector3.new(w, h, 0.8), center * CFrame.new(x, y + h / 2, 0), brick, solid)
	end
	-- Antepecho, dos ventanas de 3.5, tres pilares y el dintel
	piece("Sill", 0, 0, length, 1.5)
	piece("PostC", 0, 1.5, 2.5, 8)
	for _, s in ipairs({-1, 1}) do
		piece("PostE", s * (length / 2 - 0.375), 1.5, 0.75, 8)
		local wx = s * (length / 2 - 2.5)
		kit.part(m, "Trim", Vector3.new(3.7, 0.25, 1.1), center * CFrame.new(wx, 1.55, 0), GOLD, {Material = Enum.Material.Wood})
		kit.part(m, "Trim", Vector3.new(3.7, 0.25, 1.1), center * CFrame.new(wx, 9.45, 0), GOLD, {Material = Enum.Material.Wood})
	end
	piece("Lintel", 0, 9.5, length, WALL_TOP - 9.5)
	kit.part(m, "WallSnow", Vector3.new(length + 0.3, 0.35, 1.2), center * CFrame.new(0, WALL_TOP + 0.15, 0), SNOW, {Material = Enum.Material.Snow})
end

-- Tronco con nieve encima: se camina sobre la nieve (plana y ancha); la corteza redonda es adorno
local function buildLog(m, d)
	local alongX = d.SX > d.SZ
	local length = math.max(d.SX, d.SZ)
	local bark = Color3.fromRGB(98, 68, 46)
	local wood = {Material = Enum.Material.Wood}
	-- El eje del cilindro (Y local) se acuesta a lo largo del tronco
	local lie = if alongX then CFrame.Angles(0, 0, math.pi / 2) else CFrame.Angles(math.pi / 2, 0, 0)
	local center = CFrame.new(world(d.X, d.Y - 2.5, d.Z)) * lie
	kit.disc(m, "LogBark", 2.3, length, center, bark, wood)
	kit.disc(m, "LogRing", 1.95, length + 0.12, center, Color3.fromRGB(206, 164, 112), wood)
	kit.disc(m, "LogRing", 1.2, length + 0.2, center, Color3.fromRGB(168, 120, 76), wood)
	kit.disc(m, "LogRing", 0.5, length + 0.28, center, Color3.fromRGB(206, 164, 112), wood)
	for _, s in ipairs({-1, 1}) do
		-- Un munon de rama por lado, con su copete de nieve
		local along, across = s * length * 0.27, s * 2.4
		local at = if alongX then world(d.X + along, d.Y - 2.1, d.Z + across) else world(d.X + across, d.Y - 2.1, d.Z + along)
		local out = if alongX then CFrame.Angles(math.pi / 2, 0, 0) else CFrame.Angles(0, 0, math.pi / 2)
		kit.disc(m, "LogStub", 0.5, 1.6, CFrame.new(at) * out, bark, wood)
		kit.ball(m, "LogSnow", 1.3, CFrame.new(at + Vector3.new(0, 0.4, 0)), SNOW, {Material = Enum.Material.Snow})
	end
end

-- Regalo gigante: la caja completa cuelga debajo de la tapa; el mono va en una esquina para no estorbar
local function buildBigGift(m, d, c)
	local tall = 5.5
	local fabric = {Material = Enum.Material.Fabric}
	local body = CFrame.new(world(d.X, d.Y - THICK - tall / 2, d.Z))
	local w, l = d.SX - 0.7, d.SZ - 0.7
	kit.part(m, "GiftBody", Vector3.new(w, tall, l), body, c[1]:Lerp(Color3.new(), 0.18), fabric)
	kit.part(m, "GiftBand", Vector3.new(1.3, tall, l + 0.14), body, c[2], fabric)
	kit.part(m, "GiftBand", Vector3.new(w + 0.14, tall, 1.3), body, c[2], fabric)
	local lid = CFrame.new(world(d.X, d.Y - THICK / 2, d.Z))
	kit.part(m, "GiftBand", Vector3.new(1.3, THICK + 0.1, d.SZ + 0.1), lid, c[2], fabric)
	kit.part(m, "GiftBand", Vector3.new(d.SX + 0.1, THICK + 0.16, 1.3), lid, c[2], fabric)
	local bow = CFrame.new(world(d.X + d.SX / 2 - 0.9, d.Y + 0.5, d.Z + d.SZ / 2 - 0.9)) * CFrame.Angles(0, math.rad(45), 0)
	for _, s in ipairs({-1, 1}) do
		kit.part(m, "GiftLoop", Vector3.new(1.7, 0.3, 1), bow * CFrame.new(s * 0.8, 0.15, 0) * CFrame.Angles(0, 0, s * math.rad(32)), c[2], fabric)
	end
	kit.ball(m, "GiftKnot", 0.8, bow, c[2], fabric)
end

-- Barquilla colgada de una esfera navidena. Todas las piezas se mecen juntas, cada una con su propio atributo
local function buildGondola(m, d, sway)
	local rope = Color3.fromRGB(150, 118, 78)
	local ballY = 14.5
	for _, sx in ipairs({-1, 1}) do
		for _, sz in ipairs({-1, 1}) do
			local from = world(d.X + sx * (d.SX / 2 - 0.3), d.Y, d.Z + sz * (d.SZ / 2 - 0.3))
			local to = world(d.X + sx * 0.7, d.Y + ballY - 2.6, d.Z + sz * 0.7)
			sway(kit.part(m, "GondolaRope", Vector3.new(0.2, 0.2, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to), rope,
				{Material = Enum.Material.Fabric, CastShadow = false}))
		end
	end
	local at = CFrame.new(world(d.X, d.Y + ballY, d.Z))
	sway(kit.ball(m, "GondolaBauble", 6, at, RED, {Material = Enum.Material.Foil}))
	sway(kit.disc(m, "GondolaBand", 3.08, 0.7, at, GOLD, {Material = Enum.Material.Foil, CastShadow = false}))
	sway(kit.disc(m, "GondolaCap", 0.8, 0.9, at * CFrame.new(0, 3.2, 0), GOLD, {Material = Enum.Material.Metal}))
end

-- Tobogan de hielo: una sola pista inclinada con empuje cuesta abajo y barandas de caramelo a los lados
local function buildSlide(m, d)
	local from = world(d.X - d.SX / 2, d.Y, d.Z)
	local to = world(d.X + d.SX / 2, d.Y - d.Drop, d.Z)
	local length = (to - from).Magnitude
	local mid = CFrame.lookAt((from + to) / 2, to)   -- centro de la cara de arriba, mirando cuesta abajo
	local track = kit.part(m, d.Id, Vector3.new(d.SZ, THICK, length), mid * CFrame.new(0, -THICK / 2, 0), Color3.fromRGB(160, 212, 246),
		{Material = Enum.Material.Ice, Solid = true})
	track:SetAttribute("PkId", d.Id)
	local flow = mid.LookVector * d.Flow
	track.AssemblyLinearVelocity = flow
	track:SetAttribute("Flow", flow)
	kit.part(m, "SlidePlank", Vector3.new(d.SZ - 0.8, 0.8, length - 0.6), mid * CFrame.new(0, -THICK - 0.4, 0), Color3.fromRGB(104, 70, 46),
		{Material = Enum.Material.WoodPlanks})
	-- Dos piezas largas chocan; las franjas rojas son adorno (asi no hay uniones donde atorarse)
	local bands = 9
	for _, s in ipairs({-1, 1}) do
		local rail = mid * CFrame.new(s * (d.SZ / 2 + 0.35), RAIL / 2 - 0.4, 0)
		kit.part(m, "SlideRail", Vector3.new(0.7, RAIL + 0.8, length), rail, WHITE, {Material = Enum.Material.Plaster, Solid = true})
		for i = 1, bands do
			kit.part(m, "SlideBand", Vector3.new(0.8, RAIL + 0.9, length / bands / 2), rail * CFrame.new(0, 0, length * ((i - 0.5) / bands - 0.5)), RED,
				{Material = Enum.Material.Plaster, CastShadow = false})
		end
		candyPole(m, from + Vector3.new(0.6, 0, s * (d.SZ / 2 + 0.35)), 6)
	end
	for i = 0, 3 do
		local arrow = mid * CFrame.new(0, 0.02, length * (0.36 - i * 0.24))
		for _, s in ipairs({-1, 1}) do
			kit.part(m, "Chevron", Vector3.new(2.2, 0.12, 0.45), arrow * CFrame.new(s * 0.8, 0, 0) * CFrame.Angles(0, -s * math.rad(35), 0),
				GOLD, {Material = Enum.Material.Neon, CastShadow = false})
		end
	end
	kit.lightAt(m, "SlideLight", mid.Position + Vector3.new(0, 8, 0), Color3.fromRGB(190, 220, 255), 34, 1.4, false)
end

local function buildPlatform(m, d, index)
	if d.Kind == "Slide" then
		buildSlide(m, d)
		return
	end
	local cf = CFrame.new(world(d.X, d.Y - THICK / 2, d.Z))
	local size = Vector3.new(d.SX, THICK, d.SZ)
	local kind = d.Kind
	local function main(color, material, props)
		props = props or {}
		props.Solid = true
		props.Material = material or Enum.Material.SmoothPlastic
		local p = kit.part(m, d.Id, size, cf, color, props)
		p:SetAttribute("PkId", d.Id)
		return p
	end

	if kind == "Gift" then
		local c = GIFT_PAIRS[index % #GIFT_PAIRS + 1]
		main(c[1], Enum.Material.Fabric)
		kit.part(m, "Ribbon", Vector3.new(d.SX + 0.1, THICK + 0.1, 0.9), cf, c[2], {Material = Enum.Material.Fabric, CastShadow = false})
		kit.part(m, "Ribbon", Vector3.new(0.9, THICK + 0.1, d.SZ + 0.1), cf, c[2], {Material = Enum.Material.Fabric, CastShadow = false})
		kit.part(m, "Lid", Vector3.new(d.SX + 0.35, 0.35, d.SZ + 0.35), cf * CFrame.new(0, 0.2, 0), c[1]:Lerp(Color3.new(), 0.25), {Material = Enum.Material.Fabric, CastShadow = false})
	elseif kind == "Snow" or kind == "Spinner" then
		main(SNOW, Enum.Material.Snow)
		kit.part(m, "Plank", Vector3.new(d.SX - 0.6, 0.7, d.SZ - 0.6), cf * CFrame.new(0, -0.9, 0), Color3.fromRGB(104, 70, 46), {Material = Enum.Material.WoodPlanks})
		edges(m, d, Color3.fromRGB(120, 210, 255))
	elseif kind == "Ice" then
		main(Color3.fromRGB(160, 212, 246), Enum.Material.Ice, {Transparency = 0.12})
		for _, s in ipairs({-1, 1}) do
			kit.part(m, "Icicle", Vector3.new(0.45, 1.6, 0.45), cf * CFrame.new(s * d.SX * 0.32, -1.3, s * d.SZ * 0.2), Color3.fromRGB(190, 230, 255),
				{Material = Enum.Material.Ice, Transparency = 0.25})
		end
		edges(m, d, Color3.fromRGB(225, 245, 255))
	elseif kind == "Candy" then
		main(WHITE, Enum.Material.Plaster)
		for i = -1, 1 do
			kit.part(m, "Stripe", Vector3.new(d.SX / 6, THICK + 0.1, d.SZ + 0.1), cf * CFrame.new(i * d.SX / 3, 0, 0), RED, {Material = Enum.Material.Plaster, CastShadow = false})
		end
	elseif kind == "Move" then
		local p = main(Color3.fromRGB(58, 108, 196), Enum.Material.Metal)
		local sg = topGui(p)
		border(sg, WHITE, 0.07)
		stripe(sg, GOLD, UDim2.new(0.3, 0, 0.3, 0), UDim2.new(0.35, 0, 0.35, 0))
		p:SetAttribute("Motion", "Move")
		p:SetAttribute("Base", cf)
		p:SetAttribute("Amp", Vector3.new(d.MX, 0, d.MZ))
		p:SetAttribute("Period", d.Period)
	elseif kind == "Gondola" then
		local function sway(p)
			p:SetAttribute("Motion", "Move")
			p:SetAttribute("Base", p.CFrame)
			p:SetAttribute("Amp", Vector3.new(d.MX, 0, d.MZ))
			p:SetAttribute("Period", d.Period)
		end
		local p = main(Color3.fromRGB(156, 106, 64), Enum.Material.WoodPlanks)
		border(topGui(p), Color3.fromRGB(36, 120, 66), 0.09)
		sway(p)
		buildGondola(m, d, sway)
	elseif kind == "Log" then
		main(SNOW, Enum.Material.Snow)
		edges(m, d, Color3.fromRGB(255, 200, 120))
		buildLog(m, d)
	elseif kind == "BigGift" then
		local c = GIFT_PAIRS[index % #GIFT_PAIRS + 1]
		main(c[1], Enum.Material.Fabric)
		buildBigGift(m, d, c)
	elseif kind == "Ginger" then
		-- Galleta de jengibre con glaseado y gomitas en las esquinas
		main(Color3.fromRGB(176, 112, 62), Enum.Material.Sandstone)
		edges(m, {X = d.X, Y = d.Y, Z = d.Z, SX = d.SX - 0.5, SZ = d.SZ - 0.5}, WHITE, Enum.Material.Plaster)
		kit.part(m, "Crust", Vector3.new(d.SX - 0.8, 0.5, d.SZ - 0.8), cf * CFrame.new(0, -0.8, 0), Color3.fromRGB(128, 76, 40), {Material = Enum.Material.Sandstone})
		for i, k in ipairs({{-1, -1}, {1, -1}, {1, 1}, {-1, 1}}) do
			local gum = GIFT_PAIRS[i][1]
			kit.ball(m, "Gumdrop", 1.1, CFrame.new(world(d.X + k[1] * (d.SX / 2 - 0.8), d.Y + 0.15, d.Z + k[2] * (d.SZ / 2 - 0.8))), gum,
				{Material = Enum.Material.Salt})
		end
	elseif kind == "Sink" then
		local p = main(Color3.fromRGB(140, 96, 58), Enum.Material.WoodPlanks)
		local sg = topGui(p)
		border(sg, Color3.fromRGB(255, 150, 40), 0.09)
		kit.label(sg, {Text = "!", TextColor3 = Color3.fromRGB(255, 190, 70), Font = Enum.Font.GothamBlack,
			Size = UDim2.new(0.6, 0, 0.6, 0), Position = UDim2.new(0.2, 0, 0.2, 0)})
		p:SetAttribute("Sink", true)
		p:SetAttribute("Base", cf)
	elseif kind == "Conveyor" then
		local p = main(Color3.fromRGB(46, 54, 78), Enum.Material.DiamondPlate)
		-- Empuja de lado al camino, hacia afuera de la torre
		local flow = Vector3.new(d.FX, 0, d.FZ)
		local out = flow.Unit
		p.AssemblyLinearVelocity = flow
		p:SetAttribute("Flow", flow)
		local turn = CFrame.lookAt(Vector3.zero, out)
		for i = -1, 1 do
			local at = CFrame.new(world(d.X, d.Y + 0.02, d.Z) + out * i * 2.6) * turn
			for _, s in ipairs({-1, 1}) do
				kit.part(m, "Chevron", Vector3.new(2.2, 0.12, 0.45), at * CFrame.new(s * 0.8, 0, 0) * CFrame.Angles(0, -s * math.rad(35), 0),
					GOLD, {Material = Enum.Material.Neon, CastShadow = false})
			end
		end
	elseif kind == "Wall" then
		main(Color3.fromRGB(120, 116, 118), Enum.Material.Cobblestone)
		edges(m, d, Color3.fromRGB(255, 190, 90))
		buildWall(m, d)
	elseif kind == "Beam" then
		local p = main(WHITE, Enum.Material.Plaster)
		local sg = topGui(p)
		for i = 0, 4 do
			stripe(sg, RED, UDim2.new(0.1, 0, 1, 0), UDim2.new(0.05 + i * 0.2, 0, 0, 0))
		end
		p:SetAttribute("Motion", "Spin")
		p:SetAttribute("Base", cf)
		p:SetAttribute("Spin", d.Spin)
		kit.disc(m, "Axle", 0.9, 1.6, cf * CFrame.new(0, -1.4, 0), GOLD, {Material = Enum.Material.Metal})
	elseif kind == "Check" then
		local p = main(Color3.fromRGB(28, 96, 58), Enum.Material.Fabric)
		edges(m, d, GOLD)
		local sg = topGui(p)
		kit.label(sg, {Text = "CHECKPOINT", TextColor3 = Color3.fromRGB(255, 244, 200), Font = Enum.Font.GothamBlack,
			Size = UDim2.new(0.8, 0, 0.22, 0), Position = UDim2.new(0.1, 0, 0.39, 0)})
		local corner = world(d.X - d.SX / 2 + 0.5, d.Y, d.Z - d.SZ / 2 + 0.5)
		kit.disc(m, "FlagPole", 0.18, 5, CFrame.new(corner + Vector3.new(0, 2.5, 0)), WHITE, {Material = Enum.Material.Metal})
		kit.part(m, "Flag", Vector3.new(2.2, 1.3, 0.15), CFrame.new(corner + Vector3.new(1.2, 4.2, 0)), RED, {Material = Enum.Material.Fabric})
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(150, 255, 170)
		l.Range = 10
		l.Brightness = 0.8
		l.Shadows = false
		l.Parent = p
	elseif kind == "Finish" then
		local p = main(Color3.fromRGB(226, 184, 70), Enum.Material.Metal)
		finishPart = p
		edges(m, d, Color3.new(1, 1, 1))
		kit.label(topGui(p), {Text = "FINISH", TextColor3 = Color3.fromRGB(120, 24, 28), Font = Enum.Font.GothamBlack,
			Size = UDim2.new(0.8, 0, 0.26, 0), Position = UDim2.new(0.1, 0, 0.37, 0)})
		for t = 0, 2 do
			kit.disc(m, "FinishTree", 1.7 - t * 0.5, 1.2, CFrame.new(world(d.X - 3.8, d.Y + 0.6 + t * 0.9, d.Z + 3.8)), Color3.fromRGB(26, 96, 50), {Material = Enum.Material.Grass})
		end
		kit.ball(m, "FinishStar", 0.8, CFrame.new(world(d.X - 3.8, d.Y + 3.4, d.Z + 3.8)), GOLD, {Material = Enum.Material.Neon})
		kit.ball(m, "Bell", 1.4, CFrame.new(world(d.X + 3.6, d.Y + 1.7, d.Z + 3.6)), Color3.fromRGB(240, 200, 80), {Material = Enum.Material.Metal})
		-- Banco de nieve al fondo: frena a quien llega con vuelo del tobogan
		local bank = world(d.X + d.SX / 2 - 1.1, d.Y, d.Z)
		kit.part(m, "SnowBank", Vector3.new(2.2, 6, d.SZ), CFrame.new(bank + Vector3.new(0, 3, 0)), SNOW, {Material = Enum.Material.Snow, Solid = true})
		for i = -2, 2 do
			kit.ball(m, "SnowPile", 3.2 + (i % 2) * 0.7, CFrame.new(bank + Vector3.new(-0.4, if i % 2 == 0 then 0.6 else 5.6, i * d.SZ / 5)), SNOW,
				{Material = Enum.Material.Snow})
		end
		local l = Instance.new("PointLight")
		l.Color = GOLD
		l.Range = 16
		l.Brightness = 1.2
		l.Shadows = false
		l.Parent = p
	end

	-- La barra la gira cada cliente; la copia del servidor se queda quieta
	if d.Bar then
		local base = CFrame.new(world(d.X, d.Y + 0.7, d.Z))
		local bar = kit.part(m, "SpinnerBar", Vector3.new(d.SX - 0.6, 1.1, 1.1), base, RED, {Material = Enum.Material.Plaster, Solid = true})
		local sg = topGui(bar)
		for i = 0, 4 do
			stripe(sg, WHITE, UDim2.new(0.1, 0, 1, 0), UDim2.new(0.1 + i * 0.2, 0, 0, 0))
		end
		bar:SetAttribute("Motion", "Bar")
		bar:SetAttribute("Base", base)
		bar:SetAttribute("Spin", d.Bar)
		kit.disc(m, "SpinnerHub", 1, 1.5, CFrame.new(world(d.X, d.Y + 0.75, d.Z)), GOLD, {Material = Enum.Material.Neon})
	end
end

local function buildPit(m)
	local w, h = PIT.X1 - PIT.X0, PIT.Z1 - PIT.Z0
	local cx, cz, cy = (PIT.X0 + PIT.X1) / 2, (PIT.Z0 + PIT.Z1) / 2, -PIT.Depth / 2
	local wall = Color3.fromRGB(196, 210, 232)
	local snow = {Material = Enum.Material.Snow, Solid = true}
	local function at(x, y, z)
		return CFrame.new(ORIGIN + Vector3.new(x, y, z))
	end
	kit.part(m, "PitFloor", Vector3.new(w, 1, h), at(cx, -PIT.Depth - 0.5, cz), Color3.fromRGB(150, 170, 205), snow)
	kit.part(m, "PitWallW", Vector3.new(1, PIT.Depth, h), at(PIT.X0 + 0.5, cy, cz), wall, snow)
	kit.part(m, "PitWallE", Vector3.new(1, PIT.Depth, h), at(PIT.X1 - 0.5, cy, cz), wall, snow)
	kit.part(m, "PitWallN", Vector3.new(w - 2, PIT.Depth, 1), at(cx, cy, PIT.Z0 + 0.5), wall, snow)
	kit.part(m, "PitWallS", Vector3.new(w - 2, PIT.Depth, 1), at(cx, cy, PIT.Z1 - 0.5), wall, snow)
	for _, x in ipairs({PIT.X0 + 0.3, PIT.X1 - 0.3}) do
		for _, z in ipairs({PIT.Z0 + 0.3, PIT.Z1 - 0.3}) do
			candyPole(m, ORIGIN + Vector3.new(x, 0, z), 7)
		end
	end
end

-- Torre de caramelo en el centro de la espiral (adorno: no choca) y puntales hasta las plataformas quietas
local function buildTower(m)
	local seg = 6
	local n = math.ceil((TOWER.Height + PIT.Depth) / seg)
	for i = 1, n do
		kit.disc(m, "Tower", 2.4, seg, CFrame.new(world(TOWER.X, -PIT.Depth + (i - 0.5) * seg, TOWER.Z)), if i % 2 == 0 then WHITE else RED,
			{Material = Enum.Material.Plaster, CastShadow = false})
	end
	local top = -PIT.Depth + n * seg
	kit.disc(m, "TowerCap", 3, 0.8, CFrame.new(world(TOWER.X, top + 0.4, TOWER.Z)), SNOW, {Material = Enum.Material.Snow})
	local star = kit.ball(m, "TowerStar", 3, CFrame.new(world(TOWER.X, top + 2.4, TOWER.Z)), GOLD, {Material = Enum.Material.Neon})
	kit.lightAt(m, "TowerLight", star.Position, GOLD, 30, 1, false)
	-- Luces por la espiral: sin ellas los saltos de arriba no se ven (sin sombra, pocas y de buen alcance)
	for k = 0, 2 do
		local ang = k * 2.4
		kit.lightAt(m, "SpiralLight", world(TOWER.X + math.cos(ang) * 7, 8 + k * 15, TOWER.Z + math.sin(ang) * 7), Color3.fromRGB(255, 222, 176), 34, 1.6, false)
	end

	local wood = Color3.fromRGB(96, 66, 44)
	for _, d in ipairs(PLATFORMS) do
		if d.Stage <= 3 then
			-- Carriles y primer checkpoint: patas hasta el fondo del foso
			beamBetween(m, world(d.X, -PIT.Depth, d.Z), world(d.X, d.Y - THICK, d.Z), 0.8, wood)
		elseif d.Stage > TOUR_FROM then
			-- La vuelta va colgada en el aire: una estrella encendida debajo de cada una marca el camino de noche
			if not d.MX and not d.Spin and not d.Drop and d.Kind ~= "BigGift" and d.Kind ~= "Log" then
				local under = world(d.X, d.Y - THICK, d.Z)
				kit.part(m, "Rope", Vector3.new(0.12, 2.6, 0.12), CFrame.new(under - Vector3.new(0, 1.3, 0)), wood, {Material = Enum.Material.Fabric, CastShadow = false})
				kit.ball(m, "HangingStar", 0.9, CFrame.new(under - Vector3.new(0, 2.9, 0)), GOLD, {Material = Enum.Material.Neon})
			end
			if d.Check or d.Kind == "Finish" or d.Kind == "Gift" or d.Light then
				kit.lightAt(m, "TourLight", world(d.X, d.Y + 9, d.Z), Color3.fromRGB(255, 222, 176), 36, 1.5, false)
			end
		elseif not d.MX then
			beamBetween(m, world(TOWER.X, d.Y - 3.5, TOWER.Z), world(d.X, d.Y - THICK - 0.3, d.Z), 0.45, wood)
		end
	end
end

local function buildEntrance(m)
	local x = PIT.X1
	for _, d in ipairs(PLATFORMS) do
		if d.Stage == 1 then
			local at = CFrame.new(ORIGIN + Vector3.new(x + 3, 0.08, PIT.Z0 + d.Z))
			kit.disc(m, "StartRing", 2.8, 0.14, at, GOLD, {Material = Enum.Material.Neon})
			kit.disc(m, "StartMat", 2.5, 0.18, at, RED, {Material = Enum.Material.Fabric})
		end
	end
	local z0, z1 = PIT.Z0 + 10, PIT.Z0 + 44
	local mid = (z0 + z1) / 2
	candyPole(m, ORIGIN + Vector3.new(x + 1, 0, z0), 11)
	candyPole(m, ORIGIN + Vector3.new(x + 1, 0, z1), 11)
	local function facingEast(y)
		local p = ORIGIN + Vector3.new(x + 1, y, mid)
		return CFrame.lookAt(p, p + Vector3.new(1, 0, 0))
	end
	kit.signPart(m, "ParkourSign", Vector3.new(15, 3.2, 0.5), facingEast(12.4), "PARKOUR", GOLD)
	kit.signPart(m, "ParkourHint", Vector3.new(17, 1.5, 0.4), facingEast(9.8), "Up the tower and around the plaza. Blocks marked ! fall.", Color3.fromRGB(235, 240, 250))
	kit.lightAt(m, "SignGlow", ORIGIN + Vector3.new(x + 5, 9, mid), Color3.fromRGB(255, 214, 150), 18, 0.9, false)
end

---------------------------------------------------------------------
-- Checkpoints, caidas y meta (servidor, con un loop: no con Touched)
---------------------------------------------------------------------
local reached = {}     -- [player] = indice del ultimo checkpoint (nil = la salida)
local onTour = {}      -- [player] = os.clock() de la ultima vez que estuvo arriba, en la vuelta
local onFinish = {}    -- [player] = true mientras sigue parado en la meta (premiar una sola vez por llegada)

local function notify(player, text)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local r = remotes and remotes:FindFirstChild("Notify")
	if r and player.Parent then
		r:FireClient(player, text)
	end
end

local playerService = nil
local function getPlayerService()
	if not playerService then
		local ok, res = pcall(require, script.Parent:WaitForChild("PlayerService", 5))
		if ok then
			playerService = res
		else
			warn("Parkour sin PlayerService: " .. tostring(res))
		end
	end
	return playerService
end

local function finish(player)
	reached[player] = nil
	local coins = 0
	local ps = getPlayerService()
	if ps then
		coins = ps.ClaimParkour(player, REWARD)
		Metrics.Coins(player, coins, ps.GetCoins(player), "TimedReward", "Parkour")
		Badges.Award(player, "Rooftop")
	end
	if finishPart and finishPart.Parent then
		Sounds.Play("CustomerBell", finishPart, {Volume = 0.8})
		task.delay(0.4, function()
			if finishPart and finishPart.Parent then
				Sounds.Play("CustomerBell", finishPart, {Volume = 0.7, PlaybackSpeed = 1.25})
			end
		end)
	end
	notify(player, if coins > 0 then ("PARKOUR COMPLETE! +" .. coins .. " coins") else "PARKOUR COMPLETE! Nice run! More coins tomorrow.")
end

local sendBack

-- Se baja del parkour: a la entrada, sin progreso
local function leave(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	reached[player], onTour[player], onFinish[player] = nil, nil, nil
	if root then
		sendBack(player, char, root)
	end
end

-- Vuelve al ultimo checkpoint (o a la salida), sin dano y sin velocidad
sendBack = function(player, char, root)
	local d = reached[player] and CHECKS[reached[player]]
	local from, look
	if d then
		-- Reparto para que varios no aparezcan encimados
		from = world(d.X + ((player.UserId % 5) - 2) * 1.2, d.Y + 3.6, d.Z + ((math.floor(player.UserId / 5) % 5) - 2) * 1.2)
		local after = table.find(PLATFORMS, d)
		local nextRow = PLATFORMS[after + 1]
		look = world(nextRow.X, d.Y + 3.6, nextRow.Z)
	else
		from = ORIGIN + Vector3.new(PIT.X1 + 3, 3.4, (PIT.Z0 + PIT.Z1) / 2 + (if player.UserId % 2 == 0 then -8 else 8))
		look = from - Vector3.new(10, 0, 0)
	end
	char:PivotTo(CFrame.lookAt(from, look))
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function standingOn(d, rel)
	return math.abs(rel.X - PIT.X0 - d.X) <= d.SX / 2 + 0.3 and math.abs(rel.Z - PIT.Z0 - d.Z) <= d.SZ / 2 + 0.3
		and rel.Y >= d.Y + 1 and rel.Y <= d.Y + 6.5
end

local function step(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return
	end
	local rel = root.Position - ORIGIN
	-- Arriba, en la vuelta por la plaza
	local up = rel.Y > TOUR_Y and math.abs(rel.X) < HALF_X and math.abs(rel.Z) < HALF_Z
	if up then
		onTour[player] = os.clock()
	-- Se cayo de la vuelta: regresa a su checkpoint. Para bajarse esta el letrero EXIT de cada checkpoint.
	elseif onTour[player] and (reached[player] or 0) >= 3 then
		if os.clock() - onTour[player] > 6 then
			reached[player], onTour[player] = nil, nil -- quedo parado en algo a media altura: ya no esta jugando
		elseif rel.Y < 15 then -- mas alto que quien cae parado en el kiosco
			onTour[player], onFinish[player] = nil, nil
			sendBack(player, char, root)
		end
		return
	end
	-- Fuera de la zona: se olvida el progreso (los que juegan una partida estan lejos y caen aqui)
	if up then
		-- sigue en el recorrido
	elseif rel.X < PIT.X0 - 4 or rel.X > PIT.X1 + 10 or rel.Z < PIT.Z0 - 4 or rel.Z > PIT.Z1 + 4 then
		reached[player] = nil
		onFinish[player] = nil
		return
	end
	if rel.Y < FALL_Y and rel.X > PIT.X0 and rel.X < PIT.X1 and rel.Z > PIT.Z0 and rel.Z < PIT.Z1 then
		onFinish[player] = nil
		sendBack(player, char, root)
		return
	end
	-- Solo por posicion: FloorMaterial de un personaje que simula el cliente no es de fiar en el servidor.
	-- Estar justo encima de un checkpoint ya es estar aterrizando en el.
	for i, d in ipairs(CHECKS) do
		-- Uno por uno y en orden: nadie cobra sin pasar por todos
		if i == (reached[player] or 0) + 1 and standingOn(d, rel) then
			reached[player] = i
			notify(player, "Checkpoint " .. i .. "/" .. #CHECKS .. " saved!")
		end
	end
	-- La meta solo cuenta con todos los checkpoints (reached queda en nil al cobrar, hasta que se vuelva a subir)
	if FINISH and standingOn(FINISH, rel) and (reached[player] == #CHECKS or onFinish[player]) then
		if not onFinish[player] then
			onFinish[player] = true
			finish(player)
		end
	else
		onFinish[player] = nil
	end
end

-- Letrero para bajarse, en una esquina del checkpoint (sin choque: no estorba el salto)
local function buildExit(m, d)
	local at = world(d.X - d.SX / 2 + 1, d.Y + 1.7, d.Z + d.SZ / 2 - 1)
	local toCenter = world(d.X, d.Y + 1.7, d.Z)
	kit.part(m, "ExitPost", Vector3.new(0.25, 2.6, 0.25), CFrame.new(at - Vector3.new(0, 0.4, 0)), Color3.fromRGB(96, 66, 44), {Material = Enum.Material.Wood})
	local sign = kit.signPart(m, "ExitSign", Vector3.new(2.2, 0.9, 0.2), CFrame.lookAt(at + Vector3.new(0, 0.9, 0), toCenter + Vector3.new(0, 0.9, 0)), "EXIT", GOLD)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Parkour"
	prompt.ActionText = "Go back down"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 6
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(leave)
	prompt.Parent = sign
end

local removingHooked = false

function ParkourCourse.Build(root, helpers)
	kit = helpers
	local m = Instance.new("Model")
	m.Name = "Parkour"
	m.Parent = root

	buildPit(m)
	buildTower(m)
	buildEntrance(m)
	for i, d in ipairs(PLATFORMS) do
		buildPlatform(m, d, i)
		if d.Check or d.Kind == "Finish" then
			buildExit(m, d)
		end
	end

	if RunService:IsStudio() then
		local ok, problems = ParkourCourse.Validate()
		if not ok then
			warn("Parkour con problemas: " .. table.concat(problems, "; "))
		end
	end

	if not removingHooked then
		removingHooked = true
		Players.PlayerRemoving:Connect(function(player)
			reached[player] = nil
			onFinish[player] = nil
			onTour[player] = nil
		end)
	end
	task.spawn(function()
		-- El modelo todavia no esta en workspace mientras LobbyService arma la plaza
		while not m:IsDescendantOf(workspace) do
			task.wait(0.5)
		end
		while m:IsDescendantOf(workspace) do
			for _, p in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(step, p)
				if not ok then
					warn("Parkour: " .. tostring(err))
				end
			end
			task.wait(0.1)
		end
	end)
	return m
end

return ParkourCourse
