-- AtmosphereController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > AtmosphereController
-- Tension del lado del cliente: sonidos de ambiente, viñeta, colores que se apagan, latidos y temblor
-- de camara cuando un monstruo anda cerca, respiracion de la camara en reposo, luces de la calle y de la
-- tienda que fallan, la tele sin señal y relampagos con trueno.
--
-- Lo que escucha de otros:
--   * atributo "Tension" del jugador (0 a 1, lo escribe MonsterClient): unico efecto de tension de color y sonido
--   * atributo "Lightning" del workspace: un rayo ahora (StoreService.Blackout)
--   * atributo "HumCut" del workspace: el zumbido de la tienda se corta medio segundo (cambio en la tienda)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

---------------------------------------------------------------------
-- Sonidos de ambiente (sus volumenes se escriben en un solo lugar, en el RenderStepped de abajo)
---------------------------------------------------------------------
local rainSound = Sounds.Loop("Rain")
local windSound = Sounds.Loop("Wind")
local droneSound = Sounds.Loop("AmbientDrone")
task.spawn(Sounds.Preload)
local roomSound = Sounds.Loop("RoomTone") -- motores y aire de una tienda cerrada
-- Capa grave que solo aparece cuando sube la tension
local deepSound = Sounds.Loop("AmbientDrone", nil, {PlaybackSpeed = 0.55, Volume = 0})

-- En celular, la mitad de gotas: desde la ventanilla casi no se nota y son cientos de particulas menos
if game:GetService("UserInputService").PreferredInput == Enum.PreferredInput.Touch then
	task.spawn(function()
		local street = workspace:WaitForChild("Street", 30)
		for _, root in ipairs({street, workspace:WaitForChild("Store", 30)}) do
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("ParticleEmitter") and (d.Name == "Drizzle" or d.Name == "Splashes") then
					d.Rate = if d.Name == "Drizzle" then 100 else 40 -- 100 es lo mas que da un celular
				end
			end
		end
	end)
end

local buzz = nil
local lampLight = nil
local tubeHum, tubeLight = nil, nil -- el zumbido del tubo viejo (se arma mas abajo)
task.spawn(function()
	local store = workspace:WaitForChild("Store", 30)
	local lamp = store and store:WaitForChild("Lamp", 10)
	if lamp then
		lampLight = lamp:FindFirstChildOfClass("PointLight")
		buzz = Sounds.Loop("LampBuzz", lamp)
	end
end)

-- Silencios (todo el ambiente casi se calla) y corte del zumbido
local hush, hushGoal = 1, 1
local humCutUntil = 0
workspace:GetAttributeChangedSignal("HumCut"):Connect(function()
	humCutUntil = os.clock() + 0.5
end)

---------------------------------------------------------------------
-- Viñeta (bordes oscuros hechos con Frames y degradados, sin imagenes). Cubre TODA la pantalla, tambien
-- los lados de los celulares con muesca.
---------------------------------------------------------------------
local vignetteGui = Instance.new("ScreenGui")
vignetteGui.Name = "Vignette"
vignetteGui.IgnoreGuiInset = true
vignetteGui.ScreenInsets = Enum.ScreenInsets.None
vignetteGui.ClipToDeviceSafeArea = false
vignetteGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
vignetteGui.ResetOnSpawn = false
vignetteGui.DisplayOrder = -5
vignetteGui.Parent = player:WaitForChild("PlayerGui")

local edges = {}
local function edge(rotation)
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BorderSizePixel = 0
	f.BackgroundTransparency = 1
	f.Parent = vignetteGui
	local g = Instance.new("UIGradient")
	g.Rotation = rotation
	g.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1)})
	g.Parent = f
	table.insert(edges, f)
	return f
end
local topEdge, bottomEdge, leftEdge, rightEdge = edge(90), edge(270), edge(0), edge(180)

-- En pantalla tactil los bordes son mas angostos: la pantalla es chica y tiene que verse el juego
local function shapeVignette()
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local h, w = if touch then 0.22 else 0.32, if touch then 0.16 else 0.28
	topEdge.Size, topEdge.Position = UDim2.fromScale(1, h), UDim2.fromScale(0, 0)
	bottomEdge.Size, bottomEdge.Position = UDim2.fromScale(1, h), UDim2.fromScale(0, 1 - h)
	leftEdge.Size, leftEdge.Position = UDim2.fromScale(w, 1), UDim2.fromScale(0, 0)
	rightEdge.Size, rightEdge.Position = UDim2.fromScale(w, 1), UDim2.fromScale(1 - w, 0)
