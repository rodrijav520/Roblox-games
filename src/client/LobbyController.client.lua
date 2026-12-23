-- LobbyController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > LobbyController
-- Parte del cliente de la plaza de espera: nieve que sigue a la camara, luces del arbol que parpadean suave,
-- diapositivas de la pantalla gigante, ambiente invernal y letreros de los aros que solo se ven cuando el
-- jugador esta en la plaza (no a traves de las paredes de la tienda) y se desvanecen de cerca. Tambien mueve las
-- plataformas del parkour (con el reloj del servidor, para que todos las vean igual) y hunde las marcadas con "!".
-- Todo se apaga al salir del lobby.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))

local player = Players.LocalPlayer
local ORIGIN = Config.Lobby.Origin
-- Misma medida minima que usa LobbyService
local HALF_X = math.max(Config.Lobby.Size and Config.Lobby.Size.X or 0, 200) / 2
local HALF_Z = math.max(Config.Lobby.Size and Config.Lobby.Size.Z or 0, 150) / 2
local SLIDES = Config.Lobby.Slides or {}
local SLIDE_TIME = 7

local inLobby = false
local lobby = nil
local signGuis = {}      -- {Gui = BillboardGui de cada aro, Alpha}
local screenGuis = {}    -- SurfaceGui de la pantalla gigante y de las placas de los aros
local screenGui = nil    -- SurfaceGui de la pantalla gigante
local movers = {}        -- plataformas y barras del parkour que se mueven en este cliente
local sinks = {}         -- [pieza] = true mientras se esta hundiendo (false = quieta)
local floorParts = {}    -- piezas que pueden llevar o hundir al jugador (filtro del rayo)
local treeBalls = {}     -- {Part, Base, Phase}
local treeGlows = {}     -- {Light, Base, Phase}

---------------------------------------------------------------------
-- Busca las piezas del lobby (se vuelve a llamar al entrar por si se crearon o cambiaron)
---------------------------------------------------------------------
local function collect()
	lobby = workspace:FindFirstChild("Lobby")
	table.clear(signGuis)
	table.clear(treeBalls)
	table.clear(treeGlows)
	table.clear(screenGuis)
	table.clear(movers)
	table.clear(sinks)
	table.clear(floorParts)
	screenGui = nil
	if not lobby then
		return
	end
	local signFolder = lobby:FindFirstChild("Signs")
	if signFolder then
		for _, anchor in ipairs(signFolder:GetChildren()) do
			local bb = anchor:FindFirstChildOfClass("BillboardGui")
			if bb then
				table.insert(signGuis, {Gui = bb, Alpha = nil})
			end
		end
	end
	local rings = lobby:FindFirstChild("Rings")
	if rings then
		for _, d in ipairs(rings:GetDescendants()) do
			if d:IsA("SurfaceGui") then
				table.insert(screenGuis, d)
			end
		end
	end
	local parkour = lobby:FindFirstChild("Parkour")
	if parkour then
		for _, d in ipairs(parkour:GetChildren()) do
			if d:IsA("BasePart") then
				local motion = d:GetAttribute("Motion")
				if motion then
					local spin = d:GetAttribute("Spin")
					table.insert(movers, {Part = d, Kind = motion, Base = d:GetAttribute("Base"), Amp = d:GetAttribute("Amp"),
						Period = d:GetAttribute("Period"), Spin = spin})
					if motion == "Bar" then
						-- La barra empuja a quien toca, como una cinta que gira
						d.AssemblyAngularVelocity = Vector3.new(0, spin, 0)
					else
						table.insert(floorParts, d)
					end
				elseif d:GetAttribute("Sink") then
					sinks[d] = false
					table.insert(floorParts, d)
				elseif d:GetAttribute("Flow") then
					d.AssemblyLinearVelocity = d:GetAttribute("Flow")
				end
			end
		end
	end
	local screen = lobby:FindFirstChild("Screen")
	local board = screen and screen:FindFirstChild("Board")
	screenGui = board and board:FindFirstChildOfClass("SurfaceGui")
	if screenGui then
		table.insert(screenGuis, screenGui)
	end
	local tree = lobby:FindFirstChild("Tree")
	if tree then
		local lights = tree:FindFirstChild("TreeLights")
		if lights then
			for i, b in ipairs(lights:GetChildren()) do
				if b:IsA("BasePart") then
					table.insert(treeBalls, {Part = b, Base = b:GetAttribute("Base") or b.Color, Phase = i * 0.9 + (b:GetAttribute("Group") or 0) * 2.1})
				end
			end
		end
		local glows = tree:FindFirstChild("TreeGlow")
		if glows then
			for i, g in ipairs(glows:GetDescendants()) do
				if g:IsA("PointLight") then
					table.insert(treeGlows, {Light = g, Base = g:GetAttribute("Base") or g.Brightness, Phase = i * 1.7})
				end
			end
		end
	end
