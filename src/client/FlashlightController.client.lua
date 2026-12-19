-- FlashlightController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > FlashlightController
-- Mientras tu linterna esta prendida, el personaje voltea hacia donde mira la camara para que el haz apunte ahi.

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
