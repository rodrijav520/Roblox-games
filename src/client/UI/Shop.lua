-- Shop (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Shop
-- La tienda: un catalogo de papel con tapas de cuero (mismas imagenes y letra que el cuaderno), secciones a la izquierda
-- y tarjetas con imagen, precio y estado. Tambien la ventana de la recompensa diaria.
-- No habla con el servidor: recibe los datos con :Update(data) y manda acciones con send(accion, a, b).
-- Las imagenes salen de BookArt (ver itemArt); lo que aun no tiene foto se dibuja con un icono.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local BookArt = require(Shared:WaitForChild("BookArt"))
local Common = require(script.Parent:WaitForChild("Common"))

local make, corner, stroke, label = Common.make, Common.corner, Common.stroke, Common.label

local Shop = {}
Shop.__index = Shop

local Daily = {}
Daily.__index = Daily

-- Papel, tinta y cuero
local INK = Color3.fromRGB(34, 25, 18)
local INK_SOFT = Color3.fromRGB(92, 68, 46)
local INK_RED = Color3.fromRGB(142, 34, 26)
local INK_GREEN = Color3.fromRGB(38, 92, 54)
local CREAM = Color3.fromRGB(246, 234, 206)
local CARD = Color3.fromRGB(250, 244, 226)
local LINE = Color3.fromRGB(150, 122, 84)
local BRASS = Color3.fromRGB(206, 152, 52)
local PLATE = Color3.fromRGB(226, 210, 172)
local PLATE_DARK = Color3.fromRGB(70, 50, 36)
-- Botones
local BTN_BUY = Color3.fromRGB(140, 84, 24)
local BTN_WEAR = Color3.fromRGB(84, 66, 50)
local BTN_REMOVE = Color3.fromRGB(130, 48, 38)
local BTN_GREEN = Color3.fromRGB(42, 104, 64)
local BTN_OFF = Color3.fromRGB(212, 196, 160)

local PRINT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular)
local PRINT_BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local HAND_BOLD = Font.new("rbxasset://fonts/families/Kalam.json", Enum.FontWeight.Bold)

local LEFT, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Center
local SLOT_NONE = {FlashColor = "Default", Hat = "None", Uniform = "None", Companion = "None", Title = "None"}
local CLICK_GAP = 0.65 -- segundos: un doble toque cuenta como uno

local TABS = {
	{Id = "Supplies", Hint = "One of each is used when the night starts. Tap the left button to save it instead."},
	{Id = "Upgrades", Hint = "Buy once, keep forever."},
	{Id = "Pets", Hint = "Company for the night. They don't help with the work."},
	{Id = "Titles", Hint = "Everyone sees it above your head."},
	{Id = "Clothes", Hint = "Everyone in the store sees what you wear."},
	{Id = "Flashlights", Hint = "Only the color changes, not the battery."},
	{Id = "Robux", Hint = nil},
}

local function formatTime(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end
Shop.FormatTime = formatTime

-- 1200 -> "1,200"
local function formatNumber(n)
	local s = tostring(math.floor(n))
	local out = string.gsub(string.reverse(s), "(%d%d%d)", "%1,")
	return (string.gsub(string.reverse(out), "^,", ""))
end

---------------------------------------------------------------------
-- Piezas comunes: ventana de cuero, hoja de papel, botones
---------------------------------------------------------------------
local function windowSize(Z, maxW, maxH)
	local kw, kh = 0.86, 0.86
	if Z.Compact then
		kw, kh = 0.98, 0.97
	end
	return math.floor(math.min(Z.W * kw, maxW)), math.floor(math.min(Z.H * kh, maxH))
end

local function windowFrame(gui, name)
	return make("ImageLabel", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(700, 400),
		BackgroundTransparency = 1,
		Image = BookArt.Leather,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(64, 64, 448, 448),
		SliceScale = 0.4,
		Visible = false,
		ZIndex = 20,
		Active = true,
	}, gui)
end

local function paperPage(frame)
	local page = make("Frame", {
		Name = "Page",
		BackgroundColor3 = Common.PAPER,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 21,
	}, frame)
	make("ImageLabel", {Name = "Art", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = BookArt.PageWide, ZIndex = 21}, page)
	return page
