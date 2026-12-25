-- ProductPicker (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > ProductPicker
-- Que producto se agarra cuando estan apilados (donas sobre pan, galletas sobre papas, sopa y cafe sobre papel).
--   * Elige uno: el del pedido que aun no llevas; si no, al que apunta la camara o el mas cercano. Sin los que ya llevas.
--   * Muestra su aviso y el del que esta apilado con el (dos teclas en PC, los dos botones en celular).
--   * Tocar o hacer clic en el producto del estante tambien lo agarra (remoto GrabProduct; el servidor valida).
-- Solo cuenta lo que esta en el mismo cuarto que el jugador: desde el patio salia "Agarrar" a traves de la pared.
-- Solo cambia MaxActivationDistance y Exclusivity en este cliente. Enabled es del servidor (AnomalyService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Common = require(script.Parent:WaitForChild("UI"):WaitForChild("Common"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GrabEvent = Remotes:WaitForChild("GrabProduct")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local myId = tostring(player.UserId)

local RULES = Config.Grab
local TAP_MOVE = 16   -- pixeles: si el dedo se movio mas, era para girar la camara
local TAP_TIME = 0.6  -- segundos: un toque largo no agarra
local REFRESH = 0.1

local lastState = nil
Remotes:WaitForChild("State").OnClientEvent:Connect(function(state)
	lastState = state
end)

---------------------------------------------------------------------
-- Que hay en los estantes
---------------------------------------------------------------------
local function productsFolder()
	local store = workspace:FindFirstChild("Store")
	return store and store:FindFirstChild("Products")
end

-- Salon o cuarto donde cae un punto (zonas de Store); nil = el patio, la calle o el marco de una puerta
local function inZone(zone, p)
	local q = zone.CFrame:PointToObjectSpace(p)
	return math.abs(q.X) <= zone.Size.X / 2 + 0.6 and math.abs(q.Z) <= zone.Size.Z / 2 + 0.6
end
local function roomOf(p)
	local store = workspace:FindFirstChild("Store")
	local shop = store and store:FindFirstChild("Zones") and store.Zones:FindFirstChild("Shop")
	local rooms = store and store:FindFirstChild("Rooms")
	for _, room in ipairs(if rooms then rooms:GetChildren() else {}) do
		local zone = room:FindFirstChild("Zone")
		if zone and inZone(zone, p) then
			return room.Name
		end
	end
	return if shop and inZone(shop, p) then "Shop" else nil
end

local function myRoot()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function heldSet()
	local set = {}
	local items = lastState and lastState.HeldItems and lastState.HeldItems[myId]
	for _, id in ipairs(items or {}) do
		set[id] = true
	end
	return set
end

-- Productos del pedido actual que todavia no se entregaron
local function wantedSet()
	local set = {}
	local order = lastState and lastState.Order
	if order and order.Items then
		for _, id in ipairs(order.Items) do
			if not (order.Delivered and order.Delivered[id]) then
				set[id] = true
			end
		end
	end
	return set
end

-- Producto (id) al que pertenece una pieza tocada por un rayo
local function productOf(inst, folder)
	local node = inst
	while node and node.Parent ~= folder do
		node = node.Parent
	end
	return node and node.Name or nil
end

-- Rayo contra los productos presentes (los escondidos por una anomalia no cuentan)
local function castProducts(ray, folder)
	local include = {}
	for _, part in ipairs(folder:GetChildren()) do
		local prompt = part:FindFirstChildOfClass("ProximityPrompt")
		if prompt and prompt.Enabled then
			table.insert(include, part)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = include
	local result = workspace:Raycast(ray.Origin, ray.Direction * 40, params)
	return result and productOf(result.Instance, folder) or nil
end

---------------------------------------------------------------------
-- Eleccion y avisos
---------------------------------------------------------------------
local highlight = Instance.new("Highlight")
highlight.Name = "OrderPick"
highlight.FillColor = Color3.fromRGB(255, 226, 150)
highlight.FillTransparency = 0.9
highlight.OutlineColor = Color3.fromRGB(255, 232, 170)
highlight.OutlineTransparency = 0.4
highlight.DepthMode = Enum.HighlightDepthMode.Occluded
highlight.Enabled = false

-- El mas cercano en el piso (la altura solo desempata: en una pila gana el que este mas a mano)
local function nearest(ids, reach)
	local best, bestScore = nil, math.huge
	for _, id in ipairs(ids) do
		local offset = reach[id]
		local score = Vector2.new(offset.X, offset.Z).Magnitude + math.abs(offset.Y) * 0.05
		if score < bestScore then
			best, bestScore = id, score
		end
	end
	return best
end

local function partnersOf(id)
	if RULES.Under[id] then
		return {RULES.Under[id]}
	end
	local list = {}
	for upper, lower in pairs(RULES.Under) do
		if lower == id then
			table.insert(list, upper)
		end
	end
	return list
end

local function refresh()
	local folder, root, cam = productsFolder(), myRoot(), workspace.CurrentCamera
	if not folder or not root or not cam then
		highlight.Enabled = false
		return
	end
	local held, wanted = heldSet(), wantedSet()
	local here = roomOf(root.Position)
	-- Entre noches (o sin partida) no hay nada que agarrar
	if lastState and lastState.Phase ~= "Night" then
		here = nil
	end
	local prompts, reach, all, order = {}, {}, {}, {}
	for _, product in ipairs(Config.Products) do
		local part = folder:FindFirstChild(product.Id)
		local prompt = part and part:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompts[product.Id] = prompt
			local offset = part.Position - root.Position
			if here and prompt.Enabled and not held[product.Id] and offset.Magnitude <= RULES.Distance and roomOf(part.Position) == here then
				reach[product.Id] = offset
				table.insert(all, product.Id)
				if wanted[product.Id] then
					table.insert(order, product.Id)
				end
			end
		end
	end

	local view = cam.ViewportSize
	local aim = castProducts(cam:ViewportPointToRay(view.X / 2, view.Y / 2), folder)
	local pool = if #order > 0 then order else all
	local pick = if aim and table.find(pool, aim) then aim else nearest(pool, reach)

	-- Turno en pausa (monstruo adentro): los estantes no estorban
	if lastState and (lastState.Paused or lastState.Chase) then
		pick = nil
	end
	local show = {}
	if pick then
		show[pick] = true
		local others, ordered = {}, {}
		for _, id in ipairs(partnersOf(pick)) do
			if reach[id] then
				table.insert(others, id)
				if wanted[id] then
					table.insert(ordered, id)
				end
			end
		end
		local second = nearest(if #ordered > 0 then ordered else others, reach)
		if second then
			show[second] = true
		end
	end

	-- En tactil "AlwaysShow" asegura que salgan los dos botones; con teclado cada uno tiene su tecla
	local exclusivity = if Common.IsTouchUI()
		then Enum.ProximityPromptExclusivity.AlwaysShow
		else Enum.ProximityPromptExclusivity.OnePerButton
	for id, prompt in pairs(prompts) do
		local distance = if show[id] then RULES.Distance else 0
		if prompt.MaxActivationDistance ~= distance then
			prompt.MaxActivationDistance = distance
		end
		if prompt.Exclusivity ~= exclusivity then
			prompt.Exclusivity = exclusivity
		end
	end

	local part = pick and wanted[pick] and folder:FindFirstChild(pick)
	if part and player:GetAttribute("ReportMode") ~= true then
		highlight.Parent = cam
		highlight.Adornee = part:FindFirstChild("Visual") or part
		highlight.Enabled = true
	else
		highlight.Enabled = false
		highlight.Adornee = nil
	end
end

local waited = 0
RunService.Heartbeat:Connect(function(dt)
	waited += dt
	if waited >= REFRESH then
		waited = 0
		refresh()
	end
end)

---------------------------------------------------------------------
-- Tocar (o hacer clic en) el producto
---------------------------------------------------------------------
local presses = {} -- [InputObject del dedo, o "mouse"] = {Start, At, Moved}
local promptAt = -10

ProximityPromptService.PromptTriggered:Connect(function()
	promptAt = os.clock()
end)

-- Visible de verdad: el y todo lo que lo contiene
local function onScreen(obj)
	local node = obj
	while node and node ~= playerGui do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		elseif node:IsA("ScreenGui") and not node.Enabled then
			return false
		end
		node = node.Parent
	end
	return true
end

-- Algo de la interfaz tomo el toque, o hay una pantalla encima
local function blocked(pos)
	if lastState and (lastState.Paused or lastState.Chase) then
		return true
	end
	if player:GetAttribute("ReportMode") == true or player:GetAttribute("InCinematic") == true
		or player:GetAttribute("OfferOpen") == true then
		return true
	end
	-- El clic que acaba de hacer un reporte no agarra
	if os.clock() - (player:GetAttribute("ReportClosedAt") or -10) < 0.25 then
		return true
	end
	for _, obj in ipairs(playerGui:GetGuiObjectsAtPosition(pos.X, pos.Y)) do
		if (obj:IsA("GuiButton") or obj.BackgroundTransparency < 0.95) and onScreen(obj) then
			return true
		end
	end
	return false
end

local function tapAt(pos)
	local folder, root, cam = productsFolder(), myRoot(), workspace.CurrentCamera
	if not folder or not root or not cam then
		return
	end
	local id = castProducts(cam:ScreenPointToRay(pos.X, pos.Y), folder)
	local part = id and folder:FindFirstChild(id)
	if part and (part.Position - root.Position).Magnitude <= RULES.Distance and roomOf(part.Position) == roomOf(root.Position) then
		GrabEvent:FireServer(id)
	end
end

local function keyOf(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		return input
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		return "mouse"
	end
	return nil
end

local function screenPos(input)
	return Vector2.new(input.Position.X, input.Position.Y)
end

UserInputService.InputBegan:Connect(function(input, processed)
	local key = keyOf(input)
	if not key then
		return
	end
	local pos = screenPos(input)
	if processed or blocked(pos) then
		presses[key] = nil
		return
	end
	presses[key] = {Start = pos, At = os.clock(), Moved = 0}
end)

UserInputService.InputChanged:Connect(function(input)
	local press = presses[input]
	if press then
		press.Moved = math.max(press.Moved, (screenPos(input) - press.Start).Magnitude)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local key = keyOf(input)
	local press = key and presses[key]
	if not press then
		return
	end
	presses[key] = nil
	local pos = screenPos(input)
	local moved = math.max(press.Moved, (pos - press.Start).Magnitude)
	-- Si ese toque fue sobre un aviso de "Grab", ya lo atendio el aviso
	if moved < TAP_MOVE and os.clock() - press.At < TAP_TIME and promptAt < press.At - 0.05 then
		tapAt(pos)
	end
end)
