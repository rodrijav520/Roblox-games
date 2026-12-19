-- StoreService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > StoreService
-- Maneja la tienda: productos, cortina, luz, puertas de los cuartos, Canelo, la nota y el reloj.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local StoreService = {}

local store = workspace:WaitForChild("Store")
local shutter = store:WaitForChild("Shutter")
local lamp = store:WaitForChild("Lamp")
local markers = store:WaitForChild("Markers")
local rooms = store:WaitForChild("Rooms")
local shopZone = store:WaitForChild("Zones"):WaitForChild("Shop")

local shutterUp = shutter.CFrame
local shutterDown = shutterUp - Vector3.new(0, 4.1, 0)
local shutterIsDown = false

local held = {} -- [player] = productId

---------------------------------------------------------------------
-- Productos
---------------------------------------------------------------------
function StoreService.SetupProducts(onGrab)
	local folder = store:WaitForChild("Products")
	for _, product in ipairs(Config.Products) do
		local part = folder:FindFirstChild(product.Id)
		if part then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Grab"
			prompt.ObjectText = product.Name
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 8
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
			prompt.Triggered:Connect(function(player)
				held[player] = product.Id
				if onGrab then
					onGrab(player, product)
				end
			end)
		else
			warn("Missing product part: " .. product.Id)
		end
	end
end

function StoreService.GetHeld(player)
	return held[player]
end

function StoreService.ClearHeld(player)
	held[player] = nil
end

function StoreService.ClearAllHeld()
	held = {}
end

---------------------------------------------------------------------
-- Cortina, luz y sustos
---------------------------------------------------------------------
function StoreService.ShutterDown()
	if shutterIsDown then
		return
	end
	shutterIsDown = true
	TweenService:Create(shutter, TweenInfo.new(0.6, Enum.EasingStyle.Quad), {CFrame = shutterDown}):Play()
end

function StoreService.ShutterUp()
	if not shutterIsDown then
		return
	end
	shutterIsDown = false
	TweenService:Create(shutter, TweenInfo.new(1.2, Enum.EasingStyle.Quad), {CFrame = shutterUp}):Play()
end

local function lampLight()
	return lamp:FindFirstChildOfClass("PointLight")
end

local lightsOut = false

function StoreService.Flicker(times)
	local light = lampLight()
	if not light then
		return
	end
	task.spawn(function()
		for _ = 1, times or 6 do
			if lightsOut then
				return
			end
			light.Enabled = false
			lamp.Material = Enum.Material.SmoothPlastic
			task.wait(0.08 + math.random() * 0.12)
			if lightsOut then
				return
			end
			light.Enabled = true
			lamp.Material = Enum.Material.Neon
			task.wait(0.05 + math.random() * 0.15)
		end
	end)
end

function StoreService.LightsOut(seconds)
	local light = lampLight()
	if not light then
		return
	end
	lightsOut = true
	light.Enabled = false
	lamp.Material = Enum.Material.SmoothPlastic
	task.delay(seconds, function()
		lightsOut = false
		light.Enabled = true
		lamp.Material = Enum.Material.Neon
	end)
end

-- Mientras Mr. Bag esta adentro la tienda queda en penumbra (asi se nota la linterna)
local normalBrightness = nil
function StoreService.SetDim(on)
	local light = lampLight()
	if not light then
		return
	end
	normalBrightness = normalBrightness or light.Brightness
	light.Brightness = if on then normalBrightness * 0.18 else normalBrightness
	lamp.Color = if on then Color3.fromRGB(120, 115, 100) else Color3.fromRGB(255, 250, 230)
end

-- Alguien golpea la reja: la cortina tiembla
function StoreService.Knock(times)
	task.spawn(function()
		local base = if shutterIsDown then shutterDown else shutterUp
		for _ = 1, times or 4 do
			shutter.CFrame = base * CFrame.new(0, 0, -0.15)
			task.wait(0.07)
			shutter.CFrame = base
			task.wait(0.35)
		end
	end)
end

---------------------------------------------------------------------
-- Cuartos con puerta (bodega y cuarto frio)
---------------------------------------------------------------------
local doorInfo = {} -- [roomName] = {Door, Closed, Opened}

local function setDoor(name, open)
	local info = doorInfo[name]
	if not info then
		return
	end
	info.Door:SetAttribute("Open", open)
	TweenService:Create(info.Door, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {CFrame = if open then info.Opened else info.Closed}):Play()
	info.Prompt.ActionText = if open then "Close" else "Open"
end

