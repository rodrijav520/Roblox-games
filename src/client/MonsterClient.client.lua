-- MonsterClient (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > MonsterClient
-- Le dice al servidor, cada 0.2 s, si mi camara esta viendo a The Smiler (esta en el workspace con la etiqueta "Smiler").
-- El servidor no se lo cree sin mas: vuelve a comprobarlo con un rayo desde la cabeza del jugador.
-- Ademas, cuando lo tienes cerca la imagen se apaga de a poco (menos color) y la camara tiembla apenas.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local TAG = "Smiler"
local INTERVAL = 0.2
local MAX_DISTANCE = 90
local PASS_TRANSPARENCY = 0.3 -- el vidrio y lo transparente no tapan la vista (igual que en el servidor)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local lookEvent = remotes:WaitForChild("MonsterLook", 30)
if not lookEvent then
	return
end

-- Sin paredes de por medio (los vidrios y la gente no cuentan como pared)
local function clearView(from, to, model)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {model}
	if player.Character then
		table.insert(ignore, player.Character)
	end
	local origin = from
	for _ = 1, 6 do
		params.FilterDescendantsInstances = ignore
		local dir = to - origin
		if dir.Magnitude < 0.6 then
			return true
		end
		local hit = workspace:Raycast(origin, dir, params)
		if not hit then
			return true
		end
		local inst = hit.Instance
		local passable = inst.Transparency >= PASS_TRANSPARENCY
		if not passable then
			local m = inst:FindFirstAncestorOfClass("Model")
			passable = m ~= nil and m:FindFirstChildOfClass("Humanoid") ~= nil
		end
		if not passable then
			return false
		end
		table.insert(ignore, inst)
		origin = hit.Position + dir.Unit * 0.05
	end
	return false
end

local function sees(model, camera)
	local head = model:FindFirstChild("Head")
	local points = {}
	if head and head:IsA("BasePart") then
		table.insert(points, head.Position)
		table.insert(points, head.Position - Vector3.new(0, 3.2, 0))
	else
		local pivot = model:GetPivot().Position
		table.insert(points, pivot + Vector3.new(0, 7.5, 0))
		table.insert(points, pivot + Vector3.new(0, 4.5, 0))
	end
	local origin = camera.CFrame.Position
	for _, p in ipairs(points) do
		if (p - origin).Magnitude <= MAX_DISTANCE then
			local _, onScreen = camera:WorldToViewportPoint(p)
			if onScreen and clearView(origin, p, model) then
				return true
			end
		end
	end
	return false
end

-- Tension: cuanto mas cerca y a la vista, menos color y mas temblor de camara (barato: un efecto y una rotacion minima)
local tension, tensionGoal = 0, 0
local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "SmilerTension"
grade.Enabled = false
grade.Parent = Lighting
RunService:BindToRenderStep("SmilerTension", Enum.RenderPriority.Camera.Value + 1, function(dt)
	tension = tension + (tensionGoal - tension) * (1 - math.exp(-dt * 3))
	if tension < 0.01 and tensionGoal == 0 then
		if grade.Enabled then
			grade.Enabled = false
			grade.Saturation = 0
			grade.Contrast = 0
		end
		return
	end
	grade.Enabled = true
	grade.Saturation = -0.5 * tension
	grade.Contrast = 0.12 * tension
	local camera = workspace.CurrentCamera
	if camera then
		local amp = 0.006 * tension
		camera.CFrame = camera.CFrame * CFrame.Angles((math.random() - 0.5) * amp, (math.random() - 0.5) * amp, (math.random() - 0.5) * amp * 2)
	end
end)

local sentSomething = false
while true do
	task.wait(INTERVAL)
	local camera = workspace.CurrentCamera
	local models = CollectionService:GetTagged(TAG)
	if camera and #models > 0 then
		local visible = false
		local nearest = math.huge
		for _, model in ipairs(models) do
			if model:IsDescendantOf(workspace) then
				local d = (model:GetPivot().Position - camera.CFrame.Position).Magnitude
				nearest = math.min(nearest, d)
				if sees(model, camera) then
					visible = true
				end
			end
		end
		local closeness = math.clamp(1 - (nearest - 8) / 32, 0, 1)
		tensionGoal = if visible then closeness else closeness * 0.25
		lookEvent:FireServer(visible, camera.CFrame.LookVector)
		sentSomething = true
	elseif sentSomething then
		tensionGoal = 0
		-- Ya no esta: un ultimo "no lo veo" y se calla hasta la proxima vez
		sentSomething = false
		lookEvent:FireServer(false, camera and camera.CFrame.LookVector or Vector3.zAxis)
	end
end
