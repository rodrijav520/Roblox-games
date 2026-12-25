-- UIController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UIController
-- Crea toda la interfaz por codigo: HUD, pedido en la ventanilla, cuaderno, reportes, linterna, monstruos, tareas,
-- resumen de la noche, cinematicas, tutorial, botones y espectador.
-- La carta, el cuaderno, el reporte, las cinematicas, el tutorial, los botones, las tareas y el recibo viven en la
-- carpeta UI (ModuleScripts).
--
-- Zonas fijas (medidas en Common.Zones, nada se encima y el centro queda libre):
--   en la linea de los botones de Roblox: HUD (hora, noche, monedas); si no cabe, baja a la primera fila
--   arriba al centro: UNA sola voz (UI/Notice): peligro > objetivo > aviso, maximo 2 lineas. Nada mas pone texto flotante.
--   arriba a la izquierda: tareas (contador plegable)
--   arriba a la derecha: columna de botones (Libro, Reportar, Linterna) y a su izquierda la camara y revivir
--   abajo al centro: pedido (o espectador / vida extra cuando te atrapan)
-- En celular (modo compacto): HUD en una linea, botones solo con icono, y el pedido es una cinta (UI/Ribbon) que se abre
-- completa junto a la ventanilla o al tocarla. En una persecucion se esconden la cinta y las tareas.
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
local BookArt = require(Shared:WaitForChild("BookArt"))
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
local Ribbon = require(UI:WaitForChild("Ribbon"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local myId = tostring(player.UserId)

local make, corner, label = Common.make, Common.corner, Common.label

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
-- HUD de arriba: una placa con hora, noche y monedas, separadas por filetes. Vive en su propio ScreenGui, en el
-- espacio libre a la derecha de los botones de Roblox; si ahi no cabe, vuelve a la primera fila de la pantalla.
---------------------------------------------------------------------
local topScreen = Instance.new("ScreenGui")
topScreen.Name = "GameHud"
topScreen.ResetOnSpawn = false
topScreen.DisplayOrder = -1 -- la carta, el cuaderno y el recibo lo tapan
topScreen.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
topScreen.Parent = playerGui
-- En las cinematicas se apaga "screen": este tambien
screen:GetPropertyChangedSignal("Enabled"):Connect(function()
	topScreen.Enabled = screen.Enabled
end)

local top = make("Frame", {
	Name = "Hud",
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.new(0, 288, 0, 40),
	Position = UDim2.new(0.5, 0, 0, 2),
	Visible = false, -- aparece con el primer estado (en el lobby tampoco se ve)
	ZIndex = 2,
}, gui)
-- Piezas y acomodo de la placa
local hudBar = {Pips = {}, Cells = {}, Rules = {}, X = {0, 0.375, 0.72, 1}, PhoneX = {0, 0.39, 0.7, 1}}
hudBar.Stroke = Common.plate(top)
hudBar.Root = make("Frame", {Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1)}, topScreen)
hudBar.Scale = make("UIScale", {Scale = 1}, hudBar.Root)
for i = 1, 3 do
	hudBar.Cells[i] = make("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(hudBar.X[i], 0),
		Size = UDim2.fromScale(hudBar.X[i + 1] - hudBar.X[i], 1),
		ZIndex = 3,
	}, top)
	if i > 1 then
		hudBar.Rules[i] = make("Frame", {
			Name = "Rule",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(hudBar.X[i], 0.5),
			Size = UDim2.new(0, 1, 0.6, 0),
			BackgroundColor3 = Common.BRASS,
			BackgroundTransparency = 0.45,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, top)
	end
end
local function hudLabel(cell, color, text)
	local l = label(hudBar.Cells[cell], {
		Size = UDim2.new(1, -12, 1, 0),
		Position = UDim2.new(0, 6, 0, 0),
		Text = text,
		FontFace = Common.SERIF,
		TextColor3 = color,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 4,
	})
	return Common.fit(l, 12, 17)
end
local clockLabel = hudLabel(1, Common.CREAM, "--:--")
local nightLabel = hudLabel(2, Common.CREAM, "Lobby")
nightLabel.TextWrapped = true -- "Before the shift" va en dos lineas
local coinsLabel = hudLabel(3, Common.BRASS_LIVE, "0")
hudBar.ClockIcon = Common.icon(hudBar.Cells[1], "clock", 20, Common.BRASS)
hudBar.CoinIcon = Common.icon(hudBar.Cells[3], "coin", 20)
for _, icon in ipairs({hudBar.ClockIcon, hudBar.CoinIcon}) do
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 8, 0.5, 0)
end

-- Muescas de la noche (modo rapido): pasadas en laton, la de hoy encendida, las que faltan apagadas
hudBar.PipRow = make("Frame", {
	Name = "Nights",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -8),
	Size = UDim2.new(1, -12, 0, 5),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 4,
}, hudBar.Cells[2])
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 3),
}, hudBar.PipRow)
for i = 1, math.max(1, Config.TotalNights or 5) do
	local pip = make("Frame", {Size = UDim2.fromOffset(12, 5), BorderSizePixel = 0, LayoutOrder = i, ZIndex = 4}, hudBar.PipRow)
	corner(pip, 2)
	hudBar.Pips[i] = pip
end

