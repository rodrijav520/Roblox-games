-- ChoreService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > ChoreService
-- Tareas de la tienda entre clientes (Config.Chores). Cada una deja un cambio chico en el mundo (un charco, el telefono
-- sonando, el congelador abierto) con un ProximityPrompt encima; al terminarla el cambio desaparece.
-- Salen repartidas en la noche, pocas a la vez. No muestran textos: el cliente lee state.Chores.
--
--   ChoreService.StartNight(count, onDone(player, chore), {Length, Paused()})   ChoreService.Stop()
--   ChoreService.List() -> {{Id, Name, Done}}   ChoreService.OnChanged(fn)
--   ChoreService.Nudge(id?) -> bool (saca una ya)   ChoreService.CanNudge()   ChoreService.IsActive(id)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Modules = ServerScriptService:WaitForChild("Modules")
local GameRandom = require(Modules:WaitForChild("GameRandom"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local AnomalyService = require(Modules:WaitForChild("AnomalyService"))

local ChoreService = {}
local R = GameRandom

local store = workspace:WaitForChild("Store")

local night = nil        -- {OnDone, Paused, List, Active = {[id] = job}, Left, NextAt, Interval, Total}
local changed = nil
local folder = nil

local function notifyChanged()
	if changed then
		changed()
	end
end

function ChoreService.OnChanged(fn)
	changed = fn
end

---------------------------------------------------------------------
-- Ayudantes del mundo
---------------------------------------------------------------------
-- Busca un objeto del mapa por su ruta dentro de Workspace.Store ({"Clutter", "TrashCan"})
local function find(...)
	local inst = store
	for _, name in ipairs({...}) do
		inst = inst and inst:FindFirstChild(name)
	end
	return inst
end

-- Centro y tamano de un objeto del mapa; si no esta, el respaldo
local function boxOf(inst, fallback, fallbackSize)
	if inst and inst:IsA("BasePart") then
		return inst.Position, inst.Size
	elseif inst and inst:IsA("Model") then
		local cf, size = inst:GetBoundingBox()
		return cf.Position, size
	end
	return fallback, fallbackSize or Vector3.one
end

local function choreFolder()
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "ChoreProps"
		folder.Parent = workspace
	end
	return folder
end

-- Pieza de adorno: no choca, no se puede clicar (los reportes pasan de largo) ni hace sombra
local function piece(parent, size, cf, color, props)
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function hidden(parent, position)
	return piece(parent, Vector3.new(0.2, 0.2, 0.2), CFrame.new(position), Color3.new(), {Transparency = 1})
end

local function disc(parent, diameter, height, position, color, props)
	local p = piece(parent, Vector3.new(height, diameter, diameter), CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)), color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function sound(part, name, opts)
	Sounds.Play(name, part, opts)
end

local function prompt(job, part, actionText, objectText, fn)
	local p = Instance.new("ProximityPrompt")
	p.Name = "ChorePrompt"
	p.ActionText = actionText
	p.ObjectText = objectText
	p.HoldDuration = job.Def.Time or 1
	p.MaxActivationDistance = 8
	p.RequiresLineOfSight = false
	p.Parent = part
	p.Triggered:Connect(function(player)
		if job.Gone or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
			return
		end
		fn(player)
	end)
	return p
end

---------------------------------------------------------------------
-- Cada tarea: Build(job) arma el cambio y su prompt. job = {Def, Folder, Cleanup = {}, Finish(player)}
---------------------------------------------------------------------
local builders = {}

builders.Mop = {
	Done = "PaperRustle",
	Build = function(job)
		local spots = {}
		for i = 1, 6 do
			local marker = find("Markers", "FloorSpot" .. i)
			if marker then
				table.insert(spots, marker.Position)
			end
		end
		local base = R.Pick(spots) or Vector3.new(4.4, 0, 7)
		local pos = Vector3.new(base.X + R.Number(-1, 1), 0, base.Z + R.Number(-1, 1))
		local soda = Color3.fromRGB(150, 82, 34)
		local wet = {Transparency = 0.25, Reflectance = 0.12}
		disc(job.Folder, 2.8, 0.05, pos + Vector3.new(0, 0.05, 0), soda, wet)
		for _ = 1, 4 do
			disc(job.Folder, R.Number(0.6, 1.4), 0.04, pos + Vector3.new(R.Number(-1.7, 1.7), 0.06, R.Number(-1.7, 1.7)), soda, wet)
		end
		local cup = piece(job.Folder, Vector3.new(0.85, 0.5, 0.5), CFrame.new(pos + Vector3.new(1.2, 0.3, -0.6)) * CFrame.Angles(0, R.Number(0, 6), 0), Color3.fromRGB(240, 236, 224))
		cup.Shape = Enum.PartType.Cylinder
		prompt(job, hidden(job.Folder, pos + Vector3.new(0, 1.4, 0)), "Mop", "Spill", job.Finish)
	end,
}

builders.Restock = {
	Done = "PaperRustle",
	Build = function(job)
		local g = find("Gondolas", "Gondola" .. R.Int(1, 2))
		local center, size = boxOf(g and g:FindFirstChild("Collision"), Vector3.new(-0.4, 2.6, 7.15), Vector3.new(2.4, 5.2, 9.1))
		local side = if R.Chance(0.5) then 1 else -1
		local pos = Vector3.new(center.X + side * (size.X / 2 + 0.75), 0, center.Z + R.Number(-0.3, 0.3) * size.Z)
		local card = Color3.fromRGB(164, 122, 74)
		local mat = {Material = Enum.Material.Cardboard}
		piece(job.Folder, Vector3.new(1.2, 0.8, 1.5), CFrame.new(pos + Vector3.new(0, 0.4, 0)), card, mat)
		-- Solapas abiertas y latas asomando
		for _, s in ipairs({-1, 1}) do
			piece(job.Folder, Vector3.new(1.2, 0.05, 0.55), CFrame.new(pos + Vector3.new(0, 0.85, s * 0.95)) * CFrame.Angles(math.rad(-22 * s), 0, 0), card, mat)
		end
		local colors = {Color3.fromRGB(190, 50, 40), Color3.fromRGB(230, 180, 40), Color3.fromRGB(50, 110, 170)}
		for i = 0, 5 do
			disc(job.Folder, 0.42, 0.5, pos + Vector3.new(-0.27 + (i % 2) * 0.54, 0.9, -0.46 + math.floor(i / 2) * 0.46), R.Pick(colors), {Material = Enum.Material.Metal})
		end
		prompt(job, hidden(job.Folder, pos + Vector3.new(0, 1.5, 0)), "Restock", "Delivery box", job.Finish)
	end,
}

-- Dos pasos: se toma la bolsa junto al bote y se deja junto a la puerta de atras
builders.Trash = {
	Done = "BagRustle",
	Build = function(job)
		local canPos = boxOf(find("Clutter", "TrashCan"), Vector3.new(-10.4, 0.8, -6.95))
		local home = CFrame.new(canPos.X, 0.6, canPos.Z + 1.25)
		local mat = find("BackDoorMat") or find("Decor", "BackDoorMat") or store:FindFirstChild("BackDoorMat", true)
		local matPos = boxOf(mat, Vector3.new(14.5, 0, 18.6))
		local black = Color3.fromRGB(26, 30, 28)
		local bag = piece(job.Folder, Vector3.new(1.15, 1.15, 1.15), home, black, {Material = Enum.Material.Fabric})
		bag.Shape = Enum.PartType.Ball
		bag.Massless = true
		local knot = piece(job.Folder, Vector3.new(0.3, 0.35, 0.3), home * CFrame.new(0, 0.65, 0), black, {Material = Enum.Material.Fabric})
		knot.Massless = true
		local carrier, weld = nil, nil
		local takeSpot = hidden(job.Folder, home.Position + Vector3.new(0, 1, 0))
		local dropSpot = hidden(job.Folder, Vector3.new(matPos.X, 1.6, matPos.Z))
		local take, drop

		local function putBack()
			carrier = nil
			if weld then
				weld:Destroy()
				weld = nil
			end
			bag.Anchored, knot.Anchored = true, true
			bag.CFrame = home
			knot.CFrame = home * CFrame.new(0, 0.65, 0)
			take.Enabled, drop.Enabled = true, false
		end

		take = prompt(job, takeSpot, "Take bag", "Trash", function(player)
			local char = player.Character
			local hand = char and (char:FindFirstChild("LeftHand") or char:FindFirstChild("HumanoidRootPart"))
			if carrier or not hand then
				return
			end
			carrier = player
			take.Enabled, drop.Enabled = false, true
			bag.CFrame = hand.CFrame * CFrame.new(0, -0.7, 0)
			knot.CFrame = bag.CFrame * CFrame.new(0, 0.65, 0)
			local knotWeld = Instance.new("WeldConstraint")
			knotWeld.Part0, knotWeld.Part1 = bag, knot
			knotWeld.Parent = knot
			weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = hand, bag
			weld.Parent = bag
			bag.Anchored, knot.Anchored = false, false
			sound(bag, "BagRustle", {Volume = 0.4, Duration = 1})
			PlayerService.AddNoise(player, 0.5, 1)
			-- Si quien la lleva cae, sale o se reinicia, la bolsa vuelve a su lugar
			task.spawn(function()
				while not job.Gone and carrier == player do
					if not player.Parent or player.Character ~= char or PlayerService.IsCaught(player) or not bag.Parent then
						if not job.Gone and bag.Parent and knot.Parent then
							knotWeld:Destroy()
							putBack()
						else
							job.Abort()
						end
						return
					end
					task.wait(0.3)
				end
			end)
		end)
		drop = prompt(job, dropSpot, "Drop bag", "Trash", function(player)
			if player == carrier then
				job.Finish(player)
			end
		end)
		drop.HoldDuration = 0.5
		drop.Enabled = false
	end,
}

builders.Coffee = {
	Done = "FlashClick",
	Build = function(job)
		local pos, size = boxOf(find("Clutter", "CoffeeStation", "CoffeeMachine"), Vector3.new(-13.05, 3.7, -6.85), Vector3.new(0.9, 1.4, 0.9))
		local front = pos + Vector3.new(0, 0, size.Z / 2 + 0.05)
		-- Taza vacia esperando y una luz chiquita en la cafetera
		disc(job.Folder, 0.36, 0.42, front + Vector3.new(-0.55, -size.Y / 2 + 0.22, 0.05), Color3.fromRGB(230, 226, 214))
		piece(job.Folder, Vector3.new(0.34, 0.6, 0.22), CFrame.new(front + Vector3.new(0.6, -size.Y / 2 + 0.3, -0.1)) * CFrame.Angles(0, 0.3, 0), Color3.fromRGB(96, 60, 36), {Material = Enum.Material.Fabric})
		local led = piece(job.Folder, Vector3.new(0.14, 0.14, 0.05), CFrame.new(front + Vector3.new(0.2, -0.1, 0)), Color3.fromRGB(255, 160, 40), {Material = Enum.Material.Neon})
		task.spawn(function()
			while not job.Gone and led.Parent do
				led.Transparency = if led.Transparency > 0.5 then 0 else 0.85
				task.wait(0.6)
			end
		end)
		prompt(job, hidden(job.Folder, front + Vector3.new(0, 0.3, 0.3)), "Brew", "Coffee machine", job.Finish)
	end,
}

-- La lampara zumba y suelta chispas (no parpadea: el parpadeo es la pista de las anomalias)
builders.Lamp = {
	Done = "LightZap",
	Build = function(job)
		local pos = boxOf(find("Lights", "DeskLampBulb") or find("Office", "DeskLamp"), Vector3.new(17.3, 4.2, -7.0))
		local spot = hidden(job.Folder, pos)
		Sounds.Loop("LampBuzz", spot, {Volume = 0.55, PlaybackSpeed = 1.6})
		local sparks = Instance.new("ParticleEmitter")
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 130))
		sparks.LightEmission = 1
		sparks.Size = NumberSequence.new(0.12, 0)
		sparks.Lifetime = NumberRange.new(0.2, 0.45)
		sparks.Speed = NumberRange.new(2, 4)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Acceleration = Vector3.new(0, -12, 0)
		sparks.Rate = 7
		sparks.Parent = spot
		prompt(job, spot, "Tap", "Loose lamp", job.Finish)
	end,
}

