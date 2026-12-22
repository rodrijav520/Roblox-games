-- Letter (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Letter
-- La carta de Ms. Alice: papel viejo y manchado, letra de maquina de escribir y dos "fotos" pegadas.
-- En la sesion de lectura (Briefing) trae el boton "I'm ready".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

-- Voz de Ms. Alice (opcional: si falla, la carta funciona igual sin boton de escuchar)
local Voice = nil
pcall(function()
	Voice = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Voice"))
end)
local autoListened = false -- la lectura automatica solo pasa la primera vez

local Common = require(script.Parent:WaitForChild("Common"))
local make, label, button = Common.make, Common.label, Common.button

local Letter = {}
Letter.__index = Letter

local function maxSizeOf(obj, size)
	local k = obj:FindFirstChildOfClass("UITextSizeConstraint")
	if k then
		k.MaxTextSize = size
	end
end

local FOOTER = "Don't open the gate unless you have to. Check every customer in the book first.\nYour shift runs from 10 PM to 5 AM."

-- deps: {Config, CharacterBuilder, MrBagModel, Sounds, Remotes, myId}
function Letter.new(gui, deps)
	local self = setmetatable({}, Letter)
	self.Deps = deps
	self.Briefing = false
	self.Built = false

	local backdrop = make("Frame", {
		Name = "LetterBackdrop",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		Active = true,
		Visible = false,
		ZIndex = 30,
	}, gui)
	self.Backdrop = backdrop
	Common.Bleed(backdrop)

	local paper = make("Frame", {
		Name = "Paper",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.52, 0),
		Size = UDim2.new(0.72, 0, 0.84, 0),
		Rotation = -1,
		BackgroundColor3 = Common.PAPER,
		BorderSizePixel = 0,
		ZIndex = 31,
	}, backdrop)
	self.PaperSize = make("UISizeConstraint", {MaxSize = Vector2.new(1000, 760), MinSize = Vector2.new(480, 300)}, paper)
	Common.agePaper(paper, 11)
	Common.tape(paper, UDim2.new(0.08, 0, 0, 2), -14, 40)
	Common.tape(paper, UDim2.new(0.93, 0, 0, 4), 11, 40)
	self.Paper = paper

	self.Title = label(paper, {
		Size = UDim2.new(0.5, 0, 0, 46),
		Position = UDim2.new(0.34, 0, 0, 14),
		Font = Common.TYPE,
		TextSize = Common.TEXT.Huge,
		TextColor3 = Common.INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 33,
	})
	Common.fit(self.Title, 16, 32)
	self.Line = make("Frame", {
		Size = UDim2.new(0.6, 0, 0, 2),
		Position = UDim2.new(0.34, 0, 0, 62),
		BackgroundColor3 = Common.INK_SOFT,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		ZIndex = 33,
	}, paper)

	local scroll = make("ScrollingFrame", {
		Size = UDim2.new(0.62, 0, 1, -214),
		Position = UDim2.new(0.34, 0, 0, 70),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Common.INK_SOFT,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 33,
	}, paper)
	self.Scroll = scroll
	self.Body = label(scroll, {
		Size = UDim2.new(1, -10, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Common.TYPE,
		TextSize = Common.TEXT.Body,
		LineHeight = 1.15,
		TextColor3 = Common.INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 34,
	})

	self.Footer = label(paper, {
		Size = UDim2.new(0.62, 0, 0, 44),
		Position = UDim2.new(0.34, 0, 1, -130),
		Font = Common.TYPE,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Common.RED,
		Text = FOOTER,
		ZIndex = 33,
	})

	self.ReadyButton = button(paper, "I'M READY", Color3.fromRGB(58, 84, 52), {
		Size = UDim2.new(0, 190, 0, 44),
		Position = UDim2.new(0.34, 0, 1, -60),
		Font = Common.TYPE,
		TextSize = 20,
		ZIndex = 35,
	})
	self.ReadyStatus = label(paper, {
		Size = UDim2.new(0.62, 0, 0, 22),
		Position = UDim2.new(0.34, 0, 1, -84),
		Font = Common.TYPE,
		TextSize = 16,
		TextColor3 = Common.INK_SOFT,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 35,
	})
	self.CloseButton = button(paper, "CLOSE", Common.BROWN, {
		Size = UDim2.new(0, 120, 0, 44),
		Position = UDim2.new(1, -144, 1, -60),
		Font = Common.TYPE,
		TextSize = 18,
		ZIndex = 35,
	})

	self.ReadyButton.MouseButton1Click:Connect(function()
		local ready = deps.Remotes:FindFirstChild("Ready")
		if ready then
			ready:FireServer()
		end
		self.ReadyButton.Text = "WAITING..."
		self.ReadyButton.AutoButtonColor = false
		self.ReadyButton.BackgroundColor3 = Color3.fromRGB(90, 90, 80)
	end)
	self.CloseButton.MouseButton1Click:Connect(function()
		self:Close()
	end)

	-- Boton para escuchar la carta con la voz de Ms. Alice
	self.ListenButton = button(paper, "Listen", Color3.fromRGB(70, 62, 48), {
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.new(0, 104, 0, 34),
		Position = UDim2.new(1, -18, 0, 16),
		Font = Common.TYPE,
		TextSize = 16,
		ZIndex = 36,
		Visible = false,
	})
	self.ListenButton.MouseButton1Click:Connect(function()
		if self.Speaking and not self.Speaking.Done then
			self:StopListening()
		else
			self:Listen()
		end
	end)

	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)
	return self