-- night = nil: sin muescas (modo infinito o antes del turno)
function hudBar.SetNight(night)
	if hudBar.Night == night and hudBar.Drawn then
		return
	end
	hudBar.Night, hudBar.Drawn = night, true
	hudBar.PipRow.Visible = night ~= nil
	-- Celular: la noche son solo los puntitos, centrados (el texto sale cuando no hay puntitos)
	local phone = Common.Z.Compact
	nightLabel.Visible = not (phone and night ~= nil)
	nightLabel.Size = if night and not phone then UDim2.new(1, -12, 1, -16) else UDim2.new(1, -12, 1, 0)
	nightLabel.Position = UDim2.new(0, 6, 0, if night and not phone then 3 else 0)
	hudBar.PipRow.AnchorPoint = Vector2.new(0.5, if phone then 0.5 else 1)
	hudBar.PipRow.Position = if phone then UDim2.fromScale(0.5, 0.5) else UDim2.new(0.5, 0, 1, -8)
	hudBar.PipRow.Size = if phone then UDim2.new(1, -4, 0, 7) else UDim2.new(1, -12, 0, 5)
	for i, pip in ipairs(hudBar.Pips) do
		pip.BackgroundColor3 = if night and i < night then Common.BRASS
			elseif i == night then Common.BRASS_LIVE
			else Common.PLATE_LOW
	end
end
hudBar.SetNight(nil)

-- Cabe junto a los botones de Roblox? (AbsoluteSize puede llegar en cero al inicio: entonces no)
function hudBar.Fits(scale)
	local area = topScreen.AbsoluteSize / scale
	return area.X >= Common.HUD_MIN_W + 8 and area.Y >= 30
end

function hudBar.Place(Z)
	local s = Z.Scale
	local w, h = Z.HudW, Z.HudH
	if Common.HudInTopbar then
		local area = topScreen.AbsoluteSize
		if area.X / s < w + 8 then
			w = math.min(w, Common.HUD_MIN_W)
		end
		h = math.clamp(math.floor(area.Y / s) - 4, 26, if Z.Compact then h else h + 2)
		hudBar.Scale.Scale = s
		hudBar.Root.Size = UDim2.fromScale(1 / s, 1 / s)
		-- Al centro de la pantalla mientras no toque los botones de Roblox
		local half = w * s / 2
		local left = topScreen.AbsolutePosition.X
		local lo, hi = left + half + 4, left + area.X - half - 4
		local center = math.clamp(screen.AbsolutePosition.X + screen.AbsoluteSize.X / 2, lo, math.max(lo, hi))
		top.Position = UDim2.new(0, (center - left) / s, 0.5, -h // 2)
		top.Parent = hudBar.Root
	else
		w = math.min(w, Z.W - 2 * Z.Margin)
		top.Position = UDim2.new(0.5, 0, 0, Z.HudY)
		top.Parent = gui
	end
	top.Size = UDim2.fromOffset(w, h)
	-- Angosto: se quita el reloj dibujado y la hora usa todo su espacio
	local roomy = w >= 280
	local phone = Z.Compact
	local icon = if phone then 14 else 22
	-- Celular: una linea casi sin caja; el texto lleva contorno para leerse sobre cualquier fondo
	local cuts = if phone then hudBar.PhoneX else hudBar.X
	for i, cell in ipairs(hudBar.Cells) do
		cell.Position = UDim2.fromScale(cuts[i], 0)
		cell.Size = UDim2.fromScale(cuts[i + 1] - cuts[i], 1)
		if hudBar.Rules[i] then
			hudBar.Rules[i].Position = UDim2.fromScale(cuts[i], 0.5)
			hudBar.Rules[i].Visible = not phone
		end
	end
	top.BackgroundTransparency = if phone then 0.6 else Common.PLATE_ALPHA
	hudBar.Stroke.Transparency = if phone then 1 else Common.BRASS_ALPHA
	for _, l in ipairs({clockLabel, nightLabel, coinsLabel}) do
		l.TextStrokeTransparency = if phone then 0.4 else 1
		local limit = l:FindFirstChildOfClass("UITextSizeConstraint")
		if limit then
			limit.MinTextSize = if phone then 13 else 12
		end
	end
	hudBar.CoinIcon.Position = UDim2.new(0, if phone then 4 else 8, 0.5, 0)
	hudBar.ClockIcon.Visible = roomy
	hudBar.ClockIcon.Size = UDim2.fromOffset(icon, icon)
	hudBar.CoinIcon.Size = UDim2.fromOffset(icon, icon)
	local inset = icon + (if phone then 8 else 12)
	clockLabel.Position = UDim2.fromOffset(if roomy then inset else 4, 0)
	clockLabel.Size = UDim2.new(1, -(if roomy then inset + 4 else 8), 1, 0)
	coinsLabel.Position = UDim2.fromOffset(inset, 0)
	coinsLabel.Size = UDim2.new(1, -(inset + 4), 1, 0)
	maxSize(clockLabel, Z.FontHud)
	maxSize(coinsLabel, Z.FontHud)
	maxSize(nightLabel, Z.FontHud - 2)
	for _, pip in ipairs(hudBar.Pips) do
		pip.Size = if phone then UDim2.fromOffset(7, 7) else UDim2.fromOffset(if not roomy then 10 else 18, 5)
		local round = pip:FindFirstChildOfClass("UICorner")
		if round then
			round.CornerRadius = UDim.new(0, if phone then 4 else 2)
		end
	end
	hudBar.Drawn = false -- la noche se redibuja segun el modo
	hudBar.SetNight(hudBar.Night)
end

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
-- Pedido en la ventanilla (abajo al centro), como comanda de papel: pestana con el nombre, paciencia, productos con
-- foto, casilla y donde encontrarlos, lo que llevas y lo que debe, y los dos botones. No repite lo que dice el vecino.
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
}, orderRoot)

local orderHeader = make("Frame", {
	Name = "Header",
	Size = UDim2.new(1, 0, 0, 32),
	BackgroundTransparency = 1,
	LayoutOrder = 1,
}, orderRoot)

