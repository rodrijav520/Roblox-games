-- MrBagModel (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > MrBagModel
-- Arma a Mr. Bag (sirve en el servidor y en el cliente) y lo anima.
-- Un hombre altisimo y flaco envuelto en bolsas plasticas: piernas largas que caminan, brazos que casi tocan
-- las rodillas, una bolsa amarrada en la cabeza donde se marca la cara (frente, nariz, boca abierta) y un
-- solo agujero roto donde brilla algo. Las asas de la bolsa le cuelgan como orejas.
-- Si existe ReplicatedStorage.Assets.MrBag (un Model), se usa ese modelo en su lugar.
-- El pivote queda en los pies (y = 0) y mira hacia -Z.

local MrBagModel = {}

-- Velocidad del paso (radianes por segundo de la fase del caminado). MrBagService la usa para los pasos.
MrBagModel.StepRate = 8.5
-- Donde queda el ojo con el modelo en CFrame.new() y en reposo (encorvado): sirve para encuadrar la cara en el susto
MrBagModel.EyeLocal = Vector3.new(0.08, 8.0, -1.7)
-- Donde se arma el ojo antes de encorvarlo
local EYE_BUILD = Vector3.new(0.2, 8.28, -0.92)

local BAG_LIGHT = Color3.fromRGB(242, 240, 233)
local BAG_DARK = Color3.fromRGB(196, 194, 186)
local SOCKET = Color3.fromRGB(8, 6, 6)
local IRIS_CALM = Color3.fromRGB(236, 232, 200)
local IRIS_LIT = Color3.fromRGB(255, 60, 45)

local function newPart(parent, name, size, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Foil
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
		local rs = game:GetService("ReplicatedStorage")
		local folder = rs:FindFirstChild("Assets")
		return folder and folder:FindFirstChild("MrBag")
	end)
	if ok and asset and asset:IsA("Model") and asset:FindFirstChildWhichIsA("BasePart", true) then
		return asset
	end
	return nil
end

local function newRig(model)
	return {Model = model, Parts = {}, Groups = {}, Order = {}, Strips = {}, LastLit = nil, RestTilt = 0.16}
end

-- Grupo = articulacion. Joint es su CFrame de reposo en el espacio del modelo; Parent es otro grupo.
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

local function add(rig, part, groupName, cf, breathes)
	local g = rig.Groups[groupName]
	part.CFrame = cf
	local entry = {Part = part, Group = g, Local = g.Joint:ToObjectSpace(cf), Breath = breathes == true, BaseTransparency = part.Transparency}
	table.insert(rig.Parts, entry)
	return entry
end

local function addEye(rig, model, groupName, eyePos, glowRange)
	local disc = CFrame.Angles(0, math.rad(90), 0) -- cilindro de frente (eje a lo largo de Z)
	local iris = add(rig, newPart(model, "Iris", Vector3.new(0.08, 0.12, 0.12), IRIS_CALM, {Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, CastShadow = false}),
		groupName, CFrame.new(eyePos + Vector3.new(0, 0, -0.03)) * disc)
	local pupil = add(rig, newPart(model, "Pupil", Vector3.new(0.08, 0.06, 0.06), SOCKET, {Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, CastShadow = false, Transparency = 1}),
		groupName, CFrame.new(eyePos + Vector3.new(0, 0, -0.05)) * disc)
	iris.Base = iris.Local
	pupil.Base = pupil.Local
	rig.Iris = iris
	rig.Pupil = pupil
	local glow = Instance.new("PointLight")
	glow.Range = glowRange or 7
	glow.Brightness = 0.9
	glow.Color = Color3.fromRGB(255, 240, 210)
	glow.Shadows = true
	glow.Parent = iris.Part
	rig.Glow = glow
end

---------------------------------------------------------------------
-- Modelo de piezas
---------------------------------------------------------------------
local function buildParts(seed)
	local rng = Random.new(seed or 7)
	local model = Instance.new("Model")
	model.Name = "MrBag"
	local rig = newRig(model)
	rig.Mode = "parts"

	local function shade()
		return BAG_DARK:Lerp(BAG_LIGHT, rng:NextNumber(0.3, 1))
	end

	-- Pieza de bolsa arrugada: giro aleatorio chico para que la silueta se siga leyendo
	local function wrap(groupName, name, size, pos, maxAngle, translucent, breathes)
		local p = newPart(model, name, size, shade(), {
			Material = if translucent then Enum.Material.SmoothPlastic else Enum.Material.Foil,
			Transparency = if translucent then rng:NextNumber(0.12, 0.3) else 0,
			Reflectance = if translucent then 0.05 else 0,
		})
		local a = math.rad(maxAngle)
		local cf = CFrame.new(pos) * CFrame.Angles(rng:NextNumber(-a, a), rng:NextNumber(-a, a), rng:NextNumber(-a, a))
		return add(rig, p, groupName, cf, breathes)
	end

	local function knot(groupName, size, pos)
		local k = wrap(groupName, "Knot", Vector3.new(size, size, size), pos, 0, false)
		k.Part.Shape = Enum.PartType.Ball
		k.Part.Color = BAG_DARK
		return k
	end

	-- Articulaciones
	group(rig, "Hips", CFrame.new(0, 4.3, 0))
	group(rig, "Torso", CFrame.new(0, 4.45, 0), "Hips")
	group(rig, "Head", CFrame.new(0, 7.55, -0.18), "Torso")
	for _, side in ipairs({"L", "R"}) do
		local sx = if side == "L" then -1 else 1
		group(rig, "Arm" .. side, CFrame.new(0.98 * sx, 7.15, -0.05), "Torso")
		group(rig, "Fore" .. side, CFrame.new(1.08 * sx, 5.25, -0.05), "Arm" .. side)
		group(rig, "Leg" .. side, CFrame.new(0.42 * sx, 4.2, 0), "Hips")
		group(rig, "Shin" .. side, CFrame.new(0.44 * sx, 2.15, 0), "Leg" .. side)
	end

	-- Piernas largas, envueltas, con nudos en rodilla y tobillo
	for _, side in ipairs({"L", "R"}) do
		local sx = if side == "L" then -1 else 1
		local x = 0.43 * sx
		wrap("Leg" .. side, "Thigh", Vector3.new(0.58, 1.15, 0.58), Vector3.new(x, 3.65, 0), 9, false)
		wrap("Leg" .. side, "Thigh", Vector3.new(0.5, 1.0, 0.52), Vector3.new(x, 2.75, 0.02), 12, rng:NextNumber() < 0.4)
		knot("Shin" .. side, 0.44, Vector3.new(x, 2.15, 0))
		wrap("Shin" .. side, "Shin", Vector3.new(0.46, 1.05, 0.46), Vector3.new(x, 1.62, 0), 9, false)
		wrap("Shin" .. side, "Shin", Vector3.new(0.42, 0.9, 0.44), Vector3.new(x, 0.82, 0.02), 12, rng:NextNumber() < 0.4)
		knot("Shin" .. side, 0.36, Vector3.new(x, 0.34, 0))
		wrap("Shin" .. side, "Foot", Vector3.new(0.55, 0.3, 1.1), Vector3.new(x, 0.15, -0.28), 5, false)
	end

	-- Cadera y torso flaco que se angosta en la cintura
	wrap("Hips", "Pelvis", Vector3.new(1.3, 0.72, 0.72), Vector3.new(0, 4.3, 0), 6, false)
	wrap("Hips", "PelvisBag", Vector3.new(0.7, 0.5, 0.62), Vector3.new(-0.3, 4.15, 0.05), 25, true)
	wrap("Torso", "Waist", Vector3.new(0.98, 0.85, 0.62), Vector3.new(0, 4.95, 0), 7, false, true)
	wrap("Torso", "Belly", Vector3.new(1.15, 0.8, 0.66), Vector3.new(0, 5.65, 0), 7, false, true)
	wrap("Torso", "Chest", Vector3.new(1.5, 0.95, 0.72), Vector3.new(0, 6.42, 0), 5, false, true)
	wrap("Torso", "UpperChest", Vector3.new(1.75, 0.55, 0.7), Vector3.new(0, 7.0, 0), 4, false, true)
	for _ = 1, 7 do
		wrap("Torso", "Crinkle",
			Vector3.new(rng:NextNumber(0.45, 0.8), rng:NextNumber(0.35, 0.7), rng:NextNumber(0.3, 0.5)),
			Vector3.new(rng:NextNumber(-0.55, 0.55), rng:NextNumber(4.9, 6.9), rng:NextNumber(-0.25, 0.25)), 30, rng:NextNumber() < 0.4, true)
	end
	-- Plastico estirado sobre el pecho: se le marcan las costillas
	for i = 1, 4 do
		wrap("Torso", "Rib", Vector3.new(1.25, 0.1, 0.05), Vector3.new(0, 5.85 + i * 0.24, -0.38), 4, true, true)
	end
	knot("Torso", 0.42, Vector3.new(-0.98, 7.1, -0.05))
	knot("Torso", 0.42, Vector3.new(0.98, 7.1, -0.05))
	wrap("Torso", "Neck", Vector3.new(0.34, 0.5, 0.34), Vector3.new(0, 7.42, -0.12), 6, false)

	-- Brazos largos y delgados que cuelgan hasta las rodillas, con manos de dedos largos
	for _, side in ipairs({"L", "R"}) do
		local sx = if side == "L" then -1 else 1
		local arm, fore = "Arm" .. side, "Fore" .. side
		wrap(arm, "UpperArm", Vector3.new(0.38, 0.98, 0.38), Vector3.new(1.02 * sx, 6.65, -0.05), 9, false)
		wrap(arm, "UpperArm", Vector3.new(0.34, 0.9, 0.36), Vector3.new(1.05 * sx, 5.75, -0.05), 12, rng:NextNumber() < 0.4)
		knot(fore, 0.34, Vector3.new(1.08 * sx, 5.25, -0.05))
		wrap(fore, "Forearm", Vector3.new(0.33, 0.92, 0.33), Vector3.new(1.1 * sx, 4.8, -0.05), 9, false)
		wrap(fore, "Forearm", Vector3.new(0.3, 0.85, 0.32), Vector3.new(1.12 * sx, 3.95, -0.05), 12, rng:NextNumber() < 0.4)
		knot(fore, 0.3, Vector3.new(1.13 * sx, 3.47, -0.05))
		wrap(fore, "Palm", Vector3.new(0.34, 0.45, 0.2), Vector3.new(1.13 * sx, 3.15, -0.05), 6, false)
		for f = 1, 4 do
			local fx = 1.13 * sx + (f - 2.5) * 0.085
			local finger = newPart(model, "Finger", Vector3.new(0.065, rng:NextNumber(0.7, 0.9), 0.075), shade(), {Material = Enum.Material.SmoothPlastic, Transparency = 0.12})
			add(rig, finger, fore, CFrame.new(fx, 2.55, -0.08) * CFrame.Angles(rng:NextNumber(0.05, 0.25), 0, (f - 2.5) * 0.06))
		end
		local thumb = newPart(model, "Thumb", Vector3.new(0.07, 0.5, 0.08), shade(), {Material = Enum.Material.SmoothPlastic, Transparency = 0.12})
		add(rig, thumb, fore, CFrame.new(1.13 * sx - 0.2 * sx, 2.95, -0.12) * CFrame.Angles(0.2, 0, -0.4 * sx))
	end

	-- Cabeza: una bolsa amarrada en el cuello y estirada sobre una cara
	local head = "Head"
	knot(head, 0.46, Vector3.new(0, 7.68, -0.2))
	for k = 1, 6 do
		local a = (k / 6) * math.pi * 2
		local pleat = newPart(model, "Pleat", Vector3.new(0.08, 0.36, 0.08), shade(), {Material = Enum.Material.SmoothPlastic, Transparency = 0.15})
		add(rig, pleat, head, CFrame.new(math.cos(a) * 0.22, 7.58, -0.2 + math.sin(a) * 0.22) * CFrame.Angles(math.sin(a) * 0.5, 0, -math.cos(a) * 0.5))
	end
	local skull = wrap(head, "Skull", Vector3.new(1.12, 1.12, 1.12), Vector3.new(0, 8.2, -0.32), 0, false)
	skull.Part.Shape = Enum.PartType.Ball
	local cranium = wrap(head, "Cranium", Vector3.new(1.0, 1.0, 1.0), Vector3.new(0, 8.55, -0.22), 0, false)
	cranium.Part.Shape = Enum.PartType.Ball
	local jaw = wrap(head, "Jaw", Vector3.new(0.86, 0.86, 0.86), Vector3.new(0, 7.9, -0.42), 0, false)
	jaw.Part.Shape = Enum.PartType.Ball
	-- Relieve de la cara bajo el plastico
	add(rig, newPart(model, "Brow", Vector3.new(0.82, 0.16, 0.22), BAG_LIGHT), head, CFrame.new(0, 8.48, -0.8) * CFrame.Angles(-0.15, 0, 0.04))
	add(rig, newPart(model, "Nose", Vector3.new(0.16, 0.32, 0.2), BAG_LIGHT), head, CFrame.new(0.02, 8.12, -0.92) * CFrame.Angles(0.3, 0, 0.05))
	for _, cx in ipairs({-0.3, 0.3}) do
		local cheek = newPart(model, "Cheek", Vector3.new(0.3, 0.3, 0.3), BAG_LIGHT, {Shape = Enum.PartType.Ball})
		add(rig, cheek, head, CFrame.new(cx, 8.02, -0.76))
	end
	-- Ojo izquierdo tapado por el plastico: apenas una sombra
	add(rig, newPart(model, "SealedEye", Vector3.new(0.24, 0.24, 0.24), BAG_DARK, {Shape = Enum.PartType.Ball}), head, CFrame.new(-0.22, 8.3, -0.79))
	-- Boca abierta y estirada, oscura
	local disc = CFrame.Angles(0, math.rad(90), 0)
	add(rig, newPart(model, "Mouth", Vector3.new(0.05, 0.36, 0.36), SOCKET, {Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, CastShadow = false}),
		head, CFrame.new(0, 7.9, -0.86) * disc)
	add(rig, newPart(model, "MouthLow", Vector3.new(0.05, 0.3, 0.3), SOCKET, {Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, CastShadow = false}),
		head, CFrame.new(0, 7.76, -0.84) * disc)
	add(rig, newPart(model, "LipTop", Vector3.new(0.5, 0.07, 0.06), BAG_DARK, {Material = Enum.Material.SmoothPlastic}), head, CFrame.new(0, 8.08, -0.85) * CFrame.Angles(0, 0, 0.05))
	add(rig, newPart(model, "LipLow", Vector3.new(0.42, 0.07, 0.06), BAG_DARK, {Material = Enum.Material.SmoothPlastic}), head, CFrame.new(0, 7.6, -0.8) * CFrame.Angles(0, 0, -0.06))
	-- El agujero roto del ojo derecho, con bordes irregulares y un brillo chico al fondo
	local eye = EYE_BUILD
	add(rig, newPart(model, "EyeHole", Vector3.new(0.06, 0.3, 0.3), SOCKET, {Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, CastShadow = false}),
		head, CFrame.new(eye.X, eye.Y, -0.89) * disc)
	for _, blob in ipairs({{0.08, -0.07, 0.2}, {-0.07, 0.07, 0.16}, {0.1, 0.08, 0.12}}) do
		add(rig, newPart(model, "HoleEdge", Vector3.new(0.06, blob[3], blob[3]), SOCKET, {Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, CastShadow = false}),
			head, CFrame.new(eye.X + blob[1], eye.Y + blob[2], -0.88) * disc)
	end
	addEye(rig, model, head, Vector3.new(eye.X, eye.Y, -0.89), 7)
	-- Pliegues del plastico sobre la cabeza
	for _ = 1, 4 do
		wrap(head, "HeadCrease", Vector3.new(rng:NextNumber(0.6, 0.95), 0.06, rng:NextNumber(0.4, 0.7)),
			Vector3.new(rng:NextNumber(-0.35, 0.35), rng:NextNumber(8.3, 8.9), rng:NextNumber(-0.25, 0.2)), 40, true)
	end

	-- Asas de la bolsa: cuelgan a los lados como orejas
	for _, side in ipairs({-1, 1}) do
		local earName = if side < 0 then "EarL" else "EarR"
		local start = Vector3.new(side * 0.3, 8.95, -0.2)
		group(rig, earName, CFrame.new(start), head)
		local p = start
		for _, a in ipairs({0.7, 1.6, 2.5}) do
			local dir = Vector3.new(side * math.sin(a), math.cos(a), 0)
			local center = p + dir * 0.21
			local seg = newPart(model, "Handle", Vector3.new(0.12, 0.42, 0.05), shade(), {Material = Enum.Material.SmoothPlastic, Transparency = 0.12})
			add(rig, seg, earName, CFrame.new(center) * CFrame.Angles(0, 0, -side * a))
			p = p + dir * 0.42
		end
		table.insert(rig.Strips, {Group = rig.Groups[earName], Phase = rng:NextNumber(0, math.pi * 2), Amp = 0.12})
	end

	-- Puntas de bolsa sueltas que se mecen
	local flaps = {
		{"Hips", Vector3.new(0, 4.45, 0.36), 1.2},
		{"Hips", Vector3.new(-0.66, 4.2, 0.05), 1.0},
		{"Torso", Vector3.new(0.72, 6.3, 0.12), 0.9},
		{"ForeR", Vector3.new(1.16, 3.5, 0.05), 0.8},
		{"Head", Vector3.new(0.05, 7.62, 0.05), 1.1},
	}
	for i, f in ipairs(flaps) do
		local name = "Flap" .. i
		group(rig, name, CFrame.new(f[2]), f[1])
		local flap = newPart(model, "Flap", Vector3.new(rng:NextNumber(0.25, 0.4), f[3], 0.04), shade(), {Material = Enum.Material.SmoothPlastic, Transparency = rng:NextNumber(0.12, 0.28)})
		add(rig, flap, name, CFrame.new(f[2] - Vector3.new(0, f[3] / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0))
		table.insert(rig.Strips, {Group = rig.Groups[name], Phase = rng:NextNumber(0, math.pi * 2), Amp = rng:NextNumber(0.18, 0.35)})
	end

	model.WorldPivot = CFrame.new()
	return model, rig
end

---------------------------------------------------------------------
-- Modelo de Assets (si alguien puso uno realista en ReplicatedStorage.Assets.MrBag)
---------------------------------------------------------------------
local function buildFromAsset(asset)
	local model = asset:Clone()
	model.Name = "MrBag"
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
		elseif d:IsA("Humanoid") then
			d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end

	local _, size = model:GetBoundingBox()
	if size.Y > 0.1 then
		pcall(function()
			model:ScaleTo(model:GetScale() * (9 / size.Y))
		end)
	end
	local cf
	cf, size = model:GetBoundingBox()
	local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	if look.Magnitude < 0.01 then
		look = Vector3.new(0, 0, -1)
	end
	local bottom = cf.Position - Vector3.new(0, size.Y / 2, 0)
	local yaw = math.rad(tonumber(asset:GetAttribute("YawOffset")) or 0)
	local normalize = CFrame.Angles(0, yaw, 0) * CFrame.lookAt(bottom, bottom + look.Unit):Inverse()

	local rig = newRig(model)
	rig.Mode = "asset"
	rig.RestTilt = 0.1
	group(rig, "Body", CFrame.new())
	rig.Groups.Head = rig.Groups.Body
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			add(rig, d, "Body", normalize * d.CFrame)
		end
	end
	local h = size.Y
	addEye(rig, model, "Body", Vector3.new(0.12 * size.X, h * 0.9, -size.Z / 2 - 0.02), 8)
	model.WorldPivot = CFrame.new()
	return model, rig
end

---------------------------------------------------------------------
-- Avatar con esqueleto (R15) en Assets.MrBag: camina con animaciones reales
---------------------------------------------------------------------
local WALK_ANIM = "rbxassetid://507777826"
local IDLE_ANIM = "rbxassetid://507766666"
local BLOOD = Color3.fromRGB(88, 6, 6)
local AVATAR_HEIGHT = 8.6

local function decor(model, base, name, size, cf, color, props)
	local p = newPart(model, name, size, color, props)
	p.Anchored = false
	p.Massless = true
	p.CFrame = cf
	local w = Instance.new("WeldConstraint")
	w.Part0 = base
	w.Part1 = p
	w.Parent = p
	return p
end

local function buildFromAvatar(asset)
	local model = asset:Clone()
	model.Name = "MrBag"
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false

	local _, size = model:GetBoundingBox()
	if size.Y > 0.1 then
		pcall(function()
			model:ScaleTo(model:GetScale() * (AVATAR_HEIGHT / size.Y))
		end)
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = d ~= root
			d.Anchored = d == root
		end
	end

	local cf, sz = model:GetBoundingBox()
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if look.Magnitude < 0.01 then
		look = Vector3.new(0, 0, -1)
	end
	local yaw = math.rad(tonumber(asset:GetAttribute("YawOffset")) or 0)
	local feetPos = Vector3.new(root.Position.X, cf.Position.Y - sz.Y / 2, root.Position.Z)
	local feet = CFrame.lookAt(feetPos, feetPos + look.Unit) * CFrame.Angles(0, yaw, 0)
	local rot = feet.Rotation

	local rig = newRig(model)
	rig.Mode = "avatar"
	rig.Root = root
	rig.Humanoid = hum
	rig.FeetToRoot = feet:ToObjectSpace(root.CFrame)
	rig.FeetToPivot = feet:ToObjectSpace(model:GetPivot())

	-- La bolsa rota y la sangre (piezas soldadas a la cabeza y a las manos)
	local head = model:FindFirstChild("Head")
	if head then
		local hs = head.Size
		local hc = CFrame.new(head.Position) * rot
		local function at(x, y, z)
			return hc * CFrame.new(x * hs.X, y * hs.Y, z * hs.Z)
		end
		-- Restos de bolsa enrollados en el cuello y un jiron colgando por detras de la cabeza
		for i = 1, 7 do
			local a = (i / 7) * math.pi * 2
			decor(model, head, "BagNeck", Vector3.new(hs.X * 0.38, hs.Y * 0.22, 0.06), at(math.cos(a) * 0.42, -0.5, math.sin(a) * 0.42) * CFrame.Angles(0.25, -a + math.pi / 2, 0.15 * math.sin(i * 2.1)), BAG_LIGHT, {Transparency = 0.12})
		end
		decor(model, head, "BagFlap", Vector3.new(hs.X * 0.95, hs.Y * 0.7, 0.07), at(0.05, 0.22, 0.47) * CFrame.Angles(-0.35, 0, 0.12), BAG_LIGHT, {Transparency = 0.1})
		decor(model, head, "BagTop", Vector3.new(hs.X * 0.7, 0.08, hs.Z * 0.55), at(0.1, 0.5, 0.12) * CFrame.Angles(0.2, 0.3, 0.25), BAG_DARK, {Transparency = 0.15})
		decor(model, head, "BagHandle", Vector3.new(0.08, hs.Y * 0.55, 0.06), at(0.38, 0.42, 0.2) * CFrame.Angles(0, 0, -0.9), BAG_LIGHT, {Transparency = 0.2})
		-- Sangre en la boca y escurriendo por la barbilla
		local blood = {Material = Enum.Material.SmoothPlastic, Reflectance = 0.08}
		decor(model, head, "BloodMouth", Vector3.new(hs.X * 0.42, hs.Y * 0.07, 0.05), at(0, -0.3, -0.5), BLOOD, blood)
		for k, x in ipairs({-0.14, 0.02, 0.16}) do
			decor(model, head, "BloodDrip", Vector3.new(0.05, hs.Y * (0.18 + k * 0.06), 0.04), at(x, -0.42 - k * 0.03, -0.48), BLOOD, blood)
		end
		local glow = Instance.new("PointLight")
		glow.Range = 9
		glow.Brightness = 0.7
		glow.Color = Color3.fromRGB(255, 225, 200)
		glow.Parent = head
		rig.Glow = glow
		rig.Eye = feet:PointToObjectSpace((hc * CFrame.new(0, 0.12 * hs.Y, -0.5 * hs.Z)).Position)
	end
	for _, handName in ipairs({"LeftHand", "RightHand"}) do
		local hand = model:FindFirstChild(handName)
		if hand then
			local s = hand.Size
			decor(model, hand, "BloodHand", Vector3.new(s.X * 1.05, s.Y * 0.4, s.Z * 1.05), CFrame.new(hand.Position) * rot * CFrame.new(0, -s.Y * 0.35, 0), BLOOD, {Material = Enum.Material.SmoothPlastic, Transparency = 0.15})
		end
	end

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= root then
			table.insert(rig.Parts, {Part = d, BaseTransparency = d.Transparency})
		end
	end
	model.PrimaryPart = root
	return model, rig
end

local function poseAvatar(rig, root, state)
	local w = math.clamp(state.Walk or 0, 0, 1)
	local ag = state.Agitation or 0
	local t = state.Time or os.clock()
	local twitch = math.sin(t * 23) * 0.015 * ag
	local target = root * CFrame.Angles((state.Nod or 0) * 0.35 - 0.06, 0, (state.Tilt or 0) * 0.25 + twitch)
	if workspace and rig.Model:IsDescendantOf(workspace) then
		rig.Root.CFrame = target * rig.FeetToRoot
		if not rig.Tracks and rig.Humanoid then
			rig.Tracks = {}
			local animator = rig.Humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
			animator.Parent = rig.Humanoid
			for name, id in pairs({Walk = WALK_ANIM, Idle = IDLE_ANIM}) do
				local anim = Instance.new("Animation")
				anim.AnimationId = id
				local ok, track = pcall(function()
					return animator:LoadAnimation(anim)
				end)
				if ok and track then
					track.Looped = true
					track:Play(0.2, 0.01, 1)
					rig.Tracks[name] = track
				end
			end
		end
		local tracks = rig.Tracks or {}
		if tracks.Walk then
			tracks.Walk:AdjustWeight(math.max(0.01, w), 0.25)
			tracks.Walk:AdjustSpeed(0.55 + w * 0.45)
		end
		if tracks.Idle then
			tracks.Idle:AdjustWeight(math.max(0.01, 1 - w), 0.25)
			tracks.Idle:AdjustSpeed(0.4 + ag * 0.8)
		end
	else
		rig.Model:PivotTo(target * rig.FeetToPivot)
	end
	local lit = state.Lit == true
	if lit ~= rig.LastLit and rig.Glow then
		rig.LastLit = lit
		rig.Glow.Color = if lit then Color3.fromRGB(255, 70, 50) else Color3.fromRGB(255, 225, 200)
		rig.Glow.Brightness = if lit then 2 else 0.7
	end
end

-- seed: cada Mr. Bag de piezas sale un poco distinto
function MrBagModel.Build(seed)
	local asset = findAsset()
	if asset then
		local isAvatar = asset:FindFirstChildOfClass("Humanoid") ~= nil and asset:FindFirstChild("HumanoidRootPart") ~= nil
		local ok, model, rig = pcall(if isAvatar then buildFromAvatar else buildFromAsset, asset)
		if ok then
			return model, rig
		end
		warn("MrBag asset failed, using parts: " .. tostring(model))
	end
	return buildParts(seed)
end

---------------------------------------------------------------------
-- Animacion
---------------------------------------------------------------------
-- state: {Time, Agitation (0 a 1), Tilt y Nod (radianes), LookAt (Vector3 del mundo), Lit (bool), Walk (0 a 1)}
function MrBagModel.Pose(rig, root, state)
	state = state or {}
	if rig.Mode == "avatar" then
		poseAvatar(rig, root, state)
		return
	end
	local t = state.Time or os.clock()
	local ag = state.Agitation or 0
	local w = math.clamp(state.Walk or 0, 0, 1)
	local g = rig.Groups
	local phase = t * MrBagModel.StepRate
	local s = math.sin(phase)
	local jitter = math.sin(t * 23) * 0.02 * ag

	if rig.Mode == "asset" then
		local bob = math.abs(math.cos(phase)) * 0.15 * w + math.sin(t * 1.3) * 0.04
		local lean = -0.08 - ag * 0.04 + (state.Nod or 0) * 0.3
		local tilt = ((state.Tilt or 0) + rig.RestTilt) * 0.35 + s * 0.04 * w + jitter
		g.Body.Anim = CFrame.new(0, bob, 0) * CFrame.Angles(lean, math.sin(t * 0.7) * 0.05, tilt)
	else
		-- Caminado: zancadas largas, rodillas que se doblan, cadera que sube y baja
		g.LegL.Anim = CFrame.Angles(s * 0.55 * w, 0, 0)
		g.LegR.Anim = CFrame.Angles(-s * 0.55 * w, 0, 0)
		g.ShinL.Anim = CFrame.Angles(-math.max(0, math.sin(phase + 1.3)) * 0.85 * w, 0, 0)
		g.ShinR.Anim = CFrame.Angles(-math.max(0, math.sin(phase + 1.3 + math.pi)) * 0.85 * w, 0, 0)
		local bob = math.abs(math.cos(phase)) * 0.18 * w - 0.09 * w
		g.Hips.Anim = CFrame.new(0, bob, 0) * CFrame.Angles(0, s * 0.08 * w, s * 0.04 * w)
		-- Encorvado, con la respiracion que se nota mas cuando esta agitado
		g.Torso.Anim = CFrame.Angles(-0.2 - ag * 0.05 + math.sin(t * 1.1) * 0.02, -s * 0.1 * w, math.sin(t * 0.8) * 0.03 + s * 0.05 * w)
		-- Brazos colgando, se mecen un poco al revés de las piernas
		local swing = -s * 0.3 * w + math.sin(t * 1.3) * (0.04 + ag * 0.1)
		g.ArmL.Anim = CFrame.Angles(0.12 + swing, 0, -0.05 + math.sin(t * 0.9) * 0.03)
		g.ArmR.Anim = CFrame.Angles(0.12 - swing, 0, 0.05 + math.sin(t * 1.1 + 1) * 0.03)
		g.ForeL.Anim = CFrame.Angles(0.22 + ag * 0.2 + math.sin(t * 1.7) * 0.04, 0, 0)
		g.ForeR.Anim = CFrame.Angles(0.22 + ag * 0.2 + math.sin(t * 1.5 + 2) * 0.04, 0, 0)
		g.Head.Anim = CFrame.Angles((state.Nod or 0) - 0.05 + jitter, 0, (state.Tilt or 0) + rig.RestTilt + jitter)
	end
	for _, strip in ipairs(rig.Strips) do
		local amp = strip.Amp * (1 + ag + w)
		strip.Group.Anim = CFrame.Angles(math.sin(t * 2.1 + strip.Phase) * amp, 0, math.cos(t * 1.7 + strip.Phase) * amp * 0.6)
	end

	-- Mundo de cada articulacion (los padres van primero en Order)
	for _, grp in ipairs(rig.Order) do
		local base = if grp.Parent then grp.Parent.World * grp.Rel else root * grp.Joint
		grp.World = base * grp.Anim
	end

	-- El brillo del ojo sigue a lo que mira, sin salirse del agujero
	if rig.Iris then
		local dx, dy = 0, 0
		if state.LookAt then
			local rel = g.Head.World:PointToObjectSpace(state.LookAt)
			if rel.Magnitude > 0.01 then
				local dir = rel.Unit
				dx = math.clamp(dir.X, -1, 1) * 0.05
				dy = math.clamp(dir.Y, -1, 1) * 0.05
			end
		end
		rig.Iris.Local = CFrame.new(dx, dy, 0) * rig.Iris.Base
		rig.Pupil.Local = CFrame.new(dx * 1.15, dy * 1.15, 0) * rig.Pupil.Base
	end

	local breath = 1 + math.sin(t * (1.5 + ag * 2.5)) * 0.035 * (1 + ag)
	local parts, cfs = table.create(#rig.Parts), table.create(#rig.Parts)
	for i, e in ipairs(rig.Parts) do
		local l = e.Local
		if e.Breath then
			local p = l.Position
			l = CFrame.new(p.X * breath, p.Y, p.Z * breath) * l.Rotation
		end
		parts[i] = e.Part
		cfs[i] = e.Group.World * l
	end
	if workspace and rig.Model:IsDescendantOf(workspace) then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	else
		for i, p in ipairs(parts) do
			p.CFrame = cfs[i]
		end
	end
	-- Asi GetPivot() da su posicion real (la usan la atmosfera y las pruebas)
	rig.Model.WorldPivot = root

	local lit = state.Lit == true
	if lit ~= rig.LastLit and rig.Iris then
		rig.LastLit = lit
		rig.Iris.Part.Color = if lit then IRIS_LIT else IRIS_CALM
		rig.Glow.Color = if lit then Color3.fromRGB(255, 70, 50) else Color3.fromRGB(255, 240, 210)
	end
end

-- 0 = normal, 1 = invisible
function MrBagModel.SetFade(rig, alpha)
	for _, e in ipairs(rig.Parts) do
		e.Part.Transparency = e.BaseTransparency + (1 - e.BaseTransparency) * alpha
	end
	if rig.Glow then
		rig.Glow.Enabled = alpha < 0.95
	end
end

function MrBagModel.SetEyeGlow(rig, on)
	if rig.Glow then
		rig.Glow.Enabled = on
	end
	if rig.Iris then
		rig.Iris.Part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

return MrBagModel
