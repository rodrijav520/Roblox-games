-- MonetizationService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > MonetizationService
-- Compras con Robux (pases y productos), tienda con monedas, recompensa diaria, vida extra, revivir a un amigo,
-- impulso 2x, perro guardian, camara de la puerta y campanita. Los datos viven en PlayerService (perfil guardado).
--
-- Reglas de seguridad:
--  * ProcessReceipt es idempotente: guarda cada PurchaseId en el perfil y solo devuelve PurchaseGranted cuando
--    el perfil quedo guardado en el DataStore.
--  * Con id 0 en Config.Monetization no se cobra nada: en el juego publicado dice "Coming soon"; en Studio simula la compra.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local PlayerService = require(script.Parent:WaitForChild("PlayerService"))
local AnomalyService = require(script.Parent:WaitForChild("AnomalyService"))

local Mon = Config.Monetization
local MonetizationService = {}

local ShopDataEvent = PlayerService.Remote("ShopData")
local ShopActionEvent = PlayerService.Remote("ShopAction")
local OfferEvent = PlayerService.Remote("Offer")
local OpenShopEvent = PlayerService.Remote("OpenShop")
local NotifyEvent = PlayerService.Remote("Notify")

local nightActive = false
local usedExtraLife = {}   -- [player] = true (maximo 1 vida extra por noche)
local friendRevived = {}   -- [player] = true (a cada uno se le revive 1 vez por noche con "Revive a Friend")
local offers = {}          -- [player] = os.clock() hasta cuando dura el ofrecimiento de vida extra
local purchaseUntil = {}   -- [player] = os.clock() mientras la ventana de compra de Roblox sigue abierta
local pendingTarget = {}   -- [comprador] = jugador al que se quiere revivir
local cameraUses = {}      -- [player] = veces que uso la camara esta noche
local growled = {}         -- [player] = true si su perro ya gruño esta noche
local incoming = nil       -- {Name, At}: quien viene hacia la ventanilla
local pets = {}            -- [player] = {Model, Alive}
local lastAction = {}      -- [player] = os.clock() (para no saturar al servidor)
local priceCache = {}      -- [clave] = Robux reales (GetProductInfoAsync)

---------------------------------------------------------------------
-- Ayudantes
---------------------------------------------------------------------
local function notify(player, text)
	NotifyEvent:FireClient(player, text)
end

local function idOf(key)
	return Mon.Passes[key] or Mon.Products[key] or 0
end

local function kindOf(key)
	if Mon.Passes[key] ~= nil then
		return "Pass"
	elseif Mon.Products[key] ~= nil then
		return "Product"
	end
	return nil
end

local function studioTest()
	return RunService:IsStudio() and Mon.StudioTest == true
end

-- ¿Se puede comprar esto ahora? (tiene id, o estamos probando en Studio)
local function purchasable(key)
	return idOf(key) > 0 or studioTest()
end

local function robuxEntry(key)
	for _, e in ipairs(Config.Shop.Robux) do
		if e.Key == key then
			return e
		end
	end
	return nil
end

local function ownedItem(profile, item)
	return profile.Owned[item.Id] == true or (item.Pass ~= nil and profile.Passes[item.Pass] == true)
end