-- Quien esta en la ventanilla: su nombre en la pestana de la comanda. Tocarlo abre su pagina del cuaderno.
-- El area de toque (44) sube un poco mas que el dibujo.
local nameTag = make("TextButton", {
	Name = "CustomerName",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.fromScale(0, 1),
	Size = UDim2.new(0, 170, 0, 44),
	BackgroundTransparency = 1,
	Text = "",
}, orderHeader)
local namePill = make("Frame", {
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 0, 1, 5), -- se mete debajo del papel
	Size = UDim2.new(1, 0, 0, 34),
}, nameTag)
Common.ticket(namePill, Color3.fromRGB(222, 204, 160))
local nameText = label(namePill, {
	Size = UDim2.new(1, -42, 1, -5),
	Position = UDim2.new(0, 10, 0, 0),
	FontFace = Common.SERIF,
	TextColor3 = Common.INK,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = false,
})
Common.fit(nameText, 12, 19)
nameText.TextTruncate = Enum.TextTruncate.AtEnd
do
	local nameIcon = Common.icon(namePill, "book", 20, Color3.fromRGB(110, 74, 40))
	nameIcon.AnchorPoint = Vector2.new(1, 0.5)
	nameIcon.Position = UDim2.new(1, -8, 0.5, -3)
end

-- Paciencia: barra ancha con marcas. Queda a la vista aunque se pliegue el pedido.
local patience = make("Frame", {
	Name = "Patience",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 176, 1, -4),
	Size = UDim2.new(1, -226, 0, 24),
}, orderHeader)
Common.plate(patience)
do
	local icon = Common.icon(patience, "clock", 16, Common.CREAM)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 6, 0.5, 0)
end
local patienceBack = make("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 28, 0.5, 0),
	Size = UDim2.new(1, -36, 0, 10),
	BackgroundColor3 = Common.PLATE_LOW,
	BorderSizePixel = 0,
}, patience)
corner(patienceBack, 3)
local PATIENCE_COLORS = {Calm = Color3.fromRGB(122, 178, 116), Low = Color3.fromRGB(232, 164, 62), Out = Color3.fromRGB(222, 88, 68)}
local patienceFill = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = PATIENCE_COLORS.Calm,
	BorderSizePixel = 0,
}, patienceBack)
corner(patienceFill, 3)
for i = 1, 3 do
	make("Frame", {
		Name = "Mark",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(i / 4, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = Common.PLATE,
		BorderSizePixel = 0,
	}, patienceBack)
end
local patienceTarget, patienceShown = 1, 1

-- Plegar y desplegar la comanda
local orderTab = make("TextButton", {
	Name = "OrderTab",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.fromScale(1, 1),
	Size = UDim2.new(0, 44, 0, 44),
	BackgroundTransparency = 1,
	Text = "",
}, orderHeader)
local tabPlate = make("Frame", {
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, 0, 1, -4),
	Size = UDim2.fromOffset(38, 24),
}, orderTab)
Common.plate(tabPlate)
local tabIcon = Common.icon(tabPlate, "down", 16, Common.CREAM)
tabIcon.AnchorPoint = Vector2.new(0.5, 0.5)
tabIcon.Position = UDim2.fromScale(0.5, 0.5)

local panel = make("Frame", {
	Name = "CustomerPanel",
	Size = UDim2.new(1, 0, 0, 70),
	LayoutOrder = 2,
}, orderRoot)
Common.ticket(panel)

-- Izquierda: productos y, bajo una linea, lo que llevas y lo que debe
local info = make("Frame", {Name = "Info", Size = UDim2.new(1, -170, 1, -12), Position = UDim2.fromOffset(8, 6), BackgroundTransparency = 1}, panel)
local tiles = make("Frame", {Name = "Items", Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1}, info)

