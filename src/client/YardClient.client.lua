-- YardClient (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > YardClient
-- La vida del patio trasero, solo a la vista de cada jugador: la lampara que se mece, el neon "ALICE'S 24/7" que falla
-- (y a veces solo deja prendidas L, I, E) y los faros de un carro que pasan por la calle y barren la cerca.
-- El servidor manda en lo que importa: Light.Enabled de Store.Lights y el atributo NeonMode de Store.Yard.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))

local player = game:GetService("Players").LocalPlayer
local Y = Config.Yard
local store = workspace:WaitForChild("Store", 60)
local yard = store and store:WaitForChild("Yard", 30)
local lights = store and store:WaitForChild("Lights", 30)
if not yard or not lights then
	return
end

-- Texturas pedidas desde el arranque: al abrir la puerta ya tienen que estar
task.spawn(function()
	ContentProvider:PreloadAsync(yard:GetDescendants())
end)

local camera = workspace.CurrentCamera
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	camera = workspace.CurrentCamera
end)

-- Cerca del patio (o adentro) vale la pena animar
local CENTER = Vector3.new(14.5, 5, 29)
local function near(range)
	return camera ~= nil and (camera.CFrame.Position - CENTER).Magnitude < range
end

---------------------------------------------------------------------
-- La lampara cuelga de su brazo: pendulo con rachas de viento
---------------------------------------------------------------------
task.spawn(function()
	local bulb = lights:WaitForChild("YardLampBulb", 10)
	local fixtures = yard:WaitForChild("Fixtures", 10)
	local shade = fixtures and fixtures:WaitForChild("LampShade", 10)
	if not bulb or not shade then
		return
	end
	local pivot = CFrame.new(shade.Position + Vector3.new(0, shade.Size.Y / 2 + 0.05, 0))
	local shadeRest, bulbRest = pivot:ToObjectSpace(shade.CFrame), pivot:ToObjectSpace(bulb.CFrame)
	local wind = 1 -- YardScares lo sube para que la luz barra el patio
	RunService.PreRender:Connect(function()
		if not near(34) then
			return
		end
		local t = workspace:GetServerTimeNow() % 3600
		-- La racha sube y baja despacio; el vaiven es el de un pendulo corto
		local gust = 0.35 + 0.65 * math.max(0, math.noise(t * 0.09, 3.1)) * 2
		wind += ((yard:GetAttribute("LampGust") or 1) - wind) * 0.03
		local swing = math.rad(Y.LampSwing) * gust * wind
		local cf = pivot * CFrame.Angles(math.sin(t * 2.3) * swing, 0, math.sin(t * 1.9 + 0.8) * swing * 0.8)
		shade.CFrame = cf * shadeRest
		bulb.CFrame = cf * bulbRest
	end)
end)

