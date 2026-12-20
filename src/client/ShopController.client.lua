-- ShopController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > ShopController
-- Menu lateral del lobby (Shop, Daily reward, Get 2x Coins), ventana de la tienda, recompensa diaria,
-- ofrecimiento de vida extra al ser atrapado, "Revive a Friend" y las ventajas de la noche (V = Reveal, C = camara).
-- Todo el texto va en ingles.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UI = script.Parent:WaitForChild("UI")
local Common = require(UI:WaitForChild("Common"))
local Shop = require(UI:WaitForChild("Shop"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local myId = tostring(player.UserId)

local make, corner, stroke, label = Common.make, Common.corner, Common.stroke, Common.label

local GOLD = Color3.fromRGB(255, 215, 90)
local DARK = Color3.fromRGB(24, 26, 34)
local BTN = Color3.fromRGB(78, 84, 100)
local BTN_ROBUX = Color3.fromRGB(46, 112, 72)

local gui = Instance.new("ScreenGui")
gui.Name = "ShopUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.IgnoreGuiInset = false
gui.Parent = playerGui

local ShopAction = Remotes:WaitForChild("ShopAction")
local function send(action, a, b)
	ShopAction:FireServer(action, a, b)
end

local shop = Shop.new(gui, send)
local daily = Shop.newDaily(gui, send)

local data = nil            -- ultimo ShopData
local dataAt = 0            -- os.clock() cuando llego (para contar el 2x)
local lastState = nil       -- ultimo State
local offerData = nil       -- ultimo Offer de vida extra
local offerEnds = 0
local waitingPurchase = false
local autoOpened = false

---------------------------------------------------------------------
-- Donde estamos
---------------------------------------------------------------------
local function nearLobby()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - Config.Lobby.Origin).Magnitude < 90
end

local function phase()
	return lastState and lastState.Phase or nil
end

-- El menu y las tiendas solo estan en el lobby y entre noches, nunca durante la noche ni la lectura de reglas
local function shopAllowed()
	local ph = phase()
	if ph == "Lobby" or ph == "Intermission" or ph == "Won" or ph == "Lost" then
		return true
	end
	return nearLobby()
end

local function inNight()
	return phase() == "Night" and not (lastState and lastState.Caught and lastState.Caught[myId])
end

local function amCaught()
	return lastState ~= nil and lastState.Caught ~= nil and lastState.Caught[myId] == true and phase() == "Night"
end

---------------------------------------------------------------------
-- Menu lateral
---------------------------------------------------------------------
local menu = make("Frame", {
	Name = "SideMenu",
	Size = UDim2.new(0, 124, 0, 190),
	Position = UDim2.new(0, 10, 0.5, -95),
	BackgroundTransparency = 1,
}, gui)
make("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Left}, menu)

local function menuButton(text, order)
	local b = Common.button(menu, text, DARK, {Size = UDim2.new(0, 64, 0, 58), TextSize = 14, LayoutOrder = order})
	b.BackgroundTransparency = 0.1
	stroke(b, Color3.fromRGB(110, 96, 70), 2, 0.2)
	return b
end

local shopButton = menuButton("SHOP", 1)
local dailyButton = menuButton("DAILY", 2)
local boostButton = Common.button(menu, "Get 2x Coins", Color3.fromRGB(150, 112, 30), {Size = UDim2.new(0, 124, 0, 46), TextSize = 16, LayoutOrder = 3})
stroke(boostButton, GOLD, 2, 0.1)

local dot = make("Frame", {
	Size = UDim2.new(0, 14, 0, 14),
	Position = UDim2.new(1, -8, 0, -4),
	BackgroundColor3 = Color3.fromRGB(200, 40, 36),
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 5,
}, dailyButton)
corner(dot, 7)

shopButton.MouseButton1Click:Connect(function()
	if shop:IsOpen() then
		shop:Close()
	else
		daily:Close()
		send("RequestData")
		shop:Open("Robux")
	end
end)
dailyButton.MouseButton1Click:Connect(function()
	if daily:IsOpen() then
		daily:Close()
	else
		shop:Close()
		send("RequestData")
		daily:Open()
	end
end)
boostButton.MouseButton1Click:Connect(function()
	send("Robux", "Boost2x")
end)

local function refreshMenu()
	local allowed = shopAllowed()
	menu.Visible = allowed
	if not allowed then
		shop:Close()
		daily:Close()
	end
	dot.Visible = data ~= nil and data.DailyAvailable == true
	local left = data and data.Boosts and data.Boosts.Coins2xLeft or 0
	left = left - (os.clock() - dataAt)
	if left > 0 then
		boostButton.Text = "2x Coins " .. Shop.FormatTime(left)
		boostButton.Visible = true
	else
		boostButton.Text = "Get 2x Coins"
		boostButton.Visible = data ~= nil and data.Buyable ~= nil and data.Buyable.Boost2x == true
	end
end

---------------------------------------------------------------------
-- Datos del servidor
---------------------------------------------------------------------
local perks -- se arma mas abajo
local updatePerks

Remotes:WaitForChild("ShopData").OnClientEvent:Connect(function(d)
	data = d
	dataAt = os.clock()
	shop:Update(d)
	daily:Update(d)
	refreshMenu()
	if updatePerks then
		updatePerks()
	end
	-- La recompensa diaria se abre sola al entrar al lobby si hay una disponible
	if not autoOpened and d.DailyAvailable and d.CanTransact and shopAllowed() and phase() ~= "Night" then
		autoOpened = true
		task.delay(2.5, function()
			if shopAllowed() and not shop:IsOpen() and data and data.DailyAvailable then
				daily:Open()
			end
		end)
	end
end)

Remotes:WaitForChild("OpenShop").OnClientEvent:Connect(function()
	daily:Close()
	send("RequestData")
	shop:Open("Robux")
end)

task.spawn(function()
	-- Pide los datos cuando el perfil ya cargo (el servidor tambien los manda solo)
	local waited = 0
	while not player:GetAttribute("ProfileLoaded") and waited < 20 do
		task.wait(0.5)
		waited += 0.5
	end
	send("RequestData")
end)

---------------------------------------------------------------------
-- Vida extra al ser atrapado
---------------------------------------------------------------------
local offerPanel = make("Frame", {
	Name = "ExtraLifeOffer",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -90),
	Size = UDim2.new(0, 380, 0, 150),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.05,
	Visible = false,
	ZIndex = 30,
}, gui)
corner(offerPanel, 12)
stroke(offerPanel, Color3.fromRGB(150, 28, 24), 2, 0.1)
make("UISizeConstraint", {MaxSize = Vector2.new(420, 170)}, offerPanel)
label(offerPanel, {Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 0, 8), Text = "The Hollow Man got you!", Font = Common.UI_BOLD, TextSize = 22, ZIndex = 31})
local offerText = label(offerPanel, {Size = UDim2.new(1, -20, 0, 22), Position = UDim2.new(0, 10, 0, 38), Text = "Come back now with an Extra Life.", TextSize = 16, TextColor3 = Color3.fromRGB(200, 200, 208), ZIndex = 31})
local timerBack = make("Frame", {Size = UDim2.new(1, -24, 0, 6), Position = UDim2.new(0, 12, 0, 66), BackgroundColor3 = Color3.fromRGB(50, 50, 58), BorderSizePixel = 0, ZIndex = 31}, offerPanel)
corner(timerBack, 3)
local timerFill = make("Frame", {Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(200, 60, 50), BorderSizePixel = 0, ZIndex = 32}, timerBack)
corner(timerFill, 3)
local reviveButton = Common.button(offerPanel, "Revive now", BTN_ROBUX, {Size = UDim2.new(0.6, -16, 0, 44), Position = UDim2.new(0, 12, 1, -56), TextSize = 17, ZIndex = 31})
local declineButton = Common.button(offerPanel, "No thanks", BTN, {Size = UDim2.new(0.4, -16, 0, 44), Position = UDim2.new(0.6, 4, 1, -56), TextSize = 16, ZIndex = 31})

