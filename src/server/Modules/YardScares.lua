-- YardScares (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > YardScares
-- Lo que pasa en el patio de atras. Vigila a quien sale, sea por una tarea o por curiosidad, y sube el tono segun cuanto se
-- quede: primero cosas que se mueven solas, luego alguien que se asoma y, si insisten, el porton.
--
-- Reglas:
--   * Ningun monstruo aparece ni se borra a la vista: entra trepando la cerca, por el hueco del porton o por la tienda, y se
--     va igual (MonsterNav.ClimbIn y ClimbOut).
--   * Nada de aqui atrapa. Fallar cuesta un susto, ruido (lo oye Creaky Carla) o la puerta cerrada.
--   * Todo tiene salida: entrar a la tienda, alumbrar, quedarse quieto o no quitarle la vista, segun el suceso.
--   * Uno a la vez, nunca el mismo dos veces seguidas, y todo se recoge en cuanto entra un monstruo de verdad (ctx.Calm).
--
--   YardScares.Watch(ctx)            corre toda la noche en su hilo (la llama Dread.Night)
--   YardScares.Outdoor(player, ctx)  alguien termino algo afuera
--   YardScares.Play(nombre, ctx)     fuerza uno (pruebas): Cart, Bag, Ice, Fence, Tree, Crawl, Cars, Lamp, Inside, Call, Gate, Car, Door, Nothing
--   YardScares.Reset()

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")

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
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ScareEvent = Remotes:WaitForChild("Scare")
local NoteEvent = Remotes:WaitForChild("Note")
local R = GameRandom
local math = GameRandom.Math

local YardScares = {}
local SCARES = {}
local W = Config.YardWatch

local face = MonsterNav.Face
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end
local V = Vector3.new

---------------------------------------------------------------------
-- Ayudas
---------------------------------------------------------------------
local function yardPart(...)
	local node = workspace:FindFirstChild("Store")
	node = node and node:FindFirstChild("Yard")
	for _, name in ipairs({...}) do
		node = node and node:FindFirstChild(name)
	end
	return node
end

local function outside()
	local list = {}
	for _, entry in ipairs(PlayerService.Alive()) do
		if StoreService.RegionOf(entry.Root.Position) == "Yard" then
			table.insert(list, entry)
		end
	end
	return list
end

local function isOut(entry)
	return entry.Root.Parent ~= nil and not PlayerService.IsCaught(entry.Player) and StoreService.RegionOf(entry.Root.Position) == "Yard"
end

local function nearest(pos)
	local best, bestDist = nil, math.huge
	for _, entry in ipairs(outside()) do
		local d = (flat(entry.Root.Position) - flat(pos)).Magnitude
		if d < bestDist then
			best, bestDist = entry, d
		end
	end
	return best, bestDist
end

-- Alguien de afuera mira hacia ese punto? (hacia donde va su personaje: el servidor no conoce la camara)
local function lookedAt(pos, dot)
	for _, entry in ipairs(outside()) do
		local to = flat(pos) - flat(entry.Root.Position)
		if to.Magnitude < 1 or flat(entry.Root.CFrame.LookVector).Unit:Dot(to.Unit) > (dot or 0.45) then
			return true
		end
	end
	return false
end

-- Cuantas linternas lo alumbran
local function lit(pos)
	local n = 0
	for _, l in ipairs(PlayerService.LitFlashlights()) do
		local to = pos + V(0, 4, 0) - l.Position
		if to.Magnitude < l.Range + 4 and flat(l.Aim).Magnitude > 0 and l.Aim.Unit:Dot(to.Unit) > l.Cone - 0.12 then
			n += 1
		end
	end
	return n
end

local function glance(entry, pos, seconds, strength)
	if isOut(entry) then
		ScareEvent:FireClient(entry.Player, "glance", pos, seconds, strength)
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
	task.delay(8, function()
		p:Destroy()
	end)
	return p
end

-- Lampara y poste. Al apagarse, del neon solo quedan prendidas L, I y E (lo pinta YardClient)
local function lights(on, mode)
	if on and StoreService.IsLightsOut() then
		-- Hay apagon en la tienda: el repone estas luces al terminar
		local dark = yardPart()
		if dark then
			dark:SetAttribute("NeonMode", nil)
		end
		return
	end
	local folder = workspace.Store:FindFirstChild("Lights")
	local yard = yardPart()
	if yard then
		yard:SetAttribute("NeonMode", if on then nil else mode or "Lie")
	end
	for _, name in ipairs({"YardLampBulb", "YardFarBulb"}) do
		local bulb = folder and folder:FindFirstChild(name, true)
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
YardScares.Lights = lights

-- Actor para MonsterNav. No se muestra hasta que alguien lo coloca escondido
local function actorOf(kind)
	local lib = MODELS[kind]
	local model, rig = lib.Build()
	model:SetAttribute("Kind", kind)
	CollectionService:AddTag(model, "Monster")
	local actor = {Model = model, Kind = kind}
	function actor.Pose(cf, pose)
		local st = if pose then table.clone(pose) else {}
		st.Time = os.clock()
		lib.Pose(rig, cf, st)
	end
	function actor.Show()
		model.Parent = workspace
	end
	function actor.Anchor()
		return model.PrimaryPart
	end
	function actor.Stop()
		return false
	end
	function actor.Destroy()
		model:Destroy()
	end
	return actor
end

-- Corre la escena con un monstruo. body(actor, back) usa back() para irse por la cerca; si algo falla, igual se va por ahi.
local function withActor(kind, body)
	local actor = actorOf(kind)
	local gone = false
	local at = nil -- ultimo lugar conocido
	local pose = actor.Pose
	actor.Pose = function(cf, st)
		at = cf
		pose(cf, st)
	end
	local function back(speed)
		if not gone and at then
			gone = true
			MonsterNav.ClimbOut(actor, at.Position, at.LookVector, speed)
		end
	end
	local ok, err = pcall(body, actor, back)
	if not ok then
		warn("YardScares: " .. tostring(err))
	end
	if at then
		pcall(back)
	end
	actor.Destroy()
end

-- Espera s segundos mientras siga la calma. false = hay que recoger ya
local function pause(ctx, s, extra)
	local stop = os.clock() + s
	while os.clock() < stop do
		if not ctx.Keep() or not ctx.Calm() or (extra and extra()) then
			return false
		end
		task.wait(0.05)
	end
	return true
end

-- Se queda en cf con esa postura hasta que cond() o pasan los segundos. Devuelve cond()
local function hold(ctx, actor, cf, pose, seconds, cond)
	local stop = os.clock() + seconds
	while os.clock() < stop and ctx.Keep() and ctx.Calm() do
		local st = if type(pose) == "function" then pose() else pose
		actor.Pose(cf, st)
		local hit = cond and cond()
		if hit then
			return hit
		end
		RunService.Heartbeat:Wait()
	end
	return nil
end

local function eyes(entry)
	return entry.Root.Position + V(0, 1.5, 0)
end

---------------------------------------------------------------------
-- 1. El carrito trae una nota (primera salida)
---------------------------------------------------------------------
SCARES.Cart = {Tier = 1, Once = true, Run = function(entry, ctx)
	local cart, block = yardPart("ShoppingCart", "Cart"), yardPart("ShoppingCart", "CartBlock")
	if not cart then
		return false
	end
	local home = cart.CFrame
	local start = flat(home.Position)
	local to = flat(entry.Root.Position) - start
	-- Solo si hay un pasillo libre hasta el jugador
	if to.Magnitude < 9 or entry.Root.Position.X < 5 or entry.Root.Position.X > 18 or entry.Root.Position.Z > 33 then
		return false
	end
	local goal = home + to.Unit * (to.Magnitude - 4)
	for i = 1, 2 do
		Sounds.Play("MetalKnock", cart, {Volume = 0.25, PlaybackSpeed = 1.5 + i * 0.1, Duration = 0.4})
		MonsterNav.Shake(cart, 0.25, 0.09)
		if not pause(ctx, 0.45) then
			return true
		end
	end
	if block then
		block.CanCollide = false
	end
	glance(entry, home.Position, 1.2, 0.5)
	local roll = Sounds.Loop("CanRoll", cart, {Volume = 0.45, PlaybackSpeed = 0.8})
	local go = TweenService:Create(cart, TweenInfo.new(2.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {CFrame = goal})
	go:Play()
	pause(ctx, 2.9)
	if roll then
		roll:Destroy()
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText, prompt.ObjectText = "Read", "Note"
	prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 0.3, 7, false
	prompt.Parent = cart
	prompt.Triggered:Connect(function(player)
		NoteEvent:FireClient(player, "Note in the cart", "If you hear the gate rattle three times, come back inside. I mean it.\n\n- Alice")
	end)
	-- Se queda hasta que se alejan o entran; luego alguien lo jala de vuelta
	pause(ctx, 14, function()
		return not isOut(entry) or (flat(entry.Root.Position) - flat(goal.Position)).Magnitude > 11
	end)
	prompt:Destroy()
	local quick = not ctx.Calm()
	local pull = Sounds.Loop("CanRoll", cart, {Volume = 0.45, PlaybackSpeed = 0.95})
	TweenService:Create(cart, TweenInfo.new(if quick then 0.6 else 2.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {CFrame = home}):Play()
	task.wait(if quick then 0.65 else 2.65)
	if pull then
		pull:Destroy()
	end
	Sounds.Play("MetalKnock", cart, {Volume = 0.3, PlaybackSpeed = 1.3, Duration = 0.5})
	cart.CFrame = home
	if block then
		block.CanCollide = true
	end
	return true
end}

---------------------------------------------------------------------
-- 2. La basura regresa: la tapa se levanta sola y devuelve la bolsa. Desde la noche 3, Carla estaba detras
---------------------------------------------------------------------
local function moveLid(lid, degrees, seconds)
	local closed = lid:GetAttribute("ClosedCFrame") or lid.CFrame
	lid:SetAttribute("ClosedCFrame", closed)
	local sign = if closed.LookVector.Z > 0 then -1 else 1
	local half = lid.Size.Z / 2 * sign
	local goal = closed * CFrame.new(0, 0, half) * CFrame.Angles(math.rad(degrees) * sign, 0, 0) * CFrame.new(0, 0, -half)
	TweenService:Create(lid, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {CFrame = goal}):Play()
	task.wait(seconds)
end

local function throwBag(from, to)
	local source = game:GetService("ServerStorage"):FindFirstChild("Assets")
	source = source and source:FindFirstChild("TrashBag", true)
	local bag = if source and source:IsA("BasePart") then source:Clone() else Instance.new("Part")
	if not source then
		bag.Shape, bag.Size, bag.Color, bag.Material = Enum.PartType.Ball, Vector3.one * 1.15, Color3.fromRGB(26, 30, 28), Enum.Material.Fabric
	end
	bag.Name = "ReturnedBag"
	bag.Anchored, bag.CanCollide, bag.CanQuery, bag.CanTouch = true, false, false, false
	bag.Parent = workspace
	local t0, seconds = os.clock(), 0.85
	while os.clock() - t0 < seconds do
		local k = (os.clock() - t0) / seconds
		bag.CFrame = CFrame.new(from:Lerp(to, k) + V(0, math.sin(k * math.pi) * 4.2, 0)) * CFrame.Angles(k * 5, k * 3, 0)
		RunService.Heartbeat:Wait()
	end
	bag.CFrame = CFrame.new(to) * CFrame.Angles(0, 1.2, 0)
	Sounds.Play("BagRustle", bag, {Volume = 0.8})
	task.delay(14, function()
		TweenService:Create(bag, TweenInfo.new(1), {Transparency = 1}):Play()
		task.wait(1)
		bag:Destroy()
	end)
end

SCARES.Bag = {Tier = 1, Run = function(entry, ctx)
	local lid = yardPart("Dumpster", "Lid")
	if not lid or entry.Root.Position.X > 29 then
		return false
	end
	local closed = lid:GetAttribute("ClosedCFrame")
	if closed and (lid.CFrame.Position - closed.Position).Magnitude > 0.05 then
		return false -- la tapa esta en uso
	end
	Sounds.Play("BinClose", lid, {Volume = 0.35, PlaybackSpeed = 1.3})
	moveLid(lid, 10, 0.25)
	pause(ctx, 0.9)
	moveLid(lid, 0, 0.1)
	Sounds.Play("BinClose", lid, {Volume = 0.8})
	glance(entry, lid.Position, 1.4, 0.6)
	if not pause(ctx, 1.1) then
		return true
	end
	local function toss()
		Sounds.Play("BinOpen", lid, {Volume = 0.8})
		moveLid(lid, 100, 0.22)
		local toward = flat(entry.Root.Position) - V(23, 0, 32)
		throwBag(V(23, 4.6, 33.6), V(23, 0.6, 32) + toward.Unit * math.clamp(toward.Magnitude - 3, 2, 9))
	end
	if ctx.Night < 3 then
		toss()
		pause(ctx, 2.5)
	else
		withActor("Listener", function(actor, back)
			local spot = MonsterNav.ClimbIn(actor, V(23, 0, 36.1), V(0, 0, -1))
			toss()
			-- Asoma la mascara por encima. Quieto dos segundos y se va sola; si corren, los oye
			local still, last = 0, nil
			local ran = hold(ctx, actor, spot, function()
				return {Push = 0.75, Tilt = 0.5, LookAt = eyes(entry)}
			end, 4.5, function()
				local p = flat(entry.Root.Position)
				local speed = if last then (p - last.P).Magnitude / math.max(os.clock() - last.T, 1 / 240) else 0
				last = {P = p, T = os.clock()}
				still += if speed < 1.5 then 1 / 60 else 0
				return if speed > 14 then "ran" elseif still > 2 then "still" else nil
			end)
			if ran == "ran" then
				Sounds.Play("CarlaChatter", actor.Anchor(), {Volume = 1})
				PlayerService.AddNoise(entry.Player, 1, 4)
			end
			back(if ran == "ran" then 1.5 else 1)
		end)
	end
	moveLid(lid, 0, 0.3)
	Sounds.Play("BinClose", lid, {Volume = 0.8})
	return true
end}

---------------------------------------------------------------------
-- 3. I C E: del neon solo quedan tres letras y algo golpea dentro del congelador
---------------------------------------------------------------------
SCARES.Ice = {Tier = 1, Run = function(entry, ctx)
	local yard = yardPart()
	local box = yardPart("IceFreezer", "IceBlock") or yardPart("IceFreezer")
	local pos = if box and box:IsA("BasePart") then box.Position elseif box and box:IsA("Model") then box:GetPivot().Position else V(31.4, 3, 26)
	yard:SetAttribute("NeonMode", "Ice")
	soundAt("Zap", V(20, 9, 21.5), {Volume = 0.6})
	if pause(ctx, 1.3) then
		glance(entry, pos, 1.4, 0.5)
		for i = 1, 3 do
			soundAt("MetalHit", pos, {Volume = 0.6 + i * 0.1, PlaybackSpeed = 0.75})
			if not pause(ctx, 0.95) then
				break
			end
		end
		-- Si alguien se acerca a ver, se calla
		pause(ctx, 4, function()
			local _, d = nearest(pos)
			return d < 6
		end)
	end
	yard:SetAttribute("NeonMode", nil)
	return true
end}

---------------------------------------------------------------------
-- 4. Detras de la cerca hay alguien. Se le oye venir (rasguna los tablones), sube despacio, los sigue de lado con la cabeza por
-- encima y se tira para abajo con un grito. A veces no se tira: brinca la cerca, corre hacia ellos y se regresa
---------------------------------------------------------------------
-- Tramo de cerca que se ve desde el patio, sin el arbol, el poste ni el porton delante
local FENCE_X = {10, 25}
-- Altura de los pies para que los ojos queden sobre los tablones (llegan a 9.1), y que tan separado va para no atravesarlos
local PEEK = {Smiler = {Up = 3.5, Z = 39.7}, MrBag = {Up = 4.6, Z = 41.4}}
local HIDDEN = -7.5

SCARES.Fence = {Tier = 1, Run = function(entry, ctx)
	local kind = if ctx.Night >= 2 and math.random() < 0.7 then "Smiler" else "MrBag"
	local peek = PEEK[kind]
	local rootX = entry.Root.Position.X
	local side = if math.random() < 0.5 then -1 else 1
	local x0 = math.clamp(rootX + side * (3 + math.random() * 4), FENCE_X[1], FENCE_X[2])
	local x1 = math.clamp(x0 - side * (4 + math.random() * 4), FENCE_X[1], FENCE_X[2])
	-- 1) Se le oye antes de verlo: unas de lado a lado de los tablones, cada vez mas cerca
	for i = 0, 3 do
		soundAt("GlassTap", V(x0 + side * (6 - i * 2), 5, 37.4), {Volume = 0.5 + i * 0.12, PlaybackSpeed = 0.55 + math.random() * 0.1})
		if i == 1 then
			glance(entry, V(x0, 8, 37.5), 1.2, 0.4)
		end
		if not pause(ctx, 0.32) or not isOut(entry) then
			return true
		end
	end
	soundAt("DoorOpen", V(x0, 7, 37.5), {Volume = 0.8, PlaybackSpeed = 0.6})
	local actor = actorOf(kind)
	local shown = false -- ya no se puede borrar sin bajarlo
	local at = nil
	local function feet(x, up)
		local spot = V(x, 0, peek.Z)
		return face(spot, flat(entry.Root.Position) - spot) + V(0, peek.Up + up, 0)
	end
	local function glide(from, to, x0b, x1b, seconds, ease, pose)
		local t0 = os.clock()
		repeat
			local k = math.min(1, (os.clock() - t0) / seconds)
			local e = ease(k)
			at = feet(x0b + (x1b - x0b) * e, from + (to - from) * e)
			actor.Pose(at, pose(k))
			RunService.Heartbeat:Wait()
		until k >= 1
	end
	local out = function(k) return 1 - (1 - k) ^ 3 end
	local inOut = function(k) return k * k * (3 - 2 * k) end
	local quick = function(k) return k * k end
	local ok, err = pcall(function()
		actor.Pose(feet(x0, HIDDEN), {Reach = 1})
		actor.Show()
		shown = true
		-- 2) Primero las manos, luego los ojos: se para ahi un instante y termina de subir de golpe
		glide(HIDDEN, -2.6, x0, x0, 0.8, out, function() return {Reach = 1, LookAt = eyes(entry)} end)
		if kind == "Smiler" then
			soundAt("SmilerLaugh", V(x0, 8, 38), {Volume = 0.7, PlaybackSpeed = 0.8})
		else
			soundAt("TomasBreath", V(x0, 8, 38), {Volume = 1, PlaybackSpeed = 0.7})
		end
		glance(entry, V(x0, 10, 38), 1.5, 0.8)
		hold(ctx, actor, at, function() return {Reach = 0.8, LookAt = eyes(entry), Tilt = 0.4} end, 0.55)
		glide(-2.6, 0, x0, x0, 0.22, out, function(k) return {Push = 0.6 * k, LookAt = eyes(entry), Tilt = 0.4 + 0.5 * k} end)
		-- 3) Los sigue por detras de la cerca, sin quitarles la vista
		if ctx.Keep() and ctx.Calm() then
			local steps = Sounds.Loop("SpiderSteps", actor.Anchor(), {Volume = 0.5, PlaybackSpeed = 0.7})
			glide(0, 0, x0, x1, 1.1 + math.random() * 0.5, inOut, function(k)
				return {Push = 0.5, LookAt = eyes(entry), Tilt = 0.9 - 1.8 * k, Agitation = 0.6}
			end)
			if steps then
				steps:Destroy()
			end
			hold(ctx, actor, at, function() return {Push = 0.5, LookAt = eyes(entry), Tilt = -0.9 + math.random() * 0.1} end, 0.5)
		end
		-- 4) Grito. Desde la noche 2 a veces brinca de verdad
		Sounds.Play(if kind == "Smiler" then "PeteScream" else "TomasRoar", actor.Anchor(), {Volume = 1})
		local jump = ctx.Night >= 2 and math.random() < 0.45 and ctx.Keep() and ctx.Calm() and isOut(entry)
		if jump then
			local land = V(math.clamp(at.Position.X, 11, 20), 0, 34.2)
			local inward = V(0, 0, -1)
			MonsterNav.Path(actor, at, {Push = 0.6}, {
				{At = face(V(land.X, 9.9, 37.3), inward), T = 0.32, Pose = {Crouch = 0.8, Air = 0.7}, Still = true},
				{At = face(land, inward), T = 0.36, Pose = {Crouch = 0.9, Air = 0.4}, Still = true, Fall = true},
			})
			Sounds.Play("HeavyStep", actor.Anchor(), {Volume = 1})
			at = face(land, inward)
			local who, d = nearest(land)
			if who and d > 8 then
				-- Corre directo y se frena en seco a unos pasos. No toca a nadie
				local dir = (flat(who.Root.Position) - land).Unit
				local goal = land + dir * math.min(d - 6, 9)
				if MonsterNav.IsFree(goal, 1.2, {actor.Model}) then
					glance(who, goal + V(0, 6, 0), 0.8, 1)
					MonsterNav.Move(actor, at, face(goal, dir), 0.55, {From = {Crouch = 0.6}, To = {Reach = 0.5, Push = 0.8, LookAt = eyes(who)}, Ease = "linear"})
					at = face(goal, dir)
				end
			end
			soundAt("ScareHit", at.Position + V(0, 5, 0), {Volume = 0.8})
			hold(ctx, actor, at, function() return {Push = 1, Reach = 0.4, Tilt = 0.8, LookAt = entry.Root.Parent and eyes(entry) or nil} end, 0.55)
			MonsterNav.ClimbOut(actor, at.Position, at.LookVector, 1.7)
		else
			soundAt("Stinger", at.Position + V(0, 4, 0), {Volume = 0.7})
			glide(0, HIDDEN, at.Position.X, at.Position.X, 0.3, quick, function() return {Reach = 1, LookAt = eyes(entry)} end)
			soundAt("HeavyStep", V(at.Position.X, 1, 40), {Volume = 0.8})
			pause(ctx, 0.5)
			soundAt("SpiderSteps", V(at.Position.X + side * 6, 1, 41), {Volume = 0.6, PlaybackSpeed = 0.8})
		end
	end)
	actor.Destroy()
	if not ok then
		warn("YardScares fence: " .. tostring(err) .. (if shown then " (visible)" else ""))
	end
	return true
