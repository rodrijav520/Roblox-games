-- GuideController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > GuideController
-- Ayuda a los principiantes a encontrar el pedido. Cuando el jugador tiene un pedido activo:
--   * Los productos que faltan por traer brillan suave en su repisa y llevan una marca flotante que se ve a traves de las paredes.
--   * Si lleva algo del pedido, el mostrador (la ventanilla) lleva la marca "Serve here".
--   * En las noches de aprendizaje (state.GuidePath = true) ademas se dibuja en el piso una fila de flechas desde el jugador
--     hasta el producto y, con el producto en la mano, hasta la ventanilla.
-- Todo es local (no replica nada). Usa solo el estado que ya manda el servidor: state.Order, state.HeldItems, state.Phase,
-- state.Caught y state.GuidePath. No toca la interfaz del pedido.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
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
	p.Color = GOLD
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

-- Marcas flotantes (una por producto o por el mostrador), por clave
local markers = {} -- [key] = {Gui, Diamond, Adornee, BaseOffset}
local function makeMarker(key, adornee, text, height)
	local gui = Instance.new("BillboardGui")
	gui.Name = "GuideMarker"
	gui.Adornee = adornee
	gui.AlwaysOnTop = true
	gui.Size = UDim2.new(0, 150, 0, 70)
	gui.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	gui.MaxDistance = 250
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 26)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextColor3 = GOLD
	label.TextStrokeTransparency = 0.3
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.Text = text
	label.Parent = gui
	local diamond = Instance.new("Frame")
	diamond.AnchorPoint = Vector2.new(0.5, 0)
	diamond.Position = UDim2.new(0.5, 0, 0, 34)
	diamond.Size = UDim2.new(0, 22, 0, 22)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = GOLD
	diamond.BorderSizePixel = 0
	diamond.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(40, 28, 0)
	stroke.Parent = diamond
	markers[key] = {Gui = gui, Adornee = adornee, Height = height}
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

local function clearAll()
	for id in pairs(table.clone(glows)) do
		setGlow(id, nil, false)
	end
	for key in pairs(table.clone(markers)) do
		dropMarker(key)
	end
	for _, pair in ipairs(arrows) do
		pair.Left.Transparency = 1
		pair.Right.Transparency = 1
	end
end

---------------------------------------------------------------------
-- Camino por el piso
---------------------------------------------------------------------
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

local function computePath(origin, goal, key)
	if pathBusy then
		return
	end
	pathBusy = true
	pathKey, pathOrigin, pathAt = key, origin, os.clock()
	task.spawn(function()
		local points = {flat(origin)}
		local ok = false
		local path = PathfindingService:CreatePath({AgentRadius = 1.6, AgentHeight = 5.5, AgentCanJump = false, WaypointSpacing = 4})
		local success = pcall(function()
			path:ComputeAsync(Vector3.new(origin.X, origin.Y, origin.Z), Vector3.new(goal.X, 1, goal.Z))
		end)
		if success and path.Status == Enum.PathStatus.Success then
			ok = true
			for _, wp in ipairs(path:GetWaypoints()) do
				table.insert(points, flat(wp.Position))
			end
		end
		if not ok then
			-- Sin ruta (por ejemplo una puerta cerrada): linea recta
			table.insert(points, flat(goal))
		end
		layArrows(points)
		pathBusy = false
	end)
end

local function clearPath()
	placements = {}
	pathKey = nil
end

RunService.Heartbeat:Connect(function()
	local count = #placements
	if count == 0 and #arrows == 0 then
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

local function refresh()
	local st = lastState
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local order = st and st.Order
	local myKey = tostring(player.UserId)
	local caught = st and type(st.Caught) == "table" and st.Caught[myKey]
	if not st or st.Phase ~= "Night" or not order or order.Fake or not root or caught then
		clearAll()
		clearPath()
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
			makeMarker("Counter", counter, "Serve here", 3.4)
		end
	else
		dropMarker("Counter")
	end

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
			local moved = pathOrigin == nil or (root.Position - pathOrigin).Magnitude > 3
			if key ~= pathKey or moved or os.clock() - pathAt > 3 then
				computePath(root.Position, goal, key)
			end
		else
			clearPath()
		end
	else
		clearPath()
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
	clearAll()
	clearPath()
end)