local function copyMap(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = v
	end
	return c
end

local function dayNumber()
	return os.time() // 86400
end

-- (disponible, dia que toca reclamar 1..7)
local function dailyStatus(profile)
	local today = dayNumber()
	if profile.LastDaily == today then
		return false, (profile.DailyStreak % 7) + 1
	end
	if profile.LastDaily == today - 1 then
		return true, (profile.DailyStreak % 7) + 1
	end
	return true, 1
end

local function snapshot(player)
	local profile = PlayerService.GetProfile(player)
	if not profile then
		return nil
	end
	local available, day = dailyStatus(profile)
	local now = os.time()
	local ids, real = {}, {}
	for key in pairs(Mon.Passes) do
		ids[key] = purchasable(key)
		real[key] = idOf(key) > 0
	end
	for key in pairs(Mon.Products) do
		ids[key] = purchasable(key)
		real[key] = idOf(key) > 0
	end
	local b = profile.Boosts
	return {
		Ready = profile.Ready,
		CanTransact = PlayerService.CanTransact(player),
		Coins = profile.Coins,
		Owned = copyMap(profile.Owned),
		Equipped = copyMap(profile.Equipped),
		Passes = copyMap(profile.Passes),
		Buyable = ids,
		Real = real,
		Prices = copyMap(priceCache),
		DailyAvailable = available,
		DailyDay = day,
		Boosts = {
			Coins2xLeft = math.max(0, b.Coins2xUntil - now),
			ExtraLives = b.ExtraLives,
			FriendRevives = b.FriendRevives,
			Reveal = b.Reveal,
			TipsNights = b.TipsNights,
			BatteryNights = b.BatteryNights,
		},
		Mult = PlayerService.CoinMultiplier(player),
		StudioTest = studioTest(),
		CameraLeft = if profile.Owned.GateCamera then math.max(0, Mon.CameraUsesPerNight - (cameraUses[player] or 0)) else 0,
	}
end

local function push(player)
	local data = snapshot(player)
	if data and player.Parent then
		ShopDataEvent:FireClient(player, data)
	end
end

local function saveSoon(player)
	task.spawn(function()
		PlayerService.SaveNow(player)
		push(player)
	end)
end

---------------------------------------------------------------------
-- Pistas de anomalias (perro y "Reveal an anomaly")
---------------------------------------------------------------------
local AREA_TEXT = {
	Window = "by the window",
	WallLeft = "on the left wall",
	WallRight = "on the right wall",
	WallBack = "on the back wall",
	Fridge = "near the fridge",
	Ceiling = "up on the ceiling",
	Shelves = "around the shelves",
	Corner = "in a corner",
	Floor = "on the floor",
	Counter = "near the counter",
}

-- Texto de la zona de la anomalia activa que lleva mas tiempo sin reportar (o nil)
local seenAt = {}
local function activeAnomalyArea(minAge)
	local now = os.clock()
	local bestArea, bestAge = nil, -1
	for _, a in ipairs(Config.Anomalies) do
		if AnomalyService.IsActive(a.Id) then
			seenAt[a.Id] = seenAt[a.Id] or now
			local age = now - seenAt[a.Id]
			if age >= (minAge or 0) and age > bestAge then
				bestArea, bestAge = AnomalyService.AreaOf(a.Id), age
			end
		else
			seenAt[a.Id] = nil
		end
	end
	if bestArea then
		return AREA_TEXT[bestArea] or "somewhere in the store"
	end
	return nil
end

---------------------------------------------------------------------
-- Perro guardian (pase Guard Dog)
---------------------------------------------------------------------
local function buildPet()
	local model = Instance.new("Model")
	model.Name = "GuardDog"
	local fur = Color3.fromRGB(176, 136, 92)
	local function part(name, size, offset, color)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color or fur
		p.Material = Enum.Material.Fabric
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CFrame = offset
		p.Parent = model
		return p
	end
	model.PrimaryPart = part("Body", Vector3.new(1.1, 0.9, 2), CFrame.new())
	part("Head", Vector3.new(0.85, 0.8, 0.9), CFrame.new(0, 0.5, -1.2))
	part("Snout", Vector3.new(0.4, 0.35, 0.5), CFrame.new(0, 0.35, -1.75), Color3.fromRGB(140, 104, 70))
	part("Nose", Vector3.new(0.18, 0.15, 0.1), CFrame.new(0, 0.45, -2.02), Color3.fromRGB(20, 20, 20))
	part("EarL", Vector3.new(0.25, 0.4, 0.2), CFrame.new(-0.32, 1.0, -1.1), Color3.fromRGB(120, 88, 58))
	part("EarR", Vector3.new(0.25, 0.4, 0.2), CFrame.new(0.32, 1.0, -1.1), Color3.fromRGB(120, 88, 58))
	part("Tail", Vector3.new(0.2, 0.2, 0.8), CFrame.new(0, 0.55, 1.25) * CFrame.Angles(math.rad(-30), 0, 0))
	for _, x in ipairs({-0.35, 0.35}) do
		for _, z in ipairs({-0.7, 0.7}) do
			part("Leg", Vector3.new(0.28, 0.7, 0.28), CFrame.new(x, -0.65, z))
		end
	end
	return model
end

local function removePet(player)
	local pet = pets[player]
	if pet then
		pet.Alive = false
		if pet.Model then
			pet.Model:Destroy()
		end
		pets[player] = nil
	end
end

local function startPet(player)
	if pets[player] or not PlayerService.HasPass(player, "GuardDog") then
		return
	end
	local pet = {Alive = true, Model = buildPet()}
	pets[player] = pet
	task.spawn(function()
		local placed = false
		while pet.Alive and nightActive and player.Parent do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and not PlayerService.IsCaught(player) then
				local floorY = root.Position.Y - 2.0
				local pos = (root.CFrame * CFrame.new(2.4, 0, 3.2)).Position
				local goal = CFrame.lookAt(Vector3.new(pos.X, floorY, pos.Z), Vector3.new(pos.X, floorY, pos.Z) + Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z))
				local current = pet.Model:GetPivot()
				if not placed or (current.Position - goal.Position).Magnitude > 30 then
					pet.Model:PivotTo(goal)
					placed = true
				else
					pet.Model:PivotTo(current:Lerp(goal, 0.22))
				end
				pet.Model.Parent = workspace
			else
				pet.Model.Parent = nil
			end
			task.wait(0.1)
		end
		removePet(player)
	end)
	-- Vigila: si una anomalia lleva mucho sin reportar, gruñe una vez por noche y dice por donde
	task.spawn(function()
		while pet.Alive and nightActive and player.Parent do
			task.wait(1)
			if not growled[player] and not PlayerService.IsCaught(player) then
				local area = activeAnomalyArea(Mon.Dog.GrowlAfter)
				if area then
					growled[player] = true
					notify(player, "Your dog is growling... something changed " .. area .. ".")
					local root = pet.Model.PrimaryPart
					if root and pet.Model.Parent then
						Sounds.Play("Bark", root, {Volume = 0.35, PlaybackSpeed = 0.55})
					end
				end
			end
		end
	end)