end}

---------------------------------------------------------------------
-- 5. El arbol tiene un brazo de mas
---------------------------------------------------------------------
SCARES.Tree = {Tier = 2, Run = function(entry, ctx)
	local tree = V(7.5, 0, 35.6)
	-- Se trepa cuando nadie ve hacia alla (y si alguien voltea, ve el salto completo)
	pause(ctx, 6, function()
		return not lookedAt(tree, 0.3)
	end)
	if not ctx.Calm() or not isOut(entry) then
		return false
	end
	withActor("MrBag", function(actor, back)
		local spot = MonsterNav.ClimbIn(actor, V(9.1, 0, 35.9), V(0, 0, -1), {Quiet = true})
		local seen, creak = 0, os.clock() + 3
		local found = hold(ctx, actor, spot, function()
			return {Reach = 1, Frozen = true}
		end, 16, function()
			if os.clock() > creak then
				creak = os.clock() + 3 + math.random() * 1.5
				soundAt("DoorOpen", tree + V(0, 7, 0), {Volume = 0.35, PlaybackSpeed = 0.7})
			end
			local who, d = nearest(tree)
			if not who then
				return "alone"
			end
			seen += if lookedAt(tree, 0.8) and d < 22 then 1 / 60 else 0
			return if d < 9 or seen > 1.5 then "found" else nil
		end)
		if found == "found" then
			local who = nearest(tree) or entry
			Sounds.Play("TomasBreath", actor.Anchor(), {Volume = 0.8})
			glance(who, spot.Position + V(0, 6.5, 0), 1.2, 0.8)
			-- La cabeza baja de entre las ramas y se ladea. Luz o distancia lo espantan; si no, manotea sin tocar
			local lightFor = 0
			local safe = hold(ctx, actor, spot, function()
				return {Reach = 0.7, Tilt = 0.9, LookAt = eyes(who)}
			end, 3.2, function()
				lightFor += if lit(spot.Position) > 0 then 1 / 60 else 0
				return lightFor > 1 or not isOut(who) or (flat(who.Root.Position) - flat(spot.Position)).Magnitude > 15
			end)
			if safe then
				hold(ctx, actor, spot, {Cower = 1}, 0.6)
			elseif ctx.Keep() and ctx.Calm() then
				lights(false)
				soundAt("ScareHit", spot.Position + V(0, 5, 0), {Volume = 0.6})
				hold(ctx, actor, spot, {Reach = 1, Push = 0.8, LookAt = eyes(who)}, 0.45)
				lights(true)
			end
		end
		back()
	end)
	return true
end}

