-- DreadClient (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > DreadClient
-- Lo que hace sentir la persecucion en la pantalla de cada quien:
--   * Campo de vision: se abre al huir con algo cerca, se cierra al aguantar una puerta o al voltear hacia un susto.
--   * "glance" (Remotes.Scare): la camara gira sola un momento hacia algo que se asomo.
--   * Aguantar la puerta (DoorSiege): toma corta desde afuera, la puerta se comba y se sacude, y el minijuego:
--       Push   = tocar rapido el boton (o Espacio, E o clic)
--       Breath = mantener presionado mientras escucha y soltar para respirar

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Voice = require(Shared:WaitForChild("Voice"))
local GuiService = game:GetService("GuiService")
local Common = require(script.Parent:WaitForChild("UI"):WaitForChild("Common"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local holdEvent = Remotes:WaitForChild("DoorHold", 30)

local player = Players.LocalPlayer
local BASE_FOV = 70

local function rootPart()
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
end

---------------------------------------------------------------------
-- Voltear hacia algo
---------------------------------------------------------------------
local look = nil -- {Pos, Until, Strength}
Remotes.Scare.OnClientEvent:Connect(function(kind, pos, seconds, strength)
	if kind == "glance" and typeof(pos) == "Vector3" then
		look = {Pos = pos, Started = os.clock(), Until = os.clock() + math.clamp(tonumber(seconds) or 1, 0.2, 3), Strength = math.clamp(tonumber(strength) or 0.7, 0, 1)}
	elseif kind == "voice" and type(pos) == "string" then
		-- Alguien le habla solo a este jugador (el telefono): voz y texto. pos = id de la voz, seconds = el texto
		Voice.PlayLine(pos, {Channel = "Narration"})
		player:SetAttribute("Whispered", tostring(seconds))
	end
end)

---------------------------------------------------------------------
-- Interfaz de la puerta
---------------------------------------------------------------------
local make = Common.make
local gui = make("ScreenGui", {
	Name = "SiegeGui", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 40, Enabled = false,
	ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
}, player:WaitForChild("PlayerGui"))
-- Todo el fondo tambien cuenta como boton: nadie tiene que atinarle en pleno susto
local catcher = make("TextButton", {
	Name = "Anywhere", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 1, Selectable = false,
}, gui)
local title = Common.label(gui, {
	Name = "Title", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 58), Size = UDim2.new(0, 420, 0, 34),
	Text = "", TextSize = 26, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5,
})
local sub = Common.label(gui, {
	Name = "Sub", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 92), Size = UDim2.new(0, 420, 0, 20),
	Text = "", TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5, TextTransparency = 0.15,
})
for _, l in ipairs({title, sub}) do
	l.TextStrokeColor3 = Color3.new(0, 0, 0)
	l.TextStrokeTransparency = 0.35
end
local button = make("Frame", {
	Name = "Hold", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -34), Size = UDim2.fromOffset(132, 132),
	BackgroundColor3 = Color3.fromRGB(24, 17, 15), BackgroundTransparency = 0.25, ZIndex = 4,
}, gui)
make("UICorner", {CornerRadius = UDim.new(1, 0)}, button)
local ring = make("UIStroke", {Thickness = 7, Color = Color3.fromRGB(236, 196, 96), ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, button)
-- El aro se vacia como un reloj
local ringCut = make("UIGradient", {}, ring)
local word = Common.label(button, {
	Size = UDim2.fromScale(1, 1), Text = "PUSH!", TextSize = 27, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5,
})
local scale = make("UIScale", {Scale = 1}, button)

local function setRing(k, color)
	ring.Color = color
	k = math.clamp(k, 0, 1)
	-- Lleno de abajo hacia arriba: basta para leerse de un vistazo
	ringCut.Rotation = -90
	ringCut.Transparency = if k >= 0.99 then NumberSequence.new(0)
		elseif k <= 0.01 then NumberSequence.new(0.85)
		else NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(math.max(0.001, k - 0.005), 0),
			NumberSequenceKeypoint.new(math.min(0.999, k + 0.005), 0.85), NumberSequenceKeypoint.new(1, 0.85),
		})
end

---------------------------------------------------------------------
-- Asedio en curso
---------------------------------------------------------------------
local siege = nil   -- {Room, Door, Closed, Kind, Mode, Hits, Kick, KickV, Hold}
local pressing = false
local breath = 1

local function press(down)
	if not siege or pressing == down then
		return
	end
	pressing = down
	holdEvent:FireServer(down)
	if down then
		if siege.Mode == "Push" then
			siege.Push = 1
			scale.Scale = 0.9
			TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
			Sounds.Play("Footstep", siege.Door, {Volume = 0.35, PlaybackSpeed = 1.3 + math.random() * 0.3})
		else
			Sounds.Play("PlayerBreath", nil, {Volume = 0.35, PlaybackSpeed = 1.15, Duration = 0.55})
		end
	elseif siege.Mode == "Breath" then
		Sounds.Play("PlayerBreath", nil, {Volume = 0.4, Duration = 1.1})
	end
