-- PlayerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > PlayerService
-- Monedas y descubrimientos guardados (DataStore), linterna, quien esta en la partida, atrapados (espectadores)
-- y quien tiene el cuaderno.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))

local PlayerService = {}

local store = workspace:WaitForChild("Store")
local limbo = store:WaitForChild("Markers"):WaitForChild("Limbo")

local profiles = {}   -- [player] = {Coins, Pending, Loaded, Discovered, DiscDirty}
local inMatch = {}    -- [player] = true si juega la partida actual (los demas esperan en la sala)
local spawnResolver = nil
local caught = {}     -- [player] = true
local lights = {}     -- [player] = {On, Battery, Aim}
local bookHolder = nil

---------------------------------------------------------------------
-- Monedas guardadas
---------------------------------------------------------------------
local dataStore = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		dataStore = result
	else
		warn("DataStore no disponible, las monedas no se guardan: " .. tostring(result))
	end
end

local function key(player)
	return "p_" .. player.UserId
end

local function emptyDiscovered()
	return {Customers = {}, Anomalies = {}}
end

local function loadProfile(player)
	local profile = {Coins = 0, Pending = 0, Loaded = false, Discovered = emptyDiscovered(), DiscDirty = false}
	profiles[player] = profile
	if not dataStore then
		return
	end
	local ok, data = pcall(function()
		return dataStore:GetAsync(key(player))
	end)
	if ok then
		profile.Coins = (type(data) == "table" and tonumber(data.Coins)) or 0
		local saved = type(data) == "table" and type(data.Discovered) == "table" and data.Discovered or {}
		for _, kind in ipairs({"Customers", "Anomalies"}) do
			if type(saved[kind]) == "table" then
				for id, v in pairs(saved[kind]) do
					if type(id) == "string" and v == true then
						profile.Discovered[kind][id] = true
					end
				end
			end
		end
		profile.Loaded = true
	else
		warn("No se pudieron cargar las monedas de " .. player.Name .. ": " .. tostring(data))
	end
end

local function flush(player)
	local profile = profiles[player]
	if not profile or not dataStore or not profile.Loaded or (profile.Pending == 0 and not profile.DiscDirty) then
		return
	end
	local delta = profile.Pending
	local discovered = profile.Discovered
	profile.DiscDirty = false
	local ok, err = pcall(function()
		dataStore:UpdateAsync(key(player), function(old)
			old = if type(old) == "table" then old else {}
			old.Coins = math.max(0, (tonumber(old.Coins) or 0) + delta)
			old.Discovered = if type(old.Discovered) == "table" then old.Discovered else {}
			for kind, set in pairs(discovered) do
				old.Discovered[kind] = if type(old.Discovered[kind]) == "table" then old.Discovered[kind] else {}
				for id in pairs(set) do
					old.Discovered[kind][id] = true
				end
			end
			return old
		end)
	end)
	if not ok then
		profile.DiscDirty = true
	end
	if ok then
		profile.Pending = profile.Pending - delta
	else
		warn("No se pudieron guardar las monedas de " .. player.Name .. ": " .. tostring(err))
	end
end

function PlayerService.AddCoins(player, amount)
	local profile = profiles[player]
	if not profile or amount == 0 then
		return
	end
	profile.Coins = math.max(0, profile.Coins + amount)
	profile.Pending = profile.Pending + amount
end

function PlayerService.SaveAll()
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(flush, player)
	end
end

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
	profile.DiscDirty = true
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

local function buildFlashlight(char, hand)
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
	piece("Lens", Vector3.new(0.04, 0.34, 0.34), Color3.fromRGB(255, 246, 215), Enum.Material.Neon, CFrame.new(0, 0, -0.92) * along, Enum.PartType.Cylinder)
	piece("Switch", Vector3.new(0.08, 0.06, 0.14), Color3.fromRGB(150, 40, 35), Enum.Material.SmoothPlastic, CFrame.new(0, 0.14, -0.2))
	local emitter = piece("Emitter", Vector3.new(0.1, 0.1, 0.1), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, CFrame.new(0, 0, -0.96))
	emitter.Transparency = 1

	local spot = Instance.new("SpotLight")
	spot.Name = "Beam"
	spot.Face = Enum.NormalId.Front
	spot.Brightness = 8
	spot.Range = math.max(40, Config.Flashlight.Range)
	spot.Angle = 40
	spot.Color = Color3.fromRGB(255, 244, 214)
	spot.Shadows = true
	spot.Parent = emitter

	local glow = Instance.new("PointLight")
	glow.Range = 3
	glow.Brightness = 1.2
	glow.Color = Color3.fromRGB(255, 240, 210)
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
	beam.Width1 = 7
	beam.FaceCamera = true
	beam.Segments = 1
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Brightness = 2
	beam.Color = ColorSequence.new(Color3.fromRGB(255, 244, 214))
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
			buildFlashlight(char, hand)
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

function PlayerService.ResetFlashlights()
	for _, player in ipairs(Players:GetPlayers()) do
		lights[player] = {On = false, Battery = Config.Flashlight.Battery, Aim = nil}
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
			})
		end
	end
	return list
end

function PlayerService.LightState()
	local battery, on = {}, {}
	for player, l in pairs(lights) do
		battery[tostring(player.UserId)] = math.floor(l.Battery / Config.Flashlight.Battery * 100)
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

function PlayerService.Catch(player)
	if caught[player] then
		return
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
-- Entrada y salida de jugadores
---------------------------------------------------------------------
Players.CharacterAutoLoads = false

local function onPlayerAdded(player)
	task.spawn(loadProfile, player)
	lights[player] = {On = false, Battery = Config.Flashlight.Battery, Aim = nil}
	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid")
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

Players.PlayerRemoving:Connect(function(player)
	flush(player)
	profiles[player] = nil
	inMatch[player] = nil
	caught[player] = nil
	lights[player] = nil
	if bookHolder == player then
		bookHolder = nil
	end
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		flush(player)
	end
end)

return PlayerService
