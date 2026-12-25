-- ShopController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > ShopController
-- Menu lateral del lobby (Shop, Daily reward, Get 2x Coins), ventana de la tienda, recompensa diaria,
-- ofrecimiento de vida extra al ser atrapado, "Revive a Friend", la camara de la puerta (C) y la lupa (V): solo un
-- icono, y solo cuando se tienen. Tambien acorta las tareas con la mejora Quick Hands. Todo se esconde durante las cinematicas.
-- Todo el texto va en ingles.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")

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
local LEATHER = Color3.fromRGB(74, 46, 30)
local BTN = Color3.fromRGB(78, 84, 100)
local BTN_ROBUX = Color3.fromRGB(46, 112, 72)

local screen = Instance.new("ScreenGui")
screen.Name = "ShopUI"
screen.ResetOnSpawn = false
screen.DisplayOrder = 10
Common.SafeGui(screen) -- respeta la barra de Roblox y las muescas
screen.Parent = playerGui
game:GetService("Players").LocalPlayer:GetAttributeChangedSignal("InSiege"):Connect(function()
	screen.Enabled = game:GetService("Players").LocalPlayer:GetAttribute("InSiege") ~= true
end)

-- Todo vive en "gui", un marco con la escala de la pantalla (igual que GameUI: mismas zonas de Common.Zones)
local gui = make("Frame", {Name = "Root", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0)}, screen)
local uiScale = make("UIScale", {Scale = 1}, gui)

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
	return root ~= nil and (root.Position - Config.Lobby.Origin).Magnitude < Config.Lobby.Radius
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

-- Quien te atrapo, para el titulo del ofrecimiento de vida extra
local caughtBy = "MrBag"
Remotes:WaitForChild("Scare").OnClientEvent:Connect(function(kind, who)
	if kind == "caught" then
		caughtBy = who or "MrBag"
	end
end)