end

local function scroller(page)
	return make("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.new(1, -12, 1, -12),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = INK_SOFT,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 22,
	}, page)
end

local function closeButton(frame, onClick)
	local b = Common.button(frame, "X", Color3.fromRGB(130, 44, 34), {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 4),
		Size = UDim2.fromOffset(48, 44),
		TextSize = 20,
		ZIndex = 23,
	})
	b.Activated:Connect(onClick)
	return b
end

-- Boton de papel o de color. enabled = false: apagado, no responde
local function action(parent, text, color, enabled, props, onClick)
	local base = {FontFace = PRINT_BOLD, TextColor3 = CREAM, TextSize = 14, ZIndex = 25}
	for k, v in pairs(props) do
		base[k] = v
	end
	local b = Common.button(parent, text, color, base)
	Common.fit(b, 12, 15)
	if enabled == false then
		b.AutoButtonColor = false
		b.BackgroundColor3 = BTN_OFF
		b.TextColor3 = INK_SOFT
		stroke(b, LINE, 1, 0.3)
	elseif onClick then
		b.Activated:Connect(onClick)
	end
	return b
end

---------------------------------------------------------------------
-- Imagen de cada articulo
---------------------------------------------------------------------
-- (nombre para BookArt.Set, tinte) o nil si no tiene dibujo en las laminas
local function itemArt(item)
	if BookArt.Has(item.Id) then
		return item.Id, nil
	elseif item.Slot == "Hat" then
		return "Hat", item.Color -- viene en gris claro y se tine
	end
	return nil, nil
end

-- Respaldo de los de Robux, por clave de Config.Shop.Robux
local ROBUX_ICON = {VIP = "goal", ExtraLife = "goal", ReviveFriend = "goal", ProFlashlight = "light", Boost2x = "coin", Coins500 = "coin", Coins1500 = "coin"}

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 110, 110)), ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 200, 90)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(130, 235, 120)), ColorSequenceKeypoint.new(0.6, Color3.fromRGB(100, 210, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(150, 130, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 130, 220)),
})

-- Recuadro con la foto. props: Image, Tint, Icon, Light (color de linterna), Rainbow, Faded, Count
local function picture(card, size, props)
	local plate = make("Frame", {
		Name = "Picture",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = if props.Image then PLATE else PLATE_DARK,
		BorderSizePixel = 0,
		ZIndex = 24,
	}, card)
	corner(plate, 6)
	stroke(plate, LINE, 1, 0.2)
	if props.Image then
		BookArt.Set(make("ImageLabel", {
			Position = UDim2.fromOffset(3, 3),
			Size = UDim2.new(1, -6, 1, -6),
			BackgroundTransparency = 1,
			ImageColor3 = props.Tint or Color3.new(1, 1, 1),
			ImageTransparency = if props.Faded then 0.45 else 0,
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 25,
		}, plate), props.Image)
	else
		if props.Light then
			-- El haz pintado en el fondo, de abajo hacia arriba
			local glow = make("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 24}, plate)
			corner(glow, 6)
			make("UIGradient", {
				Color = if props.Rainbow then RAINBOW else ColorSequence.new(props.Light),
				Transparency = NumberSequence.new(0.95, if props.Faded then 0.55 else 0.1),
			}, glow)
		end
		local icon = Common.icon(plate, props.Icon or "info", math.floor(size * 0.56), if props.Light then props.Light:Lerp(Color3.new(1, 1, 1), 0.35) else nil)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
	end
	if props.Count and props.Count > 0 then
		local badge = label(plate, {
			Name = "Count",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, 5, 1, 5),
			Size = UDim2.fromOffset(30, 22),
			BackgroundTransparency = 0,
			BackgroundColor3 = INK_RED,
			TextColor3 = CREAM,
			FontFace = PRINT_BOLD,
			TextSize = 13,
			Text = "x" .. props.Count,
			TextWrapped = false,
			ZIndex = 40,
		})
		corner(badge, 11)
	end
	return plate
end