builders.Phone = {
	Done = "FlashClick",
	Blocked = function()
		return AnomalyService.IsActive("Phone")
	end,
	Build = function(job)
		local pos = boxOf(find("Phone"), Vector3.new(19.8, 4.8, 1.5))
		local spot = hidden(job.Folder, pos + Vector3.new(-0.6, 0, 0))
		local led = piece(job.Folder, Vector3.new(0.12, 0.16, 0.16), CFrame.new(pos + Vector3.new(-0.35, 0.95, 0)), Color3.fromRGB(255, 60, 50), {Material = Enum.Material.Neon})
		task.spawn(function()
			while not job.Gone and spot.Parent do
				for _ = 1, 2 do
					led.Transparency = 0
					sound(spot, "CustomerBell", {PlaybackSpeed = 1.55, Volume = 0.55, Duration = 1.1})
					task.wait(0.22)
					led.Transparency = 0.85
					task.wait(0.1)
					if job.Gone then
						return
					end
				end
				task.wait(2.4)
			end
		end)
		prompt(job, spot, "Answer", "Phone", job.Finish)
	end,
}

builders.Window = {
	Done = "PaperRustle",
	Build = function(job)
		local pos = boxOf(find("WindowGlass"), Vector3.new(0, 4.65, -7.9))
		local x = R.Number(-2.5, 2.5)
		for _ = 1, 6 do
			local d = R.Number(0.5, 1.3)
			local smudge = piece(job.Folder, Vector3.new(0.02, d, d), CFrame.new(x + R.Number(-1.2, 1.2), pos.Y + R.Number(-1.2, 0.7), pos.Z + 0.08) * CFrame.Angles(0, math.rad(90), 0),
				Color3.fromRGB(196, 190, 170), {Transparency = R.Number(0.4, 0.6)})
			smudge.Shape = Enum.PartType.Cylinder
		end
		prompt(job, hidden(job.Folder, Vector3.new(x, pos.Y - 0.5, pos.Z + 0.4)), "Wipe", "Window", job.Finish)
	end,
}

