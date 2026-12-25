-- Letter (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Letter
-- Los recados de Ms. Alice: los deja grabados en un casete. A la izquierda la grabadora (carretes que giran, avance y
-- pausa); a la derecha, las reglas en ocho tarjetas que se encienden mientras las dice, o la hoja escrita si es una nota.
--   * Empieza a sonar sola la primera vez que se abre cada recado; se puede pausar o tocar una regla para oirla.
--   * Se calla al tocar "I'M READY", al cerrar y al empezar la noche.
-- Todo cabe sin deslizar en un celular (800x360) y nada se encima.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

-- Voz de Ms. Alice (si falla, el recado se lee igual, sin grabadora)
local okVoice, Voice = pcall(function()
	return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Voice"))
end)
if not okVoice then
	warn("Letter: sin voces: " .. tostring(Voice))
	Voice = nil
end
local heard = {} -- recados que ya sonaron solos en esta sesion

local Common = require(script.Parent:WaitForChild("Common"))
local make, label, button = Common.make, Common.label, Common.button

local Letter = {}
Letter.__index = Letter

-- Colores propios de la grabadora y la hoja (el resto sale de Common)
local SHELL = Color3.fromRGB(52, 47, 43)
local SHELL_LOW = Color3.fromRGB(24, 21, 19)
local REEL = Color3.fromRGB(206, 198, 184)
local TAPE_LABEL = Color3.fromRGB(231, 226, 214)
local SHEET = Color3.fromRGB(232, 230, 224)
local DIM = 0.34 -- texto de las tarjetas que todavia no se dicen

local SETTLE = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local FAST = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function clock(seconds)
	local s = math.max(0, math.floor(seconds + 0.5))
	return string.format("%d:%02d", s // 60, s % 60)
end

---------------------------------------------------------------------
-- Armado
---------------------------------------------------------------------
-- deps: {Config, Sounds, Remotes, myId}
function Letter.new(gui, deps)
	local self = setmetatable({}, Letter)
	self.Deps = deps
	self.Briefing = false
	self.Cards = {}
	self.Queue = {}   -- ids de las frases del recado abierto
	self.Step = 0     -- frase que suena

	local backdrop = make("Frame", {
		Name = "LetterBackdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.38,
		BorderSizePixel = 0,
		Active = true,
		Visible = false,
		ZIndex = 30,
	}, gui)
	self.Backdrop = backdrop
	Common.Bleed(backdrop)

	local card = make("Frame", {
		Name = "Message",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 31,
	}, backdrop)
	Common.plate(card)
	card.BackgroundTransparency = 0.03
	self.Card = card

	self:BuildDeck(card)

	local right = make("Frame", {Name = "Right", BackgroundTransparency = 1, ZIndex = 32}, card)
	self.Right = right
	self.Title = label(right, {
		Name = "Title",
		FontFace = Common.SERIF,
		TextColor3 = Common.CREAM,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 33,
	})

	-- Reglas: ocho tarjetas en dos columnas
	local grid = make("Frame", {Name = "Rules", BackgroundTransparency = 1, ZIndex = 32}, right)
	self.Grid = grid
	self.GridLayout = make("UIGridLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		FillDirectionMaxCells = 4,
	}, grid)
	for i, rule in ipairs(deps.Config.RuleCards or {}) do
		self.Cards[i] = self:BuildRule(grid, i, rule)
	end

	-- Notas: una hoja lisa
	local sheet = make("Frame", {Name = "Sheet", BackgroundColor3 = SHEET, BorderSizePixel = 0, ZIndex = 32}, right)
	Common.corner(sheet, 3)
	make("UIGradient", {Rotation = 78, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(214, 211, 204))}, sheet)
	self.Sheet = sheet
	local scroll = make("ScrollingFrame", {
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Common.INK_SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 33,
	}, sheet)
	self.Scroll = scroll
	self.SheetPad = make("UIPadding", {}, scroll)
	self.Body = label(scroll, {
		Name = "Body",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Common.TYPE,
		LineHeight = 1.24,
		TextColor3 = Common.INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 34,
	})

	-- Pie: estado a la izquierda y un solo boton a la derecha
	self.Status = label(right, {
		Name = "Status",
		TextColor3 = Common.CREAM,
		TextTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 33,
	})
	self.ReadyButton = button(right, "I'M READY", Common.ENAMEL_GREEN_DEEP, {Name = "Ready", TextColor3 = Common.CREAM, ZIndex = 35})
	self.CloseButton = button(right, "CLOSE", Common.PLATE_LOW, {Name = "Close", TextColor3 = Common.CREAM, ZIndex = 35})
	for _, b in ipairs({self.ReadyButton, self.CloseButton}) do
		b.AnchorPoint = Vector2.new(1, 1)
		Common.stroke(b, Common.BRASS, 1.5, Common.BRASS_ALPHA)
	end

	self.ReadyButton.Activated:Connect(function()
		self:Stop() -- quien ya esta listo no tiene que seguir oyendo
		local ready = deps.Remotes:FindFirstChild("Ready")
		if ready then
			ready:FireServer()
		end
		self:ShowReady(true)
	end)
	self.CloseButton.Activated:Connect(function()
		self:Close()
	end)
	Common.PadPanel(self.Backdrop, function()
		if not self.Briefing then
			self:Close()
		end
	end)

	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)
	return self
