-- Mobile (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Mobile
-- Columna de botones arriba a la derecha (Libro, Reportar, Linterna con la bateria dentro), igual en PC y en celular.
-- Cada boton: placa con filo de laton, icono y una palabra corta. En celular miden al menos 44 puntos reales y quedan arriba, lejos del
-- salto (abajo a la derecha); el joystick (abajo a la izquierda) queda libre. En PC muestran la tecla en la esquina.
-- El tamano sale de Common.Z (zonas de pantalla).

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Mobile = {}
Mobile.__index = Mobile

local ACTIVE = Color3.fromRGB(78, 56, 24) -- placa entibiada: cuaderno abierto o linterna prendida
local SEGMENTS = 5
local CHARGE = Color3.fromRGB(240, 212, 132)
local CHARGE_LOW = Color3.fromRGB(232, 104, 82)

local function iconButton(parent, kind, word, key, order)
	local b = make("TextButton", {
		Name = word,
		Size = UDim2.fromOffset(68, 50),
		Text = "",
		LayoutOrder = order,
		ZIndex = 20,
	}, parent)
	local plate = Common.enamel(b, Common.PLATE)
	local face = plate.Face
	face.BackgroundTransparency = Common.PLATE_ALPHA
	local icon = Common.icon(face, kind, 24)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 4)
	local t = label(face, {
		Size = UDim2.new(1, -4, 0, 14),
		Position = UDim2.new(0, 2, 1, -21),
		Font = Common.UI_BOLD,
		TextColor3 = Common.CREAM,
		TextSize = Common.MIN_TEXT,
		Text = word,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 23,
	})
	-- Tecla en PC, dibujada como teclita
	local cap = nil
	if key then
		cap = make("Frame", {
			Name = "Key",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 4),
			Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = Common.CREAM,
			BorderSizePixel = 0,
			ZIndex = 23,
		}, face)
		Common.corner(cap, 4)
		label(cap, {
			Size = UDim2.fromScale(1, 1),
			Font = Common.UI_BOLD,
			TextSize = Common.MIN_TEXT,
			TextColor3 = Common.INK,
			Text = key,
			TextWrapped = false,
			ZIndex = 24,
		})
	end
	return {Button = b, Face = face, Stroke = plate.Stroke, Icon = icon, Text = t, Key = cap}
end

-- Color de la placa y del filo segun el estado
local function paint(part, active, color)
	part.Face.BackgroundColor3 = if active then color else Common.PLATE
	part.Stroke.Color = if active then Common.BRASS_LIVE else Common.BRASS
	part.Stroke.Transparency = if active then 0 else Common.BRASS_ALPHA
end

-- deps: {OnBook, OnReport, OnLight, OnRules}
function Mobile.new(gui, deps)
	local self = setmetatable({}, Mobile)
	local column = make("Frame", {
		Name = "ActionButtons",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 4),
		Size = UDim2.fromOffset(58, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 20,
	}, gui)
	self.List = make("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, column)
	self.Column = column
	self.Flags = {}

	local bookPart = iconButton(column, "book", "Book", "Q", 1)
	local reportPart = iconButton(column, "report", "Report", "R", 2)
	local lightPart = iconButton(column, "light", "Light", "F", 3)
	-- Reglas: solo en PC (en celular estan en la pestana del cuaderno)
	local rulesPart = iconButton(column, "task", "Rules", nil, 4)
	self.Parts = {Book = bookPart, Report = reportPart, Light = lightPart, Rules = rulesPart}
	self.Book, self.BookText = bookPart.Button, bookPart.Text
	self.Report, self.ReportText = reportPart.Button, reportPart.Text
	self.Light, self.LightText = lightPart.Button, lightPart.Text
	self.Rules = rulesPart.Button
	self.Rules.Visible = false

	-- Bateria: cinco segmentos dentro del boton de la linterna
	local cells = make("Frame", {
		Name = "Battery",
		Size = UDim2.new(1, -16, 0, 4),
		Position = UDim2.new(0, 8, 1, -7),
		BackgroundTransparency = 1,
		ZIndex = 23,
	}, lightPart.Face)
	self.Cells = {}
	for i = 1, SEGMENTS do
		local cell = make("Frame", {
			Position = UDim2.new((i - 1) / SEGMENTS, 1, 0, 0),
			Size = UDim2.new(1 / SEGMENTS, -2, 1, 0),
			BackgroundColor3 = CHARGE,
			BorderSizePixel = 0,
			ZIndex = 23,
		}, cells)
		Common.corner(cell, 1)
		self.Cells[i] = cell
	end

	self.Book.Activated:Connect(function()
		if deps.OnBook then
			deps.OnBook()
		end
	end)
	self.Report.Activated:Connect(function()
		if deps.OnReport then
			deps.OnReport()
		end
	end)
	self.Light.Activated:Connect(function()
		if deps.OnLight then
			deps.OnLight()
		end
	end)
	self.Rules.Activated:Connect(function()
		if deps.OnRules then
			deps.OnRules()
		end
	end)

	self.Info = {Battery = 100}
	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)
	return self