-- Cuando ya paso el ofrecimiento queda un boton chico mientras sigas atrapado
local chip = Common.button(gui, "Extra Life", BTN_ROBUX, {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -90),
	Size = UDim2.new(0, 150, 0, 40),
	TextSize = 16,
	Visible = false,
	ZIndex = 30,
})

-- Vidas extra guardadas: el dato mas nuevo es ShopData; Offer trae el de cuando te atraparon
local function credits()
	if data and data.Boosts then
		return data.Boosts.ExtraLives or 0
	end
	return offerData and offerData.Credits or 0
end

local function offerButtonText()
	if not offerData then
		return "Revive now"
	end
	if credits() > 0 then
		return string.format("Use Extra Life (%d)", credits())
	end
	local price = (data and data.Prices and data.Prices.ExtraLife) or offerData.Price
	return if price then ("Revive now  R$ " .. price) else "Revive now"
end

local function pressRevive()
	if credits() > 0 then
		send("UseExtraLife")
	else
		waitingPurchase = true
		offerText.Text = "Waiting for the purchase..."
		send("Robux", "ExtraLife")
	end
end
reviveButton.MouseButton1Click:Connect(pressRevive)
chip.MouseButton1Click:Connect(pressRevive)
declineButton.MouseButton1Click:Connect(function()
	offerPanel.Visible = false
	waitingPurchase = false
end)

Remotes:WaitForChild("Offer").OnClientEvent:Connect(function(o)
	if o.Type == "ExtraLife" then
		offerData = o
		offerEnds = os.clock() + (o.Seconds or 8)
		waitingPurchase = false
		offerText.Text = "Come back now with an Extra Life."
		reviveButton.Text = offerButtonText()
		offerPanel.Visible = true
	elseif o.Type == "Close" then
		offerPanel.Visible = false
		waitingPurchase = false
		offerData = nil
	end
end)