---------------------------------------------------------------------
-- 6. Muchas patas: cruza el fondo de cerca a cerca
---------------------------------------------------------------------
SCARES.Crawl = {Tier = 2, Run = function(entry, ctx)
	withActor(if ctx.Night >= 2 then "Listener" else "MrBag", function(actor, back)
		glance(entry, V(12, 7, 37), 1.6, 0.7)
		local spot = MonsterNav.ClimbIn(actor, V(16, 0, 34.6), V(-1, 0, -0.2))
		Sounds.Play("SpiderSteps", actor.Anchor(), {Volume = 0.9})
		local to = V(10.6, 0, 33.8)
		MonsterNav.Move(actor, spot, face(to, to - spot.Position), 0.8, {From = {Speed = 14}, To = {Speed = 14}, Ease = "linear"})
		hold(ctx, actor, face(to, eyes(entry) - to), {Tilt = 0.8, LookAt = eyes(entry)}, 0.7)
		back(1.4)
	end)
	return true
end}

---------------------------------------------------------------------
-- 7. Tres carros: el de los faros, cada vez mas cerca. En el tercero ya no esta detras de la cerca
---------------------------------------------------------------------
-- El invitado de los faros lo anima YardClient: sube desde detras de la cerca y se agacha antes de que se vaya la luz
local function carPass(guestX, guestZ)
	local yard = yardPart()
	yard:SetAttribute("CarGuest", guestX)
	yard:SetAttribute("CarGuestZ", guestZ)
	yard:SetAttribute("CarPass", (yard:GetAttribute("CarPass") or 0) + 1)