local function inCinematic()
	return player:GetAttribute("InCinematic") == true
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
local menuList = make("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Left}, menu)

local function menuButton(text, order)
	local b = Common.button(menu, text, LEATHER, {Size = UDim2.new(0, 64, 0, 58), TextSize = 14, TextColor3 = Color3.fromRGB(246, 234, 206), LayoutOrder = order})
	stroke(b, Color3.fromRGB(206, 152, 52), 2, 0.2)
	Common.fit(b, 12, 16)
	return b
end

local shopButton = menuButton("SHOP", 1)
local dailyButton = menuButton("DAILY", 2)
local inviteButton = menuButton("INVITE", 4)
inviteButton.Visible = false
Common.BindInvite(inviteButton)
local boostButton = Common.button(menu, "Get 2x Coins", Color3.fromRGB(150, 112, 30), {Size = UDim2.new(0, 124, 0, 46), TextSize = 16, LayoutOrder = 3})
Common.fit(boostButton, 12, 16)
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
		shop:Open()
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
local updatePerks -- se arma mas abajo

-- El precio que ve cada quien sale de su propia cuenta: Roblox puede cobrar distinto segun el pais
local myPrices = {}
task.spawn(function()
	for _, e in ipairs(Config.Shop.Robux) do
		local id = (if e.Kind == "Pass" then Config.Monetization.Passes else Config.Monetization.Products)[e.Key] or 0
		if id > 0 then
			local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, id,
				if e.Kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
			if ok and tonumber(info.PriceInRobux) then
				myPrices[e.Key] = tonumber(info.PriceInRobux)
			elseif not ok then
				warn("[ShopController] precio de " .. e.Key .. ": " .. tostring(info))
			end
		end
	end
	if data then
		for key, price in pairs(myPrices) do
			data.Prices[key] = price
		end
		shop:Update(data)
	end
end)

Remotes:WaitForChild("ShopData").OnClientEvent:Connect(function(d)
	d.Prices = d.Prices or {}
	for key, price in pairs(myPrices) do
		d.Prices[key] = price
	end
	data = d
	dataAt = os.clock()
	shop:Update(d)
	daily:Update(d)
	refreshMenu()
	if updatePerks then
		updatePerks()
	end
	-- La recompensa diaria se abre sola al entrar al lobby si hay una disponible
	-- (en la primera visita no: primero que conozca el juego)
	if not autoOpened and player:GetAttribute("TutorialDone") and d.DailyAvailable and d.CanTransact and shopAllowed() and phase() ~= "Night" then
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
	shop:Open()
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
local offerTitle = label(offerPanel, {Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 0, 8), Text = "", Font = Common.UI_BOLD, TextSize = 22, TextWrapped = false, ZIndex = 31})
Common.fit(offerTitle, 12, 22)
-- La oferta llega antes que el aviso de quien te atrapo: cuando se sabe, se corrige el nombre
Remotes.Scare.OnClientEvent:Connect(function(kind, who)
	if kind == "caught" then
		offerTitle.Text = string.format("%s got you!", Config.MonsterName(who or "MrBag"))
	end
end)
local offerText = label(offerPanel, {Size = UDim2.new(1, -20, 0, 22), Position = UDim2.new(0, 10, 0, 38), Text = "Come back now with an Extra Life.", TextSize = 16, TextColor3 = Color3.fromRGB(200, 200, 208), TextWrapped = false, ZIndex = 31})
Common.fit(offerText, 12, 16)
local timerBack = make("Frame", {Size = UDim2.new(1, -24, 0, 6), Position = UDim2.new(0, 12, 0, 66), BackgroundColor3 = Color3.fromRGB(50, 50, 58), BorderSizePixel = 0, ZIndex = 31}, offerPanel)
corner(timerBack, 3)
local timerFill = make("Frame", {Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(200, 60, 50), BorderSizePixel = 0, ZIndex = 32}, timerBack)
corner(timerFill, 3)
local reviveButton = Common.button(offerPanel, "Revive now", BTN_ROBUX, {Size = UDim2.new(0.6, -16, 0, 44), Position = UDim2.new(0, 12, 1, -56), TextSize = 17, ZIndex = 31})
local declineButton = Common.button(offerPanel, "No thanks", BTN, {Size = UDim2.new(0.4, -16, 0, 44), Position = UDim2.new(0.6, 4, 1, -56), TextSize = 16, ZIndex = 31})
Common.fit(reviveButton, 12, 17)
Common.fit(declineButton, 12, 16)

-- Cuando ya paso el ofrecimiento queda un boton chico mientras sigas atrapado
local chip = Common.button(gui, "Extra Life", BTN_ROBUX, {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -90),
	Size = UDim2.new(0, 150, 0, 40),
	TextSize = 16,
	Visible = false,
	ZIndex = 30,
})
Common.fit(chip, 12, 16)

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
-- Mientras se ofrece revivir no se muestra nada mas (UIController lee este atributo)
offerPanel:GetPropertyChangedSignal("Visible"):Connect(function()
	player:SetAttribute("OfferOpen", offerPanel.Visible)
end)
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
		offerTitle.Text = string.format("%s got you!", Config.MonsterName(caughtBy))
		offerText.Text = "Come back now with an Extra Life."
		reviveButton.Text = offerButtonText()
		-- Primero el susto completo (atributo InScare de UIController); la tarjeta no le tapa la cara al monstruo
		task.spawn(function()
			local limit = os.clock() + 2.5
			task.wait(0.15)
			while player:GetAttribute("InScare") and os.clock() < limit do
				task.wait()
			end
			if offerData == o then
				offerPanel.Visible = true
			end
		end)
	elseif o.Type == "Close" then
		offerPanel.Visible = false
		waitingPurchase = false
		offerData = nil
	end
end)

