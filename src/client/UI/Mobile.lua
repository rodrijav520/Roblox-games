-- Mobile (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Mobile
-- Columna de botones arriba a la derecha (Libro, Reportar, Linterna con la bateria dentro), igual en PC y en celular.
-- Cada boton: placa con filo de laton, icono y una palabra corta. En celular miden al menos 44 puntos reales y quedan arriba, lejos del
-- salto (abajo a la derecha); el joystick (abajo a la izquierda) queda libre. En PC muestran la tecla en la esquina.
-- El tamano sale de Common.Z (zonas de pantalla).

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Mobile = {}
Mobile.__index = Mobile

local ACTIVE = Color3.fromRGB(78, 56, 24) -- placa entibiada: cuaderno abierto o linterna prendida
local SEGMENTS = 5
local CHARGE = Color3.fromRGB(240, 212, 132)
local CHARGE_LOW = Color3.fromRGB(232, 104, 82)
-- Celular: la palabra solo sale de a ratos, en una etiqueta a la izquierda del boton
local TAG_USES = 2    -- las primeras veces que se usa
local TAG_TIME = 2.5  -- segundos tras usarlo (o al quedarse sin bateria)
local TAG_FADE = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local PAD = {Q = "Y", R = "LB", F = "RB"} -- los mismos botones con mando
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
	local tagCorner = Common.corner(t, 11)
	local tagPad = make("UIPadding", {}, t)
	local shade = b:FindFirstChild("Shade")
	-- Esquinas del boton (en celular son circulos)
	local rounds = {b:FindFirstChildOfClass("UICorner"), face:FindFirstChildOfClass("UICorner"), shade and shade:FindFirstChildOfClass("UICorner")}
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
		local capText = label(cap, {
			Size = UDim2.fromScale(1, 1),
			Font = Common.UI_BOLD,
			TextSize = Common.MIN_TEXT,
			TextColor3 = Common.INK,
			Text = key,
			TextWrapped = false,
			ZIndex = 24,
		})
		local function name()
			local pad = Common.IsGamepad()
			capText.Text = if pad then PAD[key] or key else key
			cap.Size = UDim2.fromOffset(if pad then 24 else 18, 18)
		end
		Common.OnInputKindChanged(name)
		name()
	end
	return {Button = b, Face = face, Stroke = plate.Stroke, Icon = icon, Text = t, Key = cap,
		Rounds = rounds, TagCorner = tagCorner, TagPad = tagPad, Uses = 0, FlashUntil = 0, TagShown = false}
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

	for _, part in pairs(self.Parts) do
		part.Button.Activated:Connect(function()
			part.Uses += 1
			if part.Uses <= TAG_USES then
				part.FlashUntil = os.clock() + TAG_TIME
			end
		end)
	end
	self.HintUntil = 0
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= 0.2 then
			waited = 0
			self:PaintTags()
		end
	end)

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
	local iconSize = if Z.Compact then 26 else 38
	for name, part in pairs(self.Parts) do
		part.Button.Size = UDim2.fromOffset(Z.ColW, Z.BtnH)
		part.Icon.Size = UDim2.fromOffset(iconSize, iconSize)
		for _, round in ipairs(part.Rounds) do
			round.CornerRadius = if Z.Compact then UDim.new(1, 0) else UDim.new(0, 8)
		end
		local t = part.Text
		t.TextSize = if Z.Compact then 13 else 14
		t.BackgroundColor3 = Common.PLATE
		part.TagCorner.CornerRadius = UDim.new(0, if Z.Compact then 11 else 0)
		local pad = UDim.new(0, if Z.Compact then 8 else 0)
		part.TagPad.PaddingLeft, part.TagPad.PaddingRight = pad, pad
		if Z.Compact then
			-- Icono centrado (la linterna sube un poco por la bateria)
			part.Icon.AnchorPoint = Vector2.new(0.5, 0.5)
			part.Icon.Position = UDim2.new(0.5, 0, 0.5, if name == "Light" then -3 else 0)
			t.AnchorPoint = Vector2.new(1, 0.5)
			t.Position = UDim2.new(0, -8, 0.5, 0)
			t.AutomaticSize = Enum.AutomaticSize.X
			t.Size = UDim2.fromOffset(0, 22)
			t.Visible = part.TagShown
			t.TextTransparency = if part.TagShown then 0 else 1
			t.BackgroundTransparency = if part.TagShown then 0.2 else 1
		else
			part.Icon.AnchorPoint = Vector2.new(0.5, 0)
			part.Icon.Position = UDim2.new(0.5, 0, 0, 4)
			t.AnchorPoint = Vector2.zero
			t.AutomaticSize = Enum.AutomaticSize.None
			t.Position = UDim2.new(0, 2, 1, -21)
			t.Size = UDim2.new(1, -4, 0, 14)
			t.Visible = true
			t.TextTransparency = 0
			t.BackgroundTransparency = 1
		end
		if part.Key then
			part.Key.Visible = not Z.Compact
		end
	end
	self:SetState(self.Info)
	self:ApplyVisible()
end

-- Primeros segundos de la noche 1: todos los botones dicen su nombre
function Mobile:ShowHints(seconds)
	self.HintUntil = os.clock() + seconds
	self:PaintTags()
end

function Mobile:PaintTags()
	if not Common.Z.Compact then
		return
	end
	local now = os.clock()
	for name, part in pairs(self.Parts) do
		-- TutorialRing: el tutorial esta senalando ese boton. Reportando, el de reportar dice "Cancel".
		local show = now < self.HintUntil or now < part.FlashUntil or part.Button:FindFirstChild("TutorialRing") ~= nil
			or (name == "Report" and self.Info.ReportActive == true)
		if show ~= part.TagShown then
			part.TagShown = show
			local t = part.Text
			local goal = {TextTransparency = if show then 0 else 1, BackgroundTransparency = if show then 0.2 else 1}
			if show then
				t.Visible = true
			end
			if GuiService.ReducedMotionEnabled then
				t.TextTransparency, t.BackgroundTransparency = goal.TextTransparency, goal.BackgroundTransparency
				t.Visible = show
			else
				local tween = TweenService:Create(t, TAG_FADE, goal)
				tween.Completed:Connect(function()
					if not part.TagShown and Common.Z.Compact then
						t.Visible = false
					end
				end)
				tween:Play()
			end
		end
	end
end

function Mobile:ApplyVisible()
	local flags = self.Flags
	self.Column.Visible = self.Shown == true
	self.Book.Visible = flags.Book == true
	self.Report.Visible = flags.Report == true
	self.Light.Visible = flags.Light == true
	self.Rules.Visible = flags.Rules == true and (flags.Briefing == true or not Common.Z.Compact)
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
		if empty then
			self.Parts.Light.FlashUntil = os.clock() + TAG_TIME
		end
		Common.dimIcon(self.Parts.Light.Icon, empty)
		self.LightText.TextColor3 = if empty then Color3.fromRGB(240, 150, 130) else Common.CREAM
	end
	self.LightText.Text = if empty then "Empty" else "Light"
	self.ReportText.Text = if info.ReportActive then "Cancel" else "Report"
	self.BookText.Text = if info.BookOpen then "Close" else "Book"
	self:PaintTags()
end

return Mobile
