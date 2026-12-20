-- AtmosphereController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > AtmosphereController
-- Tension del lado del cliente: sonidos de ambiente, viñeta, colores que se apagan, latidos y temblor
-- de camara cuando The Hollow Man anda cerca, respiracion de la camara en reposo, luces de la calle y de la
-- tienda que fallan, la tele sin señal y relampagos con trueno.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

---------------------------------------------------------------------
-- Sonidos de ambiente
---------------------------------------------------------------------
local rainSound = Sounds.Loop("Rain")
Sounds.Loop("Wind")
Sounds.Loop("AmbientDrone")

local buzz = nil
local lampLight = nil
task.spawn(function()
	local store = workspace:WaitForChild("Store", 30)
	local lamp = store and store:WaitForChild("Lamp", 10)
	if lamp then
		lampLight = lamp:FindFirstChildOfClass("PointLight")
		buzz = Sounds.Loop("LampBuzz", lamp)
	end
end)

---------------------------------------------------------------------
-- Viñeta (bordes oscuros hechos con Frames y degradados, sin imagenes)
---------------------------------------------------------------------
local vignetteGui = Instance.new("ScreenGui")
vignetteGui.Name = "Vignette"
vignetteGui.IgnoreGuiInset = true
vignetteGui.ResetOnSpawn = false
vignetteGui.DisplayOrder = -5
vignetteGui.Parent = player:WaitForChild("PlayerGui")

local edges = {}
local function edge(size, position, rotation)
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = position
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BorderSizePixel = 0
	f.BackgroundTransparency = 1
	f.Parent = vignetteGui
	local g = Instance.new("UIGradient")
	g.Rotation = rotation
	g.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1)})
	g.Parent = f
	table.insert(edges, f)
end
edge(UDim2.new(1, 0, 0.32, 0), UDim2.new(0, 0, 0, 0), 90)
edge(UDim2.new(1, 0, 0.32, 0), UDim2.new(0, 0, 0.68, 0), 270)
edge(UDim2.new(0.28, 0, 1, 0), UDim2.new(0, 0, 0, 0), 0)
edge(UDim2.new(0.28, 0, 1, 0), UDim2.new(0.72, 0, 0, 0), 180)

local tensionGrade = Instance.new("ColorCorrectionEffect")
tensionGrade.Name = "TensionGrade"
tensionGrade.Parent = Lighting

---------------------------------------------------------------------
-- Estado del juego
---------------------------------------------------------------------
local chasing = false
local inNight = false

-- En el lobby la niebla de la tienda deja todo negro: se aclara mientras dure
local nightAtmo = Lighting:FindFirstChild("NightAtmosphere")
local storeLook = {
	Ambient = Lighting.Ambient,
	Density = nightAtmo and nightAtmo.Density,
	Haze = nightAtmo and nightAtmo.Haze,
}
local inLobbyLook = false
local function setLobbyLook(on)
	if on == inLobbyLook then return end
	inLobbyLook = on
	Lighting.Ambient = on and Color3.fromRGB(78, 84, 108) or storeLook.Ambient
	if nightAtmo then
		nightAtmo.Density = on and 0.12 or storeLook.Density
		nightAtmo.Haze = on and 0.4 or storeLook.Haze
	end
end

-- Clima de la noche (state.Weather lo manda el servidor, distinto en cada partida): cambia el volumen de la lluvia
-- y que tan espesa esta la niebla. Sin clima (sala, antes de empezar) todo queda como siempre.
local WEATHER_LOOK = {
	Drizzle = {Rain = 0.8, Density = 1, Haze = 1},
	Heavy = {Rain = 1.7, Density = 1.15, Haze = 1.1},
	Fog = {Rain = 0.35, Density = 1.9, Haze = 1.6},
}
local weather = nil
local weatherNow = {Rain = 1, Density = 1, Haze = 1}

Remotes.State.OnClientEvent:Connect(function(state)
	inNight = state.Phase == "Night"
	chasing = inNight and state.Chase == true
	weather = state.Weather
end)

task.spawn(function()
	while true do
		local goal = WEATHER_LOOK[weather] or {Rain = 1, Density = 1, Haze = 1}
		for key, value in pairs(goal) do
			weatherNow[key] = weatherNow[key] + (value - weatherNow[key]) * 0.15
		end
		pcall(function()
			if rainSound then
				rainSound.Volume = 0.35 * weatherNow.Rain
			end
			if nightAtmo and not inLobbyLook and storeLook.Density and storeLook.Haze then
				nightAtmo.Density = math.clamp(storeLook.Density * weatherNow.Density, 0, 1)
				nightAtmo.Haze = math.clamp(storeLook.Haze * weatherNow.Haze, 0, 10)
			end
		end)
		task.wait(0.5)
	end
end)

