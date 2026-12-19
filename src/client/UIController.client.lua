-- UIController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UIController
-- Crea toda la interfaz por codigo: reloj, monedas, cuaderno, reportes, linterna, notas, sustos y espectador.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CharacterBuilder = require(Shared:WaitForChild("CharacterBuilder"))
local MrBagModel = require(Shared:WaitForChild("MrBagModel"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local myId = tostring(player.UserId)

local DARK = Color3.fromRGB(20, 22, 30)
local PAPER = Color3.fromRGB(245, 238, 215)
local INK = Color3.fromRGB(35, 30, 25)
local WHITE = Color3.fromRGB(240, 240, 240)
local BROWN = Color3.fromRGB(140, 110, 60)

local gui = Instance.new("ScreenGui")
gui.Name = "GameUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.Parent = playerGui

local lastState = nil

local function make(className, props, parent)
	local obj = Instance.new(className)
	for k, v in pairs(props) do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end

local function corner(parent, radius)
	make("UICorner", {CornerRadius = UDim.new(0, radius or 8)}, parent)
end

local function label(parent, props)
	local base = {
		BackgroundTransparency = 1,
		TextColor3 = WHITE,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		Text = "",
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	return make("TextLabel", base, parent)
end

local function button(parent, text, color, props)
	local base = {
		Text = text,
		BackgroundColor3 = color,
		TextColor3 = WHITE,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		AutoButtonColor = true,
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	local b = make("TextButton", base, parent)
	corner(b, 8)
	make("UIPadding", {PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, b)
	return b
end

---------------------------------------------------------------------
-- Barra superior: reloj, noche, monedas
---------------------------------------------------------------------
local top = make("Frame", {
	Size = UDim2.new(0, 480, 0, 44),
	Position = UDim2.new(0.5, -240, 0, 8),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
}, gui)
corner(top, 10)

local clockLabel = label(top, {Size = UDim2.new(0.28, 0, 1, -12), Position = UDim2.new(0.03, 0, 0, 6), Text = "--:--"})
local nightLabel = label(top, {Size = UDim2.new(0.32, 0, 1, -12), Position = UDim2.new(0.35, 0, 0, 6), Text = "Lobby", TextColor3 = Color3.fromRGB(170, 190, 255)})
local coinsLabel = label(top, {Size = UDim2.new(0.26, 0, 1, -12), Position = UDim2.new(0.71, 0, 0, 6), Text = "Coins 0", TextColor3 = Color3.fromRGB(255, 215, 90)})

local messageLabel = label(gui, {
	Size = UDim2.new(0, 680, 0, 30),
	Position = UDim2.new(0.5, -340, 0, 58),
	Font = Enum.Font.Gotham,
	TextStrokeTransparency = 0.4,
})

---------------------------------------------------------------------
-- Panel de la ventanilla
---------------------------------------------------------------------
local panel = make("Frame", {
	Size = UDim2.new(0, 540, 0, 166),
	Position = UDim2.new(0.5, -270, 1, -176),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.15,
	Visible = false,
}, gui)
corner(panel, 12)

local customerLine = label(panel, {
	Size = UDim2.new(1, -20, 0, 48),
	Position = UDim2.new(0, 10, 0, 6),
	Font = Enum.Font.Gotham,
	TextWrapped = true,
})
local asideLabel = label(panel, {
	Size = UDim2.new(1, -20, 0, 18),
	Position = UDim2.new(0, 10, 0, 54),
	Font = Enum.Font.GothamMedium,
	TextColor3 = Color3.fromRGB(255, 190, 140),
})
local holdingLabel = label(panel, {
	Size = UDim2.new(0.5, -15, 0, 20),
	Position = UDim2.new(0, 10, 0, 76),
	Font = Enum.Font.Gotham,
	TextColor3 = Color3.fromRGB(180, 200, 255),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Holding: nothing",
})
local findLabel = label(panel, {
	Size = UDim2.new(0.5, -15, 0, 20),
	Position = UDim2.new(0.5, 5, 0, 76),
	Font = Enum.Font.GothamBold,
	TextColor3 = Color3.fromRGB(150, 230, 170),
	TextXAlignment = Enum.TextXAlignment.Right,
})
-- Barra de paciencia del cliente
local patienceBack = make("Frame", {
	Size = UDim2.new(1, -20, 0, 8),
	Position = UDim2.new(0, 10, 0, 104),
	BackgroundColor3 = Color3.fromRGB(45, 45, 55),
	BorderSizePixel = 0,
}, panel)
corner(patienceBack, 4)
local patienceFill = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(120, 210, 120),
	BorderSizePixel = 0,
}, patienceBack)
corner(patienceFill, 4)
local patienceTarget, patienceShown = 1, 1
local sellButton = button(panel, "Sell", Color3.fromRGB(46, 140, 80), {
	Size = UDim2.new(0.5, -15, 0, 40),
	Position = UDim2.new(0, 10, 1, -48),
})
local shutterButton = button(panel, "Close the shutter", Color3.fromRGB(170, 50, 45), {
	Size = UDim2.new(0.5, -15, 0, 40),
	Position = UDim2.new(0.5, 5, 1, -48),
})
sellButton.MouseButton1Click:Connect(function()
	Remotes.Decision:FireServer("Sell")
end)
shutterButton.MouseButton1Click:Connect(function()
	Remotes.Decision:FireServer("Shutter")
end)

---------------------------------------------------------------------
-- Botones laterales y linterna
---------------------------------------------------------------------
local bookButton = button(gui, "Tab Book (Q)", BROWN, {Size = UDim2.new(0, 170, 0, 42), Position = UDim2.new(0, 12, 0.5, -76)})
local bookHolderLabel = label(gui, {
	Size = UDim2.new(0, 170, 0, 16),
	Position = UDim2.new(0, 12, 0.5, -32),
	Font = Enum.Font.Gotham,
	TextColor3 = Color3.fromRGB(240, 220, 170),
	TextStrokeTransparency = 0.5,
})
local reportButton = button(gui, "Report (R)", Color3.fromRGB(70, 80, 120), {Size = UDim2.new(0, 170, 0, 42), Position = UDim2.new(0, 12, 0.5, -12)})
local lightButton = button(gui, "Flashlight (F)", Color3.fromRGB(90, 90, 60), {Size = UDim2.new(0, 170, 0, 42), Position = UDim2.new(0, 12, 0.5, 40)})
local batteryBack = make("Frame", {Size = UDim2.new(0, 170, 0, 8), Position = UDim2.new(0, 12, 0.5, 88), BackgroundColor3 = DARK, BackgroundTransparency = 0.2}, gui)
corner(batteryBack, 4)
local batteryFill = make("Frame", {Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(250, 220, 90), BorderSizePixel = 0}, batteryBack)
corner(batteryFill, 4)

---------------------------------------------------------------------
-- Cuaderno del fiado (The Tab Book), con dibujo del vecino
---------------------------------------------------------------------
local book = make("Frame", {
	Size = UDim2.new(0, 380, 0, 520),
	Position = UDim2.new(0, 195, 0.5, -260),
	BackgroundColor3 = PAPER,
	Visible = false,
}, gui)
corner(book, 10)

local bookTitle = label(book, {Size = UDim2.new(1, -20, 0, 32), Position = UDim2.new(0, 10, 0, 10), TextColor3 = INK})
local pageNumber = label(book, {Size = UDim2.new(1, -20, 0, 16), Position = UDim2.new(0, 10, 0, 44), TextColor3 = Color3.fromRGB(120, 110, 90), Font = Enum.Font.Gotham})

local portrait = make("ViewportFrame", {
	Size = UDim2.new(1, -28, 0, 150),
	Position = UDim2.new(0, 14, 0, 64),
	BackgroundColor3 = Color3.fromRGB(230, 220, 190),
	Ambient = Color3.fromRGB(200, 200, 200),
	LightColor = Color3.fromRGB(255, 250, 240),
	LightDirection = Vector3.new(-0.3, -1, 0.6),
}, book)
corner(portrait, 8)
local portraitCam = make("Camera", {FieldOfView = 38}, portrait)
portrait.CurrentCamera = portraitCam
portraitCam.CFrame = CFrame.lookAt(Vector3.new(0.7, 2.9, -10.5), Vector3.new(0.7, 2.9, 0))

local rows = {}
local ROW_NAMES = {"Shirt", "Pants", "Glasses", "Hat", "Pet", "Usually buys", "Owes"}
for i, name in ipairs(ROW_NAMES) do
	local y = 224 + (i - 1) * 34
	label(book, {
		Size = UDim2.new(0.42, -10, 0, 26),
		Position = UDim2.new(0, 14, 0, y),
		Text = name,
		TextColor3 = Color3.fromRGB(110, 95, 70),
		Font = Enum.Font.Gotham,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local value = label(book, {
		Size = UDim2.new(0.58, -44, 0, 26),
		Position = UDim2.new(0.42, 0, 0, y),
		TextColor3 = INK,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local swatch = make("Frame", {
		Size = UDim2.new(0, 22, 0, 22),
		Position = UDim2.new(1, -36, 0, y + 2),
		BorderSizePixel = 0,
		Visible = false,
	}, book)
	corner(swatch, 11)
	rows[name] = {Value = value, Swatch = swatch}
end

local prevButton = button(book, "<", BROWN, {Size = UDim2.new(0, 50, 0, 36), Position = UDim2.new(0, 14, 1, -46)})
local nextButton = button(book, ">", BROWN, {Size = UDim2.new(0, 50, 0, 36), Position = UDim2.new(1, -64, 1, -46)})

local page = 1
local function yesNo(v)
	return v and "Yes" or "No"
end

local function showPage()
	local n = Config.Neighbors[page]
	bookTitle.Text = n.Name
	pageNumber.Text = "Page " .. page .. " of " .. #Config.Neighbors
	local product = Config.GetProduct(n.Order)
	local values = {
		["Shirt"] = n.Shirt,
		["Pants"] = n.Pants,
		["Glasses"] = yesNo(n.Glasses),
		["Hat"] = yesNo(n.Hat),
		["Pet"] = n.Pet,
		["Usually buys"] = product and product.Name or n.Order,
		["Owes"] = "$" .. tostring(n.Owes),
	}
	for name, row in pairs(rows) do
		row.Value.Text = values[name]
		row.Swatch.Visible = false
	end
	rows["Shirt"].Swatch.BackgroundColor3 = Config.Colors[n.Shirt]
	rows["Shirt"].Swatch.Visible = true
	rows["Pants"].Swatch.BackgroundColor3 = Config.Colors[n.Pants]
	rows["Pants"].Swatch.Visible = true

	for _, c in ipairs(portrait:GetChildren()) do
		if c:IsA("Model") then
			c:Destroy()
		end
	end
	local model = CharacterBuilder.Build(n, false)
	model.Parent = portrait
end

prevButton.MouseButton1Click:Connect(function()
	page = if page <= 1 then #Config.Neighbors else page - 1
	Sounds.Play("PageFlip")
	showPage()
end)
nextButton.MouseButton1Click:Connect(function()
	page = if page >= #Config.Neighbors then 1 else page + 1
	Sounds.Play("PageFlip")
	showPage()
end)
showPage()

---------------------------------------------------------------------
-- Reporte de anomalias (cuadricula con scroll)
---------------------------------------------------------------------
local report = make("Frame", {
	Size = UDim2.new(0, 460, 0, 440),
	Position = UDim2.new(0, 195, 0.5, -220),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.08,
	Visible = false,
}, gui)
corner(report, 10)
label(report, {Size = UDim2.new(1, -20, 0, 32), Position = UDim2.new(0, 10, 0, 8), Text = "What looks strange?"})
local list = make("ScrollingFrame", {
	Size = UDim2.new(1, -20, 1, -54),
	Position = UDim2.new(0, 10, 0, 46),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, report)
make("UIGridLayout", {CellSize = UDim2.new(0.5, -5, 0, 36), CellPadding = UDim2.new(0, 6, 0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, list)

for i, anomaly in ipairs(Config.Anomalies) do
	local b = button(list, anomaly.Name, Color3.fromRGB(60, 66, 90), {Font = Enum.Font.Gotham, LayoutOrder = i})
	b.MouseButton1Click:Connect(function()
		Remotes.ReportAnomaly:FireServer(anomaly.Id)
		report.Visible = false
	end)
end

local function iHaveBook()
	return lastState ~= nil and lastState.BookHolder == myId
end

local function toggleBook()
	Remotes.Book:FireServer(not iHaveBook())
	report.Visible = false
end
local function toggleReport()
	report.Visible = not report.Visible
	if report.Visible and iHaveBook() then
		Remotes.Book:FireServer(false)
	end
end
local function toggleLight()
	Remotes.Flashlight:FireServer("toggle")
end
bookButton.MouseButton1Click:Connect(toggleBook)
reportButton.MouseButton1Click:Connect(toggleReport)
lightButton.MouseButton1Click:Connect(toggleLight)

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
-- Avisos personales
---------------------------------------------------------------------
local toast = label(gui, {
	Size = UDim2.new(0, 480, 0, 34),
	Position = UDim2.new(0.5, -240, 1, -222),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
	Font = Enum.Font.Gotham,
	Visible = false,
})
corner(toast, 8)
local toastToken = 0
local function showToast(text)
	toastToken = toastToken + 1
	local myToken = toastToken
	toast.Text = text
	toast.Visible = true
	task.delay(2.5, function()
		if toastToken == myToken then
			toast.Visible = false
		end
	end)
end
Remotes.Notify.OnClientEvent:Connect(showToast)

---------------------------------------------------------------------
-- Notas de Doña Licha
---------------------------------------------------------------------
local note = make("Frame", {
	Size = UDim2.new(0, 420, 0, 360),
	Position = UDim2.new(0.5, -210, 0.5, -180),
	BackgroundColor3 = Color3.fromRGB(250, 246, 228),
	Visible = false,
	ZIndex = 20,
}, gui)
corner(note, 6)
local noteTitle = label(note, {Size = UDim2.new(1, -30, 0, 30), Position = UDim2.new(0, 15, 0, 12), TextColor3 = INK, ZIndex = 21, TextXAlignment = Enum.TextXAlignment.Left})
local noteText = label(note, {
	Size = UDim2.new(1, -30, 1, -110),
	Position = UDim2.new(0, 15, 0, 50),
	TextColor3 = Color3.fromRGB(50, 45, 40),
	Font = Enum.Font.Gotham,
	TextScaled = false,
	TextSize = 18,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	ZIndex = 21,
})
local noteClose = button(note, "Close", BROWN, {Size = UDim2.new(0, 120, 0, 38), Position = UDim2.new(0.5, -60, 1, -52), ZIndex = 21})
noteClose.MouseButton1Click:Connect(function()
	note.Visible = false
end)
Remotes.Note.OnClientEvent:Connect(function(title, text)
	noteTitle.Text = title
	noteText.Text = text
	note.Visible = true
end)

---------------------------------------------------------------------
-- Sustos: Mr. Bag entra (todos) o te atrapa (solo a ti). Cortos y sin sangre.
---------------------------------------------------------------------
local scare = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(5, 5, 8),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 50,
}, gui)
-- Primer plano del Mr. Bag de verdad, iluminado desde abajo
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

local EYE = MrBagModel.EyeLocal or Vector3.new(0.08, 8.0, -1.7)  -- si Mr. Bag es un avatar, se usa rig.Eye

local scareToken = 0
Remotes.Scare.OnClientEvent:Connect(function(kind)
	scareToken = scareToken + 1
	local myToken = scareToken
	scare.Visible = true
	if kind == "caught" then
		scare.BackgroundTransparency = 0
		scareView.Visible = true
		scareView.ImageTransparency = 0
		Sounds.Play("Stinger")
		local rig = getScareBag()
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
		-- Mr. Bag entro: un parpadeo oscuro rapido y el crujido de las bolsas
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
-- Espectador: si Mr. Bag te atrapa, miras a los demas hasta el final de la noche
---------------------------------------------------------------------
local spectate = make("Frame", {
	Size = UDim2.new(0, 420, 0, 70),
	Position = UDim2.new(0.5, -210, 0, 96),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
	Visible = false,
}, gui)
corner(spectate, 10)
local spectateLabel = label(spectate, {Size = UDim2.new(1, -120, 1, -16), Position = UDim2.new(0, 60, 0, 8), Font = Enum.Font.Gotham})
local specPrev = button(spectate, "<", Color3.fromRGB(70, 80, 120), {Size = UDim2.new(0, 44, 0, 44), Position = UDim2.new(0, 10, 0.5, -22)})
local specNext = button(spectate, ">", Color3.fromRGB(70, 80, 120), {Size = UDim2.new(0, 44, 0, 44), Position = UDim2.new(1, -54, 0.5, -22)})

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
		spectateLabel.Text = "Mr. Bag got you. Waiting for the night to end..."
		return
	end
	specIndex = ((specIndex - 1) % #others) + 1
	local target = others[specIndex]
	spectateLabel.Text = "Mr. Bag got you. Watching " .. target.DisplayName
	local hum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
	if hum and cam then
		cam.CameraSubject = hum
	end
end
specPrev.MouseButton1Click:Connect(function()
	specIndex = specIndex - 1
	updateSpectate()
end)
specNext.MouseButton1Click:Connect(function()
	specIndex = specIndex + 1
	updateSpectate()
end)

player.CharacterAdded:Connect(function(char)
	local hum = char:WaitForChild("Humanoid")
	local cam = workspace.CurrentCamera
	if cam then
		cam.CameraSubject = hum
	end
end)

---------------------------------------------------------------------
-- Pistas de la primera noche (una a la vez, cada una se muestra una sola vez)
---------------------------------------------------------------------
local hintBox = make("Frame", {
	Size = UDim2.new(0, 330, 0, 78),
	Position = UDim2.new(1, -346, 0.5, -120),
	BackgroundColor3 = Color3.fromRGB(28, 26, 22),
	BackgroundTransparency = 0.1,
	Visible = false,
}, gui)
corner(hintBox, 10)
make("UIStroke", {Color = Color3.fromRGB(200, 170, 90), Thickness = 1.5, Transparency = 0.3}, hintBox)
local hintText = label(hintBox, {
	Size = UDim2.new(1, -24, 1, -16),
	Position = UDim2.new(0, 12, 0, 8),
	Font = Enum.Font.Gotham,
	TextScaled = false,
	TextSize = 17,
	TextWrapped = true,
	TextColor3 = Color3.fromRGB(245, 235, 210),
	TextXAlignment = Enum.TextXAlignment.Left,
})

local nightStartedAt = nil
local HINTS = {
	{Id = "note", Text = "Ms. Alice left a note on the counter. Walk up to it and press E.",
		When = function(st) return st.Phase == "Lobby" or (st.Phase == "Night" and st.Night == 1) end},
	{Id = "book", Text = "Neighbors come to the window. Press Q to open the tab book and find their page.",
		When = function(st) return st.Phase == "Night" and st.Night == 1 end},
	{Id = "compare", Text = "Compare everything: clothes, glasses, hat, pet, what they buy and what they owe.",
		When = function(st) return st.Phase == "Night" and st.Night == 1 and st.Customer ~= nil end},
	{Id = "grab", Text = "Grab their order with E. Some things are in the cooler or the storeroom.",
		When = function(st) return st.Phase == "Night" and st.Night == 1 and st.Customer ~= nil end},
	{Id = "sell", Text = "If it all matches, press Sell. If anything is off, close the shutter.",
		When = function(st) return st.Phase == "Night" and st.Night == 1 and st.Customer ~= nil end},
	{Id = "report", Text = "Did something in the store change? Report it with R. Wrong reports cost coins.",
		When = function(st) return st.Phase == "Night" and st.Night == 1 and nightStartedAt ~= nil and os.clock() - nightStartedAt > 50 end},
	{Id = "light", Text = "Press F for the flashlight. He backs away from the light, but the battery runs out.",
		When = function(st) return st.Phase == "Night" and st.Night == 1 and nightStartedAt ~= nil and os.clock() - nightStartedAt > 80 end},
}
local hintsShown = {}
local hintBusyUntil = 0
local HINT_TIME = 7
local HINT_GAP = 2.5

local function updateHints()
	local st = lastState
	if not st or os.clock() < hintBusyUntil then
		return
	end
	hintBox.Visible = false
	if st.Chase or (st.Caught and st.Caught[myId]) then
		return
	end
	for _, h in ipairs(HINTS) do
		if not hintsShown[h.Id] then
			-- En orden: no salta pistas que todavia no tocan
			if h.When(st) then
				hintsShown[h.Id] = true
				hintText.Text = h.Text
				hintBox.Visible = true
				hintBusyUntil = os.clock() + HINT_TIME
				task.delay(HINT_TIME - 0.05, function()
					if os.clock() >= hintBusyUntil - 0.1 then
						hintBox.Visible = false
						hintBusyUntil = os.clock() + HINT_GAP
					end
				end)
			end
			return
		end
	end
end

---------------------------------------------------------------------
-- Persecucion: aviso grande y puertas resaltadas
---------------------------------------------------------------------
local chaseHint = label(gui, {
	Size = UDim2.new(0, 760, 0, 56),
	Position = UDim2.new(0.5, -380, 0, 104),
	Font = Enum.Font.GothamBlack,
	TextColor3 = Color3.fromRGB(255, 225, 120),
	TextStrokeTransparency = 0.2,
	Text = "HIDE in the STOREROOM or COOLER and shut the door (E)!",
	Visible = false,
})
local doorHighlights = {}
local wasChasing = false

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

local function updateChase(st)
	local chasing = st.Phase == "Night" and st.Chase == true and not (st.Caught and st.Caught[myId])
	if chasing and not wasChasing then
		setDoorHighlights(true)
		chaseHint.Visible = true
		hintBox.Visible = false
		task.delay(5, function()
			chaseHint.Visible = false
		end)
	elseif not chasing and wasChasing then
		setDoorHighlights(false)
		chaseHint.Visible = false
	end
	wasChasing = chasing
end

-- La barra de paciencia baja suave entre actualizaciones del servidor
RunService.RenderStepped:Connect(function(dt)
	if panel.Visible then
		local chasing = lastState and lastState.Chase
		if not chasing then
			patienceTarget = math.max(0, patienceTarget - dt / Config.DecisionTime)
		end
		patienceShown = patienceShown + (patienceTarget - patienceShown) * math.min(1, dt * 8)
		patienceFill.Size = UDim2.new(math.clamp(patienceShown, 0, 1), 0, 1, 0)
		local p = patienceShown
		patienceFill.BackgroundColor3 = if p > 0.5 then Color3.fromRGB(120, 210, 120)
			elseif p > Config.ImpatientAt then Color3.fromRGB(235, 190, 80)
			else Color3.fromRGB(225, 85, 70)
	end
end)

task.spawn(function()
	while true do
		task.wait(0.5)
		updateHints()
	end
end)

---------------------------------------------------------------------
-- Estado del juego que manda el servidor
---------------------------------------------------------------------
Remotes.State.OnClientEvent:Connect(function(state)
	lastState = state
	if state.Phase == "Night" and nightStartedAt == nil then
		nightStartedAt = os.clock()
	elseif state.Phase ~= "Night" then
		nightStartedAt = nil
	end
	updateChase(state)
	clockLabel.Text = (state.Clock ~= "" and state.Clock) or "--:--"
	if state.Phase == "Lobby" then
		nightLabel.Text = "Lobby"
		local bank = state.Bank and state.Bank[myId]
		coinsLabel.Text = bank and ("Saved " .. bank) or "Coins 0"
	else
		nightLabel.Text = "Night " .. math.max(state.Night, 1) .. "/" .. state.TotalNights
		coinsLabel.Text = "Coins " .. state.Coins
	end
	messageLabel.Text = state.Message or ""

	local caught = state.Caught and state.Caught[myId] == true
	local inNight = state.Phase == "Night" and not caught
	bookButton.Visible = inNight
	reportButton.Visible = inNight
	lightButton.Visible = inNight
	batteryBack.Visible = inNight
	if not inNight then
		report.Visible = false
	end

	local bookWasOpen = book.Visible
	book.Visible = state.BookHolder == myId and state.Phase == "Night"
	if book.Visible and not bookWasOpen then
		Sounds.Play("PageFlip")
	end
	if state.BookHolderName and state.BookHolder ~= myId and inNight then
		bookHolderLabel.Text = state.BookHolderName .. " has the book"
	else
		bookHolderLabel.Text = ""
	end

	local battery = (state.Battery and state.Battery[myId]) or 100
	batteryFill.Size = UDim2.new(math.clamp(battery / 100, 0, 1), 0, 1, 0)
	local lightOn = state.Light and state.Light[myId]
	lightButton.BackgroundColor3 = if lightOn then Color3.fromRGB(200, 170, 60) else Color3.fromRGB(90, 90, 60)
	lightButton.Text = if battery <= 0 then "No battery" else "Flashlight (F)"

	if inNight and state.Customer then
		local c = state.Customer
		if not panel.Visible or customerLine.Text ~= c.Line then
			patienceShown = c.Patience or 1
		end
		panel.Visible = true
		customerLine.Text = c.Line
		sellButton.Text = c.SellText or "Sell"
		asideLabel.Text = if c.Aside then ("\"" .. c.Aside .. "\"") else ""
		findLabel.Text = if c.Location then ("Find it: " .. c.Location) else ""
		patienceTarget = c.Patience or 1
	else
		panel.Visible = false
	end

	local held = state.Held and state.Held[myId]
	holdingLabel.Text = "Holding: " .. (held or "nothing")

	updateSpectate()
end)
