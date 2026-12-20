-- PlayerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > PlayerService
-- Perfil guardado (monedas, descubrimientos, compras, cosmeticos, racha diaria, banderas), linterna,
-- quien esta en la partida, atrapados (espectadores), revivir y quien tiene el cuaderno.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))

local PlayerService = {}

local store = workspace:WaitForChild("Store")
local limbo = store:WaitForChild("Markers"):WaitForChild("Limbo")

local profiles = {}   -- [player] = perfil (ver newProfile)
local inMatch = {}    -- [player] = true si juega la partida actual (los demas esperan en la sala)
local spawnResolver = nil
local caught = {}     -- [player] = true
local shielded = {}   -- [player] = os.clock() hasta cuando no se le puede atrapar (recien revivido)
local lights = {}     -- [player] = {On, Battery, Max, Aim, Cone, Range}
local bookHolder = nil
local caughtCallbacks = {}
local loadedCallbacks = {}

local DATA_VERSION = 2
local AUTOSAVE_EVERY = 60
local MAX_RECEIPTS = 300

---------------------------------------------------------------------
-- Remotes (tambien estan en default.project.json; aqui se crean si faltan)
---------------------------------------------------------------------
local function remote(name)
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	local r = folder:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = folder
	end
	return r
end
PlayerService.Remote = remote

---------------------------------------------------------------------
-- Perfil guardado (DataStore)
---------------------------------------------------------------------
local dataStore = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		dataStore = result
	else
		warn("DataStore no disponible, los datos no se guardan: " .. tostring(result))
	end
end

local function key(player)
	return "p_" .. player.UserId
end

local function emptyDiscovered()
	return {Customers = {}, Anomalies = {}}
end

local function defaultBoosts()
	return {Coins2xUntil = 0, ExtraLives = 0, FriendRevives = 0, Reveal = 0, TipsNights = 0, BatteryNights = 0}
end

local function newProfile()
	return {
		Coins = 0,
		Pending = 0,          -- monedas ganadas o gastadas que faltan por guardar
		Loaded = false,       -- true = se leyo del DataStore y es seguro guardar
		Ready = false,        -- true = ya se puede jugar (aunque no se haya podido cargar)
		Saving = false,
		Dirty = {},           -- campos que cambiaron: Discovered, Owned, Equipped, Daily, Boosts, Flags, Receipts
		Discovered = emptyDiscovered(),
		Owned = {},           -- [idDeLaMejoraOCosmetico] = true
		Equipped = {FlashColor = "Default", Hat = "None", Uniform = "None"},
		DailyStreak = 0,
		LastDaily = 0,        -- numero de dia UTC del ultimo premio reclamado
		Boosts = defaultBoosts(),
		Flags = {SeenIntro = false, TutorialDone = false},
		Receipts = {},        -- [PurchaseId] = os.time()
		Passes = {},          -- [clave] = true (cache de UserOwnsGamePassAsync, lo llena MonetizationService)
		NightTips = false,    -- +10% esta noche (premio diario)
		NightBattery = false, -- bateria extra esta noche (premio diario)
	}
end