---------------------------------------------------------------------
-- Tienda
---------------------------------------------------------------------
function Shop.new(gui, send)
	local self = setmetatable({}, Shop)
	self.RawSend = send
	self.Data = nil
	self.Tab = "Supplies"
	self.LastClick = 0

	local frame = windowFrame(gui, "ShopWindow")
	self.Frame = frame
	self.Title = label(frame, {Text = "Shop", FontFace = PRINT_BOLD, TextColor3 = CREAM, TextXAlignment = LEFT, TextWrapped = false, ZIndex = 22})
	self.CloseButton = closeButton(frame, function()
		self:Close()
	end)
	-- Saldo siempre a la vista; tocarlo lleva a los paquetes de monedas
	self.CoinsButton = Common.button(frame, "", Color3.fromRGB(38, 26, 18), {Name = "Balance", FontFace = PRINT_BOLD, TextColor3 = Color3.fromRGB(255, 216, 118), ZIndex = 22})
	stroke(self.CoinsButton, BRASS, 1.5, 0.1)
	self.CoinsButton:FindFirstChildOfClass("UIPadding").PaddingLeft = UDim.new(0, 34) -- hueco para la moneda
	Common.fit(self.CoinsButton, 14, 20)
	local coin = Common.icon(self.CoinsButton, "coin", 20)
	coin.AnchorPoint = Vector2.new(0, 0.5)
	coin.Position = UDim2.new(0, -26, 0.5, 0)
	self.CoinsButton.Activated:Connect(function()
		self:SetTab("Robux")
	end)

	self.Rail = make("ScrollingFrame", {
		Name = "Sections",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = CREAM,
		CanvasSize = UDim2.fromOffset(0, #TABS * 48),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 21,
	}, frame)
	self.TabButtons = {}
	for i, tab in ipairs(TABS) do
		local b = Common.button(self.Rail, tab.Id, Common.PAPER_DARK, {
			Name = tab.Id,
			Position = UDim2.fromOffset(0, (i - 1) * 48),
			Size = UDim2.new(1, -5, 0, 44),
			FontFace = PRINT_BOLD,
			TextColor3 = INK,
			ZIndex = 22,
		})
		Common.fit(b, 12, 16)
		b.Activated:Connect(function()
			self:SetTab(tab.Id)
		end)
		self.TabButtons[tab.Id] = b
	end

	self.Page = paperPage(frame)
	self.List = scroller(self.Page)
	Common.PadPanel(frame, function()
		self:Close()
	end)
	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)
	return self
end