end

SCARES.Cars = {Tier = 2, MinNight = 2, Run = function(entry, ctx)
	carPass(12, 41)
	task.wait(1.1)
	glance(entry, V(12, 9, 38), 1.8, 0.7)
	if not pause(ctx, 5.4) then
		return true
	end
	carPass(14.5, 38.4)
	if not pause(ctx, 5) then
		return true
	end
	withActor("Smiler", function(actor, back)
		soundAt("DoorOpen", V(15, 9, 37), {Volume = 0.6, PlaybackSpeed = 1.3})
		local spot = MonsterNav.ClimbIn(actor, V(14.5, 0, 34.4), V(-0.3, 0, -1))
		carPass(false)
		local grin = os.clock() + 1.6
		local at = spot
		-- Si le dan la espalda, avanza a saltos; si lo miran, no se mueve
		local result = nil
		local stop = os.clock() + 11
		while os.clock() < stop and ctx.Keep() and ctx.Calm() and not result do
			local who, d = nearest(at.Position)
			if not who then
				result = "alone"
			elseif d < 5 then
				result = "close"
			elseif os.clock() > grin and not lookedAt(at.Position, 0.35) then
				grin = os.clock() + 1.3
				local dir = (flat(who.Root.Position) - flat(at.Position)).Unit
				local to = flat(at.Position) + dir * 3.2
				if MonsterNav.IsFree(to, 1.1, {actor.Model}) then
					local nextAt = face(to, dir)
					MonsterNav.Move(actor, at, nextAt, 0.3, {From = {Crouch = 0.7}, To = {Crouch = 0.3 + math.random() * 0.5, Tilt = math.random() - 0.5}})
					at = nextAt
				end
			else
				hold(ctx, actor, at, {Crouch = 0.6, Tilt = 0.6, LookAt = eyes(who)}, 0.2)
			end
		end
		if result == "close" then
			local who = nearest(at.Position) or entry
			Sounds.Play("SmilerLaugh", actor.Anchor(), {Volume = 0.6})
			glance(who, at.Position + V(0, 6, 0), 0.8, 1)
			soundAt("Stinger", at.Position, {Volume = 0.6})
			hold(ctx, actor, at, {Tilt = 0.9, LookAt = eyes(who)}, 0.6)
		else
			hold(ctx, actor, at, {Reach = 0.5, Tilt = -0.4, LookAt = if nearest(at.Position) then eyes((nearest(at.Position))) else nil}, 0.8)
		end
		back(1.2)
	end)
	return true
end}

