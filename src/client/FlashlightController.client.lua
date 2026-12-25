-- FlashlightController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > FlashlightController
-- Mientras tu linterna esta prendida, el personaje voltea hacia donde mira la camara. Ademas, en cada cuadro lleva la luz
-- de TODAS las linternas a la punta del aparato y la inclina hacia donde mira su dueno (la tuya con tu camara, las demas
-- con el atributo AimPitch del personaje).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local player = Players.LocalPlayer
local myId = tostring(player.UserId)

local lightOn = false
local steeredHumanoid = nil

local function release()
	if steeredHumanoid and steeredHumanoid.Parent then
		steeredHumanoid.AutoRotate = true
	end
	steeredHumanoid = nil
end

Remotes.State.OnClientEvent:Connect(function(state)
	local on = state.Light ~= nil and state.Light[myId] == true
	local caught = state.Caught ~= nil and state.Caught[myId] == true
	lightOn = on and not caught
	if not lightOn then
		release()
	end
end)

player.CharacterAdded:Connect(function()
	steeredHumanoid = nil
end)

RunService.RenderStepped:Connect(function()
	if not lightOn then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local cam = workspace.CurrentCamera
	if not (hum and root and cam) or hum.Health <= 0 or root.Anchored then
		return
	end
	if steeredHumanoid ~= hum then
		release()
		steeredHumanoid = hum
	end
	hum.AutoRotate = false
	local look = cam.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.05 then
		return
	end
	local pos = root.Position
	root.CFrame = CFrame.lookAt(pos, pos + flat.Unit)
end)

---------------------------------------------------------------------
-- La luz: sale de la punta de la linterna y va al frente
---------------------------------------------------------------------
-- En tercera persona la camara mira al personaje desde arriba: se le resta esa inclinacion para alumbrar al frente
local THIRD_PERSON_LIFT = math.rad(14)
local MIN_PITCH, MAX_PITCH = math.rad(-28), math.rad(50)
local pitchNow = setmetatable({}, {__mode = "k"}) -- [Emitter] = inclinacion suavizada

local function ownPitch(char, cam)
	local pitch = math.asin(math.clamp(cam.CFrame.LookVector.Y, -1, 1))
	local head = char:FindFirstChild("Head")
	if head and (cam.CFrame.Position - head.Position).Magnitude > 2 then
		pitch += THIRD_PERSON_LIFT
	end
	return pitch
end

RunService:BindToRenderStep("FlashlightBeam", Enum.RenderPriority.Last.Value, function(dt)
	local cam = workspace.CurrentCamera
	for _, other in ipairs(Players:GetPlayers()) do
		local char = other.Character
		local model = char and char:FindFirstChild("Flashlight")
		local emitter = model and model:FindFirstChild("Emitter")
		local weld = emitter and emitter:FindFirstChild("Aim")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if weld and root and cam then
			local goal = math.clamp(if other == player then ownPitch(char, cam) else (char:GetAttribute("AimPitch") or 0), MIN_PITCH, MAX_PITCH)
			if other == player then
				player:SetAttribute("BeamPitch", goal) -- la manda UIController al servidor, para que los demas la vean igual
			end
			local pitch = pitchNow[emitter] or goal
			pitch += (goal - pitch) * math.min(1, dt * (if other == player then 18 else 8))
			pitchNow[emitter] = pitch
			-- La sombra de la luz de los companeros cuesta mucho y casi no se ve
			local beam = emitter:FindFirstChildOfClass("SpotLight")
			if beam and other ~= player and beam.Shadows then
				beam.Shadows = false
			end
			local lens = model:FindFirstChild("Lens")
			local at = if lens then root.CFrame:PointToObjectSpace(lens.Position) else Vector3.new(0.9, 0.5, -2.2)
			-- Nunca detras del cuerpo: el brazo se balancea al caminar
			at = Vector3.new(at.X, at.Y, math.min(at.Z, -0.9))
			weld.C0 = CFrame.new(at) * CFrame.Angles(pitch, 0, 0)
			if model:GetAttribute("Rainbow") then
				local color = Color3.fromHSV((os.clock() * 0.12) % 1, 0.55, 1)
				for _, d in ipairs(emitter:GetChildren()) do
					if d:IsA("Light") then
						d.Color = color
					elseif d:IsA("Beam") then
						d.Color = ColorSequence.new(color)
					end
				end
				if lens then
					lens.Color = color
				end
			end
		end
	end
end)
