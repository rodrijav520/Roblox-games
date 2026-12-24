-- ListenerModel (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > ListenerModel
-- Arma a Creaky Carla: ciega, encorvada o a cuatro patas, con los brazos largos y la cabeza ladeada.
-- Si existe ReplicatedStorage.Assets.Listener (avatar R15 con Humanoid y HumanoidRootPart) usa ese. Mientras no este,
-- usa el avatar de Assets.MrBag mas chico y oscurecido (y si tampoco, el modelo de piezas, oscurecido).
-- Ajuste opcional: atributo ArmStretch en el modelo de Assets (cuanto se alargan los brazos, 1.3 por defecto).
-- Pose(rig, root, state): el mismo estado que AvatarRig (Crawl, Prone, Tilt...). root = CFrame de los pies.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AvatarRig = require(script.Parent:WaitForChild("AvatarRig"))
local CreatureRig = require(script.Parent:WaitForChild("CreatureRig"))
local MrBagModel = require(script.Parent:WaitForChild("MrBagModel"))

local ListenerModel = {}

local HEIGHT = 8.2            -- con su propio avatar
local STAND_IN_HEIGHT = 7.4   -- respaldo: el de Tomas, mas chico para que no se confundan
local HEAD_ROLL = 0.45        -- cabeza ladeada en reposo (radianes)
local DARK = Color3.fromRGB(74, 70, 82)

local function avatarAsset(name)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local a = assets and assets:FindFirstChild(name)
	if a and a:IsA("Model") and a:FindFirstChildOfClass("Humanoid") and a:FindFirstChild("HumanoidRootPart") then
		return a
	end
	return nil
end

local function stretchArms(model, k)
	for _, side in ipairs({"Left", "Right"}) do
		for _, part in ipairs({"UpperArm", "LowerArm", "Hand"}) do
			AvatarRig.Stretch(model, model:FindFirstChild(side .. part, true), k)
		end
	end
end

-- Ropa y piel casi negras, sin ningun brillo (es ciega: nada de ojos encendidos)
local function darken(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local textured = d:IsA("MeshPart") and d.TextureID ~= ""
			d.Color = if textured then DARK else d.Color:Lerp(Color3.new(0, 0, 0), 0.65)
			if d.Material == Enum.Material.Neon then
				d.Material = Enum.Material.SmoothPlastic
			end
		elseif d:IsA("Shirt") or d:IsA("Pants") then
			d.Color3 = DARK
		elseif d:IsA("SurfaceAppearance") then
			local ok, err = pcall(function()
				d.Color = DARK
			end)
			if not ok then
				warn("ListenerModel: no se pudo oscurecer " .. d:GetFullName() .. ": " .. tostring(err))
			end
		elseif d:IsA("Light") then
			d.Enabled = false
		end
	end
end

local function buildAvatar(asset, height, dim)
	local model, rig = AvatarRig.Build(asset, {Name = "Listener", Height = height})
	stretchArms(model, tonumber(asset:GetAttribute("ArmStretch")) or 1.3)
	if dim then
		darken(model)
	end
	return model, rig
end

function ListenerModel.Build()
	local creature, creatureRig = CreatureRig.Build("Carla", {Name = "Listener"})
	if creature then
		return creature, creatureRig
	end
	local own = avatarAsset("Listener")
	local asset = own or avatarAsset("MrBag")
	if asset then
		local ok, model, rig = pcall(buildAvatar, asset, if own then HEIGHT else STAND_IN_HEIGHT, own == nil)
		if ok then
			return model, rig
		end
		warn("ListenerModel: fallo el avatar, se usan piezas: " .. tostring(model))
	end
	local model, rig = MrBagModel.Build(7)
	model.Name = "Listener"
	darken(model)
	rig.Glow = nil
	rig.Iris = nil
	return model, rig
end

local PASS_KEYS = {"Time", "Walk", "Speed", "Air", "Agitation", "Nod", "Cower", "Crouch", "Crawl", "Prone", "Reach", "StepL", "StepR"}

function ListenerModel.Pose(rig, root, state)
	if rig.Mode == "creature" then
		CreatureRig.Pose(rig, root, state)
		return
	end
	local st = rig.PoseState
	if not st then
		st = {}
		rig.PoseState = st
	end
	for _, key in ipairs(PASS_KEYS) do
		st[key] = state[key]
	end
	local tilt = HEAD_ROLL + (state.Tilt or 0)
	if rig.Mode == "avatar" then
		st.Tilt = 0
		st.Head = {0, 0, tilt}
		AvatarRig.Pose(rig, root, st)
	else
		st.Tilt = tilt
		MrBagModel.Pose(rig, root, st)
	end
end

return ListenerModel