-- El lobby se detecta por posicion (el estado puede llegar antes que el cliente)
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
task.spawn(function()
	while true do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		-- Histeresis: entra a Radius y sale a Radius + 8
		local radius = (Config.Lobby.Radius or 110) + (if inLobbyLook then 8 else 0)
		setLobbyLook(root ~= nil and (root.Position - Config.Lobby.Origin).Magnitude < radius)
		task.wait(0.5)
	end
end)

---------------------------------------------------------------------
-- Tension: sube durante la persecucion y mientras mas cerca esta The Hollow Man
---------------------------------------------------------------------
local tension = 0
local heartbeat = nil
local TENSE_TINT = Color3.fromRGB(235, 205, 205)

local function flatDistance(a, b)
	local d = a - b
	return Vector3.new(d.X, 0, d.Z).Magnitude
end

RunService.RenderStepped:Connect(function(dt)
	local target = 0
	if chasing then
		target = 0.45
	end
	local bag = workspace:FindFirstChild("MrBag")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if bag and bag:IsA("Model") and root then
		local dist = flatDistance(bag:GetPivot().Position, root.Position)
		local near = math.clamp(1 - (dist - 4) / 30, 0, 1)
		target = math.max(target, 0.35 + 0.65 * near)
	end

	tension = tension + (target - tension) * math.min(1, dt * 2.5)

	local v = 0.3 + tension * 0.6
	for _, f in ipairs(edges) do
		f.BackgroundTransparency = 1 - v
	end
	tensionGrade.Saturation = -tension * 0.6
	tensionGrade.Contrast = tension * 0.25
	tensionGrade.TintColor = Color3.new(1, 1, 1):Lerp(TENSE_TINT, tension)

	if tension > 0.15 and not heartbeat then
		heartbeat = Sounds.Loop("Heartbeat")
	end
	if heartbeat then
		heartbeat.Volume = 0.2 + tension * 0.8
		heartbeat.PlaybackSpeed = 0.9 + tension * 0.5
		if tension < 0.08 then
			heartbeat:Destroy()
			heartbeat = nil
		end
	end

	-- El zumbido de la lampara se calla cuando la luz se apaga
	if buzz and lampLight then
		buzz.Volume = if lampLight.Enabled then 0.18 else 0
	end
end)

-- Camara: respiracion suave cuando el jugador esta quieto y temblor cuando The Hollow Man anda cerca.
-- La camara de Roblox lee su propia rotacion cada cuadro, asi que solo se aplica la diferencia con el
-- cuadro anterior (si no, los giros se irian sumando y la vista se torceria).
local shakeTime = 0
local breathPhase = 0
local breathWeight = 0
local applied = CFrame.identity
RunService:BindToRenderStep("CameraMood", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if cam.CameraType ~= Enum.CameraType.Custom then
		-- Otra camara (escena, susto): no se toca y se olvida lo aplicado
		applied = CFrame.identity
		breathWeight = 0
		return
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local idle = hum ~= nil and hum.Health > 0 and hum.MoveDirection.Magnitude < 0.05
	breathWeight = breathWeight + ((if idle then 1 else 0) - breathWeight) * math.min(1, dt * (if idle then 0.7 else 4))

	-- Respira mas rapido con la tension
	breathPhase = breathPhase + dt * math.pi * 2 * (0.2 + tension * 0.3)
	local b = math.sin(breathPhase)
	local breathAmp = (0.0025 + tension * 0.004) * breathWeight
	local offset = CFrame.Angles(b * breathAmp, math.sin(breathPhase * 0.5) * breathAmp * 0.35, 0)

	if tension >= 0.2 then
		shakeTime = shakeTime + dt
		local amp = (tension - 0.2) * 0.008
		offset = offset * CFrame.Angles(math.noise(shakeTime * 6, 0.3) * amp, math.noise(0.7, shakeTime * 6) * amp, 0)
	end

	cam.CFrame = cam.CFrame * applied:Inverse() * offset * CFrame.new(0, b * 0.025 * breathWeight, 0)
	applied = offset
end)