end

-- Acomodo segun la pantalla. Celular: la hoja ocupa casi toda la pantalla, letra mas chica y el texto con mas alto
-- (arriba el titulo, en medio el texto con scroll, abajo el estado y los botones: nada se pisa).
function Letter:Layout(Z)
	local c = Z.Compact
	if c then
		self.Paper.Size = UDim2.new(0.96, 0, 0.94, 0)
		self.Paper.Position = UDim2.new(0.5, 0, 0.5, 0)
		self.PaperSize.MinSize = Vector2.new(320, 200)
		self.Title.Size = UDim2.new(0.5, 0, 0, 30)
		self.Title.Position = UDim2.new(0.34, 0, 0, 6)
		maxSizeOf(self.Title, 22)
		self.Line.Position = UDim2.new(0.34, 0, 0, 38)
		self.Scroll.Position = UDim2.new(0.34, 0, 0, 44)
		self.Scroll.Size = UDim2.new(0.62, 0, 1, -(44 + 118))
		self.Body.TextSize = 14
		self.Body.LineHeight = 1.08
		self.Footer.Size = UDim2.new(0.62, 0, 0, 34)
		self.Footer.Position = UDim2.new(0.34, 0, 1, -112)
		self.Footer.TextSize = 12
		self.ReadyStatus.Size = UDim2.new(0.62, 0, 0, 18)
		self.ReadyStatus.Position = UDim2.new(0.34, 0, 1, -72)
		self.ReadyStatus.TextSize = 13
		self.ReadyButton.Size = UDim2.new(0, 160, 0, 44)
		self.ReadyButton.Position = UDim2.new(0.34, 0, 1, -50)
		self.ReadyButton.TextSize = 16
		self.CloseButton.Size = UDim2.new(0, 100, 0, 44)
		self.CloseButton.Position = UDim2.new(1, -112, 1, -50)
		self.CloseButton.TextSize = 15
		self.ListenButton.Size = UDim2.new(0, 84, 0, 40)
		self.ListenButton.Position = UDim2.new(1, -10, 0, 2)
		self.ListenButton.TextSize = 13
	else
		self.Paper.Size = UDim2.new(0.72, 0, 0.84, 0)
		self.Paper.Position = UDim2.new(0.5, 0, 0.52, 0)
		self.PaperSize.MinSize = Vector2.new(480, 300)
		self.Title.Size = UDim2.new(0.5, 0, 0, 46)
		self.Title.Position = UDim2.new(0.34, 0, 0, 14)
		maxSizeOf(self.Title, 32)
		self.Line.Position = UDim2.new(0.34, 0, 0, 62)
		self.Scroll.Position = UDim2.new(0.34, 0, 0, 70)
		self.Scroll.Size = UDim2.new(0.62, 0, 1, -214)
		self.Body.TextSize = Common.TEXT.Body
		self.Body.LineHeight = 1.15
		self.Footer.Size = UDim2.new(0.62, 0, 0, 44)
		self.Footer.Position = UDim2.new(0.34, 0, 1, -130)
		self.Footer.TextSize = 15
		self.ReadyStatus.Size = UDim2.new(0.62, 0, 0, 22)
		self.ReadyStatus.Position = UDim2.new(0.34, 0, 1, -84)
		self.ReadyStatus.TextSize = 16
		self.ReadyButton.Size = UDim2.new(0, 190, 0, 44)
		self.ReadyButton.Position = UDim2.new(0.34, 0, 1, -60)
		self.ReadyButton.TextSize = 20
		self.CloseButton.Size = UDim2.new(0, 120, 0, 44)
		self.CloseButton.Position = UDim2.new(1, -144, 1, -60)
		self.CloseButton.TextSize = 18
		self.ListenButton.Size = UDim2.new(0, 104, 0, 34)
		self.ListenButton.Position = UDim2.new(1, -18, 0, 16)
		self.ListenButton.TextSize = 16
	end