---------------------------------------------------------------------
-- 8. La lampara que barre: Pete avanza cuando la luz se va para el otro lado (a quien anda solo)
---------------------------------------------------------------------
SCARES.Lamp = {Tier = 2, MinNight = 2, Run = function(entry, ctx)
	if #outside() ~= 1 then
		return false
	end
	local yard = yardPart()
	yard:SetAttribute("LampGust", 3)
	soundAt("DoorOpen", V(14.5, 10, 23), {Volume = 0.4, PlaybackSpeed = 0.8})
	withActor("Smiler", function(actor, back)
		local at = MonsterNav.ClimbIn(actor, V(11.5, 0, 35), V(0, 0, -1), {Quiet = true})
		local nextStep, stop, lightFor, result = os.clock() + 2, os.clock() + 14, 0, nil
		while os.clock() < stop and ctx.Keep() and ctx.Calm() and not result do
			local d = (flat(entry.Root.Position) - flat(at.Position)).Magnitude
			lightFor += if lit(at.Position) > 0 then 0.1 else 0
			if not isOut(entry) then
				result = "inside"
			elseif lightFor > 1.6 then
				result = "lit"
			elseif d < 5.5 then
				result = "close"
			elseif os.clock() > nextStep and not lookedAt(at.Position, 0.5) then
				nextStep = os.clock() + 1.4
				local dir = (flat(entry.Root.Position) - flat(at.Position)).Unit
				local to = flat(at.Position) + dir * 3.6
				if MonsterNav.IsFree(to, 1.1, {actor.Model}) then
					local nextAt = face(to, dir)
					local pose = R.Pick({{Crouch = 0.8}, {Reach = 0.6}, {Tilt = 0.9}, {Tilt = -0.9, Crouch = 0.3}})
					MonsterNav.Move(actor, at, nextAt, 0.24, {To = pose})
					at = nextAt
				else
					result = "inside"
				end
			else
				hold(ctx, actor, at, {Tilt = 0.5, Frozen = true, LookAt = eyes(entry)}, 0.1)
			end
		end
		if result == "close" then
			lights(false)
			soundAt("ScareHit", at.Position + V(0, 5, 0), {Volume = 0.55})
			task.wait(0.35)
			lights(true)
			hold(ctx, actor, at, {Tilt = 1, LookAt = eyes(entry)}, 0.6)
		elseif result == "lit" then
			hold(ctx, actor, at, {Cower = 1}, 0.6)
		end
		yard:SetAttribute("LampGust", nil)
		back(1.4)
	end)
	yard:SetAttribute("LampGust", nil)
	return true
end}

