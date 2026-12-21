-- UIController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UIController
-- Crea toda la interfaz por codigo: reloj, monedas, pedido en la ventanilla, cuaderno, reportes, linterna, avisos de monstruos,
-- cinematica de introduccion, tutorial, botones y espectador.
-- La carta, el cuaderno, el modo reporte, la cinematica, el tutorial y la columna de botones viven en la carpeta UI (ModuleScripts).
--
-- Zonas fijas (medidas en Common.Zones, nada se encima):
--   arriba al centro: HUD de una linea (hora, noche, monedas)
--   justo debajo: UN solo hueco de avisos. Los avisos cortos van en cola (uno a la vez, se desvanecen); si no hay ninguno,
--     el hueco muestra el aviso fijo mas importante (monstruo, cuenta regresiva, quien tiene el cuaderno).
--     El modo reporte ocupa ese mismo hueco mientras dura.
--   derecha: columna de botones (Libro, Reportar, Linterna, bateria) y a su izquierda la pila de ventajas y revivir (ShopController)
--   abajo al centro: pedido (o espectador / vida extra cuando te atrapan)
--   izquierda: tutorial (debajo del hueco de avisos); abajo a la izquierda queda libre para el joystick
-- Los textos se escriben siempre en ingles y se guardan en variables: LocalizeController los traduce en pantalla.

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

local report = nil -- se arma mas abajo (el hueco de avisos le cede el lugar)

---------------------------------------------------------------------
-- HUD de arriba: una sola linea con hora, noche y monedas
---------------------------------------------------------------------
local top = make("Frame", {
	Name = "Hud",
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.new(0, 300, 0, 24),
	Position = UDim2.new(0.5, 0, 0, 4),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.3,
	Visible = false, -- aparece con el primer estado (en el lobby tampoco se ve)
	ZIndex = 2,
}, gui)
corner(top, 8)

local function hudLabel(x, w, color, text)
	local l = label(top, {
		Size = UDim2.new(w, -4, 1, -4),
		Position = UDim2.new(x, 2, 0, 2),
		Text = text,
		Font = Enum.Font.GothamBold,
		TextColor3 = color,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 3,
	})
	Common.fit(l, 9, 18)
	return l
end
local clockLabel = hudLabel(0, 0.28, WHITE, "--:--")
local nightLabel = hudLabel(0.28, 0.42, Color3.fromRGB(170, 190, 255), "Lobby")
local coinsLabel = hudLabel(0.7, 0.3, Color3.fromRGB(255, 215, 90), "Coins 0")

---------------------------------------------------------------------
-- Hueco de avisos: cola de avisos cortos (uno a la vez) y avisos fijos
---------------------------------------------------------------------
local notice = {
	Active = nil, -- aviso corto en pantalla {Text, Until, Dur}
	Queue = {},   -- los que esperan (maximo 2: si llegan mas, se pierde el mas viejo)
	Persist = {} :: {[string]: any}, -- avisos fijos: Monster, Briefing, Holder (en ese orden de importancia)
	ShownKey = nil,
	Alpha = 0,
	Danger = false,
}

local slot = make("Frame", {
	Name = "NoticeSlot",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 32),
	Size = UDim2.new(0, 300, 0, 26),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 8,
}, gui)
corner(slot, 8)
local slotStroke = Common.stroke(slot, Color3.fromRGB(220, 70, 55), 2, 1)
local slotText = label(slot, {
	Size = UDim2.new(1, -16, 1, -6),
	Position = UDim2.new(0, 8, 0, 3),
	Font = Enum.Font.GothamMedium,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
	TextTransparency = 1,
	ZIndex = 9,
})
Common.fit(slotText, 9, 17)
local slotSub = label(slot, {
	Size = UDim2.new(1, -16, 0, 16),
	Position = UDim2.new(0, 8, 0, 20),
	Font = Enum.Font.GothamMedium,
	TextColor3 = Color3.fromRGB(235, 225, 205),
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
	TextTransparency = 1,
	Visible = false,
	ZIndex = 9,
})
Common.fit(slotSub, 9, 16)