---------------------------------------------------------------------
-- "Revive a Friend": un boton por companero atrapado
---------------------------------------------------------------------
-- A la izquierda de la columna de botones, mas abajo que el hueco de mensajes
local friendBox = make("Frame", {
	Name = "FriendRevive",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -90, 0, 90),
	Size = UDim2.new(0, 112, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
make("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Right}, friendBox)
local friendButtons = {}

-- El cuaderno ocupa casi toda la pantalla: nada se dibuja encima
local function bookOpen()
	return lastState ~= nil and lastState.BookOpen ~= nil and lastState.BookOpen[myId] == true
end

local function refreshFriends()
	local wanted = {}
	-- Sin revivires guardados y sin poder comprarlos, el boton no serviria de nada
	local canRevive = data ~= nil and ((data.Boosts and data.Boosts.FriendRevives or 0) > 0 or (data.Buyable and data.Buyable.ReviveFriend) == true)
	if canRevive and inNight() and lastState and lastState.Caught then
		for idStr in pairs(lastState.Caught) do
			local target = Players:GetPlayerByUserId(tonumber(idStr) or 0)
			if target and target ~= player and not target:GetAttribute("FriendRevived") then
				wanted[idStr] = target
			end
		end
	end
	-- Celular: como mucho dos botones (primero los que ya estaban)
	if Common.Z.Compact then
		local ids = {}
		for idStr in pairs(wanted) do
			table.insert(ids, idStr)
		end
		table.sort(ids, function(a, b)
			local oldA, oldB = friendButtons[a] ~= nil, friendButtons[b] ~= nil
			if oldA ~= oldB then
				return oldA
			end
			return a < b
		end)
		for i = 3, #ids do
			wanted[ids[i]] = nil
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
			b = Common.button(friendBox, "", Color3.fromRGB(110, 54, 48), {Size = UDim2.new(1, 0, 0, Common.Z.SideBtnH), TextSize = 14, ZIndex = 20})
			Common.fit(b, 12, 15)
			b.MouseButton1Click:Connect(function()
				send("ReviveFriend", target.UserId)
			end)
			friendButtons[idStr] = b
		end
		local have = data and data.Boosts and data.Boosts.FriendRevives or 0
		local price = data and data.Prices and data.Prices.ReviveFriend
		b.Text = if have > 0 then ("Revive " .. target.DisplayName .. " (" .. have .. " left)") else ("Revive " .. target.DisplayName .. (price and ("  R$ " .. price) or ""))
	end
	friendBox.Visible = next(friendButtons) ~= nil and not bookOpen()
end

---------------------------------------------------------------------
-- Camara de la puerta (C): un icono a la izquierda del boton del libro, solo cuando se tiene y quedan usos
---------------------------------------------------------------------
local cameraButton = make("TextButton", {
	Name = "GateCamera",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -70, 0, 4),
	Size = UDim2.fromOffset(46, 46),
	BackgroundColor3 = Color3.fromRGB(46, 72, 92),
	BackgroundTransparency = 0.18,
	Text = "",
	Visible = false,
	ZIndex = 20,
}, gui)
corner(cameraButton, 10)
stroke(cameraButton, Color3.fromRGB(235, 225, 200), 1.5, 0.55)
local cameraIcon = Common.icon(cameraButton, "camera", 26)
cameraIcon.AnchorPoint = Vector2.new(0.5, 0.5)
cameraIcon.Position = UDim2.fromScale(0.5, 0.5)

---------------------------------------------------------------------
-- Lupa (V): al lado de la camara, con los usos que quedan
---------------------------------------------------------------------
local lensButton = make("TextButton", {
	Name = "Magnifier",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -122, 0, 4),
	Size = UDim2.fromOffset(46, 46),
	BackgroundColor3 = Color3.fromRGB(116, 78, 26),
	BackgroundTransparency = 0.18,
	Text = "",
	Visible = false,
	ZIndex = 20,
}, gui)
corner(lensButton, 10)
stroke(lensButton, Color3.fromRGB(255, 215, 90), 1.5, 0.35)
local lensIcon = Common.icon(lensButton, "report", 34, GOLD)
lensIcon.AnchorPoint = Vector2.new(0.5, 0.5)
lensIcon.Position = UDim2.fromScale(0.5, 0.5)
local lensCount = label(lensButton, {AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 4, 1, 4), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(142, 34, 26), Font = Common.UI_BOLD, TextSize = 13, TextWrapped = false, ZIndex = 30})
corner(lensCount, 10)
---------------------------------------------------------------------
-- Bandeja (solo celular): los articulos comprados no ocupan otra columna. Un boton chico con contador, debajo de la
-- columna, abre los iconos hacia la izquierda; se cierra al usar uno o a los pocos segundos.
---------------------------------------------------------------------
local TRAY_TIME = 4
local tray = {Open = false, Token = 0, Camera = false, Lens = false}
do
	local button = make("TextButton", {
		Name = "PerkTray",
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(46, 46),
		BackgroundTransparency = 1,
		Text = "",
		Visible = false,
		ZIndex = 20,
	}, gui)
	local face = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(36, 36),
		BackgroundColor3 = Common.PLATE,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		ZIndex = 21,
	}, button)
	corner(face, 18)
	stroke(face, Common.BRASS, 1.5, Common.BRASS_ALPHA)
	-- Cuatro cuadritos: "mis cosas"
	for i = 0, 3 do
		local square = make("Frame", {
			Position = UDim2.fromOffset(10 + (i % 2) * 9, 10 + (i // 2) * 9),
			Size = UDim2.fromOffset(7, 7),
			BackgroundColor3 = Common.CREAM,
			BorderSizePixel = 0,
			ZIndex = 22,
		}, face)
		corner(square, 2)
	end
	local count = label(button, {AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 0, 1, 0), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(142, 34, 26), Font = Common.UI_BOLD, TextSize = 13, TextWrapped = false, ZIndex = 30})
	corner(count, 10)
	tray.Button, tray.Count = button, count
end

local function closeTray()
	if tray.Open then
		tray.Open = false
		updatePerks()
	end
end

local function openTray()
	tray.Open = true
	tray.Token += 1
	local token = tray.Token
	updatePerks()
	-- Los iconos salen desde la bandeja hacia la izquierda
	for _, b in ipairs({cameraButton, lensButton}) do
		if b.Visible and not GuiService.ReducedMotionEnabled then
			local goal = b.Position
			b.Position = tray.Button.Position
			TweenService:Create(b, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = goal}):Play()
		end
	end
	task.delay(TRAY_TIME, function()
		if tray.Token == token then
			closeTray()
		end
	end)
