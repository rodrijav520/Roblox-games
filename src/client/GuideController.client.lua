-- GuideController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > GuideController
-- Ayuda a encontrar el pedido. Cuando el jugador tiene un pedido activo:
--   * Los productos que faltan por traer brillan suave en su repisa y llevan una marca flotante que se ve a traves de las paredes.
--   * Si lleva algo del pedido, el mostrador (la ventanilla) lleva la marca "Serve here".
--   * En las noches de aprendizaje (state.GuidePath = true) ademas se dibuja en el piso una fila de flechas desde el jugador
--     hasta el producto y, con el producto en la mano, hasta la ventanilla.
-- Si no hay camino de un pedido y AnomalyHints pide uno (atributo AnomalyGoal, noche 1), las mismas flechas llevan en celeste
-- hasta lo que cambio en la tienda. El pedido siempre va primero.
-- Sin cliente ni pedido: una marca chica sin texto sobre la tarea de la tienda mas cercana.
-- Las marcas no estorban: el texto se esconde al llegar cerca (ahi ya sale el boton de la accion).
-- Todo es local (no replica nada). Usa el estado del servidor (Order, HeldItems, Customer, Phase, Chase, Caught,
-- GuidePath) y los prompts de las tareas (workspace.ChoreProps). No toca la interfaz del pedido.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local PathfindingService = game:GetService("PathfindingService")

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateEvent = Remotes:WaitForChild("State")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local GOLD = Color3.fromRGB(255, 214, 90)
local FLOOR_Y = 0.1         -- altura de las flechas sobre el piso
local STEP = 3.2            -- studs entre flechas
local MAX_ARROWS = 36
local WAVE = 6              -- cuantas flechas dura la onda de brillo que avanza hacia la meta
local SOFT = Color3.fromRGB(226, 222, 208) -- marca discreta de tarea
local NEAR_TEXT = 9         -- a menos de estos studs la marca pierde el texto
local NEAR_CHORE = 7        -- a menos de estos studs la marca de tarea se esconde

local BACK_Z = 21     -- la pared del fondo: z mayor es el patio
local lastState = nil
StateEvent.OnClientEvent:Connect(function(st)
	lastState = st
end)

---------------------------------------------------------------------
-- Piezas de la ayuda (se crean una vez y se reutilizan)
---------------------------------------------------------------------
local folder = nil
local function guideFolder()
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	if not folder or folder.Parent ~= cam then
		folder = Instance.new("Folder")
		folder.Name = "GuideHelpers"
		folder.Parent = cam
	end
	return folder
end

local arrows = {} -- {Left, Right} por flecha
local arrowColor = GOLD
local function arrowPart(parent)
	local p = Instance.new("Part")
	p.Name = "GuideArrow"
	p.Size = Vector3.new(0.3, 0.05, 1)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = arrowColor
	p.Transparency = 1
	p.Parent = parent
	return p
end

local function ensureArrows()
	local parent = guideFolder()
	if not parent then
		return false
	end
	for i = 1, MAX_ARROWS do
		local pair = arrows[i]
		if not pair or pair.Left.Parent ~= parent then
			pair = {Left = arrowPart(parent), Right = arrowPart(parent)}
			arrows[i] = pair
		end
	end
	return true
end

-- Marcas flotantes (una por producto, por el mostrador o por la tarea), por clave
local markers = {} -- [key] = {Gui, Label, Diamond, Adornee, Height}
local function makeMarker(key, adornee, text, height)
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local small = text == nil
	local side = if small then (if touch then 10 else 12) else (if touch then 15 else 20)
	local color = if small then SOFT else GOLD
	local gui = Instance.new("BillboardGui")
	gui.Name = "GuideMarker"
	gui.Adornee = adornee
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(if small then 24 else 140, if small then 24 else 56)
	gui.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	gui.MaxDistance = if small then 120 else 250
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local label = nil
	if text then
		label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, 0, 0, 22)
		label.Font = Enum.Font.GothamBold
		label.TextSize = if touch then 14 else 17
		label.TextColor3 = GOLD
		label.TextStrokeTransparency = 0.3
		label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		label.Text = text
		label.Parent = gui
	end
	local diamond = Instance.new("Frame")
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Position = if small then UDim2.fromScale(0.5, 0.5) else UDim2.new(0.5, 0, 0, 38)
	diamond.Size = UDim2.fromOffset(side, side)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = color
	diamond.BackgroundTransparency = if small then 0.3 else 0
	diamond.BorderSizePixel = 0
	diamond.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = if small then 1 else 2
	stroke.Color = Color3.fromRGB(40, 28, 0)
	stroke.Parent = diamond
	markers[key] = {Gui = gui, Label = label, Adornee = adornee, Height = height, Small = small}