-- Pinta un aviso en el hueco: una linea, dos lineas (con subtexto) o un texto largo que se parte en dos
local function renderSlot(item)
	local Z = Common.Z
	local size = Z.FontNotice
	local lineH = Z.SlotLine
	local maxW = Z.SlotMaxW
	local inner = maxW - 20
	maxSize(slotText, size)
	maxSize(slotSub, size - 1)
	slotText.Text = item.Text
	slotText.TextColor3 = if item.Danger then Color3.fromRGB(255, 226, 130) else WHITE
	slot.BackgroundColor3 = if item.Danger then Color3.fromRGB(34, 14, 14) else DARK
	if item.Sub then
		slotSub.Text = item.Sub
		slotSub.Visible = true
		slotText.Size = UDim2.new(1, -16, 0, lineH)
		slotText.Position = UDim2.new(0, 8, 0, 4)
		slotSub.Size = UDim2.new(1, -16, 0, lineH - 2)
		slotSub.Position = UDim2.new(0, 8, 0, 4 + lineH)
		local w1 = Common.measure(item.Text, size, slotText.Font, 2000).X
		local w2 = Common.measure(item.Sub, size - 1, slotSub.Font, 2000).X
		slot.Size = UDim2.new(0, math.clamp(math.max(w1, w2) + 28, 160, maxW), 0, lineH * 2 + 8)
	else
		slotSub.Visible = false
		local bounds = Common.measure(item.Text, size, slotText.Font, inner)
		local lines = math.clamp(math.floor(bounds.Y / (size * 1.15) + 0.5), 1, 2)
		slotText.Size = UDim2.new(1, -16, 0, lines * lineH)
		slotText.Position = UDim2.new(0, 8, 0, 4)
		slot.Size = UDim2.new(0, math.clamp(bounds.X + 28, 150, maxW), 0, lines * lineH + 8)
	end
	notice.Danger = item.Danger == true
end