end
shapeVignette()
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(shapeVignette)

local tensionGrade = Instance.new("ColorCorrectionEffect")
tensionGrade.Name = "TensionGrade"
tensionGrade.Parent = Lighting

---------------------------------------------------------------------
-- Estado del juego
---------------------------------------------------------------------
local chasing = false
local inNight = false
local monsterKind = nil -- "MrBag" | "Smiler" | "Listener" mientras hay uno adentro

---------------------------------------------------------------------
-- Musica y clima de cada monstruo: entra con un golpe corto, crece cuando se acerca y se va despacio cuando se va.
-- Tint/Saturation = color de la pantalla; Haze = cuanto mas niebla; Duck = cuanto se callan lluvia y viento.
-- La de Carla va baja a proposito: hay que oirla crujir.
---------------------------------------------------------------------
local MOODS = {
	MrBag = {Music = "ChaseTomas", Tint = Color3.fromRGB(238, 218, 214), Saturation = -0.24, Haze = 1.35, Duck = 0.25, Far = 0.75},
	Smiler = {Music = "ChasePete", Tint = Color3.fromRGB(206, 236, 218), Saturation = -0.3, Haze = 1.5, Duck = 0.22, Far = 0.75},
	Listener = {Music = "ChaseCarla", Tint = Color3.fromRGB(204, 214, 246), Saturation = -0.34, Haze = 1.6, Duck = 0.18, Far = 0.8},
	-- Un monstruo se asoma y no entra: suspenso a medio volumen y casi sin color
	Lurk = {Music = "Lurk", Tint = Color3.fromRGB(232, 230, 244), Saturation = -0.12, Haze = 1.15, Duck = 0.5, Far = 0.55},
}
local LURK_HOLD = 7     -- segundos que sigue el suspenso despues de que se deja de sentir
local lurkUntil, lurkFrom = 0, 0
local music = {}      -- [kind] = {Sound, Level}
local mood = 0        -- 0 a 1: cuanto pesa el clima del monstruo
local moodTint = Color3.new(1, 1, 1)
local moodSaturation, moodHaze, moodDuck = 0, 1, 1

-- Encima de la persecucion: latido, chillido y temblor que solo se oyen cuando ya lo tienes encima
local panic, panicLevel = nil, 0
local function updatePanic(dt, closeness)
	local goal = if monsterKind then math.clamp((closeness - 0.62) / 0.33, 0, 1) else 0
	panicLevel += (goal - panicLevel) * math.min(1, dt * (if goal > panicLevel then 4 else 1.2))
	if goal > 0 and not panic then
		panic = Sounds.Loop("Panic", nil, {Volume = 0})
	end
	if panic then
		panic.Volume = Sounds.VolumeOf("Panic") * panicLevel
		if goal == 0 and panicLevel < 0.01 then
			panic:Destroy()
			panic = nil
		end
	end
end