-- Lista del pedido (1 o 2 productos, lado a lado): foto con casilla, nombre y donde encontrarlo
local orderRows = {}
for i = 1, 3 do
	local row = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
	}, tiles)
	local photo = make("Frame", {
		Name = "Photo",
		Size = UDim2.fromOffset(38, 38),
		Position = UDim2.fromOffset(1, 1),
		BackgroundColor3 = Color3.fromRGB(250, 245, 230),
		BorderSizePixel = 0,
	}, row)
	corner(photo, 4)
	Common.stroke(photo, Color3.fromRGB(96, 66, 36), 1, 0.45)
	-- Respaldo mientras carga la foto, o si la tienda no vende eso
	local blank = Common.icon(photo, "sell", 20, Color3.fromRGB(176, 150, 108))
	blank.AnchorPoint = Vector2.new(0.5, 0.5)
	blank.Position = UDim2.fromScale(0.5, 0.5)
	local image = make("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -4, 1, -4),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Image = "",
		ZIndex = 8, -- encima del dibujo de respaldo
	}, photo)
	local function showBlank()
		blank.Visible = image.Image == "" or not image.IsLoaded
	end
	image:GetPropertyChangedSignal("IsLoaded"):Connect(showBlank)
	image:GetPropertyChangedSignal("Image"):Connect(showBlank)
	-- La marca solo sale al entregar, centrada y con la foto apagada: antes la casilla vacia tapaba el producto
	local check, paintDone = Common.checkbox(photo, 20, 9)
	check.AnchorPoint = Vector2.new(0.5, 0.5)
	check.Position = UDim2.fromScale(0.5, 0.5)
	check.Visible = false
	local function setDone(done)
		check.Visible = done == true
		image.ImageTransparency = if done then 0.6 else 0
		paintDone(done)
	end
	local name = label(row, {
		Font = Common.UI_BOLD,
		TextColor3 = Common.INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
	Common.fit(name, 12, 16)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local where = label(row, {
		Font = Common.UI_BOLD,
		TextColor3 = Common.GREEN_INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = false,
	})
	Common.fit(where, 12, 16)
	where.TextTruncate = Enum.TextTruncate.AtEnd
	orderRows[i] = {Row = row, Photo = photo, Image = image, ShowBlank = showBlank, SetDone = setDone, Name = name, Where = where}
end

-- Ultima linea: lo que llevas a la izquierda, lo que debe el vecino (state.Order.Owes) a la derecha
local subRow = make("Frame", {
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.fromScale(0, 1),
	Size = UDim2.new(1, 0, 0, 16),
	BackgroundTransparency = 1,
}, info)
make("Frame", {Name = "Rule", Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Common.INK_SOFT, BackgroundTransparency = 0.55, BorderSizePixel = 0}, subRow)
local holdingLabel = label(subRow, {
	Size = UDim2.new(0.6, -4, 1, -2),
	Position = UDim2.fromOffset(0, 2),
	TextColor3 = Common.INK_SOFT,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = false,
	Text = "Holding: nothing",
})
Common.fit(holdingLabel, 12, 15)
holdingLabel.TextTruncate = Enum.TextTruncate.AtEnd
local owesLabel = label(subRow, {
	Size = UDim2.new(0.4, 0, 1, -2),
	Position = UDim2.new(0.6, 0, 0, 2),
	Font = Common.UI_BOLD,
	TextColor3 = Common.INK,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextWrapped = false,
	Text = "",
	Visible = false,
})
Common.fit(owesLabel, 12, 15)

-- Derecha: Vender y Cerrar la cortina, como letreros esmaltados
local decisionRow = make("Frame", {
	Name = "Decision",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.new(0, 160, 0, 40),
	BackgroundTransparency = 1,
}, panel)
local function decisionButton(name, color, icon, x)
	local b = make("TextButton", {
		Name = name,
		Size = UDim2.new(0.5, -4, 1, 0),
		Position = UDim2.new(x, if x > 0 then 4 else 0, 0, 0),
	}, decisionRow)
	local face = Common.enamel(b, color, true).Face
	local holder = Common.icon(face, icon, 20, Common.CREAM)
	holder.AnchorPoint = Vector2.new(0.5, 0)
	local text = label(face, {Font = Common.UI_BOLD, TextColor3 = Common.CREAM, Text = name, ZIndex = 3})
	Common.fit(text, 12, 17) -- la frase puede ser larga ("Open the gate"): hasta dos lineas
	return b, text, holder
end
local sellButton, sellText, sellIcon = decisionButton("Sell", Common.ENAMEL_GREEN_DEEP, "sell", 0)
local shutterButton, shutterText, shutterIcon = decisionButton("Shutter", Common.ENAMEL_RED, "shutter", 0.5)

-- Celular: el pedido vive como cinta (UI/Ribbon) y la comanda completa se abre junto a la ventanilla o al tocarla.
-- orderUi.Refresh se arma mas abajo (necesita las tareas y el tutorial).
local orderUi = {Active = false, Near = false, Closed = false, TapUntil = 0, Hinted = false}
local ribbon = Ribbon.new(gui, function()
	orderUi.TapUntil, orderUi.Closed = os.clock() + 8, false
	orderUi.Refresh()
end)

local orderCollapsed = false
local shownRows = 0
local function applyCollapse()
	panel.Visible = not orderCollapsed
	Common.paintIcon(tabIcon, if orderCollapsed then "up" else "down", Common.CREAM)
end
orderTab.Activated:Connect(function()
	if Common.Z.Compact then
		-- En celular plegar es volver a la cinta
		orderUi.TapUntil, orderUi.Closed = 0, true
		orderUi.Refresh()
		return
	end
	orderCollapsed = not orderCollapsed
	applyCollapse()
end)

-- Alto fijo del papel; los productos se reparten el ancho
local function sizeOrderPanel()
	local Z = Common.Z
	local sub = Z.FontSmall + 6
	panel.Size = UDim2.new(1, 0, 0, math.max(Z.OrderTile + 2 + sub, Z.OrderBtnH) + 12)
	local n, gap = math.max(shownRows, 1), 6
	-- Con poco ancho por producto, la foto se achica para que el nombre se lea
	local width = (Z.OrderW - (Z.OrderBtnW * 2 + 8) - 24 - gap * (n - 1)) / n
	local photo = if width < 118 then 26 else Z.OrderTile - 2
	local whereH = Z.FontSmall + 3
	for i, r in ipairs(orderRows) do
		r.Row.Size = UDim2.new(1 / n, -gap * (n - 1) / n, 1, 0)
		r.Row.Position = UDim2.new((i - 1) / n, gap * (i - 1) / n, 0, 0)
		r.Photo.Size = UDim2.fromOffset(photo, photo)
		r.Name.Position = UDim2.fromOffset(photo + 8, 0)
		r.Name.Size = UDim2.new(1, -(photo + 8), 1, -whereH)
		r.Where.Position = UDim2.new(0, photo + 8, 1, -whereH)
		r.Where.Size = UDim2.new(1, -(photo + 8), 0, whereH)
	end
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
		"CONTROLS\nQ opens the tab book. R starts a report. F turns the flashlight on or off. E grabs products and opens doors. G grabs the one on the shelf below.",
		"CONTROLS\nUse the BOOK, REPORT and LIGHT buttons on the right side of the screen. Tap the prompts on the screen to grab products and use doors. You can also tap a product on the shelf.")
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

-- Como distinguir a un Copycat, en una frase por linea (Locale traduce renglon por renglon)
local TRUST = "WHO TO TRUST\nReal neighbors only buy what is on their page: one of the two things, or both.\nReal neighbors never ask to come in and never ask for favors.\nIf anything doesn't match the page, it's a Copycat.\nIf they want something we don't sell, it's a Copycat."

local function fullRules()
	return tonightRules() .. TRUST .. "\n\n" .. RULES.Text .. "\n\n" .. flashlightHelp() .. "\n\n" .. controlsHelp()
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

local hud = {Book = false, Match = false, Report = false}  -- lo que toca mostrar segun el estado del juego

local function applyHud()
	if not mobile then
		return
	end
	-- La columna se esconde con el cuaderno abierto (el cuaderno ocupa casi toda la pantalla)
	local bookOpen = book ~= nil and book:IsOpen()
	mobile:SetVisible((hud.Book or hud.Match) and not bookOpen, {Book = hud.Book, Report = hud.Report, Light = hud.Match, Rules = hud.Book,
		Briefing = lastState ~= nil and lastState.Phase == "Briefing"})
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
		player:SetAttribute("ReportMode", true) -- ProductPicker no agarra mientras se reporta
		refreshMobile()
	end,
	OnStop = function()
		player:SetAttribute("ReportMode", nil)
		player:SetAttribute("ReportClosedAt", os.clock())
		refreshMobile()
	end,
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
	Sounds = Sounds,
	Remotes = Remotes,
	myId = myId,
})