local function copyMap(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = v
	end
	return c
end

-- Rellena el perfil con lo que haya guardado; los campos que falten quedan en su valor por defecto
local function applySaved(profile, data)
	if type(data) ~= "table" then
		return
	end
	profile.Coins = math.max(0, math.floor(tonumber(data.Coins) or 0))
	local saved = type(data.Discovered) == "table" and data.Discovered or {}
	for _, kind in ipairs({"Customers", "Anomalies"}) do
		if type(saved[kind]) == "table" then
			for id, v in pairs(saved[kind]) do
				if type(id) == "string" and v == true then
					profile.Discovered[kind][id] = true
				end
			end
		end
	end
	if type(data.Owned) == "table" then
		for id, v in pairs(data.Owned) do
			if type(id) == "string" and v == true then
				profile.Owned[id] = true
			end
		end
	end
	if type(data.Equipped) == "table" then
		for slot in pairs(profile.Equipped) do
			if type(data.Equipped[slot]) == "string" then
				profile.Equipped[slot] = data.Equipped[slot]
			end
		end
	end
	profile.DailyStreak = math.clamp(math.floor(tonumber(data.DailyStreak) or 0), 0, 7)
	profile.LastDaily = math.max(0, math.floor(tonumber(data.LastDaily) or 0))
	if type(data.Boosts) == "table" then
		for k in pairs(profile.Boosts) do
			profile.Boosts[k] = math.max(0, math.floor(tonumber(data.Boosts[k]) or 0))
		end
	end
	if type(data.Flags) == "table" then
		for k in pairs(profile.Flags) do
			profile.Flags[k] = data.Flags[k] == true
		end
	end
	if type(data.Receipts) == "table" then
		for id, t in pairs(data.Receipts) do
			if type(id) == "string" then
				profile.Receipts[id] = tonumber(t) or 0
			end
		end
	end
end

-- Pasa los cambios del perfil a lo que ya hay guardado (solo los campos marcados como cambiados)
local function mergeInto(old, profile, delta, dirty)
	old = if type(old) == "table" then old else {}
	old.Version = DATA_VERSION
	old.Coins = math.max(0, (tonumber(old.Coins) or 0) + delta)
	if dirty.Discovered then
		old.Discovered = if type(old.Discovered) == "table" then old.Discovered else {}
		for kind, set in pairs(profile.Discovered) do
			old.Discovered[kind] = if type(old.Discovered[kind]) == "table" then old.Discovered[kind] else {}
			for id in pairs(set) do
				old.Discovered[kind][id] = true
			end
		end
	end
	if dirty.Owned then
		old.Owned = if type(old.Owned) == "table" then old.Owned else {}
		for id in pairs(profile.Owned) do
			old.Owned[id] = true
		end
	end
	if dirty.Equipped then
		old.Equipped = copyMap(profile.Equipped)
	end
	if dirty.Daily then
		if profile.LastDaily >= (tonumber(old.LastDaily) or 0) then
			old.LastDaily = profile.LastDaily
			old.DailyStreak = profile.DailyStreak
		end
	end
	if dirty.Boosts then
		old.Boosts = copyMap(profile.Boosts)
	end
	if dirty.Flags then
		old.Flags = if type(old.Flags) == "table" then old.Flags else {}
		for k, v in pairs(profile.Flags) do
			old.Flags[k] = (old.Flags[k] == true) or v
		end
	end
	if dirty.Receipts then
		old.Receipts = if type(old.Receipts) == "table" then old.Receipts else {}
		for id, t in pairs(profile.Receipts) do
			old.Receipts[id] = t
		end
		-- Se guardan solo los mas nuevos
		local count, oldestId, oldestT = 0, nil, math.huge
		for id, t in pairs(old.Receipts) do
			count += 1
			if (tonumber(t) or 0) < oldestT then
				oldestId, oldestT = id, tonumber(t) or 0
			end
		end
		while count > MAX_RECEIPTS and oldestId do
			old.Receipts[oldestId] = nil
			count -= 1
			oldestId, oldestT = nil, math.huge
			for id, t in pairs(old.Receipts) do
				if (tonumber(t) or 0) < oldestT then
					oldestId, oldestT = id, tonumber(t) or 0
				end
			end
		end
	end
	return old
end

local function retry(attempts, fn)
	local ok, result
	for i = 1, attempts do
		ok, result = pcall(fn)
		if ok then
			return true, result
		end
		if i < attempts then
			task.wait(1.5 * i)
		end
	end
	return false, result
end

-- Flags como atributos del jugador (para que el cliente los lea sin pedir nada)
local function replicateFlags(player)
	local profile = profiles[player]
	if not profile then
		return
	end
	for k, v in pairs(profile.Flags) do
		player:SetAttribute(k, v)
	end
end

local function fireLoaded(player)
	for _, fn in ipairs(loadedCallbacks) do
		task.spawn(fn, player)
	end
end

local function loadProfile(player)
	local profile = newProfile()
	profiles[player] = profile
	if dataStore then
		local ok, data = retry(3, function()
			return dataStore:GetAsync(key(player))
		end)
		if ok then
			applySaved(profile, data)
			profile.Loaded = true
		else
			warn("No se pudo cargar el perfil de " .. player.Name .. ": " .. tostring(data))
		end
	end
	if not player.Parent or profiles[player] ~= profile then
		return
	end
	profile.Ready = true
	replicateFlags(player)
	player:SetAttribute("ProfileLoaded", true)
	if player.Character then
		PlayerService.RefreshAppearance(player)
	end
	fireLoaded(player)
end

-- Guarda con UpdateAsync y reintentos. Devuelve true si quedo guardado (o no habia nada que guardar).
local function flush(player)
	local profile = profiles[player]
	if not profile or not dataStore or not profile.Loaded then
		return not profile or not dataStore
	end
	local waited = 0
	while profile.Saving and waited < 20 do
		task.wait(0.25)
		waited += 0.25
	end
	if profile.Saving then
		return false
	end
	if profile.Pending == 0 and next(profile.Dirty) == nil then
		return true
	end
	profile.Saving = true
	local delta = profile.Pending
	local dirty = profile.Dirty
	profile.Dirty = {}
	local ok, err = retry(3, function()
		dataStore:UpdateAsync(key(player), function(old)
			return mergeInto(old, profile, delta, dirty)
		end)
	end)
	profile.Saving = false
	if ok then
		profile.Pending = profile.Pending - delta
		return true
	end
	for k in pairs(dirty) do
		profile.Dirty[k] = true
	end
	warn("No se pudo guardar el perfil de " .. player.Name .. ": " .. tostring(err))
	return false
end

function PlayerService.SaveNow(player)
	return flush(player)
end

function PlayerService.SaveAll()
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(flush, player)
	end
end

-- Perfil de un jugador (nil si aun no existe). Quien lo cambie debe llamar MarkDirty con el campo.
function PlayerService.GetProfile(player)
	return profiles[player]
end

function PlayerService.IsReady(player)
	local profile = profiles[player]
	return profile ~= nil and profile.Ready
end

-- Se puede cambiar y guardar el perfil (cargo bien, o estamos en Studio sin acceso a la API)
function PlayerService.CanTransact(player)
	local profile = profiles[player]
	if not profile or not profile.Ready then
		return false
	end
	return profile.Loaded or game:GetService("RunService"):IsStudio()
end

function PlayerService.MarkDirty(player, field)
	local profile = profiles[player]
	if profile then
		profile.Dirty[field] = true
	end
end

-- Espera a que el perfil este listo. Devuelve el perfil o nil.
function PlayerService.WaitReady(player, timeout)
	local t = 0
	while t < (timeout or 15) do
		local profile = profiles[player]
		if profile and profile.Ready then
			return profile
		end
		if not player.Parent then
			return nil
		end
		task.wait(0.25)
		t += 0.25
	end
	return nil
end

-- fn(player) cuando el perfil de alguien queda listo
function PlayerService.OnProfileLoaded(fn)
	table.insert(loadedCallbacks, fn)
end

function PlayerService.HasPass(player, name)
	local profile = profiles[player]
	return profile ~= nil and profile.Passes[name] == true
end

function PlayerService.Owns(player, id)
	local profile = profiles[player]
	return profile ~= nil and profile.Owned[id] == true
end

-- Multiplicador de monedas: 1 + VIP (1) + impulso 2x (1) + propinas de la racha diaria (0.1)
function PlayerService.CoinMultiplier(player)
	local profile = profiles[player]
	if not profile then
		return 1
	end
	local m = 1
	if profile.Passes.VIP then
		m += 1
	end
	if os.time() < profile.Boosts.Coins2xUntil then
		m += 1
	end
	if profile.NightTips then
		m += 0.1
	end
	return m
end

-- Suma monedas. Las ganancias (positivas) llevan el multiplicador salvo que raw sea true.
function PlayerService.AddCoins(player, amount, raw)
	local profile = profiles[player]
	if not profile or amount == 0 then
		return 0
	end
	if amount > 0 and not raw then
		amount = math.floor(amount * PlayerService.CoinMultiplier(player) + 0.5)
	end
	profile.Coins = math.max(0, profile.Coins + amount)
	profile.Pending = profile.Pending + amount
	return amount
end

function PlayerService.GetCoins(player)
	local profile = profiles[player]
	return profile and profile.Coins or 0
end

-- Gasta monedas del perfil. Devuelve true si alcanzaban.
function PlayerService.SpendCoins(player, amount)
	local profile = profiles[player]
	amount = math.floor(tonumber(amount) or 0)
	if not profile or amount <= 0 or profile.Coins < amount then
		return false
	end
	profile.Coins -= amount
	profile.Pending -= amount
	return true
end

-- Banderas del jugador (SeenIntro, TutorialDone). Solo claves que ya existen y valores booleanos.
function PlayerService.SetFlag(player, name, value)
	local profile = profiles[player]
	if not profile or profile.Flags[name] == nil or type(value) ~= "boolean" then
		return false
	end
	profile.Flags[name] = value
	profile.Dirty.Flags = true
	player:SetAttribute(name, value)
	return true
end

local PrefEvent = remote("Pref")
PrefEvent.OnServerEvent:Connect(function(player, data)
	if type(data) ~= "table" then
		return
	end
	if data.Key == "SeenIntro" or data.Key == "TutorialDone" then
		PlayerService.SetFlag(player, data.Key, data.Value)
	end
end)

-- Marca a un vecino ("Customers") o una anomalia ("Anomalies") como vista. Devuelve true si era nueva.
function PlayerService.Discover(player, kind, id)
	local profile = profiles[player]
	if not profile or type(id) ~= "string" then
		return false
	end
	local set = profile.Discovered[kind]
	if not set or set[id] then
		return false
	end
	set[id] = true
	profile.Dirty.Discovered = true
	return true
end

function PlayerService.DiscoveredState()
	local t = {}
	for player, profile in pairs(profiles) do
		t[tostring(player.UserId)] = profile.Discovered
	end
	return t
end

function PlayerService.Bank()
	local t = {}
	for player, profile in pairs(profiles) do
		t[tostring(player.UserId)] = profile.Coins
	end
	return t
end


---------------------------------------------------------------------
-- Linterna
---------------------------------------------------------------------
local function rootOf(player)
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Linterna de verdad en la mano derecha: cuerpo, cabeza, lente, foco fuerte y un haz que todos ven.
-- Mientras esta prendida el brazo derecho se levanta hacia el frente.
local function handOf(char)
	return char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
end

local function raiseArm(char, on)
	local motor, r15 = nil, false
	local upper = char:FindFirstChild("RightUpperArm")
	if upper then
		motor, r15 = upper:FindFirstChild("RightShoulder"), true
	else
		local torso = char:FindFirstChild("Torso")
		motor = torso and torso:FindFirstChild("Right Shoulder")
	end
	if not motor or not motor:IsA("Motor6D") then
		return
	end
	local base = motor:GetAttribute("BaseC0")
	if typeof(base) ~= "CFrame" then
		base = motor.C0
		motor:SetAttribute("BaseC0", base)
	end
	if not on then
		motor.C0 = base
	elseif r15 then
		motor.C0 = base * CFrame.Angles(math.rad(80), 0, 0)
	else
		motor.C0 = base * CFrame.Angles(0, 0, math.rad(80))
	end
end

local function buildFlashlight(char, hand, look)
	look = look or {Color = Color3.fromRGB(255, 244, 214), Wide = 1}
	local model = Instance.new("Model")
	model.Name = "Flashlight"
	-- La linterna apunta hacia donde apunta el brazo (el -Y de la mano)
	local tipOffset = if hand.Name == "RightHand" then CFrame.new(0, -0.2, -0.05) else CFrame.new(0, -0.9, -0.05)
	local grip = hand.CFrame * tipOffset * CFrame.Angles(-math.pi / 2, 0, 0)

	local function piece(name, size, color, material, offset, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = material
		p.Shape = shape or Enum.PartType.Block
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p.CFrame = grip * offset
		p.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hand
		weld.Part1 = p
		weld.Parent = p
		return p
	end

	local along = CFrame.Angles(0, math.pi / 2, 0) -- los cilindros van a lo largo de -Z
	piece("Body", Vector3.new(0.95, 0.26, 0.26), Color3.fromRGB(25, 25, 28), Enum.Material.Metal, CFrame.new(0, 0, -0.15) * along, Enum.PartType.Cylinder)
	piece("Grip", Vector3.new(0.5, 0.29, 0.29), Color3.fromRGB(45, 45, 48), Enum.Material.Rubber, CFrame.new(0, 0, 0.05) * along, Enum.PartType.Cylinder)
	piece("Head", Vector3.new(0.32, 0.4, 0.4), Color3.fromRGB(60, 60, 64), Enum.Material.Metal, CFrame.new(0, 0, -0.75) * along, Enum.PartType.Cylinder)
	piece("Lens", Vector3.new(0.04, 0.34, 0.34), look.Color, Enum.Material.Neon, CFrame.new(0, 0, -0.92) * along, Enum.PartType.Cylinder)
	piece("Switch", Vector3.new(0.08, 0.06, 0.14), Color3.fromRGB(150, 40, 35), Enum.Material.SmoothPlastic, CFrame.new(0, 0.14, -0.2))
	local emitter = piece("Emitter", Vector3.new(0.1, 0.1, 0.1), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, CFrame.new(0, 0, -0.96))
	emitter.Transparency = 1

	local spot = Instance.new("SpotLight")
	spot.Name = "Beam"
	spot.Face = Enum.NormalId.Front
	spot.Brightness = 8
	spot.Range = math.max(40, Config.Flashlight.Range + (look.Wide > 1 and 6 or 0))
	spot.Angle = math.min(80, 40 * look.Wide)
	spot.Color = look.Color
	spot.Shadows = true
	spot.Parent = emitter

	local glow = Instance.new("PointLight")
	glow.Range = 3
	glow.Brightness = 1.2
	glow.Color = look.Color
	glow.Parent = emitter

	-- Haz visible: una franja de luz que se abre y se desvanece
	local a0 = Instance.new("Attachment")
	a0.Parent = emitter
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, 0, -14)
	a1.Parent = emitter
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Width0 = 0.35
	beam.Width1 = 7 * look.Wide
	beam.FaceCamera = true
	beam.Segments = 1
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Brightness = 2
	beam.Color = ColorSequence.new(look.Color)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.6, 0.86),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Parent = emitter

	model.Parent = char
	return model
