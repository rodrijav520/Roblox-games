-- SmilerModel (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > SmilerModel
-- Arma a The Smiler: un hombre pálido, altísimo y flaco con una sonrisa enorme de dientes que brillan en la oscuridad.
-- Si existe ReplicatedStorage.Assets.Smiler (un avatar R15 con Humanoid y HumanoidRootPart) se usa ese, con las
-- mismas animaciones y el mismo movimiento suave que Mr. Bag (ver AvatarRig). Si no, se arma con piezas.
-- El pivote queda en los pies (y = 0) y mira hacia -Z.

local AvatarRig = require(script.Parent:WaitForChild("AvatarRig"))

local SmilerModel = {}

local AVATAR_HEIGHT = 9.0
local SKIN = Color3.fromRGB(226, 222, 214)
local SKIN_DARK = Color3.fromRGB(200, 196, 188)
local CLOTH = Color3.fromRGB(34, 34, 40)
local HOLLOW = Color3.fromRGB(6, 5, 5)
local TEETH = Color3.fromRGB(240, 238, 226)

local function newPart(parent, name, size, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function findAsset()
	local ok, asset = pcall(function()
		local folder = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
		return folder and folder:FindFirstChild("Smiler")
	end)
	if ok and asset and asset:IsA("Model") and asset:FindFirstChildOfClass("Humanoid") and asset:FindFirstChild("HumanoidRootPart") then
		return asset
	end
	return nil
end

---------------------------------------------------------------------
-- Modelo de piezas
---------------------------------------------------------------------
local function group(rig, name, joint, parentName)
	local parent = parentName and rig.Groups[parentName] or nil
	local g = {
		Name = name,
		Joint = joint,
		Parent = parent,
		Rel = if parent then parent.Joint:ToObjectSpace(joint) else joint,
		Anim = CFrame.new(),
		World = joint,
	}
	rig.Groups[name] = g
	table.insert(rig.Order, g)
	return g
end

local function add(rig, part, groupName, cf)
	local g = rig.Groups[groupName]
	part.CFrame = cf
	local entry = {Part = part, Group = g, Local = g.Joint:ToObjectSpace(cf), BaseTransparency = part.Transparency}
	table.insert(rig.Parts, entry)
	return entry
end

local function buildParts()
	local model = Instance.new("Model")
	model.Name = "TheSmiler"
	local rig = {Model = model, Parts = {}, Groups = {}, Order = {}, Mode = "parts"}

	group(rig, "Hips", CFrame.new(0, 4.6, 0))
	group(rig, "Torso", CFrame.new(0, 4.9, 0), "Hips")
	group(rig, "Head", CFrame.new(0, 7.75, 0), "Torso")
	for _, side in ipairs({"L", "R"}) do
		local sx = if side == "L" then -1 else 1
		group(rig, "Arm" .. side, CFrame.new(0.66 * sx, 7.35, 0), "Torso")
		group(rig, "Fore" .. side, CFrame.new(0.7 * sx, 5.55, 0), "Arm" .. side)
		group(rig, "Leg" .. side, CFrame.new(0.3 * sx, 4.5, 0), "Hips")
		group(rig, "Shin" .. side, CFrame.new(0.3 * sx, 2.4, 0), "Leg" .. side)
	end

	-- Piernas largas con pantalon oscuro y pies descalzos
	for _, side in ipairs({"L", "R"}) do
		local sx = if side == "L" then -1 else 1
		add(rig, newPart(model, "Thigh", Vector3.new(0.4, 2.15, 0.42), CLOTH), "Leg" .. side, CFrame.new(0.3 * sx, 3.45, 0))
		add(rig, newPart(model, "Knee", Vector3.new(0.34, 0.34, 0.34), CLOTH, {Shape = Enum.PartType.Ball}), "Shin" .. side, CFrame.new(0.3 * sx, 2.4, 0))
		add(rig, newPart(model, "Shin", Vector3.new(0.32, 2.0, 0.34), CLOTH), "Shin" .. side, CFrame.new(0.3 * sx, 1.35, 0))
		add(rig, newPart(model, "Foot", Vector3.new(0.38, 0.22, 0.85), SKIN_DARK), "Shin" .. side, CFrame.new(0.3 * sx, 0.11, -0.2))
	end

	-- Cadera y torso angosto con camisa oscura
	add(rig, newPart(model, "Pelvis", Vector3.new(0.95, 0.7, 0.5), CLOTH), "Hips", CFrame.new(0, 4.7, 0))
	add(rig, newPart(model, "Torso", Vector3.new(1.05, 2.5, 0.52), CLOTH), "Torso", CFrame.new(0, 6.15, 0))
	add(rig, newPart(model, "Shoulders", Vector3.new(1.45, 0.4, 0.5), CLOTH), "Torso", CFrame.new(0, 7.3, 0))
	add(rig, newPart(model, "Neck", Vector3.new(0.3, 0.7, 0.3), SKIN), "Torso", CFrame.new(0, 7.62, 0))

	-- Brazos larguisimos que casi llegan al piso, con dedos largos
	for _, side in ipairs({"L", "R"}) do
		local sx = if side == "L" then -1 else 1
		local arm, fore = "Arm" .. side, "Fore" .. side
		add(rig, newPart(model, "UpperArm", Vector3.new(0.28, 1.85, 0.3), CLOTH), arm, CFrame.new(0.68 * sx, 6.4, 0))
		add(rig, newPart(model, "Elbow", Vector3.new(0.26, 0.26, 0.26), SKIN, {Shape = Enum.PartType.Ball}), fore, CFrame.new(0.7 * sx, 5.55, 0))
		add(rig, newPart(model, "Forearm", Vector3.new(0.24, 2.0, 0.26), SKIN), fore, CFrame.new(0.72 * sx, 4.5, 0))
		add(rig, newPart(model, "Hand", Vector3.new(0.3, 0.45, 0.16), SKIN), fore, CFrame.new(0.72 * sx, 3.3, 0))
		for f = 1, 4 do
			add(rig, newPart(model, "Finger", Vector3.new(0.05, 0.75, 0.06), SKIN_DARK),
				fore, CFrame.new(0.72 * sx + (f - 2.5) * 0.075, 2.75, -0.02) * CFrame.Angles(0.08, 0, (f - 2.5) * 0.05))
		end
	end

	-- Cabeza: ovalada y lisa, con ojos hundidos y la sonrisa que le cruza toda la cara
	local head = "Head"
	local skull = add(rig, newPart(model, "Head", Vector3.new(1.25, 1.65, 1.35), SKIN, {Shape = Enum.PartType.Ball}), head, CFrame.new(0, 8.35, 0))
	rig.HeadPart = skull.Part
	for _, ex in ipairs({-0.3, 0.3}) do
		add(rig, newPart(model, "EyeHollow", Vector3.new(0.3, 0.46, 0.16), HOLLOW, {Shape = Enum.PartType.Ball}), head, CFrame.new(ex, 8.62, -0.6))
	end
	add(rig, newPart(model, "Nose", Vector3.new(0.12, 0.2, 0.14), SKIN_DARK), head, CFrame.new(0, 8.38, -0.68))
	-- La sonrisa: una curva oscura hecha de piezas chicas, con una hilera de dientes encima
	local segments = 13
	for i = 1, segments do
		local u = (i - 1) / (segments - 1) * 2 - 1       -- -1 a 1
		local x = u * 0.62
		local y = 7.98 - (1 - u * u) * 0.34              -- las puntas suben, el centro baja
		local slope = -u * 0.55
		add(rig, newPart(model, "Smile", Vector3.new(0.13, 0.12, 0.08), HOLLOW), head, CFrame.new(x, y, -0.58 - (1 - u * u) * 0.08) * CFrame.Angles(0, 0, slope))
		if i > 1 and i < segments then
			add(rig, newPart(model, "Tooth", Vector3.new(0.085, 0.13, 0.05), TEETH, {Material = Enum.Material.Neon, CastShadow = false}),
				head, CFrame.new(x, y + 0.095, -0.64 - (1 - u * u) * 0.08) * CFrame.Angles(0, 0, slope))
		end
	end

	model.WorldPivot = CFrame.new()
	return model, rig
end

---------------------------------------------------------------------
-- API
---------------------------------------------------------------------
function SmilerModel.Build()
	local asset = findAsset()
	if asset then
		local ok, model, rig = pcall(AvatarRig.Build, asset, {Name = "TheSmiler", Height = AVATAR_HEIGHT})
		if ok then
			return model, rig
		end
		warn("Smiler asset failed, using parts: " .. tostring(model))
	end
	return buildParts()
end

-- Donde esta la cabeza ahora (para ver si alguien lo mira)
function SmilerModel.HeadPosition(rig)
	if rig.HeadPart and rig.HeadPart.Parent then
		return rig.HeadPart.Position
	end
	return rig.Model:GetPivot().Position + Vector3.new(0, 8, 0)
end

-- state: {Time (fase del paso: el servicio la deja quieta cuando se congela), Walk (0 a 1), Speed, Frozen (bool),
--         LookAt (Vector3 del mundo), Tilt (radianes)}
function SmilerModel.Pose(rig, root, state)
	state = state or {}
	if rig.Mode == "avatar" then
		AvatarRig.Pose(rig, root, state)
		return
	end
	local t = state.Time or os.clock()
	local w = math.clamp(state.Walk or 0, 0, 1)
	local phase = t * 5.0
	local s = math.sin(phase)
	local g = rig.Groups
	g.LegL.Anim = CFrame.Angles(s * 0.5 * w, 0, 0)
	g.LegR.Anim = CFrame.Angles(-s * 0.5 * w, 0, 0)
	g.ShinL.Anim = CFrame.Angles(-math.max(0, math.sin(phase + 1.3)) * 0.8 * w, 0, 0)
	g.ShinR.Anim = CFrame.Angles(-math.max(0, math.sin(phase + 1.3 + math.pi)) * 0.8 * w, 0, 0)
	g.Hips.Anim = CFrame.new(0, math.abs(math.cos(phase)) * 0.12 * w - 0.06 * w, 0) * CFrame.Angles(0, s * 0.06 * w, 0)
	g.Torso.Anim = CFrame.Angles(-0.1 - w * 0.06, -s * 0.08 * w, 0)
	g.ArmL.Anim = CFrame.Angles(0.06 - s * 0.35 * w, 0, -0.04)
	g.ArmR.Anim = CFrame.Angles(0.06 + s * 0.35 * w, 0, 0.04)
	g.ForeL.Anim = CFrame.Angles(0.15, 0, 0)
	g.ForeR.Anim = CFrame.Angles(0.15, 0, 0)
	-- La cabeza se ladea y gira hacia quien lo mira
	local yaw, pitch = 0, 0
	if state.LookAt then
		local rel = root:PointToObjectSpace(state.LookAt) - Vector3.new(0, 8, 0)
		local flat = math.sqrt(rel.X * rel.X + rel.Z * rel.Z)
		if flat > 0.1 then
			yaw = math.clamp(math.atan2(-rel.X, -rel.Z), -1.1, 1.1)
			pitch = math.clamp(math.atan2(rel.Y, flat), -0.5, 0.4)
		end
	end
	g.Head.Anim = CFrame.Angles(pitch, yaw, (state.Tilt or 0) + 0.12)

	for _, grp in ipairs(rig.Order) do
		local base = if grp.Parent then grp.Parent.World * grp.Rel else root * grp.Joint
		grp.World = base * grp.Anim
	end
	local parts, cfs = table.create(#rig.Parts), table.create(#rig.Parts)
	for i, e in ipairs(rig.Parts) do
		parts[i] = e.Part
		cfs[i] = e.Group.World * e.Local
	end
	if workspace and rig.Model:IsDescendantOf(workspace) then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	else
		for i, p in ipairs(parts) do
			p.CFrame = cfs[i]
		end
	end
	rig.Model.WorldPivot = root
end

-- 0 = normal, 1 = invisible
function SmilerModel.SetFade(rig, alpha)
	for _, e in ipairs(rig.Parts) do
		e.Part.Transparency = e.BaseTransparency + (1 - e.BaseTransparency) * alpha
	end
end

return SmilerModel