end

-- Grabadora: casete con dos carretes, avance y los botones
function Letter:BuildDeck(card)
	local deck = make("Frame", {Name = "Deck", BackgroundTransparency = 1, ZIndex = 32}, card)
	self.Deck = deck

	local tape = make("Frame", {Name = "Cassette", BackgroundColor3 = SHELL, BorderSizePixel = 0, ZIndex = 32}, deck)
	Common.corner(tape, 9)
	Common.stroke(tape, Color3.fromRGB(12, 10, 9), 2, 0.2)
	make("UIGradient", {Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(176, 170, 164))}, tape)
	self.Tape = tape

	local sticker = make("Frame", {
		Name = "Sticker", BackgroundColor3 = TAPE_LABEL, BorderSizePixel = 0, ZIndex = 33,
		Position = UDim2.fromScale(0.07, 0.08), Size = UDim2.fromScale(0.86, 0.68),
	}, tape)
	Common.corner(sticker, 5)
	make("Frame", { -- franja roja de la marca
		BackgroundColor3 = Common.ENAMEL_RED, BorderSizePixel = 0, ZIndex = 34,
		Position = UDim2.fromScale(0, 0.4), Size = UDim2.fromScale(1, 0.6),
	}, sticker)
	self.Label = label(sticker, {
		Name = "Label",
		Position = UDim2.new(0, 8, 0, 1),
		Size = UDim2.new(1, -16, 0.4, -2),
		Font = Common.HAND,
		TextColor3 = Common.INK,
		ZIndex = 35,
	})
	Common.fit(self.Label, 11, 24)

	local window = make("Frame", {
		Name = "Window", BackgroundColor3 = SHELL_LOW, BorderSizePixel = 0, ZIndex = 35,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.7), Size = UDim2.fromScale(0.78, 0.42),
	}, sticker)
	make("UICorner", {CornerRadius = UDim.new(0.5, 0)}, window)
	-- La cinta pasa de un carrete al otro: el rollo izquierdo se achica y el derecho crece
	self.Rolls, self.Reels = {}, {}
	for i, x in ipairs({0.2, 0.8}) do
		local roll = make("Frame", {
			BackgroundColor3 = Color3.fromRGB(78, 52, 38), BorderSizePixel = 0, ZIndex = 36,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, 0.5), Size = UDim2.fromScale(1, 1),
		}, window)
		make("UIAspectRatioConstraint", {AspectRatio = 1, DominantAxis = Enum.DominantAxis.Height}, roll)
		make("UICorner", {CornerRadius = UDim.new(0.5, 0)}, roll)
		self.Rolls[i] = roll
		local reel = make("Frame", {
			BackgroundColor3 = REEL, BorderSizePixel = 0, ZIndex = 37,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, 0.5), Size = UDim2.fromScale(0.62, 0.62),
		}, window)
		make("UIAspectRatioConstraint", {AspectRatio = 1, DominantAxis = Enum.DominantAxis.Height}, reel)
		make("UICorner", {CornerRadius = UDim.new(0.5, 0)}, reel)
		for k = 0, 2 do
			make("Frame", {
				BackgroundColor3 = SHELL_LOW, BorderSizePixel = 0, ZIndex = 38, Rotation = k * 60,
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.94, 0.13),
			}, reel)
		end
		local hub = make("Frame", {
			BackgroundColor3 = REEL, BorderSizePixel = 0, ZIndex = 39,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.42, 0.42),
		}, reel)
		make("UICorner", {CornerRadius = UDim.new(0.5, 0)}, hub)
		self.Reels[i] = reel
	end
	for _, x in ipairs({0.05, 0.95}) do -- tornillos de abajo
		local screw = make("Frame", {
			BackgroundColor3 = SHELL_LOW, BorderSizePixel = 0, ZIndex = 33,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, 0.92), Size = UDim2.fromOffset(6, 6),
		}, tape)
		Common.corner(screw, 3)
	end

	-- Avance y controles
	local controls = make("Frame", {Name = "Controls", BackgroundTransparency = 1, ZIndex = 32}, deck)
	self.Controls = controls
	self.PlayButton = make("TextButton", {
		Name = "Play", Text = "", AutoButtonColor = true, BackgroundColor3 = Common.CREAM, BorderSizePixel = 0, ZIndex = 33,
	}, controls)
	make("UICorner", {CornerRadius = UDim.new(0.5, 0)}, self.PlayButton)
	self.PlayIcon = Common.icon(self.PlayButton, "pause", 20, Common.INK)
	self.PlayIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	self.PlayIcon.Position = UDim2.fromScale(0.5, 0.5)
	self.Bar = make("Frame", {Name = "Bar", BackgroundColor3 = Common.PLATE_LOW, BorderSizePixel = 0, ZIndex = 33}, controls)
	Common.corner(self.Bar, 3)
	self.Fill = make("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = Common.BRASS_LIVE, BorderSizePixel = 0, ZIndex = 34}, self.Bar)
	Common.corner(self.Fill, 3)
	self.Time = label(controls, {
		Name = "Time", TextColor3 = Common.CREAM, TextTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33,
	})
	self.PlayButton.Activated:Connect(function()
		self:Toggle()
	end)
end

function Letter:BuildRule(grid, i, rule)
	local cell = make("TextButton", {
		Name = "Rule" .. i, Text = "", AutoButtonColor = false, LayoutOrder = i,
		BackgroundColor3 = Common.CREAM, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 32,
	}, grid)
	Common.corner(cell, 7)
	local icon = Common.icon(cell, rule.Icon, 30, Common.CREAM)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	local head = label(cell, {
		Name = "Head", Font = Common.UI_BOLD, TextColor3 = Common.CREAM, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom, ZIndex = 33, Text = rule.Title,
	})
	local text = label(cell, {
		Name = "Text", TextColor3 = Common.CREAM, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 33,
		Text = if rule.TouchText then Common.Pick(rule.Text, rule.TouchText) else rule.Text,
	})
	-- En espanol y en pantallas angostas la letra baja un poco antes que partirse en dos lineas
	Common.fit(head, 12, 17)
	Common.fit(text, 12, 15)
	cell.Activated:Connect(function()
		local at = table.find(self.Queue, rule.Voice)
		if at then
			self:PlayFrom(at)
		end
	end)
	return {Frame = cell, Icon = icon, Head = head, Text = text, Rule = rule}
end

---------------------------------------------------------------------
-- Acomodo
---------------------------------------------------------------------
function Letter:Layout(Z)
	local c = Z.Compact
	local w = if c then math.min(Z.W - 20, 860) else math.min(Z.W * 0.84, 1000)
	local h = if c then math.min(Z.H - 14, 372) else math.min(Z.H * 0.82, 540)
	local pad = if c then 12 else 28
	-- En ventanas medianas (tableta, ventana chica) la grabadora va arriba, al lado del titulo, y las reglas usan todo el ancho
	local stacked = not c and w < 950
	local deckW = if c then math.floor(math.clamp(w * 0.235, 150, 196)) elseif stacked then 156 else 268
	local gap = if c then 14 else 32
	self.Card.Size = UDim2.fromOffset(w, h)

	local tapeH = math.floor(deckW * 0.63)
	local ctrlH = if c then 78 else 62
	local block = tapeH + (if c then 12 else 24) + ctrlH
	self.Deck.Position = UDim2.new(0, pad, 0.5, -block // 2)
	self.Deck.Size = UDim2.fromOffset(deckW, block)
	self.Tape.Size = UDim2.fromOffset(deckW, tapeH)
	self.Controls.Position = UDim2.new(0, 0, 1, -ctrlH)
	self.Controls.Size = UDim2.new(1, 0, 0, ctrlH)
	if stacked then
		gap = 24
		self.Deck.Position = UDim2.fromOffset(pad, pad)
		self.Deck.Size = UDim2.new(1, -pad * 2, 0, tapeH)
		self.Controls.Position = UDim2.new(0, deckW + gap, 1, -54)
		self.Controls.Size = UDim2.new(1, -(deckW + gap), 0, 54)
	end
	local play = if c then 48 else 54
	self.PlayButton.AnchorPoint = Vector2.new(0, 0.5)
	self.PlayButton.Position = UDim2.fromScale(0, 0.5)
	self.PlayButton.Size = UDim2.fromOffset(play, play)
	self.Bar.Position = UDim2.new(0, play + 14, 0.5, -10)
	self.Bar.Size = UDim2.new(1, -(play + 14), 0, 6)
	self.Time.Position = UDim2.new(0, play + 14, 0.5, 2)
	self.Time.Size = UDim2.new(1, -(play + 14), 0, 20)
	self.Time.TextSize = if c then 13 else 15

	local x = pad + deckW + gap
	local headH = if stacked then tapeH + 16 else 0
	self.Right.Position = UDim2.fromOffset(if stacked then pad else x, pad + headH)
	self.Right.Size = UDim2.new(1, -((if stacked then pad else x) + pad), 1, -pad * 2 - headH)
	local titleH = if c then 28 else 40
	self.Title.Position = if stacked then UDim2.fromOffset(deckW + gap, -headH) else UDim2.new()
	self.Title.Size = UDim2.new(1, if stacked then -(deckW + gap) else 0, 0, titleH)
	self.Title.TextSize = if c then 21 else 30
	local footH = if c then 44 else 50
	local top = if stacked then 0 else titleH + (if c then 6 else 16)
	local bodyH = h - pad * 2 - headH - top - footH - (if c then 8 else 18)
	for _, area in ipairs({self.Grid, self.Sheet}) do
		area.Position = UDim2.fromOffset(0, top)
		area.Size = UDim2.new(1, 0, 0, bodyH)
	end
	local cellGap = if c then 4 else 8
	self.GridLayout.CellPadding = UDim2.fromOffset(cellGap, cellGap)
	self.GridLayout.CellSize = UDim2.new(0.5, -cellGap / 2, 0, math.floor((bodyH - cellGap * 3) / 4))
	local icon = if c then 28 else 38
	for _, card in ipairs(self.Cards) do
		card.Icon.Size = UDim2.fromOffset(icon, icon)
		card.Icon.Position = UDim2.new(0, if c then 6 else 12, 0.5, 0)
		local left = icon + (if c then 14 else 26)
		card.Head.Position = UDim2.fromOffset(left, 0)
		card.Head.Size = UDim2.new(1, -left - 4, 0.42, 0)
		card.Head:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize = if c then 14 else 17
		card.Text.Position = UDim2.new(0, left, 0.42, 1)
		card.Text.Size = UDim2.new(1, -left - 4, 0.58, -1)
		card.Text:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize = if c then 13 else 15
	end
	local inset = UDim.new(0, if c then 14 else 28)
	self.SheetPad.PaddingLeft, self.SheetPad.PaddingRight = inset, inset
	self.SheetPad.PaddingTop, self.SheetPad.PaddingBottom = UDim.new(0, if c then 10 else 22), UDim.new(0, if c then 10 else 22)
	self.Body.TextSize = if c then 15 else 20

	for _, b in ipairs({self.ReadyButton, self.CloseButton}) do
		b.Position = UDim2.fromScale(1, 1)
		b.Size = UDim2.fromOffset(if c then 152 else 196, footH)
		b.TextSize = if c then 15 else 18
	end
	self.Status.AnchorPoint = Vector2.new(0, 1)
	self.Status.Position = UDim2.fromScale(0, 1)
	self.Status.Size = UDim2.new(1, -(if c then 164 else 212), 0, footH)
	self.Status.TextSize = if c then 13 else 16
end

---------------------------------------------------------------------
-- Grabacion
---------------------------------------------------------------------
-- Enciende la tarjeta que se esta diciendo. Con todo callado se leen parejas.
function Letter:Highlight(id)
	for _, card in ipairs(self.Cards) do
		local on = id ~= nil and card.Rule.Voice == id
		local dim = if id == nil then 0 elseif on then 0 else DIM
		TweenService:Create(card.Frame, FAST, {BackgroundTransparency = if on then 0.88 else 1}):Play()
		TweenService:Create(card.Head, FAST, {TextTransparency = dim}):Play()
		TweenService:Create(card.Text, FAST, {TextTransparency = math.max(dim, 0.12)}):Play()
	end
end

function Letter:SetIcon(kind)
	if self.IconKind ~= kind then
		self.IconKind = kind
		Common.paintIcon(self.PlayIcon, kind, Common.INK)
	end
end

function Letter:Total()
	local total = 0
	for _, id in ipairs(self.Queue) do
		total += Voice.Duration(id)
	end
	return total
end

function Letter:PlayFrom(step)
	self:Stop()
	if not Voice or not Voice.Enabled() or not self.Queue[step] then
		return
	end
	self.Run = (self.Run or 0) + 1
	local run = self.Run
	self:SetIcon("pause")
	task.spawn(function()
		for i = step, #self.Queue do
			local id = self.Queue[i]
			self.Step = i
			self:Highlight(if self.IsRules and i > 1 then id else nil)
			local handle = Voice.PlayLine(id, {Channel = "Letter", Speaker = "Alice"})
			self.Handle = handle
			handle:Wait()
			if self.Run ~= run then
				return
			end
			if handle.Cancelled then
				break -- la corto otra voz o no se pudo cargar
			end
			task.wait(0.12)
			if self.Run ~= run then
				return
			end
		end
		self:Stop()
	end)
end

function Letter:Toggle()
	local h = self.Handle
	if h and not h.Done then
		if h.Paused then
			h:Resume()
			self:SetIcon("pause")
		else
			h:Pause()
			self:SetIcon("play")
		end
	else
		self:PlayFrom(1)
	end
end

function Letter:Stop()
	self.Run = (self.Run or 0) + 1
	local h = self.Handle
	self.Handle = nil
	self.Step = 0
	if h and not h.Done then
		h:Cancel()
	end
	self:SetIcon("play")
	self:Highlight(nil)
end

-- Carretes, cinta y avance. Solo corre con el recado abierto.
function Letter:Animate(on)
	if self.Spin then
		self.Spin:Disconnect()
		self.Spin = nil
	end
	if not on then
		return
	end
	local total = if Voice then math.max(self:Total(), 0.1) else 1
	local shown = -1
	self.Spin = RunService.PreRender:Connect(function(dt)
		local h = self.Handle
		local at = 0
		if h then
			for i = 1, self.Step - 1 do
				at += Voice.Duration(self.Queue[i])
			end
			at += math.min(h.Elapsed or 0, h.Length)
			if not h.Paused and not h.Done and not GuiService.ReducedMotionEnabled then
				for _, reel in ipairs(self.Reels) do
					reel.Rotation = (reel.Rotation - dt * 95) % 360
				end
			end
		end
		local k = math.clamp(at / total, 0, 1)
		self.Fill.Size = UDim2.fromScale(k, 1)
		self.Rolls[1].Size = UDim2.fromScale(1.12 - k * 0.34, 1.12 - k * 0.34)
		self.Rolls[2].Size = UDim2.fromScale(0.78 + k * 0.34, 0.78 + k * 0.34)
		local second = math.floor(at)
		if second ~= shown then
			shown = second
			self.Time.Text = clock(at) .. " / " .. clock(total)
		end
	end)
end

---------------------------------------------------------------------
-- Abrir y cerrar
---------------------------------------------------------------------
-- opts: {Briefing = true} cambia Cerrar por "I'M READY"
function Letter:Open(title, text, opts)
	opts = opts or {}
	self:Stop()
	local notes = self.Deps.Config.Notes
	self.IsRules = notes ~= nil and notes[1] ~= nil and title == notes[1].Title
	self.Title.Text = title or ""
	self.Label.Text = title or ""
	self.Grid.Visible = self.IsRules
	self.Sheet.Visible = not self.IsRules
	self.Body.Text = text or ""
	self.Scroll.CanvasPosition = Vector2.zero

	table.clear(self.Queue)
	if Voice and Voice.Enabled() then
		if self.IsRules then
			if Voice.Has("A_R0") then
				table.insert(self.Queue, "A_R0")
			end
			for _, card in ipairs(self.Cards) do
				if Voice.Has(card.Rule.Voice) then
					table.insert(self.Queue, card.Rule.Voice)
				end
			end
		else
			local id = Voice.IdForText(text)
			if id and Voice.Has(id) then
				table.insert(self.Queue, id)
			end
		end
	end
	self.Controls.Visible = #self.Queue > 0

	self.Briefing = opts.Briefing == true
	self.ReadyButton.Visible = self.Briefing
	self.CloseButton.Visible = not self.Briefing
	self.Status.Visible = self.Briefing
	if self.Briefing then
		self:ShowReady(self.SentReady == true)
	end

	local wasOpen = self.Backdrop.Visible
	self.Backdrop.Visible = true
	self:Animate(true)
	if not wasOpen then
		self.Card.Position = UDim2.new(0.5, 0, 0.5, if GuiService.ReducedMotionEnabled then 0 else 18)
		TweenService:Create(self.Card, SETTLE, {Position = UDim2.fromScale(0.5, 0.5)}):Play()
		self.Deps.Sounds.Play("TapeIn")
	end
	-- Suena sola la primera vez que se abre ese recado (y no si ya dijo que esta listo)
	local key = title .. #(text or "")
	if #self.Queue > 0 and not heard[key] and not self.SentReady then
		heard[key] = true
		local run = self.Run
		task.delay(0.35, function()
			if self.Backdrop.Visible and self.Run == run then
				self:PlayFrom(1)
			end
		end)
	end
end

function Letter:ShowReady(sent)
	self.SentReady = sent
	self.ReadyButton.Text = if sent then "WAITING..." else "I'M READY"
	self.ReadyButton.AutoButtonColor = not sent
	self.ReadyButton.BackgroundColor3 = if sent then Common.PLATE_LOW else Common.ENAMEL_GREEN_DEEP
end

function Letter:Close()
	self:Stop()
	self:Animate(false)
	self.Backdrop.Visible = false
end

function Letter:IsOpen()
	return self.Backdrop.Visible
end

-- Estado del servidor: cuantos estan listos durante la lectura
function Letter:Update(state)
	if not self.Briefing then
		return
	end
	local ready = state.Ready or {}
	local count = 0
	for _ in pairs(ready) do
		count += 1
	end
	-- Los de esta partida (el servidor manda la lista); si no viene, los del servidor
	local total = math.max(tonumber(state.PlayerCount) or #Players:GetPlayers(), count, 1)
	if ready[self.Deps.myId] and not self.SentReady then
		self:Stop()
		self:ShowReady(true)
	end
	local left = math.max(0, math.floor(tonumber(state.BriefingLeft) or 0))
	if total == 1 then
		self.Status.Text = string.format("The shift starts in %d:%02d", left // 60, left % 60)
	elseif count >= total then
		self.Status.Text = string.format("Everyone is ready (%d/%d)", count, total)
	elseif state.WaitingIntro and total > 1 then
		self.Status.Text = "Waiting for your group..."
	elseif left > 0 then
		self.Status.Text = string.format("%d/%d ready  ·  starts in %d:%02d", count, total, left // 60, left % 60)
	else
		self.Status.Text = string.format("%d/%d ready", count, total)
	end
end

function Letter:EndBriefing()
	self:Stop()
	self.Briefing = false
	self.SentReady = false
	self.ReadyButton.Visible = false
	self.Status.Visible = false
	self.CloseButton.Visible = true
end

return Letter