-- Medidas segun la pantalla. Todo se calcula aqui: asi el alto de la lista se sabe antes de dibujarla.
function Shop:Layout(Z)
	local c = Z.Compact
	local w, h = windowSize(Z, 920, 600)
	self.Frame.Size = UDim2.fromOffset(w, h)
	local head = if c then 52 else 58
	local railW = if c then 116 else 156
	self.Title.Position = UDim2.fromOffset(16, 4)
	self.Title.Size = UDim2.new(1, -260, 0, head - 8)
	self.Title.TextSize = if c then 22 else 28
	self.CloseButton.Position = UDim2.new(1, -8, 0, if c then 4 else 7)
	self.CoinsButton.AnchorPoint = Vector2.new(1, 0)
	self.CoinsButton.Position = UDim2.new(1, -64, 0, if c then 4 else 7)
	self.CoinsButton.Size = UDim2.fromOffset(if c then 122 else 140, 44)
	self.Rail.Position = UDim2.fromOffset(10, head)
	self.Rail.Size = UDim2.new(0, railW, 1, -(head + 10))
	self.Page.Position = UDim2.fromOffset(railW + 14, head)
	self.Page.Size = UDim2.new(1, -(railW + 24), 1, -(head + 10))
	self.Inner = w - (railW + 24) - 12 - 12 -- hoja menos margenes y barra
	self.Columns = math.clamp(self.Inner // 270, 1, 3)
	-- Celular con una sola columna: tarjeta baja con el boton a la derecha, para ver tres articulos a la vez
	self.RowCards = c and self.Columns == 1 and self.Inner >= 340
	self.CardH = if self.RowCards then 72 elseif c then 130 else 140
	if self.Frame.Visible then
		self:Render()
	end
end

function Shop:IsOpen()
	return self.Frame.Visible
end

function Shop:SetTab(id)
	if self.TabButtons[id] and self.Tab ~= id then
		self.Tab = id
		self.List.CanvasPosition = Vector2.zero
	end
	self:Render()
end

-- Sin seccion abre la ultima que se estaba viendo
function Shop:Open(tab)
	self.Frame.Visible = true
	self:SetTab(tab or self.Tab)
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

function Shop:Send(actionName, a, b)
	local now = os.clock()
	if now - self.LastClick < CLICK_GAP then
		return
	end
	self.LastClick = now
	self.RawSend(actionName, a, b)
end

---------------------------------------------------------------------
-- La lista se arma de arriba a abajo: self.Y es donde va lo siguiente
---------------------------------------------------------------------
function Shop:Hint(text)
	if not text or text == "" then
		return
	end
	local h = if Common.Z.Compact then 34 else 30
	local l = label(self.List, {Position = UDim2.fromOffset(4, self.Y), Size = UDim2.fromOffset(self.Inner - 4, h), Text = text, FontFace = HAND_BOLD, TextColor3 = INK_SOFT, TextXAlignment = LEFT, ZIndex = 23})
	Common.fit(l, 12, if Common.Z.Compact then 14 else 17)
	self.Y += h + 4
end

function Shop:Section(text)
	label(self.List, {Position = UDim2.fromOffset(4, self.Y), Size = UDim2.fromOffset(self.Inner - 4, 24), Text = text, FontFace = PRINT_BOLD, TextSize = if Common.Z.Compact then 15 else 18, TextColor3 = INK_RED, TextXAlignment = LEFT, TextWrapped = false, ZIndex = 23})
	make("Frame", {Position = UDim2.fromOffset(4, self.Y + 25), Size = UDim2.fromOffset(self.Inner - 4, 1), BackgroundColor3 = LINE, BorderSizePixel = 0, ZIndex = 23}, self.List)
	self.Y += 32
end

function Shop:Cards(list, draw)
	local gap = 8
	local w = math.floor((self.Inner - gap * (self.Columns - 1)) / self.Columns)
	for i, item in ipairs(list) do
		local col, row = (i - 1) % self.Columns, (i - 1) // self.Columns
		local card = make("Frame", {
			Name = "Card",
			Position = UDim2.fromOffset(2 + col * (w + gap), self.Y + 2 + row * (self.CardH + gap)),
			Size = UDim2.fromOffset(w - 2, self.CardH),
			BackgroundColor3 = CARD,
			BorderSizePixel = 0,
			ZIndex = 23,
		}, self.List)
		corner(card, 6)
		draw(card, item)
	end
	self.Y += math.ceil(#list / self.Columns) * (self.CardH + gap) + 8
end

-- Tarjeta: foto a la izquierda, nombre y descripcion; abajo el estado y el boton.
-- d: Name, Desc, Art (ver picture), Plaque (color: en vez de foto va una placa con el nombre), Status, StatusColor, On,
--    Button = {Text, Color, Enabled, Coin, Click}, Side = {Text, Color, Click}
function Shop:Fill(card, d)
	local c = Common.Z.Compact
	local row = self.RowCards
	local size = if row then 56 elseif c then 60 else 68
	stroke(card, if d.On then BRASS else LINE, if d.On then 2.5 else 1, if d.On then 0 else 0.35)
	local x, y = size + 18, if row then 4 else 7
	-- Lo que ocupan los botones a la derecha en la tarjeta baja
	local right = if not row then 0 elseif d.Side then 208 else 112
	if d.Plaque then
		local plaque = label(card, {Position = UDim2.fromOffset(10, if row then 19 else 10), Size = UDim2.new(1, -20 - right, 0, 34), BackgroundTransparency = 1, Text = d.Name, FontFace = PRINT_BOLD, TextColor3 = Color3.fromRGB(255, 240, 206), TextWrapped = false, ZIndex = 26})
		Common.fit(plaque, 12, 17)
		local back = make("Frame", {Position = plaque.Position, Size = plaque.Size, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 25}, card)
		corner(back, 5)
		stroke(back, BRASS, 1.5, 0)
		make("UIGradient", {Rotation = 90, Color = ColorSequence.new(d.Plaque:Lerp(Color3.new(1, 1, 1), 0.12), d.Plaque:Lerp(Color3.new(), 0.35))}, back)
	else
		picture(card, size, d.Art)
		local name = label(card, {Position = UDim2.fromOffset(x, y), Size = UDim2.new(1, -(x + 8 + right), 0, 22), Text = d.Name, FontFace = PRINT_BOLD, TextColor3 = INK, TextXAlignment = LEFT, TextWrapped = false, ZIndex = 24})
		Common.fit(name, 12, if c then 15 else 18)
		local desc = label(card, {Position = UDim2.fromOffset(x, y + 24), Size = UDim2.new(1, -(x + 8 + right), 0, self.CardH - (y + 24) - (if row then 2 else 54)), Text = d.Desc or "", FontFace = PRINT, TextColor3 = INK_SOFT, TextXAlignment = LEFT, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 24})
		Common.fit(desc, 12, if c then 12 else 14)
	end
	-- Fila de abajo
	local bw = if c then 104 else 124
	local bottom = if row then -(44 + (if d.Status and not d.Side then 4 else 14)) else -(44 + 7)
	local b = d.Button
	local button = action(card, b.Text, b.Color or BTN_BUY, b.Enabled, {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 1, bottom), Size = UDim2.fromOffset(bw, 44)}, b.Click)
	if b.Coin then
		local coin = Common.icon(button, "coin", 16)
		coin.AnchorPoint = Vector2.new(0, 0.5)
		coin.Position = UDim2.new(0, 2, 0.5, 0)
	end
	if d.Side then
		action(card, d.Side.Text, d.Side.Color, true, {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -(bw + 14), 1, bottom), Size = UDim2.fromOffset(if c then 96 else 116, 44)}, d.Side.Click)
	elseif d.Status then
		local s = label(card, {Position = if row then UDim2.new(1, -112, 0, 3) else UDim2.new(0, 10, 1, bottom), Size = if row then UDim2.fromOffset(104, 20) else UDim2.new(1, -(bw + 26), 0, 44), Text = d.Status, FontFace = HAND_BOLD, TextColor3 = d.StatusColor or INK_GREEN, TextXAlignment = LEFT, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 24})
		Common.fit(s, 12, if c then 15 else 17)
	end
