-- AtmosphereController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > AtmosphereController
-- Tension del lado del cliente: sonidos de ambiente, viñeta, colores que se apagan, latidos y temblor
-- de camara cuando Mr. Bag anda cerca, y luces de la calle que parpadean.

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
Sounds.Loop("Rain")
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
Remotes.State.OnClientEvent:Connect(function(state)
	inNight = state.Phase == "Night"
	chasing = inNight and state.Chase == true
end)

---------------------------------------------------------------------
-- Tension: sube durante la persecucion y mientras mas cerca esta Mr. Bag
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

-- Temblor leve de camara (despues de que la camara normal se actualiza)
local shakeTime = 0
RunService:BindToRenderStep("TensionShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if tension < 0.2 then
		return
	end
	shakeTime = shakeTime + dt
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local amp = (tension - 0.2) * 0.008
	local rx = math.noise(shakeTime * 6, 0.3) * amp
	local ry = math.noise(0.7, shakeTime * 6) * amp
	cam.CFrame = cam.CFrame * CFrame.Angles(rx, ry, 0)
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