local briefingLetter = false
local function openBriefingLetter()
	report:Stop()
	letter:Open(RULES.Title, RULES.Text, {Briefing = true})
	briefingLetter = true
	if lastState then
		letter:Update(lastState)
	end
end

local function openRules()
	local briefing = lastState ~= nil and lastState.Phase == "Briefing"
	report:Stop()
	letter:Open(RULES.Title, RULES.Text, {Briefing = briefing})
	if lastState then
		letter:Update(lastState)
	end
end

local function openNote(title, text)
	local isRules = title == RULES.Title
	local briefing = lastState ~= nil and lastState.Phase == "Briefing" and isRules
	report:Stop()
	letter:Open(title, text, {Briefing = briefing})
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
	if lastState and lastState.Phase == "Night" and lastState.Chase == true then
		return -- con un monstruo adentro no se lee nada (la del final si: ya termino la noche)
	end
	if cinematicPlaying() or (recap and recap:IsOpen()) then
		pendingNote = {Title = title, Text = text}
	else
		openNote(title, text)
	end
end)

recap = Recap.new(gui, {myId = myId, OnClose = openPendingNote})
-- Lo que solo oye este jugador (el telefono, ver DreadClient)
player:GetAttributeChangedSignal("Whispered"):Connect(function()
	local text = player:GetAttribute("Whispered")
	if type(text) == "string" and text ~= "" then
		notice:Push(text)
		player:SetAttribute("Whispered", nil)
	end
end)
local chores = Chores.new(gui)

-- Studs en el piso hasta la ventanilla (marcador CustomerSpot, del lado de adentro)
function orderUi.Distance()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return math.huge
	end
	local store = workspace:FindFirstChild("Store")
	local markers = store and store:FindFirstChild("Markers")
	local spot = markers and markers:FindFirstChild("CustomerSpot")
	local x, z = 0, -7.5
	if spot and spot:IsA("BasePart") then
		x, z = spot.Position.X, math.max(spot.Position.Z, -7.5)
	end
	return Vector2.new(root.Position.X - x, root.Position.Z - z).Magnitude
end

-- Comanda completa o cinta, y que se esconde para que nada se cruce
function orderUi.Refresh()
	local Z = Common.Z
	-- Con un monstruo adentro el turno esta en pausa: ni pedido ni tareas, tampoco en PC
	local chase = lastState ~= nil and (lastState.Chase == true or lastState.Paused == true)
	local near = orderUi.Active and Z.Compact and orderUi.Distance() < (if orderUi.Near then 12.5 else 11)
	if orderUi.Near and not near then
		orderUi.TapUntil, orderUi.Closed = 0, false -- al alejarse vuelve a cinta
	end
	orderUi.Near = near
	local full = orderUi.Active and not chase
	if Z.Compact then
		-- Paso 5 del tutorial: senala Vender y Cerrar, tienen que estar a la vista
		full = orderUi.Active and not chase and ((near and not orderUi.Closed) or os.clock() < orderUi.TapUntil
			or (tutorial ~= nil and tutorial.Step == 5))
	end
	orderRoot.Visible = full
	ribbon:SetShown(Z.Compact and orderUi.Active and not full and not chase)
	local overlap = (Z.W - Z.OrderW) / 2 < Z.Margin + Z.ChoreW + 4
	chores:SetBlocked(chase, Z.Compact and full and overlap)
end
task.spawn(function()
	while true do
		task.wait(0.15)
		orderUi.Refresh()
	end
end)

---------------------------------------------------------------------
-- Cuenta regresiva de la lectura de reglas (aviso fijo en el hueco de avisos)
---------------------------------------------------------------------
local briefingTimeText = "Shift starts in 0:00"

---------------------------------------------------------------------
-- Cinematicas (introduccion y final) y tutorial
---------------------------------------------------------------------
intro = Intro.new({Sounds = Sounds, CharacterBuilder = CharacterBuilder, PortraitSource = PortraitSource, Config = Config,
	Music = "IntroMusic", TitleCues = {{0.5, "WoodKnock"}}})
