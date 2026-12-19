-- PlayerService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > PlayerService
-- Monedas guardadas (DataStore), linterna, jugadores atrapados (espectadores) y quien tiene el cuaderno.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local PlayerService = {}

local store = workspace:WaitForChild("Store")
local limbo = store:WaitForChild("Markers"):WaitForChild("Limbo")

local profiles = {}   -- [player] = {Coins, Pending, Loaded}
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

local function loadProfile(player)
	local profile = {Coins = 0, Pending = 0, Loaded = false}
	profiles[player] = profile
	if not dataStore then
		return
	end
	local ok, data = pcall(function()
		return dataStore:GetAsync(key(player))
	end)
	if ok then
		profile.Coins = (type(data) == "table" and tonumber(data.Coins)) or 0
		profile.Loaded = true
	else
		warn("No se pudieron cargar las monedas de " .. player.Name .. ": " .. tostring(data))
	end
end

local function flush(player)
	local profile = profiles[player]
	if not profile or not dataStore or not profile.Loaded or profile.Pending == 0 then
		return
	end
	local delta = profile.Pending
	local ok, err = pcall(function()
		dataStore:UpdateAsync(key(player), function(old)
			old = if type(old) == "table" then old else {}
			old.Coins = math.max(0, (tonumber(old.Coins) or 0) + delta)
			return old
		end)
	end)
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

local function setBeam(player, on)
	local root = rootOf(player)
	if not root then
		return
	end
	local beam = root:FindFirstChild("FlashlightBeam")
	if not beam then
		beam = Instance.new("SpotLight")
		beam.Name = "FlashlightBeam"
		beam.Face = Enum.NormalId.Front
		beam.Range = Config.Flashlight.Range
		beam.Angle = 50
		beam.Brightness = 6
		beam.Color = Color3.fromRGB(255, 245, 210)
		beam.Shadows = true
		beam.Parent = root
	end
	beam.Enabled = on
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
	if l.On then
		l.On = false
	elseif l.Battery > 0 then
		l.On = true
	end
	setBeam(player, l.On)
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
		if not caught[player] and root and hum and hum.Health > 0 then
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
-- Entrada y salida de jugadores
---------------------------------------------------------------------
Players.CharacterAutoLoads = false

local function onPlayerAdded(player)
	task.spawn(loadProfile, player)
	lights[player] = {On = false, Battery = Config.Flashlight.Battery, Aim = nil}
	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid")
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
