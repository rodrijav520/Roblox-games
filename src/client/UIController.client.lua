-- UIController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UIController
-- Crea toda la interfaz por codigo: HUD, pedido en la ventanilla, cuaderno, reportes, linterna, monstruos, tareas,
-- resumen de la noche, cinematicas, tutorial, botones y espectador.
-- La carta, el cuaderno, el reporte, las cinematicas, el tutorial, los botones, las tareas y el recibo viven en la
-- carpeta UI (ModuleScripts).
--
-- Zonas fijas (medidas en Common.Zones, nada se encima y el centro queda libre):
--   arriba al centro: HUD delgado (hora, noche, monedas)
--   justo debajo: UNA sola voz (UI/Notice): peligro > objetivo > aviso, maximo 2 lineas. Nada mas pone texto flotante.
--   arriba a la izquierda: tareas (contador plegable)
--   arriba a la derecha: columna de botones (Libro, Reportar, Linterna) y a su izquierda la camara y revivir
--   abajo al centro: pedido (o espectador / vida extra cuando te atrapan)
--   abajo a la izquierda (joystick) y abajo a la derecha (salto) quedan libres
-- Los textos se escriben siempre en ingles y se guardan en variables: LocalizeController los traduce en pantalla.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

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
local Notice = require(UI:WaitForChild("Notice"))
local Chores = require(UI:WaitForChild("Chores"))
local Recap = require(UI:WaitForChild("Recap"))
local Ending = require(UI:WaitForChild("Ending"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local myId = tostring(player.UserId)

local DARK = Common.DARK
local WHITE = Common.WHITE
local make, corner, label, button = Common.make, Common.corner, Common.label, Common.button

local screen = Instance.new("ScreenGui")
screen.Name = "GameUI"
screen.ResetOnSpawn = false
Common.SafeGui(screen) -- respeta la barra de Roblox y las muescas del celular
screen.Parent = playerGui

-- Todo vive dentro de "gui", un marco que lleva la escala segun el tamano de la pantalla
local gui = make("Frame", {
	Name = "Root",
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 1, 0),
}, screen)
local uiScale = make("UIScale", {Scale = 1}, gui)

local lastState = nil

-- Cambia el tamano maximo de un texto con TextScaled
local function maxSize(obj, size)
	local c = obj:FindFirstChildOfClass("UITextSizeConstraint")
	if c then
		c.MaxTextSize = size
	end
end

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

-- Se arman mas abajo (la voz unica y los botones preguntan por ellos)
local report, book, letter, recap, intro, ending = nil, nil, nil, nil, nil, nil

local function cinematicPlaying()
	return (intro ~= nil and intro:IsPlaying()) or (ending ~= nil and ending:IsPlaying())
end

---------------------------------------------------------------------
-- HUD de arriba: una sola linea delgada con hora, noche y monedas
---------------------------------------------------------------------
local top = make("Frame", {
	Name = "Hud",
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.new(0, 270, 0, 22),
	Position = UDim2.new(0.5, 0, 0, 2),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.35,
	Visible = false, -- aparece con el primer estado (en el lobby tampoco se ve)
	ZIndex = 2,
}, gui)
corner(top, 11)

local function hudLabel(x, w, color, text)
	local l = label(top, {
		Size = UDim2.new(w, -4, 1, 0),
		Position = UDim2.new(x, 2, 0, 0),
		Text = text,
		Font = Enum.Font.GothamBold,
		TextColor3 = color,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 3,
	})
	Common.fit(l, 12, 18)
	return l
end
local clockLabel = hudLabel(0.02, 0.3, WHITE, "--:--")
local nightLabel = hudLabel(0.33, 0.39, Color3.fromRGB(170, 190, 255), "Lobby")
local coinsLabel = hudLabel(0.79, 0.19, Color3.fromRGB(255, 215, 90), "0")
coinsLabel.TextXAlignment = Enum.TextXAlignment.Left
local coinIcon = Common.icon(top, "coin", 13)
coinIcon.AnchorPoint = Vector2.new(1, 0.5)
coinIcon.Position = UDim2.new(0.79, 0, 0.5, 0)

---------------------------------------------------------------------
-- La voz unica: todo mensaje flotante del juego pasa por aqui
---------------------------------------------------------------------
local notice = Notice.new(gui, {
	Seen = function(topic)
		return flag("Seen" .. topic)
	end,
	MarkSeen = function(topic)
		setPref("Seen" .. topic, true)
	end,
	Blocked = function()
		-- El voto de modo del lobby (ModeSelect) ocupa el mismo lugar: mientras esta abierto, la voz espera
		local vote = playerGui:FindFirstChild("ModeSelect")
		if vote and vote:IsA("ScreenGui") and vote.Enabled then
			return true
		end
		if player:GetAttribute("OfferOpen") == true then
			return true
		end
		return cinematicPlaying() or (letter ~= nil and letter:IsOpen()) or (book ~= nil and book:IsOpen())
			or (recap ~= nil and recap:IsOpen())
	end,
})
Remotes.Notify.OnClientEvent:Connect(function(text)
	notice:Push(text)
end)

---------------------------------------------------------------------
-- Pedido en la ventanilla (abajo al centro): productos con casilla y donde encontrarlos, lo que llevas,
-- paciencia y los dos botones. No repite lo que dice el vecino (eso va en su globo).
---------------------------------------------------------------------
local orderRoot = make("Frame", {
	Name = "OrderArea",
	AnchorPoint = Vector2.new(0.5, 1),
	Size = UDim2.new(0, 480, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Position = UDim2.new(0.5, 0, 1, -12),
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
make("UIListLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	Padding = UDim.new(0, 3),
}, orderRoot)

local orderHeader = make("Frame", {
	Name = "Header",
	Size = UDim2.new(1, 0, 0, 30),
	BackgroundTransparency = 1,
	LayoutOrder = 1,
}, orderRoot)

-- Pestana para plegar el pedido (queda una lengueta con la paciencia). El area de toque es mas alta que el dibujo.
local orderTab = make("TextButton", {
	Name = "OrderTab",
	Size = UDim2.new(0, 96, 0, 30),
	BackgroundTransparency = 1,
	Text = "",
}, orderHeader)
local tabPill = make("Frame", {
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 0, 1, 0),
	Size = UDim2.new(1, 0, 0, 22),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
	BorderSizePixel = 0,
}, orderTab)
corner(tabPill, 6)
-- Quien esta en la ventanilla: su nombre, al lado de la lengueta. Tocarlo abre su pagina del cuaderno.
local nameTag = make("TextButton", {
	Name = "CustomerName",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.fromScale(1, 1),
	Size = UDim2.new(0, 220, 1, 0),
	BackgroundTransparency = 1,
	Text = "",
}, orderHeader)
local namePill = make("Frame", {
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.fromScale(1, 1),
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Common.PAPER,
	BorderSizePixel = 0,
}, nameTag)
corner(namePill, 5)
Common.stroke(namePill, Color3.fromRGB(96, 66, 36), 1.5, 0.2)
make("UIGradient", {Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(224, 212, 186))}, namePill)
local nameText = label(namePill, {
	Size = UDim2.new(1, -40, 1, 0),
	Position = UDim2.new(0, 10, 0, 0),
	FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold),
	TextColor3 = Common.INK,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = false,
})
Common.fit(nameText, 12, 19)
nameText.TextTruncate = Enum.TextTruncate.AtEnd
local nameIcon = Common.icon(namePill, "book", 18, Color3.fromRGB(110, 74, 40))
nameIcon.AnchorPoint = Vector2.new(1, 0.5)
nameIcon.Position = UDim2.new(1, -8, 0.5, 0)