end

catcher.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		press(true)
	end
end)
catcher.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		press(false)
	end
end)
local KEYS = {[Enum.KeyCode.Space] = true, [Enum.KeyCode.E] = true, [Enum.KeyCode.ButtonA] = true, [Enum.KeyCode.ButtonX] = true}
UserInputService.InputBegan:Connect(function(input)
	if siege and KEYS[input.KeyCode] then
		press(true)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if siege and KEYS[input.KeyCode] then
		press(false)
	end
end)

local function roomOf(pos)
	local rooms = workspace:FindFirstChild("Store") and workspace.Store:FindFirstChild("Rooms")
	for _, room in ipairs(if rooms then rooms:GetChildren() else {}) do
		local zone, door = room:FindFirstChild("Zone"), room:FindFirstChild("Door")
		if zone and door then
			local p = zone.CFrame:PointToObjectSpace(pos)
			local h = zone.Size / 2
			-- Misma cuenta que StoreService.RegionOf: la zona, o la franja pegada a la puerta por el lado de adentro
			local point = room:FindFirstChild("DoorPoint")
			local deep = if point then (pos.X - point.Position.X) * (if zone.Position.X < point.Position.X then -1 else 1) else -1
			if (math.abs(p.X) <= h.X and math.abs(p.Z) <= h.Z) or (deep > 0.2 and deep < 2 and math.abs(pos.Z - point.Position.Z) < 3.6) then
				return room, door
			end
		end
	end
	return nil
end

local cutUntil = 0
local cutFrom = nil

-- Cabeza del monstruo que esta en esa puerta (el que haya mas cerca, a la vista)
local function headAt(door)
	local best, bestDist = nil, 16
	for _, model in ipairs(CollectionService:GetTagged("Monster")) do
		local head = model:IsDescendantOf(workspace) and model:FindFirstChild("Head", true)
		if head and head:IsA("BasePart") then
			local d = (head.Position - door.Position).Magnitude
			if d < bestDist then
				best, bestDist = head, d
			end
		end
	end
	return best
end

local CUT_TIME = 1.35

-- Toma desde afuera: de lado, con el monstruo y la puerta en cuadro. Dura poco y vuelve a los ojos del jugador.
local function cutaway(door)
	local zone = door.Parent:FindFirstChild("Zone")
	local head = headAt(door)
	if not zone or not head then
		return
	end
	local out = Vector3.new(math.sign(door.Position.X - zone.Position.X), 0, 0)
	-- El primer lugar desde donde se le ve la cabeza sin nada en medio
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip = CollectionService:GetTagged("Monster")
	table.insert(skip, player.Character)
	local blocks = workspace.Store:FindFirstChild("HeadBlocks")
	if blocks then
		table.insert(skip, blocks)
	end
	params.FilterDescendantsInstances = skip
	local best, bestRoom = nil, 0
	for _, o in ipairs({{2.4, 6.2, 4.6}, {2.4, -6.2, 4.6}, {4.5, 5.2, 5}, {4.5, -5.2, 5}, {7.5, 3, 5.6}, {7.5, -3, 5.6}, {9, 0.8, 6}}) do
		local spot = Vector3.new(door.Position.X, 0, door.Position.Z) + out * o[1] + Vector3.new(0, o[3], o[2])
		local ray = spot - head.Position
		local hit = workspace:Raycast(head.Position, ray, params)
		local clear = if hit then hit.Distance - 0.6 else ray.Magnitude
		if clear > bestRoom + 0.8 then
			best, bestRoom = head.Position + ray.Unit * clear, clear
		end
	end
	if not best or bestRoom < 2.6 then
		return -- no hay de donde verlo: mejor sin toma que una toma del techo
	end
	cutFrom = {Pos = best, Head = head, Door = door.Position, Look = head.Position:Lerp(door.Position, 0.25)}
	cutUntil = os.clock() + CUT_TIME
end

local function begin(room, door)
	local kind = door:GetAttribute("Siege")
	siege = {
		Room = room, Door = door, Closed = door:GetAttribute("ClosedCF") or door.CFrame, Kind = kind,
		Mode = door:GetAttribute("SiegeMode") or "Push", Hits = door:GetAttribute("SiegeHit") or 0,
		Kick = 0, KickV = 0, Hold = door:GetAttribute("SiegeHold") or 1, Push = 0, Started = os.clock(),
	}
	pressing, breath = false, 1
	cutaway(door)
	gui.Enabled = true
	player:SetAttribute("InSiege", true) -- el resto de la interfaz se aparta
	button.BackgroundColor3 = Color3.fromRGB(24, 17, 15)
