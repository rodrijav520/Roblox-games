-- UIController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UIController
-- Crea toda la interfaz por codigo: reloj, errores, monedas, cuaderno, botones y sustos.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local DARK = Color3.fromRGB(20, 22, 30)
local PAPER = Color3.fromRGB(245, 238, 215)
local INK = Color3.fromRGB(35, 30, 25)
local WHITE = Color3.fromRGB(240, 240, 240)

local gui = Instance.new("ScreenGui")
gui.Name = "GameUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.Parent = playerGui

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
-- Barra superior: reloj, errores, monedas
---------------------------------------------------------------------
local top = make("Frame", {
	Size = UDim2.new(0, 480, 0, 44),
	Position = UDim2.new(0.5, -240, 0, 8),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
}, gui)
corner(top, 10)

local clockLabel = label(top, {Size = UDim2.new(0.28, 0, 1, -12), Position = UDim2.new(0.03, 0, 0, 6), Text = "--:--"})
local strikesLabel = label(top, {Size = UDim2.new(0.32, 0, 1, -12), Position = UDim2.new(0.35, 0, 0, 6), Text = "Mistakes 0/3", TextColor3 = Color3.fromRGB(255, 120, 110)})
local coinsLabel = label(top, {Size = UDim2.new(0.26, 0, 1, -12), Position = UDim2.new(0.71, 0, 0, 6), Text = "Coins 0", TextColor3 = Color3.fromRGB(255, 215, 90)})

local messageLabel = label(gui, {
	Size = UDim2.new(0, 600, 0, 30),
	Position = UDim2.new(0.5, -300, 0, 58),
	Font = Enum.Font.Gotham,
	TextStrokeTransparency = 0.4,
})

