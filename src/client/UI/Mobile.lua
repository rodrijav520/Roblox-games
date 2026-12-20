-- Mobile (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Mobile
-- Botones tactiles grandes (Libro, Reportar, Linterna) y la escala de la interfaz segun la pantalla.
-- Van en el borde derecho, arriba del boton de salto de Roblox; el joystick (abajo izquierda) queda libre.

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Mobile = {}
Mobile.__index = Mobile

local BTN = 68

-- Escala de toda la interfaz. En pantallas chicas se achican los paneles, pero nunca menos de 0.8
function Mobile.ComputeScale(viewport, touch)
	local s
	if touch then
		s = math.min(viewport.X / 900, viewport.Y / 520)
		return math.clamp(s, 0.8, 1.1)
	end
	s = math.min(viewport.X / 1100, viewport.Y / 650)
	return math.clamp(s, 0.85, 1.1)
end

local function round(parent, text, color, order)
	local b = make("TextButton", {
		Size = UDim2.new(0, BTN, 0, BTN),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.1,
		AutoButtonColor = true,
		Text = "",
		LayoutOrder = order,
		ZIndex = 20,
	}, parent)
	Common.corner(b, BTN // 2)
	Common.stroke(b, Color3.fromRGB(235, 225, 200), 2, 0.35)
	local t = label(b, {
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.new(0, 4, 0, 4),
		Font = Common.UI_BOLD,
		Text = text,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 21,
	})
	Common.fit(t, 11, 17)
	return b, t
end

-- deps: {OnBook, OnReport, OnLight}
function Mobile.new(gui, deps)
	local self = setmetatable({}, Mobile)
	local column = make("Frame", {
		Name = "MobileButtons",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 62),
		Size = UDim2.new(0, BTN, 0, 3 * BTN + 4 * 8 + 18),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, column)
	self.Column = column

	self.Book, self.BookText = round(column, "BOOK", Color3.fromRGB(110, 84, 46), 1)
	self.Report, self.ReportText = round(column, "REPORT", Color3.fromRGB(70, 80, 120), 2)
	self.Light, self.LightText = round(column, "LIGHT", Color3.fromRGB(110, 104, 60), 3)

	-- Bateria bajo el boton de la linterna
	local back = make("Frame", {
		Size = UDim2.new(0, BTN, 0, 18),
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
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextStrokeTransparency = 0.5,
		ZIndex = 22,
	})
	self.BatteryBack = back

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
	return self
end

-- show: mostrar la columna; flags: {Book, Report, Light} cuales botones aparecen
function Mobile:SetVisible(show, flags)
	flags = flags or {}
	self.Column.Visible = show
	self.Book.Visible = flags.Book == true
	self.Report.Visible = flags.Report == true
	self.Light.Visible = flags.Light == true
	self.BatteryBack.Visible = flags.Light == true
end

-- info: {LightOn, Battery (0-100), ReportActive, BookOpen}
function Mobile:SetState(info)
	local battery = math.clamp(info.Battery or 100, 0, 100)
	self.BatteryFill.Size = UDim2.new(battery / 100, 0, 1, 0)
	self.BatteryFill.BackgroundColor3 = if battery <= 25 then Color3.fromRGB(225, 85, 70) else Color3.fromRGB(250, 220, 90)
	self.BatteryText.Text = string.format("%d%%", battery)
	self.Light.BackgroundColor3 = if info.LightOn then Color3.fromRGB(200, 170, 60) else Color3.fromRGB(110, 104, 60)
	self.LightText.Text = if battery <= 0 then "EMPTY" else "LIGHT"
	self.Report.BackgroundColor3 = if info.ReportActive then Color3.fromRGB(190, 70, 60) else Color3.fromRGB(70, 80, 120)
	self.ReportText.Text = if info.ReportActive then "CANCEL" else "REPORT"
	self.Book.BackgroundColor3 = if info.BookOpen then Color3.fromRGB(160, 120, 60) else Color3.fromRGB(110, 84, 46)
	self.BookText.Text = if info.BookOpen then "CLOSE" else "BOOK"
end

return Mobile