end

-- Boton con precio en monedas (apagado si no alcanza). Devuelve boton, estado, tinta del estado y si alcanza
function Shop:PriceButton(item)
	local missing = item.Price - (self.Data.Coins or 0)
	local can = missing <= 0
	return {Text = formatNumber(item.Price), Color = BTN_BUY, Enabled = can, Coin = true, Click = function()
		self:Send("BuyItem", item.Id)
	end}, if can then nil else string.format("Need %s more", formatNumber(missing)), INK_RED, can
end

local function artOf(item, faded)
	local image, tint = itemArt(item)
	return {Image = image, Tint = tint, Icon = item.Icon or (if item.Slot == "FlashColor" then "light" else nil),
		Light = if item.Slot == "FlashColor" then item.Color else nil, Rainbow = item.Rainbow, Faded = faded}
end

function Shop:SupplyCard(card, item)
	local data = self.Data
	local count = data.Supplies and data.Supplies[item.Id] or 0
	local button, status, tint, can = self:PriceButton(item)
	local side = nil
	if count >= Config.Monetization.SupplyMax then
		button, status, tint, can = {Text = "Full", Enabled = false}, nil, nil, true
	end
	if item.Auto and count > 0 then
		local on = not (data.Equipped and data.Equipped["Use" .. item.Id] == "Off")
		side = {Text = if on then "Use next night" else "Saving it", Color = if on then BTN_GREEN else BTN_WEAR, Click = function()
			self:Send("ToggleSupply", item.Id)
		end}
	elseif count > 0 and can then
		status, tint = string.format("You have %d", count), INK_GREEN
	end
	local art = artOf(item, not can and count == 0)
	art.Count = count
	self:Fill(card, {Name = item.Name, Desc = item.Desc, Art = art, Button = button, Side = side, Status = status, StatusColor = tint})
end

