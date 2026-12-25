-- CreatureLight (ModuleScript, solo cliente)
-- Lugar en Studio: ReplicatedStorage > Shared > CreatureLight
-- Los monstruos son oscuros: con la tienda en penumbra no se verian. De lejos solo brillan los ojos y la boca; al acercarse,
-- una luz fria puesta siempre detras de ellos (segun la camara de cada jugador) les va dibujando el contorno.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CreatureRig = require(Shared:WaitForChild("CreatureRig"))

local CreatureLight = {}
local LOOK = Config.Dark.Creature
local lit = setmetatable({}, {__mode = "k"}) -- [rig] = {Face, Rim, Holder}

-- Donde queda la cara, medido sobre el modelo original (que esta en reposo)
local faceAt = {}
local function faceOffset(rig, name)
	if faceAt[name] == nil then
		local asset = CreatureRig.Asset(name)
		local head = asset and asset:FindFirstChild("Head")
		local root = asset and asset:FindFirstChild("HumanoidRootPart")
		if head and root then
			local eye = root.CFrame * CFrame.new(0, -CreatureRig.RootUp, 0) * (rig.Spec.Eye + Vector3.new(0, 0, -LOOK.FaceOut))
			faceAt[name] = head.CFrame:PointToObjectSpace(eye)
		else
			faceAt[name] = false
		end
	end
	return faceAt[name]
end

local function build(rig, name)
	local offset = rig.HeadPart and faceOffset(rig, name)
	if not offset then
		return nil
	end
	local color = LOOK.Colors[name] or Color3.new(1, 1, 1)
	local at = Instance.new("Attachment")
	at.Name = "FaceLight"
	at.Position = offset * rig.Scale
	local face = Instance.new("PointLight")
	face.Color, face.Range, face.Brightness, face.Shadows = color, LOOK.FaceRange * rig.Scale, 0, false
	face.Parent = at
	at.Parent = rig.HeadPart

	local holder = Instance.new("Part")
	holder.Name = "CreatureRim"
	holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch, holder.CastShadow = true, false, false, false, false
	holder.Transparency, holder.Size = 1, Vector3.one * 0.2
	local rim = Instance.new("PointLight")
	rim.Color, rim.Range, rim.Brightness, rim.Shadows = LOOK.RimColor, LOOK.RimRange, 0, false
	rim.Parent = holder
	holder.Parent = workspace
	return {Face = face, Rim = rim, Holder = holder}
end

-- Una vez por cuadro. eye = posicion de la camara
function CreatureLight.Update(rig, name, eye)
	local e = lit[rig]
	if e == nil then
		e = build(rig, name) or false
		lit[rig] = e
	end
	if not e then
		return
	end
	local chest = rig.Root.Position + Vector3.new(0, rig.Height * 0.25, 0)
	local away = Vector3.new(chest.X - eye.X, 0, chest.Z - eye.Z)
	local dist = away.Magnitude
	local near = math.clamp((LOOK.Far - dist) / (LOOK.Far - LOOK.Near), 0, 1)
	e.Face.Brightness = LOOK.FaceFar + (LOOK.FaceNear - LOOK.FaceFar) * near
	e.Rim.Brightness = LOOK.Rim * near * near
	e.Rim.Enabled = near > 0.01
	if dist > 0.1 then
		e.Holder.Position = chest + away.Unit * LOOK.RimBack + Vector3.new(0, rig.Height * 0.3, 0)
	end
end

function CreatureLight.Remove(rig)
	local e = lit[rig]
	if e then
		e.Holder:Destroy()
		if e.Face.Parent then
			e.Face.Parent:Destroy()
		end
	end
	lit[rig] = nil
end

return CreatureLight