-- Aviso corto (toast o mensaje del servidor). Un mensaje que empieza igual al que se ve lo reemplaza en su lugar
-- (por ejemplo la cuenta atras de la noche), asi la cola no se llena de repeticiones.
local function pushNotice(text)
	if type(text) ~= "string" or text == "" then
		return
	end
	local act = notice.Active
	if act and string.sub(act.Text, 1, 18) == string.sub(text, 1, 18) then
		act.Text = text
		act.Until = math.max(act.Until, os.clock() + 1.8)
		return
	end
	local queue = notice.Queue
	for _, q in ipairs(queue) do
		if q.Text == text then
			return
		end
	end
	if #queue >= 2 then
		table.remove(queue, 1)
	end
	table.insert(queue, {Text = text, Dur = math.clamp(1.8 + #text * 0.04, 2.4, 6)})
end
Remotes.Notify.OnClientEvent:Connect(pushNotice)

-- Monstruo: el aviso grande dura unos segundos y luego se alternan el consejo de la linterna y el de esconderse
local monsterInfo = nil -- {Title, Main, Hint}
local monsterBigUntil = 0
local function monsterItem()
	local info = monsterInfo
	if not info then
		return nil
	end
	local now = os.clock()
	if now < monsterBigUntil then
		return {Text = info.Title, Sub = info.Main, Danger = true}
	end
	local hint = info.Hint
	if hint and hint ~= "" and math.floor((now - monsterBigUntil) / 4) % 2 == 1 then
		return {Text = hint, Danger = true}
	end
	return {Text = info.Main, Danger = true}
end

local function persistentItem()
	return monsterItem() or notice.Persist.Briefing or notice.Persist.Holder
end

local function itemKey(item)
	return item.Text .. "|" .. (item.Sub or "") .. (if item.Danger then "!" else "")
end

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	local reportOn = report ~= nil and report:IsActive()
	local act = notice.Active
	if act then
		if reportOn then
			act.Until += dt -- el modo reporte tapa el hueco: el aviso espera
		elseif now >= act.Until then
			notice.Active = nil
			act = nil
		end
	end
	if not act and not reportOn and #notice.Queue > 0 then
		act = table.remove(notice.Queue, 1)
		act.Until = now + act.Dur
		notice.Active = act
	end
	local item = nil
	if not reportOn then
		item = act or persistentItem()
	end
	local target = 0
	if item then
		target = 1
		if act and item == act and now > act.Until - 0.3 then
			target = 0 -- se desvanece antes de irse
		end
		local key = itemKey(item)
		if key ~= notice.ShownKey then
			notice.ShownKey = key
			renderSlot(item)
		end
	end
	local speed = 7 * dt
	if notice.Alpha < target then
		notice.Alpha = math.min(target, notice.Alpha + speed)
	else
		notice.Alpha = math.max(target, notice.Alpha - speed)
	end
	local a = notice.Alpha
	slot.Visible = a > 0.01
	slot.BackgroundTransparency = 0.2 + (1 - a) * 0.8
	slotText.TextTransparency = 1 - a
	slotSub.TextTransparency = 1 - a
	slotStroke.Transparency = if notice.Danger then 0.15 + (1 - a) * 0.85 else 1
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

-- Pestana para plegar el pedido (queda una lengueta con la paciencia)
local orderTab = make("TextButton", {
	Name = "OrderTab",
	Size = UDim2.new(0, 96, 0, 20),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
	Text = "",
	AutoButtonColor = true,
	LayoutOrder = 1,
}, orderRoot)
corner(orderTab, 6)
local orderTabText = label(orderTab, {
	Size = UDim2.new(1, -8, 1, -5),
	Position = UDim2.new(0, 4, 0, 0),
	Font = Enum.Font.GothamBold,
	Text = "v Order",
	TextWrapped = false,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
})
Common.fit(orderTabText, 8, 14)
local tabBack = make("Frame", {
	Size = UDim2.new(1, -12, 0, 3),
	Position = UDim2.new(0, 6, 1, -5),
	BackgroundColor3 = Color3.fromRGB(45, 45, 55),
	BorderSizePixel = 0,
}, orderTab)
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
	Common.fit(mark, 6, 16)
	local name = label(row, {
		Size = UDim2.new(0.56, -26, 1, 0),
		Position = UDim2.new(0, 24, 0, 0),
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
	})
	Common.fit(name, 8, 16)
	local where = label(row, {
		Size = UDim2.new(0.44, -8, 1, 0),
		Position = UDim2.new(0.56, 0, 0, 0),
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(150, 230, 170),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
	})
	Common.fit(where, 8, 16)
	orderRows[i] = {Row = row, Check = check, Mark = mark, Name = name, Where = where}
end

local holdingLabel = label(info, {
	Size = UDim2.new(1, 0, 0, 16),
	TextColor3 = Color3.fromRGB(180, 200, 255),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = false,
	Text = "Holding: nothing",
	LayoutOrder = 9,
})
Common.fit(holdingLabel, 8, 15)

-- Deuda del vecino, una linea corta (el servidor la manda en state.Order.Owes)
local owesLabel = label(info, {
	Size = UDim2.new(1, 0, 0, 16),
	TextColor3 = Color3.fromRGB(255, 215, 120),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = false,
	Text = "",
	Visible = false,
	LayoutOrder = 10,
})
Common.fit(owesLabel, 8, 15)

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
Common.fit(sellButton, 10, 20)
Common.fit(shutterButton, 10, 20)

-- El tutorial necesita saber cuando se decide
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
	local pad = if Z.Compact then 6 else 8
	local bar = if Z.Compact then 5 else 7
	local rows = shownRows * (Z.OrderRow + 2)
	local left = bar + 2 + rows + (Z.FontSmall + 4) + (if owesLabel.Visible then Z.FontSmall + 6 else 0)
	local h = math.max(left, Z.OrderBtnH) + pad * 2
	panel.Size = UDim2.new(1, 0, 0, h)
end

local function iHaveBook()
	return lastState ~= nil and lastState.BookHolder == myId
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

-- Botones de la columna derecha
local mobile = nil
local mobileInfo = {Battery = 100}
local function refreshMobile()
	if mobile then
		mobileInfo.ReportActive = report ~= nil and report:IsActive()
		mobile:SetState(mobileInfo)
	end
end

---------------------------------------------------------------------
-- Modo reporte: R (o el boton) y luego clic o toque sobre lo que cambio. La barra ocupa el hueco de avisos.
---------------------------------------------------------------------
report = Report.new(gui, {
	Remotes = Remotes,
	Sounds = Sounds,
	OnStart = function()
		if iHaveBook() then
			Remotes.Book:FireServer(false)
		end
		refreshMobile()
	end,
	OnStop = refreshMobile,
	OnMiss = function()
		pushNotice("Nothing there. Aim at something in the store.")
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
-- Cuenta regresiva de la lectura de reglas (aviso fijo en el hueco de avisos)
---------------------------------------------------------------------
local briefingTimeText = "Shift starts in 0:00"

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

-- El tutorial se crea al empezar la noche 1 (para entonces ya llego la marca TutorialDone del servidor)
local tutorialChecked = false
local function createTutorial()
	tutorial = Tutorial.new(gui, {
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

local hud = {Book = false, Match = false, BookOpen = false}  -- lo que toca mostrar segun el estado del juego

local function applyHud()
	-- La columna se esconde con el cuaderno abierto (el cuaderno ocupa casi toda la pantalla)
	mobile:SetVisible((hud.Book or hud.Match) and not hud.BookOpen, {Book = hud.Book, Report = hud.Match, Light = hud.Match, Rules = hud.Book})
end

---------------------------------------------------------------------
-- Sustos: The Hollow Man entra (todos) o te atrapa (solo a ti). Suaves: un parpadeo oscuro y un vistazo de menos de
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

local EYE = MrBagModel.EyeLocal or Vector3.new(0.08, 8.0, -1.7)  -- si The Hollow Man es un avatar, se usa rig.Eye

-- The Smiler: su propia cara (el modelo se arma sin deformar articulaciones: aqui no hay fisica)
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

local caughtBy = nil -- quien te atrapo ("Smiler" o el otro), para el mensaje del espectador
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
		local smilerRig = if who == "Smiler" then getScareSmiler() else nil
		local rig, focus, dist0, dist1, hs
		if smilerRig then
			if scareRig and scareRig.Model then
				scareRig.Model.Parent = nil
			end
			smilerRig.Model.Parent = scareView
			local head = smilerRig.HeadPart
			hs = if head then math.max(head.Size.Y, 1) else 1.4
			focus = (smilerRig.Mouth or ((smilerRig.Eye or Vector3.new(0, 8.4, -0.6)) - Vector3.new(0, 0.5, 0))) + Vector3.new(0, hs * 0.1, 0)
			dist0, dist1 = hs * 5.5, hs * 4.2
			rig = smilerRig
		else
			rig = getScareBag()
			if smilerScareRig then
				smilerScareRig.Model.Parent = nil
			end
			rig.Model.Parent = scareView
			EYE = rig.Eye or EYE
			focus = EYE + Vector3.new(0, -0.1, 0)
			dist0, dist1 = 8, 6.4
		end
		scare.BackgroundTransparency = 0.2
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
			else
				MrBagModel.Pose(rig, CFrame.new(), {Time = e * 2, Agitation = 0.3, Tilt = 0, LookAt = camPos, Lit = false})
			end
		end)
		task.wait(0.42) -- vistazo breve: en total menos de 0.6 s
		conn:Disconnect()
	else
		-- The Hollow Man entro: un parpadeo oscuro rapido y el crujido de las bolsas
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
			pushNotice("You were caught. Take a breath. The night will end soon.")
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
Common.fit(spectateLabel, 9, 17)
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
	spectate.Visible = caught == true
	if not caught then
		caughtBy = nil
		return
	end
	local others = aliveOthers()
	local cam = workspace.CurrentCamera
	local who = if caughtBy == "Smiler" then "The Smiler" else "The Hollow Man"
	if #others == 0 then
		spectateLabel.Text = who .. " got you. Waiting for the night to end..."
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
-- Monstruos: aviso al llegar y recordatorio despues (en el hueco de avisos). The Hollow Man: linterna o esconderse.
---------------------------------------------------------------------
local doorHighlights = {}
local monsterKey = nil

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
		monsterInfo = nil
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
		hint = nil
	end
	monsterInfo = {Title = title, Main = main, Hint = hint}
end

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
			notice.Persist.Briefing = {Text = briefingTimeText, Sub = "or as soon as everyone presses I'M READY"}
		else
			notice.Persist.Briefing = nil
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

	slot.Position = UDim2.new(0.5, 0, 0, Z.SlotY)
	notice.ShownKey = nil -- se vuelve a medir con el tamano nuevo

	-- Pedido: ancho de la zona, filas y botones segun el modo
	local pad = if Z.Compact then 6 else 8
	orderRoot.Position = UDim2.new(0.5, 0, 1, -Z.Bottom)
	orderRoot.Size = UDim2.new(0, Z.OrderW, 0, 0)
	orderTab.Size = UDim2.new(0, if Z.Compact then 90 else 112, 0, if Z.Compact then 20 else 24)
	panelPad.PaddingTop, panelPad.PaddingBottom = UDim.new(0, pad), UDim.new(0, pad)
	panelPad.PaddingLeft, panelPad.PaddingRight = UDim.new(0, pad + 2), UDim.new(0, pad + 2)
	local btnArea = Z.OrderBtnW * 2 + 6
	info.Size = UDim2.new(1, -(btnArea + 8), 1, 0)
	decisionRow.Size = UDim2.new(0, btnArea, 0, Z.OrderBtnH)
	patienceBack.Size = UDim2.new(1, 0, 0, if Z.Compact then 5 else 7)
	local check = if Z.Compact then 12 else 18
	for _, r in ipairs(orderRows) do
		r.Row.Size = UDim2.new(1, 0, 0, Z.OrderRow)
		r.Check.Size = UDim2.new(0, check, 0, check)
		r.Check.Position = UDim2.new(0, 4, 0.5, -check // 2)
		r.Name.Position = UDim2.new(0, check + 12, 0, 0)
		r.Name.Size = UDim2.new(0.56, -(check + 12), 1, 0)
		maxSize(r.Name, Z.FontRow)
		maxSize(r.Where, Z.FontRow)
	end
	holdingLabel.Size = UDim2.new(1, 0, 0, Z.FontSmall + 4)
	owesLabel.Size = UDim2.new(1, 0, 0, Z.FontSmall + 4)
	maxSize(owesLabel, Z.FontSmall + 1)
	maxSize(holdingLabel, Z.FontSmall + 1)
	shutterButton.Text = if Z.Compact then "Shutter" else "Close the shutter"
	maxSize(sellButton, Z.FontButton)
	maxSize(shutterButton, Z.FontButton)
	sizeOrderPanel()

	-- Espectador (mismo lugar que el pedido, nunca coinciden)
	spectate.Size = UDim2.new(0, Z.SpecW, 0, Z.SpecH)
	spectate.Position = UDim2.new(0.5, 0, 1, -Z.Bottom)
	local sb = Z.SpecH - 8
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
UserInputService:GetPropertyChangedSignal("KeyboardEnabled"):Connect(layout)
UserInputService.LastInputTypeChanged:Connect(function(t)
	if t == Enum.UserInputType.Touch or t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.MouseMovement then
		layout()
	end
end)
layout()
applyCollapse()

---------------------------------------------------------------------
-- Estado del juego que manda el servidor
---------------------------------------------------------------------
local lastPhase = nil
local shownLine = nil
local lastMessage = nil

Remotes.State.OnClientEvent:Connect(function(state)
	lastState = state
	updateMonster(state)
	clockLabel.Text = (state.Clock ~= "" and state.Clock) or "--:--"
	-- Solo en la partida se ve el HUD (en el lobby no estorba a la recompensa diaria ni a la tienda)
	top.Visible = state.Phase ~= "Lobby"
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
	-- El mensaje del servidor entra a la cola de avisos cuando cambia
	if state.Message ~= lastMessage then
		lastMessage = state.Message
		pushNotice(state.Message)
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
		notice.Persist.Holder = {Text = string.format("%s has the tab book. Ask them to check it!", state.BookHolderName)}
	else
		notice.Persist.Holder = nil
	end

	-- Bateria y linterna
	local battery = (state.Battery and state.Battery[myId]) or 100
	local lightOn = state.Light and state.Light[myId] == true
	mobileInfo.LightOn, mobileInfo.Battery, mobileInfo.BookOpen = lightOn, battery, bookOpen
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