function Shop:UpgradeCard(card, item)
	local owned = self.Data.Owned or {}
	local button, status, tint, can = self:PriceButton(item)
	if owned[item.Id] then
		button, status, tint, can = {Text = "Owned", Enabled = false}, "Yours forever", INK_GREEN, true
	elseif item.Requires and not owned[item.Requires] then
		button, status, tint, can = {Text = "Locked", Enabled = false}, "Buy the previous one first", INK_SOFT, false
	end
	self:Fill(card, {Name = item.Name, Desc = item.Desc, Art = artOf(item, not can), Button = button, Status = status, StatusColor = tint})
end

local WEAR_DESC = {FlashColor = "Changes the color of your light.", Hat = "Fits over your hair.", Uniform = "Fits any avatar."}

function Shop:WearCard(card, item)
	local data = self.Data
	local slot = item.Slot
	local on = data.Equipped ~= nil and data.Equipped[slot] == item.Id
	local owned = (data.Owned and data.Owned[item.Id]) or (item.Pass and data.Passes and data.Passes[item.Pass])
	local button, status, tint, can = self:PriceButton(item)
	if owned then
		can = true
		if on then
			-- El mismo boton lo quita
			status, tint = "In use", INK_GREEN
			button = {Text = "Take off", Color = BTN_REMOVE, Click = function()
				self:Send("Equip", slot, SLOT_NONE[slot])
			end}
		else
			status, tint = "Owned", INK_SOFT
			button = {Text = "Equip", Color = BTN_WEAR, Click = function()
				self:Send("Equip", slot, item.Id)
			end}
		end
	elseif item.Pass then
		can = false
		button, status = {Text = item.Pass .. " only", Enabled = false}, nil
	end
	local desc = item.Desc or (if item.Pass then "Comes with the " .. item.Pass .. " pass." else WEAR_DESC[slot])
	self:Fill(card, {Name = item.Name, Desc = desc, Art = artOf(item, not can), Plaque = if slot == "Title" then item.Color else nil,
		Button = button, Status = status, StatusColor = tint, On = on and owned})
end

function Shop:RobuxCard(card, e)
	local data = self.Data
	local key = e.Key
	local price = formatNumber((data.Prices and data.Prices[key]) or e.Price)
	local button, status = nil, nil
	if e.Kind == "Pass" and data.Passes and data.Passes[key] then
		button, status = {Text = "Owned", Enabled = false}, "Yours forever"
	elseif not (data.Buyable and data.Buyable[key]) then
		button = {Text = "Coming soon", Enabled = false}
	else
		-- "Test": en Studio, cuando todavia no esta a la venta
		local real = data.Real and data.Real[key]
		button = {Text = if real then "R$ " .. price else "Test (R$ " .. price .. ")", Color = BTN_GREEN, Click = function()
			self:Send("Robux", key)
		end}
	end
	local b = data.Boosts or {}
	if key == "ExtraLife" and (b.ExtraLives or 0) > 0 then
		status = string.format("You have %d", b.ExtraLives)
	elseif key == "ReviveFriend" and (b.FriendRevives or 0) > 0 then
		status = string.format("You have %d", b.FriendRevives)
	elseif key == "Boost2x" and (b.Coins2xLeft or 0) > 0 then
		status = "2x coins: " .. formatTime(b.Coins2xLeft) .. " left"
	end
	self:Fill(card, {Name = e.Name, Desc = e.Desc, Art = {Image = if BookArt.Has(key) then key else nil, Icon = ROBUX_ICON[key]}, Button = button, Status = status})
end

function Shop:SlotCards(slot)
	local list = {}
	for _, item in ipairs(Config.Shop.Cosmetics) do
		if item.Slot == slot then
			table.insert(list, item)
		end
	end
	self:Cards(list, function(card, item)
		self:WearCard(card, item)
	end)
end

function Shop:RobuxCards(wanted)
	local list = {}
	for _, e in ipairs(Config.Shop.Robux) do
		if wanted(e) then
			table.insert(list, e)
		end
	end
	self:Cards(list, function(card, e)
		self:RobuxCard(card, e)
	end)
end

