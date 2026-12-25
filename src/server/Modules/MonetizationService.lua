-- MonetizationService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > MonetizationService
-- Compras con Robux (pases y productos), tienda con monedas, recompensa diaria, vida extra, revivir a un amigo,
-- impulso 2x, consumibles de una noche, perro guardian, mascotas companeras, camara de la puerta y campanita.
-- Los datos viven en PlayerService (perfil guardado).
--
-- Reglas de seguridad:
--  * ProcessReceipt es idempotente: guarda cada PurchaseId en el perfil y solo devuelve PurchaseGranted cuando
--    el perfil quedo guardado en el DataStore.
--  * La propiedad de los pases NO se guarda en el perfil (hay pruebas gratis): se consulta cada vez que alguien entra.
--  * Con id 0 en Config.Monetization, o fuera de venta en Roblox, no se cobra nada: en el juego publicado dice
--    "Coming soon"; en Studio simula la compra. Se vuelve a preguntar cada Mon.SaleCheckEvery segundos.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CreatureRig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CreatureRig"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local PlayerService = require(script.Parent:WaitForChild("PlayerService"))
local Metrics = require(script.Parent:WaitForChild("Metrics"))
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
local pets = {}            -- [player] = {Model, Alive}: el perro guardian (solo de noche)
local companions = {}      -- [player] = {Id, Model, Lift, Char}: la mascota companera (siempre)
local magnifier = {}       -- [player] = usos que le quedan a la lupa abierta esta noche (nil = no ha abierto ninguna)
local nightMemory = {}     -- [UserId] = {Active, Camera, Magnifier, Life}: para quien se desconecta y vuelve en la misma noche
local priceCache = {}      -- [clave] = Robux reales (GetProductInfoAsync)
local onSale = {}          -- [clave] = true si Roblox dice que esta a la venta (nil = aun no se sabe)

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

-- ¿Se vende de verdad? (tiene id y esta a la venta en Roblox)
local function realSale(key)
	return idOf(key) > 0 and onSale[key] == true
end

-- ¿Se puede comprar esto ahora? (a la venta, o probando en Studio)
local function purchasable(key)
	return realSale(key) or studioTest()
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

local function cameraMax(profile)
	return Mon.CameraUsesPerNight + (if profile.Owned.GateCamera2 then 1 else 0)
end

local function magnifierLeft(player, profile)
	local open = magnifier[player] or 0
	if open > 0 then
		return open
	end
	return if profile.Boosts.SupplyMagnifier > 0 then Mon.Supplies.MagnifierUses else 0
end

local function snapshot(player)
	local profile = PlayerService.GetProfile(player)
	if not profile then
		return nil
	end
	local available, day = dailyStatus(profile)
	local now = os.time()
	local ids, real = {}, {}
	for _, e in ipairs(Config.Shop.Robux) do
		ids[e.Key] = purchasable(e.Key)
		real[e.Key] = realSale(e.Key)
	end
	local b = profile.Boosts
	local supplies = {}
	for _, item in ipairs(Config.Shop.Supplies) do
		supplies[item.Id] = b[item.Key]
	end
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
			TipsNights = b.TipsNights,
			BatteryNights = b.BatteryNights,
		},
		Mult = PlayerService.CoinMultiplier(player),
		StudioTest = studioTest(),
		CameraLeft = if profile.Owned.GateCamera then math.max(0, cameraMax(profile) - (cameraUses[player] or 0)) else 0,
		Supplies = supplies,
		-- Usos de la lupa: los de la abierta, o los que daria la siguiente
		MagnifierLeft = magnifierLeft(player, profile),
	}
end

local function push(player)
	local data = snapshot(player)
	if data and player.Parent then
		ShopDataEvent:FireClient(player, data)
	end
end

-- La interfaz se actualiza ya; la escritura se agrupa con las demas (PlayerService.SaveSoon)
local function saveSoon(player)
	push(player)
	PlayerService.SaveSoon(player)