end

---------------------------------------------------------------------
-- Revivir
---------------------------------------------------------------------
local function closeOffer(player)
	offers[player] = nil
	if player.Parent then
		OfferEvent:FireClient(player, {Type = "Close"})
	end
end

-- Usa una Extra Life guardada. Maximo una por noche por jugador.
local function useExtraLife(player, auto)
	local profile = PlayerService.GetProfile(player)
	if not profile or not nightActive or not PlayerService.InMatch(player) or not PlayerService.IsCaught(player) then
		return false
	end
	if usedExtraLife[player] then
		if not auto then
			notify(player, "You already used an Extra Life tonight.")
		end
		return false
	end
	if profile.Boosts.ExtraLives <= 0 then
		return false
	end
	if not PlayerService.Revive(player) then
		return false
	end
	profile.Boosts.ExtraLives -= 1
	profile.Dirty.Boosts = true
	usedExtraLife[player] = true
	closeOffer(player)
	notify(player, "Extra Life used. Stay safe!")
	saveSoon(player)
	return true
end

local function offerExtraLife(player)
	local profile = PlayerService.GetProfile(player)
	if not profile or not nightActive or not PlayerService.InMatch(player) or usedExtraLife[player] then
		return
	end
	local credits = profile.Boosts.ExtraLives
	if credits <= 0 and not purchasable("ExtraLife") then
		return
	end
	local seconds = Mon.ExtraLifeOffer
	local expiry = os.clock() + seconds
	offers[player] = expiry
	local entry = robuxEntry("ExtraLife")
	OfferEvent:FireClient(player, {
		Type = "ExtraLife",
		Seconds = seconds,
		Credits = credits,
		Price = priceCache.ExtraLife or (entry and entry.Price),
		Buyable = purchasable("ExtraLife"),
	})
	-- Si tiene vidas guardadas, ahi mismo puede usarla con el boton; no se usa sola
	task.delay(seconds + 0.5, function()
		if offers[player] == expiry and not (purchaseUntil[player] and os.clock() < purchaseUntil[player]) then
			offers[player] = nil
		end
	end)