end

local function setBeam(player, on)
	local char = player.Character
	if not char then
		return
	end
	local existing = char:FindFirstChild("Flashlight")
	if on then
		local hand = handOf(char)
		if not hand then
			return
		end
		raiseArm(char, true)
		if not existing then
			buildFlashlight(char, hand, PlayerService.FlashlightLook(player))
		end
	else
		if existing then
			existing:Destroy()
		end
		raiseArm(char, false)
	end
end

local function clickSound(player)
	local char = player.Character
	local at = char and (handOf(char) or char:FindFirstChild("HumanoidRootPart"))
	if at then
		Sounds.Play("FlashClick", at)
	end
end

-- Bateria, ancho del cono y alcance segun mejoras (monedas), Pro Flashlight y premios diarios
function PlayerService.FlashlightStats(player)
	local profile = profiles[player]
	local base = Config.Flashlight
	local battery, cone, range = base.Battery, base.Cone, base.Range
	if profile then
		local bonus = 0
		for _, up in ipairs(Config.Shop.BatteryUpgrades) do
			if profile.Owned[up.Id] then
				bonus += up.Bonus
			end
		end
		if profile.Passes.ProFlashlight then
			bonus += Config.Monetization.ProFlashlight.BatteryBonus
			cone = cone - Config.Monetization.ProFlashlight.ConeWider
			range = range + Config.Monetization.ProFlashlight.RangeBonus
		end
		if profile.NightBattery then
			bonus += Config.Monetization.DailyBatteryBonus
		end
		battery = battery * (1 + bonus)
	end
	return {Battery = battery, Cone = cone, Range = range}