end

local function dropMarker(key)
	local m = markers[key]
	if m then
		m.Gui:Destroy()
		markers[key] = nil
	end
end

-- Brillo suave sobre los productos que faltan
local glows = {} -- [productId] = Highlight
local function setGlow(id, product, on)
	local h = glows[id]
	if not on then
		if h then
			h:Destroy()
			glows[id] = nil
		end
		return
	end
	local parent = guideFolder()
	if not parent then
		return
	end
	if h and h.Parent ~= parent then
		h:Destroy()
		h = nil
	end
	if not h then
		h = Instance.new("Highlight")
		h.Name = "GuideGlow:" .. id
		h.FillColor = GOLD
		h.OutlineColor = Color3.fromRGB(255, 240, 190)
		h.FillTransparency = 0.8
		h.OutlineTransparency = 0.3
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		local visual = product:FindFirstChild("Visual")
		h.Adornee = if visual and visual:IsA("Model") then visual else product
		h.Parent = parent
		glows[id] = h
	end
end

local function paintArrows(color)
	if arrowColor == color then
		return
	end
	arrowColor = color
	for _, pair in ipairs(arrows) do
		pair.Left.Color = color
		pair.Right.Color = color
	end
end

local function hideArrows()
	for _, pair in ipairs(arrows) do
		pair.Left.Transparency = 1
		pair.Right.Transparency = 1
	end
end

---------------------------------------------------------------------
-- Camino por el piso
---------------------------------------------------------------------
-- La puerta de atras (si hay patio). Cerrada, Pathfinding no la cruza: se arma el camino en dos tramos
local function backDoor()
	local store = workspace:FindFirstChild("Store")
	local entries = store and store:FindFirstChild("Entries")
	local back = entries and entries:FindFirstChild("BackDoor")
	if not back or not store:FindFirstChild("Yard") then
		return nil
	end
	return back:FindFirstChild("Door"), back:FindFirstChild("Inside"), back:FindFirstChild("Outside")
end
local placements = {}       -- {Pos, Dir} de cada flecha
local pathKey = nil         -- a donde va el camino actual
local pathOrigin = nil      -- desde donde se calculo
local pathAt = 0
local pathBusy = false

local function flat(v)
	return Vector3.new(v.X, FLOOR_Y, v.Z)
end

-- Reparte las flechas a lo largo de la lista de puntos
local function layArrows(points)
	local list = {}
	local carry = 2 -- la primera flecha queda un poco adelante del jugador
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local seg = b - a
		local len = seg.Magnitude
		if len > 0.01 then
			local dir = seg / len
			local d = carry
			while d < len - 1.2 and #list < MAX_ARROWS do
				table.insert(list, {Pos = a + dir * d, Dir = dir})
				d += STEP
			end
			carry = d - len
		end
	end
	placements = list
end

local pathWarned = false
-- goals: lista de puntos a probar en orden (el primero al que se pueda llegar)
local function computePath(origin, goals, key)
	if pathBusy then
		return
	end
	pathBusy = true
	pathKey, pathOrigin, pathAt = key, origin, os.clock()
	task.spawn(function()
		local points = {flat(origin)}
		local path = PathfindingService:CreatePath({AgentRadius = 1.6, AgentHeight = 5.5, AgentCanJump = false, WaypointSpacing = 4})
		-- Agrega a points el camino de from a la primera meta alcanzable; false si a ninguna
		local function walk(from, list)
			for _, goal in ipairs(list) do
				local success, err = pcall(function()
					path:ComputeAsync(Vector3.new(from.X, from.Y, from.Z), Vector3.new(goal.X, 1, goal.Z))
				end)
				if not success and not pathWarned then
					pathWarned = true
					warn("GuideController, camino: " .. tostring(err))
				end
				if success and path.Status == Enum.PathStatus.Success then
					for _, wp in ipairs(path:GetWaypoints()) do
						table.insert(points, flat(wp.Position))
					end
					return true
				end
			end
			return false
		end
		local door, inside, outside = backDoor()
		if door and inside and outside and door:GetAttribute("Open") ~= true and (origin.Z > BACK_Z) ~= (goals[1].Z > BACK_Z) then
			-- Hay que cruzar la puerta cerrada: hasta ella, del otro lado, y de ahi a la meta
			local near, far = inside.Position, outside.Position
			if origin.Z > BACK_Z then
				near, far = far, near
			end
			if not walk(origin, {near}) then
				table.insert(points, flat(near))
			end
			table.insert(points, flat(far))
			if not walk(Vector3.new(far.X, origin.Y, far.Z), goals) then
				table.insert(points, flat(goals[1]))
			end
		elseif not walk(origin, goals) then
			-- Sin ruta (por ejemplo una puerta cerrada): linea recta
			table.insert(points, flat(goals[1]))
		end
		-- Si mientras se calculaba ya no habia pedido, el camino se descarta
		if pathKey == key then
			layArrows(points)
		end
		pathBusy = false
	end)
