-- Dread (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > Dread
-- El miedo entre persecuciones: la luz juega con los jugadores, algo se deja ver un instante, y salir al patio nunca es tranquilo.
-- Nada de aqui atrapa a nadie. Se calla en cuanto hay un monstruo de verdad adentro.
--
--   Dread.Night({Night, Keep() -> bool, Calm() -> bool})   corre toda la noche (en su propio hilo)
--   Dread.Outdoor(player, choreId, pos)                    alguien hizo algo en el patio (ChoreService.OnOutdoor)
--   Dread.Play(name)                                       fuerza uno (pruebas)
--
-- Reglas para que no se vuelva predecible: nunca el mismo dos veces seguidas, espera al azar, calma obligada despues de uno
-- fuerte y uno de cada tantos es un amago: prepara la escena y no pasa nada.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Modules = ServerScriptService:WaitForChild("Modules")
local StoreService = require(Modules:WaitForChild("StoreService"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local GameRandom = require(Modules:WaitForChild("GameRandom"))
local MonsterNav = require(Modules:WaitForChild("MonsterNav"))
local MODELS = {
	MrBag = require(Shared:WaitForChild("MrBagModel")),
	Smiler = require(Shared:WaitForChild("SmilerModel")),
	Listener = require(Shared:WaitForChild("ListenerModel")),
}
local ScareEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Scare")
local R = GameRandom
local math = GameRandom.Math

local Dread = {}

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Que monstruo puede asomarse esta noche
local function kindFor(night)
	if night <= 2 then
		return "MrBag"
	end
	return R.Pick(if night == 3 then {"MrBag", "Smiler"} else {"MrBag", "Smiler", "Listener"})
end

-- Una figura quieta. Devuelve {Show(cf, pose), Hide(), Destroy()}
local function figure(kind)
	local lib = MODELS[kind]
	local model, rig = lib.Build()
	model:SetAttribute("Kind", kind)
	CollectionService:AddTag(model, "Monster")
	local self = {Model = model, Rig = rig}
	function self.Pose(cf, pose)
		local st = if pose then table.clone(pose) else {}
		st.Time = os.clock()
		lib.Pose(rig, cf, st)
	end
	function self.Show(cf, pose)
		self.Pose(cf, pose)
		model.Parent = workspace
		self.Pose(cf, pose)
	end
	function self.Hide()
		model.Parent = nil
	end
	function self.Destroy()
		model:Destroy()
	end
	return self
end

-- La camara de esos jugadores voltea un momento hacia pos. strength 0 a 1
local function glance(players, pos, seconds, strength)
	for _, player in ipairs(players) do
		ScareEvent:FireClient(player, "glance", pos, seconds, strength)
	end
end

local function soundAt(name, pos, opts)
	local p = Instance.new("Part")
	p.Name = "DreadSound"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Position = pos
	p.Parent = workspace
	Sounds.Play(name, p, opts)
	task.delay(6, function()
		p:Destroy()
	end)
end

local function indoor()
	local list = {}
	for _, entry in ipairs(PlayerService.Alive()) do
		if StoreService.RegionOf(entry.Root.Position) == "Shop" then
			table.insert(list, entry)
		end
	end
	return list
end

-- Un punto libre de la tienda, a la vista de alguien y al frente de el, entre near y far studs
local function spotInView(near, far)
	local people = indoor()
	local entry = R.Pick(people)
	if not entry then
		return nil
	end
	local eye = entry.Root.Position + Vector3.new(0, 1.5, 0)
	local look = flat(entry.Root.CFrame.LookVector)
	look = if look.Magnitude > 0.05 then look.Unit else Vector3.new(0, 0, 1)
	for i = 1, 30 do
		local a = (math.random() - 0.5) * (if i <= 18 then 1.7 else 5)
		local d = near + math.random() * (far - near)
		local dir = CFrame.Angles(0, a, 0):VectorToWorldSpace(look)
		local p = flat(entry.Root.Position) + dir * d
		if StoreService.RegionOf(p, 1.5) == "Shop" and MonsterNav.IsFree(p, 1.3)
			and MonsterNav.LineOfSight(eye, p + Vector3.new(0, 5.5, 0), {entry.Player.Character}) then
			return p, entry
		end
	end
	return nil
end

---------------------------------------------------------------------
-- Adentro. Cada uno devuelve true si paso algo
---------------------------------------------------------------------
local INSIDE = {}

function INSIDE.Brownout()
	return StoreService.Brownout(R.Number(1.8, 3.2))
end

-- Las luces se apagan en fila hacia alguien, como si caminara hacia ahi
function INSIDE.Walk()
	local entry = R.Pick(indoor())
	if not entry then
		return false
	end
	if not StoreService.LightsWalk(entry.Root.Position, R.Number(2.4, 3.4)) then
		return false
	end
	local from = flat(entry.Root.Position) + flat(StoreService.ShopCenter() - entry.Root.Position)
	for i = 0, 5 do
		task.delay(i * 0.5, function()
			if entry.Root.Parent then
				soundAt("Footstep", from:Lerp(entry.Root.Position, i / 6), {Volume = 0.5 + i * 0.07, PlaybackSpeed = 0.5})
			end
		end)
	end
	task.delay(3.4, function()
		if entry.Root.Parent then
			soundAt("BagBreath", (entry.Root.CFrame * CFrame.new(0.6, 1.4, 2)).Position, {Volume = 0.8, PlaybackSpeed = 0.55, Duration = 2})
		end
	end)
	return true
end

-- Apagon con rayo. A veces el segundo relampago ensena que no estaban solos; en el siguiente ya no hay nadie.
function INSIDE.Blackout(ctx)
	local seconds = R.Number(3.2, 5)
	if not StoreService.Blackout(seconds) then
		return false
	end
	if not R.Chance(Config.Dread.Silhouette) then
		return true -- amago: solo oscuridad
	end
	task.wait(1.1)
	if not ctx.Calm() then
		return true
	end
	local p, entry = spotInView(11, 22)
	if not p then
		return true
	end
	local kind = kindFor(ctx.Night)
	local fig = figure(kind)
	local ok, err = pcall(function()
		local face = MonsterNav.Face(p, entry.Root.Position - p)
		fig.Show(face, {LookAt = entry.Root.Position + Vector3.new(0, 1.5, 0), Tilt = 0.5, Frozen = kind == "Smiler"})
		task.wait(0.25)
		workspace:SetAttribute("Lightning", (workspace:GetAttribute("Lightning") or 0) + 1)
		task.wait(0.75)
		-- Mas cerca, si cabe
		local nearer = p:Lerp(flat(entry.Root.Position), 0.45)
		if ctx.Calm() and entry.Root.Parent and R.Chance(0.55) and MonsterNav.IsFree(nearer, 1.2) and (nearer - flat(entry.Root.Position)).Magnitude > 5 then
			local again = MonsterNav.Face(nearer, entry.Root.Position - nearer)
			fig.Pose(again, {LookAt = entry.Root.Position + Vector3.new(0, 1.5, 0), Tilt = -0.6, Agitation = 1})
			task.wait(0.2)
			workspace:SetAttribute("Lightning", (workspace:GetAttribute("Lightning") or 0) + 1)
			soundAt("Stinger", nearer, {Volume = 0.5, Duration = 2})
			task.wait(0.45)
		end
	end)
	fig.Destroy()
	if not ok then
		warn("Dread silhouette: " .. tostring(err))
	end
	return true
end

-- Una mano o una cara que se asoma por la punta de un estante o por una puerta y se esconde cuando la miran
function INSIDE.Peek(ctx)
	local entry = R.Pick(indoor())
	local gondolas = workspace.Store:FindFirstChild("Gondolas")
	if not entry or not gondolas then
		return false
	end
	local options = {}
	for _, g in ipairs(gondolas:GetChildren()) do
		local col = g:FindFirstChild("Collision")
		if col and col:IsA("BasePart") then
			local along = if col.Size.Z >= col.Size.X then Vector3.new(0, 0, 1) else Vector3.new(1, 0, 0)
			local across = Vector3.new(along.Z, 0, along.X)
			local len, wide = math.max(col.Size.X, col.Size.Z), math.min(col.Size.X, col.Size.Z)
			for _, s in ipairs({1, -1}) do
				local tip = flat(col.Position) + along * s * (len / 2)
				local toPlayer = flat(entry.Root.Position) - tip
				local lateral = toPlayer:Dot(across)
				-- El jugador tiene que estar de un lado del estante; la criatura se pone del otro, pegada a la punta
				if toPlayer.Magnitude > 8 and toPlayer.Magnitude < 26 and math.abs(lateral) > wide / 2 + 1 then
					local sideSign = math.sign(lateral)
					local hide = tip - along * s * 0.6 - across * sideSign * (wide / 2 + 1.1)
					if MonsterNav.IsFree(hide, 0.9) then
						table.insert(options, {Hide = hide, Out = along * s, Tip = tip})
					end
				end
			end
		end
	end
	local o = R.Pick(options)
	if not o then
		return false
	end
	local fig = figure(if ctx.Night >= 2 then "Smiler" else "MrBag")
	local ok, err = pcall(function()
		local face = MonsterNav.Face(o.Hide, entry.Root.Position - o.Hide)
		local right = face.RightVector
		local peek = if o.Out:Dot(right) > 0 then 1 else -1
		local look = function()
			return entry.Root.Position + Vector3.new(0, 1.5, 0)
		end
		fig.Show(face, {Peek = 0, LookAt = look()})
		soundAt("Knock", o.Tip + Vector3.new(0, 4, 0), {Volume = 0.35, PlaybackSpeed = 1.7})
		local t0 = os.clock()
		local seen = 0
		while ctx.Calm() and os.clock() - t0 < 6 and entry.Root.Parent do
			local dt = task.wait()
			local a = math.clamp((os.clock() - t0 - 0.3) / 0.9, 0, 1)
			fig.Pose(face * CFrame.new(peek * a * 0.5, 0, 0), {Peek = peek * a, LookAt = look(), Tilt = peek * 0.3})
			local to = flat(o.Tip - entry.Root.Position)
			local facing = flat(entry.Root.CFrame.LookVector)
			if to.Magnitude > 0.1 and facing.Magnitude > 0.1 and facing.Unit:Dot(to.Unit) > 0.8 then
				seen += dt
			end
			if seen > 1.1 then
				break
			end
		end
		-- Se mete de golpe
		local back = os.clock()
		while os.clock() - back < 0.22 do
			local k = 1 - (os.clock() - back) / 0.22
			fig.Pose(face * CFrame.new(peek * k * 0.5, 0, 0), {Peek = peek * k, LookAt = look()})
			task.wait()
		end
		fig.Pose(face * CFrame.new(-peek * 0.6, 0, 0.6), {Crouch = 1, LookAt = look()})
		task.wait(0.1)
	end)
	StoreService.Flicker(4)
	task.wait(0.12)
	fig.Destroy()
	if not ok then
		warn("Dread peek: " .. tostring(err))
	end
	return true
end

-- Se oye a alguien caminar justo detras y se detiene cuando uno se detiene
function INSIDE.Steps()
	local entry = R.Pick(indoor())
	if not entry then
		return false
	end
	for i = 1, 6 do
		if not entry.Root.Parent then
			break
		end
		soundAt("Footstep", (entry.Root.CFrame * CFrame.new((i % 2 - 0.5) * 1.2, -2.5, 7 - i * 0.7)).Position, {Volume = 0.55, PlaybackSpeed = 0.62})
		task.wait(0.42)
	end
	task.wait(0.5)
	if entry.Root.Parent and R.Chance(0.6) then
		soundAt("Whisper", (entry.Root.CFrame * CFrame.new(0, 1.3, 1.8)).Position, {Volume = 0.55})
	end
	return true
end

-- Una puerta de los cuartos se cierra sola
function INSIDE.Door()
	local room = R.Pick({"Bodega", "Cooler"})
	if not StoreService.IsDoorOpen(room) then
		return false
	end
	for _, entry in ipairs(PlayerService.Alive()) do
		if StoreService.RegionOf(entry.Root.Position) == room then
			return false
		end
	end
	StoreService.SetDoor(room, false)
	task.wait(1.4)
	local door = StoreService.DoorPart(room)
	if door then
		Sounds.Play("Knock", door, {Volume = 0.6, PlaybackSpeed = 0.75})
	end
	return true
end

local WEIGHTS = {
	{"Blackout", 3, 1}, {"Brownout", 2.5, 1}, {"Walk", 2, 1}, {"Peek", 2.5, 2}, {"Steps", 2, 1}, {"Door", 1.2, 2},
}
local lastInside = nil

function Dread.Night(ctx)
	local cfg = Config.Dread
	local quick = (ctx.Night - 1) * cfg.FasterPerNight
	local wait = 46 + math.random() * 20
	while ctx.Keep() do
		local untilTime = os.clock() + wait
		while os.clock() < untilTime and ctx.Keep() do
			task.wait(0.5)
			if not ctx.Calm() then
				untilTime = math.max(untilTime, os.clock() + 14) -- despues de una persecucion hay calma
			end
		end
		if not ctx.Keep() then
			break
		end
		local options = {}
		for _, w in ipairs(WEIGHTS) do
			if ctx.Night >= w[3] and w[1] ~= lastInside then
				table.insert(options, {Name = w[1], Weight = w[2]})
			end
		end
		for _ = 1, 3 do
			local pick = R.Weighted(options)
			if not pick then
				break
			end
			local ok, did = pcall(INSIDE[pick.Name], ctx)
			if not ok then
				warn("Dread " .. pick.Name .. ": " .. tostring(did))
			end
			if ok and did then
				lastInside = pick.Name
				if ctx.OnEvent then
					ctx.OnEvent()
				end
				break
			end
			table.remove(options, table.find(options, pick))
		end
		wait = math.max(18, R.Number(cfg.Gap[1], cfg.Gap[2]) - quick)
		if R.Chance(0.15) then
			wait *= 1.7
		end
	end
end

---------------------------------------------------------------------
-- El patio
---------------------------------------------------------------------
local function marker(name)
	local m = StoreService.Marker(name)
	return m and m.CFrame
end

-- Al apagarse la lampara y el poste, del neon solo quedan prendidas L, I y E (lo pinta YardClient)
local function yardLights(on)
	local lights = workspace.Store:FindFirstChild("Lights")
	local yard = workspace.Store:FindFirstChild("Yard")
	if yard then
		yard:SetAttribute("NeonMode", if on then nil else "Lie")
	end
	for _, name in ipairs({"YardLampBulb", "YardFarBulb"}) do
		local bulb = lights and lights:FindFirstChild(name, true)
		if bulb then
			for _, d in ipairs(bulb:GetDescendants()) do
				if d:IsA("Light") then
					d.Enabled = on
				end
			end
			if bulb:IsA("BasePart") then
				bulb.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end
end

local YARD = {}

-- Una cabeza se asoma por encima de la cerca, se ladea y baja
function YARD.Fence(entry, ctx)
	local at = marker("YardScare2")
	if not at then
		return false
	end
	local fig = figure(if ctx.Night >= 2 then "Smiler" else "MrBag")
	local feet = MonsterNav.Face(flat(at.Position) + Vector3.new(0, at.Position.Y - 9.2, 0), entry.Root.Position - at.Position)
	local ok, err = pcall(function()
		local pose = {LookAt = entry.Root.Position + Vector3.new(0, 1.5, 0), Tilt = 0.7, Air = 0}
		fig.Show(feet * CFrame.new(0, -3, 0), pose)
		soundAt("DoorOpen", at.Position, {Volume = 0.6, PlaybackSpeed = 1.5})
		glance({entry.Player}, at.Position, 1.6, 0.8)
		for i = 1, 24 do
			fig.Pose(feet * CFrame.new(0, -3 + 3 * (i / 24), 0), pose)
			task.wait(0.03)
		end
		soundAt("SmilerLaugh", at.Position, {Volume = 0.35, PlaybackSpeed = 0.7})
		task.wait(1.1)
		for i = 1, 8 do
			fig.Pose(feet * CFrame.new(0, -4.5 * (i / 8), 0), pose)
			task.wait(0.03)
		end
	end)
	fig.Destroy()
	if not ok then
		warn("Dread fence: " .. tostring(err))
	end
	return true
end

-- Se apaga la lampara. Vuelve, y hay alguien parado. Se apaga. Vuelve, y ya no esta.
function YARD.Lamp(entry, ctx)
	local from = entry.Root.Position
	local best, bestDist = nil, 0
	for _, name in ipairs({"YardScare1", "YardScare3", "YardScare4"}) do
		local cf = marker(name)
		local d = cf and (flat(cf.Position) - flat(from)).Magnitude or 0
		if cf and d > 6 and d < 30 and d > bestDist then
			best, bestDist = cf, d
		end
	end
	if not best then
		return false
	end
	local fig = figure(kindFor(ctx.Night))
	local ok, err = pcall(function()
		Sounds.Play("LightZap", workspace.Store.Lights:FindFirstChild("YardLampBulb", true) or entry.Root, {Volume = 0.7})
		yardLights(false)
		task.wait(1.3)
		local spot = flat(best.Position):Lerp(flat(from), 0.25)
		fig.Show(MonsterNav.Face(spot, from - spot), {LookAt = from + Vector3.new(0, 1.5, 0), Agitation = 1, Tilt = 0.4})
		task.wait(0.12)
		glance({entry.Player}, spot + Vector3.new(0, 6, 0), 1, 1)
		yardLights(true)
		soundAt("Stinger", spot, {Volume = 0.55, Duration = 2})
		task.wait(0.75)
		yardLights(false)
		task.wait(0.15)
	end)
	fig.Destroy()
	task.wait(0.8)
	yardLights(true)
	if not ok then
		warn("Dread lamp: " .. tostring(err))
	end
	return true
end

-- Algo de muchas patas cruza corriendo por el fondo
function YARD.Crawl(entry, ctx)
	local a, b = marker("YardScare1"), marker("YardScare4")
	if not a or not b then
		return false
	end
	local fig = figure(if ctx.Night >= 2 then "Listener" else "MrBag")
	local p0, p1 = flat(a.Position), flat(b.Position)
	local ok, err = pcall(function()
		soundAt("VentRattle", a.Position, {Volume = 0.7, PlaybackSpeed = 1.3, Duration = 1.2})
		glance({entry.Player}, p0:Lerp(p1, 0.5) + Vector3.new(0, 3, 0), 1.4, 0.8)
		task.wait(0.35)
		fig.Show(MonsterNav.Face(p0, p1 - p0), {})
		local seconds = math.clamp((p1 - p0).Magnitude / 21, 0.5, 1.8)
		local t0 = os.clock()
		while os.clock() - t0 < seconds do
			local k = (os.clock() - t0) / seconds
			fig.Pose(MonsterNav.Face(p0:Lerp(p1, k), p1 - p0), {Speed = 21, Agitation = 1})
			task.wait()
		end
	end)
	yardLights(false)
	fig.Destroy()
	task.wait(0.4)
	yardLights(true)
	if not ok then
		warn("Dread crawl: " .. tostring(err))
	end
	return true
end

-- La puerta se azota sola y golpean desde adentro
function YARD.Door(entry)
	if not StoreService.IsYardDoorOpen() then
		return false
	end
	StoreService.SetYardDoor(false)
	local door = StoreService.YardDoorPart()
	glance({entry.Player}, door.Position, 1.1, 0.7)
	task.wait(0.9)
	yardLights(false)
	for i = 1, 3 do
		Sounds.Play("Knock", door, {Volume = 0.6 + i * 0.12, PlaybackSpeed = 0.8 - i * 0.06})
		task.wait(0.55)
	end
	task.wait(0.7)
	yardLights(true)
	return true
end

-- Pasa un carro por la calle de atras y sus faros recortan a alguien parado detras de la cerca
function YARD.Car(entry)
	local yard = workspace.Store:FindFirstChild("Yard")
	if not yard then
		return false
	end
	-- Frente al jugador, sin quedar tapado por el arbol ni el poste
	local x = math.clamp(entry.Root.Position.X, 10.5, 14)
	yard:SetAttribute("CarGuest", x)
	yard:SetAttribute("CarPass", (yard:GetAttribute("CarPass") or 0) + 1)
	task.wait(1.1)
	glance({entry.Player}, Vector3.new(x, 9, 38), 1.8, 0.7)
	task.wait(2.6)
	return true
end

-- Amago: un ruido detras del contenedor. No hay nada.
function YARD.Nothing(entry)
	local at = marker("YardScare1")
	if not at then
		return false
	end
	soundAt("BagRustle", at.Position, {Volume = 0.8, PlaybackSpeed = 0.7})
	glance({entry.Player}, at.Position, 0.9, 0.6)
	task.wait(1.2)
	soundAt("Footstep", at.Position, {Volume = 0.6, PlaybackSpeed = 0.6})
	return true
end

local YARD_WEIGHTS = {Car = 3, Fence = 3, Lamp = 3, Crawl = 2.5, Door = 2, Nothing = 2}
local lastYard, yardBusy, yardQuiet = nil, false, 0
local current = nil -- contexto de la noche en curso

function Dread.SetContext(ctx)
	current = ctx
end

function Dread.Context()
	return current
end

function Dread.Outdoor(player, _, _, forced)
	local ctx = current
	if yardBusy or not ctx or not ctx.Keep() or not ctx.Calm() then
		return
	end
	local entry = nil
	for _, e in ipairs(PlayerService.Alive()) do
		if e.Player == player then
			entry = e
		end
	end
	-- La primera salida de la partida siempre trae algo; despues es al azar
	if not entry or (not forced and yardQuiet > 0 and not R.Chance(Config.Dread.Outdoor + yardQuiet * 0.12)) then
		yardQuiet += 1
		return
	end
	yardBusy = true
	yardQuiet = 1
	task.spawn(function()
		task.wait(if forced then 0 else R.Number(0.2, 1.1))
		local names = {}
		for name, weight in pairs(YARD_WEIGHTS) do
			if name ~= lastYard and (not forced or forced == name or forced == true) then
				table.insert(names, {Name = name, Weight = weight})
			end
		end
		table.sort(names, function(a, b)
			return a.Name < b.Name
		end)
		for _ = 1, 3 do
			local pick = R.Weighted(names)
			if not pick or not entry.Root.Parent then
				break
			end
			local ok, did = pcall(YARD[pick.Name], entry, ctx)
			if not ok then
				warn("Dread yard " .. pick.Name .. ": " .. tostring(did))
				yardLights(true)
			end
			if ok and did then
				lastYard = pick.Name
				if ctx.OnEvent then
					ctx.OnEvent()
				end
				break
			end
			table.remove(names, table.find(names, pick))
		end
		yardBusy = false
	end)
end

function Dread.Reset()
	lastInside, lastYard, yardQuiet = nil, nil, 0
end

-- Prueba: un monstruo entra y sale por la via pedida, sin perseguir a nadie
local function visit(kind, way)
	local entry
	for _, e in ipairs(MonsterNav.Entries()) do
		entry = if e.Kind == way then e else entry
	end
	if not entry or not MODELS[kind] then
		return "unknown"
	end
	local fig, fix = figure(kind), MonsterNav.NewFix()
	local actor = {
		Model = fig.Model,
		Pose = fig.Pose,
		Show = function()
			fig.Model.Parent = workspace
		end,
		Anchor = function()
			return fig.Model.PrimaryPart
		end,
		Stop = function()
			return false
		end,
	}
	local ok, err = pcall(function()
		local pos, dir = MonsterNav.Enter(actor, entry, fix)
		task.wait(0.5)
		MonsterNav.Leave(actor, pos + dir * 2, dir, fix, {Speed = 13, Kinds = {way}})
	end)
	fig.Destroy()
	MonsterNav.Restore(fix)
	return if ok then "visit " .. way else "visit failed: " .. tostring(err)
end

-- Pruebas: "Visit:<MrBag|Smiler|Listener>:<SideWindow|BackDoor|Vent|FrontShutter>", "Blackout" | "Brownout" | "Walk" | "Peek" | "Steps" | "Door", o "Yard:Fence" | "Yard:Lamp" | "Yard:Crawl" | ...
function Dread.Play(name)
	local ctx = current
	if not ctx then
		return "no night running"
	end
	local kind, way = string.match(name or "", "^Visit:(%a+):(%a+)$")
	if kind then
		return visit(kind, way)
	end
	local yard = string.match(name or "", "^Yard:(%a+)$")
	if yard then
		local entry = PlayerService.Alive()[1]
		if not entry or not YARD[yard] then
			return "nobody or unknown"
		end
		return yard .. " " .. tostring(YARD[yard](entry, ctx))
	end
	if not INSIDE[name] then
		return "unknown"
	end
	return name .. " " .. tostring(INSIDE[name](ctx))
end

return Dread