---------------------------------------------------------------------
-- 9. Cierran desde adentro (todos afuera): Tomas se asoma por la puerta, los mira y la cierra con cuidado
---------------------------------------------------------------------
SCARES.Inside = {Tier = 2, MinNight = 2, Run = function(_, ctx)
	local alive = PlayerService.Alive()
	if #alive == 0 or #outside() < #alive or not StoreService.IsYardDoorOpen() then
		return false
	end
	local door = StoreService.YardDoorPoint()
	if not door then
		return false
	end
	local actor, fix = actorOf("MrBag"), MonsterNav.NewFix()
	local ok, err = pcall(function()
		StoreService.Flicker(8)
		-- Sale de un lado del marco, donde desde afuera no se ve
		local hidden = V(door.X - 6, 0, 17.4)
		local frame = V(door.X, 0, 17.6)
		actor.Pose(face(hidden, V(1, 0, 0)), {Crouch = 0.5})
		actor.Show()
		MonsterNav.Move(actor, face(hidden, V(1, 0, 0)), face(frame, V(1, 0, 0)), 1.7, {From = {Crouch = 0.5}, To = {Crouch = 0.6}})
		MonsterNav.Move(actor, face(frame, V(1, 0, 0)), face(frame, V(0, 0, 1)), 0.7, {From = {Crouch = 0.6}, To = {Crouch = 0.55}})
		for _, entry in ipairs(outside()) do
			glance(entry, frame + V(0, 6, 0), 1.6, 0.8)
		end
		local who = nearest(frame)
		hold(ctx, actor, face(frame, V(0, 0, 1)), {Crouch = 0.55, Tilt = 0.5, LookAt = who and eyes(who) or nil}, 1.6)
		if ctx.Keep() and ctx.Calm() then
			StoreService.SetYardDoor(false)
			Sounds.Play("DoorClose", StoreService.YardDoorPart(), {Volume = 0.5, PlaybackSpeed = 0.8})
		end
		-- Ya a puerta cerrada, se va por el ducto. Quien abra enseguida lo ve de espaldas
		task.spawn(function()
			if pause(ctx, 5) and not StoreService.IsYardDoorOpen() then
				Sounds.Play("Knock", StoreService.YardDoorPart(), {Volume = 0.7})
			end
		end)
		MonsterNav.Leave(actor, frame, V(0, 0, -1), fix, {Speed = 9, Kinds = {"Vent"}, Pose = {Crouch = 0.4}})
	end)
	actor.Destroy()
	MonsterNav.Restore(fix)
	if not ok then
		warn("YardScares inside: " .. tostring(err))
	end
	return true
end}

---------------------------------------------------------------------
-- 10. Suena el telefono de la tienda: quien contesta puede salvar al que esta afuera
---------------------------------------------------------------------
SCARES.Call = {Tier = 2, MinNight = 3, Run = function(entry, ctx)
	local inside = {}
	for _, e in ipairs(PlayerService.Alive()) do
		if StoreService.RegionOf(e.Root.Position) == "Shop" then
			table.insert(inside, e)
		end
	end
	local phone = workspace.Store:FindFirstChild("Phone")
	if #inside == 0 or not phone or phone:GetAttribute("Busy") then
		return false
	end
	local anchor = Instance.new("Part")
	anchor.Name, anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = "PhoneCall", true, false, false, false
	anchor.Transparency, anchor.Size = 1, Vector3.one * 0.4
	anchor.CFrame = CFrame.new(V(19.2, 5, 1.5))
	anchor.Parent = workspace
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText, prompt.ObjectText, prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = "Answer", "Phone", 0.2, 8, false
	prompt.Parent = anchor
	local answered = nil
	prompt.Triggered:Connect(function(player)
		answered = answered or player
	end)
	for _ = 1, 4 do
		for _ = 1, 3 do
			if not answered then
				Sounds.Play("CustomerBell", anchor, {Volume = 0.6, PlaybackSpeed = 1.5})
				pause(ctx, 0.45, function()
					return answered ~= nil
				end)
			end
		end
		if answered or not pause(ctx, 1.4, function()
			return answered ~= nil
		end) then
			break
		end
	end
	prompt:Destroy()
	task.delay(8, function()
		anchor:Destroy()
	end)
	if not answered or not ctx.Calm() then
		return true -- colgaron
	end
	ScareEvent:FireClient(answered, "voice", "Y_1", "Tell your friend: don't move. She only hears.")
	if not pause(ctx, 3) or not isOut(entry) then
		return true
	end
	withActor("Listener", function(actor, back)
		local spot = MonsterNav.ClimbIn(actor, V(27.4, 0, 34.6), V(-1, 0, -0.6))
		local before = flat(entry.Root.Position)
		local goal = before + (flat(spot.Position) - before).Unit * 5.5
		local pos, dir = MonsterNav.Walk(actor, spot.Position, spot.LookVector, goal, 6, {Time = 6, Reach = 1, Abort = function()
			return not ctx.Calm() or not isOut(entry)
		end})
		local last, stop = flat(entry.Root.Position), os.clock() + 4
		local moved = hold(ctx, actor, face(pos, dir), function()
			return {Tilt = math.sin(os.clock() * 1.3) * 0.7, LookAt = eyes(entry)}
		end, 4, function()
			local p = flat(entry.Root.Position)
			local d = (p - last).Magnitude
			last = p
			return d > 0.12 and os.clock() < stop
		end)
		if moved then
			hold(ctx, actor, face(pos, flat(entry.Root.Position) - pos), {Push = 1, LookAt = eyes(entry)}, 0.7)
			Sounds.Play("CarlaChatter", actor.Anchor(), {Volume = 1})
			PlayerService.AddNoise(entry.Player, 1, 5)
		end
		back(if moved then 1.6 else 1)
	end)
	return true
end}

