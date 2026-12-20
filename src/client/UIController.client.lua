-- UIController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UIController
-- Crea toda la interfaz por codigo: reloj, monedas, pedido en la ventanilla, cuaderno, reportes, linterna, avisos de monstruos,
-- cinematica de introduccion, tutorial, botones tactiles y espectador.
-- La carta, el cuaderno, el modo reporte, la cinematica, el tutorial y los botones tactiles viven en la carpeta UI (ModuleScripts).
-- Todo el texto usa tamano fijo (Common.TEXT) y los avisos del centro van en una sola lista para que nada se superponga.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CharacterBuilder = require(Shared:WaitForChild("CharacterBuilder"))
local MrBagModel = require(Shared:WaitForChild("MrBagModel"))
local SmilerModel = require(Shared:WaitForChild("SmilerModel"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

-- Retratos del cuaderno: si existe PortraitSource se usa; si no, el CharacterBuilder de siempre
local PortraitSource = nil
do
	local mod = Shared:FindFirstChild("PortraitSource")
	if mod and mod:IsA("ModuleScript") then
		local ok, result = pcall(require, mod)
		if ok and type(result) == "table" and result.GetPortrait then
			PortraitSource = result
		end
	end
end

local UI = script.Parent:WaitForChild("UI")
local Common = require(UI:WaitForChild("Common"))
local Letter = require(UI:WaitForChild("Letter"))
local Book = require(UI:WaitForChild("Book"))
local Report = require(UI:WaitForChild("Report"))
local Mobile = require(UI:WaitForChild("Mobile"))
local Intro = require(UI:WaitForChild("Intro"))
local Tutorial = require(UI:WaitForChild("Tutorial"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local myId = tostring(player.UserId)

local DARK = Common.DARK
local WHITE = Common.WHITE
local BROWN = Color3.fromRGB(140, 110, 60)
local TEXT = Common.TEXT
local make, corner, label, button = Common.make, Common.corner, Common.label, Common.button

local screen = Instance.new("ScreenGui")
screen.Name = "GameUI"
screen.ResetOnSpawn = false
screen.IgnoreGuiInset = false -- respeta la barra superior de Roblox y las muescas del celular
screen.Parent = playerGui

-- Todo vive dentro de "gui", un marco que lleva la escala segun el tamano de la pantalla
local gui = make("Frame", {
	Name = "Root",
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 1, 0),
}, screen)
local uiScale = make("UIScale", {Scale = 1}, gui)

local lastState = nil

-- Marcas del jugador (SeenIntro, TutorialDone): el servidor las replica como atributos; aqui tambien se recuerdan en la sesion
local localFlags = {}
local function flag(key)
	return localFlags[key] == true or Common.Flag(player, key) == true
end
local function setPref(key, value)
	localFlags[key] = value
	local remote = Remotes:FindFirstChild("Pref")
	if remote and remote:IsA("RemoteEvent") then
		pcall(function()
			remote:FireServer({Key = key, Value = value})
		end)
	end
end

---------------------------------------------------------------------
-- Barra superior: reloj, noche, monedas
---------------------------------------------------------------------
local top = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.new(0, 480, 0, 44),
	Position = UDim2.new(0.5, 0, 0, 8),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
}, gui)
corner(top, 10)

local clockLabel = label(top, {Size = UDim2.new(0.28, 0, 1, -12), Position = UDim2.new(0.03, 0, 0, 6), Text = "--:--", Font = Enum.Font.GothamBold, TextSize = TEXT.Large})
local nightLabel = label(top, {Size = UDim2.new(0.36, 0, 1, -12), Position = UDim2.new(0.32, 0, 0, 6), Text = "Lobby", Font = Enum.Font.GothamBold, TextSize = TEXT.Body, TextColor3 = Color3.fromRGB(170, 190, 255)})
local coinsLabel = label(top, {Size = UDim2.new(0.26, 0, 1, -12), Position = UDim2.new(0.71, 0, 0, 6), Text = "Coins 0", Font = Enum.Font.GothamBold, TextSize = TEXT.Large, TextColor3 = Color3.fromRGB(255, 215, 90)})

-- Mensaje del servidor, debajo de la barra
local messageLabel = label(gui, {
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.new(0, 720, 0, 28),
	Position = UDim2.new(0.5, 0, 0, 56),
	TextSize = TEXT.Body,
	TextStrokeTransparency = 0.4,
})
Common.fit(messageLabel, 13, TEXT.Body)

-- Lista de avisos del centro: cada uno aparece uno debajo del otro, sin encimarse
local banners = make("Frame", {
	Name = "Banners",
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.new(0, 640, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Position = UDim2.new(0.5, 0, 0, 90),
	BackgroundTransparency = 1,
	ZIndex = 35,
}, gui)
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 6),
}, banners)

-- Aviso corto personal (toast)
local toast = label(banners, {
	Size = UDim2.new(0, 540, 0, 40),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.15,
	TextSize = TEXT.Body,
	Visible = false,
	LayoutOrder = 1,
	ZIndex = 40,
})
Common.fit(toast, 13, TEXT.Body)
corner(toast, 8)
local toastToken = 0
local function showToast(text)
	toastToken += 1
	local myToken = toastToken
	toast.Text = text
	toast.Visible = true
	task.delay(3, function()
		if toastToken == myToken then
			toast.Visible = false
		end
	end)
end
Remotes.Notify.OnClientEvent:Connect(showToast)