end

-- Las "fotos" se arman la primera vez que se abre la carta
function Letter:BuildIllustrations()
	if self.Built then
		return
	end
	self.Built = true
	local deps = self.Deps

	local card1, photo1, cam1 = Common.polaroid(self.Paper, {
		Name = "BagPhoto",
		Size = UDim2.new(0.27, 0, 0.38, 0),
		Position = UDim2.new(0.035, 0, 0.06, 0),
		Rotation = -4,
		Caption = "don't look at it for long",
		CaptionSize = 15,
		Ambient = Color3.fromRGB(70, 70, 70),
		LightColor = Color3.fromRGB(255, 248, 235),
		LightDirection = Vector3.new(0.2, -0.6, 1),
		Tint = Color3.fromRGB(215, 212, 205),
		ZIndex = 36,
	})
	Common.tape(card1, UDim2.new(0.5, 0, 0, 0), 4, 39)
	local ok = pcall(function()
		local model, rig = deps.MrBagModel.Build(21)
		model.Parent = photo1
		deps.MrBagModel.Pose(rig, CFrame.new(), {Time = 1.2, Agitation = 0.2, Tilt = 0.3})
		local eye = rig.Eye or deps.MrBagModel.EyeLocal or Vector3.new(0, 8, -0.5)
		cam1.FieldOfView = 34
		cam1.CFrame = CFrame.lookAt(eye + Vector3.new(0.5, 0.1, -3.4), eye + Vector3.new(0, -0.25, 0))
	end)
	if not ok then
		card1.Photo.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	end

	local card2, photo2, cam2 = Common.polaroid(self.Paper, {
		Name = "NeighborPhoto",
		Size = UDim2.new(0.25, 0, 0.36, 0),
		Position = UDim2.new(0.05, 0, 0.5, 0),
		Rotation = 3,
		Caption = "this is NOT your neighbor",
		CaptionSize = 15,
		PhotoColor = Color3.fromRGB(18, 18, 20),
		Ambient = Color3.fromRGB(40, 40, 40),
		LightColor = Color3.fromRGB(255, 240, 220),
		LightDirection = Vector3.new(0, 1, 0.5),
		ZIndex = 36,
	})
	Common.tape(card2, UDim2.new(0.5, 0, 0, 0), -6, 39)
	pcall(function()
		local neighbors = deps.Config.Neighbors
		local model = deps.CharacterBuilder.Build(neighbors[math.random(1, #neighbors)], true)
		model.Parent = photo2
		cam2.FieldOfView = 30
		cam2.CFrame = CFrame.lookAt(Vector3.new(0.35, 4.55, -3.4), Vector3.new(0, 4.45, 0))
	end)
end

-- opts: {Briefing = true} muestra el boton "I'm ready"; {Extra = "texto"} se agrega al final de la carta
function Letter:Open(title, text, opts)
	opts = opts or {}
	self:BuildIllustrations()
	self.Title.Text = title or ""
	local body = text or ""
	if opts.Extra and opts.Extra ~= "" then
		body = body .. "\n\n" .. opts.Extra
	end
	self.Body.Text = body
	-- Lo que se escucha es el texto de la carta (sin la ayuda extra de la linterna)
	if self.SpeakText ~= text then
		self:StopListening()
	end
	self.SpeakText = text
	self.ListenButton.Visible = Voice ~= nil and Voice.Enabled() and (text or "") ~= ""
	self.Briefing = opts.Briefing == true
	self.ReadyButton.Visible = self.Briefing
	self.ReadyStatus.Visible = self.Briefing
	if self.Briefing and not self.SentReady then
		self.ReadyButton.Text = "I'M READY"
		self.ReadyButton.AutoButtonColor = true
		self.ReadyButton.BackgroundColor3 = Color3.fromRGB(58, 84, 52)
	end
	local wasOpen = self.Backdrop.Visible
	self.Backdrop.Visible = true
	if not wasOpen then
		local restY = if Common.Z.Compact then 0.5 else 0.52
		self.Paper.Position = UDim2.new(0.5, 0, restY + 0.06, 0)
		TweenService:Create(self.Paper, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {Position = UDim2.new(0.5, 0, restY, 0)}):Play()
		self.Deps.Sounds.Play("PaperRustle")
		-- Primera vez que se abre la carta de reglas: se lee sola si quedan pedidos de voz de sobra
		if self.Briefing and not autoListened and Voice and Voice.Enabled() and Voice.CanAfford(2) and Voice.CanAfford(0) then
			autoListened = true
			self:Listen()
		end
	end
end

-- Lee la carta en voz alta (voz de senora mayor). Un segundo clic la corta.
function Letter:Listen()
	if not Voice or not self.SpeakText or self.SpeakText == "" then
		return
	end
	self:StopListening()
	local handle = Voice.Say(self.SpeakText, "Alice", {Channel = "Letter", Interrupt = true, Priority = 2})
	if handle.Skipped and handle.Done then
		return
	end
	self.Speaking = handle
	self.ListenButton.Text = "Stop"
	task.spawn(function()
		handle:Wait()
		if self.Speaking == handle then
			self.Speaking = nil
			self.ListenButton.Text = "Listen"
		end
	end)
end

function Letter:StopListening()
	if self.Speaking then
		local h = self.Speaking
		self.Speaking = nil
		pcall(function()
			h:Cancel()
		end)
	end
	if self.ListenButton then
		self.ListenButton.Text = "Listen"
	end
end

function Letter:Close()
	self:StopListening()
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
	-- El servidor espera a todos los jugadores de la partida; aqui se cuentan los del servidor
	local total = math.max(#Players:GetPlayers(), count, 1)
	if ready[self.Deps.myId] then
		self.SentReady = true
		self.ReadyButton.Text = "WAITING..."
		self.ReadyButton.AutoButtonColor = false
		self.ReadyButton.BackgroundColor3 = Color3.fromRGB(90, 90, 80)
	end
	local left = math.max(0, math.floor(tonumber(state.BriefingLeft) or 0))
	if count >= total and total > 0 then
		self.ReadyStatus.Text = string.format("Everyone is ready (%d/%d)", count, total)
	elseif left > 0 then
		self.ReadyStatus.Text = string.format("Waiting for others: %d/%d ready  ·  shift starts in %d:%02d", count, total, left // 60, left % 60)
	else
		self.ReadyStatus.Text = string.format("Waiting for others: %d/%d ready", count, total)
	end
end

function Letter:EndBriefing()
	self.Briefing = false
	self.SentReady = false
	self.ReadyButton.Visible = false
	self.ReadyStatus.Visible = false
end

return Letter