end

PlayerService.OnCaught(offerExtraLife)

local function tryReviveFriend(buyer, target)
	local profile = PlayerService.GetProfile(buyer)
	if not profile or not nightActive or not target or not target.Parent then
		return false
	end
	if not PlayerService.InMatch(buyer) or PlayerService.IsCaught(buyer) then
		return false
	end
	if not PlayerService.InMatch(target) or not PlayerService.IsCaught(target) then
		notify(buyer, "That player is not caught.")
		return false
	end
	if friendRevived[target] then
		notify(buyer, target.DisplayName .. " was already revived tonight.")
		return false
	end
	if profile.Boosts.FriendRevives <= 0 then
		return false
	end
	if not PlayerService.Revive(target) then
		return false
	end
	profile.Boosts.FriendRevives -= 1
	profile.Dirty.Boosts = true
	friendRevived[target] = true
	closeOffer(target)
	notify(target, buyer.DisplayName .. " brought you back!")
	notify(buyer, "You revived " .. target.DisplayName .. ".")
	saveSoon(buyer)
	return true
end

-- ¿Alguien atrapado aun puede volver? Mientras sea true, GameManager no da la noche por perdida.
function MonetizationService.CanStillRevive()
	local now = os.clock()
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		if PlayerService.IsCaught(player) then
			if (offers[player] and now < offers[player]) or (purchaseUntil[player] and now < purchaseUntil[player]) then
				return true
			end
		end
	end
	return false
end

---------------------------------------------------------------------
-- Entrega de compras
---------------------------------------------------------------------
-- Entrega un producto en memoria. Devuelve true si se entrego (el guardado lo hace quien llama).
local function grantProduct(player, key)
	local profile = PlayerService.GetProfile(player)
	if not profile then
		return false
	end
	local b = profile.Boosts
	if key == "ExtraLife" then
		b.ExtraLives += 1
		profile.Dirty.Boosts = true
		task.defer(useExtraLife, player, true)
	elseif key == "ReviveFriend" then
		b.FriendRevives += 1
		profile.Dirty.Boosts = true
		local target = pendingTarget[player]
		pendingTarget[player] = nil
		if target then
			task.defer(tryReviveFriend, player, target)
		end
	elseif key == "Boost2x" then
		b.Coins2xUntil = math.max(os.time(), b.Coins2xUntil) + Mon.Boost2xSeconds
		profile.Dirty.Boosts = true
		notify(player, "2x coins for 30 minutes!")
	elseif Mon.CoinPacks[key] then
		PlayerService.AddCoins(player, Mon.CoinPacks[key], true)
	else
		return false
	end
	return true
end

local function grantPass(player, key, announce)
	local profile = PlayerService.GetProfile(player)
	if not profile or profile.Passes[key] then
		return
	end
	profile.Passes[key] = true
	PlayerService.RefreshAppearance(player)
	if announce then
		local entry = robuxEntry(key)
		notify(player, (entry and entry.Name or key) .. " unlocked!")
		if key == "ProFlashlight" then
			notify(player, "Pro Flashlight is ready from the next night.")
		end
	end
	if key == "GuardDog" and nightActive and PlayerService.InMatch(player) then
		startPet(player)
	end
	push(player)
end

local function refreshPasses(player)
	for key, id in pairs(Mon.Passes) do
		if id > 0 then
			local owns = false
			for attempt = 1, 3 do
				local ok, result = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
				end)
				if ok then
					owns = result == true
					break
				end
				task.wait(1.5 * attempt)
			end
			if owns and player.Parent then
				local profile = PlayerService.GetProfile(player)
				if profile then
					profile.Passes[key] = true
				end
			end
		end
	end
	PlayerService.RefreshAppearance(player)
	push(player)