end

---------------------------------------------------------------------
-- Anomalias sin reportar (para el perro)
---------------------------------------------------------------------
local seenAt = {}
-- true si alguna anomalia lleva al menos minAge segundos sin reportar
local function anomalyWaiting(minAge)
	local now = os.clock()
	local waiting = false
	for _, a in ipairs(Config.Anomalies) do
		if AnomalyService.IsActive(a.Id) then
			seenAt[a.Id] = seenAt[a.Id] or now
			if now - seenAt[a.Id] >= minAge then
				waiting = true
			end
		else
			seenAt[a.Id] = nil
		end
	end
	return waiting
end

---------------------------------------------------------------------
-- Mascotas con cuerpo propio (Assets.Creatures.Dog y Cat): el servidor solo dice de quien es y de que lado va; cada cliente
-- la hace caminar, sentarse, mover la cola y mirar (CreatureClient). Si el place no las trae se usan los modelos de antes.
---------------------------------------------------------------------
local function buildCreaturePet(player, kind, name, side, scale)
	local model = CreatureRig.Build(kind, {Name = name, Scale = scale})
	if not model then
		return nil
	end
	model:SetAttribute("OwnerId", player.UserId)
	model:SetAttribute("Side", side)
	model:SetAttribute("Growl", 0)
	CollectionService:AddTag(model, "Pet")
	return model
end

-- Aparece y desaparece con su dueno. La posicion del servidor solo importa para que no quede a cientos de studs.
local function keepCreaturePet(model, root)
	if not root then
		if model.Parent then
			model.Parent = nil
		end
		return
	end
	local body = model.PrimaryPart
	if model.Parent ~= workspace or (body.Position - root.Position).Magnitude > 90 then
		body.CFrame = CFrame.new(root.Position + Vector3.new(0, 0, 3))
		model.Parent = workspace
	end
end