end

-- Color y ancho del haz para dibujar la linterna
function PlayerService.FlashlightLook(player)
	local profile = profiles[player]
	local color = Color3.fromRGB(255, 244, 214)
	local wide = 1
	if profile then
		local chosen = profile.Equipped.FlashColor
		local item = chosen ~= "Default" and Config.Shop.Items[chosen] or nil
		if item and item.Color and (not item.Pass or profile.Passes[item.Pass]) then
			color = item.Color
		elseif chosen == "Default" and profile.Passes.VIP then
			color = Config.Monetization.VipFlashColor
		end
		if profile.Passes.ProFlashlight then
			wide = 1.35
		end
	end
	return {Color = color, Wide = wide}
end

local function freshLight(player)
	local stats = PlayerService.FlashlightStats(player)
	return {On = false, Battery = stats.Battery, Max = stats.Battery, Aim = nil, Cone = stats.Cone, Range = stats.Range}
end

function PlayerService.ResetFlashlights()
	for _, player in ipairs(Players:GetPlayers()) do
		lights[player] = freshLight(player)
		setBeam(player, false)
	end
end

function PlayerService.ToggleFlashlight(player)
	local l = lights[player]
	if not l or caught[player] then
		return
	end
	local was = l.On
	if l.On then
		l.On = false
	elseif l.Battery > 0 then
		l.On = true
	end
	setBeam(player, l.On)
	if l.On ~= was or l.Battery <= 0 then
		clickSound(player)
	end