---------------------------------------------------------------------
-- Luces de adentro que fallan solo en este cliente. Solo cambian brillo y color, nunca Enabled ni
-- Material, para no pelear con el servidor (apagones, penumbra, luces que The Hollow Man hace parpadear).
---------------------------------------------------------------------
local function localDimmer(light)
	local base = light.Brightness
	local written = nil
	return function(factor)
		-- Si el brillo ya no es el que puso este cliente, lo cambio el servidor: esa es la nueva base
		if written == nil or math.abs(light.Brightness - written) > 1e-3 then
			base = light.Brightness
		end
		light.Brightness = base * factor
		written = light.Brightness
	end
end

-- Tubo fluorescente de la esquina del fondo: zumba bajito y de vez en cuando titila
task.spawn(function()
	local store = workspace:WaitForChild("Store", 30)
	local folder = store and store:WaitForChild("Lights", 10)
	local tube = folder and folder:WaitForChild("FlickerTube", 10)
	local light = tube and tube:FindFirstChildOfClass("SpotLight")
	if not light then
		return
	end
	local dim = localDimmer(light)
	local onColor = tube.Color
	local offColor = Color3.fromRGB(70, 74, 80)
	local hum = Sounds.Loop("LampBuzz", tube, {Volume = 0.07, PlaybackSpeed = 1.15})
	while tube.Parent do
		task.wait(2 + math.random() * 6)
		local serverOn = light.Enabled and tube.Material == Enum.Material.Neon
		if serverOn then
			if math.random() < 0.35 then
				Sounds.Play("LightZap", tube, {Volume = 0.22})
			end
			for _ = 1, math.random(2, 7) do
				dim(0.08)
				tube.Color = offColor
				task.wait(0.03 + math.random() * 0.09)
				dim(if math.random() < 0.3 then 0.55 else 1)
				tube.Color = onColor
				task.wait(0.04 + math.random() * 0.16)
			end
			dim(1)
		end
		if hum then
			hum.Volume = if light.Enabled then 0.07 else 0
		end
	end
end)

-- Tele sin señal: estatica que cambia y una franja que baja. Se apaga con las luces.
task.spawn(function()
	local store = workspace:WaitForChild("Store", 30)
	local clutter = store and store:WaitForChild("Clutter", 10)
	local tv = clutter and clutter:WaitForChild("WallTV", 10)
	local screen = tv and tv:WaitForChild("Screen", 10)
	local static = screen and screen:FindFirstChild("Static")
	local lightsFolder = store and store:FindFirstChild("Lights")
	local glowPart = lightsFolder and lightsFolder:FindFirstChild("TVGlow")
	local glow = glowPart and glowPart:FindFirstChildOfClass("PointLight")
	if not static then
		return
	end
	local cells, roll = {}, static:FindFirstChild("Roll")
	for _, f in ipairs(static:GetChildren()) do
		if f:IsA("Frame") and f.Name == "N" then
			table.insert(cells, f)
		end
	end
	local dim = if glow then localDimmer(glow) else nil
	local rollY = 0
	while static.Parent do
		local on = glow == nil or glow.Enabled
		static.Enabled = on
		if on then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local near = root == nil or (root.Position - screen.Position).Magnitude < 60
			if near then
				for _, f in ipairs(cells) do
					local g = 0.15 + math.random() * 0.75
					f.BackgroundColor3 = Color3.new(g, g, g * 1.06)
				end
				rollY = (rollY + 0.035) % 1.1
				if roll then
					roll.Position = UDim2.fromScale(0, rollY - 0.08)
				end
				if dim then
					dim(0.75 + math.random() * 0.5)
				end
			end
		end
		task.wait(0.07)
	end
end)

---------------------------------------------------------------------
-- Relampagos: destellos azulados que entran por la ventanilla y la ventana lateral, y el trueno despues
---------------------------------------------------------------------
local function flashLight(name, from, to)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.5, 0.5, 0.5)
	p.CFrame = CFrame.lookAt(from, to)
	local l = Instance.new("SpotLight")
	l.Face = Enum.NormalId.Front
	l.Angle = 50
	l.Range = 60
	l.Brightness = 0
	l.Color = Color3.fromRGB(205, 220, 255)
	l.Shadows = true
	l.Enabled = false
	l.Parent = p
	p.Parent = workspace
	return l
end

local flashes = {
	flashLight("LightningFront", Vector3.new(-6, 30, -42), Vector3.new(0, 0, -2)),
	flashLight("LightningSide", Vector3.new(-48, 24, -8), Vector3.new(-15, 0, 1)),
}

