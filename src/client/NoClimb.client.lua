-- NoClimb (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > NoClimb
-- Nadie trepa: apaga el estado Climbing del Humanoid del jugador en cada aparicion (CharacterAdded) y en cualquier
-- Humanoid que aparezca en el workspace (los que simula este cliente tambien quedan sin trepar).

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local function apply(hum)
	if hum and hum:IsA("Humanoid") then
		pcall(function()
			hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
		end)
	end
end

local function onCharacter(char)
	apply(char:WaitForChild("Humanoid", 10))
	-- Por si el Humanoid se vuelve a crear
	char.ChildAdded:Connect(function(child)
		if child:IsA("Humanoid") then
			apply(child)
		end
	end)
end

player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("Humanoid") then
		apply(d)
	end
end
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("Humanoid") then
		apply(d)
	end
end)