end

tray.Button.Activated:Connect(function()
	if tray.Open then
		closeTray()
	else
		openTray()
	end
end)

-- Usar un articulo (boton o tecla): la bandeja se cierra sola
local function usePerk(action)
	send(action)
	closeTray()
end
cameraButton.Activated:Connect(function()
	usePerk("Camera")
end)
lensButton.Activated:Connect(function()
	usePerk("Magnifier")
end)

function updatePerks()
	-- El titulo propio tapa la ventanilla: en la noche solo lo ven los demas
	local tag = player.Character and player.Character:FindFirstChild("HeadTag")
	if tag and tag:IsA("BillboardGui") then
		tag.Enabled = not inNight()
	end
	local free = inNight() and not bookOpen()
	local cameraUses = data and data.CameraLeft or 0
	local uses = data and data.MagnifierLeft or 0
	tray.Camera = free and cameraUses > 0
	tray.Lens = free and uses > 0
	lensCount.Text = tostring(uses)
	local Z = Common.Z
	local side = Z.Margin + Z.ColW + 6
	lensButton.Size = UDim2.fromOffset(Z.BtnH, Z.BtnH)
	cameraButton.Size = UDim2.fromOffset(Z.BtnH, Z.BtnH)
	if not Z.Compact then
		tray.Button.Visible = false
		tray.Open = false
		cameraButton.Visible = tray.Camera
		lensButton.Visible = tray.Lens
		cameraButton.Position = UDim2.new(1, -side, 0, Z.ColTop)
		-- Sin camara, la lupa ocupa su lugar
		local shift = if tray.Camera then Z.BtnH + 6 else 0
		lensButton.Position = UDim2.new(1, -(side + shift), 0, Z.ColTop)
		return
	end
	-- Celular: en una persecucion la bandeja tambien se esconde
	local chase = lastState ~= nil and lastState.Chase == true
	local any = (tray.Camera or tray.Lens) and not chase
	if not any then
		tray.Open = false
	end
	local y = Z.ColTop + (Z.BtnH + Z.BtnGap) * 2 -- a la izquierda de la linterna: debajo chocaba con el boton de saltar
	tray.Button.Visible = any
	tray.Button.Position = UDim2.new(1, -side, 0, y)
	side += Z.BtnH + Z.BtnGap
	tray.Count.Text = tostring((if tray.Camera then cameraUses else 0) + (if tray.Lens then uses else 0))
	cameraButton.Visible = tray.Open and tray.Camera
	lensButton.Visible = tray.Open and tray.Lens
	cameraButton.Position = UDim2.new(1, -side, 0, y)
	lensButton.Position = UDim2.new(1, -(side + (if tray.Camera then Z.BtnH + Z.BtnGap else 0)), 0, y)
end