end

-- Tamano y lugar segun la zona de la columna
function Mobile:Layout(Z)
	self.Column.Position = UDim2.new(1, -Z.Margin, 0, Z.ColTop)
	self.Column.Size = UDim2.fromOffset(Z.ColW, 0)
	self.List.Padding = UDim.new(0, Z.BtnGap)
	local iconSize = if Z.Compact then 28 else 38
	for _, part in pairs(self.Parts) do
		part.Button.Size = UDim2.fromOffset(Z.ColW, Z.BtnH)
		part.Icon.Size = UDim2.fromOffset(iconSize, iconSize)
		part.Text.TextSize = if Z.Compact then Common.MIN_TEXT else 14
		if part.Key then
			part.Key.Visible = not Z.Compact
		end
	end
	self:SetState(self.Info)
	self:ApplyVisible()
end

function Mobile:ApplyVisible()
	local flags = self.Flags
	self.Column.Visible = self.Shown == true
	self.Book.Visible = flags.Book == true
	self.Report.Visible = flags.Report == true
	self.Light.Visible = flags.Light == true
	self.Rules.Visible = flags.Rules == true and not Common.Z.Compact
end

-- show: mostrar la columna; flags: {Book, Report, Light, Rules} cuales botones aparecen
function Mobile:SetVisible(show, flags)
	self.Shown = show
	self.Flags = flags or {}
	self:ApplyVisible()
end

-- info: {LightOn, Battery (0-100), ReportActive, BookOpen}
-- Los textos se escriben siempre en ingles (LocalizeController los traduce)
function Mobile:SetState(info)
	self.Info = info
	local battery = math.clamp(info.Battery or 100, 0, 100)
	local lit = math.ceil(battery / 100 * SEGMENTS)
	for i, cell in ipairs(self.Cells) do
		cell.BackgroundColor3 = if i > lit then Common.PLATE_LOW elseif battery <= 25 then CHARGE_LOW else CHARGE
	end
	local empty = battery <= 0
	paint(self.Parts.Light, info.LightOn == true and not empty, ACTIVE)
	paint(self.Parts.Report, info.ReportActive == true, Common.ENAMEL_RED)
	paint(self.Parts.Book, info.BookOpen == true, ACTIVE)
	if self.Empty ~= empty then
		self.Empty = empty
		Common.dimIcon(self.Parts.Light.Icon, empty)
		self.LightText.TextColor3 = if empty then Color3.fromRGB(240, 150, 130) else Common.CREAM
	end
	self.LightText.Text = if empty then "Empty" else "Light"
	self.ReportText.Text = if info.ReportActive then "Cancel" else "Report"
	self.BookText.Text = if info.BookOpen then "Close" else "Book"
end

return Mobile