---------------------------------------------------------------------
-- 11. El porton: tres sacudidas y sale alguien. El aviso de la nota del carrito
---------------------------------------------------------------------
-- La hoja gira sobre su bisagra. Grados: 38 = entreabierta hacia el patio, como siempre; -92 = abierta hacia lo oscuro
local AJAR, WIDE = 38, -92
local function swingGate(leaf, degrees, seconds)
	local hinge, closed = leaf:GetAttribute("Hinge"), leaf:GetAttribute("Closed")
	local from = leaf:GetAttribute("Angle") or AJAR
	leaf:SetAttribute("Angle", degrees)
	local t0 = os.clock()
	repeat
		RunService.Heartbeat:Wait()
		local k = math.min(1, (os.clock() - t0) / seconds)
		local e = k * k * (3 - 2 * k)
		leaf.CFrame = hinge * CFrame.Angles(0, math.rad(from + (degrees - from) * e), 0) * closed
	until k >= 1
end

SCARES.Gate = {Tier = 3, Once = true, Run = function(entry, ctx)
	local leaf = yardPart("Fence", "GateLeaf")
	local gate = yardPart("Fence", "Gate")
	if not gate then
		return false
	end
	local far = workspace.Store.Lights:FindFirstChild("YardFarBulb", true)
	for i = 1, 3 do
		Sounds.Play("MetalPound", gate, {Volume = 0.35 + i * 0.18, PlaybackSpeed = 0.9, Duration = 0.9})
		task.spawn(MonsterNav.Shake, leaf or gate, 0.7, 0.05 + i * 0.05)
		if i == 2 and far then
			Sounds.Play("Zap", far, {Volume = 0.4})
		end
		for _, e in ipairs(outside()) do
			glance(e, gate.Position + V(0, 1, 0), 1, 0.35 + i * 0.15)
		end
		if not pause(ctx, 3.6) then
			return true
		end
	end
	-- Se abre sola hacia lo oscuro y no sale nadie. Un segundo despues, si
	if leaf then
		Sounds.Play("DoorOpen", gate, {Volume = 0.9, PlaybackSpeed = 0.55})
		swingGate(leaf, WIDE, 2.4)
		if not pause(ctx, 1.1) then
			swingGate(leaf, AJAR, 0.8)
			return true
		end
	end
	local actor = actorOf("MrBag")
	local hiding = V(31, 0, 43.4)
	local ok, err = pcall(function()
		-- Del fondo del hueco (negro) sale de lado, agachado, y se endereza ya dentro
		actor.Pose(face(hiding, V(0, 0, -1)), {Crouch = 0.9})
		actor.Show()
		Sounds.Play("TomasBreath", actor.Anchor(), {Volume = 1, PlaybackSpeed = 0.85})
		local mouth, yardIn, open = V(31, 0, 38), V(29.2, 0, 34.8), V(27.5, 0, 30.8) -- open: ya fuera de las tarimas y las bolsas
		MonsterNav.Path(actor, face(hiding, V(0, 0, -1)), {Crouch = 0.9}, {
			{At = face(mouth, V(-0.3, 0, -1)), T = 1.5, Pose = {Crouch = 0.9, Reach = 0.3}},
			{At = face(yardIn, V(-1, 0, -0.6)), T = 1.1, Pose = {Crouch = 0.6}},
			{At = face(open, V(-1, 0, -0.6)), T = 1.1, Pose = {Crouch = 0.3}},
		})
		local at = face(open, V(-1, 0, -0.6))
		local lightFor, untilTime, result = 0, os.clock() + 14, nil
		while os.clock() < untilTime and ctx.Keep() and ctx.Calm() and not result do
			local who, d = nearest(at.Position)
			local beams = lit(at.Position)
			lightFor = math.max(0, lightFor + (if beams >= 2 then 0.35 elseif beams == 1 then 0.1 else -0.03))
			if lightFor > 3 then
				result = "lit"
			elseif not who then
				result = "inside"
			elseif d < 6.5 then
				result = "close"
			else
				-- Avanza despacio hacia el mas cercano, mirandolo; con luz encima se frena
				local dir = (flat(who.Root.Position) - flat(at.Position)).Unit
				local to = flat(at.Position) + dir * (if beams > 0 then 0.12 else 0.42)
				local nextAt = if MonsterNav.IsFree(to, 1, {actor.Model}) then face(to, dir) else face(flat(at.Position), dir)
				MonsterNav.Move(actor, at, nextAt, 0.1, {Ease = "linear", From = {Crouch = 0.2, LookAt = eyes(who)}, To = {Crouch = 0.2, LookAt = eyes(who)}})
				at = nextAt
			end
		end
		if result == "close" then
			local who = nearest(at.Position)
			lights(false)
			soundAt("ScareHit", at.Position + V(0, 5, 0), {Volume = 0.7})
			if who then
				glance(who, at.Position + V(0, 7, 0), 1, 1)
				PlayerService.AddNoise(who.Player, 1, 6)
				hold(ctx, actor, at, {Reach = 1, Push = 1, LookAt = eyes(who)}, 0.8)
			end
			lights(true)
		elseif result == "lit" then
			hold(ctx, actor, at, {Cower = 1}, 0.8)
		elseif result == "inside" then
			-- Nadie afuera: llega hasta la puerta, pone la mano y se regresa
			local door = StoreService.YardDoorPoint()
			if door and not StoreService.IsYardDoorOpen() then
				local pos, dir = MonsterNav.Walk(actor, at.Position, at.LookVector, V(door.X, 0, 24.2), 7, {Time = 6, Reach = 1})
				at = face(pos, V(0, 0, -1))
				MonsterNav.Move(actor, face(pos, dir), at, 0.4, {To = {Reach = 0.4}})
				hold(ctx, actor, at, {Reach = 0.6, Push = 0.3}, 1.4)
				Sounds.Play("Knock", StoreService.YardDoorPart(), {Volume = 0.8})
				hold(ctx, actor, at, {Reach = 0.6, Tilt = 0.5}, 1.8)
			end
		end
		-- Vuelve al hueco por donde vino
		local pos, dir = MonsterNav.Walk(actor, at.Position, at.LookVector, open, 9, {Time = 6, Reach = 1.2})
		MonsterNav.Path(actor, face(pos, dir), {Crouch = 0.4}, {
			{At = face(yardIn, V(0.3, 0, 1)), T = 0.8, Pose = {Crouch = 0.5}},
			{At = face(mouth, V(0, 0, 1)), T = 0.8, Pose = {Crouch = 0.8}},
			{At = face(hiding, V(0, 0, 1)), T = 1, Pose = {Crouch = 0.9}},
		})
	end)
	actor.Destroy()
	if leaf then
		swingGate(leaf, AJAR, 0.7)
		Sounds.Play("MetalHit", gate, {Volume = 0.7, PlaybackSpeed = 0.8})
	end
	lights(true)
	if not ok then
		warn("YardScares gate: " .. tostring(err))
	end
	return true
end}

