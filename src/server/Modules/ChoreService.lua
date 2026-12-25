-- ChoreService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > ChoreService
-- Tareas de la tienda entre clientes (Config.Chores). Cada una deja un cambio chico en el mundo (un charco, el telefono
-- sonando, el congelador abierto) con un ProximityPrompt encima; al terminarla el cambio desaparece.
-- Salen repartidas en la noche, pocas a la vez. No muestran textos: el cliente lee state.Chores.
--
--   ChoreService.StartNight(count, onDone(player, chore), {Night, Length, Paused()})   ChoreService.Stop()
--   ChoreService.OnOutdoor(fn(player, choreId, position))   (tareas del patio, Def.Outdoor en Config.Chores)
--   ChoreService.List() -> {{Id, Name, Done}}   ChoreService.OnChanged(fn)
--   ChoreService.Nudge(id?) -> bool (saca una ya)   ChoreService.CanNudge()   ChoreService.IsActive(id)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Modules = ServerScriptService:WaitForChild("Modules")
local GameRandom = require(Modules:WaitForChild("GameRandom"))
local PlayerService = require(Modules:WaitForChild("PlayerService"))
local AnomalyService = require(Modules:WaitForChild("AnomalyService"))
local StoreService = require(Modules:WaitForChild("StoreService"))
local SpillArt = require(Modules:WaitForChild("SpillArt"))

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

-- Modelo de Assets.Yard (tools/yard) para lo que se lleva en las manos. nil si falta: se arma con piezas
local function carried(parent, name, cf)
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local template = assets and assets:FindFirstChild("Yard") and assets.Yard:FindFirstChild(name)
	if not template then
		return nil
	end
	local p = template:Clone()
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.CFrame = cf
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

local function prompt(job, part, actionText, objectText, fn, outside)
	local p = Instance.new("ProximityPrompt")
	p.Name = "ChorePrompt"
	p.ActionText = actionText
	p.ObjectText = objectText
	p.HoldDuration = job.Def.Time or 1
	p.MaxActivationDistance = 8
	-- Afuera se pide linea de vista: que no se active desde adentro a traves de la pared
	p.RequiresLineOfSight = outside == true
	if outside then
		p:SetAttribute("Outdoor", true)
	end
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