---------------------------------------------------------------------
-- El neon: zumba, se traba y falla. NeonMode = "Lie": solo L, I, E
---------------------------------------------------------------------
task.spawn(function()
	local sign = yard:WaitForChild("Neon", 10)
	local glowPart = lights:WaitForChild("YardNeonGlow", 10)
	local glow = glowPart and glowPart:WaitForChild("PointLight", 10)
	if not sign or not glow then
		return
	end
	local LETTERS = {"NeonA", "NeonL", "NeonI", "NeonC", "NeonE", "NeonS"}
	-- Palabras que deja prendidas un susto (atributo NeonMode)
	local WORDS = {Lie = {NeonL = true, NeonI = true, NeonE = true}, Ice = {NeonI = true, NeonC = true, NeonE = true}}
	local tubes = {}
	for _, name in ipairs(LETTERS) do
		tubes[name] = sign:WaitForChild(name, 5)
	end
	tubes.Neon24 = sign:FindFirstChild("Neon24")
	local onColor, base = {}, glow.Brightness
	for name, tube in pairs(tubes) do
		onColor[name] = tube.Color
	end
	local lit = {}
	local function set(name, on, level)
		local tube = tubes[name]
		if not tube then
			return
		end
		lit[name] = on
		tube.Material = if on then Enum.Material.Neon else Enum.Material.Glass
		tube.Color = if on then onColor[name]:Lerp(Color3.new(0.1, 0.02, 0.04), 1 - (level or 1)) else Color3.fromRGB(62, 34, 40)
	end
	-- El resplandor sigue a la cantidad de letras prendidas
	local function shine()
		local n = 0
		for _, name in ipairs(LETTERS) do
			n += if lit[name] then 1 else 0
		end
		glow.Brightness = base * n / #LETTERS
	end
	local function show(which)
		for name in pairs(tubes) do
			set(name, which(name))
		end
		shine()
	end
	local all = function()
		return true
	end
	local none = function()
		return false
	end
	local lie = function(name)
		return WORDS.Lie[name] == true
	end
	show(all)
	Sounds.Loop("NeonHum", glowPart)

	local mode = nil
	local nextGlitch = os.clock() + 8
	while sign.Parent do
		task.wait(0.08)
		local want = if not glow.Enabled then "Off" elseif WORDS[yard:GetAttribute("NeonMode") or ""] then yard:GetAttribute("NeonMode") else "On"
		if want ~= mode then
			mode = want
			show(if want == "Off" then none elseif WORDS[want] then function(name)
				return WORDS[want][name] == true
			end else all)
			nextGlitch = os.clock() + Y.NeonEvery[1]
		elseif want == "On" and near(45) then
			-- La S siempre anda mal
			if math.random() < 0.05 then
				set("NeonS", false)
				shine()
				task.wait(0.05 + math.random() * 0.12)
				set("NeonS", true)
				shine()
			end
			if os.clock() > nextGlitch then
				nextGlitch = os.clock() + Y.NeonEvery[1] + math.random() * (Y.NeonEvery[2] - Y.NeonEvery[1])
				Sounds.Play("LightZap", glowPart, {Volume = 0.35, PlaybackSpeed = 0.85})
				for _ = 1, math.random(5, 9) do
					show(function()
						return math.random() < 0.55
					end)
					task.wait(0.04 + math.random() * 0.08)
				end
				if math.random() < Y.NeonLieChance then
					show(lie)
					task.wait(0.9)
				end
				mode = nil -- vuelve a leer como debe quedar
			end
		end
	end
end)