---------------------------------------------------------------------
-- Panel de la ventanilla: lo que pide el cliente y los botones
---------------------------------------------------------------------
local panel = make("Frame", {
	Size = UDim2.new(0, 520, 0, 130),
	Position = UDim2.new(0.5, -260, 1, -140),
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
local holdingLabel = label(panel, {
	Size = UDim2.new(1, -20, 0, 20),
	Position = UDim2.new(0, 10, 0, 56),
	Font = Enum.Font.Gotham,
	TextColor3 = Color3.fromRGB(180, 200, 255),
	Text = "Holding: nothing",
})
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
-- Botones laterales
---------------------------------------------------------------------
local bookButton = button(gui, "Tab Book (Q)", Color3.fromRGB(140, 110, 60), {
	Size = UDim2.new(0, 170, 0, 42),
	Position = UDim2.new(0, 12, 0.5, -50),
})
local reportButton = button(gui, "Report (R)", Color3.fromRGB(70, 80, 120), {
	Size = UDim2.new(0, 170, 0, 42),
	Position = UDim2.new(0, 12, 0.5, 2),
})

---------------------------------------------------------------------
-- Cuaderno del fiado (The Tab Book)
---------------------------------------------------------------------
local book = make("Frame", {
	Size = UDim2.new(0, 360, 0, 420),
	Position = UDim2.new(0, 195, 0.5, -210),
	BackgroundColor3 = PAPER,
	Visible = false,
}, gui)
corner(book, 10)

local bookTitle = label(book, {Size = UDim2.new(1, -20, 0, 36), Position = UDim2.new(0, 10, 0, 10), TextColor3 = INK})
local pageNumber = label(book, {Size = UDim2.new(1, -20, 0, 18), Position = UDim2.new(0, 10, 0, 46), TextColor3 = Color3.fromRGB(120, 110, 90), Font = Enum.Font.Gotham})

local rows = {}
local ROW_NAMES = {"Shirt", "Pants", "Glasses", "Hat", "Pet", "Usually buys", "Owes"}
for i, name in ipairs(ROW_NAMES) do
	local y = 72 + (i - 1) * 40
	label(book, {
		Size = UDim2.new(0.45, -10, 0, 28),
		Position = UDim2.new(0, 14, 0, y),
		Text = name,
		TextColor3 = Color3.fromRGB(110, 95, 70),
		Font = Enum.Font.Gotham,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local value = label(book, {
		Size = UDim2.new(0.55, -40, 0, 28),
		Position = UDim2.new(0.45, 0, 0, y),
		TextColor3 = INK,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local swatch = make("Frame", {
		Size = UDim2.new(0, 22, 0, 22),
		Position = UDim2.new(1, -36, 0, y + 3),
		BorderSizePixel = 0,
		Visible = false,
	}, book)
	corner(swatch, 11)
	rows[name] = {Value = value, Swatch = swatch}
end

local prevButton = button(book, "<", Color3.fromRGB(140, 110, 60), {Size = UDim2.new(0, 50, 0, 36), Position = UDim2.new(0, 14, 1, -48)})
local nextButton = button(book, ">", Color3.fromRGB(140, 110, 60), {Size = UDim2.new(0, 50, 0, 36), Position = UDim2.new(1, -64, 1, -48)})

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
		["Owes"] = tostring(n.Owes),
	}
	for name, row in pairs(rows) do
		row.Value.Text = values[name]
		row.Swatch.Visible = false
	end
	rows["Shirt"].Swatch.BackgroundColor3 = Config.Colors[n.Shirt]
	rows["Shirt"].Swatch.Visible = true
	rows["Pants"].Swatch.BackgroundColor3 = Config.Colors[n.Pants]
	rows["Pants"].Swatch.Visible = true
end

prevButton.MouseButton1Click:Connect(function()
	page = page - 1
	if page < 1 then
		page = #Config.Neighbors
	end
	showPage()
end)
nextButton.MouseButton1Click:Connect(function()
	page = page + 1
	if page > #Config.Neighbors then
		page = 1
	end
	showPage()
end)
showPage()

---------------------------------------------------------------------
-- Reporte de anomalias
---------------------------------------------------------------------
local report = make("Frame", {
	Size = UDim2.new(0, 320, 0, 60 + #Config.Anomalies * 46),
	Position = UDim2.new(0, 195, 0.5, -120),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.1,
	Visible = false,
}, gui)
corner(report, 10)
label(report, {Size = UDim2.new(1, -20, 0, 34), Position = UDim2.new(0, 10, 0, 8), Text = "What looks strange?"})

for i, anomaly in ipairs(Config.Anomalies) do
	local b = button(report, anomaly.Name, Color3.fromRGB(60, 66, 90), {
		Size = UDim2.new(1, -20, 0, 38),
		Position = UDim2.new(0, 10, 0, 48 + (i - 1) * 46),
		Font = Enum.Font.Gotham,
	})
	b.MouseButton1Click:Connect(function()
		Remotes.ReportAnomaly:FireServer(anomaly.Id)
		report.Visible = false
	end)
end

local function toggleBook()
	book.Visible = not book.Visible
	if book.Visible then
		report.Visible = false
	end
end
local function toggleReport()
	report.Visible = not report.Visible
	if report.Visible then
		book.Visible = false
	end
end
bookButton.MouseButton1Click:Connect(toggleBook)
reportButton.MouseButton1Click:Connect(toggleReport)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.Q then
		toggleBook()
	elseif input.KeyCode == Enum.KeyCode.R then
		toggleReport()
	end
end)

---------------------------------------------------------------------
-- Avisos personales
---------------------------------------------------------------------
local toast = label(gui, {
	Size = UDim2.new(0, 480, 0, 34),
	Position = UDim2.new(0.5, -240, 1, -190),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.2,
	Font = Enum.Font.Gotham,
	Visible = false,
})
corner(toast, 8)
local toastToken = 0
Remotes.Notify.OnClientEvent:Connect(function(text)
	toastToken = toastToken + 1
	local myToken = toastToken
	toast.Text = text
	toast.Visible = true
	task.delay(2.5, function()
		if toastToken == myToken then
			toast.Visible = false
		end
	end)
end)

---------------------------------------------------------------------
-- Susto: pantalla oscura con el ojo de Mr. Bag (corto, sin sangre)
---------------------------------------------------------------------
local scare = make("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.fromRGB(5, 5, 8),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 50,
}, gui)
local eye = make("Frame", {
	Size = UDim2.new(0, 220, 0, 220),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	BackgroundColor3 = Color3.fromRGB(235, 235, 225),
	ZIndex = 51,
}, scare)
corner(eye, 110)
local pupil = make("Frame", {
	Size = UDim2.new(0, 70, 0, 70),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	BackgroundColor3 = Color3.fromRGB(15, 15, 15),
	ZIndex = 52,
}, eye)
corner(pupil, 35)

Remotes.Scare.OnClientEvent:Connect(function()
	scare.Visible = true
	scare.BackgroundTransparency = 0
	eye.Size = UDim2.new(0, 60, 0, 60)
	TweenService:Create(eye, TweenInfo.new(0.25, Enum.EasingStyle.Back), {Size = UDim2.new(0, 260, 0, 260)}):Play()
	task.wait(1.1)
	TweenService:Create(scare, TweenInfo.new(0.4), {BackgroundTransparency = 1}):Play()
	task.wait(0.4)
	scare.Visible = false
end)

---------------------------------------------------------------------
-- Estado del juego que manda el servidor
---------------------------------------------------------------------
Remotes.State.OnClientEvent:Connect(function(state)
	clockLabel.Text = (state.Clock ~= "" and state.Clock) or "--:--"
	strikesLabel.Text = "Mistakes " .. state.Strikes .. "/" .. state.MaxStrikes
	coinsLabel.Text = "Coins " .. state.Coins
	messageLabel.Text = state.Message or ""

	local inNight = state.Phase == "Night"
	bookButton.Visible = inNight
	reportButton.Visible = inNight
	if not inNight then
		book.Visible = false
		report.Visible = false
	end

	if inNight and state.Customer then
		panel.Visible = true
		customerLine.Text = state.Customer.Line
	else
		panel.Visible = false
	end

	local held = state.Held and state.Held[tostring(player.UserId)]
	holdingLabel.Text = "Holding: " .. (held or "nothing")
end)