-- Quick Hands: cada quien acorta su propio boton de mantener (el servidor sigue decidiendo si la tarea cuenta)
ProximityPromptService.PromptShown:Connect(function(prompt)
	if prompt.Name == "ChorePrompt" and data and data.Owned and data.Owned.QuickHands and not prompt:GetAttribute("Quick") then
		prompt:SetAttribute("Quick", true)
		prompt.HoldDuration *= Config.Monetization.QuickHands
	end
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not inNight() or inCinematic() then
		return
	end
	if (input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.DPadUp) and tray.Camera then
		usePerk("Camera")
	elseif (input.KeyCode == Enum.KeyCode.V or input.KeyCode == Enum.KeyCode.DPadDown) and tray.Lens then
		usePerk("Magnifier")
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

local function applyCinematic()
	screen.Enabled = not inCinematic()
end
player:GetAttributeChangedSignal("InCinematic"):Connect(applyCinematic)
applyCinematic()

---------------------------------------------------------------------
-- Acomodo segun la pantalla (mismas zonas que GameUI)
--   menu: PC a la izquierda al medio; celular arriba a la izquierda (el joystick queda libre)
--   camara: a la izquierda de la columna de botones; revivir amigos: debajo de ella
--   oferta de vida extra y boton "Extra Life": abajo al centro, justo encima de la barra de espectador
---------------------------------------------------------------------
local function layout()
	local vp = screen.AbsoluteSize
	if vp.X < 10 or vp.Y < 10 then
		return
	end
	local Z = Common.Zones(vp)
	uiScale.Scale = Z.Scale
	gui.Size = UDim2.new(1 / Z.Scale, 0, 1 / Z.Scale, 0)
	Common.SetZones(Z)
	local c = Z.Compact

	-- Menu del lobby
	if c then
		menu.Position = UDim2.new(0, Z.Margin, 0, Z.Margin)
		menu.Size = UDim2.new(0, 104, 0, 142)
		menuList.Padding = UDim.new(0, 5)
		shopButton.Size = UDim2.new(0, 104, 0, 44)
		dailyButton.Size = UDim2.new(0, 104, 0, 44)
		boostButton.Size = UDim2.new(0, 104, 0, 44)
	else
		menu.Position = UDim2.new(0, 10, 0.5, -95)
		menu.Size = UDim2.new(0, 124, 0, 190)
		menuList.Padding = UDim.new(0, 8)
		shopButton.Size = UDim2.new(0, 64, 0, 58)
		dailyButton.Size = UDim2.new(0, 64, 0, 58)
		boostButton.Size = UDim2.new(0, 124, 0, 46)
	end
	boostButton.TextSize = if c then 13 else 16

	-- Camara y revivir
	local side = Z.Margin + Z.ColW + 6
	updatePerks()
	refreshFriends()
	-- En celular revivir va arriba, junto a la columna (la bandeja queda mas abajo)
	friendBox.Position = UDim2.new(1, -side, 0, if Z.Compact then Z.ColTop else Z.SlotY + 56)
	friendBox.Size = UDim2.new(0, Z.SideW, 0, 0)
	for _, b in pairs(friendButtons) do
		b.Size = UDim2.new(1, 0, 0, Z.SideBtnH)
	end

	-- Oferta de vida extra (encima de la barra de espectador)
	local above = Z.Bottom + Z.SpecH + 8
	offerPanel.Position = UDim2.new(0.5, 0, 1, -above)
	chip.Position = UDim2.new(0.5, 0, 1, -above)
	if c then
		offerPanel.Size = UDim2.new(0, math.min(360, Z.W - 2 * (Z.ColW + 24)), 0, 108)
		offerTitle.Position, offerTitle.Size = UDim2.new(0, 10, 0, 4), UDim2.new(1, -20, 0, 22)
		offerText.Position, offerText.Size = UDim2.new(0, 10, 0, 27), UDim2.new(1, -20, 0, 18)
		timerBack.Position = UDim2.new(0, 12, 0, 49)
		reviveButton.Size = UDim2.new(0.6, -16, 0, 44)
		reviveButton.Position = UDim2.new(0, 12, 1, -50)
		declineButton.Size = UDim2.new(0.4, -16, 0, 44)
		declineButton.Position = UDim2.new(0.6, 4, 1, -50)
		chip.Size = UDim2.new(0, 190, 0, 44)
	else
		offerPanel.Size = UDim2.new(0, 380, 0, 150)
		offerTitle.Position, offerTitle.Size = UDim2.new(0, 10, 0, 8), UDim2.new(1, -20, 0, 28)
		offerText.Position, offerText.Size = UDim2.new(0, 10, 0, 38), UDim2.new(1, -20, 0, 22)
		timerBack.Position = UDim2.new(0, 12, 0, 66)
		reviveButton.Size = UDim2.new(0.6, -16, 0, 44)
		reviveButton.Position = UDim2.new(0, 12, 1, -56)
		declineButton.Size = UDim2.new(0.4, -16, 0, 44)
		declineButton.Position = UDim2.new(0.6, 4, 1, -56)
		chip.Size = UDim2.new(0, 220, 0, 40)
	end
end

screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
Common.OnInputKindChanged(layout)
layout()
refreshMenu()