---------------------------------------------------------------------
-- "Revive a Friend": un boton por companero atrapado
---------------------------------------------------------------------
local friendBox = make("Frame", {
	Name = "FriendRevive",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -10, 0, 120),
	Size = UDim2.new(0, 210, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
make("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, friendBox)
local friendButtons = {}

local function refreshFriends()
	local wanted = {}
	if inNight() and lastState and lastState.Caught then
		for idStr in pairs(lastState.Caught) do
			local target = Players:GetPlayerByUserId(tonumber(idStr) or 0)
			if target and target ~= player then
				wanted[idStr] = target
			end
		end
	end
	for idStr, b in pairs(friendButtons) do
		if not wanted[idStr] then
			b:Destroy()
			friendButtons[idStr] = nil
		end
	end
	for idStr, target in pairs(wanted) do
		local b = friendButtons[idStr]
		if not b then
			b = Common.button(friendBox, "", Color3.fromRGB(110, 54, 48), {Size = UDim2.new(1, 0, 0, 42), TextSize = 14, ZIndex = 20})
			b.MouseButton1Click:Connect(function()
				send("ReviveFriend", target.UserId)
			end)
			friendButtons[idStr] = b
		end
		local have = data and data.Boosts and data.Boosts.FriendRevives or 0
		local price = data and data.Prices and data.Prices.ReviveFriend
		b.Text = if have > 0 then ("Revive " .. target.DisplayName .. " (" .. have .. " left)") else ("Revive " .. target.DisplayName .. (price and ("  R$ " .. price) or ""))
	end
	friendBox.Visible = next(friendButtons) ~= nil
end

---------------------------------------------------------------------
-- Ventajas de la noche: Reveal (V) y camara de la puerta (C)
---------------------------------------------------------------------
perks = make("Frame", {
	Name = "Perks",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 10, 1, -150),
	Size = UDim2.new(0, 150, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
make("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom}, perks)
local revealButton = Common.button(perks, "Reveal (V)", Color3.fromRGB(70, 60, 100), {Size = UDim2.new(1, 0, 0, 40), TextSize = 15, LayoutOrder = 1})
local cameraButton = Common.button(perks, "Gate Camera (C)", Color3.fromRGB(50, 80, 100), {Size = UDim2.new(1, 0, 0, 40), TextSize = 15, LayoutOrder = 2})
revealButton.MouseButton1Click:Connect(function()
	send("Reveal")
end)
cameraButton.MouseButton1Click:Connect(function()
	send("Camera")
end)

function updatePerks()
	local reveal = data and data.Boosts and data.Boosts.Reveal or 0
	local cam = data and data.CameraLeft or 0
	revealButton.Visible = reveal > 0
	revealButton.Text = "Reveal (V) x" .. reveal
	cameraButton.Visible = cam > 0
	perks.Visible = inNight() and (reveal > 0 or cam > 0)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not inNight() then
		return
	end
	if input.KeyCode == Enum.KeyCode.V and revealButton.Visible then
		send("Reveal")
	elseif input.KeyCode == Enum.KeyCode.C and cameraButton.Visible then
		send("Camera")
	end
end)

---------------------------------------------------------------------
-- Estado del juego y reloj
---------------------------------------------------------------------
Remotes:WaitForChild("State").OnClientEvent:Connect(function(state)
	local wasCaught = lastState ~= nil and lastState.Caught ~= nil and lastState.Caught[myId] == true
	lastState = state
	local nowCaught = state.Caught ~= nil and state.Caught[myId] == true
	if wasCaught and not nowCaught then
		-- Revivi: la camara vuelve a mi personaje (antes seguia al companero que miraba)
		offerPanel.Visible = false
		waitingPurchase = false
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local cam = workspace.CurrentCamera
		if hum and cam then
			cam.CameraSubject = hum
		end
	end
	if state.Phase ~= "Night" then
		offerPanel.Visible = false
	end
	refreshMenu()
	refreshFriends()
	updatePerks()
end)

RunService.Heartbeat:Connect(function()
	if offerPanel.Visible then
		local total = (offerData and offerData.Seconds) or 8
		local left = offerEnds - os.clock()
		timerFill.Size = UDim2.new(math.clamp(left / total, 0, 1), 0, 1, 0)
		reviveButton.Text = offerButtonText()
		if left <= 0 and not waitingPurchase then
			offerPanel.Visible = false
		end
	end
	local showChip = amCaught() and not offerPanel.Visible and offerData ~= nil and (credits() > 0 or offerData.Buyable == true)
	chip.Visible = showChip
	if showChip then
		chip.Text = offerButtonText()
	end
end)

task.spawn(function()
	while true do
		task.wait(1)
		refreshMenu()
	end
end)

player.CharacterAdded:Connect(function()
	task.wait(1)
	refreshMenu()
end)
refreshMenu()
