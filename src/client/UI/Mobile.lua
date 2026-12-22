-- Mobile (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Mobile
-- Columna de botones arriba a la derecha (Libro, Reportar, Linterna con la bateria dentro), igual en PC y en celular.
-- Cada boton: icono dibujado y una palabra corta. En celular miden al menos 44 puntos reales y quedan arriba, lejos del
-- salto (abajo a la derecha); el joystick (abajo a la izquierda) queda libre. En PC muestran la tecla en la esquina.
-- El tamano sale de Common.Z (zonas de pantalla).

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Mobile = {}
Mobile.__index = Mobile

local COLORS = {
	Book = {Off = Color3.fromRGB(98, 74, 42), On = Color3.fromRGB(150, 112, 54)},
	Report = {Off = Color3.fromRGB(56, 66, 104), On = Color3.fromRGB(176, 62, 52)},
	Light = {Off = Color3.fromRGB(78, 74, 46), On = Color3.fromRGB(150, 120, 30)},
	Rules = {Off = Color3.fromRGB(80, 70, 52), On = Color3.fromRGB(80, 70, 52)},
}

local function iconButton(parent, kind, word, key, color, order)
	local b = make("TextButton", {
		Name = word,
		Size = UDim2.fromOffset(58, 46),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.18,
		AutoButtonColor = true,
		Text = "",
		LayoutOrder = order,
		ZIndex = 20,
	}, parent)
	Common.corner(b, 10)
	Common.stroke(b, Color3.fromRGB(235, 225, 200), 1.5, 0.55)
	local icon = Common.icon(b, kind, 22)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 4)
	local t = label(b, {
		Size = UDim2.new(1, -2, 0, 14),
		Position = UDim2.new(0, 1, 1, -19),
		Font = Common.UI_BOLD,
		TextSize = Common.MIN_TEXT,
		Text = word,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 21,
	})
	local hint = label(b, {
		Size = UDim2.fromOffset(16, 14),
		Position = UDim2.new(1, -18, 0, 2),
		Font = Common.UI,
		TextSize = Common.MIN_TEXT,
		TextColor3 = Color3.fromRGB(210, 205, 190),
		Text = key or "",
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 21,
	})
	return b, t, icon, hint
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
	self.Hints = {}

	local hint
	self.Book, self.BookText, _, hint = iconButton(column, "book", "Book", "Q", COLORS.Book.Off, 1)
	table.insert(self.Hints, hint)
	self.Report, self.ReportText, _, hint = iconButton(column, "report", "Report", "R", COLORS.Report.Off, 2)
	table.insert(self.Hints, hint)
	self.Light, self.LightText, _, hint = iconButton(column, "light", "Light", "F", COLORS.Light.Off, 3)
	table.insert(self.Hints, hint)

	-- Bateria: barra dentro del boton de la linterna
	local back = make("Frame", {
		Size = UDim2.new(1, -10, 0, 4),
		Position = UDim2.new(0, 5, 1, -5),
		BackgroundColor3 = Color3.fromRGB(20, 20, 22),
		BorderSizePixel = 0,
		ZIndex = 21,
	}, self.Light)
	Common.corner(back, 2)
	self.BatteryFill = make("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(250, 220, 90),
		BorderSizePixel = 0,
		ZIndex = 22,
	}, back)
	Common.corner(self.BatteryFill, 2)

	-- Reglas: solo en PC (en celular estan en la pestana del cuaderno)
	self.Rules = iconButton(column, "info", "Rules", nil, COLORS.Rules.Off, 4)
	self.Rules.Visible = false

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
	for _, b in ipairs({self.Book, self.Report, self.Light, self.Rules}) do
		b.Size = UDim2.fromOffset(Z.ColW, Z.BtnH)
	end
	for _, h in ipairs(self.Hints) do
		h.Visible = not Z.Compact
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
	self.BatteryFill.Size = UDim2.new(battery / 100, 0, 1, 0)
	self.BatteryFill.BackgroundColor3 = if battery <= 25 then Color3.fromRGB(225, 85, 70) else Color3.fromRGB(250, 220, 90)
	self.Light.BackgroundColor3 = if info.LightOn then COLORS.Light.On else COLORS.Light.Off
	self.Report.BackgroundColor3 = if info.ReportActive then COLORS.Report.On else COLORS.Report.Off
	self.Book.BackgroundColor3 = if info.BookOpen then COLORS.Book.On else COLORS.Book.Off
	self.LightText.Text = if battery <= 0 then "Empty" else "Light"
	self.ReportText.Text = if info.ReportActive then "Cancel" else "Report"
	self.BookText.Text = if info.BookOpen then "Close" else "Book"
end

return Mobile