end

---------------------------------------------------------------------
-- Nieve: una pieza invisible sobre la camara con un emisor
---------------------------------------------------------------------
local snowPart = nil
local snowEmitter = nil

local function ensureSnow()
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	if snowPart and snowPart.Parent == cam then
		return snowPart
	end
	if snowPart then
		snowPart:Destroy()
	end
	snowPart = Instance.new("Part")
	snowPart.Name = "LobbySnow"
	snowPart.Anchored = true
	snowPart.CanCollide = false
	snowPart.CanQuery = false
	snowPart.CanTouch = false
	snowPart.CastShadow = false
	snowPart.Transparency = 1
	snowPart.Size = Vector3.new(70, 1, 70)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Snow"
	e.Enabled = false
	-- Menos copos en celular
	e.Rate = if UserInputService.PreferredInput == Enum.PreferredInput.Touch then 40 else 100
	e.Lifetime = NumberRange.new(5, 7)
	e.Speed = NumberRange.new(8, 11)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.SpreadAngle = Vector2.new(12, 12)
	e.Acceleration = Vector3.new(3, 0, 1)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-60, 60)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(1, 0.14),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.1, 0.15),
		NumberSequenceKeypoint.new(0.85, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Color = ColorSequence.new(Color3.fromRGB(245, 248, 255))
	e.LightEmission = 0.35
	e.LightInfluence = 0.2
	e.Parent = snowPart
	snowEmitter = e
	snowPart.Parent = cam
	return snowPart
end

RunService.Heartbeat:Connect(function()
	if inLobby and snowPart and snowPart.Parent then
		local cam = workspace.CurrentCamera
		if cam then
			snowPart.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 30, 0))
		end
	end
end)

---------------------------------------------------------------------
-- Luces del arbol: respiracion muy lenta (periodo de unos 6 a 9 segundos, nunca un parpadeo rapido).
-- Se actualiza 10 veces por segundo con cambios minimos, solo en el lobby.
---------------------------------------------------------------------
local DIM = Color3.fromRGB(30, 30, 34)
local blinkClock = 0
local blinkTime = 0
RunService.Heartbeat:Connect(function(dt)
	if not inLobby then
		return
	end
	blinkClock += dt
	if blinkClock < 1 / 10 then
		return
	end
	blinkTime += blinkClock
	blinkClock = 0
	for _, b in ipairs(treeBalls) do
		if b.Part.Parent then
			local f = 0.5 + 0.5 * math.sin(blinkTime * 0.8 + b.Phase)
			b.Part.Color = b.Base:Lerp(DIM, (1 - f) * 0.35)
		end
	end
	for _, g in ipairs(treeGlows) do
		if g.Light.Parent then
			g.Light.Brightness = g.Base * (0.92 + 0.08 * math.sin(blinkTime * 0.7 + g.Phase))
		end
	end
end)

---------------------------------------------------------------------
-- Parkour: vaiven, giro y bloques que se hunden. Cada cliente mueve sus piezas (no cuesta red).
---------------------------------------------------------------------
local SINK_WARN, SINK_DOWN, SINK_AWAY = 0.8, 0.35, 2.4
local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Include