end

local function clearPath()
	if pathKey == nil and #placements == 0 then
		return
	end
	placements = {}
	pathKey = nil
	hideArrows()
end

-- Quita todo lo del pedido (productos y mostrador, y el camino salvo con keepPath); la marca de tarea va aparte
local function clearOrder(keepPath)
	for id in pairs(table.clone(glows)) do
		setGlow(id, nil, false)
	end
	for key, m in pairs(table.clone(markers)) do
		if not m.Small then
			dropMarker(key)
		end
	end
	if not keepPath then
		clearPath()
	end
end

RunService.Heartbeat:Connect(function()
	if #placements == 0 and next(markers) == nil and next(glows) == nil then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local rootPos = root and root.Position
	local t = os.clock() * 4
	for i, pair in ipairs(arrows) do
		local place = placements[i]
		if not place then
			pair.Left.Transparency = 1
			pair.Right.Transparency = 1
		else
			-- Se esconde la flecha que ya quedo bajo los pies
			local hide = rootPos and (Vector3.new(place.Pos.X, rootPos.Y, place.Pos.Z) - rootPos).Magnitude < 2.2
			if hide then
				pair.Left.Transparency = 1
				pair.Right.Transparency = 1
			else
				-- Onda de brillo que avanza hacia la meta
				local wave = ((t - i) % WAVE) / WAVE
				local transparency = 0.15 + 0.65 * wave
				local base = CFrame.lookAt(place.Pos, place.Pos + place.Dir)
				pair.Left.CFrame = base * CFrame.new(-0.35, 0, 0.35) * CFrame.Angles(0, -math.rad(45), 0)
				pair.Right.CFrame = base * CFrame.new(0.35, 0, 0.35) * CFrame.Angles(0, math.rad(45), 0)
				pair.Left.Transparency = transparency
				pair.Right.Transparency = transparency
			end
		end
	end
	-- Las marcas suben y bajan un poco; el brillo de los productos late
	local bob = math.sin(os.clock() * 3) * 0.35
	for _, m in pairs(markers) do
		m.Gui.StudsOffsetWorldSpace = Vector3.new(0, m.Height + bob, 0)
	end
	local pulse = 0.72 + 0.12 * math.sin(os.clock() * 2.6)
	for _, h in pairs(glows) do
		h.FillTransparency = pulse
	end
end)

---------------------------------------------------------------------
-- Que se muestra segun el estado
---------------------------------------------------------------------
local function productsFolder()
	local store = workspace:FindFirstChild("Store")
	return store and store:FindFirstChild("Products")
end

local function productName(id)
	local info = Config.GetProduct(id)
	return info and info.Name or id
end

-- Lista de ids que lleva alguien (para no marcar lo que un companero ya trae)
local function heldByAnyone(st, id)
	for _, list in pairs(st.HeldItems or {}) do
		if type(list) == "table" and table.find(list, id) then
			return true
		end
	end
	return false
end

-- Parte del prompt activo de tarea mas cercano (ChoreService los pone en workspace.ChoreProps), o nil
local function nearestChore(from)
	local props = workspace:FindFirstChild("ChoreProps")
	local best, bestDist = nil, math.huge
	for _, inst in ipairs(if props then props:GetDescendants() else {}) do
		if inst:IsA("ProximityPrompt") and inst.Enabled and inst.Parent and inst.Parent:IsA("BasePart") then
			local dist = (inst.Parent.Position - from).Magnitude
			if dist < bestDist then
				best, bestDist = inst.Parent, dist
			end
		end
	end
	return best, bestDist