-- Burbujas de espuma donde paso el trapeador (se van solas)
local function foam(position)
	for _ = 1, 3 do
		local size = R.Number(0.14, 0.34)
		local bubble = piece(choreFolder(), Vector3.new(size, size, size), CFrame.new(position + Vector3.new(R.Number(-0.35, 0.35), 0.08, R.Number(-0.35, 0.35))),
			Color3.fromRGB(236, 242, 248), {Transparency = 0.3, Reflectance = 0.15})
		bubble.Shape = Enum.PartType.Ball
		TweenService:Create(bubble, TweenInfo.new(R.Number(0.7, 1.2), Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{CFrame = bubble.CFrame + Vector3.new(0, 0.25, 0), Transparency = 1}):Play()
		task.delay(1.3, function()
			bubble:Destroy()
		end)
	end
end

local function wipe(stain)
	local decal = stain:FindFirstChildOfClass("Decal")
	local goal = if decal then decal else stain
	TweenService:Create(goal, TweenInfo.new(0.35), {Transparency = 1}):Play()
	foam(stain.Position)
end

local function make(_, size, cf, color, props, parent)
	return piece(parent, size, cf, color, props)
end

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
		local function num(a, b)
			return R.Number(a, b)
		end
		local stains = SpillArt.Spill(make, job.Folder, pos, num)

		-- El vaso volcado, su popote y los hielos regados
		local turn = R.Number(0, 6)
		local cupCF = CFrame.new(pos + Vector3.new(1.3, 0.3, -0.7)) * CFrame.Angles(0, turn, 0)
		local cup = piece(job.Folder, Vector3.new(0.9, 0.55, 0.55), cupCF, Color3.fromRGB(236, 232, 220))
		cup.Shape = Enum.PartType.Cylinder
		local band = piece(job.Folder, Vector3.new(0.3, 0.57, 0.57), cupCF, Color3.fromRGB(178, 40, 36))
		band.Shape = Enum.PartType.Cylinder
		local mouth = piece(job.Folder, Vector3.new(0.02, 0.45, 0.45), cupCF * CFrame.new(-0.46, 0, 0), Color3.fromRGB(70, 34, 16))
		mouth.Shape = Enum.PartType.Cylinder
		piece(job.Folder, Vector3.new(0.9, 0.06, 0.06), cupCF * CFrame.new(-0.75, -0.2, 0.3) * CFrame.Angles(0, 0.7, 0), Color3.fromRGB(200, 60, 56))
		for i = 1, 6 do
			local size = R.Number(0.14, 0.27)
			local offset = cupCF:PointToWorldSpace(Vector3.new(-0.5 - R.Number(0.1, 1.1), 0, R.Number(-0.6, 0.6)))
			piece(job.Folder, Vector3.new(size, size * 0.7, size), CFrame.new(offset.X, size * 0.35 + 0.03, offset.Z) * CFrame.Angles(0, i, R.Number(-0.2, 0.2)),
				Color3.fromRGB(210, 232, 244), {Material = Enum.Material.Glass, Transparency = 0.35, Reflectance = 0.15})
		end

		-- Mientras se mantiene el boton se va borrando por partes (hasta 2/3; el resto al terminar)
		local nextStain, wiping = 1, 0
		local mop = prompt(job, hidden(job.Folder, pos + Vector3.new(0, 1.4, 0)), "Mop", "Spill", function(player)
			local left = choreFolder()
			local rest = {}
			for i = nextStain, #stains do
				table.insert(rest, stains[i])
			end
			local fading = Instance.new("Folder")
			fading.Name = "MopFading"
			fading.Parent = left
			for _, p in ipairs(stains) do
				p.Parent = fading
			end
			wiping += 1
			job.Finish(player)
			task.spawn(function()
				for _, p in ipairs(rest) do
					if not p.Parent then
						return
					end
					wipe(p)
					task.wait(0.9 / math.max(1, #rest))
				end
				task.wait(0.5)
				fading:Destroy()
			end)
		end)
		mop.PromptButtonHoldBegan:Connect(function(player)
			if job.Gone or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
				return
			end
			wiping += 1
			local mine = wiping
			local limit = math.floor(#stains * 2 / 3)
			task.spawn(function()
				while wiping == mine and not job.Gone and nextStain <= limit do
					task.wait(math.max(0.03, mop.HoldDuration * 0.7 / math.max(1, limit)))
					if wiping == mine and not job.Gone and nextStain <= limit then
						wipe(stains[nextStain])
						nextStain += 1
					end
				end
			end)
		end)
		mop.PromptButtonHoldEnded:Connect(function()
			wiping += 1
		end)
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

---------------------------------------------------------------------
-- Patio
---------------------------------------------------------------------
local outdoorListeners = {}
-- fn(player, choreId, worldPosition) en el momento en que alguien interactua afuera (tomar o dejar)
function ChoreService.OnOutdoor(fn)
	table.insert(outdoorListeners, fn)
end

local function fireOutdoor(player, id, position)
	for _, fn in ipairs(outdoorListeners) do
		task.spawn(fn, player, id, position)
	end
end

local function yardReady()
	return find("Yard") ~= nil and find("Markers", "YardDumpster") ~= nil
end

local function yardPoint(name, fallback)
	local m = find("Markers", name)
	return if m then m.Position else fallback
end

-- Tomar y dejar: Take en un punto, el objeto va en la mano, Drop en otro. Si quien lo lleva cae, sale o se
-- reinicia, vuelve a su lugar.
-- o = {Main, Extras = {{Part, Offset}}, Home, Grip, Sound, HiddenAtHome,
--      TakeAt, TakeText, DropAt, DropText, Object, TakeOutside, DropOutside, OnDrop(player) (si no, Finish)}
-- Devuelve una funcion que dice quien lo lleva.
local paused = false -- con un monstruo adentro (SetPaused)

-- Prende o apaga un boton. En pausa queda apagado y se apunta como debe quedar al volver el turno.
local function setEnabled(p, on)
	if paused then
		p:SetAttribute("WasEnabled", on)
		p.Enabled = false
	else
		p.Enabled = on
	end
end

local function carry(job, o)
	local main = o.Main
	local extras = o.Extras or {}
	local parts = {{Part = main}}
	for _, e in ipairs(extras) do
		table.insert(parts, e)
	end
	for _, e in ipairs(parts) do
		e.Part.Massless = true
		e.Shown = e.Part.Transparency
	end
	local carrier, welds = nil, {}
	local takePrompt, dropPrompt

	local function place(cf)
		main.CFrame = cf
		for _, e in ipairs(extras) do
			e.Part.CFrame = cf * e.Offset
		end
	end
	local function show(visible)
		for _, e in ipairs(parts) do
			e.Part.Transparency = if visible then e.Shown else 1
		end
	end
	local function unweld()
		for _, w in ipairs(welds) do
			w:Destroy()
		end
		welds = {}
	end
	local function weld(a, b)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = a, b
		w.Parent = b
		table.insert(welds, w)
	end
	local function putBack()
		carrier = nil
		unweld()
		for _, e in ipairs(parts) do
			e.Part.Anchored = true
		end
		place(o.Home)
		show(not o.HiddenAtHome)
		setEnabled(takePrompt, true)
		setEnabled(dropPrompt, false)
	end

	local takeSpot = hidden(job.Folder, o.TakeAt)
	local dropSpot = hidden(job.Folder, o.DropAt)
	takePrompt = prompt(job, takeSpot, o.TakeText, o.Object, function(player)
		local char = player.Character
		local hand = char and (char:FindFirstChild("LeftHand") or char:FindFirstChild("HumanoidRootPart"))
		if carrier or not hand then
			return
		end
		carrier = player
		setEnabled(takePrompt, false)
		setEnabled(dropPrompt, true)
		place(hand.CFrame * o.Grip)
		show(true)
		for _, e in ipairs(extras) do
			weld(main, e.Part)
		end
		weld(hand, main)
		for _, e in ipairs(parts) do
			e.Part.Anchored = false
		end
		sound(main, o.Sound, {Volume = 0.4, Duration = 1})
		PlayerService.AddNoise(player, 0.5, 1)
		if o.TakeOutside then
			fireOutdoor(player, job.Def.Id, o.TakeAt)
		end
		task.spawn(function()
			while not job.Gone and carrier == player do
				if not player.Parent or player.Character ~= char or PlayerService.IsCaught(player) or not main.Parent then
					local whole = not job.Gone
					for _, e in ipairs(parts) do
						whole = whole and e.Part.Parent ~= nil
					end
					if whole then
						putBack()
					else
						job.Abort()
					end
					return
				end
				task.wait(0.3)
			end
		end)
	end, o.TakeOutside)
	dropPrompt = prompt(job, dropSpot, o.DropText, o.Object, function(player)
		if player ~= carrier then
			return
		end
		carrier = nil
		setEnabled(dropPrompt, false)
		unweld()
		for _, e in ipairs(parts) do
			e.Part.Anchored = true
		end
		if o.DropOutside then
			fireOutdoor(player, job.Def.Id, o.DropAt)
		end
		if o.OnDrop then
			o.OnDrop(player)
		else
			job.Finish(player)
		end
	end, o.DropOutside)
	dropPrompt.HoldDuration = 0.5
	setEnabled(dropPrompt, false)
	place(o.Home)
	show(not o.HiddenAtHome)
	return function()
		return carrier
	end
end

-- Las mallas importadas llegan giradas media vuelta: 1 si el Z de la pieza es el del mapa, -1 si va al reves
local function facingSign(cf)
	return if cf.LookVector.Z > 0 then -1 else 1
end

-- Tapa del contenedor: la bisagra esta en la orilla de atras (+Z del mapa)
local function setLid(open)
	local lid = find("Yard", "Dumpster", "Lid")
	if not lid then
		return
	end
	local closed = lid:GetAttribute("ClosedCFrame")
	if not closed then
		closed = lid.CFrame
		lid:SetAttribute("ClosedCFrame", closed)
	end
	local half = lid.Size.Z / 2 * facingSign(closed)
	local goal = if open then closed * CFrame.new(0, 0, half) * CFrame.Angles(math.rad(100) * facingSign(closed), 0, 0) * CFrame.new(0, 0, -half) else closed
	sound(lid, if open then "DoorOpen" else "DoorClose", {Volume = 0.45, PlaybackSpeed = 0.75})
	TweenService:Create(lid, TweenInfo.new(0.4, Enum.EasingStyle.Quad), {CFrame = goal}):Play()
end

-- La bolsa va del bote al contenedor de afuera (sin patio, al tapete de la puerta de atras)
builders.Trash = {
	Done = "BagRustle",
	Build = function(job)
		local canPos = boxOf(find("Clutter", "TrashCan"), Vector3.new(5.55, 0.8, -6.95))
		local home = CFrame.new(canPos.X, 0.6, canPos.Z + 1.25)
		local outside = yardReady()
		local dropAt
		if outside then
			dropAt = yardPoint("YardDumpster")
		else
			local mat = find("BackDoorMat") or find("Decor", "BackDoorMat") or store:FindFirstChild("BackDoorMat", true)
			local matPos = boxOf(mat, Vector3.new(14.5, 0, 18.6))
			dropAt = Vector3.new(matPos.X, 1.6, matPos.Z)
		end
		local black = Color3.fromRGB(26, 30, 28)
		local bag, extras = carried(job.Folder, "TrashBag", home), {}
		if not bag then
			bag = piece(job.Folder, Vector3.new(1.15, 1.15, 1.15), home, black, {Material = Enum.Material.Fabric})
			bag.Shape = Enum.PartType.Ball
			extras = {{Part = piece(job.Folder, Vector3.new(0.3, 0.35, 0.3), home, black, {Material = Enum.Material.Fabric}), Offset = CFrame.new(0, 0.65, 0)}}
		end

		local lidOpen = false
		local function lid(open)
			if open ~= lidOpen then
				lidOpen = open
				setLid(open)
			end
		end
		local dropped = false
		table.insert(job.Cleanup, function()
			if not dropped then
				lid(false)
			end
		end)

		local who = carry(job, {
			Main = bag, Extras = extras,
			Home = home, Grip = CFrame.new(0, -0.7, 0), Sound = "BagRustle", Object = "Trash",
			TakeAt = home.Position + Vector3.new(0, 1, 0), TakeText = "Take bag",
			DropAt = dropAt, DropText = "Drop bag", DropOutside = outside,
			OnDrop = if outside then function(player)
				dropped = true
				lid(true)
				-- La bolsa cae dentro y despues se cierra la tapa
				local inside = CFrame.new(dropAt.X, 1.4, dropAt.Z + 2.6)
				local props = choreFolder()
				local falling = {{bag, inside}}
				for _, e in ipairs(extras) do
					table.insert(falling, {e.Part, inside * e.Offset})
				end
				for _, e in ipairs(falling) do
					e[1].Parent = props
					TweenService:Create(e[1], TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {CFrame = e[2]}):Play()
					task.delay(1.1, function()
						e[1]:Destroy()
					end)
				end
				task.delay(0.9, function()
					setLid(false)
				end)
				job.Finish(player)
			end else nil,
		})
		if outside then
			-- La tapa se abre cuando llega quien trae la bolsa
			task.spawn(function()
				while not job.Gone and not dropped do
					local player = who()
					local char = player and player.Character
					local root = char and char:FindFirstChild("HumanoidRootPart")
					if not dropped then
						lid(root ~= nil and (root.Position - dropAt).Magnitude < 9)
					end
					task.wait(0.3)
				end
			end)
		end
	end,
}

local function noYard()
	return not yardReady()
end

builders.Ice = {
	Done = "DoorClose",
	Blocked = function()
		return noYard() or ChoreService.IsActive("Freezer")
	end,
	Build = function(job)
		local takeAt = yardPoint("YardIce", Vector3.new(29.4, 2.6, 26))
		local freezerPos, freezerSize = boxOf(find("Decor", "Freezer"), Vector3.new(-18.45, 1.55, 17.9), Vector3.new(2.6, 3.1, 4.2))
		local home = CFrame.new(takeAt + Vector3.new(0.5, -0.8, 0))
		local bag, extras = carried(job.Folder, "IceBag", home), {}
		if not bag then
			bag = piece(job.Folder, Vector3.new(0.8, 1.2, 1.1), home, Color3.fromRGB(196, 224, 244), {Material = Enum.Material.Glass, Transparency = 0.25, Reflectance = 0.15})
			local label = piece(job.Folder, Vector3.new(0.84, 0.4, 1.14), home, Color3.fromRGB(34, 82, 160))
			local top = piece(job.Folder, Vector3.new(0.35, 0.3, 0.5), home, Color3.fromRGB(220, 236, 248), {Transparency = 0.2})
			extras = {{Part = label, Offset = CFrame.new()}, {Part = top, Offset = CFrame.new(0, 0.72, 0)}}
		end
		carry(job, {
			Main = bag, Extras = extras,
			Home = home, HiddenAtHome = true, Grip = CFrame.new(0, -0.7, 0), Sound = "BagRustle", Object = "Ice bag",
			TakeAt = takeAt, TakeText = "Take ice", TakeOutside = true,
			DropAt = freezerPos + Vector3.new(freezerSize.X / 2 + 0.4, freezerSize.Y / 2, 0), DropText = "Put ice",
		})
	end,
}

builders.Delivery = {
	Done = "PaperRustle",
	Blocked = noYard,
	Build = function(job)
		local spot = yardPoint("YardCrate", Vector3.new(4, 0.5, 27))
		local home = CFrame.new(spot.X, 0.6, spot.Z) * CFrame.Angles(0, R.Number(-0.4, 0.4), 0)
		local box, extras = carried(job.Folder, "Parcel", home), {}
		if not box then
			box = piece(job.Folder, Vector3.new(1.6, 1.15, 1.3), home, Color3.fromRGB(156, 116, 72), {Material = Enum.Material.Cardboard})
			local tape = piece(job.Folder, Vector3.new(1.62, 0.04, 0.24), home, Color3.fromRGB(186, 160, 110))
			local slip = piece(job.Folder, Vector3.new(0.5, 0.35, 0.02), home, Color3.fromRGB(226, 220, 204))
			extras = {{Part = tape, Offset = CFrame.new(0, 0.59, 0)}, {Part = slip, Offset = CFrame.new(0.3, 0.1, -0.66)}}
		end
		-- Donde se deja: una marca de cinta en el piso de la bodega
		local down = Vector3.new(-26, 1.2, 16)
		for _, s in ipairs({-1, 1}) do
			piece(job.Folder, Vector3.new(2, 0.02, 0.14), CFrame.new(down.X, 0.03, down.Z + s * 0.85), Color3.fromRGB(216, 180, 50))
			piece(job.Folder, Vector3.new(0.14, 0.02, 1.84), CFrame.new(down.X + s * 1.07, 0.03, down.Z), Color3.fromRGB(216, 180, 50))
		end
		carry(job, {
			Main = box, Extras = extras,
			Home = home, Grip = CFrame.new(0.5, -0.4, -0.8), Sound = "PaperRustle", Object = "Delivery",
			TakeAt = spot + Vector3.new(0, 1.3, 0), TakeText = "Pick up box", TakeOutside = true,
			DropAt = down, DropText = "Put down box",
		})
	end,
}

-- El medidor se boto: la lampara del patio titila hasta que alguien baja la palanca
builders.Meter = {
	Done = "LightZap",
	Blocked = noYard,
	Build = function(job)
		local at = yardPoint("YardMeter", Vector3.new(21.2, 4, 23.1))
		local led = piece(job.Folder, Vector3.new(0.16, 0.16, 0.08), CFrame.new(at.X - 0.5, 5.3, 22.06), Color3.fromRGB(255, 60, 50), {Material = Enum.Material.Neon})
		local bulb = find("Lights", "YardLampBulb")
		task.spawn(function()
			while not job.Gone do
				if bulb then
					StoreService.LampTap(bulb.Position)
				end
				led.Transparency = if led.Transparency > 0.5 then 0 else 0.85
				task.wait(R.Number(1.2, 2.8))
			end
		end)
		prompt(job, hidden(job.Folder, at), "Pull lever", "Power meter", function(player)
			local lever = find("Yard", "Meter", "Lever")
			if lever then
				local rest = lever:GetAttribute("RestCFrame")
				if not rest then
					rest = lever.CFrame
					lever:SetAttribute("RestCFrame", rest)
				end
				local half = lever.Size.Y / 2
				local down = rest * CFrame.new(0, -half, 0) * CFrame.Angles(math.rad(125) * facingSign(rest), 0, 0) * CFrame.new(0, half, 0)
				TweenService:Create(lever, TweenInfo.new(0.18, Enum.EasingStyle.Back), {CFrame = down}):Play()
				task.delay(4, function()
					TweenService:Create(lever, TweenInfo.new(0.6), {CFrame = rest}):Play()
				end)
			end
			fireOutdoor(player, "Meter", at)
			job.Finish(player)
		end, true)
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
	Blocked = function()
		return ChoreService.IsActive("Ice")
	end,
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

local function isOutdoor(def)
	return def.Outdoor == true and yardReady()
end

-- En que turnos de la noche sale algo del patio: {[n] = true}, nunca dos seguidos y el primero temprano
local function planOutdoor(count, nightNumber)
	local plan = {}
	if count <= 0 or not yardReady() then
		return plan
	end
	local cfg = Config.OutdoorChores
	local want = if nightNumber == 1 then cfg.FirstNight else R.Int(cfg.Min, cfg.Max)
	local early = if nightNumber == 1 then math.min(2, count) else math.ceil(count / 2)
	local first = R.Int(1, early)
	plan[first] = true
	for _ = 2, want do
		local free = {}
		for i = 1, count do
			if not (plan[i] or plan[i - 1] or plan[i + 1]) then
				table.insert(free, i)
			end
		end
		if #free > 0 then
			plan[R.Pick(free)] = true
		end
	end
	return plan
end

-- Que tarea sale ahora: que no este activa ni estorbada; de preferencia una que no haya salido esta noche
local function choose(outdoor)
	local fresh, any = {}, {}
	for _, def in ipairs(Config.Chores) do
		local b = builders[def.Id]
		if b and isOutdoor(def) == outdoor and not night.Active[def.Id] and not (b.Blocked and b.Blocked()) then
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
		local turn = current.Spawned + 1
		local outdoor = current.Plan[turn] == true and not current.LastOutdoor
		def = choose(outdoor)
		if not def and outdoor then
			def = choose(false)
			-- No se pudo sacar afuera: se intenta dos turnos despues
			if def then
				current.Plan[turn + 2] = true
			end
		end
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
	current.Spawned += 1
	current.LastOutdoor = isOutdoor(def)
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
		Spawned = 0,
		Plan = planOutdoor(math.max(0, math.floor(count or 0)), opts.Night or 1),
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

-- Con un monstruo adentro las tareas se congelan: siguen ahi, pero sus botones desaparecen hasta que pase
function ChoreService.SetPaused(on)
	on = on == true
	if on == paused then
		return
	end
	paused = on
	for _, d in ipairs(if folder then folder:GetDescendants() else {}) do
		if d:IsA("ProximityPrompt") then
			if on then
				d:SetAttribute("WasEnabled", d.Enabled)
				d.Enabled = false
			elseif d:GetAttribute("WasEnabled") ~= nil then
				d.Enabled = d:GetAttribute("WasEnabled")
				d:SetAttribute("WasEnabled", nil)
			end
		end
	end
end

function ChoreService.CanNudge()
	return night ~= nil and not paused and night.Left > 0 and activeCount() < maxActive()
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
