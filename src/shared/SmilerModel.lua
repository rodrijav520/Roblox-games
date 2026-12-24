-- SmilerModel (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > SmilerModel
-- Arma a Peekaboo Pete (kind "Smiler"): un hombre gris, altísimo y flaco, de cuello largo, hombros caídos, brazos que casi llegan al suelo,
-- ojos que brillan apenas y una sonrisa enorme de dientes que se ven en la oscuridad.
-- Si existe ReplicatedStorage.Assets.Smiler (un avatar R15 con Humanoid y HumanoidRootPart) se usa ese, con las
-- mismas animaciones y el mismo movimiento suave que Tall Tomas (ver AvatarRig), pero deformado: piel pálida casi gris,
-- brazos y manos más largos, cuello estirado, hombros caídos, ojos que brillan y tics de la cabeza.
-- Camina con las animaciones reales de AvatarRig (paquete Zombie, con la de siempre como respaldo) y se congela de verdad
-- cuando lo miran: ni desliza ni tiembla ni hace tics.
-- Si no, se arma con piezas (cilindros y elipsoides, no cajas).
-- El pivote queda en los pies (y = 0) y mira hacia -Z.
--
-- Ajustes opcionales como atributos del modelo Assets.Smiler (se leen al armarlo):
--   EyeX, EyeY, EyeZ: donde van los ojos que brillan, como fracción del tamaño de la cabeza (0.19, 0.10, 0.505)
--   GrinOverlay (bool): pone una sonrisa de dientes encima de la cara (por si la textura de la cara no la trae)
--   ArmStretch (numero, 1.45): cuanto se alargan los brazos
--
-- Build(preview): con preview = true (el primer plano del susto, en un ViewportFrame) no se deforman las articulaciones,
-- porque ahi no hay fisica y las piezas se quedarian donde estaban.

local AvatarRig = require(script.Parent:WaitForChild("AvatarRig"))
local CreatureRig = require(script.Parent:WaitForChild("CreatureRig"))

local SmilerModel = {}

local AVATAR_HEIGHT = 9.0
-- Paquete Vampire de Roblox: camina deslizandose, distinto de Tomas (que arrastra los pies)
local ANIMS = {
	Walk = "rbxassetid://1083473930", Run = "rbxassetid://1083462077",
	Idle = "rbxassetid://1083445855", Air = "rbxassetid://1083443587",
}
local SKIN = Color3.fromRGB(198, 200, 198)
local SKIN_DARK = Color3.fromRGB(150, 153, 152)
local SKIN_LIGHT = Color3.fromRGB(214, 216, 212)
local TINT = Color3.fromRGB(214, 218, 222)   -- para piezas con textura: apaga el color sin oscurecerlas de mas
local CLOTH = Color3.fromRGB(26, 26, 32)
local CLOTH_2 = Color3.fromRGB(40, 38, 44)
local HOLLOW = Color3.fromRGB(4, 4, 5)
local TEETH = Color3.fromRGB(232, 229, 212)
local EYE_GLOW = Color3.fromRGB(205, 228, 255)
local HAIR = Color3.fromRGB(18, 18, 20)

local TILT_REST = 0.34       -- cabeza ladeada en reposo (radianes)
local YAW_BASE = 1.1         -- hasta aqui gira la cabeza "normal" (AvatarRig)
local YAW_IMPOSSIBLE = 2.6   -- al congelarse puede girar hasta aqui (mas de 140 grados)
local EYE_LIGHT = 0.35

local R15_PARTS = {
	"Head", "UpperTorso", "LowerTorso",
	"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
}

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
	local mesh = nil
	for k, v in pairs(props or {}) do
		if k == "Mesh" then
			mesh = v
		else
			p[k] = v
		end
	end
	if mesh then
		-- Elipsoide: una malla esfera ajustada al tamano de la pieza (un Ball de Roblox no admite tamanos desiguales)
		local m = Instance.new("SpecialMesh")
		m.MeshType = mesh
		m.Parent = p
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
-- Cabeza: tics, temblor y el giro imposible al congelarse (los usan los dos modos)
---------------------------------------------------------------------
-- Angulos (sin recortar) hacia donde esta lookAt, vistos desde la cabeza. root = CFrame de los pies.
local function lookAngles(root, headY, lookAt)
	if not lookAt then
		return 0, 0, false
	end
	local rel = root:PointToObjectSpace(lookAt) - Vector3.new(0, headY, 0)
	local flat = math.sqrt(rel.X * rel.X + rel.Z * rel.Z)
	if flat <= 0.1 then
		return 0, 0, false
	end
	return math.atan2(-rel.X, -rel.Z), math.atan2(rel.Y, flat), true
end

-- Devuelve extras de cabeza (yaw, pitch, roll) que se suman a lo normal. Lleva su propio estado en rig.Head.
local function headExtras(rig, root, headY, state)
	local now = os.clock()
	local h = rig.HeadState
	if not h then
		h = {
			Last = now, NextTic = now + 1 + math.random() * 1.5, TicUntil = 0, TicYaw = 0, TicPitch = 0, TicRoll = 0,
			Yaw = 0, Roll = 0, Stare = false, Sign = if math.random() < 0.5 then -1 else 1, RestSign = if math.random() < 0.5 then -1 else 1,
		}
		rig.HeadState = h
	end
	local dt = math.clamp(now - h.Last, 0, 0.1)
	h.Last = now
	local frozen = state.Frozen == true
	local stare = frozen or state.Stare == true
	local moving = (state.Walk or 0) > 0.15 or (state.Speed or 0) > 0.5

	-- Al congelarse (o al quedarse mirando) la cabeza se clava en quien lo mira, aunque tenga que girar de mas
	local lookYaw, lookPitch, hasLook = lookAngles(root, headY, state.LookAt)
	local wantYaw, wantRoll = 0, nil
	if stare and hasLook then
		wantYaw = math.clamp(lookYaw, -YAW_IMPOSSIBLE, YAW_IMPOSSIBLE) - math.clamp(lookYaw, -YAW_BASE, YAW_BASE)
	end
	if stare and not h.Stare then
		h.Sign = if math.random() < 0.5 then -1 else 1
	end
	h.Stare = stare
	if stare then
		wantRoll = h.Sign * (0.5 + math.abs(wantYaw) * 0.12) - h.RestSign * TILT_REST
	end
	-- Se clava rapido pero sin saltos (un cuarto de segundo); suelta mas despacio
	local k = if stare then 1 - math.exp(-dt * 9) else 1 - math.exp(-dt * 4)
	h.Yaw = h.Yaw + (wantYaw - h.Yaw) * k
	h.Roll = h.Roll + ((wantRoll or 0) - h.Roll) * k

	-- Tics: un tiron corto de la cabeza cada tanto. Congelado (cuando lo miran) no hay ninguno: quieto del todo.
	if frozen then
		h.TicUntil = 0
		h.NextTic = math.max(h.NextTic, now + 1.2)
	elseif now >= h.NextTic then
		h.TicUntil = now + 0.1 + math.random() * 0.12
		h.TicYaw = (math.random() - 0.5) * 0.8
		h.TicPitch = (math.random() - 0.5) * 0.35
		h.TicRoll = (math.random() - 0.5) * 0.7
		h.NextTic = now + (if moving then 0.7 + math.random() * 1.4 else 1.4 + math.random() * 2.4)
	end
	local tic = now < h.TicUntil
	local yaw = h.Yaw + (if tic then h.TicYaw else 0)
	local pitch = if tic then h.TicPitch else 0
	local roll = h.RestSign * TILT_REST + h.Roll + (if tic then h.TicRoll else 0)

	-- Temblor leve (quieto del todo cuando lo estan mirando)
	if not frozen then
		local amp = 1 + (state.Shake or 0) * 2.5
		roll = roll + (math.noise(now * 13, 0.5) * 0.09 + math.sin(now * 0.7) * 0.05) * amp
		yaw = yaw + math.noise(now * 11, 7.3) * 0.05 * amp
		pitch = pitch + math.noise(now * 9, 3.1) * 0.04 * amp
	end
	return yaw, pitch, roll, lookYaw, lookPitch, hasLook
end

---------------------------------------------------------------------
-- Avatar R15 deformado
---------------------------------------------------------------------
local function weldTo(parent, part, c0)
	local w = Instance.new("Weld")
	w.Part0 = parent
	w.Part1 = part
	w.C0 = c0
	w.Parent = part
	part.CFrame = parent.CFrame * c0
	return w
end

local function attachedPart(model, name, size, color, props)
	local p = newPart(model, name, size, color, props)
	p.Anchored = false
	p.Massless = true
	p.CastShadow = false
	return p
end

local function tintBody(model)
	local colors = model:FindFirstChildOfClass("BodyColors")
	if colors then
		pcall(function()
			colors.HeadColor3 = SKIN
			colors.TorsoColor3 = SKIN
			colors.LeftArmColor3 = SKIN
			colors.RightArmColor3 = SKIN
			colors.LeftLegColor3 = SKIN
			colors.RightLegColor3 = SKIN
		end)
	end
	for _, name in ipairs(R15_PARTS) do
		local p = model:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			local textured = p:IsA("MeshPart") and p.TextureID ~= ""
			p.Color = if textured then TINT else SKIN
		end
	end
end

local function attr(asset, name, default)
	local v = asset and asset:GetAttribute(name)
	if type(v) == "number" then
		return v
	end
	return default
end

local function addEyes(model, rig, head, asset, preview)
	local hs = head.Size
	local ex = attr(asset, "EyeX", 0.19)
	local ey = attr(asset, "EyeY", 0.10)
	local ez = attr(asset, "EyeZ", 0.505)
	rig.EyeLights = {}
	for _, side in ipairs({-1, 1}) do
		local eye = attachedPart(model, "SmilerEye", Vector3.new(0.12 * hs.X, 0.085 * hs.Y, 0.05 * hs.Z), EYE_GLOW, {
			Material = Enum.Material.Neon, Transparency = 0.2, Mesh = Enum.MeshType.Sphere,
		})
		weldTo(head, eye, CFrame.new(side * ex * hs.X, ey * hs.Y, -ez * hs.Z))
		table.insert(rig.Parts, {Part = eye, BaseTransparency = 0.2, Eye = true})
		if side == 1 and not preview then
			-- Una luz tenue: se le ve la cara apenas, cuando el cuarto esta a oscuras
			local light = Instance.new("PointLight")
			light.Color = EYE_GLOW
			light.Range = 7
			light.Brightness = EYE_LIGHT
			light.Shadows = false
			light.Parent = eye
			table.insert(rig.EyeLights, {Light = light, Base = EYE_LIGHT})
		end
	end
end

-- Sonrisa de dientes encima de la cara (solo si el atributo GrinOverlay esta activo)
local function addGrin(model, rig, head)
	local hs = head.Size
	local n = 11
	for i = 1, n do
		local u = (i - 1) / (n - 1) * 2 - 1
		local x = u * 0.36 * hs.X
		local y = (-0.2 - (1 - u * u) * 0.14) * hs.Y
		local z = -(0.5 - u * u * 0.16) * hs.Z - 0.01
		local rot = CFrame.Angles(0, -math.asin(math.clamp(u * 0.7, -0.9, 0.9)), math.atan(u * 0.9))
		local base = CFrame.new(x, y, z) * rot
		local band = attachedPart(model, "GrinBand", Vector3.new(0.13 * hs.X, 0.16 * hs.Y, 0.03 * hs.Z), HOLLOW)
		weldTo(head, band, base)
		table.insert(rig.Parts, {Part = band, BaseTransparency = 0})
		if i > 1 and i < n then
			local up = attachedPart(model, "GrinTooth", Vector3.new(0.085 * hs.X, 0.1 * hs.Y, 0.03 * hs.Z), TEETH, {Material = Enum.Material.Neon})
			weldTo(head, up, base * CFrame.new(0, 0.07 * hs.Y, -0.015 * hs.Z))
			table.insert(rig.Parts, {Part = up, BaseTransparency = 0})
			if i > 2 and i < n - 1 then
				local lo = attachedPart(model, "GrinTooth", Vector3.new(0.07 * hs.X, 0.08 * hs.Y, 0.03 * hs.Z), TEETH, {Material = Enum.Material.Neon})
				weldTo(head, lo, base * CFrame.new(0, -0.06 * hs.Y, -0.015 * hs.Z))
				table.insert(rig.Parts, {Part = lo, BaseTransparency = 0})
			end
		end
	end
end

local function deform(model, rig, asset)
	local armK = attr(asset, "ArmStretch", 1.45)
	local function find(name)
		return model:FindFirstChild(name, true)
	end
	-- Brazos y manos largos
	for _, side in ipairs({"Left", "Right"}) do
		AvatarRig.Stretch(model, find(side .. "UpperArm"), armK)
		AvatarRig.Stretch(model, find(side .. "LowerArm"), armK * 1.05)
		AvatarRig.Stretch(model, find(side .. "Hand"), 1.45)
	end
	-- Hombros caidos y un poco abiertos, uno mas que el otro
	local drop = (rig.Scale or 1) * 0.14
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and (d.Name == "LeftShoulder" or d.Name == "RightShoulder") then
			local right = d.Name == "RightShoulder"
			pcall(function()
				d.C0 = CFrame.new(0, -drop * (if right then 1.25 else 0.8), 0) * d.C0 * CFrame.Angles(0, 0, if right then 0.14 else -0.07)
			end)
		end
	end
	-- Cuello estirado: se sube la cabeza y se rellena el hueco con un cuello gris
	local head = rig.HeadPart
	local neck = rig.Neck
	if head and neck and neck.Part0 and neck.Part1 == head then
		local rise = head.Size.Y * 0.32
		local c0 = neck.C0
		local d = head.Size.X * 0.22
		local length = rise + head.Size.Y * 0.45
		local filler = attachedPart(model, "SmilerNeck", Vector3.new(length, d, d), SKIN, {Shape = Enum.PartType.Cylinder})
		weldTo(neck.Part0, filler, CFrame.new(c0.Position + Vector3.new(0, rise * 0.5 + head.Size.Y * 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2))
		table.insert(rig.Parts, {Part = filler, BaseTransparency = 0})
		neck.C0 = c0 * CFrame.new(0, rise, 0)
		rig.HeadY = rig.HeadY + rise
		if rig.Eye then
			rig.Eye = rig.Eye + Vector3.new(0, rise, 0)
		end
	end
end

local function buildAvatar(asset, preview)
	local model, rig = AvatarRig.Build(asset, {Name = "TheSmiler", Height = AVATAR_HEIGHT, Anims = ANIMS})
	local ok, err = pcall(function()
		tintBody(model)
		if not preview then
			deform(model, rig, asset)
		end
		if rig.HeadPart then
			addEyes(model, rig, rig.HeadPart, asset, preview)
			if asset:GetAttribute("GrinOverlay") == true then
				addGrin(model, rig, rig.HeadPart)
			end
			if rig.Eye then
				rig.Mouth = rig.Eye - Vector3.new(0, 0.34 * rig.HeadPart.Size.Y, 0)
			end
		end
	end)
	if not ok then
		warn("Smiler deform failed (the plain avatar is used): " .. tostring(err))
	end
	rig.Preview = preview == true
	return model, rig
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
	local rig = {Model = model, Parts = {}, Groups = {}, Order = {}, Mode = "parts", EyeLights = {}}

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

	local function merge(base, extra)
		local t = table.clone(base)
		for k, v in pairs(extra or {}) do
			t[k] = v
		end
		return t
	end
	local function ell(name, size, color, pos, groupName, props, rot)
		local p = newPart(model, name, size, color, merge({Mesh = Enum.MeshType.Sphere}, props))
		return add(rig, p, groupName, CFrame.new(pos) * (rot or CFrame.new()))
	end
	local function box(name, size, color, pos, groupName, props, rot)
		return add(rig, newPart(model, name, size, color, props), groupName, CFrame.new(pos) * (rot or CFrame.new()))
	end
	local function boxCF(name, size, color, cf, groupName, props)
		return add(rig, newPart(model, name, size, color, props), groupName, cf)
	end
	-- Cilindro vertical (Roblox lo dibuja a lo largo de X: se gira)
	local function cyl(name, color, center, length, dia, groupName, tilt, props)
		local p = newPart(model, name, Vector3.new(length, dia, dia), color, merge({Shape = Enum.PartType.Cylinder}, props))
		return add(rig, p, groupName, CFrame.new(center) * (tilt or CFrame.new()) * CFrame.Angles(0, 0, math.pi / 2))
	end

	-- Piernas largas: pantalon oscuro roto en el tobillo y pies descalzos
	for _, side in ipairs({"L", "R"}) do
		local sx = if side == "L" then -1 else 1
		cyl("Thigh", CLOTH, Vector3.new(0.3 * sx, 3.5, 0), 2.1, 0.34, "Leg" .. side)
		ell("Knee", Vector3.new(0.3, 0.3, 0.3), CLOTH, Vector3.new(0.3 * sx, 2.4, 0), "Shin" .. side)
		cyl("Shin", CLOTH_2, Vector3.new(0.3 * sx, 1.65, 0), 1.55, 0.27, "Shin" .. side)
		cyl("Ankle", SKIN, Vector3.new(0.3 * sx, 0.45, 0), 0.55, 0.19, "Shin" .. side)
		box("Foot", Vector3.new(0.3, 0.14, 0.95), SKIN_DARK, Vector3.new(0.3 * sx, 0.08, -0.25), "Shin" .. side)
		ell("Heel", Vector3.new(0.3, 0.22, 0.32), SKIN_DARK, Vector3.new(0.3 * sx, 0.12, 0.14), "Shin" .. side)
	end

	-- Cadera y torso angosto: camisa oscura rota que deja ver el pecho y las costillas
	box("Pelvis", Vector3.new(0.95, 0.6, 0.46), CLOTH, Vector3.new(0, 4.7, 0), "Hips")
	box("Belt", Vector3.new(0.98, 0.1, 0.5), CLOTH_2, Vector3.new(0, 5.02, 0), "Hips")
	ell("Waist", Vector3.new(0.86, 1.3, 0.5), CLOTH, Vector3.new(0, 5.6, 0), "Torso")
	ell("Chest", Vector3.new(1.14, 1.75, 0.6), CLOTH, Vector3.new(0, 6.55, 0), "Torso")
	box("Sternum", Vector3.new(0.28, 1.3, 0.04), SKIN, Vector3.new(0, 6.4, -0.3), "Torso")
	for i = 0, 3 do
		box("Rib", Vector3.new(0.58, 0.045, 0.05), SKIN_DARK, Vector3.new(0, 6.85 - i * 0.28, -0.3), "Torso")
	end
	local tatters = {0.9, 1.35, 0.7, 1.1, 1.55, 0.8}
	for i, len in ipairs(tatters) do
		box("Tatter", Vector3.new(0.15, len, 0.04), CLOTH_2, Vector3.new(-0.4 + (i - 1) * 0.16, 5.15 - len / 2, if i % 2 == 0 then -0.2 else 0.2), "Torso", nil, CFrame.Angles(0, 0, (i - 3.5) * 0.025))
	end
	-- Cuello largo con los tendones marcados
	cyl("Neck", SKIN, Vector3.new(0, 7.7, 0), 0.95, 0.24, "Torso")
	for _, tx in ipairs({-0.07, 0.07}) do
		cyl("Tendon", SKIN_DARK, Vector3.new(tx, 7.7, -0.1), 0.7, 0.05, "Torso")
	end

	-- Brazos larguisimos que casi llegan a las rodillas, con dedos largos y torcidos
	for _, side in ipairs({"L", "R"}) do
		local sx = if side == "L" then -1 else 1
		local arm, fore = "Arm" .. side, "Fore" .. side
		ell("Shoulder", Vector3.new(0.5, 0.45, 0.5), CLOTH, Vector3.new(0.66 * sx, 7.28, 0), arm)
		cyl("Sleeve", CLOTH, Vector3.new(0.67 * sx, 6.85, 0), 0.95, 0.3, arm)
		cyl("UpperArm", SKIN, Vector3.new(0.69 * sx, 5.98, 0), 0.9, 0.2, arm)
		ell("Elbow", Vector3.new(0.24, 0.24, 0.24), SKIN_DARK, Vector3.new(0.7 * sx, 5.55, 0), fore)
		cyl("Forearm", SKIN, Vector3.new(0.72 * sx, 4.5, 0), 2.0, 0.17, fore)
		box("Palm", Vector3.new(0.26, 0.4, 0.1), SKIN, Vector3.new(0.72 * sx, 3.3, 0), fore)
		for f = 1, 4 do
			local fx = 0.72 * sx + (f - 2.5) * 0.065
			local curl = 0.12 + f * 0.04
			cyl("Finger", SKIN_DARK, Vector3.new(fx, 2.92, 0), 0.44, 0.045, fore, CFrame.Angles(curl * 0.5, 0, (f - 2.5) * 0.03))
			cyl("Finger", SKIN_DARK, Vector3.new(fx + (f - 2.5) * 0.012, 2.52, -0.06 - curl * 0.12), 0.4, 0.04, fore, CFrame.Angles(curl + 0.35, 0, (f - 2.5) * 0.05))
		end
		cyl("Thumb", SKIN_DARK, Vector3.new(0.72 * sx - sx * 0.18, 3.1, -0.03), 0.32, 0.05, fore, CFrame.Angles(0.15, 0, sx * 0.55))
	end

	-- Cabeza: craneo alargado, mandibula, pomulos y cuencas hundidas con los ojos que brillan
	local skull = ell("Head", Vector3.new(1.2, 1.6, 1.28), SKIN, Vector3.new(0, 8.42, 0.02), "Head")
	rig.HeadPart = skull.Part
	ell("Jaw", Vector3.new(0.88, 0.82, 0.95), SKIN, Vector3.new(0, 7.98, -0.08), "Head")
	box("Brow", Vector3.new(0.95, 0.1, 0.14), SKIN_DARK, Vector3.new(0, 8.72, -0.57), "Head")
	ell("Nose", Vector3.new(0.09, 0.22, 0.13), SKIN_DARK, Vector3.new(0, 8.3, -0.63), "Head")
	for _, ex in ipairs({-1, 1}) do
		ell("Cheekbone", Vector3.new(0.3, 0.26, 0.3), SKIN_LIGHT, Vector3.new(0.4 * ex, 8.22, -0.48), "Head")
		ell("CheekHollow", Vector3.new(0.22, 0.32, 0.1), HOLLOW, Vector3.new(0.37 * ex, 7.98, -0.55), "Head", {Transparency = 0.55})
		ell("Ear", Vector3.new(0.1, 0.3, 0.2), SKIN, Vector3.new(0.6 * ex, 8.4, 0.05), "Head")
		ell("EyeHollow", Vector3.new(0.34, 0.4, 0.22), HOLLOW, Vector3.new(0.27 * ex, 8.56, -0.5), "Head")
		local eye = ell("Eye", Vector3.new(0.1, 0.1, 0.06), EYE_GLOW, Vector3.new(0.27 * ex, 8.55, -0.62), "Head", {Material = Enum.Material.Neon, Transparency = 0.15, CastShadow = false})
		eye.Eye = true
		if ex == 1 then
			local light = Instance.new("PointLight")
			light.Color = EYE_GLOW
			light.Range = 7
			light.Brightness = EYE_LIGHT
			light.Shadows = false
			light.Parent = eye.Part
			table.insert(rig.EyeLights, {Light = light, Base = EYE_LIGHT})
		end
	end
	-- La sonrisa: de mejilla a mejilla, con dientes arriba y abajo que brillan en la oscuridad
	local segments = 11
	for i = 1, segments do
		local u = (i - 1) / (segments - 1) * 2 - 1       -- -1 a 1
		local x = u * 0.5
		local y = 8.08 - (1 - u * u) * 0.3               -- las puntas suben hasta las mejillas, el centro baja
		local face = math.clamp(x / 0.55, -0.9, 0.9)
		local z = -0.58 * math.sqrt(1 - face * face) - 0.01
		local rot = CFrame.Angles(0, -math.asin(face), math.atan(1.2 * u))
		local base = CFrame.new(x, y, z) * rot
		boxCF("Mouth", Vector3.new(0.15, 0.2, 0.05), HOLLOW, base, "Head")
		if i > 1 and i < segments then
			boxCF("Tooth", Vector3.new(0.085, 0.12, 0.04), TEETH, base * CFrame.new(0, 0.1, -0.025), "Head", {Material = Enum.Material.Neon, CastShadow = false})
			if i > 2 and i < segments - 1 then
				boxCF("Tooth", Vector3.new(0.07, 0.09, 0.04), TEETH, base * CFrame.new(0, -0.085, -0.025), "Head", {Material = Enum.Material.Neon, CastShadow = false})
			end
		end
	end
	-- Pliegues en las comisuras y el pelo lacio que le cae por los lados
	for _, ex in ipairs({-1, 1}) do
		box("Crease", Vector3.new(0.035, 0.3, 0.03), HOLLOW, Vector3.new(0.54 * ex, 8.12, -0.34), "Head", nil, CFrame.Angles(0, ex * 0.9, ex * 0.2))
	end
	for i = 1, 7 do
		local a = (i - 4) / 3
		local len = 1.3 + ((i * 37) % 7) / 7 * 0.8
		cyl("Hair", HAIR, Vector3.new(a * 0.52, 8.95 - len / 2, 0.2 + (1 - math.abs(a)) * 0.15), len, 0.035, "Head", CFrame.Angles(((i * 13) % 5 - 2) * 0.04, 0, a * 0.12))
	end
	return model, rig
end

---------------------------------------------------------------------
-- API
---------------------------------------------------------------------
function SmilerModel.Build(preview)
	local creature, creatureRig = CreatureRig.Build("Pete", {Name = "TheSmiler"})
	if creature then
		for _, e in ipairs(creatureRig.Parts) do
			e.Eye = e.Part.Name == "Glow"
		end
		creatureRig.Preview = preview == true
		return creature, creatureRig
	end
	local asset = findAsset()
	if asset then
		local ok, model, rig = pcall(buildAvatar, asset, preview)
		if ok then
			return model, rig
		end
		warn("Smiler asset failed, using parts: " .. tostring(model))
	end
	local model, rig = buildParts()
	rig.Eye = Vector3.new(0, 8.55, -0.6)
	rig.Mouth = Vector3.new(0, 7.95, -0.6)
	model.WorldPivot = CFrame.new()
	rig.Preview = preview == true
	return model, rig
end

-- Donde esta la cabeza ahora (para ver si alguien lo mira)
function SmilerModel.HeadPosition(rig)
	if rig.Mode == "creature" then
		-- En el servidor la criatura no se anima: su cabeza se calcula desde los pies
		return (rig.Root.CFrame * CFrame.new(0, rig.Eye.Y - CreatureRig.RootUp, rig.Eye.Z)).Position
	end
	if rig.HeadPart and rig.HeadPart.Parent then
		return rig.HeadPart.Position
	end
	return rig.Model:GetPivot().Position + Vector3.new(0, 8, 0)
end

-- state: {Time (fase del paso: el servicio la deja quieta cuando se congela), Walk (0 a 1), Speed, Frozen (bool),
--         LookAt (Vector3 del mundo), Tilt (radianes), Stare (bool: clava la cabeza en LookAt aunque no este congelado),
--         Lean (radianes), Agitation, Shake (0 a 1: mas temblor de cabeza) y las posturas de AvatarRig}
local PASS_KEYS = {"Time", "Walk", "Speed", "Frozen", "Air", "LookAt", "Nod", "Lit",
	"Cower", "Crouch", "Crawl", "Prone", "Reach", "StepL", "StepR"}

function SmilerModel.Pose(rig, root, state)
	state = state or {}
	if rig.Mode == "creature" then
		CreatureRig.Pose(rig, root, state)
		return
	end
	if rig.Mode == "avatar" then
		local st = rig.PoseState
		if not st then
			st = {}
			rig.PoseState = st
		end
		for _, key in ipairs(PASS_KEYS) do
			st[key] = state[key]
		end
		-- Encorvado, con el cuerpo apenas ladeado; los tics y el temblor van en el cuello
		st.Tilt = (state.Tilt or 0) * 0.5
		-- Al avanzar se echa hacia adelante; quieto, apenas encorvado
		st.Lean = (state.Lean or 0) + 0.16 + 0.2 * math.clamp(state.Walk or 0, 0, 1)
		st.Agitation = 0.25 + (state.Agitation or 0) * 0.5
		local yaw, pitch, roll = headExtras(rig, root, rig.HeadY or 7.6, state)
		st.Head = {pitch, yaw, roll}
		AvatarRig.Pose(rig, root, st)
		return
	end

	-- Piezas: la misma bajada de cuerpo que el avatar (agacharse, arrastrarse) y brazos que suben
	root = AvatarRig.Adjust(root, state, AVATAR_HEIGHT)
	local arms = math.max((state.Cower or 0) * 1.5, (state.Reach or 0) * 2.8, (state.Prone or 0) * 2.7, (state.Crawl or 0) * 1.3)
	local bend = math.max((state.Cower or 0) * 0.55, (state.Crouch or 0) * 0.45, (state.Crawl or 0) * 1.2)
	local legs = math.max((state.Crouch or 0) * 0.9, (state.Crawl or 0) * 1.3, (state.Cower or 0) * 0.5)
	local now = os.clock()
	local t = state.Time or now
	local w = math.clamp(state.Walk or 0, 0, 1)
	local frozen = state.Frozen == true
	local g = rig.Groups
	local ey, ep, er, lookYaw, lookPitch, hasLook = headExtras(rig, root, 8.2, state)

	-- Cabeza hacia quien lo mira (suave); al congelarse el giro imposible va en ey
	local wantYaw = if hasLook then math.clamp(lookYaw, -YAW_BASE, YAW_BASE) else 0
	local wantPitch = if hasLook then math.clamp(lookPitch, -0.5, 0.4) else 0
	if not frozen then
		local dt = math.clamp(now - (rig.LastLook or now), 0, 0.1)
		rig.LastLook = now
		local k = 1 - math.exp(-dt * 8)
		rig.LookYaw = (rig.LookYaw or 0) + (wantYaw - (rig.LookYaw or 0)) * k
		rig.LookPitch = (rig.LookPitch or 0) + (wantPitch - (rig.LookPitch or 0)) * k
	else
		rig.LastLook = now
	end
	local yaw, pitch = rig.LookYaw or 0, rig.LookPitch or 0

	-- Si esta congelado y nada cambio, no se vuelve a mover ninguna pieza (ahorra red)
	local sig = root.Position.X + root.Position.Y * 3 + root.Position.Z * 7 + root.LookVector.X * 11 + root.LookVector.Z * 13
		+ (yaw + ey) * 17 + (pitch + ep) * 19 + er * 23 + w * 29 + arms * 31 + bend * 37 + legs * 41 + root.LookVector.Y * 43
	if frozen and rig.LastSig == sig then
		return
	end
	rig.LastSig = sig

	-- Paso a tirones: la fase avanza irregular
	local phase = t * 4.4 + math.sin(t * 2.1) * 0.9 + math.sin(t * 5.3) * 0.25
	local s = math.sin(phase)
	local trem = if frozen then 0 else 1
	local function shiver(seed)
		return math.noise(now * 8, seed) * 0.05 * trem
	end
	g.LegL.Anim = CFrame.Angles(s * 0.42 * w + legs + (state.StepL or 0) * 1.6, 0, 0)
	g.LegR.Anim = CFrame.Angles(-s * 0.42 * w + legs + (state.StepR or 0) * 1.6, 0, 0)
	g.ShinL.Anim = CFrame.Angles(-math.max(0, math.sin(phase + 1.3)) * 0.7 * w - legs * 1.6 - (state.StepL or 0) * 1.2, 0, 0)
	g.ShinR.Anim = CFrame.Angles(-math.max(0, math.sin(phase + 1.3 + math.pi)) * 0.7 * w - legs * 1.6 - (state.StepR or 0) * 1.2, 0, 0)
	g.Hips.Anim = CFrame.new(0, math.abs(math.cos(phase)) * 0.1 * w - 0.05 * w, 0) * CFrame.Angles(0, s * 0.07 * w, shiver(1) * 0.4)
	-- Encorvado hacia adelante, un hombro mas caido que el otro
	g.Torso.Anim = CFrame.Angles(-0.24 - w * 0.08 - bend, -s * 0.07 * w, 0.05 + shiver(2) * 0.5)
	g.ArmL.Anim = CFrame.Angles(0.1 - s * 0.22 * w + shiver(3) + arms, 0, -0.1 + shiver(4))
	g.ArmR.Anim = CFrame.Angles(0.1 + s * 0.22 * w + shiver(5) + arms, 0, 0.17 + shiver(6))
	g.ForeL.Anim = CFrame.Angles(0.22 + shiver(7) + (state.Cower or 0) * 1.8, 0, 0.04)
	g.ForeR.Anim = CFrame.Angles(0.26 + shiver(8) + (state.Cower or 0) * 1.8, 0, -0.05)
	g.Head.Anim = CFrame.Angles(pitch + ep + 0.12, yaw + ey, er + (state.Tilt or 0) * 0.5)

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

-- 0 = normal, 1 = invisible. keepEyes (0 a 1, opcional): los ojos nunca se desvanecen mas que esto (se ven brillar en lo oscuro).
function SmilerModel.SetFade(rig, alpha, keepEyes)
	for _, e in ipairs(rig.Parts) do
		local a = alpha
		if e.Eye and keepEyes then
			a = math.min(alpha, keepEyes)
		end
		e.Part.Transparency = e.BaseTransparency + (1 - e.BaseTransparency) * a
	end
	local la = if keepEyes then math.min(alpha, keepEyes) else alpha
	for _, l in ipairs(rig.EyeLights or {}) do
		l.Light.Brightness = l.Base * math.clamp(1 - la * 1.4, 0, 1)
	end
end

return SmilerModel