---------------------------------------------------------------------
-- 12 a 14. Los sencillos: un carro, la puerta que se azota, y nada
---------------------------------------------------------------------
SCARES.Car = {Tier = 1, Run = function(entry, ctx)
	-- Frente al jugador, sin quedar tapado por el arbol ni el poste
	local x = math.clamp(entry.Root.Position.X, 10.5, 14)
	carPass(x)
	task.wait(1.1)
	glance(entry, V(x, 9, 38), 1.8, 0.7)
	pause(ctx, 2.6)
	return true
end}

SCARES.Door = {Tier = 2, Run = function(entry, ctx)
	if not StoreService.IsYardDoorOpen() then
		return false
	end
	StoreService.SetYardDoor(false)
	local door = StoreService.YardDoorPart()
	glance(entry, door.Position, 1.1, 0.7)
	pause(ctx, 0.9)
	lights(false)
	Sounds.Play("DoorPound", door, {Volume = 0.9})
	task.wait(2.2)
	lights(true)
	return true
end}

SCARES.Nothing = {Tier = 1, Run = function(entry, ctx)
	local at = V(23, 1, 36)
	soundAt("BinOpen", at, {Volume = 0.7})
	glance(entry, at, 0.9, 0.6)
	pause(ctx, 1.2)
	soundAt("Footstep", at, {Volume = 1})
	return true
end}

---------------------------------------------------------------------
-- Quien sale, cuanto lleva y que le toca
---------------------------------------------------------------------
local busy, last = false, nil
local used = {}        -- [nombre] = veces en la partida
local tonight = {}     -- [nombre] = true esta noche
local since = {}       -- [Player] = {T = segundos afuera, Left = cuando entro}
local nextAt = 0

local function pick(ctx, tier, entry)
	local pool = {}
	for name, s in pairs(SCARES) do
		if name ~= last and s.Tier <= tier and ctx.Night >= (s.MinNight or 1) and not (s.Once and used[name]) and not (tonight[name] and s.Tier > 1) then
			-- Los del nivel que toca pesan mas; los ya vistos, menos
			table.insert(pool, {Name = name, Weight = (if s.Tier == tier then 3 else 0.8) / (1 + (used[name] or 0))})
		end
	end
	table.sort(pool, function(a, b)
		return a.Name < b.Name
	end)
	if not used.Cart and tier == 1 and entry then
		table.insert(pool, 1, {Name = "Cart", Weight = 12})
	end
	return pool
end

local function run(name, entry, ctx)
	local ok, did = pcall(SCARES[name].Run, entry, ctx)
	if not ok then
		warn("YardScares " .. name .. ": " .. tostring(did))
		lights(true)
	end
	if ok and did then
		used[name] = (used[name] or 0) + 1
		tonight[name] = true
		last = name
		if ctx.OnEvent then
			ctx.OnEvent()
		end
		return true
	end
	return false
end

local function start(tier, entry, ctx)
	busy = true
	local pool = pick(ctx, tier, entry)
	for _ = 1, 4 do
		local chosen = R.Weighted(pool)
		if not chosen or not isOut(entry) or not ctx.Calm() then
			break
		end
		if run(chosen.Name, entry, ctx) then
			break
		end
		for i = #pool, 1, -1 do
			if pool[i].Name == chosen.Name then
				table.remove(pool, i)
			end
		end
	end
	busy = false
	nextAt = os.clock() + R.Number(W.Gap[1], W.Gap[2])
end

function YardScares.Watch(ctx)
	table.clear(tonight)
	table.clear(since)
	nextAt = 0
	while ctx.Keep() do
		task.wait(0.5)
		local now = os.clock()
		local longest, who = 0, nil
		for _, entry in ipairs(PlayerService.Alive()) do
			local s = since[entry.Player]
			if StoreService.RegionOf(entry.Root.Position) == "Yard" then
				if not s or (s.Left and now - s.Left > W.Forget) then
					s = {T = 0}
					since[entry.Player] = s
				end
				s.Left = nil
				if ctx.Calm() then
					s.T += 0.5
				end
				if s.T > longest then
					longest, who = s.T, entry
				end
			elseif s and not s.Left then
				s.Left = now
			end
		end
		if who and not busy and ctx.Calm() and now >= nextAt and longest >= W.First then
			local tier = if longest >= W.Tiers[2] then 3 elseif longest >= W.Tiers[1] then 2 else 1
			task.spawn(start, tier, who, ctx)
			task.wait(0.1)
		end
	end
end

-- Al terminar una tarea de afuera: a veces adelanta lo siguiente
function YardScares.Outdoor(player, ctx)
	if busy or not ctx or not ctx.Keep() or not ctx.Calm() then
		return
	end
	if R.Chance(Config.Dread.Outdoor) then
		nextAt = math.min(nextAt, os.clock() + R.Number(0.4, 2))
		local s = since[player]
		if s then
			s.T = math.max(s.T, W.First)
		end
	end
end

function YardScares.Play(name, ctx)
	local entry = PlayerService.Alive()[1]
	if not entry or not SCARES[name] then
		return "nobody or unknown"
	end
	busy = true -- para que no se le encime el que tocaba
	local did = run(name, entry, ctx)
	busy, nextAt = false, os.clock() + W.Gap[2]
	return name .. " " .. tostring(did)
end

function YardScares.Reset()
	busy, last, nextAt = false, nil, 0
	table.clear(used)
	table.clear(tonight)
	table.clear(since)
end

return YardScares