function Shop:Render()
	self.List:ClearAllChildren()
	for id, b in pairs(self.TabButtons) do
		b.BackgroundColor3 = if id == self.Tab then Common.PAPER else Color3.fromRGB(170, 146, 104)
		b.TextColor3 = if id == self.Tab then INK_RED else INK
	end
	self.Y = 2
	local data = self.Data
	if not data then
		self.CoinsButton.Text = "..."
		label(self.List, {Position = UDim2.fromOffset(4, 10), Size = UDim2.fromOffset(self.Inner, 40), Text = "Loading...", FontFace = PRINT, TextSize = 18, TextColor3 = INK, ZIndex = 23})
		return
	end
	self.CoinsButton.Text = formatNumber(data.Coins or 0)

	if data.CanTransact == false then
		self:Hint("Your data is still loading")
	end
	for _, tab in ipairs(TABS) do
		if tab.Id == self.Tab then
			self:Hint(tab.Hint)
		end
	end
	if self.Tab == "Supplies" then
		self:Cards(Config.Shop.Supplies, function(card, item)
			self:SupplyCard(card, item)
		end)
	elseif self.Tab == "Upgrades" then
		local function draw(card, item)
			self:UpgradeCard(card, item)
		end
		self:Section("Store gear")
		self:Cards(Config.Shop.Upgrades, draw)
		self:Section("Flashlight")
		self:Cards(Config.Shop.BatteryUpgrades, draw)
	elseif self.Tab == "Pets" then
		self:SlotCards("Companion")
	elseif self.Tab == "Titles" then
		self:SlotCards("Title")
	elseif self.Tab == "Clothes" then
		self:Section("Caps")
		self:SlotCards("Hat")
		self:Section("Uniforms")
		self:SlotCards("Uniform")
	elseif self.Tab == "Flashlights" then
		self:SlotCards("FlashColor")
	else
		if (data.Mult or 1) > 1 then
			self:Hint(string.format("Coin multiplier x%.1f", data.Mult))
		end
		self:Section("Coin packs")
		self:RobuxCards(function(e)
			return e.Coins ~= nil
		end)
		self:Section("Game passes (yours forever)")
		self:RobuxCards(function(e)
			return e.Kind == "Pass"
		end)
		self:Section("Lives and boosts")
		self:RobuxCards(function(e)
			return e.Kind == "Product" and e.Coins == nil
		end)
	end
	self.List.CanvasSize = UDim2.fromOffset(0, self.Y)
end

---------------------------------------------------------------------
-- Recompensa diaria
---------------------------------------------------------------------
function Shop.newDaily(gui, send)
	local self = setmetatable({}, Daily)
	self.Data = nil
	local frame = windowFrame(gui, "DailyWindow")
	self.Frame = frame
	self.Title = label(frame, {Position = UDim2.fromOffset(16, 4), Size = UDim2.new(1, -80, 0, 44), Text = "Daily reward", FontFace = PRINT_BOLD, TextColor3 = CREAM, TextXAlignment = LEFT, TextWrapped = false, ZIndex = 22})
	self.CloseButton = closeButton(frame, function()
		self:Close()
	end)
	self.Page = paperPage(frame)
	-- Con scroll por si la pantalla es muy baja. El boton queda fijo abajo.
	self.Scroll = scroller(self.Page)
	self.Button = Common.button(self.Page, "Claim", BTN_GREEN, {AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(220, 46), FontFace = PRINT_BOLD, TextColor3 = CREAM, ZIndex = 24})
	Common.fit(self.Button, 12, 19)
	self.Button.Activated:Connect(function()
		if self.Data and self.Data.DailyAvailable then
			send("ClaimDaily")
		end
	end)
	Common.PadPanel(frame, function()
		self:Close()
	end)
	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)
	return self
end

-- 7 tarjetas en una fila si caben (al menos 74 de ancho cada una); si no, 4 arriba y 3 abajo
function Daily:Layout(Z)
	local c = Z.Compact
	local w, h = windowSize(Z, 760, 360)
	self.Frame.Size = UDim2.fromOffset(w, h)
	self.Title.TextSize = if c then 22 else 28
	self.Page.Position = UDim2.fromOffset(10, 52)
	self.Page.Size = UDim2.new(1, -20, 1, -62)
	self.Scroll.Size = UDim2.new(1, -12, 1, -(6 + 62))
	self.Inner = w - 20 - 12 - 12
	self.PerRow = if (self.Inner - 36) / 7 >= 74 then 7 else 4
	self:Render()
end