end

local function finish()
	local s = siege
	siege = nil
	pressing = false
	gui.Enabled = false
	player:SetAttribute("InSiege", nil)
	if s and s.Door.Parent and not s.Door:GetAttribute("Open") then
		s.Door.CFrame = s.Closed
	end
end

---------------------------------------------------------------------
-- La puerta de todos los asedios (tambien se ve desde afuera)
---------------------------------------------------------------------
local shaking = {} -- [puerta] = {Closed, Hits, Kick, KickV}

local function shakeDoors(dt)
	local rooms = workspace:FindFirstChild("Store") and workspace.Store:FindFirstChild("Rooms")
	for _, room in ipairs(if rooms then rooms:GetChildren() else {}) do
		local door, zone = room:FindFirstChild("Door"), room:FindFirstChild("Zone")
		if door and zone then
			local s = shaking[door]
			if door:GetAttribute("Siege") and not door:GetAttribute("Open") then
				if not s then
					s = {Closed = door:GetAttribute("ClosedCF") or door.CFrame, Hits = door:GetAttribute("SiegeHit") or 0, Kick = 0, KickV = 0}
					shaking[door] = s
				end
				local hits = door:GetAttribute("SiegeHit") or 0
				if hits ~= s.Hits then
					s.Hits = hits
					s.KickV += 2.4
					local root = rootPart()
					if root and (root.Position - door.Position).Magnitude < 16 then
						s.Shake = 1
					end
				end
				-- Resorte amortiguado: el golpe la abre un instante y vuelve; con la barra baja se queda entreabierta
				local rest = (1 - (door:GetAttribute("SiegeHold") or 1)) * 0.11
				s.KickV += ((rest - s.Kick) * 210 - s.KickV * 15) * dt
				s.Kick += s.KickV * dt
				local half = door.Size.Z / 2
				local inward = if zone.Position.X < door.Position.X then -1 else 1
				local jitter = math.noise(os.clock() * 19, 1.7) * 0.006
				door.CFrame = s.Closed * CFrame.new(0, 0, -half) * CFrame.Angles(0, (math.max(-0.02, s.Kick) + jitter) * inward, 0) * CFrame.new(0, 0, half)
			elseif s then
				shaking[door] = nil
				if not door:GetAttribute("Open") then
					door.CFrame = s.Closed
				end
			end
		end
	end
end

---------------------------------------------------------------------
-- Cada cuadro
---------------------------------------------------------------------
local GOLD, RED, BLUE = Color3.fromRGB(236, 196, 96), Color3.fromRGB(222, 74, 56), Color3.fromRGB(140, 190, 220)
local fov = BASE_FOV
local shake = 0
local cutState = nil

local function nearestMonster(from)
	local best, bestDist = nil, 60
	for _, m in ipairs(CollectionService:GetTagged("Monster")) do
		if m:IsDescendantOf(workspace) and m:GetAttribute("MonsterRun") then
			local d = (m:GetPivot().Position - from).Magnitude
			if d < bestDist then
				best, bestDist = m, d
			end
		end
	end
	return best, bestDist
end