ending = Ending.new({Sounds = Sounds, CharacterBuilder = CharacterBuilder, PortraitSource = PortraitSource, Config = Config})

local function startIntro()
	screen.Enabled = false -- sin reloj ni botones encima de la cinematica
	intro:Play(function()
		setPref("SeenIntro", true)
		screen.Enabled = true
		Remotes.Ready:FireServer("Intro") -- la cuenta de la lectura empieza cuando todos terminan de verla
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
	return st ~= nil and st.Phase == "Night" and not st.Paused and not st.Chase and not (st.Caught and st.Caught[myId])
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
	local key = input.KeyCode
	if key == Enum.KeyCode.Q or key == Enum.KeyCode.ButtonY then
		toggleBook()
	elseif key == Enum.KeyCode.R or key == Enum.KeyCode.ButtonL1 then
		if not (book and book:IsOpen()) then
			toggleReport()
		end
	elseif key == Enum.KeyCode.F or key == Enum.KeyCode.ButtonR1 then
		if not (book and book:IsOpen()) then
			toggleLight()
		end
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
			-- Rumbo de la camara con la inclinacion real de la luz (FlashlightController)
			local look = cam.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			local pitch = player:GetAttribute("BeamPitch") or 0
			if flat.Magnitude > 0.05 then
				look = flat.Unit * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)
			end
			Remotes.Flashlight:FireServer("aim", look)
		end
	end
end)

---------------------------------------------------------------------
-- Sustos: un monstruo entra (todos) o te atrapa (solo a ti). Suaves: un parpadeo oscuro y un vistazo de menos de
-- 0.6 s, sin sacudida ni estatica y con el sonido bajo; despues un mensaje tranquilo. Sin sangre.
---------------------------------------------------------------------
-- Pantalla propia: tapa todo, tambien la barra de arriba
local scareScreen = make("ScreenGui", {
	Name = "ScareGui", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 45,
	ScreenInsets = Enum.ScreenInsets.None,
}, player:WaitForChild("PlayerGui"))
local scare = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(5, 5, 8),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 50,
}, scareScreen)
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

-- La cara de cada monstruo para el susto. Se arma la primera vez y se guarda.
local ListenerModel = require(Shared:WaitForChild("ListenerModel"))
local SCARE_MODELS = {MrBag = MrBagModel, Smiler = SmilerModel, Listener = ListenerModel}
local scareRigs = {}
local function getScareRig(who)
	local lib = SCARE_MODELS[who] or MrBagModel
	local entry = scareRigs[who]
	if not entry then
		local ok, model, rig = pcall(lib.Build, if who == "Smiler" then true else 13)
		if not ok then
			warn("Susto sin modelo: " .. tostring(model))
			return nil
		end
		entry = {Lib = lib, Model = model, Rig = rig}
		scareRigs[who] = entry
	end
	return entry
end
-- Como se lanza cada uno: Tomas abre los brazos, Pete se destapa la cara, Carla sube desde el piso
local SCARE_POSE = {
	MrBag = function(e)
		return {Agitation = 1, Reach = math.clamp(1 - e * 5, 0, 1) * 0.4, Tilt = math.sin(e * 46) * 0.12}
	end,
	Smiler = function(e)
		return {Cower = math.clamp(1 - e * 5, 0, 1), Tilt = 0.25 + math.sin(e * 50) * 0.14, Agitation = 1}
	end,
	Listener = function(e)
		return {Push = math.clamp(e * 4, 0, 0.75), Tilt = math.sin(e * 44) * 0.2, Agitation = 1}
	end,
}

local caughtBy = nil -- quien te atrapo ("MrBag" | "Smiler" | "Listener"), para el mensaje del espectador
local scareToken = 0
Remotes.Scare.OnClientEvent:Connect(function(kind, who)
	if kind ~= "caught" and kind ~= "enter" then
		return -- "glance" lo atiende DreadClient
	end
	scareToken = scareToken + 1
	local myToken = scareToken
	scare.Visible = true
	if kind == "caught" then
		caughtBy = who
		player:SetAttribute("InScare", true) -- la tarjeta de revivir espera (ShopController)
		scareView.Visible = false
		scare.BackgroundColor3 = Color3.fromRGB(4, 4, 6)
		scare.BackgroundTransparency = 0
		Sounds.Play("ScareHit")
		Common.Rumble("GameplayExplosion")
		task.wait(0.1) -- parpadeo oscuro
		if scareToken ~= myToken then
			return
		end
		for _, child in ipairs(scareView:GetChildren()) do
			if child:IsA("Model") then
				child.Parent = nil
			end
		end
		local kindNow = if SCARE_MODELS[who] then who else "MrBag"
		local entry = getScareRig(kindNow)
		if entry then
			entry.Model.Parent = scareView
			scareView.ImageTransparency = 0
			scareView.Visible = true
			scare.BackgroundTransparency = 0
			Sounds.Play("MetalScreech", nil, {Volume = 0.55, PlaybackSpeed = if kindNow == "Listener" then 1.7 else 1.25, Duration = 0.9})
			local started = os.clock()
			local head = entry.Rig.HeadPart
			local conn
			conn = RunService.RenderStepped:Connect(function()
				local e = os.clock() - started
				local pose = SCARE_POSE[kindNow](e)
				pose.Time = e * 2
				entry.Lib.Pose(entry.Rig, CFrame.new(), pose)
				-- La camara no se acerca: es el quien se viene encima, a tirones, hasta llenar la pantalla
				local focus = if head and head.Parent then head.Position else (entry.Rig.Eye or Vector3.new(0, 8, -1))
				local a = math.clamp(e / 0.34, 0, 1)
				local dist = 9 - 6.2 * (1 - (1 - a) ^ 3) - math.max(0, e - 0.34) * 0.9
				-- Con "Reducir movimiento" no hay tirones ni parpadeo; sin ese ajuste, menos de 3 destellos por segundo
				local calm = game:GetService("GuiService").ReducedMotionEnabled
				local jolt = if calm then 0 else math.max(0, 1 - e) * 0.11
				local from = focus + Vector3.new(math.sin(e * 61) * jolt, 0.1 + math.cos(e * 53) * jolt, -dist)
				scareCam.CFrame = CFrame.lookAt(from, focus) * CFrame.Angles(0, 0, if calm then 0 else math.sin(e * 37) * 0.05)
				scareView.LightColor = if not calm and math.floor(e * 5) % 2 == 1 then Color3.fromRGB(70, 66, 74) else Color3.fromRGB(240, 225, 210)
			end)
			task.wait(0.8)
			conn:Disconnect()
			scare.BackgroundTransparency = 0
			scareView.Visible = false -- corte a negro
			task.wait(0.18)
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
	player:SetAttribute("InScare", nil)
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
	Visible = false,
}, gui)
Common.plate(spectate)
local spectateLabel = label(spectate, {TextColor3 = Common.CREAM, Size = UDim2.new(1, -90, 1, -8), Position = UDim2.new(0, 45, 0, 4), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center})
Common.fit(spectateLabel, 12, 17)
local function specArrow(kind, anchor)
	local b = make("TextButton", {Name = kind, AnchorPoint = Vector2.new(anchor, 0), Size = UDim2.fromOffset(44, 44)}, spectate)
	local icon = Common.icon(Common.enamel(b, Common.PLATE_LOW).Face, kind, 20, Common.CREAM)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	return b