end

local productKeyById = {}
local passKeyById = {}
for key, id in pairs(Mon.Products) do
	if id > 0 then
		productKeyById[id] = key
	end
end
for key, id in pairs(Mon.Passes) do
	if id > 0 then
		passKeyById[id] = key
	end
end

MarketplaceService.ProcessReceipt = function(info)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local profile = PlayerService.WaitReady(player, 20)
	if not profile or not PlayerService.CanTransact(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(info.PurchaseId)
	if profile.Receipts[purchaseId] == nil then
		local key = productKeyById[info.ProductId]
		if not key then
			warn("Compra de un producto que no esta en Config.Monetization.Products: " .. tostring(info.ProductId))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if not grantProduct(player, key) then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		profile.Receipts[purchaseId] = os.time()
		profile.Dirty.Receipts = true
	end
	-- Si el guardado falla, Roblox vuelve a llamar; el recibo ya esta en memoria y solo se reintenta guardar
	if not PlayerService.SaveNow(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	push(player)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
	local key = passKeyById[passId]
	if key and wasPurchased then
		grantPass(player, key, true)
	end
end)

MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, isPurchased)
	local player = Players:GetPlayerByUserId(userId)
	if not player then
		return
	end
	if isPurchased then
		-- El recibo llega justo despues; se deja un margen
		purchaseUntil[player] = os.clock() + 10
	else
		purchaseUntil[player] = nil
		pendingTarget[player] = nil
		if offers[player] and os.clock() > offers[player] then
			closeOffer(player)
		end
	end
end)

-- Abre la ventana de compra de Roblox, o en Studio simula la compra si el id esta en 0
local function promptRobux(player, key)
	local kind = kindOf(key)
	if not kind then
		return
	end
	local profile = PlayerService.GetProfile(player)
	if not profile then
		return
	end
	if kind == "Pass" and profile.Passes[key] then
		notify(player, "You already own this.")
		return
	end
	local id = idOf(key)
	if id <= 0 then
		if studioTest() then
			if kind == "Pass" then
				grantPass(player, key, true)
			elseif grantProduct(player, key) then
				push(player)
			end
		else
			notify(player, "Coming soon!")
		end
		return
	end
	if not PlayerService.CanTransact(player) then
		notify(player, "Your data is still loading. Try again in a moment.")
		return
	end
	purchaseUntil[player] = os.clock() + Mon.PurchaseWaitMax
	local ok, err = pcall(function()
		if kind == "Pass" then
			MarketplaceService:PromptGamePassPurchase(player, id)
		else
			MarketplaceService:PromptProductPurchase(player, id)
		end
	end)
	if not ok then
		purchaseUntil[player] = nil
		warn("No se pudo abrir la compra de " .. key .. ": " .. tostring(err))
		notify(player, "The store is not available right now.")
	elseif kind == "Pass" then
		purchaseUntil[player] = nil
	end
end

-- Precios reales de Roblox (con precios regionales los jugadores pueden ver otro numero; esto es solo de referencia)
local function loadPrices()
	for _, e in ipairs(Config.Shop.Robux) do
		local id = idOf(e.Key)
		if id > 0 then
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(id, if e.Kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
			end)
			if ok and type(info) == "table" and tonumber(info.PriceInRobux) then
				priceCache[e.Key] = info.PriceInRobux
			end
		end
	end
end

---------------------------------------------------------------------
-- Tienda con monedas
---------------------------------------------------------------------
local SLOTS = {FlashColor = true, Hat = true, Uniform = true}