end

function PlayerService.SetAim(player, v)
	local l = lights[player]
	if not l or typeof(v) ~= "Vector3" then
		return
	end
	local flat = Vector3.new(v.X, 0, v.Z)
	if flat.Magnitude > 0.01 and flat.Magnitude == flat.Magnitude then
		l.Aim = flat.Unit
	end
end

-- Gasta bateria. Se llama en cada vuelta del bucle de la noche.
function PlayerService.DrainFlashlights(dt)
	for player, l in pairs(lights) do
		if l.On then
			l.Battery = math.max(0, l.Battery - dt)
			if l.Battery <= 0 then
				l.On = false
				setBeam(player, false)
				clickSound(player)
			end
		end
	end
end

-- Lista de linternas encendidas: {Position, Aim}
function PlayerService.LitFlashlights()
	local list = {}
	for player, l in pairs(lights) do
		local root = rootOf(player)
		if l.On and root and not caught[player] then
			local look = root.CFrame.LookVector
			table.insert(list, {
				Player = player,
				Position = root.Position,
				Aim = l.Aim or Vector3.new(look.X, 0, look.Z).Unit,
				Facing = Vector3.new(look.X, 0, look.Z).Unit,
				Cone = l.Cone or Config.Flashlight.Cone,
				Range = l.Range or Config.Flashlight.Range,
			})
		end
	end
	return list