end
local specPrev, specNext = specArrow("prev", 0), specArrow("next", 1)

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
			h.FillTransparency = 0.95 -- solo el borde: rellena parecia un vidrio amarillo flotando
			h.OutlineColor = Color3.fromRGB(255, 230, 150)
			h.OutlineTransparency = 0.35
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
			else string.format("%s: follow him with your light, or hide.", name)
	end
	return {Priority = "danger", Topic = kind, Text = title, Sub = serverHint or (data and data.Hint), Short = short, Chip = monsterProgress(kind)}
end

-- Aguantando una puerta no estorba nada: ni botones, ni avisos, ni el resalte de la puerta (DreadClient pone lo suyo)
player:GetAttributeChangedSignal("InSiege"):Connect(function()
	local on = player:GetAttribute("InSiege") == true
	if not cinematicPlaying() then
		screen.Enabled = not on
	end
	if on then
		setDoorHighlights(false)
	end
end)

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
	-- Los tres te siguen hasta la puerta: encerrarse es una salida contra cualquiera
	setDoorHighlights(st.Chase == true and player:GetAttribute("InSiege") ~= true)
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
	if orderUi.Active then
		local chasing = lastState and lastState.Chase
		if not chasing then
			local total = (lastState and lastState.Order and tonumber(lastState.Order.Time)) or Config.DecisionTime
			patienceTarget = math.max(0, patienceTarget - dt / total)
		end
		patienceShown = patienceShown + (patienceTarget - patienceShown) * math.min(1, dt * 8)
		local p = patienceShown
		local color = if p > 0.5 then PATIENCE_COLORS.Calm
			elseif p > Config.ImpatientAt then PATIENCE_COLORS.Low
			else PATIENCE_COLORS.Out
		patienceFill.Size = UDim2.new(math.clamp(p, 0, 1), 0, 1, 0)
		patienceFill.BackgroundColor3 = color
		ribbon:SetPatience(p, color)
	end
end)