-- La pieza del parkour sobre la que esta parado el jugador (nil si va saltando o esta en otra cosa)
local function floorUnder()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 or hum.FloorMaterial == Enum.Material.Air then
		return nil, nil
	end
	if hum:GetState() == Enum.HumanoidStateType.Jumping then
		return nil, nil
	end
	floorParams.FilterDescendantsInstances = floorParts
	local reach = hum.HipHeight + root.Size.Y / 2 + 0.8
	-- Un bloque de 1.6 de ancho: tambien cuenta si solo un pie esta en la orilla
	local hit = workspace:Blockcast(root.CFrame, Vector3.new(1.6, 0.2, 1.6), Vector3.new(0, -reach, 0), floorParams)
	if hit then
		return hit.Instance, root
	end
	return nil, nil
end

local function sink(p)
	sinks[p] = true
	local base = p:GetAttribute("Base")
	local color = p.Color
	task.spawn(function()
		-- Aviso: cruje, parpadea en naranja y tiembla
		Sounds.Play("Knock", p, {Volume = 0.45, PlaybackSpeed = 1.8, Duration = 0.8})
		local start = os.clock()
		while os.clock() - start < SINK_WARN and p.Parent do
			local t = os.clock() - start
			p.Color = if math.floor(t * 8) % 2 == 0 then Color3.fromRGB(255, 140, 40) else color
			p.CFrame = base * CFrame.new(math.sin(t * 70) * 0.12, 0, 0)
			RunService.PreSimulation:Wait()
		end
		if p.Parent then
			p.Color = color
			p.CanCollide = false
			TweenService:Create(p, TweenInfo.new(SINK_DOWN, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{CFrame = base - Vector3.new(0, 9, 0), Transparency = 0.7}):Play()
			task.wait(SINK_DOWN + SINK_AWAY)
		end
		if p.Parent then
			p.CFrame = base
			p.Transparency = 0
			p.CanCollide = true
			sinks[p] = false
		end
	end)
end

RunService.PreSimulation:Connect(function()
	if not inLobby or (#movers == 0 and next(sinks) == nil) then
		return
	end
	local floor, root = floorUnder()
	if floor and sinks[floor] == false then
		sink(floor)
	end
	local now = workspace:GetServerTimeNow()
	for _, m in ipairs(movers) do
		local p = m.Part
		if not p.Parent then
			continue
		end
		local cf
		if m.Kind == "Move" then
			cf = m.Base + m.Amp * math.sin((now % m.Period) / m.Period * math.pi * 2)
		else
			cf = m.Base * CFrame.Angles(0, (now % (math.pi * 2 / math.abs(m.Spin))) * m.Spin, 0)
		end
		-- Quien va encima se mueve con la pieza (una pieza anclada no arrastra al personaje por si sola)
		if p == floor then
			root.CFrame = cf * p.CFrame:ToObjectSpace(root.CFrame)
		end
		p.CFrame = cf
	end
end)

---------------------------------------------------------------------
-- Letreros de los aros: de cerca se desvanecen para no tapar la pantalla (en el piso queda la placa)
---------------------------------------------------------------------
local FADE_NEAR, FADE_FAR = 24, 38

local function fadeSigns()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	for _, sign in ipairs(signGuis) do
		local anchor = sign.Gui.Adornee
		if anchor then
			local distance = (cam.CFrame.Position - anchor.Position).Magnitude
			local alpha = math.floor(math.clamp((distance - FADE_NEAR) / (FADE_FAR - FADE_NEAR), 0, 1) * 10 + 0.5) / 10
			if alpha ~= sign.Alpha then
				sign.Alpha = alpha
				sign.Gui.Enabled = inLobby and alpha > 0
				for _, text in ipairs(sign.Gui:GetChildren()) do
					if text:IsA("TextLabel") then
						text.TextTransparency = 1 - alpha
						text.TextStrokeTransparency = 1 - 0.7 * alpha
					end
				end
			end
		end
	end
end

task.spawn(function()
	while true do
		if inLobby then
			fadeSigns()
		end
		task.wait(0.1)
	end
end)

---------------------------------------------------------------------
-- Diapositivas de la pantalla
---------------------------------------------------------------------
local slideIndex = 1
task.spawn(function()
	while true do
		task.wait(SLIDE_TIME)
		if inLobby and screenGui and screenGui.Parent and #SLIDES > 1 then
			local title = screenGui:FindFirstChild("SlideTitle", true)
			local body = screenGui:FindFirstChild("SlideBody", true)
			local dots = screenGui:FindFirstChild("Dots", true)
			if title and body then
				local fadeOut = TweenInfo.new(0.35)
				TweenService:Create(title, fadeOut, {TextTransparency = 1}):Play()
				TweenService:Create(body, fadeOut, {TextTransparency = 1}):Play()
				task.wait(0.4)
				slideIndex = slideIndex % #SLIDES + 1
				title.Text = SLIDES[slideIndex].Title
				body.Text = SLIDES[slideIndex].Body
				if dots then
					for i = 1, #SLIDES do
						local dot = dots:FindFirstChild("Dot" .. i)
						if dot then
							dot.BackgroundColor3 = if i == slideIndex then Color3.fromRGB(255, 214, 120) else Color3.fromRGB(80, 84, 104)
						end
					end
				end
				local fadeIn = TweenInfo.new(0.35)
				TweenService:Create(title, fadeIn, {TextTransparency = 0}):Play()
				TweenService:Create(body, fadeIn, {TextTransparency = 0}):Play()
			end
		end
	end
end)

---------------------------------------------------------------------
-- Ambiente invernal: viento frio, y la lluvia de la tienda baja de volumen
---------------------------------------------------------------------
local wind = nil
local music = nil
local rainVolume = nil

local function fade(sound, volume, seconds)
	if sound and sound.Parent then
		TweenService:Create(sound, TweenInfo.new(seconds), {Volume = volume}):Play()
	end
end

local function setAmbience(on)
	local rain = SoundService:FindFirstChild("Rain")
	if on then
		if not wind then
			wind = Sounds.Loop("LobbyWind", nil, {Volume = 0})
			fade(wind, Sounds.List.LobbyWind.Volume, 2)
		end
		if not music then
			music = Sounds.Loop("LobbyMusic", nil, {Volume = 0})
			fade(music, Sounds.List.LobbyMusic.Volume, 3)
		end
		if rain and rain:IsA("Sound") and not rainVolume then
			rainVolume = rain.Volume
			fade(rain, rainVolume * 0.3, 2)
		end
	else
		-- Ojo: ipairs({nil, x}) se detiene en el primer nil, por eso no se usa una lista aqui
		for _, s in {wind or false, music or false} do
			if s then
				fade(s, 0, 1.5)
				task.delay(1.6, function()
					s:Destroy()
				end)
			end
		end
		wind, music = nil, nil
		if rain and rainVolume then
			fade(rain, rainVolume, 2)
		end
		rainVolume = nil
	end
end

---------------------------------------------------------------------
-- Entrar y salir del lobby
---------------------------------------------------------------------
local function apply(on)
	inLobby = on
	collect()
	for _, sign in ipairs(signGuis) do
		sign.Gui.Enabled = on
		sign.Alpha = nil   -- se vuelve a calcular el desvanecido
	end
	for _, gui in ipairs(screenGuis) do
		gui.Enabled = on
	end
	if on then
		ensureSnow()
	end
	if snowEmitter then
		snowEmitter.Enabled = on
	end
	setAmbience(on)
end

local function isInLobby()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	local d = root.Position - ORIGIN
	-- Histeresis en el borde, para no prender y apagar todo
	local extra = if inLobby then 12 else 4
	return math.abs(d.X) < HALF_X + extra and math.abs(d.Z) < HALF_Z + extra and d.Y > -40 and d.Y < 160
end

-- Mientras no se sabe nada, los letreros quedan ocultos (no deben verse sobre la tienda)
task.spawn(function()
	local first = true
	while true do
		local now = isInLobby()
		if now ~= inLobby or first then
			first = false
			apply(now)
		elseif now and (not lobby or not lobby.Parent) then
			-- La plaza se reconstruyo (o llego tarde): se vuelven a buscar las piezas
			apply(true)
		end
		task.wait(0.5)
	end
end)