end

function PlayerService.LightState()
	local battery, on = {}, {}
	for player, l in pairs(lights) do
		battery[tostring(player.UserId)] = math.floor(l.Battery / (l.Max or Config.Flashlight.Battery) * 100)
		on[tostring(player.UserId)] = l.On
	end
	return battery, on
end

---------------------------------------------------------------------
-- Atrapados y espectadores
---------------------------------------------------------------------
function PlayerService.IsCaught(player)
	return caught[player] == true
end

function PlayerService.Alive()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local root = rootOf(player)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if inMatch[player] and not caught[player] and root and hum and hum.Health > 0 then
			table.insert(list, {Player = player, Root = root})
		end
	end
	return list
end

-- fn(player) cuando alguien queda atrapado (aqui se ofrece la vida extra)
function PlayerService.OnCaught(fn)
	table.insert(caughtCallbacks, fn)
end

-- Atrapa al jugador. Devuelve false si ya estaba atrapado o si acaba de revivir y aun esta protegido.
function PlayerService.Catch(player)
	if caught[player] then
		return false
	end
	if shielded[player] and os.clock() < shielded[player] then
		return false
	end
	caught[player] = true
	if lights[player] then
		lights[player].On = false
	end
	setBeam(player, false)
	if bookHolder == player then
		bookHolder = nil
	end
	local root = rootOf(player)
	if root then
		root.Anchored = true
		root.CFrame = limbo.CFrame
	end
	for _, fn in ipairs(caughtCallbacks) do
		task.spawn(fn, player)
	end
	return true