local orderTabText = label(tabPill, {
	Size = UDim2.new(1, -8, 1, -5),
	Position = UDim2.new(0, 4, 0, 0),
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	Text = "v Order",
	TextWrapped = false,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
})
local tabBack = make("Frame", {
	Size = UDim2.new(1, -12, 0, 3),
	Position = UDim2.new(0, 6, 1, -5),
	BackgroundColor3 = Color3.fromRGB(45, 45, 55),
	BorderSizePixel = 0,
}, tabPill)
corner(tabBack, 2)
local tabFill = make("Frame", {Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(120, 210, 120), BorderSizePixel = 0}, tabBack)
corner(tabFill, 2)

local panel = make("Frame", {
	Name = "CustomerPanel",
	Size = UDim2.new(1, 0, 0, 70),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.15,
	LayoutOrder = 2,
}, orderRoot)
corner(panel, 10)
local panelPad = make("UIPadding", {PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, panel)

-- Izquierda: paciencia (franja fina), productos y lo que llevas
local info = make("Frame", {Name = "Info", Size = UDim2.new(1, -170, 1, 0), BackgroundTransparency = 1}, panel)
make("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2)}, info)

local patienceBack = make("Frame", {
	Size = UDim2.new(1, 0, 0, 5),
	BackgroundColor3 = Color3.fromRGB(45, 45, 55),
	BorderSizePixel = 0,
	LayoutOrder = 1,
}, info)
corner(patienceBack, 3)
local patienceFill = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(120, 210, 120),
	BorderSizePixel = 0,
}, patienceBack)
corner(patienceFill, 3)
local patienceTarget, patienceShown = 1, 1