end

-- Marca discreta de la tarea mas cercana: solo sin cliente, sin pedido y sin persecucion
local chorePart = nil -- el aviso de tarea mas cercano (para las flechas al patio)
local function refreshChore(st, root)
	local part, dist = nil, 0
	if not st.Customer and not st.Order and not st.Chase and not st.Paused then
		part, dist = nearestChore(root.Position)
	end
	chorePart = part
	local m = markers.Chore
	-- De cerca se esconde, salvo que este del otro lado de la pared del fondo
	if not part or (dist < NEAR_CHORE and (part.Position.Z > BACK_Z) == (root.Position.Z > BACK_Z)) then
		dropMarker("Chore")
	elseif not m or m.Adornee ~= part then
		dropMarker("Chore")
		makeMarker("Chore", part, nil, 1.2)
	end
end

-- El texto de las marcas del pedido se esconde de cerca, para no encimarse con el boton de la accion
local function refreshLabels(root)
	for _, m in pairs(markers) do
		if m.Label and m.Adornee.Parent then
			m.Label.Visible = (m.Adornee.Position - root.Position).Magnitude > NEAR_TEXT
		end
	end
end

-- A donde caminar para ver algo que puede estar en la pared, tras el mostrador o encima de una gondola: el punto metido
-- en el piso de venta y, si ahi no se puede llegar, los lados (primero el mas cercano al jugador)
local function goalsAround(point, from)
	-- El patio tiene sus propios limites
	local yard = point.Z > BACK_Z and backDoor() ~= nil
	local base = flat(if yard then Vector3.new(math.clamp(point.X, -2, 31), 0, math.clamp(point.Z, 23.2, 35.5))
		else Vector3.new(math.clamp(point.X, -17.4, 15.4), 0, math.clamp(point.Z, -4.2, 17.2)))
	local sides = {}
	for _, offset in ipairs({Vector3.new(3, 0, 0), Vector3.new(-3, 0, 0), Vector3.new(0, 0, 3), Vector3.new(0, 0, -3)}) do
		table.insert(sides, base + offset)
	end
	table.sort(sides, function(a, b)
		return (a - from).Magnitude < (b - from).Magnitude
	end)
	table.insert(sides, 1, base)
	return sides
end

local function onAnomalyPath()
	return pathKey ~= nil and string.sub(pathKey, 1, 8) == "Anomaly:"
end

-- Flechas de las noches de aprendizaje cuando la tarea esta en el patio (o hay que volver de el)
local function refreshChorePath(root)
	local st, part = lastState, chorePart
	local door = backDoor()
	local crosses = part and part.Parent and (part:FindFirstChildOfClass("ProximityPrompt") ~= nil)
		and (part.Position.Z > BACK_Z or root.Position.Z > BACK_Z)
	if not (st and st.GuidePath and door and crosses) or (part.Position - root.Position).Magnitude < NEAR_CHORE
		and (part.Position.Z > BACK_Z) == (root.Position.Z > BACK_Z) or not ensureArrows() then
		clearPath()
		return
	end
	paintArrows(GOLD)
	local key = string.format("Chore:%d:%d", math.round(part.Position.X), math.round(part.Position.Z))
	local moved = pathOrigin == nil or (root.Position - pathOrigin).Magnitude > 3
	if key ~= pathKey or moved or os.clock() - pathAt > 3 then
		local base = flat(part.Position)
		computePath(root.Position, {base, base + Vector3.new(-2, 0, 0), base + Vector3.new(2, 0, 0), base + Vector3.new(0, 0, -2), base + Vector3.new(0, 0, 2)}, key)
	end
end

-- Camino hacia lo que cambio (solo cuando AnomalyHints lo pide). Se llama cuando el pedido no necesita el piso.
local function refreshAnomalyPath(root)
	local goal = player:GetAttribute("AnomalyGoal")
	if typeof(goal) ~= "Vector3" then
		refreshChorePath(root)
		return
	end
	if not ensureArrows() then
		clearPath()
		return
	end
	if not onAnomalyPath() then
		clearPath()
	end
	paintArrows(Config.AnomalyHints.Color)
	local key = string.format("Anomaly:%d:%d", math.round(goal.X / 2), math.round(goal.Z / 2))
	local moved = pathOrigin == nil or (root.Position - pathOrigin).Magnitude > 3
	if key ~= pathKey or moved or os.clock() - pathAt > 3 then
		computePath(root.Position, goalsAround(goal, root.Position), key)
	end