local function buyWithCoins(player, itemId)
	local profile = PlayerService.GetProfile(player)
	local item = type(itemId) == "string" and Config.Shop.Items[itemId] or nil
	if not profile or not item then
		return
	end
	if not PlayerService.CanTransact(player) then
		notify(player, "Your data is still loading. Try again in a moment.")
		return
	end
	if item.Pass then
		notify(player, "That one comes with the " .. item.Pass .. " pass.")
		return
	end
	if profile.Owned[item.Id] then
		return
	end
	if item.Requires and not profile.Owned[item.Requires] then
		notify(player, "Buy the previous upgrade first.")
		return
	end
	if not PlayerService.SpendCoins(player, item.Price) then
		notify(player, "Not enough coins.")
		return
	end
	profile.Owned[item.Id] = true
	profile.Dirty.Owned = true
	if item.Slot then
		profile.Equipped[item.Slot] = item.Id
		profile.Dirty.Equipped = true
		PlayerService.RefreshAppearance(player)
	end
	saveSoon(player)
end

local function equip(player, slot, itemId)
	local profile = PlayerService.GetProfile(player)
	if not profile or not SLOTS[slot] or type(itemId) ~= "string" then
		return
	end
	if itemId == "Default" or itemId == "None" then
		profile.Equipped[slot] = if slot == "FlashColor" then "Default" else "None"
	else
		local item = Config.Shop.Items[itemId]
		if not item or item.Slot ~= slot or not ownedItem(profile, item) then
			return
		end
		profile.Equipped[slot] = itemId
	end
	profile.Dirty.Equipped = true
	PlayerService.RefreshAppearance(player)
	saveSoon(player)
end

---------------------------------------------------------------------
-- Recompensa diaria
---------------------------------------------------------------------
local function claimDaily(player)
	local profile = PlayerService.GetProfile(player)
	if not profile or not PlayerService.CanTransact(player) then
		notify(player, "Your data is still loading. Try again in a moment.")
		return
	end
	local available, day = dailyStatus(profile)
	if not available then
		return
	end
	local reward = Config.DailyRewards[day]
	if not reward then
		return
	end
	local b = profile.Boosts
	local function give(kind, amount)
		if kind == "Coins" then
			PlayerService.AddCoins(player, amount, true)
		elseif kind == "Reveal" then
			b.Reveal += amount
		elseif kind == "Tips" then
			b.TipsNights += amount
		elseif kind == "Battery" then
			b.BatteryNights += amount
		elseif kind == "ExtraLife" then
			b.ExtraLives += amount
		end
	end
	give(reward.Type, reward.Amount)
	if reward.Extra then
		give(reward.Extra, 1)
	end
	profile.DailyStreak = day
	profile.LastDaily = dayNumber()
	profile.Dirty.Daily = true
	profile.Dirty.Boosts = true
	notify(player, "Daily reward: " .. reward.Label)
	saveSoon(player)
end

---------------------------------------------------------------------
-- Ventajas dentro de la noche
---------------------------------------------------------------------
local function reveal(player)
	local profile = PlayerService.GetProfile(player)
	if not profile or not nightActive or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
		return
	end
	if profile.Boosts.Reveal <= 0 then
		notify(player, "You have no Reveal left. Claim it in the daily rewards.")
		return
	end
	local area = activeAnomalyArea(0)
	if not area then
		notify(player, "Nothing strange in the store right now.")
		return
	end
	profile.Boosts.Reveal -= 1
	profile.Dirty.Boosts = true
	notify(player, "Something changed " .. area .. ".")
	saveSoon(player)
end

local function camera(player)
	local profile = PlayerService.GetProfile(player)
	if not profile or not nightActive or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
		return
	end
	if not profile.Owned.GateCamera then
		return
	end
	if (cameraUses[player] or 0) >= Mon.CameraUsesPerNight then
		notify(player, "The gate camera is out of battery for tonight.")
		return
	end
	if not incoming or os.clock() - incoming.At > 70 then
		notify(player, "Camera: the gate is empty.")
		return
	end
	cameraUses[player] = (cameraUses[player] or 0) + 1
	notify(player, "Camera: " .. incoming.Name .. " is at the gate.")
	push(player)
end