---------------------------------------------------------------------
-- Perro guardian (pase Guard Dog)
---------------------------------------------------------------------
local function buildPet()
	-- El cachorro de Assets.PetsReal (pivote a 1 stud del piso, mira a -Z). Si falta, el de piezas.
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local real = assets and assets:FindFirstChild("PetsReal") and assets.PetsReal:FindFirstChild("Puppy")
	if real then
		local puppy = real:Clone()
		puppy.Name = "GuardDog"
		return puppy
	end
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
	local creature = buildCreaturePet(player, "Dog", "GuardDog", 1, 1)
	local pet = {Alive = true, Model = creature or buildPet()}
	pets[player] = pet
	task.spawn(function()
		local placed = false
		while pet.Alive and nightActive and player.Parent do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if creature then
				keepCreaturePet(creature, if PlayerService.IsCaught(player) then nil else root)
				task.wait(0.3)
				continue
			end
			if root and not PlayerService.IsCaught(player) then
				local floorY = root.Position.Y - 2.0
				local pos = (root.CFrame * CFrame.new(2.4, 0, 3.2)).Position
				local goal = CFrame.lookAt(Vector3.new(pos.X, floorY, pos.Z), Vector3.new(pos.X, floorY, pos.Z) + Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z))
				local current = pet.Model:GetPivot()
				if not placed or (current.Position - goal.Position).Magnitude > 30 then
					pet.Model:PivotTo(goal)
					placed = true
				else
					-- Trota: brinca un poco mientras avanza
					local moving = (current.Position - goal.Position) * Vector3.new(1, 0, 1)
					local hop = if moving.Magnitude > 0.4 then math.abs(math.sin(os.clock() * 11)) * 0.22 else 0
					local at = current:Lerp(goal, 0.13)
					pet.Model:PivotTo(CFrame.new(at.X, floorY + hop, at.Z) * at.Rotation)
				end
				pet.Model.Parent = workspace
			else
				pet.Model.Parent = nil
			end
			task.wait(0.05)
		end
		removePet(player)
	end)
	-- Vigila: si una anomalia lleva mucho sin reportar, gruñe una vez por noche. No dice que ni donde (se busca a ojo).
	task.spawn(function()
		while pet.Alive and nightActive and player.Parent do
			task.wait(1)
			if not growled[player] and not PlayerService.IsCaught(player) then
				if anomalyWaiting(Mon.Dog.GrowlAfter) then
					growled[player] = true
					notify(player, "Your dog is growling...")
					if creature then
						creature:SetAttribute("Growl", (creature:GetAttribute("Growl") or 0) + 1)
						continue
					end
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
-- Mascotas companeras (monedas): solo apariencia. Van al lado contrario del perro guardian, tambien en el lobby.
---------------------------------------------------------------------
local warnedPet = {}
local function buildCompanion(item)
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("PetsReal")
	local source = folder and folder:FindFirstChild(item.Pet)
	if not source then
		if not warnedPet[item.Pet] then
			warnedPet[item.Pet] = true
			warn("[MonetizationService] falta el modelo Assets.PetsReal." .. item.Pet)
		end
		return nil
	end
	-- Las piezas estan puestas con las patas en y = 0 y miran a -Z: el pivote va en el origen
	local model = Instance.new("Model")
	model.Name = "Companion"
	for _, d in ipairs(source:GetDescendants()) do
		if d:IsA("BasePart") then
			local p = d:Clone()
			for _, inner in ipairs(p:GetDescendants()) do
				if inner:IsA("BasePart") or inner:IsA("JointInstance") or inner:IsA("WeldConstraint") then
					inner:Destroy()
				end
			end
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			p.Parent = model
		end
	end
	model.WorldPivot = CFrame.new()
	return model
end

local function removeCompanion(player)
	local pet = companions[player]
	if pet then
		companions[player] = nil
		if pet.Model then
			pet.Model:Destroy()
		end
	end
end

-- El perico va soldado al hombro izquierdo: se mueve con el cuerpo y no gasta red
local function perch(model, char, root)
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or root
	model:PivotTo(torso.CFrame * CFrame.new(-(torso.Size.X / 2 + 0.2), torso.Size.Y / 2 - 0.12, 0))
	for _, p in ipairs(model:GetChildren()) do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = torso
		weld.Part1 = p
		weld.Parent = p
		p.Anchored = false
	end
end

local function updateCompanion(player)
	local item = if PlayerService.IsReady(player) then PlayerService.Worn(player, "Companion") else nil
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local pet = companions[player]
	if pet and (not item or pet.Id ~= item.Id or (item.Perch and pet.Char ~= char)) then
		removeCompanion(player)
		pet = nil
	end
	if not item then
		return
	end
	if not root or not hum or PlayerService.IsCaught(player) then
		if pet and pet.Model and not item.Perch then
			pet.Model.Parent = nil
			pet.Placed = false
		end
		return
	end
	if not pet then
		local creature = if item.Perch then nil else buildCreaturePet(player, item.Pet, "Companion", -1, if item.Pet == "Dog" then 0.82 else 1)
		pet = {Id = item.Id, Model = creature or buildCompanion(item), Creature = creature ~= nil, Char = char, Placed = false}
		companions[player] = pet
		if pet.Model and item.Perch then
			perch(pet.Model, char, root)
			pet.Model.Parent = char
		end
	end
	local model = pet.Model
	if not model or item.Perch then
		return
	end
	if pet.Creature then
		keepCreaturePet(model, root)
		return
	end
	-- Los pies del jugador, sea cual sea el tamano de su avatar
	local legs = if hum.RigType == Enum.HumanoidRigType.R15 then hum.HipHeight else 2
	local floorY = root.Position.Y - root.Size.Y / 2 - legs
	local side = (root.CFrame * CFrame.new(-2.4, 0, 2.6)).Position
	local look = root.CFrame.LookVector
	if math.abs(look.Y) > 0.95 then
		return -- tumbado: no hay hacia donde mirar
	end
	local spot = Vector3.new(side.X, floorY, side.Z)
	local goal = CFrame.lookAt(spot, spot + Vector3.new(look.X, 0, look.Z))
	local current = model:GetPivot()
	local away = (current.Position - goal.Position).Magnitude
	if not pet.Placed or away > 30 then
		model:PivotTo(goal)
		pet.Placed = true
	elseif away > 0.05 or current.LookVector:Dot(goal.LookVector) < 0.999 then
		-- Quieta no se mueve ni manda nada por la red
		local flat = (current.Position - goal.Position) * Vector3.new(1, 0, 1)
		local hop = if flat.Magnitude > 0.4 then math.abs(math.sin(os.clock() * 11)) * 0.18 else 0
		local at = current:Lerp(goal, 0.13)
		model:PivotTo(CFrame.new(at.X, floorY + hop, at.Z) * at.Rotation)
	end
	if model.Parent ~= workspace then
		model.Parent = workspace
	end
end

task.spawn(function()
	while true do
		for _, player in ipairs(Players:GetPlayers()) do
			updateCompanion(player)
		end
		task.wait(0.05)
	end
end)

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
	target:SetAttribute("FriendRevived", true) -- el cliente ya no ofrece revivirlo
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
			-- La compra abierta solo cuenta si nacio de un ofrecimiento, y con tope fijo desde que este vencio
			local offer = offers[player]
			if offer and (now < offer or (purchaseUntil[player] and now < math.min(purchaseUntil[player], offer + Mon.PurchaseWaitMax))) then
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
		Metrics.Coins(player, Mon.CoinPacks[key], PlayerService.GetCoins(player), "IAP", key)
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

-- Se consulta al entrar (no se guarda: un pase puede ser de prueba y vencer)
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
				warn("No se pudo consultar el pase " .. key .. " de " .. player.Name .. ": " .. tostring(result))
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
	if not key or not wasPurchased then
		return
	end
	-- La senal sola no basta: se confirma con Roblox que el pase es suyo
	for attempt = 1, 6 do
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if not player.Parent then
			return
		end
		if (ok and owns == true) or RunService:IsStudio() then
			grantPass(player, key, true)
			return
		end
		task.wait(attempt)
	end
	notify(player, "Purchase received. Join again if it does not show up in a minute.")
	warn("Pase sin confirmar: " .. key .. " de " .. player.Name .. " (se vuelve a consultar al entrar)")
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
	if not realSale(key) then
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
	Metrics.Event(player, "RobuxPrompt", key)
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

-- Precio y si esta a la venta, segun Roblox (con precios regionales los jugadores pueden ver otro numero).
-- Devuelve false si alguna consulta fallo. Si algo cambio, avisa a todos los clientes.
local function loadPrices()
	local changed, allOk = false, true
	for _, e in ipairs(Config.Shop.Robux) do
		local id = idOf(e.Key)
		if id > 0 then
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(id, if e.Kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
			end)
			if ok and type(info) == "table" then
				local price = tonumber(info.PriceInRobux)
				-- Si Roblox no manda IsForSale, tener precio cuenta como estar a la venta
				local selling = info.IsForSale == true or (info.IsForSale == nil and price ~= nil)
				if onSale[e.Key] ~= selling or (price and priceCache[e.Key] ~= price) then
					changed = true
				end
				if onSale[e.Key] ~= selling then
					print(string.format("[Tienda] %s: %s", e.Key, if selling then "a la venta" else "fuera de venta"))
				end
				onSale[e.Key] = selling
				priceCache[e.Key] = price or priceCache[e.Key]
			else
				-- Se queda como estaba hasta la siguiente consulta
				allOk = false
				warn("No se pudo leer el precio de " .. e.Key .. ": " .. tostring(info))
			end
		end
	end
	if changed then
		for _, player in ipairs(Players:GetPlayers()) do
			push(player)
		end
	end
	return allOk
end

---------------------------------------------------------------------
-- Tienda con monedas
---------------------------------------------------------------------
local SLOTS = {FlashColor = true, Hat = true, Uniform = true, Companion = true, Title = true}

-- Consumibles: se compran varias veces. Nada espera entre la revision y el cobro, asi que no hay compra a medias.
local function buySupply(player, profile, item)
	-- El doble toque no compra dos
	if not PlayerService.Allow(player, "BuySupply", 0.6) then
		return
	end
	if profile.Boosts[item.Key] >= Mon.SupplyMax then
		notify(player, "You can't carry more of those.")
		return
	end
	if not PlayerService.SpendCoins(player, item.Price) then
		notify(player, "Not enough coins.")
		return
	end
	Metrics.Coins(player, -item.Price, PlayerService.GetCoins(player), "Shop", item.Id)
	profile.Boosts[item.Key] += 1
	profile.Dirty.Boosts = true
	saveSoon(player)
end

-- Gastar uno solo al empezar la noche, o guardarlo
local function toggleSupply(player, itemId)
	local profile = PlayerService.GetProfile(player)
	local item = type(itemId) == "string" and Config.Shop.Items[itemId] or nil
	if not profile or not item or not item.Auto then
		return
	end
	local slot = "Use" .. item.Id
	profile.Equipped[slot] = if profile.Equipped[slot] == "Off" then "On" else "Off"
	profile.Dirty.Equipped = true
	saveSoon(player)
end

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
	if item.Key then
		buySupply(player, profile, item)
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
	Metrics.Coins(player, -item.Price, PlayerService.GetCoins(player), "Shop", item.Id)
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
			Metrics.Coins(player, amount, PlayerService.GetCoins(player), "TimedReward", "Daily")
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
local function camera(player)
	local profile = PlayerService.GetProfile(player)
	if not profile or not nightActive or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
		return
	end
	if not profile.Owned.GateCamera then
		return
	end
	if (cameraUses[player] or 0) >= cameraMax(profile) then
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

-- Lupa: 3 usos por noche. La primera vez que se usa en la noche se gasta una de las guardadas.
local function useMagnifier(player)
	local profile = PlayerService.GetProfile(player)
	if not profile or not nightActive or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
		return
	end
	if magnifierLeft(player, profile) <= 0 or not PlayerService.Allow(player, "Magnifier", 1.5) then
		return
	end
	-- Con una marca todavia a la vista no se cobra otra
	if (tonumber(player:GetAttribute("AnomalyRevealUntil")) or 0) > workspace:GetServerTimeNow() then
		return
	end
	-- Sin anomalia que marcar no se gasta el uso
	if type(AnomalyService.RevealNearest) ~= "function" or not AnomalyService.RevealNearest(player) then
		notify(player, "The magnifying glass finds nothing right now.")
		return
	end
	if (magnifier[player] or 0) <= 0 then
		profile.Boosts.SupplyMagnifier -= 1
		profile.Dirty.Boosts = true
		magnifier[player] = Mon.Supplies.MagnifierUses
	end
	magnifier[player] -= 1
	saveSoon(player)
end

-- Cuanto mas esperan los vecinos: basta con que uno del equipo haya puesto caramelos
function MonetizationService.PatienceScale()
	for _, player in ipairs(PlayerService.MatchPlayers()) do
		if PlayerService.UsingSupply(player, "SupplyCandy") then
			return Mon.Supplies.CandyPatience
		end
	end
	return 1
end

-- Cuantos productos puede llevar este jugador
function MonetizationService.HeldLimit(player)
	return if PlayerService.Owns(player, "Pockets") then Mon.PocketsMax else Config.MaxHeld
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
	for _, p in ipairs(Players:GetPlayers()) do
		p:SetAttribute("FriendRevived", nil)
	end
	incoming = nil
	seenAt = {}
	magnifier = {}
	nightMemory = {}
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
			-- Consumibles: uno de cada uno, salvo los que el jugador decidio guardar
			local active, names = {}, {}
			for _, item in ipairs(Config.Shop.Supplies) do
				if item.Auto and profile.Boosts[item.Key] > 0 and profile.Equipped["Use" .. item.Id] ~= "Off" then
					profile.Boosts[item.Key] -= 1
					profile.Dirty.Boosts = true
					active[item.Id] = true
					table.insert(names, item.Name)
				end
			end
			PlayerService.SetNightSupplies(player, active)
			nightMemory[player.UserId] = {Active = active}
			if #names > 0 then
				notify(player, "Tonight: " .. table.concat(names, ", "))
				PlayerService.SaveSoon(player)
			end
			push(player)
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
			PlayerService.SetNightSupplies(player, {})
		end
	end
	magnifier = {}
end

---------------------------------------------------------------------
-- Mensajes del cliente
---------------------------------------------------------------------
ShopActionEvent.OnServerEvent:Connect(function(player, action, arg, arg2)
	if type(action) ~= "string" then
		return
	end
	if not PlayerService.Allow(player, "Shop", 0.25) or not PlayerService.IsReady(player) then
		return
	end

	if action == "RequestData" then
		push(player)
	elseif action == "BuyItem" then
		buyWithCoins(player, arg)
	elseif action == "Equip" then
		equip(player, arg, arg2)
	elseif action == "ToggleSupply" then
		toggleSupply(player, arg)
	elseif action == "Magnifier" then
		useMagnifier(player)
	elseif action == "ClaimDaily" then
		claimDaily(player)
	elseif action == "Robux" then
		-- Solo lo que esta en la vitrina: el paquete de 5,000 ya no se vende
		if type(arg) ~= "string" or not robuxEntry(arg) then
			return
		end
		if arg == "ExtraLife" and not (nightActive and PlayerService.IsCaught(player)) then
			notify(player, "You can use an Extra Life when a monster catches you. It is saved for later.")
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
		-- Las mismas reglas de la entrega, antes de cobrar
		if friendRevived[target] then
			notify(player, target.DisplayName .. " was already revived tonight.")
			return
		end
		if not PlayerService.InMatch(target) or not PlayerService.InMatch(player) or PlayerService.IsCaught(player) then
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
	elseif action == "Camera" then
		camera(player)
	end
end)

PlayerService.OnProfileLoaded(function(player)
	-- Volvio a la misma noche: recupera lo que ya habia puesto y lo que ya habia gastado
	local memory = nightMemory[player.UserId]
	if memory and nightActive then
		PlayerService.SetNightSupplies(player, memory.Active)
		cameraUses[player], magnifier[player], usedExtraLife[player] = memory.Camera, memory.Magnifier, memory.Life
	end
	task.spawn(refreshPasses, player)
	push(player)
end)

Players.PlayerRemoving:Connect(function(player)
	removePet(player)
	removeCompanion(player)
	local memory = nightMemory[player.UserId]
	if memory then
		memory.Camera, memory.Magnifier, memory.Life = cameraUses[player], magnifier[player], usedExtraLife[player]
	end
	magnifier[player] = nil
	usedExtraLife[player] = nil
	friendRevived[player] = nil
	offers[player] = nil
	purchaseUntil[player] = nil
	pendingTarget[player] = nil
	cameraUses[player] = nil
	growled[player] = nil
end)

-- Abre la tienda en el cliente (por ejemplo desde un kiosco del lobby)
function MonetizationService.OpenShop(player)
	OpenShopEvent:FireClient(player)
end

-- Se vuelve a preguntar cada tanto: el boton se enciende solo cuando algo se pone a la venta
task.spawn(function()
	while true do
		task.wait(if loadPrices() then Mon.SaleCheckEvery else 30)
	end
end)

return MonetizationService