---------------------------------------------------------------------
-- Panel de la ventanilla: lo que dice el vecino, el pedido con sus checks, paciencia y botones
---------------------------------------------------------------------
local panel = make("Frame", {
	Name = "CustomerPanel",
	AnchorPoint = Vector2.new(0.5, 1),
	Size = UDim2.new(0, 540, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Position = UDim2.new(0.5, 0, 1, -10),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.15,
	Visible = false,
}, gui)
corner(panel, 12)
make("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10)}, panel)
make("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5)}, panel)

local customerLine = label(panel, {
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	TextSize = TEXT.Body,
	LayoutOrder = 1,
})
local asideLabel = label(panel, {
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	TextSize = TEXT.Small,
	TextColor3 = Color3.fromRGB(255, 190, 140),
	Visible = false,
	LayoutOrder = 2,
})

-- Lista del pedido (1 o 2 productos). Cada fila: casilla, nombre y donde encontrarlo.
local orderBox = make("Frame", {
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	LayoutOrder = 3,
}, panel)
make("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3)}, orderBox)
local orderRows = {}
for i = 1, 3 do
	local row = make("Frame", {
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundColor3 = Color3.fromRGB(34, 38, 50),
		BackgroundTransparency = 0.2,
		Visible = false,
		LayoutOrder = i,
	}, orderBox)
	corner(row, 6)
	local check = make("Frame", {
		Size = UDim2.new(0, 20, 0, 20),
		Position = UDim2.new(0, 6, 0.5, -10),
		BackgroundColor3 = Color3.fromRGB(45, 48, 60),
		BorderSizePixel = 0,
	}, row)
	corner(check, 4)
	Common.stroke(check, Color3.fromRGB(190, 190, 200), 1.5, 0.2)
	local mark = label(check, {
		Size = UDim2.new(1, 0, 1, 0),
		Font = Enum.Font.GothamBold,
		TextSize = TEXT.Small,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
	local name = label(row, {
		Size = UDim2.new(0.5, -36, 1, 0),
		Position = UDim2.new(0, 32, 0, 0),
		Font = Enum.Font.GothamBold,
		TextSize = TEXT.Small,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local where = label(row, {
		Size = UDim2.new(0.5, -10, 1, 0),
		Position = UDim2.new(0.5, 0, 0, 0),
		Font = Enum.Font.GothamBold,
		TextSize = TEXT.Small,
		TextColor3 = Color3.fromRGB(150, 230, 170),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	orderRows[i] = {Row = row, Check = check, Mark = mark, Name = name, Where = where}
end

local holdingLabel = label(panel, {
	Size = UDim2.new(1, 0, 0, 20),
	TextSize = TEXT.Small,
	TextColor3 = Color3.fromRGB(180, 200, 255),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Holding: nothing",
	LayoutOrder = 4,
})

-- Barra de paciencia del cliente
local patienceBack = make("Frame", {
	Size = UDim2.new(1, 0, 0, 8),
	BackgroundColor3 = Color3.fromRGB(45, 45, 55),
	BorderSizePixel = 0,
	LayoutOrder = 5,
}, panel)
corner(patienceBack, 4)
local patienceFill = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(120, 210, 120),
	BorderSizePixel = 0,
}, patienceBack)
corner(patienceFill, 4)
local patienceTarget, patienceShown = 1, 1

local decisionRow = make("Frame", {
	Size = UDim2.new(1, 0, 0, 44),
	BackgroundTransparency = 1,
	LayoutOrder = 6,
}, panel)
local sellButton = button(decisionRow, "Sell", Color3.fromRGB(46, 140, 80), {
	Size = UDim2.new(0.5, -4, 1, 0),
	TextSize = TEXT.Large,
})
local shutterButton = button(decisionRow, "Close the shutter", Color3.fromRGB(170, 50, 45), {
	Size = UDim2.new(0.5, -4, 1, 0),
	Position = UDim2.new(0.5, 4, 0, 0),
	TextSize = TEXT.Large,
})

-- La tutorial necesita saber cuando se decide
local tutorial = nil
sellButton.Activated:Connect(function()
	Remotes.Decision:FireServer("Sell")
	if tutorial then
		tutorial:Event("Decision")
	end
end)
shutterButton.Activated:Connect(function()
	Remotes.Decision:FireServer("Shutter")
	if tutorial then
		tutorial:Event("Decision")
	end
end)

local function iHaveBook()
	return lastState ~= nil and lastState.BookHolder == myId
end

---------------------------------------------------------------------
-- Botones de PC (columna abajo a la izquierda) y bateria
---------------------------------------------------------------------
local leftColumn = make("Frame", {
	Name = "PCButtons",
	AnchorPoint = Vector2.new(0, 1),
	Size = UDim2.new(0, 190, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Position = UDim2.new(0, 12, 1, -12),
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
make("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Bottom}, leftColumn)

local rulesButton = button(leftColumn, "Rules", Color3.fromRGB(110, 96, 70), {Size = UDim2.new(1, 0, 0, 36), TextSize = TEXT.Small, LayoutOrder = 1})
local bookButton = button(leftColumn, "Tab Book (Q)", BROWN, {Size = UDim2.new(1, 0, 0, 42), TextSize = TEXT.Body, LayoutOrder = 2})
local reportButton = button(leftColumn, "Report (R)", Color3.fromRGB(70, 80, 120), {Size = UDim2.new(1, 0, 0, 42), TextSize = TEXT.Body, LayoutOrder = 3})
local lightButton = button(leftColumn, "Flashlight (F)", Color3.fromRGB(90, 90, 60), {Size = UDim2.new(1, 0, 0, 42), TextSize = TEXT.Body, LayoutOrder = 4})

-- Bateria: icono, barra y porcentaje
local batteryBox = make("Frame", {
	Size = UDim2.new(1, 0, 0, 34),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
	LayoutOrder = 5,
}, leftColumn)
corner(batteryBox, 8)
local batteryIcon = make("Frame", {
	Size = UDim2.new(0, 24, 0, 13),
	Position = UDim2.new(0, 8, 0.5, -6),
	BackgroundTransparency = 1,
}, batteryBox)
corner(batteryIcon, 3)
Common.stroke(batteryIcon, WHITE, 1.5, 0.1)
local batteryIconFill = make("Frame", {
	Size = UDim2.new(1, -4, 1, -4),
	Position = UDim2.new(0, 2, 0, 2),
	BackgroundColor3 = Color3.fromRGB(250, 220, 90),
	BorderSizePixel = 0,
}, batteryIcon)
make("Frame", {Size = UDim2.new(0, 3, 0, 6), Position = UDim2.new(0, 33, 0.5, -3), BackgroundColor3 = WHITE, BorderSizePixel = 0}, batteryBox)
local batteryBack = make("Frame", {
	Size = UDim2.new(1, -112, 0, 10),
	Position = UDim2.new(0, 44, 0.5, -5),
	BackgroundColor3 = Color3.fromRGB(55, 55, 62),
	BorderSizePixel = 0,
}, batteryBox)
corner(batteryBack, 4)
local batteryFill = make("Frame", {Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(250, 220, 90), BorderSizePixel = 0}, batteryBack)
corner(batteryFill, 4)
local batteryPercent = label(batteryBox, {
	Size = UDim2.new(0, 56, 1, 0),
	Position = UDim2.new(1, -60, 0, 0),
	Font = Enum.Font.GothamBold,
	TextSize = TEXT.Small,
	TextXAlignment = Enum.TextXAlignment.Right,
	Text = "100%",
})

-- Botones grandes para celular
local mobile = nil
local report = nil
local mobileInfo = {Battery = 100}
local function refreshMobile()
	if mobile then
		mobileInfo.ReportActive = report ~= nil and report:IsActive()
		mobile:SetState(mobileInfo)
	end
end

---------------------------------------------------------------------
-- Cuaderno de cuentas: un solo lector a la vez, lo decide el servidor
---------------------------------------------------------------------
local RULES = (Config.Notes and Config.Notes[1]) or {Title = "NIGHT SHIFT RULES", Text = ""}

-- Explicacion de la linterna segun como funciona de verdad (Config.Flashlight)
local function flashlightHelp()
	local f = Config.Flashlight or {}
	local start = Common.Pick("Press F to turn it on.", "Tap the LIGHT button to turn it on.")
	return string.format(
		"FLASHLIGHT\n%s Shine it at The Hollow Man to push him back. It reaches about %d steps in front of you.\nThe battery lasts %d seconds of light. It only drains while the light is on, and it refills every night.\nSave it for when he is chasing you.",
		start, f.Range or 22, f.Battery or 14)
end

local function controlsHelp()
	return Common.Pick(
		"CONTROLS\nQ opens the tab book. R starts a report. F turns the flashlight on or off. E grabs products and opens doors.",
		"CONTROLS\nUse the BOOK, REPORT and LIGHT buttons on the right side of the screen. Tap the prompts on the screen to grab products and use doors.")
end

local function fullRules()
	return RULES.Text .. "\n\n" .. flashlightHelp() .. "\n\n" .. controlsHelp()
end

local book = Book.new(gui, {
	Config = Config,
	CharacterBuilder = CharacterBuilder,
	PortraitSource = PortraitSource,
	Sounds = Sounds,
	myId = myId,
	RulesText = fullRules(),
	OnClose = function()
		Remotes.Book:FireServer(false)
	end,
})

---------------------------------------------------------------------
-- Modo reporte: R (o el boton) y luego clic o toque sobre lo que cambio
---------------------------------------------------------------------
report = Report.new(gui, {
	Remotes = Remotes,
	Sounds = Sounds,
	BarParent = banners,
	BarOrder = 2,
	OnStart = function()
		if iHaveBook() then
			Remotes.Book:FireServer(false)
		end
		refreshMobile()
	end,
	OnStop = refreshMobile,
	OnMiss = function()
		showToast("Nothing there. Aim at something in the store.")
	end,
	OnSubmit = function()
		if tutorial then
			tutorial:Event("Reported")
		end
	end,
})

---------------------------------------------------------------------
-- Carta de Ms. Alice: reglas al empezar (con "I'm ready") y notas que se leen en el mostrador
---------------------------------------------------------------------
local letter = Letter.new(gui, {
	Config = Config,
	CharacterBuilder = CharacterBuilder,
	MrBagModel = MrBagModel,
	Sounds = Sounds,
	Remotes = Remotes,
	myId = myId,
})

local briefingLetter = false
local function openBriefingLetter()
	letter:Open(RULES.Title, RULES.Text, {Briefing = true, Extra = flashlightHelp()})
	briefingLetter = true
	if lastState then
		letter:Update(lastState)
	end
end

local function openRules()
	local briefing = lastState ~= nil and lastState.Phase == "Briefing"
	letter:Open(RULES.Title, RULES.Text, {Briefing = briefing, Extra = flashlightHelp()})
	if lastState then
		letter:Update(lastState)
	end
end

Remotes.Note.OnClientEvent:Connect(function(title, text)
	local isRules = title == RULES.Title
	local briefing = lastState ~= nil and lastState.Phase == "Briefing" and isRules
	letter:Open(title, text, {Briefing = briefing, Extra = if isRules then flashlightHelp() else nil})
	if briefing and lastState then
		letter:Update(lastState)
	end
end)

---------------------------------------------------------------------
-- Cuenta regresiva de la lectura de reglas
---------------------------------------------------------------------
local briefingBox = make("Frame", {
	Size = UDim2.new(0, 560, 0, 70),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.25,
	Visible = false,
	LayoutOrder = 3,
}, banners)
corner(briefingBox, 10)
local briefingTime = label(briefingBox, {
	Size = UDim2.new(1, -20, 0, 36),
	Position = UDim2.new(0, 10, 0, 6),
	Font = Enum.Font.GothamBlack,
	TextSize = TEXT.Title,
	TextColor3 = Color3.fromRGB(255, 225, 150),
	Text = "Shift starts in 0:00",
})
label(briefingBox, {
	Size = UDim2.new(1, -20, 0, 20),
	Position = UDim2.new(0, 10, 0, 44),
	TextSize = TEXT.Small,
	TextColor3 = Color3.fromRGB(220, 215, 200),
	Text = "or as soon as everyone presses I'M READY",
})

---------------------------------------------------------------------
-- Cinematica de introduccion y tutorial
---------------------------------------------------------------------
local intro = Intro.new({Sounds = Sounds})

local function startIntro()
	screen.Enabled = false -- sin reloj ni botones encima de la cinematica
	intro:Play(function(skipped)
		setPref("SeenIntro", true)
		screen.Enabled = true
		if lastState and lastState.Phase == "Briefing" then
			openBriefingLetter()
		end
	end)
end

local function isTouch()
	return Common.IsTouchUI()
end

-- Los botones que el tutorial resalta cambian segun sea PC o celular
local function targetOf(pc, mob)
	return function()
		if isTouch() and mobile then
			return mob()
		end
		return pc
	end
end

-- El tutorial se crea al empezar la noche 1 (para entonces ya llego la marca TutorialDone del servidor)
local tutorialChecked = false
local function createTutorial()
	tutorial = Tutorial.new(gui, {
		Config = Config,
		myId = myId,
		Book = book,
		Targets = {
			Book = targetOf(bookButton, function() return mobile.Book end),
			Report = targetOf(reportButton, function() return mobile.Report end),
			Light = targetOf(lightButton, function() return mobile.Light end),
			Sell = function() return sellButton end,
			Shutter = function() return shutterButton end,
		},
		OnFinish = function()
			setPref("TutorialDone", true)
			tutorial = nil
		end,
	})
end

---------------------------------------------------------------------
-- Botones y teclas
---------------------------------------------------------------------
local function bookPhase()
	local st = lastState
	return st ~= nil and (st.Phase == "Night" or st.Phase == "Briefing") and not (st.Caught and st.Caught[myId])
end
local function toggleBook()
	if intro:IsPlaying() or (not bookPhase() and not iHaveBook()) then
		return
	end
	report:Stop()
	if not iHaveBook() and letter:IsOpen() then
		letter:Close()
	end
	Remotes.Book:FireServer(not iHaveBook())
end
local function canReport()
	local st = lastState
	return st ~= nil and st.Phase == "Night" and not (st.Caught and st.Caught[myId])
end
local function toggleReport()
	if intro:IsPlaying() then
		return
	end
	if report:IsActive() then
		report:Stop()
	elseif canReport() then
		report:Start()
	end
end
local function toggleLight()
	if intro:IsPlaying() then
		return
	end
	Remotes.Flashlight:FireServer("toggle")
end
bookButton.Activated:Connect(toggleBook)
reportButton.Activated:Connect(toggleReport)
lightButton.Activated:Connect(toggleLight)
rulesButton.Activated:Connect(openRules)

mobile = Mobile.new(gui, {OnBook = toggleBook, OnReport = toggleReport, OnLight = toggleLight})

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.Q then
		toggleBook()
	elseif input.KeyCode == Enum.KeyCode.R then
		toggleReport()
	elseif input.KeyCode == Enum.KeyCode.F then
		toggleLight()
	end
end)

-- Mientras la linterna esta prendida, el servidor necesita saber hacia donde mira la camara
local aimTimer = 0
RunService.Heartbeat:Connect(function(dt)
	aimTimer = aimTimer + dt
	if aimTimer < 0.2 then
		return
	end
	aimTimer = 0
	if lastState and lastState.Light and lastState.Light[myId] then
		local cam = workspace.CurrentCamera
		if cam then
			Remotes.Flashlight:FireServer("aim", cam.CFrame.LookVector)
		end
	end
end)

---------------------------------------------------------------------
-- Escala y acomodo segun la pantalla (celular o PC)
---------------------------------------------------------------------
local hud = {Book = false, Match = false, BookOpen = false}  -- lo que toca mostrar segun el estado del juego

local function applyHud()
	local touch = isTouch()
	leftColumn.Visible = hud.Match and not touch
	rulesButton.Visible = hud.Book and not touch
	bookButton.Visible = hud.Book
	reportButton.Visible = hud.Match
	lightButton.Visible = hud.Match
	batteryBox.Visible = hud.Match
	mobile:SetVisible(touch and (hud.Book or hud.Match) and not hud.BookOpen, {Book = hud.Book, Report = hud.Match, Light = hud.Match})
end

local function layout()
	local touch = isTouch()
	local vp = screen.AbsoluteSize
	if vp.X < 10 or vp.Y < 10 then
		return
	end
	local s = Mobile.ComputeScale(vp, touch)
	uiScale.Scale = s
	gui.Size = UDim2.new(1 / s, 0, 1 / s, 0)
	local w = vp.X / s
	-- El panel de la ventanilla deja libres el joystick (izquierda) y el boton de salto (derecha)
	local panelWidth = if touch then math.clamp(w - 400, 360, 540) else math.min(540, w - 420)
	panel.Size = UDim2.new(0, math.max(panelWidth, 360), 0, 0)
	banners.Size = UDim2.new(0, math.min(640, w - (if touch then 200 else 40)), 0, 0)
	top.Size = UDim2.new(0, math.min(480, w - (if touch then 200 else 40)), 0, 44)
	messageLabel.Size = UDim2.new(0, math.min(720, w - 200), 0, 28)
	decisionRow.Size = UDim2.new(1, 0, 0, if touch then 58 else 44)
	sellButton.TextSize = if touch then TEXT.Title else TEXT.Large
	shutterButton.TextSize = if touch then TEXT.Large else TEXT.Large
	book:SetRulesText(fullRules())
	applyHud()
end

screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
UserInputService:GetPropertyChangedSignal("KeyboardEnabled"):Connect(layout)
UserInputService.LastInputTypeChanged:Connect(function(t)
	if t == Enum.UserInputType.Touch or t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.MouseMovement then
		layout()
	end
end)
layout()

---------------------------------------------------------------------
-- Sustos: The Hollow Man entra (todos) o te atrapa (solo a ti). Cortos y sin sangre.
---------------------------------------------------------------------
local scare = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(5, 5, 8),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 50,
}, gui)
-- Primer plano del The Hollow Man de verdad, iluminado desde abajo
local scareView = make("ViewportFrame", {
	Size = UDim2.new(1.1, 0, 1.1, 0),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	BackgroundTransparency = 1,
	Ambient = Color3.fromRGB(70, 66, 62),
	LightColor = Color3.fromRGB(255, 230, 210),
	LightDirection = Vector3.new(0.15, 1, 0.35),
	Visible = false,
	ZIndex = 51,
}, scare)
local scareCam = make("Camera", {FieldOfView = 50}, scareView)
scareView.CurrentCamera = scareCam
local tint = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(130, 0, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 52,
}, scare)

local scareRig = nil
local function getScareBag()
	if not scareRig then
		local model, rig = MrBagModel.Build(13)
		model.Parent = scareView
		scareRig = rig
	end
	return scareRig
end

local EYE = MrBagModel.EyeLocal or Vector3.new(0.08, 8.0, -1.7)  -- si The Hollow Man es un avatar, se usa rig.Eye

-- The Smiler: su propia cara en primer plano (el modelo se arma sin deformar articulaciones: aqui no hay fisica)
local smilerScareRig = nil
local function getScareSmiler()
	if not smilerScareRig then
		local ok, model, rig = pcall(SmilerModel.Build, true)
		if ok and model then
			model.Parent = nil
			smilerScareRig = rig
		end
	end
	return smilerScareRig
end

-- Estatica: unas rayas que saltan por la pantalla (se arman al primer uso)
local staticBars = nil
local function getStaticBars()
	if not staticBars then
		staticBars = {}
		for i = 1, 24 do
			staticBars[i] = make("Frame", {
				Size = UDim2.new(1, 0, 0, 3),
				BackgroundColor3 = Color3.fromRGB(220, 224, 228),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Visible = false,
				ZIndex = 53,
			}, scare)
		end
	end
	return staticBars
end

local function showStatic(on)
	for _, bar in ipairs(getStaticBars()) do
		bar.Visible = on
		if not on then
			bar.BackgroundTransparency = 1
		end
	end
end

local function shuffleStatic(strength)
	for _, bar in ipairs(getStaticBars()) do
		bar.Position = UDim2.new(math.random() * 0.3 - 0.15, 0, math.random(), 0)
		bar.Size = UDim2.new(0.6 + math.random() * 0.6, 0, 0, math.random(1, 5))
		bar.BackgroundTransparency = 0.45 + math.random() * 0.5 - strength * 0.2
	end
end

local scareToken = 0
Remotes.Scare.OnClientEvent:Connect(function(kind, who)
	scareToken = scareToken + 1
	local myToken = scareToken
	scare.Visible = true
	local smilerRig = nil
	if kind == "caught" and who == "Smiler" then
		smilerRig = getScareSmiler()
	end
	if smilerRig then
		-- Susto del Smiler: la sonrisa de cerca, la cabeza que se clava en la camara, sacudida y estatica
		scare.BackgroundColor3 = Color3.fromRGB(3, 3, 5)
		scare.BackgroundTransparency = 0
		scareView.Ambient = Color3.fromRGB(50, 56, 66)
		scareView.LightColor = Color3.fromRGB(190, 215, 255)
		scareView.LightDirection = Vector3.new(0.1, 0.55, 0.9)
		tint.BackgroundColor3 = Color3.fromRGB(150, 180, 210)
		if scareRig and scareRig.Model then
			scareRig.Model.Parent = nil
		end
		smilerRig.Model.Parent = scareView
		scareView.Visible = true
		scareView.ImageTransparency = 0
		Sounds.Play("Stinger")
		Sounds.Play("SmilerStatic", nil, {Volume = 0.8, Duration = 1.6})
		task.delay(0.12, function()
			Sounds.Play("SmilerLaugh", nil, {Volume = 0.9, PlaybackSpeed = 0.7, Duration = 2})
		end)
		local head = smilerRig.HeadPart
		local hs = if head then math.max(head.Size.Y, 1) else 1.4
		local focus = (smilerRig.Mouth or ((smilerRig.Eye or Vector3.new(0, 8.4, -0.6)) - Vector3.new(0, 0.5, 0))) + Vector3.new(0, hs * 0.1, 0)
		local started = os.clock()
		local snapTilt = (if math.random() < 0.5 then -1 else 1) * 0.5
		local nextStatic = 0
		showStatic(true)
		local conn
		conn = RunService.RenderStepped:Connect(function()
			local e = os.clock() - started
			local a = math.clamp(e / 0.2, 0, 1)
			local dist = hs * (5.5 - 4.55 * (1 - (1 - a) ^ 3))
			local shake = hs * (0.03 + a * 0.1) * (if e > 0.5 then 1.5 else 1)
			local camPos = focus + Vector3.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, -dist)
			scareCam.FieldOfView = 52 + a * 26 + (if math.random() < 0.08 then 6 else 0)
			scareCam.CFrame = CFrame.lookAt(camPos, focus) * CFrame.Angles(0, 0, math.sin(e * 38) * 0.04 * a)
			tint.BackgroundTransparency = 0.8 + math.sin(e * 45) * 0.1
			if e >= nextStatic then
				nextStatic = e + 0.045
				shuffleStatic(a)
			end
			SmilerModel.Pose(smilerRig, CFrame.new(), {
				Time = e * 3,
				Frozen = true,
				Stare = true,
				LookAt = camPos + Vector3.new(0, 0, -2),
				Tilt = if e > 0.15 then snapTilt else 0,
				Shake = 1,
			})
		end)
		task.wait(1.45)
		conn:Disconnect()
		showStatic(false)
	elseif kind == "caught" then
		scare.BackgroundColor3 = Color3.fromRGB(5, 5, 8)
		scareView.Ambient = Color3.fromRGB(70, 66, 62)
		scareView.LightColor = Color3.fromRGB(255, 230, 210)
		scareView.LightDirection = Vector3.new(0.15, 1, 0.35)
		tint.BackgroundColor3 = Color3.fromRGB(130, 0, 0)
		scare.BackgroundTransparency = 0
		scareView.Visible = true
		scareView.ImageTransparency = 0
		Sounds.Play("Stinger")
		local rig = getScareBag()
		if smilerScareRig then
			smilerScareRig.Model.Parent = nil
		end
		rig.Model.Parent = scareView
		EYE = rig.Eye or EYE
		local started = os.clock()
		local snapTilt = (if math.random() < 0.5 then -1 else 1) * 0.45
		local conn
		conn = RunService.RenderStepped:Connect(function()
			local e = os.clock() - started
			local a = math.clamp(e / 0.22, 0, 1)
			local dist = 7 - 5.4 * (1 - (1 - a) ^ 3)
			local shake = 0.04 + a * 0.12
			local camPos = EYE + Vector3.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, -dist)
			scareCam.FieldOfView = 50 + a * 18
			scareCam.CFrame = CFrame.lookAt(camPos, EYE + Vector3.new(0, -0.1, 0))
			tint.BackgroundTransparency = 0.6 + math.sin(e * 30) * 0.15
			MrBagModel.Pose(rig, CFrame.new(), {
				Time = e * 3,
				Agitation = 1,
				Tilt = if e > 0.15 then snapTilt else 0,
				LookAt = camPos,
				Lit = e > 0.55,
			})
		end)
		task.wait(1.3)
		conn:Disconnect()
	else
		-- The Hollow Man entro: un parpadeo oscuro rapido y el crujido de las bolsas
		scare.BackgroundColor3 = Color3.fromRGB(5, 5, 8)
		scareView.Visible = false
		scare.BackgroundTransparency = 0.12
		Sounds.Play("BagRustle")
		task.wait(0.3)
	end
	if scareToken ~= myToken then
		return
	end
	TweenService:Create(scare, TweenInfo.new(0.4), {BackgroundTransparency = 1}):Play()
	TweenService:Create(scareView, TweenInfo.new(0.3), {ImageTransparency = 1}):Play()
	TweenService:Create(tint, TweenInfo.new(0.3), {BackgroundTransparency = 1}):Play()
	task.wait(0.4)
	if scareToken == myToken then
		scare.Visible = false
		scareView.Visible = false
	end
end)

---------------------------------------------------------------------
-- Espectador: si The Hollow Man te atrapa, miras a los demas hasta el final de la noche
---------------------------------------------------------------------
local spectate = make("Frame", {
	Size = UDim2.new(0, 460, 0, 70),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
	Visible = false,
	LayoutOrder = 6,
}, banners)
corner(spectate, 10)
local spectateLabel = label(spectate, {Size = UDim2.new(1, -140, 1, -16), Position = UDim2.new(0, 70, 0, 8), TextSize = TEXT.Body})
Common.fit(spectateLabel, 12, TEXT.Body)
local specPrev = button(spectate, "<", Color3.fromRGB(70, 80, 120), {Size = UDim2.new(0, 54, 0, 54), Position = UDim2.new(0, 8, 0.5, -27), TextSize = TEXT.Large})
local specNext = button(spectate, ">", Color3.fromRGB(70, 80, 120), {Size = UDim2.new(0, 54, 0, 54), Position = UDim2.new(1, -62, 0.5, -27), TextSize = TEXT.Large})

local specIndex = 1
local function aliveOthers()
	local t = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		if p ~= player and hum and not (lastState and lastState.Caught and lastState.Caught[tostring(p.UserId)]) then
			table.insert(t, p)
		end
	end
	return t
end

local function updateSpectate()
	local caught = lastState and lastState.Caught and lastState.Caught[myId]
	spectate.Visible = caught == true
	if not caught then
		return
	end
	local others = aliveOthers()
	local cam = workspace.CurrentCamera
	if #others == 0 then
		spectateLabel.Text = "The Hollow Man got you. Waiting for the night to end..."
		return
	end
	specIndex = ((specIndex - 1) % #others) + 1
	local target = others[specIndex]
	spectateLabel.Text = string.format("The Hollow Man got you. Watching %s", target.DisplayName)
	local hum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
	if hum and cam then
		cam.CameraSubject = hum
	end
end
specPrev.Activated:Connect(function()
	specIndex = specIndex - 1
	updateSpectate()
end)
specNext.Activated:Connect(function()
	specIndex = specIndex + 1
	updateSpectate()
end)

player.CharacterAdded:Connect(function(char)
	local hum = char:WaitForChild("Humanoid")
	local cam = workspace.CurrentCamera
	if cam and not intro:IsPlaying() then
		cam.CameraSubject = hum
	end
end)

---------------------------------------------------------------------
-- Aviso de quien tiene el cuaderno (solo uno lo puede leer a la vez)
---------------------------------------------------------------------
local holderPill = label(banners, {
	Size = UDim2.new(0, 420, 0, 34),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
	TextSize = TEXT.Small,
	TextColor3 = Color3.fromRGB(240, 220, 170),
	Visible = false,
	LayoutOrder = 5,
})
corner(holderPill, 8)

---------------------------------------------------------------------
-- Monstruos: aviso grande al llegar y recordatorio corto despues. The Hollow Man: linterna o esconderse.
---------------------------------------------------------------------
local monsterBox = make("Frame", {
	Size = UDim2.new(0, 620, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = Color3.fromRGB(26, 12, 12),
	BackgroundTransparency = 0.1,
	Visible = false,
	LayoutOrder = 4,
}, banners)
corner(monsterBox, 10)
Common.stroke(monsterBox, Color3.fromRGB(220, 70, 55), 2, 0.1)
make("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12)}, monsterBox)
make("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3), HorizontalAlignment = Enum.HorizontalAlignment.Center}, monsterBox)
local monsterTitle = label(monsterBox, {
	Size = UDim2.new(1, 0, 0, 34),
	Font = Enum.Font.GothamBlack,
	TextSize = TEXT.Title,
	TextColor3 = Color3.fromRGB(255, 225, 120),
	TextStrokeTransparency = 0.3,
	LayoutOrder = 1,
})
Common.fit(monsterTitle, 16, TEXT.Title)
local monsterMain = label(monsterBox, {
	Size = UDim2.new(1, 0, 0, 28),
	Font = Enum.Font.GothamBold,
	TextSize = TEXT.Large,
	TextColor3 = Color3.fromRGB(255, 255, 255),
	LayoutOrder = 2,
})
Common.fit(monsterMain, 13, TEXT.Large)
local monsterHint = label(monsterBox, {
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	TextSize = TEXT.Small,
	TextColor3 = Color3.fromRGB(235, 225, 205),
	LayoutOrder = 3,
})

local doorHighlights = {}
local monsterKey = nil
local monsterBigUntil = 0

local function setDoorHighlights(on)
	for _, h in ipairs(doorHighlights) do
		h:Destroy()
	end
	table.clear(doorHighlights)
	if not on then
		return
	end
	local rooms = workspace:FindFirstChild("Store") and workspace.Store:FindFirstChild("Rooms")
	if not rooms then
		return
	end
	for _, room in ipairs(rooms:GetChildren()) do
		local door = room:FindFirstChild("Door")
		if door then
			local h = Instance.new("Highlight")
			h.Name = "HideHint"
			h.Adornee = door
			h.FillColor = Color3.fromRGB(255, 220, 120)
			h.FillTransparency = 0.75
			h.OutlineColor = Color3.fromRGB(255, 230, 150)
			h.OutlineTransparency = 0
			h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			h.Parent = door
			table.insert(doorHighlights, h)
		end
	end
end

local function monsterTexts(kind, chasing, batteryLeft, serverHint)
	if kind == "Smiler" then
		return "The Smiler is in the store!", serverHint or "Do not look away from it.", nil
	end
	local push
	if batteryLeft <= 0 then
		push = "Your battery is empty! Hide in the storeroom or the cooler."
	else
		push = Common.Pick("Press F to push him back!", "Tap the flashlight button to push him back!")
	end
	local hide = serverHint or Common.Pick(
		"You can also hide in the storeroom or the cooler. Shut the door with E.",
		"You can also hide in the storeroom or the cooler. Shut the door behind you.")
	local title = if chasing then "The Hollow Man is after you!" else "The Hollow Man is in the store!"
	return title, push, hide
end

local function updateMonster(st)
	local caught = st.Caught and st.Caught[myId]
	local kind = st.Monster
	if kind == nil and st.Chase then
		kind = "MrBag"
	end
	local active = st.Phase == "Night" and kind ~= nil and not caught
	if not active then
		monsterBox.Visible = false
		if monsterKey then
			setDoorHighlights(false)
		end
		monsterKey = nil
		return
	end
	local key = kind .. (if st.Chase then "!" else "")
	if key ~= monsterKey then
		monsterKey = key
		monsterBigUntil = os.clock() + 6
		setDoorHighlights(st.Chase == true and kind ~= "Smiler")
	end
	local battery = (st.Battery and st.Battery[myId]) or 100
	local title, main, hint = monsterTexts(kind, st.Chase == true, battery, st.MonsterHint)
	if kind == "Smiler" then
		monsterMain.Text = main
		monsterHint.Text = ""
	else
		monsterMain.Text = main
		monsterHint.Text = hint or ""
	end
	monsterTitle.Text = title
	monsterBox.Visible = true
end

-- Despues de unos segundos el aviso se achica: queda solo la linea de la linterna
RunService.Heartbeat:Connect(function()
	if monsterBox.Visible then
		local big = os.clock() < monsterBigUntil
		monsterTitle.Visible = big
		monsterHint.Visible = big and monsterHint.Text ~= ""
	end
end)

-- La barra de paciencia baja suave entre actualizaciones del servidor
RunService.RenderStepped:Connect(function(dt)
	if panel.Visible then
		local chasing = lastState and lastState.Chase
		if not chasing then
			local total = (lastState and lastState.Order and tonumber(lastState.Order.Time)) or Config.DecisionTime
			patienceTarget = math.max(0, patienceTarget - dt / total)
		end
		patienceShown = patienceShown + (patienceTarget - patienceShown) * math.min(1, dt * 8)
		patienceFill.Size = UDim2.new(math.clamp(patienceShown, 0, 1), 0, 1, 0)
		local p = patienceShown
		patienceFill.BackgroundColor3 = if p > 0.5 then Color3.fromRGB(120, 210, 120)
			elseif p > Config.ImpatientAt then Color3.fromRGB(235, 190, 80)
			else Color3.fromRGB(225, 85, 70)
	end
end)

---------------------------------------------------------------------
-- Pedido en el panel: productos con casilla marcada si ya se entregaron y donde encontrarlos
---------------------------------------------------------------------
local function updateOrder(st, customer)
	local order = st.Order
	local shown = 0
	if order and type(order.Items) == "table" then
		for i, id in ipairs(order.Items) do
			local r = orderRows[i]
			if not r then
				break
			end
			shown = i
			local name = (order.Names and order.Names[i]) or tostring(id)
			local delivered = order.Delivered and order.Delivered[id] == true
			local where = order.Locations and order.Locations[id]
			r.Row.Visible = true
			r.Name.Text = name
			r.Name.TextColor3 = if delivered then Color3.fromRGB(150, 230, 170) else WHITE
			r.Check.BackgroundColor3 = if delivered then Color3.fromRGB(46, 140, 80) else Color3.fromRGB(45, 48, 60)
			r.Mark.Text = if delivered then "✓" else ""
			if delivered then
				r.Where.Text = "Delivered"
				r.Where.TextColor3 = Color3.fromRGB(150, 230, 170)
			elseif where then
				r.Where.Text = string.format("Find it: %s", tostring(where))
				r.Where.TextColor3 = Color3.fromRGB(150, 230, 170)
			else
				r.Where.Text = "Not sold here"
				r.Where.TextColor3 = Color3.fromRGB(255, 170, 140)
			end
		end
	elseif customer and customer.Location then
		-- Sin lista del pedido: solo el lugar donde buscar
		shown = 1
		local r = orderRows[1]
		r.Row.Visible = true
		r.Name.Text = "Their order"
		r.Name.TextColor3 = WHITE
		r.Check.BackgroundColor3 = Color3.fromRGB(45, 48, 60)
		r.Mark.Text = ""
		r.Where.Text = string.format("Find it: %s", tostring(customer.Location))
		r.Where.TextColor3 = Color3.fromRGB(150, 230, 170)
	end
	for i = shown + 1, #orderRows do
		orderRows[i].Row.Visible = false
	end
end

task.spawn(function()
	while true do
		task.wait(0.5)
		-- La carta puede ocultar el aviso de cuenta regresiva
		briefingBox.Visible = lastState ~= nil and lastState.Phase == "Briefing" and not letter:IsOpen() and not intro:IsPlaying()
	end
end)

---------------------------------------------------------------------
-- Estado del juego que manda el servidor
---------------------------------------------------------------------
local lastPhase = nil
local shownLine = nil

Remotes.State.OnClientEvent:Connect(function(state)
	lastState = state
	updateMonster(state)
	clockLabel.Text = (state.Clock ~= "" and state.Clock) or "--:--"
	if state.Phase == "Lobby" then
		nightLabel.Text = "Lobby"
		local bank = state.Bank and state.Bank[myId]
		coinsLabel.Text = bank and ("Saved " .. bank) or "Coins 0"
	elseif state.Phase == "Briefing" then
		nightLabel.Text = "Before the shift"
		coinsLabel.Text = "Coins " .. (state.Coins or 0)
	else
		nightLabel.Text = string.format("Night %d/%d", math.max(state.Night or 1, 1), state.TotalNights or Config.TotalNights or 5)
		coinsLabel.Text = "Coins " .. (state.Coins or 0)
	end
	messageLabel.Text = state.Message or ""

	-- Lectura de reglas: primero la cinematica (solo la primera vez), luego la carta; se cierra cuando empieza la noche
	local briefing = state.Phase == "Briefing"
	if briefing and lastPhase ~= "Briefing" then
		if not flag("SeenIntro") and not intro:IsPlaying() then
			startIntro()
		else
			openBriefingLetter()
		end
	elseif not briefing and lastPhase == "Briefing" then
		if intro:IsPlaying() then
			intro:Stop()
		end
		letter:EndBriefing()
		if briefingLetter and letter:IsOpen() then
			letter:Close()
		end
		briefingLetter = false
	end
	lastPhase = state.Phase
	letter:Update(state)
	if briefing then
		local left = math.max(0, math.floor(tonumber(state.BriefingLeft) or 0))
		briefingTime.Text = string.format("Shift starts in %d:%02d", left // 60, left % 60)
	end

	local caught = state.Caught and state.Caught[myId] == true
	local inNight = state.Phase == "Night" and not caught
	local canBook = (state.Phase == "Night" or briefing) and not caught
	hud.Book = canBook
	hud.Match = inNight
	if not inNight then
		report:Stop()
	end

	local bookWasOpen = book:IsOpen()
	local bookOpen = state.BookHolder == myId and canBook
	hud.BookOpen = bookOpen
	if bookOpen ~= bookWasOpen then
		book:SetOpen(bookOpen)
		if bookOpen then
			Sounds.Play("PageFlip")
		end
	end
	book:Update(state)
	if state.BookHolderName and state.BookHolder ~= myId and canBook then
		holderPill.Text = string.format("%s has the tab book. Ask them to check it!", state.BookHolderName)
		holderPill.Visible = true
	else
		holderPill.Visible = false
	end

	-- Bateria y linterna
	local battery = (state.Battery and state.Battery[myId]) or 100
	local lightOn = state.Light and state.Light[myId] == true
	batteryFill.Size = UDim2.new(math.clamp(battery / 100, 0, 1), 0, 1, 0)
	batteryIconFill.Size = UDim2.new(math.clamp(battery / 100, 0, 1), -4, 1, -4)
	local low = battery <= 25
	local batteryColor = if low then Color3.fromRGB(225, 85, 70) else Color3.fromRGB(250, 220, 90)
	batteryFill.BackgroundColor3 = batteryColor
	batteryIconFill.BackgroundColor3 = batteryColor
	batteryPercent.Text = string.format("%d%%", battery)
	lightButton.BackgroundColor3 = if lightOn then Color3.fromRGB(200, 170, 60) else Color3.fromRGB(90, 90, 60)
	lightButton.Text = if battery <= 0 then "No battery" else "Flashlight (F)"
	reportButton.BackgroundColor3 = Color3.fromRGB(70, 80, 120)
	mobileInfo.LightOn, mobileInfo.Battery, mobileInfo.BookOpen = lightOn, battery, bookOpen
	refreshMobile()
	applyHud()

	-- Cliente en la ventanilla
	local customer = state.Customer
	if inNight and customer then
		-- Se compara con la frase del servidor, no con el texto del label (LocalizeController lo puede traducir)
		if not panel.Visible or shownLine ~= customer.Line then
			patienceShown = customer.Patience or 1
		end
		shownLine = customer.Line
		panel.Visible = true
		customerLine.Text = customer.Line or ""
		sellButton.Text = customer.SellText or "Sell"
		asideLabel.Text = if customer.Aside then string.format("\"%s\"", customer.Aside) else ""
		asideLabel.Visible = customer.Aside ~= nil
		patienceTarget = customer.Patience or 1
		updateOrder(state, customer)
	else
		panel.Visible = false
	end
	holdingLabel.Text = string.format("Holding: %s", state.Held and state.Held[myId] or "nothing")

	if not tutorialChecked and state.Phase == "Night" then
		tutorialChecked = true
		if state.Night == 1 and not flag("TutorialDone") then
			createTutorial()
		end
	end
	if tutorial then
		tutorial:Update(state)
	end
	updateSpectate()
end)