---------------------------------------------------------------------
-- Pedido en el panel: productos con casilla marcada si ya se entregaron y donde encontrarlos
---------------------------------------------------------------------
local function whereText(where, alone)
	-- La frase completa solo en PC y con un producto; si no, basta el lugar
	if Common.Z.Compact or not alone then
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
			r.Name.TextColor3 = if delivered then Common.INK_SOFT else Common.INK
			BookArt.Set(r.Image, id)
			r.SetDone(delivered)
			if delivered then
				r.Where.Text = "Delivered"
				r.Where.TextColor3 = Common.GREEN_INK
			elseif where then
				r.Where.Text = whereText(where, #order.Items == 1)
				r.Where.TextColor3 = Common.GREEN_INK
			else
				r.Where.Text = "Not sold here"
				r.Where.TextColor3 = Common.RED_INK
			end
		end
	elseif customer and customer.Location then
		-- Sin lista del pedido: solo el lugar donde buscar
		shown = 1
		local r = orderRows[1]
		r.Row.Visible = true
		r.Name.Text = "Their order"
		r.Name.TextColor3 = Common.INK
		r.Image.Image = ""
		r.SetDone(false)
		r.Where.Text = whereText(customer.Location, true)
		r.Where.TextColor3 = Common.GREEN_INK
	end
	for i = shown + 1, #orderRows do
		orderRows[i].Row.Visible = false
	end
	for i = 1, shown do
		orderRows[i].ShowBlank()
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
	hudBar.Place(Z)

	-- Pedido: ancho de la zona y botones segun el modo
	orderRoot.Position = UDim2.new(0.5, 0, 1, -Z.Bottom)
	orderRoot.Size = UDim2.new(0, Z.OrderW, 0, 0)
	local headH = Z.OrderHead
	local nameW = if Z.Compact then math.min(170, math.floor(Z.OrderW * 0.42)) else 236
	orderHeader.Size = UDim2.new(1, 0, 0, headH)
	nameTag.Size = UDim2.new(0, nameW, 0, 44)
	namePill.Size = UDim2.new(1, 0, 0, headH + 3)
	maxSize(nameText, if Z.Compact then 16 else 19)
	patience.Position = UDim2.new(0, nameW + 6, 1, -4)
	patience.Size = UDim2.new(1, -(nameW + 6 + 44), 0, headH - 8)
	tabPlate.Size = UDim2.fromOffset(38, headH - 8)
	local btnArea = Z.OrderBtnW * 2 + 8
	info.Size = UDim2.new(1, -(btnArea + 24), 1, -12)
	tiles.Size = UDim2.new(1, 0, 0, Z.OrderTile)
	decisionRow.Size = UDim2.new(0, btnArea, 0, Z.OrderBtnH)
	local btnIcon = if Z.Compact then 20 else 28
	for _, pair in ipairs({{sellText, sellIcon}, {shutterText, shutterIcon}}) do
		pair[2].Size = UDim2.fromOffset(btnIcon, btnIcon)
		pair[2].Position = UDim2.new(0.5, 0, 0, 6)
		pair[1].Position = UDim2.fromOffset(5, btnIcon + 7)
		pair[1].Size = UDim2.new(1, -10, 1, -(btnIcon + 11))
		maxSize(pair[1], Z.FontButton)
	end
	for _, r in ipairs(orderRows) do
		maxSize(r.Name, Z.FontRow)
		maxSize(r.Where, Z.FontRow)
	end
	subRow.Size = UDim2.new(1, 0, 0, Z.FontSmall + 6)
	maxSize(owesLabel, Z.FontSmall + 1)
	maxSize(holdingLabel, Z.FontSmall + 1)
	shutterText.Text = if Z.Compact then "Shutter" else "Close the shutter"
	sizeOrderPanel()
	ribbon:Layout(Z)
	if Z.Compact then
		orderCollapsed = false
		applyCollapse()
	end
	orderUi.Refresh()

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
	Common.HudInTopbar = hudBar.Fits(Common.ComputeScale(vp, Common.IsCompact(vp)))
	local Z = Common.Zones(vp)
	uiScale.Scale = Z.Scale
	gui.Size = UDim2.new(1 / Z.Scale, 0, 1 / Z.Scale, 0)
	Common.SetZones(Z) -- los modulos (columna, reporte, cuaderno, carta, tutorial, tiendas) se acomodan solos
	applyZones(Z)
	applyHud()
end

screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
-- La barra de Roblox cambia de ancho (microfono, chat): el HUD se vuelve a acomodar
topScreen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
topScreen:GetPropertyChangedSignal("AbsolutePosition"):Connect(layout)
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
	-- En modo rapido el total lo dicen las muescas (si no coinciden con el total, va en el texto)
	if state.GameMode == "Endless" or total <= 0 or total == #hudBar.Pips then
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
	do
		local before = state.Phase == "Briefing" or state.Phase == "Arriving"
		local quick = state.GameMode ~= "Endless" and (state.TotalNights or Config.TotalNights or 5) == #hudBar.Pips
		hudBar.SetNight(if quick and not before then math.max(state.Night or 1, 1) else nil)
	end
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
		-- La historia va siempre al empezar el modo rapido, solo o en grupo. En el infinito no.
		if state.GameMode ~= "Endless" and not intro:IsPlaying() then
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
	-- Entro un monstruo o ya no hay partida: el recado se quita solo, no puede tapar la pantalla
	if letter:IsOpen() and (state.Chase == true or state.Phase == "Lobby" or state.Phase == "Lost") then
		letter:Close()
	end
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
	hud.Report = inNight and not state.Paused and not state.Chase -- con un monstruo adentro no se reporta
	if not hud.Report then
		report:Stop()
	end

	-- Reglas de la noche (modo infinito): se anuncian una vez y quedan en la pestana de reglas del cuaderno
	if state.Phase == "Night" and state.Night ~= lastNight then
		lastNight = state.Night
		chores:Forget()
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
		if not orderUi.Active or shownLine ~= customer.Line then
			patienceShown = customer.Patience or 1
			orderUi.Closed, orderUi.TapUntil = false, 0
			orderCollapsed = false -- cada vecino nuevo abre el pedido
			applyCollapse()
		end
		if tutorial and orderCollapsed then
			orderCollapsed = false
			applyCollapse()
		end
		shownLine = customer.Line
		nameText.Text = tostring(customer.Name or "")
		orderUi.Active = true
		sellText.Text = customer.SellText or "Sell"
		patienceTarget = customer.Patience or 1
		updateOrder(state, customer)
		-- La cinta: palomita cuando ya lo llevas o ya se entrego
		local order, items = state.Order, {}
		local mine = state.HeldItems and state.HeldItems[myId] or {}
		if order and type(order.Items) == "table" then
			for _, id in ipairs(order.Items) do
				local done = (order.Delivered and order.Delivered[id] == true) or table.find(mine, id) ~= nil
				table.insert(items, {Id = id, Done = done})
			end
		elseif customer.Location then
			items[1] = {Done = false}
		end
		ribbon:SetOrder(tostring(customer.Name or ""), items)
	else
		orderUi.Active = false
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
	-- Celular: los primeros segundos de la noche 1 los botones dicen su nombre
	if state.Phase == "Lobby" then
		orderUi.Hinted = false
	elseif state.Phase == "Night" and state.Night == 1 and not orderUi.Hinted then
		orderUi.Hinted = true
		mobile:ShowHints(20)
	end
	orderUi.Refresh()
	updateSpectate()
end)