-- Lista del pedido (1 o 2 productos). Cada fila: casilla, nombre y donde encontrarlo.
local orderRows = {}
for i = 1, 3 do
	local row = make("Frame", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundColor3 = Color3.fromRGB(34, 38, 50),
		BackgroundTransparency = 0.2,
		Visible = false,
		LayoutOrder = 1 + i,
	}, info)
	corner(row, 5)
	local check = make("Frame", {
		Size = UDim2.new(0, 12, 0, 12),
		Position = UDim2.new(0, 4, 0.5, -6),
		BackgroundColor3 = Color3.fromRGB(45, 48, 60),
		BorderSizePixel = 0,
	}, row)
	corner(check, 3)
	Common.stroke(check, Color3.fromRGB(190, 190, 200), 1.5, 0.2)
	local mark = label(check, {
		Size = UDim2.new(1, 0, 1, 0),
		Font = Enum.Font.GothamBold,
		Text = "",
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
	Common.fit(mark, 12, 16)
	local name = label(row, {
		Size = UDim2.new(0.56, -26, 1, 0),
		Position = UDim2.new(0, 24, 0, 0),
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
	})
	Common.fit(name, 12, 16)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local where = label(row, {
		Size = UDim2.new(0.44, -8, 1, 0),
		Position = UDim2.new(0.56, 0, 0, 0),
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(150, 230, 170),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
	})
	Common.fit(where, 12, 16)
	where.TextTruncate = Enum.TextTruncate.AtEnd
	orderRows[i] = {Row = row, Check = check, Mark = mark, Name = name, Where = where}
end

-- Ultima linea: lo que llevas a la izquierda, lo que debe el vecino (state.Order.Owes) a la derecha
local subRow = make("Frame", {Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, LayoutOrder = 9}, info)
local holdingLabel = label(subRow, {
	Size = UDim2.new(0.62, -4, 1, 0),
	TextColor3 = Color3.fromRGB(180, 200, 255),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = false,
	Text = "Holding: nothing",
})
Common.fit(holdingLabel, 12, 15)
holdingLabel.TextTruncate = Enum.TextTruncate.AtEnd
local owesLabel = label(subRow, {
	Size = UDim2.new(0.38, 0, 1, 0),
	Position = UDim2.new(0.62, 0, 0, 0),
	TextColor3 = Color3.fromRGB(255, 215, 120),
	TextXAlignment = Enum.TextXAlignment.Right,
	TextWrapped = false,
	Text = "",
	Visible = false,
})
Common.fit(owesLabel, 12, 15)

-- Derecha: Vender y Cerrar la cortina, lado a lado
local decisionRow = make("Frame", {
	Name = "Decision",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, 0, 0.5, 0),
	Size = UDim2.new(0, 160, 0, 40),
	BackgroundTransparency = 1,
}, panel)
local sellButton = button(decisionRow, "Sell", Color3.fromRGB(46, 140, 80), {
	Size = UDim2.new(0.5, -3, 1, 0),
})
local shutterButton = button(decisionRow, "Close the shutter", Color3.fromRGB(170, 50, 45), {
	Size = UDim2.new(0.5, -3, 1, 0),
	Position = UDim2.new(0.5, 3, 0, 0),
})
Common.fit(sellButton, 12, 20)
Common.fit(shutterButton, 12, 20)

local orderCollapsed = false
local shownRows = 0
local function applyCollapse()
	panel.Visible = not orderCollapsed
	orderTabText.Text = if orderCollapsed then "^ Order" else "v Order"
	tabBack.Visible = orderCollapsed
end
orderTab.Activated:Connect(function()
	orderCollapsed = not orderCollapsed
	applyCollapse()
end)

-- Alto del panel segun cuantos productos hay (nunca pasa de lo que cabe en la zona)
local function sizeOrderPanel()
	local Z = Common.Z
	local pad = if Z.Compact then 5 else 8
	local bar = if Z.Compact then 4 else 7
	local rows = shownRows * (Z.OrderRow + 2)
	local left = bar + 2 + rows + (Z.FontSmall + 4)
	panel.Size = UDim2.new(1, 0, 0, math.max(left, Z.OrderBtnH) + pad * 2)
end

---------------------------------------------------------------------
-- Cuaderno de cuentas: todos pueden abrirlo a la vez (el servidor lo anota en state.BookOpen)
---------------------------------------------------------------------
local RULES = (Config.Notes and Config.Notes[1]) or {Title = "NIGHT SHIFT RULES", Text = ""}

-- Explicacion de la linterna segun como funciona de verdad (Config.Flashlight)
local function flashlightHelp()
	local f = Config.Flashlight or {}
	local start = Common.Pick("Press F to turn it on.", "Tap the LIGHT button to turn it on.")
	return string.format(
		"FLASHLIGHT\n%s Hold it on %s to push him back. It reaches about %d steps in front of you.\nThe battery lasts %d seconds of light. It only drains while the light is on, and it refills every night.\nSave it for when you need it: %s hears the click.",
		start, Config.MonsterName("MrBag"), f.Range or 22, f.Battery or 14, Config.MonsterName("Listener"))
end

local function controlsHelp()
	return Common.Pick(
		"CONTROLS\nQ opens the tab book. R starts a report. F turns the flashlight on or off. E grabs products and opens doors.",
		"CONTROLS\nUse the BOOK, REPORT and LIGHT buttons on the right side of the screen. Tap the prompts on the screen to grab products and use doors.")
end

-- Reglas de la noche (modo infinito), arriba de las de siempre
local function tonightRules()
	local rules = lastState and lastState.Rules
	if type(rules) ~= "table" or #rules == 0 then
		return ""
	end
	local lines = {"TONIGHT'S RULES"}
	for _, rule in ipairs(rules) do
		table.insert(lines, tostring(rule.Name))
		table.insert(lines, tostring(rule.Desc))
	end
	return table.concat(lines, "\n") .. "\n\n"
end

local function fullRules()
	return tonightRules() .. RULES.Text .. "\n\n" .. flashlightHelp() .. "\n\n" .. controlsHelp()
end

local mobile = nil
local mobileInfo = {Battery = 100}
local function refreshMobile()
	if mobile then
		mobileInfo.ReportActive = report ~= nil and report:IsActive()
		mobileInfo.BookOpen = book ~= nil and book:IsOpen()
		mobile:SetState(mobileInfo)
	end
end

local hud = {Book = false, Match = false}  -- lo que toca mostrar segun el estado del juego

local function applyHud()
	if not mobile then
		return
	end
	-- La columna se esconde con el cuaderno abierto (el cuaderno ocupa casi toda la pantalla)
	local bookOpen = book ~= nil and book:IsOpen()
	mobile:SetVisible((hud.Book or hud.Match) and not bookOpen, {Book = hud.Book, Report = hud.Match, Light = hud.Match, Rules = hud.Book})
end

local bookClosedAt = -10 -- para que el estado viejo del servidor no lo vuelva a abrir al cerrarlo
local function closeBook()
	bookClosedAt = os.clock()
	book:SetOpen(false)
	Remotes.Book:FireServer(false)
	refreshMobile()
	applyHud()
end

book = Book.new(gui, {
	Config = Config,
	CharacterBuilder = CharacterBuilder,
	PortraitSource = PortraitSource,
	Sounds = Sounds,
	myId = myId,
	RulesText = fullRules(),
	OnClose = closeBook,
})

---------------------------------------------------------------------
-- Modo reporte: R (o el boton) y luego clic o toque sobre lo que cambio. La instruccion sale por la voz unica.
---------------------------------------------------------------------
local tutorial = nil
report = Report.new(gui, {
	Notice = notice,
	Remotes = Remotes,
	Sounds = Sounds,
	OnStart = function()
		if book:IsOpen() then
			closeBook()
		end
		refreshMobile()
	end,
	OnStop = refreshMobile,
	OnMiss = function()
		notice:Push("Nothing there. Aim at something in the store.")
	end,
	OnSubmit = function()
		if tutorial then
			tutorial:Event("Reported")
		end
	end,
})

-- El tutorial necesita saber cuando se decide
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

---------------------------------------------------------------------
-- Carta de Ms. Alice: reglas al empezar (con "I'm ready") y notas que se leen en el mostrador
---------------------------------------------------------------------
letter = Letter.new(gui, {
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

local function openNote(title, text)
	local isRules = title == RULES.Title
	local briefing = lastState ~= nil and lastState.Phase == "Briefing" and isRules
	letter:Open(title, text, {Briefing = briefing, Extra = if isRules then flashlightHelp() else nil})
	if briefing and lastState then
		letter:Update(lastState)
	end
end

-- Una nota que llega durante una cinematica o con el recibo abierto espera a que se cierren
local pendingNote = nil
local function openPendingNote()
	local note = pendingNote
	pendingNote = nil
	if note then
		openNote(note.Title, note.Text)
	end
end

Remotes.Note.OnClientEvent:Connect(function(title, text)
	if cinematicPlaying() or (recap and recap:IsOpen()) then
		pendingNote = {Title = title, Text = text}
	else
		openNote(title, text)
	end
end)

recap = Recap.new(gui, {myId = myId, OnClose = openPendingNote})
local chores = Chores.new(gui)

---------------------------------------------------------------------
-- Cuenta regresiva de la lectura de reglas (aviso fijo en el hueco de avisos)
---------------------------------------------------------------------
local briefingTimeText = "Shift starts in 0:00"

---------------------------------------------------------------------
-- Cinematicas (introduccion y final) y tutorial
---------------------------------------------------------------------
intro = Intro.new({Sounds = Sounds})
ending = Ending.new({Sounds = Sounds, CharacterBuilder = CharacterBuilder, Config = Config})

local function startIntro()
	screen.Enabled = false -- sin reloj ni botones encima de la cinematica
	intro:Play(function()
		setPref("SeenIntro", true)
		screen.Enabled = true
		if lastState and lastState.Phase == "Briefing" then
			openBriefingLetter()
		end
	end)
end

local function startEnding(info)
	screen.Enabled = false
	report:Stop()
	letter:Close()
	recap:Hide()
	ending:Play(info, function()
		screen.Enabled = true
		if lastState and lastState.Phase == "Won" then
			recap:Show(lastState, "Won")
		else
			openPendingNote()
		end
	end)
end

-- El tutorial se crea al empezar la noche 1 (para entonces ya llego la marca TutorialDone del servidor)
local tutorialChecked = false
local function createTutorial()
	tutorial = Tutorial.new({
		Notice = notice,
		Config = Config,
		myId = myId,
		Book = book,
		Targets = {
			Book = function() return mobile.Book end,
			Report = function() return mobile.Report end,
			Light = function() return mobile.Light end,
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
	if cinematicPlaying() or (recap:IsOpen()) then
		return
	end
	if book:IsOpen() then
		closeBook()
	elseif bookPhase() then
		report:Stop()
		if letter:IsOpen() then
			letter:Close()
		end
		bookClosedAt = -10
		Remotes.Book:FireServer(true)
	end
end
nameTag.Activated:Connect(function()
	-- Con el cuaderno cerrado: lo abre ya en la pagina de quien esta en la ventanilla
	local customer = lastState and lastState.Customer
	if customer and not book:IsOpen() then
		book:SetTab("Neighbors")
		book:SelectByName(tostring(customer.Name))
		toggleBook()
	end
end)
local function canReport()
	local st = lastState
	return st ~= nil and st.Phase == "Night" and not (st.Caught and st.Caught[myId])
end
local function toggleReport()
	if cinematicPlaying() or recap:IsOpen() then
		return
	end
	if report:IsActive() then
		report:Stop()
	elseif canReport() then
		report:Start()
	end
end
-- En celular, el joystick y el salto se esconden mientras hay algo a pantalla completa (se dibujaban encima)
local GuiService = game:GetService("GuiService")
local touchHidden = false
game:GetService("RunService").Heartbeat:Connect(function()
	local hide = cinematicPlaying() or (book ~= nil and book:IsOpen()) or (letter ~= nil and letter:IsOpen()) or (recap ~= nil and recap:IsOpen())
	hide = hide == true
	if hide ~= touchHidden then
		touchHidden = hide
		GuiService.TouchControlsEnabled = not hide
	end
end)
local function toggleLight()
	if cinematicPlaying() then
		return
	end
	Remotes.Flashlight:FireServer("toggle")
end

mobile = Mobile.new(gui, {OnBook = toggleBook, OnReport = toggleReport, OnLight = toggleLight, OnRules = openRules})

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
-- Sustos: un monstruo entra (todos) o te atrapa (solo a ti). Suaves: un parpadeo oscuro y un vistazo de menos de
-- 0.6 s, sin sacudida ni estatica y con el sonido bajo; despues un mensaje tranquilo. Sin sangre.
---------------------------------------------------------------------
local scare = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(5, 5, 8),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 50,
}, gui)
-- Primer plano del monstruo, un poco lejos y translucido
local scareView = make("ViewportFrame", {
	Size = UDim2.new(1, 0, 1, 0),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	BackgroundTransparency = 1,
	Ambient = Color3.fromRGB(90, 86, 82),
	LightColor = Color3.fromRGB(240, 225, 210),
	LightDirection = Vector3.new(0.15, 0.7, 0.45),
	Visible = false,
	ZIndex = 51,
}, scare)
local scareCam = make("Camera", {FieldOfView = 46}, scareView)
scareView.CurrentCamera = scareCam

local scareRig = nil
local function getScareBag()
	if not scareRig then
		local model, rig = MrBagModel.Build(13)
		model.Parent = scareView
		scareRig = rig
	end
	return scareRig
end

local EYE = MrBagModel.EyeLocal or Vector3.new(0.08, 8.0, -1.7)  -- si Tall Tomas es un avatar, se usa rig.Eye

-- Peekaboo Pete: su propia cara (el modelo se arma sin deformar articulaciones: aqui no hay fisica)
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

-- Creaky Carla: su avatar, si el orquestador ya lo puso en Assets (si no, solo el parpadeo oscuro)
local listenerModel = nil
local function getScareListener()
	if not listenerModel then
		local assets = ReplicatedStorage:FindFirstChild("Assets")
		local asset = assets and assets:FindFirstChild("Listener")
		if asset and asset:IsA("Model") then
			listenerModel = asset:Clone()
		end
	end
	return listenerModel
end

local caughtBy = nil -- quien te atrapo ("MrBag" | "Smiler" | "Listener"), para el mensaje del espectador
local scareToken = 0
Remotes.Scare.OnClientEvent:Connect(function(kind, who)
	scareToken = scareToken + 1
	local myToken = scareToken
	scare.Visible = true
	if kind == "caught" then
		caughtBy = who
		scareView.Visible = false
		scare.BackgroundColor3 = Color3.fromRGB(4, 4, 6)
		scare.BackgroundTransparency = 0
		Sounds.Play("Stinger", nil, {Volume = 0.3, Duration = 1.5})
		task.wait(0.1) -- parpadeo oscuro
		if scareToken ~= myToken then
			return
		end
		for _, child in ipairs(scareView:GetChildren()) do
			if child:IsA("Model") then
				child.Parent = nil
			end
		end
		local smilerRig = if who == "Smiler" then getScareSmiler() else nil
		local rig, focus, dist0, dist1, hs, still
		if who == "Listener" then
			still = getScareListener()
			local head = still and still:FindFirstChild("Head", true)
			if head and head:IsA("BasePart") then
				still.Parent = scareView
				focus = head.Position
				dist0, dist1 = 7, 5.5
			else
				still = nil
			end
		elseif smilerRig then
			smilerRig.Model.Parent = scareView
			local head = smilerRig.HeadPart
			hs = if head then math.max(head.Size.Y, 1) else 1.4
			focus = (smilerRig.Mouth or ((smilerRig.Eye or Vector3.new(0, 8.4, -0.6)) - Vector3.new(0, 0.5, 0))) + Vector3.new(0, hs * 0.1, 0)
			dist0, dist1 = hs * 5.5, hs * 4.2
			rig = smilerRig
		else
			rig = getScareBag()
			rig.Model.Parent = scareView
			EYE = rig.Eye or EYE
			focus = EYE + Vector3.new(0, -0.1, 0)
			dist0, dist1 = 8, 6.4
		end
		scare.BackgroundTransparency = 0.2
		if focus then
			scareView.ImageTransparency = 0.2
			scareView.Visible = true
			local started = os.clock()
			local conn
			conn = RunService.RenderStepped:Connect(function()
				local e = os.clock() - started
				local a = math.clamp(e / 0.45, 0, 1)
				local camPos = focus + Vector3.new(0, 0, -(dist0 + (dist1 - dist0) * a))
				scareCam.CFrame = CFrame.lookAt(camPos, focus)
				if smilerRig then
					SmilerModel.Pose(smilerRig, CFrame.new(), {Time = e * 2, Frozen = true, Stare = true, LookAt = camPos + Vector3.new(0, 0, -2), Tilt = 0, Shake = 0})
				elseif rig then
					MrBagModel.Pose(rig, CFrame.new(), {Time = e * 2, Agitation = 0.3, Tilt = 0, LookAt = camPos, Lit = false})
				end
			end)
			task.wait(0.42) -- vistazo breve: en total menos de 0.6 s
			conn:Disconnect()
		else
			task.wait(0.3)
		end
	else
		-- Un monstruo entro: un parpadeo oscuro rapido y el crujido de las bolsas
		scare.BackgroundColor3 = Color3.fromRGB(5, 5, 8)
		scareView.Visible = false
		scare.BackgroundTransparency = 0.25
		Sounds.Play("BagRustle", nil, {Volume = 0.5})
		task.wait(0.3)
	end
	if scareToken ~= myToken then
		return
	end
	TweenService:Create(scare, TweenInfo.new(0.4), {BackgroundTransparency = 1}):Play()
	TweenService:Create(scareView, TweenInfo.new(0.3), {ImageTransparency = 1}):Play()
	task.wait(0.4)
	if scareToken == myToken then
		scare.Visible = false
		scareView.Visible = false
		if kind == "caught" then
			notice:Push("You were caught. Take a breath. The night will end soon.")
		end
	end
end)

---------------------------------------------------------------------
-- Espectador: si te atrapan, miras a los demas hasta el final de la noche (abajo al centro, donde iba el pedido)
---------------------------------------------------------------------
local spectate = make("Frame", {
	Name = "Spectate",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -6),
	Size = UDim2.new(0, 360, 0, 40),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
	Visible = false,
}, gui)
corner(spectate, 10)
local spectateLabel = label(spectate, {Size = UDim2.new(1, -90, 1, -8), Position = UDim2.new(0, 45, 0, 4), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center})
Common.fit(spectateLabel, 12, 17)
local specPrev = button(spectate, "<", Color3.fromRGB(70, 80, 120), {Size = UDim2.new(0, 34, 0, 32), Position = UDim2.new(0, 5, 0.5, -16), TextSize = 18})
local specNext = button(spectate, ">", Color3.fromRGB(70, 80, 120), {Size = UDim2.new(0, 34, 0, 32), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -5, 0.5, -16), TextSize = 18})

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
	spectate.Visible = caught == true and player:GetAttribute("OfferOpen") ~= true
	if not caught then
		caughtBy = nil
		return
	end
	local others = aliveOthers()
	local cam = workspace.CurrentCamera
	local who = Config.MonsterName(caughtBy or "MrBag")
	if #others == 0 then
		spectateLabel.Text = who .. " got you. Waiting for the night to end..."
		-- Sin companeros en pie: se mira al monstruo, o la caja registradora (el propio personaje esta fuera del mapa)
		local focus = nil
		for _, m in ipairs(workspace:GetChildren()) do
			if m:GetAttribute("MonsterRun") == true then
				focus = m:FindFirstChild("Head") or m.PrimaryPart
			end
		end
		local store = workspace:FindFirstChild("Store")
		local register = store and store:FindFirstChild("Register")
		focus = focus or (register and register:FindFirstChildWhichIsA("BasePart", true))
		if focus and cam then
			cam.CameraSubject = focus
		end
		return
	end
	specIndex = ((specIndex - 1) % #others) + 1
	local target = others[specIndex]
	spectateLabel.Text = string.format("%s got you. Watching %s", who, target.DisplayName)
	local hum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
	if hum and cam then
		cam.CameraSubject = hum
	end
end
player:GetAttributeChangedSignal("OfferOpen"):Connect(updateSpectate)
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
	if cam and not cinematicPlaying() then
		cam.CameraSubject = hum
	end
end)

---------------------------------------------------------------------
-- Monstruos: peligro en la voz unica (la primera vez se explica; despues queda la version corta). Contra Tall Tomas,
-- ademas, se marcan las puertas donde esconderse cuando persigue.
---------------------------------------------------------------------
local doorHighlights = {}
local doorsOn = false

local function setDoorHighlights(on)
	if on == doorsOn then
		return
	end
	doorsOn = on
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

-- Lo que falta para que se vaya: segundos de silencio (Carla) o cuanta luz le has dado (Tomas). nil = nada que contar
local function monsterProgress(kind)
	for _, model in ipairs(CollectionService:GetTagged("Monster")) do
		if model:GetAttribute("Kind") == kind and model:GetAttribute("MonsterRun") then
			if kind == "Listener" then
				local left = model:GetAttribute("QuietLeft")
				return left and string.format("%d s", left) or nil
			elseif kind == "MrBag" then
				local light = model:GetAttribute("LightExposure") or 0
				return if light > 0.03 then string.format("%d%%", math.floor(light * 100 + 0.5)) else nil
			end
		end
	end
	return nil
end

local function monsterItem(kind, chasing, batteryLeft, serverHint)
	local name = Config.MonsterName(kind)
	local data = Config.Monsters[kind]
	local title = string.format("%s is inside!", name)
	local short
	if kind == "Smiler" then
		short = string.format("%s: don't look away. Fix the fuse box.", name)
	elseif kind == "Listener" then
		short = string.format("%s: stand still and she leaves.", name)
	else
		if chasing then
			title = string.format("%s is after you!", name)
		end
		short = if batteryLeft <= 0
			then string.format("%s: no light left. Hide!", name)
			else string.format("%s: light on him until he runs, or hide.", name)
	end
	return {Priority = "danger", Topic = kind, Text = title, Sub = serverHint or (data and data.Hint), Short = short, Chip = monsterProgress(kind)}
end

local monsterNow = nil -- argumentos del aviso en pantalla, para refrescar la cuenta entre estados del servidor
local function updateMonster(st)
	local caught = st.Caught and st.Caught[myId]
	local kind = st.Monster
	if kind == nil and st.Chase then
		kind = "MrBag"
	end
	if st.Phase ~= "Night" or kind == nil or caught then
		monsterNow = nil
		notice:Set("Monster", nil)
		setDoorHighlights(false)
		return
	end
	local battery = (st.Battery and st.Battery[myId]) or 100
	monsterNow = {kind, st.Chase == true, battery, st.MonsterHint}
	notice:Set("Monster", monsterItem(table.unpack(monsterNow, 1, 4)))
	setDoorHighlights(st.Chase == true and kind == "MrBag")
end

task.spawn(function()
	while true do
		task.wait(0.2)
		if monsterNow then
			notice:Set("Monster", monsterItem(table.unpack(monsterNow, 1, 4)))
		end
	end
end)

---------------------------------------------------------------------
-- Objetivo: otros scripts dejan en el jugador ObjectiveText (ingles) y ObjectiveDist (studs)
---------------------------------------------------------------------
local function updateObjective()
	local text = player:GetAttribute("ObjectiveText")
	local st = lastState
	if type(text) ~= "string" or text == "" or not st or st.Phase ~= "Night" or (st.Caught and st.Caught[myId]) then
		notice:Set("Objective", nil)
		return
	end
	local dist = tonumber(player:GetAttribute("ObjectiveDist"))
	notice:Set("Objective", {
		Priority = "goal",
		Rank = 10,
		Text = text,
		Chip = if dist then string.format("%d m", math.floor(dist + 0.5)) else nil,
	})
end
player:GetAttributeChangedSignal("ObjectiveText"):Connect(updateObjective)
player:GetAttributeChangedSignal("ObjectiveDist"):Connect(updateObjective)

-- La barra de paciencia baja suave entre actualizaciones del servidor
RunService.RenderStepped:Connect(function(dt)
	if orderRoot.Visible then
		local chasing = lastState and lastState.Chase
		if not chasing then
			local total = (lastState and lastState.Order and tonumber(lastState.Order.Time)) or Config.DecisionTime
			patienceTarget = math.max(0, patienceTarget - dt / total)
		end
		patienceShown = patienceShown + (patienceTarget - patienceShown) * math.min(1, dt * 8)
		local p = patienceShown
		local color = if p > 0.5 then Color3.fromRGB(120, 210, 120)
			elseif p > Config.ImpatientAt then Color3.fromRGB(235, 190, 80)
			else Color3.fromRGB(225, 85, 70)
		local size = UDim2.new(math.clamp(p, 0, 1), 0, 1, 0)
		patienceFill.Size = size
		patienceFill.BackgroundColor3 = color
		tabFill.Size = size
		tabFill.BackgroundColor3 = color
	end
end)

---------------------------------------------------------------------
-- Pedido en el panel: productos con casilla marcada si ya se entregaron y donde encontrarlos
---------------------------------------------------------------------
local function whereText(where)
	-- En celular solo el lugar (el espacio es poco); en PC con la frase de siempre
	if Common.Z.Compact then
		return tostring(where)
	end
	return string.format("Find it: %s", tostring(where))
end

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
				r.Where.Text = whereText(where)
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
		r.Where.Text = whereText(customer.Location)
		r.Where.TextColor3 = Color3.fromRGB(150, 230, 170)
	end
	for i = shown + 1, #orderRows do
		orderRows[i].Row.Visible = false
	end
	shownRows = shown
	local owes = order and tonumber(order.Owes)
	if owes then
		owesLabel.Text = if owes > 0 then string.format("Owes: $%d", owes) else "Owes nothing"
		owesLabel.Visible = true
	else
		owesLabel.Visible = false
	end
	sizeOrderPanel()
end

task.spawn(function()
	while true do
		task.wait(0.5)
		-- La cuenta regresiva solo se ve cuando no hay carta ni cinematica encima
		if lastState ~= nil and lastState.Phase == "Briefing" and not letter:IsOpen() and not intro:IsPlaying() then
			notice:Set("Briefing", {Id = "Briefing", Priority = "goal", Rank = 20, Icon = "info", Text = briefingTimeText, Sub = "or as soon as everyone presses I'M READY"})
		else
			notice:Set("Briefing", nil)
		end
	end
end)

---------------------------------------------------------------------
-- Escala y acomodo segun la pantalla (celular o PC): todo sale de Common.Zones
---------------------------------------------------------------------
local function applyZones(Z)
	top.Size = UDim2.new(0, Z.HudW, 0, Z.HudH)
	top.Position = UDim2.new(0.5, 0, 0, Z.HudY)
	for _, l in ipairs({clockLabel, nightLabel, coinsLabel}) do
		maxSize(l, Z.FontHud)
	end

	-- Pedido: ancho de la zona, filas y botones segun el modo
	local pad = if Z.Compact then 5 else 8
	orderRoot.Position = UDim2.new(0.5, 0, 1, -Z.Bottom)
	orderRoot.Size = UDim2.new(0, Z.OrderW, 0, 0)
	local headH = if Z.Compact then 36 else 34
	local tabW = if Z.Compact then 84 else 112
	orderHeader.Size = UDim2.new(1, 0, 0, headH)
	orderTab.Size = UDim2.new(0, tabW, 1, 0)
	nameTag.Size = UDim2.new(0, math.min(Z.OrderW - tabW - 8, if Z.Compact then 210 else 270), 1, 0)
	namePill.Size = UDim2.new(1, 0, 0, if Z.Compact then 26 else 32)
	maxSize(nameText, if Z.Compact then 15 else 19)
	panelPad.PaddingTop, panelPad.PaddingBottom = UDim.new(0, pad), UDim.new(0, pad)
	panelPad.PaddingLeft, panelPad.PaddingRight = UDim.new(0, pad + 2), UDim.new(0, pad + 2)
	local btnArea = Z.OrderBtnW * 2 + 6
	info.Size = UDim2.new(1, -(btnArea + 8), 1, 0)
	decisionRow.Size = UDim2.new(0, btnArea, 0, Z.OrderBtnH)
	patienceBack.Size = UDim2.new(1, 0, 0, if Z.Compact then 4 else 7)
	local check = if Z.Compact then 12 else 18
	for _, r in ipairs(orderRows) do
		r.Row.Size = UDim2.new(1, 0, 0, Z.OrderRow)
		r.Check.Size = UDim2.new(0, check, 0, check)
		r.Check.Position = UDim2.new(0, 4, 0.5, -check // 2)
		-- En celular el lugar es una sola palabra: el nombre se lleva mas ancho
		local split = if Z.Compact then 0.62 else 0.56
		r.Name.Position = UDim2.new(0, check + 12, 0, 0)
		r.Name.Size = UDim2.new(split, -(check + 12), 1, 0)
		r.Where.Position = UDim2.new(split, 0, 0, 0)
		r.Where.Size = UDim2.new(1 - split, -6, 1, 0)
		maxSize(r.Name, Z.FontRow)
		maxSize(r.Where, Z.FontRow)
	end
	subRow.Size = UDim2.new(1, 0, 0, Z.FontSmall + 4)
	maxSize(owesLabel, Z.FontSmall + 1)
	maxSize(holdingLabel, Z.FontSmall + 1)
	shutterButton.Text = if Z.Compact then "Shutter" else "Close the shutter"
	maxSize(sellButton, Z.FontButton)
	maxSize(shutterButton, Z.FontButton)
	sizeOrderPanel()

	-- Espectador (mismo lugar que el pedido, nunca coinciden)
	spectate.Size = UDim2.new(0, Z.SpecW, 0, Z.SpecH)
	spectate.Position = UDim2.new(0.5, 0, 1, -Z.Bottom)
	local sb = Z.SpecH - 2
	specPrev.Size = UDim2.new(0, sb + 2, 0, sb)
	specPrev.Position = UDim2.new(0, 4, 0.5, -sb // 2)
	specNext.Size = UDim2.new(0, sb + 2, 0, sb)
	specNext.Position = UDim2.new(1, -4, 0.5, -sb // 2)
	spectateLabel.Size = UDim2.new(1, -(sb * 2 + 24), 1, -6)
	spectateLabel.Position = UDim2.new(0, sb + 12, 0, 3)
	maxSize(spectateLabel, Z.FontBody)

	book:SetRulesText(fullRules())
end

local function layout()
	local vp = screen.AbsoluteSize
	if vp.X < 10 or vp.Y < 10 then
		return
	end
	local Z = Common.Zones(vp)
	uiScale.Scale = Z.Scale
	gui.Size = UDim2.new(1 / Z.Scale, 0, 1 / Z.Scale, 0)
	Common.SetZones(Z) -- los modulos (columna, reporte, cuaderno, carta, tutorial, tiendas) se acomodan solos
	applyZones(Z)
	applyHud()
end

screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
Common.OnInputKindChanged(layout)
layout()
applyCollapse()

---------------------------------------------------------------------
-- Estado del juego que manda el servidor
---------------------------------------------------------------------
local lastPhase = nil
local lastNight = nil
local shownLine = nil
local lastMessage = nil

local function nightText(state)
	if state.Phase == "Briefing" or state.Phase == "Arriving" then
		return "Before the shift"
	end
	local night = math.max(state.Night or 1, 1)
	local total = state.TotalNights or Config.TotalNights or 5
	if state.GameMode == "Endless" or total <= 0 then
		return string.format("Night %d", night)
	end
	return string.format("Night %d/%d", night, total)
end

-- El resumen de la noche sale al cambiar de fase
local function onPhaseChanged(state)
	local phase = state.Phase
	if phase == "Night" or phase == "Briefing" or phase == "Arriving" then
		recap:Hide()
		ending:Stop()
	elseif phase == "Lobby" then
		if recap.Kind == "Night" then
			recap:Hide()
		end
	elseif phase == "Intermission" or phase == "Lost" then
		task.delay(1.2, function()
			if lastState and lastState.Phase == phase then
				report:Stop()
				recap:Show(lastState, if phase == "Lost" then "Lost" else "Night")
			end
		end)
	elseif phase == "Won" then
		if state.Ending == nil or state.Ending.Won ~= false then
			startEnding(state.Ending)
		else
			recap:Show(state, "Won")
		end
	end
end

Remotes.State.OnClientEvent:Connect(function(state)
	lastState = state
	local phaseChanged = state.Phase ~= lastPhase
	if phaseChanged then
		onPhaseChanged(state)
	end
	if state.Phase == "Intermission" or state.Phase == "Lost" or state.Phase == "Won" then
		recap:Update(state)
	end

	clockLabel.Text = (state.Clock ~= "" and state.Clock) or "--:--"
	-- Solo en la partida se ve el HUD (en el lobby no estorba a la recompensa diaria ni a la tienda)
	top.Visible = state.Phase ~= "Lobby"
	nightLabel.Text = nightText(state)
	coinsLabel.Text = tostring((state.CoinsBy and state.CoinsBy[myId]) or state.Coins or 0)

	-- El mensaje del servidor entra a la voz unica cuando cambia (entre noches lo muestra el recibo)
	if state.Message ~= lastMessage then
		lastMessage = state.Message
		if not recap:IsOpen() then
			notice:Push(state.Message)
		end
	end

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
		briefingTimeText = string.format("Shift starts in %d:%02d", left // 60, left % 60)
	end

	local arriving = state.Phase == "Arriving" and state.Arriving or nil
	notice:Set("Arriving", arriving and {
		Priority = "goal",
		Rank = 20,
		Icon = "info",
		Text = "Waiting for your group",
		Chip = string.format("%d/%d", arriving.Here or 0, arriving.Expected or 0),
	} or nil)

	local caught = state.Caught and state.Caught[myId] == true
	local inNight = state.Phase == "Night" and not caught
	local canBook = (state.Phase == "Night" or briefing) and not caught
	hud.Book = canBook
	hud.Match = inNight
	if not inNight then
		report:Stop()
	end

	-- Reglas de la noche (modo infinito): se anuncian una vez y quedan en la pestana de reglas del cuaderno
	if state.Phase == "Night" and state.Night ~= lastNight then
		lastNight = state.Night
		book:SetRulesText(fullRules())
		for _, rule in ipairs(state.Rules or {}) do
			notice:Push(string.format("Tonight: %s", tostring(rule.Name)), {Sub = rule.Desc, Icon = "goal", Duration = 5})
		end
	elseif state.Phase ~= "Night" and state.Phase ~= "Intermission" then
		lastNight = nil
	end

	local bookOpen = state.BookOpen ~= nil and state.BookOpen[myId] == true and canBook
		and os.clock() - bookClosedAt > 1
	if bookOpen ~= book:IsOpen() then
		book:SetOpen(bookOpen)
		if bookOpen then
			Sounds.Play("PageFlip")
		end
	end
	book:Update(state)

	updateMonster(state)
	updateObjective()
	book:SetAlert(notice:DangerText())

	local choresOn = inNight and not bookOpen
	chores:Update(state.Chores, choresOn)
	if choresOn and state.Chores and #state.Chores > 0 then
		notice:Push("Shop tasks", {Sub = "Walk up and hold the button. Each one pays coins.", Topic = "Chores", Short = false, Icon = "task"})
	end

	-- Bateria y linterna
	mobileInfo.LightOn = state.Light and state.Light[myId] == true
	mobileInfo.Battery = (state.Battery and state.Battery[myId]) or 100
	refreshMobile()
	applyHud()

	-- Cliente en la ventanilla
	local customer = state.Customer
	if inNight and customer then
		-- Se compara con la frase del servidor, no con el texto del label (LocalizeController lo puede traducir)
		if not orderRoot.Visible or shownLine ~= customer.Line then
			patienceShown = customer.Patience or 1
			orderCollapsed = false -- cada vecino nuevo abre el pedido
			applyCollapse()
		end
		if tutorial and orderCollapsed then
			orderCollapsed = false
			applyCollapse()
		end
		shownLine = customer.Line
		nameText.Text = tostring(customer.Name or "")
		orderRoot.Visible = true
		sellButton.Text = customer.SellText or "Sell"
		patienceTarget = customer.Patience or 1
		updateOrder(state, customer)
	else
		orderRoot.Visible = false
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