-- El patio de noche: un retumbo que no se va y, de vez en cuando, algo que grita lejos. Recien al salir, primero se calla todo.
local yardSound, yardLevel = nil, 0
local yardSince, nextFar = nil, 0
local function updateYard(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local p = root and root.Position
	local out = inNight and p ~= nil and p.Z > 21.6 and p.Z < 38 and p.X > -5 and p.X < 34 and p.Y > -2 and p.Y < 14
	local now = os.clock()
	if out and not yardSince then
		yardSince = now
		nextFar = math.max(nextFar, now + 1.2 + math.random() * 1.6)
	elseif not out then
		yardSince = nil
	end
	local goal = if out and not monsterKind then 1 else 0
	yardLevel += (goal - yardLevel) * math.min(1, dt * (if goal > yardLevel then 0.8 else 1.6))
	if goal > 0 and not yardSound then
		yardSound = Sounds.Loop("YardDread", nil, {Volume = 0})
	end
	if yardSound then
		yardSound.Volume = Sounds.VolumeOf("YardDread") * yardLevel
		if goal == 0 and yardLevel < 0.01 then
			yardSound:Destroy()
			yardSound = nil
		end
	end
	if out and not monsterKind and now >= nextFar then
		nextFar = now + 22 + math.random() * 26
		local far = Instance.new("Part")
		far.Name, far.Anchored, far.CanCollide, far.CanQuery, far.CanTouch, far.Transparency = "FarScream", true, false, false, false, 1
		far.Size = Vector3.one * 0.2
		far.Position = Vector3.new(p.X + (math.random() - 0.5) * 70, 6, 58 + math.random() * 25)
		far.Parent = workspace
		Sounds.Play("FarScream", far, {Volume = 0.9, PlaybackSpeed = 0.8 + math.random() * 0.25})
		task.delay(9, far.Destroy, far)
	end
end

local lastKind = nil
local function updateMood(dt, closeness)
	updatePanic(dt, closeness)
	updateYard(dt)
	-- Aparicion de lejos: MonsterClient sube "Tension" cuando hay uno cerca o a la vista
	local felt = player:GetAttribute("Tension")
	if inNight and monsterKind == nil and os.clock() > lurkFrom and type(felt) == "number" and felt > 0.12 then
		lurkUntil = os.clock() + LURK_HOLD
	end
	local kind = monsterKind or (if inNight and os.clock() < lurkUntil then "Lurk" else nil)
	if monsterKind and lastKind ~= monsterKind then
		-- Golpe de entrada: se sabe que algo empezo aunque no se mire la pantalla
		Sounds.Play("MetalStinger", nil, {Volume = 0.9})
		lurkUntil = 0
	end
	if lastKind and not monsterKind then
		lurkFrom = os.clock() + 6 -- acaba de irse: que baje la musica, no que empiece la de suspenso
	end
	lastKind = monsterKind
	local current = kind and MOODS[kind]
	if current then
		local entry = music[kind]
		if not entry then
			local sound = Sounds.Loop(current.Music, nil, {Volume = 0})
			entry = {Sound = sound, Level = 0}
			music[kind] = entry
		end
		local k = math.min(1, dt * 1.6)
		moodTint = moodTint:Lerp(current.Tint, k)
		moodSaturation += (current.Saturation - moodSaturation) * k
		moodHaze += (current.Haze - moodHaze) * k
		moodDuck += (current.Duck - moodDuck) * k
	end
	mood += ((if current then 1 else 0) - mood) * math.min(1, dt * (if current then 1.6 else 0.7))
	for id, entry in pairs(music) do
		local goal = if id == kind then MOODS[id].Far + (1 - MOODS[id].Far) * closeness else 0
		-- Sube en un segundo, baja en unos tres
		entry.Level += (goal - entry.Level) * math.min(1, dt * (if goal > entry.Level then 2.2 else 0.8))
		if goal == 0 and entry.Level < 0.01 then
			if entry.Sound then
				entry.Sound:Destroy()
			end
			music[id] = nil
		elseif entry.Sound then
			entry.Sound.Volume = Sounds.VolumeOf(MOODS[id].Music) * entry.Level
		end
	end
end

-- En el lobby la niebla de la tienda deja todo negro: se aclara mientras dure
local nightAtmo = Lighting:FindFirstChild("NightAtmosphere")
local storeLook = {
	Ambient = Lighting.Ambient,
	Diffuse = Lighting.EnvironmentDiffuseScale,
	Outdoor = Lighting.OutdoorAmbient,
	Density = nightAtmo and nightAtmo.Density,
	Haze = nightAtmo and nightAtmo.Haze,
}
local inLobbyLook = false
local Dark = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")).Dark
local function setLobbyLook(on)
	if on == inLobbyLook then return end
	inLobbyLook = on
	if nightAtmo then
		nightAtmo.Density = on and 0.12 or storeLook.Density
		nightAtmo.Color = if on then Color3.fromRGB(91, 102, 117) else Dark.Fog
		nightAtmo.Decay = if on then Color3.fromRGB(30, 35, 50) else Dark.FogDecay
		nightAtmo.Haze = on and 0.4 or storeLook.Haze
	end
end

-- Clima de la noche (state.Weather lo manda el servidor, distinto en cada partida): cambia el volumen de la lluvia
-- y que tan espesa esta la niebla. Sin clima (sala, antes de empezar) todo queda como siempre.
local WEATHER_LOOK = {
	Drizzle = {Rain = 0.8, Density = 1, Haze = 1},
	Heavy = {Rain = 1.7, Density = 1.15, Haze = 1.1},
	Fog = {Rain = 0.35, Density = 1.35, Haze = 1.6},
}
local weather = nil
local weatherNow = {Rain = 1, Density = 1, Haze = 1}

Remotes.State.OnClientEvent:Connect(function(state)
	inNight = state.Phase == "Night"
	chasing = inNight and state.Chase == true
	monsterKind = if inNight then state.Monster or (if chasing then "MrBag" else nil) else nil
	weather = state.Weather
end)

task.spawn(function()
	while true do
		local goal = WEATHER_LOOK[weather] or {Rain = 1, Density = 1, Haze = 1}
		for key, value in pairs(goal) do
			weatherNow[key] = weatherNow[key] + (value - weatherNow[key]) * 0.15
		end
		if nightAtmo and not inLobbyLook and storeLook.Density and storeLook.Haze then
			-- Con un monstruo adentro la oscuridad se cierra: se ven unos metros y el resto se adivina
			local base = Dark.Night * weatherNow.Density
			nightAtmo.Density = base + (math.max(Dark.Hunt, base) - base) * mood
			nightAtmo.Haze = math.clamp(storeLook.Haze * weatherNow.Haze * (1 + (moodHaze - 1) * mood), 0, 10)
		end
		task.wait(if mood > 0.02 and mood < 0.98 then 0.1 else 0.5)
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
-- Tension: el unico efecto de color del juego. Sube con la persecucion, con lo cerca que este Tall Tomas y con
-- lo que escriba MonsterClient en el atributo "Tension". La oscuridad de la persecucion la ponen las lamparas y la niebla;
-- cada jugador lleva un halo tenue para ver siempre lo que tiene a unos pasos.
---------------------------------------------------------------------
local tension = 0
local dark = 0  -- 0 a 1: la tienda esta a oscuras (apagon) o en penumbra (persecucion)
local flash = 0 -- destello de relampago ahora mismo
local heartbeat = nil
local TENSE_TINT = Color3.fromRGB(240, 218, 218)
local LOBBY_AMBIENT = Color3.fromRGB(78, 84, 108)
local FLASH_AMBIENT = Color3.fromRGB(95, 105, 140)
local ambientNow = nil

-- Desde donde se mira: el personaje propio, o el del companero mientras uno esta de espectador
local function viewRoot()
	local char = player.Character
	local cam = workspace.CurrentCamera
	local subject = cam and cam.CameraSubject
	if subject and subject:IsA("Humanoid") and subject.Parent and subject.Parent ~= char then
		char = subject.Parent
	end
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- La oscuridad te sigue: en cada pantalla las lamparas lejanas se van apagando, y con un monstruo adentro solo quedan las de
-- encima. El servidor sigue mandando el brillo de siempre (Base); aqui solo se le aplica la distancia.
local lampFades = {}
task.spawn(function()
	local store = workspace:WaitForChild("Store", 30)
	local folder = store and store:WaitForChild("Lights", 10)
	if not folder then
		warn("AtmosphereController: Store.Lights no llego")
		return
	end
	local function add(d)
		-- (el tubo que titila ya tiene quien le mueva el brillo)
		if d:IsA("Light") and d.Parent and d.Parent:IsA("BasePart") and d.Parent.Name ~= "FlickerTube" then
			table.insert(lampFades, {Light = d, Part = d.Parent, Base = d.Brightness, Written = d.Brightness})
		end
	end
	for _, d in ipairs(folder:GetDescendants()) do
		add(d)
	end
	folder.DescendantAdded:Connect(add)
	local lamp = store:FindFirstChild("Lamp")
	for _, d in ipairs(if lamp then lamp:GetChildren() else {}) do
		add(d)
	end
	-- La luz del letrero de la fachada no tiene sombra y atravesaba la pared: pintaba de rosa toda la tienda. Adentro casi no llega
	local sign = store:WaitForChild("Sign", 10)
	local signGlow = sign and sign:FindFirstChildWhichIsA("Light")
	if signGlow then
		table.insert(lampFades, {Light = signGlow, Part = sign, Base = signGlow.Brightness, Written = signGlow.Brightness, Outside = true})
	else
		warn("AtmosphereController: Store.Sign sin luz")
	end
	local share = 0.5
	while true do
		local root = viewRoot()
		local quiet, hunt = Dark.Lamps.Night, Dark.Lamps.Hunt
		-- Cuando solo se asoma, a medias. Se llega poco a poco para que las lamparas no salten
		share += ((if monsterKind then 1 else 0.5) - share) * 0.12
		local w = mood * share
		local near, far = quiet.Near + (hunt.Near - quiet.Near) * w, quiet.Far + (hunt.Far - quiet.Far) * w
		local floor = quiet.Floor + (hunt.Floor - quiet.Floor) * w
		for i = #lampFades, 1, -1 do
			local e = lampFades[i]
			if not e.Light.Parent then
				table.remove(lampFades, i)
				continue
			end
			if not e.Outside and math.abs(e.Light.Brightness - e.Written) > 1e-4 then
				e.Base = e.Light.Brightness
			end
			local k = 1
			if inNight and root and not inLobbyLook then
				local d = e.Part.Position - root.Position
				k = math.clamp((far - Vector3.new(d.X, 0, d.Z).Magnitude) / (far - near), 0, 1)
				k = floor + (1 - floor) * k * k * (3 - 2 * k)
				if e.Outside then
					k = if root.Position.Z > -8.5 then 0.22 * (1 - mood) else 1
				end
			end
			if e.Outside then
				k *= e.Part:GetAttribute("Blink") or 1 -- el parpadeo del letrero (FacadeNeon)
			end
			e.Light.Brightness = e.Base * k
			e.Written = e.Light.Brightness
			-- El tubo se apaga con su luz: si no, quedaban rayas blancas en un techo a oscuras
			-- Si el color ya no es el que se escribio aqui, lo cambio el servidor (una lampara roja, por ejemplo): ese es el nuevo
			if e.Tube or e.Part.Material == Enum.Material.Neon then
				if not e.Outside then
					if e.Part.Color ~= e.TubeWritten then
						e.Tube = e.Part.Color
					end
					e.Part.Color = Color3.fromRGB(24, 25, 29):Lerp(e.Tube, k)
					e.TubeWritten = e.Part.Color
				end
			end
		end
		task.wait(0.08)
	end
end)

local halo = nil
local function updateHalo(root)
	if not halo or not halo.Parent or halo.Parent ~= root then
		if halo then
			halo:Destroy()
		end
		halo = nil
		if not root then
			return
		end
		halo = Instance.new("PointLight")
		halo.Name, halo.Color, halo.Range, halo.Shadows = "Halo", Dark.Halo.Color, Dark.Halo.Range, false
		halo.Parent = root
	end
	halo.Enabled = inNight and not inLobbyLook
	halo.Brightness = Dark.Halo.Night + (Dark.Halo.Hunt - Dark.Halo.Night) * math.max(mood, dark)
end

local function flatDistance(a, b)
	local d = a - b
	return Vector3.new(d.X, 0, d.Z).Magnitude
end

local outdoorMine = false
-- La luz del cielo tambien se cuela adentro. Solo se toca con un monstruo o un rayo: el resto del tiempo es de las cinematicas
local function updateOutdoor()
	if dark > 0.01 or flash > 0 then
		outdoorMine = true
		Lighting.OutdoorAmbient = storeLook.Outdoor:Lerp(Color3.new(), 0.75 * dark):Lerp(Color3.fromRGB(170, 185, 230), flash * 0.8)
	elseif outdoorMine then
		outdoorMine = false
		Lighting.OutdoorAmbient = storeLook.Outdoor
	end
end

local function updateAmbient()
	local goal = LOBBY_AMBIENT
	if not inLobbyLook then
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local lifted = if touch then Dark.AmbientTouch else Dark.Ambient
		goal = storeLook.Ambient:Lerp(lifted, dark):Lerp(FLASH_AMBIENT, flash * 0.7)
		Lighting.EnvironmentDiffuseScale = storeLook.Diffuse * (1 - 0.8 * dark)
	end
	if goal ~= ambientNow then
		ambientNow = goal
		Lighting.Ambient = goal
	end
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
	local outside = player:GetAttribute("Tension")
	if type(outside) == "number" then
		target = math.max(target, math.clamp(outside, 0, 1))
	end

	tension = tension + (target - tension) * math.min(1, dt * 2.5)

	local lampOn = lampLight == nil or lampLight.Enabled
	local darkGoal = if inNight and not inLobbyLook and (chasing or not lampOn) then 1 else 0
	dark = dark + (darkGoal - dark) * math.min(1, dt * 4)

	local v = (0.24 + tension * 0.34) * (1 - 0.45 * dark)
	for _, f in ipairs(edges) do
		f.BackgroundTransparency = 1 - v
	end
	updateMood(dt, tension)
	tensionGrade.Saturation = -tension * 0.22 + dark * 0.12 + moodSaturation * mood
	tensionGrade.Contrast = tension * 0.1 * (1 - dark) + 0.2 * dark
	-- Con un monstruo adentro manda su color; sin el, el rojizo de siempre
	tensionGrade.TintColor = Color3.new(1, 1, 1):Lerp(TENSE_TINT, tension * (1 - 0.5 * dark)):Lerp(moodTint, mood)
	updateAmbient()
	updateOutdoor()
	updateHalo(viewRoot())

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

	-- Capas de ambiente: suben con la tension, se callan en los silencios; los zumbidos se cortan con HumCut y sin luz
	hush = hush + (hushGoal - hush) * math.min(1, dt * 1.8)
	local hum = if os.clock() < humCutUntil then 0 else hush
	local duck = 1 + (moodDuck - 1) * mood -- la lluvia y el viento dejan lugar a la musica
	if rainSound then
		rainSound.Volume = 0.35 * weatherNow.Rain * (0.4 + 0.6 * hush) * duck
	end
	if windSound then
		windSound.Volume = (0.2 + tension * 0.14) * hush * duck
	end
	if roomSound then
		roomSound.Volume = 0.32 * hush * duck
	end
	if droneSound then
		droneSound.Volume = (0.25 + tension * 0.1) * hum * duck
	end
	if deepSound then
		deepSound.Volume = tension * 0.5 * hum * (1 - 0.5 * mood)
	end
	if buzz then
		buzz.Volume = if lampOn then 0.18 * hum else 0
	end
	if tubeHum and tubeLight then
		tubeHum.Volume = if tubeLight.Enabled then 0.07 * hum else 0
	end
end)

---------------------------------------------------------------------
-- Suspenso: silencios de vez en cuando y crujidos lejanos (afuera de las paredes, para no confundirlos con
-- los sonidos de lo que cambio adentro)
---------------------------------------------------------------------
local CREAKS = {
	{Sound = "DoorOpen", Speed = 0.55, Volume = 0.2},
	{Sound = "MetalScreech", Speed = 0.42, Volume = 0.08},
	{Sound = "VentRattle", Speed = 0.6, Volume = 0.16},
	{Sound = "Footstep", Speed = 0.6, Volume = 0.35, Times = 3},
	{Sound = "Knock", Speed = 0.45, Volume = 0.15},
}
local FAR_POINTS = {
	Vector3.new(-37, 6, 4), Vector3.new(37, 6, 2), Vector3.new(0, 16, 32), Vector3.new(-20, 14, -30), Vector3.new(26, 14, -28),
}
local farParts = {}
for i, pos in ipairs(FAR_POINTS) do
	local p = Instance.new("Part")
	p.Name = "FarSound" .. i
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = pos
	p.Parent = workspace
	farParts[i] = p
end

local function creak()
	local c = CREAKS[math.random(1, #CREAKS)]
	local at = farParts[math.random(1, #farParts)]
	for i = 1, c.Times or 1 do
		local s = Sounds.Play(c.Sound, at, {Volume = c.Volume, PlaybackSpeed = c.Speed * (0.92 + math.random() * 0.16)})
		if s then
			s.RollOffMinDistance = 18
			s.RollOffMaxDistance = 110
		end
		if i < (c.Times or 1) then
			task.wait(0.55)
		end
	end
end

task.spawn(function()
	while true do
		task.wait(12 + math.random() * 16)
		if inNight and not inLobbyLook and not chasing then
			creak()
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(55 + math.random() * 70)
		if inNight and not inLobbyLook and not chasing then
			hushGoal = 0.1
			task.wait(2 + math.random() * 1.5)
			creak() -- en pleno silencio
			task.wait(1.5 + math.random() * 1.5)
			hushGoal = 1
		end
	end
end)

-- Oido: eco solo bajo techo, y las criaturas apagadas si hay una pared en medio
task.spawn(function()
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local eq = {} -- [Sound] = ecualizador
	local tick = 0
	while true do
		task.wait(0.15)
		local cam = workspace.CurrentCamera
		if not cam then
			continue
		end
		local from = cam.CFrame.Position
		tick += 1
		if tick % 4 == 0 then
			local fx = Sounds.Bus("Efectos")
			local room = fx and fx:FindFirstChild("Cuarto")
			if room then
				params.FilterDescendantsInstances = {player.Character}
				room.Enabled = workspace:Raycast(from, Vector3.new(0, 40, 0), params) ~= nil
			end
		end
		for s, e in pairs(eq) do
			if not s.Parent then
				eq[s] = nil
			end
		end
		for _, s in CollectionService:GetTagged("Muffle") do
			local part = s.Parent
			if not part or not part:IsA("BasePart") then
				continue
			end
			local way = part.Position - from
			local blocked = false
			if way.Magnitude < s.RollOffMaxDistance then
				params.FilterDescendantsInstances = {player.Character, part:FindFirstAncestorOfClass("Model") or part}
				local hit = workspace:Raycast(from, way, params)
				blocked = hit ~= nil and hit.Instance.Size.Magnitude > 9 -- una pared, no una silla
			end
			local e = eq[s]
			if not e then
				e = Instance.new("EqualizerSoundEffect")
				e.LowGain, e.MidGain, e.HighGain = 0, if blocked then -7 else 0, if blocked then -20 else 0
				e.Parent = s
				eq[s] = e
			else
				local k = 0.5
				e.MidGain += ((if blocked then -7 else 0) - e.MidGain) * k
				e.HighGain += ((if blocked then -20 else 0) - e.HighGain) * k
			end
		end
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
	if GuiService.ReducedMotionEnabled then
		cam.CFrame = cam.CFrame * applied:Inverse()
		applied = CFrame.identity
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
	tubeLight = light
	tubeHum = Sounds.Loop("LampBuzz", tube, {Volume = 0.07, PlaybackSpeed = 1.15})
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

-- forced: el rayo del apagon (StoreService.Blackout), fuerte y con el trueno encima
local striking = false
local pendingStrike = false -- el rayo del apagon llego con otro cayendo: cae en cuanto termine
local function lightning(forced)
	if striking then
		-- Ya hay uno cayendo (si se encimaran, se guardaria como "normal" la luz del destello)
		pendingStrike = pendingStrike or forced == true
		return
	end
	striking = true
	local brightness = Lighting.Brightness
	local strong = forced or math.random() < 0.6
	local pulses = if strong then {1, 0, 0.7, 0.25, 0} else {0.55, 0}
	for _, k in ipairs(pulses) do
		for _, l in ipairs(flashes) do
			l.Enabled = k > 0
			l.Brightness = k * 9
		end
		Lighting.Brightness = brightness + k * 1.6
		flash = k
		task.wait(if k > 0 then 0.05 + math.random() * 0.06 else 0.07 + math.random() * 0.1)
	end
	for _, l in ipairs(flashes) do
		l.Enabled = false
	end
	Lighting.Brightness = brightness
	flash = 0
	striking = false
	if pendingStrike then
		pendingStrike = false
		task.delay(0.1, lightning, true)
	end
	-- El trueno llega despues; mientras mas cerca el rayo, antes y mas fuerte
	task.wait(if forced then 0.15 elseif strong then 0.3 + math.random() * 0.8 else 1.2 + math.random() * 1.5)
	Sounds.Play("Thunder", nil, {Volume = if forced then 0.9 elseif strong then 0.75 else 0.45, PlaybackSpeed = 0.9 + math.random() * 0.2})
end

workspace:GetAttributeChangedSignal("Lightning"):Connect(function()
	if not inLobbyLook then
		lightning(true)
	end
end)

task.spawn(function()
	task.wait(20 + math.random() * 20)
	while true do
		if inNight then
			lightning()
			-- Con lluvia fuerte truena mas seguido
			task.wait((35 + math.random() * 55) * (if weather == "Heavy" then 0.6 else 1))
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