local DAILY_ICON = {Tips = "coin", Battery = "light", ExtraLife = "goal"}

function Daily:Render()
	local data = self.Data
	self.Scroll:ClearAllChildren()
	if not data or not self.Inner then
		return
	end
	local c = Common.Z.Compact
	local subtitle = label(self.Scroll, {Position = UDim2.fromOffset(4, 0), Size = UDim2.fromOffset(self.Inner - 4, if c then 20 else 30), Text = "Come back every day. If you skip a day, the streak starts over.", FontFace = HAND_BOLD, TextColor3 = INK_SOFT, TextXAlignment = CENTER, ZIndex = 23})
	Common.fit(subtitle, 12, if c then 14 else 17)
	local gap = 6
	local cellW = math.floor((self.Inner - gap * (self.PerRow - 1)) / self.PerRow)
	local cellH = if self.PerRow ~= 7 then 118 elseif c then 112 else 138
	local top = if c then 24 else 34
	local day = data.DailyDay or 1
	local available = data.DailyAvailable == true
	local claimed = if available then day - 1 else (if day == 1 then 7 else day - 1)
	for i, reward in ipairs(Config.DailyRewards) do
		local isNow = available and i == day
		local done = i <= claimed
		local col, row = (i - 1) % self.PerRow, (i - 1) // self.PerRow
		local tile = make("Frame", {
			Name = "Day" .. i,
			Position = UDim2.fromOffset(2 + col * (cellW + gap), top + row * (cellH + gap)),
			Size = UDim2.fromOffset(cellW - 2, cellH),
			BackgroundColor3 = if isNow then Color3.fromRGB(255, 236, 180) elseif done then PLATE else CARD,
			BorderSizePixel = 0,
			ZIndex = 23,
		}, self.Scroll)
		corner(tile, 6)
		stroke(tile, if isNow then BRASS else LINE, if isNow then 2.5 else 1, if isNow then 0 else 0.35)
		local dayLabel = label(tile, {Position = UDim2.fromOffset(2, 4), Size = UDim2.new(1, -4, 0, 20), Text = "Day " .. i, FontFace = PRINT_BOLD, TextColor3 = if isNow then INK_RED else INK, TextWrapped = false, ZIndex = 24})
		Common.fit(dayLabel, 12, 15)
		if reward.Type == "Coins" then
			BookArt.Set(make("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 26), Size = UDim2.fromOffset(36, 36), BackgroundTransparency = 1, ImageTransparency = if done then 0.5 else 0, ScaleType = Enum.ScaleType.Fit, ZIndex = 24}, tile), "Coin")
		else
			local plate = make("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 26), Size = UDim2.fromOffset(36, 36), BackgroundColor3 = PLATE_DARK, BackgroundTransparency = if done then 0.5 else 0, BorderSizePixel = 0, ZIndex = 24}, tile)
			corner(plate, 6)
			local icon = Common.icon(plate, DAILY_ICON[reward.Type] or "info", 22)
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.fromScale(0.5, 0.5)
		end
		local foot = if done then 20 else 4
		local rewardLabel = label(tile, {Position = UDim2.fromOffset(4, 62), Size = UDim2.new(1, -8, 1, -(62 + foot)), Text = reward.Label, FontFace = PRINT, TextColor3 = if done then INK_SOFT else INK, ZIndex = 24})
		Common.fit(rewardLabel, 12, 14)
		if done then
			local doneLabel = label(tile, {Position = UDim2.new(0, 2, 1, -20), Size = UDim2.new(1, -4, 0, 18), Text = "Claimed", FontFace = HAND_BOLD, TextColor3 = INK_GREEN, TextWrapped = false, ZIndex = 24})
			Common.fit(doneLabel, 12, 14)
		end
	end
	local rows = math.ceil(#Config.DailyRewards / self.PerRow)
	self.Scroll.CanvasSize = UDim2.fromOffset(0, top + rows * (cellH + gap) + 4)
	self.Button.Text = if available then "Claim Day " .. day else "Come back tomorrow"
	self.Button.AutoButtonColor = available
	self.Button.BackgroundColor3 = if available then BTN_GREEN else BTN_OFF
	self.Button.TextColor3 = if available then CREAM else INK_SOFT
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
