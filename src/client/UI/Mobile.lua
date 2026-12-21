-- Mobile (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Mobile
-- Columna de botones del borde derecho (Libro, Reportar, Linterna y la bateria debajo), igual en PC y en celular.
-- Los textos no se parten: una sola linea con TextScaled y limites. En celular los botones son chicos y quedan arriba,
-- lejos del boton de salto (abajo a la derecha); el joystick (abajo a la izquierda) queda libre.
-- El tamano sale de Common.Z (zonas de pantalla).

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Mobile = {}
Mobile.__index = Mobile

-- Se deja por compatibilidad: la escala ahora la calcula Common
function Mobile.ComputeScale(viewport, touch)
	return Common.ComputeScale(viewport, touch or Common.IsCompact(viewport))
end

local COLORS = {
	Book = {Off = Color3.fromRGB(110, 84, 46), On = Color3.fromRGB(160, 120, 60)},
	Report = {Off = Color3.fromRGB(70, 80, 120), On = Color3.fromRGB(190, 70, 60)},
	Light = {Off = Color3.fromRGB(110, 104, 60), On = Color3.fromRGB(200, 170, 60)},
	Rules = {Off = Color3.fromRGB(96, 84, 62), On = Color3.fromRGB(96, 84, 62)},
}

local function pill(parent, text, color, order)
	local b = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.1,
		AutoButtonColor = true,
		Text = "",
		LayoutOrder = order,
		ZIndex = 20,
	}, parent)
	Common.corner(b, 9)
	Common.stroke(b, Color3.fromRGB(235, 225, 200), 2, 0.35)
	local t = label(b, {
		Size = UDim2.new(1, -8, 1, -6),
		Position = UDim2.new(0, 4, 0, 3),
		Font = Common.UI_BOLD,
		Text = text,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 21,
	})
	Common.fit(t, 9, 17)
	return b, t
end

-- deps: {OnBook, OnReport, OnLight, OnRules}
function Mobile.new(gui, deps)
	local self = setmetatable({}, Mobile)
	local column = make("Frame", {
		Name = "ActionButtons",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.new(0, 64, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 20,
	}, gui)
	self.List = make("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 5),
	}, column)
	self.Column = column
	self.Flags = {}

	self.Book, self.BookText = pill(column, "BOOK", COLORS.Book.Off, 1)
	self.Report, self.ReportText = pill(column, "REPORT", COLORS.Report.Off, 2)
	self.Light, self.LightText = pill(column, "LIGHT", COLORS.Light.Off, 3)

	-- Bateria bajo el boton de la linterna
	local back = make("Frame", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundColor3 = Common.DARK,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		LayoutOrder = 4,
		ZIndex = 20,
	}, column)
	Common.corner(back, 5)
	self.BatteryFill = make("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(250, 220, 90),
		BorderSizePixel = 0,
		ZIndex = 21,
	}, back)
	Common.corner(self.BatteryFill, 5)
	self.BatteryText = label(back, {
		Size = UDim2.new(1, 0, 1, 0),
		Font = Common.UI_BOLD,
		Text = "100%",
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextStrokeTransparency = 0.5,
		ZIndex = 22,
	})
	Common.fit(self.BatteryText, 8, 13)
	self.BatteryBack = back

	-- Reglas: solo en PC (en celular estan en la pestana del cuaderno)
	self.Rules = pill(column, "Rules", COLORS.Rules.Off, 5)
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
	self.Column.Size = UDim2.new(0, Z.ColW, 0, 0)
	self.List.Padding = UDim.new(0, Z.BtnGap)
	for _, b in ipairs({self.Book, self.Report, self.Light}) do
		b.Size = UDim2.new(1, 0, 0, Z.BtnH)
	end
	self.Rules.Size = UDim2.new(1, 0, 0, math.floor(Z.BtnH * 0.8))
	self.BatteryBack.Size = UDim2.new(1, 0, 0, Z.BatH)
	self:SetState(self.Info)
	self:ApplyVisible()
end

function Mobile:ApplyVisible()
	local Z = Common.Z
	local flags = self.Flags
	self.Column.Visible = self.Shown == true
	self.Book.Visible = flags.Book == true
	self.Report.Visible = flags.Report == true
	self.Light.Visible = flags.Light == true
	self.BatteryBack.Visible = flags.Light == true
	self.Rules.Visible = flags.Rules == true and not Z.Compact
end

-- show: mostrar la columna; flags: {Book, Report, Light, Rules} cuales botones aparecen
function Mobile:SetVisible(show, flags)
	self.Shown = show
	self.Flags = flags or {}
	self:ApplyVisible()
end

-- info: {LightOn, Battery (0-100), ReportActive, BookOpen}
-- Los textos se escriben siempre en ingles; en PC llevan la tecla, en celular son una palabra corta
function Mobile:SetState(info)
	self.Info = info
	local pc = not Common.Z.Compact
	local battery = math.clamp(info.Battery or 100, 0, 100)
	self.BatteryFill.Size = UDim2.new(battery / 100, 0, 1, 0)
	self.BatteryFill.BackgroundColor3 = if battery <= 25 then Color3.fromRGB(225, 85, 70) else Color3.fromRGB(250, 220, 90)
	self.BatteryText.Text = string.format("%d%%", battery)
	self.Light.BackgroundColor3 = if info.LightOn then COLORS.Light.On else COLORS.Light.Off
	self.Report.BackgroundColor3 = if info.ReportActive then COLORS.Report.On else COLORS.Report.Off
	self.Book.BackgroundColor3 = if info.BookOpen then COLORS.Book.On else COLORS.Book.Off
	if pc then
		self.LightText.Text = if battery <= 0 then "No battery" else "Flashlight (F)"
		self.ReportText.Text = if info.ReportActive then "Cancel (R)" else "Report (R)"
		self.BookText.Text = if info.BookOpen then "Close (Q)" else "Tab Book (Q)"
	else
		self.LightText.Text = if battery <= 0 then "EMPTY" else "LIGHT"
		self.ReportText.Text = if info.ReportActive then "CANCEL" else "REPORT"
		self.BookText.Text = if info.BookOpen then "CLOSE" else "BOOK"
	end
end

return Mobile