builders.Freezer = {
	Done = "DoorClose",
	Build = function(job)
		local freezer = find("Decor", "Freezer") or store:FindFirstChild("Freezer", true)
		local pos, size = boxOf(freezer, Vector3.new(-18.45, 1.55, 17.9), Vector3.new(2.6, 3.1, 4.2))
		local top = pos + Vector3.new(0, size.Y / 2, 0)
		-- Si el congelador trae tapas corredizas, una queda abierta
		local lid = freezer and freezer:FindFirstChild("SlidingLid", true)
		if lid then
			local closed = lid.CFrame
			lid.CFrame = closed * CFrame.new(if lid.Size.X >= lid.Size.Z then 1.6 else 0, 0.12, if lid.Size.X >= lid.Size.Z then 0 else 1.6)
			table.insert(job.Cleanup, function()
				lid.CFrame = closed
			end)
		end
		local at, vent = top + Vector3.new(0, 0.6, 0), top
		-- La nevera vertical de hielo (Shop12) tiene puerta: queda entreabierta y el aviso va a la altura del pecho
		local door = freezer and freezer:FindFirstChild("Door")
		local root = freezer and freezer:IsA("Model") and freezer.PrimaryPart
		if door and door:IsA("BasePart") and root then
			local closed = door.CFrame
			local hinge = root.CFrame:PointToWorldSpace(Vector3.new(1.5, 0, -root.Size.Z / 2)) -- bisagras en +X
			door.CFrame = CFrame.new(hinge) * CFrame.Angles(0, math.rad(-25), 0) * CFrame.new(-hinge) * closed
			table.insert(job.Cleanup, function()
				door.CFrame = closed
			end)
			local front = root.Position + root.CFrame.LookVector * (root.Size.Z / 2 + 0.4)
			at = Vector3.new(front.X, 3.8, front.Z)
			vent = Vector3.new(front.X, 4.6, front.Z)
		end
		local mist = piece(job.Folder, Vector3.new(2, 0.1, 2), CFrame.new(vent), Color3.new(), {Transparency = 1})
		local vapor = Instance.new("ParticleEmitter")
		vapor.Color = ColorSequence.new(Color3.fromRGB(215, 232, 245))
		vapor.Size = NumberSequence.new(0.7, 2)
		vapor.Transparency = NumberSequence.new(0.7, 1)
		vapor.Lifetime = NumberRange.new(1.5, 2.4)
		vapor.Speed = NumberRange.new(0.5, 1.2)
		vapor.SpreadAngle = Vector2.new(30, 30)
		vapor.Rate = 8
		vapor.Parent = mist
		prompt(job, hidden(job.Folder, at), "Close", "Freezer", job.Finish)
	end,
}

