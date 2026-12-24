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
	RunService.PreRender:Connect(function()
		if not near(60) then
			return
		end
		local t = workspace:GetServerTimeNow() % 3600
		-- La racha sube y baja despacio; el vaiven es el de un pendulo corto
		local gust = 0.35 + 0.65 * math.max(0, math.noise(t * 0.09, 3.1)) * 2
		local swing = math.rad(Y.LampSwing) * gust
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
	local LIE = {NeonL = true, NeonI = true, NeonE = true}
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
		return LIE[name] == true
	end
	show(all)
	Sounds.Loop("LampBuzz", glowPart, {Volume = 0.12, PlaybackSpeed = 0.8})

	local mode = nil
	local nextGlitch = os.clock() + 8
	while sign.Parent do
		task.wait(0.08)
		local want = if not glow.Enabled then "Off" elseif yard:GetAttribute("NeonMode") == "Lie" then "Lie" else "On"
		if want ~= mode then
			mode = want
			show(if want == "Off" then none elseif want == "Lie" then lie else all)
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

	local creatures = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("Creatures")
	local function standIn(x)
		local source = creatures and creatures:FindFirstChild("Tomas")
		if not source then
			return nil
		end
		local figure = source:Clone()
		for _, d in ipairs(figure:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
				d.Color = Color3.new(0, 0, 0)
			elseif d:IsA("SurfaceAppearance") then
				d:Destroy() -- solo importa la sombra
			end
		end
		local box, size = figure:GetBoundingBox()
		figure:PivotTo(CFrame.new(x, size.Y / 2 + 0.6, 40.4) * (box:Inverse() * figure:GetPivot()))
		figure.Parent = workspace
		return figure
	end

	local passing = false
	local function pass(withGuest)
		if passing then
			return
		end
		passing = true
		local dir = if math.random() < 0.5 then 1 else -1
		local guest = if withGuest then standIn(6 + math.random() * 14) else nil
		local hum = Sounds.Play("Wind", beamPart, {Volume = 0.8, PlaybackSpeed = 1.7, Duration = 5})
		beam.Enabled = true
		local seconds, t0 = 3.6, os.clock()
		while true do
			local k = (os.clock() - t0) / seconds
			if k >= 1 then
				break
			end
			local x = 14.5 + dir * (-46 + 92 * k)
			-- Va subiendo la cuesta de la calle: por eso pasa por encima de la cerca y dibuja su borde en la pared
			beamPart.CFrame = CFrame.lookAt(Vector3.new(x, 10.5 + math.sin(k * math.pi) * 2.5, 62), Vector3.new(14.5 + (x - 14.5) * 0.28, 5, 24))
			beam.Brightness = 7 * math.sin(k * math.pi)
			RunService.PreRender:Wait()
		end
		beam.Enabled = false
		if hum then
			hum:Destroy()
		end
		if guest then
			guest:Destroy()
		end
		passing = false
	end

	-- Dread lo pide como susto (atributo CarPass de Store.Yard): ese siempre trae a alguien parado
	yard:GetAttributeChangedSignal("CarPass"):Connect(function()
		if near(60) then
			pass(true)
		end
	end)

	while true do
		task.wait(Y.CarEvery[1] + math.random() * (Y.CarEvery[2] - Y.CarEvery[1]))
		-- Con las luces cortadas a proposito (apagon, susto) la calle tambien se queda a oscuras
		local lamp = lights:FindFirstChild("YardLampBulb")
		local lampLight = lamp and lamp:FindFirstChildOfClass("SpotLight")
		if near(34) and lampLight and lampLight.Enabled then
			pass(math.random() < Y.CarGuestChance)
		end
	end
end)