end

local function refresh()
	local st = lastState
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local myKey = tostring(player.UserId)
	local caught = st and type(st.Caught) == "table" and st.Caught[myKey]
	if not st or st.Phase ~= "Night" or not root or caught or st.Chase or st.Paused then
		clearOrder()
		dropMarker("Chore")
		return
	end
	refreshChore(st, root)
	local order = st.Order
	if not order or order.Fake then
		clearOrder(true)
		refreshAnomalyPath(root)
		return
	end
	local products = productsFolder()
	if not products then
		return
	end

	local mine = (st.HeldItems and st.HeldItems[myKey]) or {}
	local wantFetch = {}   -- productos que nadie trae todavia
	local carrying = false -- llevo algo del pedido
	for _, id in ipairs(order.Items or {}) do
		local delivered = order.Delivered and order.Delivered[id]
		if not delivered then
			if table.find(mine, id) then
				carrying = true
			elseif not heldByAnyone(st, id) then
				local product = products:FindFirstChild(id)
				if product then
					table.insert(wantFetch, {Id = id, Product = product})
				end
			end
		end
	end

	-- Brillo y marca de cada producto que falta
	local keep = {}
	for _, entry in ipairs(wantFetch) do
		keep[entry.Id] = true
		setGlow(entry.Id, entry.Product, true)
		local key = "P:" .. entry.Id
		if not markers[key] then
			local height = entry.Product.Size.Y / 2 + 2.2
			makeMarker(key, entry.Product, productName(entry.Id), height)
		end
	end
	for id in pairs(table.clone(glows)) do
		if not keep[id] then
			setGlow(id, nil, false)
		end
	end
	for key in pairs(table.clone(markers)) do
		if string.sub(key, 1, 2) == "P:" and not keep[string.sub(key, 3)] then
			dropMarker(key)
		end
	end

	-- Marca del mostrador cuando se lleva algo del pedido
	local store = workspace:FindFirstChild("Store")
	local counter = store and store:FindFirstChild("Counter")
	if carrying and counter then
		if not markers.Counter then
			makeMarker("Counter", counter, "Serve here", 1.9) -- bajita: no tapa la cara del vecino
		end
	else
		dropMarker("Counter")
	end
	refreshLabels(root)

	-- Camino en el piso (solo noches de aprendizaje): al producto mas cercano que falta; si ya no falta nada, a la ventanilla
	if st.GuidePath and ensureArrows() then
		local goal, key = nil, nil
		if #wantFetch > 0 then
			local best, bestDist = nil, math.huge
			for _, entry in ipairs(wantFetch) do
				local p = entry.Product
				local dist = (p.Position - root.Position).Magnitude
				if dist < bestDist then
					best, bestDist = entry, dist
				end
			end
			local p = best.Product
			goal = flat(p.Position + p.CFrame.LookVector * 2.2)
			key = "P:" .. best.Id
		elseif carrying and counter then
			local half = math.max(counter.Size.X / 2 - 1.5, 0)
			local x = math.clamp(root.Position.X, counter.Position.X - half, counter.Position.X + half)
			goal = flat(Vector3.new(x, 0, counter.Position.Z + counter.Size.Z / 2 + 1.6))
			key = "Counter"
		end
		if goal then
			if onAnomalyPath() then
				clearPath()
			end
			paintArrows(GOLD)
			local moved = pathOrigin == nil or (root.Position - pathOrigin).Magnitude > 3
			if key ~= pathKey or moved or os.clock() - pathAt > 3 then
				computePath(root.Position, {goal}, key)
			end
		else
			refreshAnomalyPath(root)
		end
	else
		refreshAnomalyPath(root)
	end
end

task.spawn(function()
	while true do
		task.wait(0.25)
		local ok, err = pcall(refresh)
		if not ok then
			warn("GuideController: " .. tostring(err))
		end
	end
end)

-- Al reaparecer o cambiar de camara se recrea lo que haga falta
player.CharacterAdded:Connect(function()
	clearOrder()
	dropMarker("Chore")
end)