---------------------------------------------------------------------
-- Reparto en la noche
---------------------------------------------------------------------
local function activeCount()
	local n = 0
	for _ in pairs(night and night.Active or {}) do
		n += 1
	end
	return n
end

-- 1 a la vez con un jugador, 2 con dos o tres, 3 con cuatro
local function maxActive()
	return 1 + math.floor(#PlayerService.MatchPlayers() / 2)
end

local function clearJob(job)
	job.Gone = true
	for _, fn in ipairs(job.Cleanup) do
		fn()
	end
	job.Folder:Destroy()
end

-- Que tarea sale ahora: que no este activa ni estorbada; de preferencia una que no haya salido esta noche
local function choose()
	local fresh, any = {}, {}
	for _, def in ipairs(Config.Chores) do
		local b = builders[def.Id]
		if b and not night.Active[def.Id] and not (b.Blocked and b.Blocked()) then
			if def.Id ~= night.Last then
				table.insert(any, def)
				if not night.Seen[def.Id] then
					table.insert(fresh, def)
				end
			end
		end
	end
	return R.Pick(if #fresh > 0 then fresh else any)
end

local function spawnChore(id)
	local current = night
	if not current then
		return false
	end
	local def = nil
	if id then
		for _, d in ipairs(Config.Chores) do
			if d.Id == id and not current.Active[id] then
				def = d
			end
		end
	else
		def = choose()
	end
	if not def or not builders[def.Id] then
		return false
	end
	local entry = {Id = def.Id, Name = def.Name, Done = false}
	local job = {Def = def, Cleanup = {}, Folder = Instance.new("Folder")}
	job.Folder.Name = def.Id
	job.Folder.Parent = choreFolder()

	job.Finish = function(player)
		if job.Gone or night ~= current then
			return
		end
		local spot = job.Folder:FindFirstChildWhichIsA("BasePart")
		if spot then
			-- El sonido se cuelga de una pieza aparte para que no se corte al borrar la tarea
			local anchor = hidden(choreFolder(), spot.Position)
			sound(anchor, builders[def.Id].Done, {Volume = 0.6})
			task.delay(3, function()
				anchor:Destroy()
			end)
		end
		clearJob(job)
		current.Active[def.Id] = nil
		entry.Done = true
		-- Un respiro antes de la siguiente
		current.NextAt = math.max(current.NextAt, os.clock() + R.Number(3, 8))
		if current.OnDone then
			current.OnDone(player, def)
		end
		notifyChanged()
	end
	-- Se quita sin premio (algo la rompio a medias)
	job.Abort = function()
		if job.Gone or night ~= current then
			return
		end
		clearJob(job)
		current.Active[def.Id] = nil
		local i = table.find(current.List, entry)
		if i then
			table.remove(current.List, i)
		end
		notifyChanged()
	end

	local ok, err = pcall(builders[def.Id].Build, job)
	if not ok then
		warn("Chore " .. def.Id .. " fallo: " .. tostring(err))
		clearJob(job)
		return false
	end
	current.Active[def.Id] = job
	current.Seen[def.Id] = true
	current.Last = def.Id
	current.Left = math.max(0, current.Left - 1)
	table.insert(current.List, entry)
	notifyChanged()
	return true
end

function ChoreService.Stop()
	if night then
		for _, job in pairs(night.Active) do
			clearJob(job)
		end
		night = nil
		notifyChanged()
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
end

function ChoreService.StartNight(count, onDone, opts)
	ChoreService.Stop()
	opts = opts or {}
	local length = opts.Length or Config.NightLength
	local first = R.Number(8, 18)
	local current = {
		OnDone = onDone,
		Paused = opts.Paused,
		List = {},
		Active = {},
		Seen = {},
		Left = math.max(0, math.floor(count or 0)),
		NextAt = os.clock() + first,
		-- Repartidas en el 85% de la noche
		Interval = math.max(8, (length * 0.85 - first) / math.max(1, count or 1)),
	}
	night = current
	notifyChanged()
	task.spawn(function()
		while night == current do
			if current.Left > 0 and os.clock() >= current.NextAt and activeCount() < maxActive() and not (current.Paused and current.Paused()) then
				spawnChore()
				current.NextAt = os.clock() + current.Interval * R.Number(0.6, 1.4)
			end
			task.wait(0.5)
		end
	end)
end

function ChoreService.CanNudge()
	return night ~= nil and night.Left > 0 and activeCount() < maxActive()
end

-- Adelanta la siguiente tarea (la usa el director cuando no pasa nada). Con id, fuerza esa (pruebas).
function ChoreService.Nudge(id)
	if not night or (not id and not ChoreService.CanNudge()) then
		return false
	end
	local ok = spawnChore(id)
	if ok then
		night.NextAt = os.clock() + night.Interval * R.Number(0.6, 1.4)
	end
	return ok
end

function ChoreService.IsActive(id)
	return night ~= nil and night.Active[id] ~= nil
end

function ChoreService.List()
	local list = {}
	for _, e in ipairs(night and night.List or {}) do
		table.insert(list, {Id = e.Id, Name = e.Name, Done = e.Done})
	end
	return list
end

return ChoreService