local function lightning()
	local outdoor, brightness = Lighting.OutdoorAmbient, Lighting.Brightness
	local strong = math.random() < 0.6
	local pulses = if strong then {1, 0, 0.7, 0.25, 0} else {0.55, 0}
	for _, k in ipairs(pulses) do
		for _, l in ipairs(flashes) do
			l.Enabled = k > 0
			l.Brightness = k * 9
		end
		Lighting.OutdoorAmbient = outdoor:Lerp(Color3.fromRGB(170, 185, 230), k * 0.8)
		Lighting.Brightness = brightness + k * 1.6
		task.wait(if k > 0 then 0.05 + math.random() * 0.06 else 0.07 + math.random() * 0.1)
	end
	for _, l in ipairs(flashes) do
		l.Enabled = false
	end
	Lighting.OutdoorAmbient = outdoor
	Lighting.Brightness = brightness
	-- El trueno llega despues; mientras mas cerca el rayo, antes y mas fuerte
	task.wait(if strong then 0.3 + math.random() * 0.8 else 1.2 + math.random() * 1.5)
	Sounds.Play("Thunder", nil, {Volume = if strong then 0.75 else 0.45, PlaybackSpeed = 0.9 + math.random() * 0.2})
end

task.spawn(function()
	task.wait(20 + math.random() * 20)
	while true do
		if inNight then
			lightning()
			task.wait(35 + math.random() * 55)
		else
			task.wait(5)
		end
	end
end)

---------------------------------------------------------------------
-- Luces de la calle: el poste zumba y parpadea, el descompuesto chisporrotea,
-- el letrero de OPEN falla de vez en cuando. Cada jugador lo ve a su propio ritmo.
---------------------------------------------------------------------
local function flicker(light, neonPart, times, onColor, offColor)
	for _ = 1, times do
		light.Enabled = false
		if neonPart then
			neonPart.Color = offColor
		end
		task.wait(0.04 + math.random() * 0.12)
		light.Enabled = true
		if neonPart then
			neonPart.Color = onColor
		end
		task.wait(0.03 + math.random() * 0.2)
	end
end

task.spawn(function()
	local street = workspace:WaitForChild("Street", 30)
	if not street then
		return
	end
	local head = street:WaitForChild("LampHead", 10)
	local broken = street:FindFirstChild("BrokenLamp")
	local openSign = street:FindFirstChild("OpenSign")
	local headLight = head and head:FindFirstChildOfClass("SpotLight")
	local brokenLight = broken and broken:FindFirstChildOfClass("SpotLight")
	local signLight = openSign and openSign:FindFirstChildOfClass("PointLight")
	local signLabel = openSign and openSign:FindFirstChild("Label", true)
	local headOn = head and head.Color

	while true do
		task.wait(4 + math.random() * 8)
		local roll = math.random()
		if roll < 0.45 and headLight then
			Sounds.Play("LightZap", head)
			flicker(headLight, head, math.random(2, 6), headOn, Color3.fromRGB(60, 55, 50))
		elseif roll < 0.8 and brokenLight then
			-- El poste descompuesto se prende un momento y se vuelve a morir
			Sounds.Play("LightZap", broken)
			for _ = 1, math.random(3, 7) do
				brokenLight.Enabled = true
				broken.Color = Color3.fromRGB(220, 230, 255)
				broken.Material = Enum.Material.Neon
				task.wait(0.03 + math.random() * 0.1)
				brokenLight.Enabled = false
				broken.Color = Color3.fromRGB(70, 66, 60)
				broken.Material = Enum.Material.SmoothPlastic
				task.wait(0.05 + math.random() * 0.25)
			end
		elseif signLight and signLabel then
			for _ = 1, math.random(2, 4) do
				signLight.Enabled = false
				signLabel.TextTransparency = 0.85
				task.wait(0.05 + math.random() * 0.15)
				signLight.Enabled = true
				signLabel.TextTransparency = 0
				task.wait(0.05 + math.random() * 0.2)
			end
		end
	end
end)

---------------------------------------------------------------------
-- Susurros raros durante la noche (nunca en la persecucion, que ya tiene lo suyo)
---------------------------------------------------------------------
task.spawn(function()
	while true do
		task.wait(45 + math.random() * 50)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if inNight and not chasing and root then
			Sounds.Play("Whisper", root, {Volume = 0.25})
		end
	end
end)