end

-- Lugar seguro donde reaparece quien revive: el SpawnLocation de la tienda (o el marcador CustomerSpot)
local function safeSpot()
	local spawn = store:FindFirstChild("Spawn")
	if spawn and spawn:IsA("BasePart") then
		return spawn.CFrame * CFrame.new(0, 3.5, 0)
	end
	local markers = store:FindFirstChild("Markers")
	local spot = markers and (markers:FindFirstChild("SpawnSafe") or markers:FindFirstChild("CustomerSpot"))
	if spot and spot:IsA("BasePart") then
		return spot.CFrame * CFrame.new(0, 4, 0)
	end
	return nil
end

-- Saca a un jugador atrapado del limbo y lo pone en un lugar seguro de la tienda, con unos segundos de proteccion.
function PlayerService.Revive(player)
	if not caught[player] or not player.Parent then
		return false
	end
	caught[player] = nil
	shielded[player] = os.clock() + (Config.Monetization.ReviveShield or 5)
	local char = player.Character
	local root = rootOf(player)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and hum and hum.Health > 0 then
		root.Anchored = false
		local cf = safeSpot()
		if cf then
			char:PivotTo(cf)
		end
		root.AssemblyLinearVelocity = Vector3.zero
	else
		-- Sin personaje vivo: se vuelve a cargar y el resolvedor lo pone en la tienda
		player:LoadCharacter()
	end
	return true
end

function PlayerService.CaughtState()
	local t = {}
	for player in pairs(caught) do
		t[tostring(player.UserId)] = true
	end
	return t
end

function PlayerService.ReviveAll()
	for player in pairs(caught) do
		caught[player] = nil
		if player.Parent then
			player:LoadCharacter()
		end
	end
	shielded = {}
end

---------------------------------------------------------------------
-- El cuaderno: solo una persona lo tiene abierto
---------------------------------------------------------------------
-- Devuelve true si el jugador ahora tiene el cuaderno, o false y el nombre de quien lo tiene
function PlayerService.RequestBook(player, open)
	if not open then
		if bookHolder == player then
			bookHolder = nil
		end
		return false
	end
	if caught[player] then
		return false
	end
	if bookHolder == nil or bookHolder == player or not bookHolder.Parent then
		bookHolder = player
		return true
	end
	return false, bookHolder.DisplayName
end

function PlayerService.ReleaseBook()
	bookHolder = nil
end

function PlayerService.BookHolder()
	return bookHolder
end

---------------------------------------------------------------------
-- Partida y lugar donde aparece cada uno
---------------------------------------------------------------------
function PlayerService.SetInMatch(player, on)
	inMatch[player] = if on then true else nil
end

function PlayerService.InMatch(player)
	return inMatch[player] == true
end

function PlayerService.MatchPlayers()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if inMatch[player] then
			table.insert(list, player)
		end
	end
	return list
end

function PlayerService.ClearMatch()
	inMatch = {}
end

-- fn(player) -> CFrame o nil (nil = SpawnLocation de la tienda)
function PlayerService.SetSpawnResolver(fn)
	spawnResolver = fn
end

-- Vuelve a cargar al personaje para que aparezca donde le toca (tienda o sala)
function PlayerService.Respawn(player)
	if player.Parent then
		caught[player] = nil
		player:LoadCharacter()
	end
end

