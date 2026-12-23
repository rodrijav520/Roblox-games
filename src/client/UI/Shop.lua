-- Shop (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Shop
-- Ventana de la tienda (pestanas Robux / Coins / Cosmetics) y ventana de la recompensa diaria.
-- No habla con el servidor: recibe los datos con :Update(data) y manda acciones con send(accion, a, b).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local BookArt = require(Shared:WaitForChild("BookArt"))
local Common = require(script.Parent:WaitForChild("Common"))

local make, corner, stroke, label = Common.make, Common.corner, Common.stroke, Common.label

local Shop = {}
Shop.__index = Shop

local GOLD = Color3.fromRGB(255, 215, 90)
local PANEL = Color3.fromRGB(24, 26, 34)
local ROW = Color3.fromRGB(36, 38, 50)
local MUTED = Color3.fromRGB(176, 178, 190)
local BTN = Color3.fromRGB(78, 84, 100)
local BTN_ROBUX = Color3.fromRGB(46, 112, 72)
local BTN_OFF = Color3.fromRGB(52, 52, 58)
local BTN_ON = Color3.fromRGB(120, 92, 52)
local BTN_OFF_WEAR = Color3.fromRGB(128, 60, 52)

local Daily = {}
Daily.__index = Daily

local TABS = {"Robux", "Coins", "Cosmetics"}
local SLOT_TITLES = {FlashColor = "Flashlight colors", Hat = "Caps", Uniform = "Uniforms"}
local SLOT_NONE = {FlashColor = "Default", Hat = "None", Uniform = "None"}

local function formatTime(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end
Shop.FormatTime = formatTime

local function windowFrame(gui, name, maxW, maxH)
	local frame = make("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.86, 0.84),
		BackgroundColor3 = PANEL,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 20,
		Active = true,
	}, gui)
	corner(frame, 12)
	stroke(frame, Color3.fromRGB(110, 96, 70), 2, 0.2)
	make("UISizeConstraint", {MaxSize = Vector2.new(maxW, maxH), MinSize = Vector2.new(300, 240)}, frame)
	return frame
end

-- Tamano de la ventana segun la pantalla: en celular casi toda la pantalla
local function sizeWindow(frame, Z)
	if Z.Compact then
		frame.Size = UDim2.fromScale(0.95, 0.94)
	else
		frame.Size = UDim2.fromScale(0.86, 0.84)
	end
end

local function closeButton(frame, onClick)
	local b = Common.button(frame, "X", Color3.fromRGB(120, 40, 36), {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.new(0, 40, 0, 36),
		TextSize = 18,
		ZIndex = 22,
	})
	b.MouseButton1Click:Connect(onClick)
	return b
end

---------------------------------------------------------------------
-- Tienda
---------------------------------------------------------------------
function Shop.new(gui, send)
	local self = setmetatable({}, Shop)
	self.Send = send
	self.Data = nil
	self.Tab = "Robux"

	local frame = windowFrame(gui, "ShopWindow", 780, 500)
	self.Frame = frame
	self.Title = label(frame, {Size = UDim2.new(0, 160, 0, 36), Position = UDim2.new(0, 16, 0, 8), Text = "Shop", Font = Common.UI_BOLD, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, ZIndex = 21})
	self.CoinsLabel = label(frame, {Size = UDim2.new(0, 190, 0, 36), Position = UDim2.new(1, -250, 0, 8), Text = "Coins 0", Font = Common.UI_BOLD, TextSize = 22, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, ZIndex = 21})
	self.CloseButton = closeButton(frame, function()
		self:Close()
	end)

	self.TabBar = make("Frame", {Size = UDim2.new(1, -24, 0, 38), Position = UDim2.new(0, 12, 0, 50), BackgroundTransparency = 1, ZIndex = 21}, frame)
	make("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, self.TabBar)
	self.TabButtons = {}
	for i, name in ipairs(TABS) do
		local b = Common.button(self.TabBar, name, BTN, {Size = UDim2.new(0, 120, 1, 0), TextSize = 17, LayoutOrder = i, ZIndex = 22})
		b.MouseButton1Click:Connect(function()
			self.Tab = name
			self:Render()
		end)
		self.TabButtons[name] = b
	end

	self.Info = label(frame, {Size = UDim2.new(1, -28, 0, 24), Position = UDim2.new(0, 14, 0, 92), Text = "", TextSize = 15, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, ZIndex = 21})

	local list = make("ScrollingFrame", {
		Size = UDim2.new(1, -24, 1, -128),
		Position = UDim2.new(0, 12, 0, 118),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 21,
	}, frame)
	make("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, list)
	self.List = list
	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)
	return self
end

-- Medidas segun la pantalla (celular: ventana grande y letra mas chica; nada se sale de la ventana)
function Shop:Layout(Z)
	local c = Z.Compact
	sizeWindow(self.Frame, Z)
	self.Title.Size = UDim2.new(0, 120, 0, if c then 44 else 36)
	self.Title.Position = UDim2.new(0, 14, 0, if c then 2 else 8)
	self.Title.TextSize = if c then 20 else 26
	self.CoinsLabel.Size = UDim2.new(1, -(140 + (if c then 44 else 40) + 20), 0, if c then 44 else 36)
	self.CoinsLabel.Position = UDim2.new(0, 140, 0, if c then 2 else 8)
	self.CoinsLabel.TextSize = if c then 17 else 22
	self.CoinsLabel.TextXAlignment = Enum.TextXAlignment.Right
	self.CloseButton.Size = UDim2.new(0, if c then 44 else 40, 0, if c then 44 else 36)
	self.CloseButton.Position = UDim2.new(1, -(if c then 4 else 8), 0, if c then 2 else 8)
	self.TabBar.Size = UDim2.new(1, -24, 0, if c then 40 else 38)
	self.TabBar.Position = UDim2.new(0, 12, 0, if c then 48 else 50)
	for _, b in pairs(self.TabButtons) do
		b.Size = UDim2.new(0, if c then 96 else 120, 1, 0)
		b.TextSize = if c then 14 else 17
	end
	self.Info.Size = UDim2.new(1, -28, 0, if c then 18 else 24)
	self.Info.Position = UDim2.new(0, 14, 0, if c then 90 else 92)
	self.Info.TextSize = if c then 12 else 15
	local top = if c then 110 else 118
	self.List.Position = UDim2.new(0, 12, 0, top)
	self.List.Size = UDim2.new(1, -24, 1, -(top + 8))
	if self.Frame.Visible then
		self:Render()
	end
end

function Shop:IsOpen()
	return self.Frame.Visible
end

function Shop:Open(tab)
	if tab then
		self.Tab = tab
	end
	self.Frame.Visible = true
	self:Render()
end

function Shop:Close()
	self.Frame.Visible = false
end

function Shop:Update(data)
	self.Data = data
	if self.Frame.Visible then
		self:Render()
	end
end

local order = 0
local function nextOrder()
	order += 1
	return order
end

local function sectionTitle(parent, text)
	local c = Common.Z.Compact
	label(parent, {Size = UDim2.new(1, -8, 0, if c then 20 else 26), Text = text, Font = Common.UI_BOLD, TextSize = if c then 14 else 16, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, LayoutOrder = nextOrder(), ZIndex = 22})
end

-- Una fila: nombre, descripcion y un boton a la derecha
local function row(parent, props)
	local c = Common.Z.Compact
	local btnW = if c then 104 else 130
	local f = make("Frame", {Size = UDim2.new(1, -8, 0, if c then 56 else 64), BackgroundColor3 = ROW, BorderSizePixel = 0, LayoutOrder = nextOrder(), ZIndex = 22}, parent)
	corner(f, 8)
	local left, descLeft = 12, 12
	if props.Picture then
		-- Foto de la prenda (las gorras se tinen con su color)
		local size = if c then 48 else 56
		local plate = make("Frame", {Size = UDim2.fromOffset(size, size), Position = UDim2.new(0, 4, 0.5, -size // 2), BackgroundColor3 = Color3.fromRGB(62, 64, 78), BorderSizePixel = 0, ZIndex = 23}, f)
		corner(plate, 6)
		make("ImageLabel", {Size = UDim2.new(1, -6, 1, -6), Position = UDim2.fromOffset(3, 3), BackgroundTransparency = 1, Image = props.Picture, ImageColor3 = props.PictureTint or Color3.new(1, 1, 1), ScaleType = Enum.ScaleType.Fit, ZIndex = 24}, plate)
		left = size + 14
		descLeft = left
	elseif props.Swatch then
		local sw = make("Frame", {Size = UDim2.new(0, 18, 0, 18), Position = UDim2.new(0, 12, 0, if c then 6 else 8), BackgroundColor3 = props.Swatch, BorderSizePixel = 0, ZIndex = 23}, f)
		corner(sw, 9)
		left = 38
	end
	local nameH = if c then 20 else 22
	local nameLabel = label(f, {Size = UDim2.new(1, -(left + btnW + 20), 0, nameH), Position = UDim2.new(0, left, 0, if c then 4 else 5), Text = props.Name, Font = Common.UI_BOLD, TextSize = if c then 15 else 17, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, ZIndex = 23})
	Common.fit(nameLabel, 12, if c then 15 else 17)
	local descLabel = label(f, {Size = UDim2.new(1, -(descLeft + btnW + 20), 0, if c then 26 else 32), Position = UDim2.new(0, descLeft, 0, if c then 25 else 28), Text = props.Desc or "", TextSize = if c then 12 else 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 23})
	Common.fit(descLabel, 12, if c then 12 else 13)
	local b = Common.button(f, props.Button, props.Color or BTN, {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.new(0, btnW, 0, if c then 44 else 42), TextSize = if c then 14 else 15, ZIndex = 23})
	Common.fit(b, 12, if c then 14 else 15)
	if props.Enabled == false then
		b.AutoButtonColor = false
		b.BackgroundColor3 = BTN_OFF
		b.TextColor3 = Color3.fromRGB(150, 150, 156)
	elseif props.OnClick then
		b.MouseButton1Click:Connect(props.OnClick)
	end
	return f
end

function Shop:RenderRobux(data)
	local send = self.Send
	local function entryRow(e)
		local key = e.Key
		local price = (data.Prices and data.Prices[key]) or e.Price
		local text, enabled = "", true
		if e.Kind == "Pass" and data.Passes and data.Passes[key] then
			text, enabled = "Owned", false
		elseif not (data.Buyable and data.Buyable[key]) then
			text, enabled = "Coming soon", false
		elseif data.Real and data.Real[key] then
			text = "R$ " .. price
		else
			text = "Test (R$ " .. price .. ")"
		end
		row(self.List, {Name = e.Name, Desc = e.Desc, Button = text, Color = BTN_ROBUX, Enabled = enabled, OnClick = function()
			send("Robux", key)
		end})
	end
	sectionTitle(self.List, "Game passes (yours forever)")
	for _, e in ipairs(Config.Shop.Robux) do
		if e.Kind == "Pass" then
			entryRow(e)
		end
	end
	sectionTitle(self.List, "Lives and boosts")
	for _, e in ipairs(Config.Shop.Robux) do
		if e.Kind == "Product" and not e.Coins then
			entryRow(e)
		end
	end
	sectionTitle(self.List, "Coin packs")
	for _, e in ipairs(Config.Shop.Robux) do
		if e.Coins then
			entryRow(e)
		end
	end
end

function Shop:RenderCoins(data)
	local send = self.Send
	local function upgradeRow(item)
		local owned = data.Owned and data.Owned[item.Id]
		local locked = item.Requires and not (data.Owned and data.Owned[item.Requires])
		local text, enabled = tostring(item.Price) .. " coins", true
		if owned then
			text, enabled = "Owned", false
		elseif locked then
			text, enabled = "Locked", false
		elseif (data.Coins or 0) < item.Price then
			text = tostring(item.Price) .. " coins"
		end
		row(self.List, {Name = item.Name, Desc = item.Desc, Button = text, Color = BTN_ON, Enabled = enabled, OnClick = function()
			send("BuyItem", item.Id)
		end})
	end
	sectionTitle(self.List, "Flashlight")
	for _, item in ipairs(Config.Shop.BatteryUpgrades) do
		upgradeRow(item)
	end
	sectionTitle(self.List, "Store gear")
	for _, item in ipairs(Config.Shop.Upgrades) do
		upgradeRow(item)
	end
end

function Shop:RenderCosmetics(data)
	local send = self.Send
	for _, slot in ipairs({"FlashColor", "Hat", "Uniform"}) do
		sectionTitle(self.List, SLOT_TITLES[slot])
		local equipped = (data.Equipped and data.Equipped[slot]) or SLOT_NONE[slot]
		for _, item in ipairs(Config.Shop.Cosmetics) do
			if item.Slot == slot then
				local owned = (data.Owned and data.Owned[item.Id]) or (item.Pass and data.Passes and data.Passes[item.Pass])
				local text, enabled, color, click = "", true, BTN, nil
				if equipped == item.Id then
					-- El mismo boton lo quita
					text, color = "Take off", BTN_OFF_WEAR
					click = function()
						send("Equip", slot, SLOT_NONE[slot])
					end
				elseif owned then
					text = "Equip"
					click = function()
						send("Equip", slot, item.Id)
					end
				elseif item.Pass then
					text, enabled = item.Pass .. " only", false
				else
					text, color = tostring(item.Price) .. " coins", BTN_ON
					click = function()
						send("BuyItem", item.Id)
					end
				end
				row(self.List, {Name = item.Name, Desc = if equipped == item.Id then "You're wearing it." elseif item.Pass then ("Comes with the " .. item.Pass .. " pass.") else "", Picture = BookArt.Shop[item.Id] or (if slot == "Hat" then BookArt.Shop.Cap else nil), PictureTint = if slot == "Hat" then item.Color else nil, Button = text, Color = color, Enabled = enabled, Swatch = item.Color, OnClick = click})
			end
		end
	end
end

function Shop:Render()
	order = 0
	for _, c in ipairs(self.List:GetChildren()) do
		if not c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
	for name, b in pairs(self.TabButtons) do
		b.BackgroundColor3 = if name == self.Tab then BTN_ON else BTN
	end
	local data = self.Data
	if not data then
		label(self.List, {Size = UDim2.new(1, 0, 0, 40), Text = "Loading...", TextSize = 18, ZIndex = 22})
		return
	end
	self.CoinsLabel.Text = "Coins " .. (data.Coins or 0)
	local b = data.Boosts or {}
	local parts = {}
	if self.Tab == "Robux" then
		table.insert(parts, "Extra Lives: " .. (b.ExtraLives or 0))
		table.insert(parts, "Friend revives: " .. (b.FriendRevives or 0))
		if (b.Coins2xLeft or 0) > 0 then
			table.insert(parts, "2x coins: " .. formatTime(b.Coins2xLeft) .. " left")
		end
	end
	if (data.Mult or 1) > 1 then
		table.insert(parts, string.format("Coin multiplier x%.1f", data.Mult))
	end
	if data.CanTransact == false then
		table.insert(parts, "Your data is still loading")
	end
	self.Info.Text = table.concat(parts, "   |   ")

	if self.Tab == "Robux" then
		self:RenderRobux(data)
	elseif self.Tab == "Coins" then
		self:RenderCoins(data)
	else
		self:RenderCosmetics(data)
	end
end

---------------------------------------------------------------------
-- Recompensa diaria
---------------------------------------------------------------------
function Shop.newDaily(gui, send)
	local self = setmetatable({}, Daily)
	self.Send = send
	self.Data = nil
	local frame = windowFrame(gui, "DailyWindow", 640, 380)
	self.Frame = frame
	self.Title = label(frame, {Size = UDim2.new(1, -70, 0, 36), Position = UDim2.new(0, 16, 0, 8), Text = "Daily reward", Font = Common.UI_BOLD, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, ZIndex = 21})
	self.CloseButton = closeButton(frame, function()
		self:Close()
	end)

	-- Contenido con scroll (por si la pantalla es baja): la frase y la cuadricula de dias. El boton queda fijo abajo.
	local scroll = make("ScrollingFrame", {
		Name = "Content",
		Size = UDim2.new(1, -24, 1, -110),
		Position = UDim2.new(0, 12, 0, 50),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 21,
	}, frame)
	make("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center}, scroll)
	self.Scroll = scroll
	self.Subtitle = label(scroll, {Size = UDim2.new(1, -8, 0, 22), Text = "Come back every day. If you skip a day, the streak starts over.", TextSize = 15, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, LayoutOrder = 1, ZIndex = 21})

	local grid = make("Frame", {Size = UDim2.new(1, -8, 0, 200), BackgroundTransparency = 1, LayoutOrder = 2, ZIndex = 21}, scroll)
	self.GridLayout = make("UIGridLayout", {CellSize = UDim2.new(0, 80, 0, 96), CellPadding = UDim2.new(0, 6, 0, 6), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center}, grid)
	self.Grid = grid
	self.Button = Common.button(frame, "Claim", BTN_ROBUX, {AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(0, 200, 0, 46), TextSize = 19, ZIndex = 22})
	Common.fit(self.Button, 12, 19)
	self.Button.MouseButton1Click:Connect(function()
		if self.Data and self.Data.DailyAvailable then
			send("ClaimDaily")
		end
	end)
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:Relayout()
	end)
	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)
	return self
end

-- Medidas segun la pantalla
function Daily:Layout(Z)
	local c = Z.Compact
	sizeWindow(self.Frame, Z)
	self.Title.TextSize = if c then 20 else 26
	self.Title.Size = UDim2.new(1, -70, 0, if c then 44 else 36)
	self.Title.Position = UDim2.new(0, 14, 0, if c then 2 else 8)
	self.CloseButton.Size = UDim2.new(0, if c then 44 else 40, 0, if c then 44 else 36)
	self.CloseButton.Position = UDim2.new(1, -(if c then 4 else 8), 0, if c then 2 else 8)
	local top = if c then 48 else 50
	local bottom = if c then 56 else 70
	self.Scroll.Position = UDim2.new(0, 12, 0, top)
	self.Scroll.Size = UDim2.new(1, -24, 1, -(top + bottom))
	self.Subtitle.TextSize = if c then 13 else 15
	self.Subtitle.Size = UDim2.new(1, -8, 0, if c then 18 else 22)
	self.Button.Size = UDim2.new(0, if c then 200 else 220, 0, if c then 44 else 46)
	self.Button.Position = UDim2.new(0.5, 0, 1, -(if c then 6 else 12))
	self:Relayout()
end

-- 7 tarjetas en una fila si caben (al menos 74 de ancho cada una); si no, 4 arriba y 3 abajo. Todo dentro del panel.
function Daily:Relayout()
	local c = Common.Z.Compact
	local gap = 6
	local w = self.Scroll.AbsoluteSize.X - 12
	if w < 60 then
		w = 540
	end
	local perRow = if (w - gap * 6) / 7 >= 74 then 7 else 4
	local cellW = math.floor((w - gap * (perRow - 1)) / perRow)
	local cellH = if c then (if perRow == 7 then 84 else 66) else 96
	local rows = math.ceil(#Config.DailyRewards / perRow)
	self.GridLayout.CellSize = UDim2.new(0, cellW, 0, cellH)
	self.GridLayout.CellPadding = UDim2.new(0, gap, 0, gap)
	self.GridLayout.FillDirectionMaxCells = perRow
	self.Grid.Size = UDim2.new(1, -8, 0, rows * cellH + (rows - 1) * gap + 4)
end

function Daily:Render()
	local data = self.Data
	local c = Common.Z.Compact
	for _, ch in ipairs(self.Grid:GetChildren()) do
		if not ch:IsA("UIGridLayout") then
			ch:Destroy()
		end
	end
	if not data then
		return
	end
	self:Relayout()
	local day = data.DailyDay or 1
	local available = data.DailyAvailable == true
	local claimed = if available then day - 1 else (if day == 1 then 7 else day - 1)
	for i, reward in ipairs(Config.DailyRewards) do
		local isNow = available and i == day
		local done = i <= claimed
		local tile = make("Frame", {
			LayoutOrder = i,
			BackgroundColor3 = if isNow then Color3.fromRGB(70, 58, 30) else ROW,
			BorderSizePixel = 0,
			ZIndex = 22,
		}, self.Grid)
		corner(tile, 8)
		if isNow then
			stroke(tile, GOLD, 2, 0)
		end
		local dayLabel = label(tile, {Size = UDim2.new(1, 0, 0, if c then 18 else 22), Position = UDim2.new(0, 0, 0, 3), Text = "Day " .. i, Font = Common.UI_BOLD, TextSize = if c then 14 else 15, TextColor3 = if isNow then GOLD else Common.WHITE, TextWrapped = false, ZIndex = 23})
		Common.fit(dayLabel, 12, if c then 14 else 15)
		local rewardLabel = label(tile, {Size = UDim2.new(1, -8, 1, -(if c then 40 else 50)), Position = UDim2.new(0, 4, 0, if c then 21 else 26), Text = reward.Label, TextSize = if c then 12 else 13, ZIndex = 23, TextColor3 = if done then MUTED else Common.WHITE})
		Common.fit(rewardLabel, 12, if c then 12 else 13)
		if done then
			local doneLabel = label(tile, {Size = UDim2.new(1, 0, 0, if c then 16 else 20), Position = UDim2.new(0, 0, 1, -(if c then 18 else 22)), Text = "Claimed", TextSize = if c then 12 else 13, TextColor3 = Color3.fromRGB(120, 190, 130), TextWrapped = false, ZIndex = 23})
			Common.fit(doneLabel, 12, if c then 12 else 13)
		end
	end
	if available then
		self.Button.Text = "Claim Day " .. day
		self.Button.AutoButtonColor = true
		self.Button.BackgroundColor3 = BTN_ROBUX
		self.Button.TextColor3 = Common.WHITE
	else
		self.Button.Text = "Come back tomorrow"
		self.Button.AutoButtonColor = false
		self.Button.BackgroundColor3 = BTN_OFF
		self.Button.TextColor3 = Color3.fromRGB(150, 150, 156)
	end
end

function Daily:IsOpen()
	return self.Frame.Visible
end

function Daily:Open()
	self.Frame.Visible = true
	self:Render()
end

function Daily:Close()
	self.Frame.Visible = false
end

function Daily:Update(data)
	self.Data = data
	if self.Frame.Visible then
		self:Render()
	end
end

return Shop