-- GameManager avisa cuando va a llegar un vecino a la ventanilla
function MonetizationService.CustomerComing(name)
	incoming = {Name = name, At = os.clock()}
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		if PlayerService.Owns(player, "Bell") and not PlayerService.IsCaught(player) then
			notify(player, "Ding-dong! Someone is coming to the window.")
		end
	end
end

function MonetizationService.OnNightStart(night)
	nightActive = true
	usedExtraLife, friendRevived, cameraUses, growled = {}, {}, {}, {}
	incoming = nil
	seenAt = {}
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		local profile = PlayerService.GetProfile(player)
		if profile then
			-- Premios diarios de "una noche": se gastan al empezar
			profile.NightTips, profile.NightBattery = false, false
			if profile.Boosts.TipsNights > 0 then
				profile.Boosts.TipsNights -= 1
				profile.NightTips = true
				profile.Dirty.Boosts = true
				notify(player, "Daily reward active: +10% tips tonight.")
			end
			if profile.Boosts.BatteryNights > 0 then
				profile.Boosts.BatteryNights -= 1
				profile.NightBattery = true
				profile.Dirty.Boosts = true
				notify(player, "Daily reward active: extra flashlight battery tonight.")
			end
			startPet(player)
		end
	end
end

-- Se llama cuando la noche termino y ya se repartieron las monedas
function MonetizationService.OnNightEnd()
	nightActive = false
	for player in pairs(pets) do
		removePet(player)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if offers[player] then
			closeOffer(player)
		end
		local profile = PlayerService.GetProfile(player)
		if profile then
			profile.NightTips, profile.NightBattery = false, false
		end
	end
end

---------------------------------------------------------------------
-- Mensajes del cliente
---------------------------------------------------------------------
ShopActionEvent.OnServerEvent:Connect(function(player, action, arg, arg2)
	if type(action) ~= "string" then
		return
	end
	local now = os.clock()
	if lastAction[player] and now - lastAction[player] < 0.25 then
		return
	end
	lastAction[player] = now
	if not PlayerService.IsReady(player) then
		return
	end

	if action == "RequestData" then
		push(player)
	elseif action == "BuyItem" then
		buyWithCoins(player, arg)
	elseif action == "Equip" then
		equip(player, arg, arg2)
	elseif action == "ClaimDaily" then
		claimDaily(player)
	elseif action == "Robux" then
		if type(arg) ~= "string" or not kindOf(arg) then
			return
		end
		if arg == "ExtraLife" and not (nightActive and PlayerService.IsCaught(player)) then
			notify(player, "You can use an Extra Life when The Hollow Man catches you. It is saved for later.")
		end
		promptRobux(player, arg)
	elseif action == "UseExtraLife" then
		useExtraLife(player, false)
	elseif action == "ReviveFriend" then
		local target = if type(arg) == "number" then Players:GetPlayerByUserId(arg) else nil
		if not target or target == player then
			return
		end
		if not nightActive or not PlayerService.IsCaught(target) then
			notify(player, "Nobody to revive right now.")
			return
		end
		local profile = PlayerService.GetProfile(player)
		if profile and profile.Boosts.FriendRevives > 0 then
			tryReviveFriend(player, target)
		else
			pendingTarget[player] = target
			promptRobux(player, "ReviveFriend")
		end
	elseif action == "Reveal" then
		reveal(player)
	elseif action == "Camera" then
		camera(player)
	end
end)

PlayerService.OnProfileLoaded(function(player)
	task.spawn(refreshPasses, player)
	push(player)
end)

Players.PlayerRemoving:Connect(function(player)
	removePet(player)
	usedExtraLife[player] = nil
	friendRevived[player] = nil
	offers[player] = nil
	purchaseUntil[player] = nil
	pendingTarget[player] = nil
	cameraUses[player] = nil
	growled[player] = nil
	lastAction[player] = nil
end)

-- Abre la tienda en el cliente (por ejemplo desde un kiosco del lobby)
function MonetizationService.OpenShop(player)
	OpenShopEvent:FireClient(player)
end

task.spawn(loadPrices)

return MonetizationService