---------------------------------------------------------------------
-- Cosmeticos: gorra, uniforme y etiqueta VIP (piezas soldadas al personaje)
---------------------------------------------------------------------
local function accessoryPart(char, name, size, color, cf, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Fabric
	p.Shape = shape or Enum.PartType.Block
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.CFrame = cf
	p.Parent = char
	return p
end

local function weld(a, b)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

local function applyCosmetics(player, char)
	local profile = profiles[player]
	if not profile then
		return
	end
	for _, name in ipairs({"CosmeticCap", "CosmeticVisor", "CosmeticUniform", "VipTag"}) do
		local old = char:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local head = char:WaitForChild("Head", 5)
	local torso = char:WaitForChild("UpperTorso", 2) or char:FindFirstChild("Torso")
	local hat = Config.Shop.Items[profile.Equipped.Hat]
	if head and hat and hat.Slot == "Hat" and profile.Owned[hat.Id] then
		-- Cilindro con el eje hacia arriba y una visera al frente
		local crown = accessoryPart(char, "CosmeticCap", Vector3.new(0.5, 1.15, 1.15), hat.Color,
			head.CFrame * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder)
		local visor = accessoryPart(char, "CosmeticVisor", Vector3.new(1.0, 0.12, 0.6), hat.Color,
			head.CFrame * CFrame.new(0, 0.42, -0.75))
		weld(head, crown)
		weld(head, visor)
	end
	local uniform = Config.Shop.Items[profile.Equipped.Uniform]
	if torso and uniform and uniform.Slot == "Uniform" and profile.Owned[uniform.Id] then
		local vest = accessoryPart(char, "CosmeticUniform", torso.Size + Vector3.new(0.08, 0.02, 0.08), uniform.Color, torso.CFrame)
		weld(torso, vest)
	end
	if head and profile.Passes.VIP then
		local tag = Instance.new("BillboardGui")
		tag.Name = "VipTag"
		tag.Size = UDim2.new(0, 54, 0, 22)
		tag.StudsOffset = Vector3.new(0, 2.4, 0)
		tag.AlwaysOnTop = false
		tag.MaxDistance = 60
		tag.Parent = char
		tag.Adornee = head
		local text = Instance.new("TextLabel")
		text.Size = UDim2.new(1, 0, 1, 0)
		text.BackgroundColor3 = Color3.fromRGB(30, 26, 14)
		text.BackgroundTransparency = 0.25
		text.TextColor3 = Color3.fromRGB(255, 214, 90)
		text.Font = Enum.Font.GothamBold
		text.TextSize = 16
		text.Text = "VIP"
		text.Parent = tag
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = text
	end
end

-- Lo llama MonetizationService despues de comprar o equipar algo
function PlayerService.RefreshAppearance(player)
	local char = player.Character
	if char then
		task.spawn(applyCosmetics, player, char)
		if lights[player] and lights[player].On then
			setBeam(player, false)
			setBeam(player, true)
		end
	end
end

---------------------------------------------------------------------
-- Entrada y salida de jugadores
---------------------------------------------------------------------
Players.CharacterAutoLoads = false

local function onPlayerAdded(player)
	task.spawn(loadProfile, player)
	lights[player] = freshLight(player)
	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid")
		task.spawn(applyCosmetics, player, char)
		if spawnResolver then
			local cf = spawnResolver(player)
			if cf then
				task.defer(function()
					if char.Parent and char:WaitForChild("HumanoidRootPart", 5) then
						char:PivotTo(cf)
					end
				end)
			end
		end
		-- Si revive con la linterna prendida, se la vuelve a dar
		task.spawn(function()
			if char:WaitForChild("RightHand", 3) or char:FindFirstChild("Right Arm") then
				local l = lights[player]
				if l and l.On and player.Character == char then
					setBeam(player, true)
				end
			end
		end)
		hum.Died:Connect(function()
			task.wait(3)
			if player.Parent and not caught[player] then
				player:LoadCharacter()
			end
		end)
	end)
	player:LoadCharacter()
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

-- Autoguardado
task.spawn(function()
	while true do
		task.wait(AUTOSAVE_EVERY)
		PlayerService.SaveAll()
	end
end)

Players.PlayerRemoving:Connect(function(player)
	flush(player)
	profiles[player] = nil
	inMatch[player] = nil
	caught[player] = nil
	shielded[player] = nil
	lights[player] = nil
	if bookHolder == player then
		bookHolder = nil
	end
end)

game:BindToClose(function()
	-- Todos a la vez, para no pasarse del tiempo que da Roblox al cerrar
	local pending = 0
	for _, player in ipairs(Players:GetPlayers()) do
		pending += 1
		task.spawn(function()
			flush(player)
			pending -= 1
		end)
	end
	local waited = 0
	while pending > 0 and waited < 25 do
		task.wait(0.25)
		waited += 0.25
	end
end)

return PlayerService