---------------------------------------------------------------------
-- Faros en la calle de atras: la luz entra por las rendijas y recorre la pared. A veces hay alguien parado en medio.
---------------------------------------------------------------------
task.spawn(function()
	local beamPart = Instance.new("Part")
	beamPart.Name = "PassingHeadlights"
	beamPart.Anchored, beamPart.CanCollide, beamPart.CanQuery, beamPart.CanTouch = true, false, false, false
	beamPart.Transparency = 1
	beamPart.Size = Vector3.one * 0.5
	local beam = Instance.new("SpotLight")
	beam.Face = Enum.NormalId.Front
	beam.Angle = 62
	beam.Range = 60
	beam.Color = Color3.fromRGB(255, 236, 200)
	beam.Brightness = 0
	beam.Shadows = true
	beam.Enabled = false
	beam.Parent = beamPart
	beamPart.Parent = workspace

	-- Los dos faros y la niebla que alumbran. Se ven por las rendijas y encima de la cerca aunque el telefono no dibuje
	-- sombras
	local bulbs = {}
	for _, side in ipairs({-1.9, 1.9}) do
		local ball = Instance.new("Part")
		ball.Name = "Headlight"
		ball.Shape = Enum.PartType.Ball
		ball.Material = Enum.Material.Neon
		ball.Color = Color3.fromRGB(255, 244, 220)
		ball.Size = Vector3.one * 1.2
		ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch, ball.CastShadow = true, false, false, false, false
		table.insert(bulbs, {Part = ball, Side = side})
	end
	local function mist(size, clear, rate)
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.LockedToPart = true
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Brightness = 2.4
		e.Color = ColorSequence.new(Color3.fromRGB(255, 232, 192))
		e.Size = NumberSequence.new(size)
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, clear), NumberSequenceKeypoint.new(0.7, clear), NumberSequenceKeypoint.new(1, 1),
		})
		e.Speed = NumberRange.new(0)
		e.Lifetime = NumberRange.new(0.7, 1)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-12, 12)
		e.Rate = rate
		e.Enabled = false
		e.Parent = beamPart
		return e
	end
	local mists = {mist(9, 0.55, 16), mist(24, 0.78, 14)}

	-- Alguien detras de la cerca, a contraluz. Es el Pete de siempre, animado en esta pantalla (CreatureRig): sube con las manos
	-- por delante, los mira y se agacha antes de que se vaya la luz. Antes era un muñeco quieto que aparecia y se borraba
	local CreatureRig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CreatureRig"))
	local GUEST_UP, GUEST_DOWN = 3.6, -5
	local function standIn(x, z)
		local model, rig = CreatureRig.Build("Pete", {Name = "YardGuest"})
		if not model then
			return nil
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Color = Color3.new(d.Color.R * 0.3, d.Color.G * 0.3, d.Color.B * 0.34)
			elseif d:IsA("Light") then
				d.Enabled = false
			end
		end
		local guest = {Model = model, X = x, Z = math.max(z or 40, 39.6), Laughed = false}
		-- k = avance del carro (0 a 1)
		function guest.Step(k)
			local rise = math.clamp((k - 0.2) / 0.2, 0, 1)
			local duck = math.clamp((k - 0.7) / 0.08, 0, 1)
			local up = (1 - (1 - rise) ^ 3) * (1 - duck * duck)
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local eye = if root then root.Position + Vector3.new(0, 1.5, 0) else Vector3.new(x, 5, 24)
			local at = Vector3.new(guest.X, GUEST_DOWN + (GUEST_UP - GUEST_DOWN) * up, guest.Z)
			CreatureRig.Pose(rig, CFrame.lookAt(at, Vector3.new(eye.X, at.Y, eye.Z)), {
				Reach = math.clamp(1 - (k - 0.3) / 0.12, 0, 1), Push = 0.4 * up, LookAt = eye, Tilt = math.clamp((k - 0.42) / 0.1, 0, 1) * 0.9, Time = os.clock(),
			})
			if rise > 0 and not guest.Creaked then
				guest.Creaked = true
				Sounds.Play("DoorOpen", model.PrimaryPart, {Volume = 0.8, PlaybackSpeed = 0.65})
			end
			if k > 0.45 and not guest.Laughed then
				guest.Laughed = true
				Sounds.Play("SmilerLaugh", model.PrimaryPart, {Volume = 0.9, PlaybackSpeed = 0.75})
			end
		end
		guest.Step(0)
		model.Parent = workspace
		return guest
	end

	local passing = false
	local function pass(withGuest, guestX, guestZ)
		if passing then
			return
		end
		passing = true
		local dir = if math.random() < 0.5 then 1 else -1
		local guest = if withGuest then standIn(guestX or 9 + math.random() * 12, guestZ) else nil
		local hum = Sounds.Play("CarPass", beamPart, {Volume = 0.9})
		beam.Enabled = true
		for _, b in ipairs(bulbs) do
			b.Part.Parent = workspace
		end
		for _, e in ipairs(mists) do
			e.Enabled = true
		end
		local seconds, t0 = 3.8, os.clock()
		while true do
			local k = (os.clock() - t0) / seconds
			if k >= 1 then
				break
			end
			local x = 14.5 + dir * (-46 + 92 * k)
			local glare = math.sin(k * math.pi)
			-- Va subiendo la cuesta de la calle: por eso asoma encima de la cerca
			local at = Vector3.new(x, 7.5 + glare * 2.5, 58)
			beamPart.CFrame = CFrame.lookAt(at, Vector3.new(14.5 + (x - 14.5) * 0.28, 5, 24))
			beam.Brightness = 2.2 * glare
			for _, b in ipairs(bulbs) do
				b.Part.Position = at + Vector3.new(b.Side, 0, 0)
			end
			if guest then
				guest.Step(k)
			end
			RunService.PreRender:Wait()
		end
		beam.Enabled = false
		for _, b in ipairs(bulbs) do
			b.Part.Parent = nil
		end
		for _, e in ipairs(mists) do
			e.Enabled = false
			e:Clear()
		end
		if hum then
			hum:Destroy()
		end
		if guest then
			guest.Model:Destroy() -- ya esta agachado detras de la cerca
		end
		passing = false
	end

	-- Dread lo pide como susto (atributo CarPass de Store.Yard): ese siempre trae a alguien parado
	yard:GetAttributeChangedSignal("CarPass"):Connect(function()
		if near(60) then
			local guestX = yard:GetAttribute("CarGuest") -- false = esta vez no hay nadie
			pass(guestX ~= false, guestX or nil, yard:GetAttribute("CarGuestZ"))
		end
	end)

	while true do
		task.wait(Y.CarEvery[1] + math.random() * (Y.CarEvery[2] - Y.CarEvery[1]))
		-- Con las luces cortadas a proposito (apagon, susto) la calle tambien se queda a oscuras
		local lamp = lights:FindFirstChild("YardLampBulb")
		local lampLight = lamp and lamp:FindFirstChildOfClass("SpotLight")
		if near(34) and lampLight and lampLight.Enabled then
			pass(false) -- solo el carro. Quien se asoma lo decide YardScares
		end
	end
end)