RunService:BindToRenderStep("DreadCamera", Enum.RenderPriority.Camera.Value + 3, function(dt)
	local cam = workspace.CurrentCamera
	local root = rootPart()
	if not cam then
		return
	end
	shakeDoors(dt)

	-- Entrar y salir del asedio
	local room, door
	if root and not root.Anchored then
		room, door = roomOf(root.Position)
	end
	if siege and (not door or door ~= siege.Door or not door:GetAttribute("Siege")) then
		finish()
	elseif not siege and door and door:GetAttribute("Siege") then
		begin(room, door)
	end

	local goalFov = BASE_FOV
	if siege then
		local s = siege
		local hold = s.Door:GetAttribute("SiegeHold") or 1
		s.Hold += (hold - s.Hold) * math.min(1, dt * 14)
		s.Push = math.max(0, s.Push - dt * 5)
		local cue = s.Door:GetAttribute("SiegeCue")
		local hits = s.Door:GetAttribute("SiegeHit") or 0
		if hits ~= s.Hits then
			s.Hits = hits
			shake = 1
			Common.Rumble("GameplayCollision")
		end
		goalFov = 52 + s.Hold * 6
		if s.Mode == "Push" then
			title.Text = "HOLD THE DOOR"
			sub.Text = "Tap as fast as you can!"
			word.Text = "PUSH!"
			setRing(s.Hold, if s.Hold < 0.35 then RED else GOLD)
		else
			-- El aire que queda: se gasta mientras se aguanta y vuelve al soltar
			breath = math.clamp(breath + (if pressing then -dt / 4.2 else dt / 1.1), 0, 1)
			if breath <= 0 and pressing then
				press(false)
			end
			if cue == "listen" then
				title.Text = "SHE'S LISTENING"
				sub.Text = "Hold your breath!"
				word.Text = if pressing then "..." else "HOLD"
			else
				title.Text = "BREATHE"
				sub.Text = "Let go and get your breath back."
				word.Text = if pressing then "LET GO" else "..."
			end
			title.TextColor3 = if cue == "listen" then RED else Common.PAPER or Color3.new(1, 1, 1)
			setRing(breath, if breath < 0.3 then RED else BLUE)
		end
		button.BackgroundTransparency = if pressing then 0.05 else 0.25
		if s.Mode == "Push" and s.Hold < 0.4 then
			scale.Scale = 1 + math.sin(os.clock() * 16) * 0.05
		end
	elseif root and not root.Anchored then
		local m, d = nearestMonster(root.Position)
		if m then
			-- Huyendo con algo cerca: la vista se abre. Y late mas fuerte entre mas cerca.
			local near = math.clamp(1 - (d - 5) / 24, 0, 1)
			local speed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
			goalFov = BASE_FOV + near * (if speed > 6 then 11 else -5) + math.sin(os.clock() * (5 + near * 5)) * near * 1.2
			shake = math.max(shake, near * near * 0.22)
		end
	end

	-- Voltear hacia un susto
	if look and os.clock() < look.Until and cam.CameraType == Enum.CameraType.Custom and not siege then
		local e = os.clock() - look.Started
		local w = math.clamp(e / 0.18, 0, 1) * math.clamp((look.Until - os.clock()) / 0.25, 0, 1) * look.Strength
		local to = look.Pos - cam.CFrame.Position
		if to.Magnitude > 1 then
			-- Con "Reducir movimiento" la vista no se gira sola ni se acerca de golpe
			if not GuiService.ReducedMotionEnabled then
				cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(cam.CFrame.Position, look.Pos), 1 - math.exp(-dt * 11 * w))
				goalFov = math.min(goalFov, BASE_FOV - 24 * w)
			end
		end
	elseif look and os.clock() >= look.Until then
		look = nil
	end

	-- Toma desde afuera
	if siege and os.clock() < cutUntil and cutFrom then
		if not cutState then
			cutState = cam.CameraType
			cam.CameraType = Enum.CameraType.Scriptable
		end
		local k = 1 - (cutUntil - os.clock()) / CUT_TIME
		if cutFrom.Head.Parent then
			cutFrom.Look = cutFrom.Look:Lerp(cutFrom.Head.Position:Lerp(cutFrom.Door, 0.25), 1 - math.exp(-dt * 8))
		end
		cam.CFrame = CFrame.lookAt(cutFrom.Pos:Lerp(cutFrom.Look, 0.14 * k), cutFrom.Look)
			* CFrame.Angles(math.noise(os.clock() * 7, 0.2) * 0.02, math.noise(0.4, os.clock() * 7) * 0.02, math.rad(4))
		fov = 66
	elseif cutState then
		cam.CameraType = cutState
		cutState = nil
		shake = 0.8
		-- La camara de Roblox sigue desde donde quedo mirando: se le deja de frente a la puerta, no al techo
		if siege and root then
			local head = root.Position + Vector3.new(0, 2, 0)
			local at = siege.Door.Position
			local flatWay = Vector3.new(head.X - at.X, 0, head.Z - at.Z)
			local back = if flatWay.Magnitude > 0.5 then flatWay.Unit else Vector3.new(1, 0, 0)
			cam.CFrame = CFrame.lookAt(head + back * 6 + Vector3.new(0, 1.2, 0), Vector3.new(at.X, head.Y, at.Z))
		end
	end

	fov += (goalFov - fov) * (1 - math.exp(-dt * 7))
	if cam.CameraType == Enum.CameraType.Custom or cutState then
		cam.FieldOfView = math.clamp(fov, 40, 86)
	end
	if shake > 0.01 and not GuiService.ReducedMotionEnabled and cam.CameraType == Enum.CameraType.Custom then
		-- Solo desplaza (no gira): los giros se le sumarian a la camara de Roblox
		local t = os.clock() * 28
		cam.CFrame *= CFrame.new(math.noise(t, 0.1) * 0.34 * shake, math.noise(0.7, t) * 0.34 * shake, 0)
	end
	shake = math.max(0, shake - dt * 2.6)
end)

-- Si el jugador reaparece o la noche termina a medias, nada se queda pegado
player.CharacterAdded:Connect(function()
	if siege then
		finish()
	end
	local cam = workspace.CurrentCamera
	if cutState and cam then
		cam.CameraType = cutState
		cutState = nil
	end
	look = nil
end)