function StoreService.SetupDoors()
	for _, room in ipairs(rooms:GetChildren()) do
		local d = room:FindFirstChild("Door")
		if d then
			local closed = d.CFrame
			local half = d.Size.Z / 2
			-- Gira desde la orilla del frente, hacia adentro del cuarto
			local inward = if room.Zone.Position.X < d.Position.X then 1 else -1
			local opened = closed * CFrame.new(0, 0, -half) * CFrame.Angles(0, math.rad(95) * inward, 0) * CFrame.new(0, 0, half)
			local prompt = Instance.new("ProximityPrompt")
			prompt.ObjectText = if room.Name == "Bodega" then "Storeroom" else "Cooler"
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 7
			prompt.RequiresLineOfSight = false
			prompt.Parent = d
			doorInfo[room.Name] = {Door = d, Closed = closed, Opened = opened, Prompt = prompt}
			prompt.Triggered:Connect(function()
				setDoor(room.Name, not d:GetAttribute("Open"))
			end)
			setDoor(room.Name, true)
		end
	end
end

function StoreService.OpenAllDoors()
	for name in pairs(doorInfo) do
		setDoor(name, true)
	end
end

function StoreService.IsDoorOpen(roomName)
	local info = doorInfo[roomName]
	return info ~= nil and info.Door:GetAttribute("Open") == true
end

local function inside(zonePart, pos, margin)
	local p = zonePart.CFrame:PointToObjectSpace(pos)
	local s = zonePart.Size / 2 - Vector3.new(margin, 0, margin)
	return math.abs(p.X) <= s.X and math.abs(p.Z) <= s.Z
end

-- "Shop", "Bodega", "Cooler" o nil (pared, afuera)
function StoreService.RegionOf(pos, margin)
	margin = margin or 0
	if inside(shopZone, pos, margin) then
		return "Shop"
	end
	for _, room in ipairs(rooms:GetChildren()) do
		if inside(room.Zone, pos, margin) then
			return room.Name
		end
	end
	return nil
end

function StoreService.DoorPoint(roomName)
	local room = rooms:FindFirstChild(roomName)
	return room and room.DoorPoint.Position
end

-- Un jugador esta a salvo si esta en un cuarto con la puerta cerrada (y Mr. Bag no esta adentro)
function StoreService.IsHidden(pos, bagPos)
	local region = StoreService.RegionOf(pos)
	if region == nil or region == "Shop" then
		return false
	end
	if StoreService.IsDoorOpen(region) then
		return false
	end
	return bagPos == nil or StoreService.RegionOf(bagPos) ~= region
end

function StoreService.Marker(name)
	return markers:FindFirstChild(name)
end

---------------------------------------------------------------------
-- Canelo ladra
---------------------------------------------------------------------
function StoreService.CaneloBark()
	local canelo = workspace:FindFirstChild("Street") and workspace.Street:FindFirstChild("Canelo")
	if not canelo then
		return
	end
	local head = canelo:FindFirstChild("Head")
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 110, 0, 40)
	gui.StudsOffset = Vector3.new(0, 2, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = head
	gui.Parent = head
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.Text = "WOOF! WOOF!"
	l.TextColor3 = Color3.fromRGB(255, 235, 180)
	l.TextStrokeTransparency = 0.2
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.Parent = gui
	task.spawn(function()
		local base = canelo:GetPivot()
		for _ = 1, 6 do
			canelo:PivotTo(base * CFrame.new(0, 0.4, 0))
			task.wait(0.12)
			canelo:PivotTo(base)
			task.wait(0.12)
		end
		task.wait(1.5)
		gui:Destroy()
	end)
end

---------------------------------------------------------------------
-- Nota de Doña Licha en el mostrador
---------------------------------------------------------------------
local notePart = store:WaitForChild("Note")
local notePrompt = Instance.new("ProximityPrompt")
notePrompt.ActionText = "Read"
notePrompt.ObjectText = "Note"
notePrompt.HoldDuration = 0
notePrompt.MaxActivationDistance = 7
notePrompt.RequiresLineOfSight = false
notePrompt.Enabled = false
notePrompt.Parent = notePart
local noteIndex = nil

function StoreService.SetupNote(onRead)
	notePrompt.Triggered:Connect(function(player)
		if noteIndex and onRead then
			onRead(player, noteIndex)
		end
	end)
end

function StoreService.ShowNote(index)
	noteIndex = index
	notePart.Transparency = if index then 0 else 1
	notePrompt.Enabled = index ~= nil
end

---------------------------------------------------------------------
-- Reloj de pared
---------------------------------------------------------------------
local clockLabel = store:WaitForChild("WallClock"):FindFirstChild("Label", true)

function StoreService.SetWallClock(text)
	if clockLabel then
		clockLabel.Text = text
	end
end

return StoreService
