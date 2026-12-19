-- MrBagModel (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > MrBagModel
-- Arma a Mr. Bag con piezas (sirve en el servidor y en el cliente) y lo anima.
-- Alto y flaco, hecho de bolsas plasticas arrugadas, brazos de bolsas anudadas que casi tocan el piso,
-- tiras que cuelgan y una cabeza de bolsa amarrada con un solo ojo hundido que brilla.
-- El pivote queda en los pies (y = 0) y mira hacia -Z.

local MrBagModel = {}

local BAG_LIGHT = Color3.fromRGB(228, 226, 216)
local BAG_DARK = Color3.fromRGB(172, 170, 160)
local SOCKET = Color3.fromRGB(8, 6, 6)
local IRIS_CALM = Color3.fromRGB(236, 232, 200)
local IRIS_LIT = Color3.fromRGB(255, 60, 45)

local function newPart(model, name, size, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Fabric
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
	p.Parent = model
	return p
end

-- seed: cada Mr. Bag sale un poco distinto
function MrBagModel.Build(seed)
	local rng = Random.new(seed or 7)
	local model = Instance.new("Model")
	model.Name = "MrBag"

	local rig = {Model = model, Parts = {}, Groups = {}, Strips = {}, LastLit = nil}

	local function group(name, joint)
		rig.Groups[name] = {Joint = joint, Anim = CFrame.identity}
		return rig.Groups[name]
	end

	local function add(part, groupName, cf, breathes)
		local g = rig.Groups[groupName]
		part.CFrame = cf
		local entry = {Part = part, Group = g, Local = g.Joint:ToObjectSpace(cf), Breath = breathes == true, BaseTransparency = part.Transparency}
		table.insert(rig.Parts, entry)
		return entry
	end

	local function shade()
		return BAG_DARK:Lerp(BAG_LIGHT, rng:NextNumber(0.25, 1))
	end

	local function crumple(groupName, name, size, pos, maxAngle, translucent, breathes)
		local p = newPart(model, name, size, shade(), {
			Material = if translucent then Enum.Material.SmoothPlastic else Enum.Material.Fabric,
			Transparency = if translucent then rng:NextNumber(0.12, 0.32) else 0,
			Reflectance = if translucent then 0.04 else 0,
		})
		local a = math.rad(maxAngle)
		local cf = CFrame.new(pos) * CFrame.Angles(rng:NextNumber(-a, a), rng:NextNumber(-a, a), rng:NextNumber(-a, a))
		return add(p, groupName, cf, breathes)
	end

	-- Cuerpo: columna angosta de bolsas arrugadas
	group("Body", CFrame.new(0, 4.6, 0))
	for _ = 1, 18 do
		local y = rng:NextNumber(2.6, 6.5)
		crumple("Body", "Bag",
			Vector3.new(rng:NextNumber(0.8, 1.4), rng:NextNumber(0.7, 1.3), rng:NextNumber(0.55, 0.95)),
			Vector3.new(rng:NextNumber(-0.42, 0.42), y, rng:NextNumber(-0.28, 0.28)), 28, rng:NextNumber() < 0.35, true)
	end
	-- Plastico estirado sobre el pecho, se le marcan "costillas"
	for i = 1, 4 do
		crumple("Body", "Sheet", Vector3.new(1.5, 0.35, 0.06), Vector3.new(0, 4.3 + i * 0.45, -0.52), 10, true, true)
	end
	crumple("Body", "Shoulders", Vector3.new(2.9, 0.55, 0.85), Vector3.new(0, 6.6, 0), 5, false, true)
	local neck = crumple("Body", "NeckKnot", Vector3.new(0.75, 0.75, 0.75), Vector3.new(0, 7.0, 0), 40, false, false)
	neck.Part.Shape = Enum.PartType.Ball

	-- Cabeza: bolsa amarrada con un solo ojo hundido, un poco corrido a un lado
	group("Head", CFrame.new(0, 7.1, 0))
	crumple("Head", "HeadBag", Vector3.new(1.7, 1.9, 1.5), Vector3.new(0, 8.05, 0), 5, false)
	for _ = 1, 7 do
		crumple("Head", "HeadCrease",
			Vector3.new(rng:NextNumber(0.5, 1.0), rng:NextNumber(0.4, 0.9), rng:NextNumber(0.5, 0.9)),
			Vector3.new(rng:NextNumber(-0.6, 0.6), rng:NextNumber(7.4, 8.8), rng:NextNumber(-0.15, 0.6)), 32, rng:NextNumber() < 0.3)
	end
	crumple("Head", "TopKnot", Vector3.new(0.6, 0.5, 0.6), Vector3.new(0, 9.1, 0.05), 35, false)
	add(newPart(model, "HandleL", Vector3.new(0.2, 1.1, 0.16), shade(), {Material = Enum.Material.SmoothPlastic, Transparency = 0.18}),
		"Head", CFrame.new(-0.4, 9.4, 0) * CFrame.Angles(0, 0, math.rad(24)))
	add(newPart(model, "HandleR", Vector3.new(0.2, 1.0, 0.16), shade(), {Material = Enum.Material.SmoothPlastic, Transparency = 0.18}),
		"Head", CFrame.new(0.45, 9.35, 0) * CFrame.Angles(0, 0, math.rad(-31)))

	local eyeX, eyeY = 0.16, 8.15
	add(newPart(model, "EyeShadow", Vector3.new(0.12, 1.25, 1.25), Color3.fromRGB(90, 88, 80), {Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, CastShadow = false}),
		"Head", CFrame.new(eyeX, eyeY, -0.74) * CFrame.Angles(0, math.rad(90), 0))
	add(newPart(model, "EyeSocket", Vector3.new(0.3, 0.95, 0.95), SOCKET, {Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, CastShadow = false}),
		"Head", CFrame.new(eyeX, eyeY, -0.78) * CFrame.Angles(0, math.rad(90), 0))
	local iris = add(newPart(model, "Iris", Vector3.new(0.1, 0.44, 0.44), IRIS_CALM, {Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, CastShadow = false}),
		"Head", CFrame.new(eyeX, eyeY, -0.9) * CFrame.Angles(0, math.rad(90), 0))
	local pupil = add(newPart(model, "Pupil", Vector3.new(0.1, 0.15, 0.15), Color3.fromRGB(5, 5, 5), {Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, CastShadow = false}),
		"Head", CFrame.new(eyeX, eyeY, -0.95) * CFrame.Angles(0, math.rad(90), 0))
	iris.Base = iris.Local
	pupil.Base = pupil.Local
	rig.Iris = iris
	rig.Pupil = pupil
	local glow = Instance.new("PointLight")
	glow.Range = 10
	glow.Brightness = 1.4
	glow.Color = Color3.fromRGB(255, 240, 210)
	glow.Shadows = true
	glow.Parent = iris.Part
	rig.Glow = glow

	-- Brazos: bolsas anudadas que cuelgan casi hasta el piso
	for _, side in ipairs({"L", "R"}) do
		local sx = if side == "L" then -1 else 1
		local name = "Arm" .. side
		group(name, CFrame.new(1.45 * sx, 6.45, 0))
		local y = 6.15
		local x = 1.45 * sx
		for seg = 1, 5 do
			local len = rng:NextNumber(0.85, 1.0)
			x = x + sx * 0.04
			crumple(name, "ArmBag", Vector3.new(0.4, len, 0.4), Vector3.new(x, y - len / 2, 0), 12, rng:NextNumber() < 0.3)
			y = y - len
			local knot = crumple(name, "Knot", Vector3.new(0.5, 0.5, 0.5), Vector3.new(x, y, 0), 0, false)
			knot.Part.Shape = Enum.PartType.Ball
			y = y - 0.12
			if seg == 5 then
				for f = 1, 3 do
					local finger = newPart(model, "Finger", Vector3.new(0.09, rng:NextNumber(0.6, 0.95), 0.22), shade(), {Material = Enum.Material.SmoothPlastic, Transparency = 0.2})
					add(finger, name, CFrame.new(x + (f - 2) * 0.14, y - 0.5, (f - 2) * 0.1) * CFrame.Angles(0, 0, (f - 2) * 0.25))
				end
			end
		end
	end

	-- Tiras y asas que cuelgan debajo del cuerpo (flota, no tiene piernas)
	for i = 1, 8 do
		local len = rng:NextNumber(1.4, 2.5)
		local top = Vector3.new(rng:NextNumber(-0.6, 0.6), 2.8, rng:NextNumber(-0.35, 0.35))
		local gname = "Strip" .. i
		group(gname, CFrame.new(top))
		local strip = newPart(model, "Strip", Vector3.new(rng:NextNumber(0.2, 0.45), len, 0.05), shade(), {Material = Enum.Material.SmoothPlastic, Transparency = rng:NextNumber(0.1, 0.3)})
		add(strip, gname, CFrame.new(top - Vector3.new(0, len / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0))
		table.insert(rig.Strips, {Group = rig.Groups[gname], Phase = rng:NextNumber(0, math.pi * 2), Amp = rng:NextNumber(0.15, 0.35)})
	end

	model.WorldPivot = CFrame.new()
	return model, rig
end

-- Coloca y anima todas las piezas.
-- state: {Time, Agitation (0 a 1), Tilt y Nod (radianes), LookAt (Vector3 del mundo), Lit (bool)}
function MrBagModel.Pose(rig, root, state)
	state = state or {}
	local t = state.Time or os.clock()
	local ag = state.Agitation or 0
	local g = rig.Groups

	local breath = 1 + math.sin(t * (1.5 + ag * 2.5)) * 0.035 * (1 + ag)
	g.Head.Anim = CFrame.Angles(state.Nod or 0, 0, state.Tilt or 0)
	local swing = math.sin(t * 1.3) * (0.06 + ag * 0.14)
	g.ArmL.Anim = CFrame.Angles(swing, 0, -0.04 + math.sin(t * 0.9) * 0.03)
	g.ArmR.Anim = CFrame.Angles(-swing * 0.8, 0, 0.04 + math.sin(t * 1.1 + 1) * 0.03)
	for _, s in ipairs(rig.Strips) do
		s.Group.Anim = CFrame.Angles(math.sin(t * 2.1 + s.Phase) * s.Amp * (1 + ag), 0, math.cos(t * 1.7 + s.Phase) * s.Amp * 0.6)
	end

	-- El ojo sigue a lo que mira
	if rig.Iris then
		local dx, dy = 0, 0
		if state.LookAt then
			local head = root * g.Head.Joint * g.Head.Anim
			local rel = head:PointToObjectSpace(state.LookAt)
			if rel.Magnitude > 0.01 then
				local dir = rel.Unit
				dx = math.clamp(dir.X, -1, 1) * 0.14
				dy = math.clamp(dir.Y, -1, 1) * 0.14
			end
		end
		rig.Iris.Local = CFrame.new(dx, dy, 0) * rig.Iris.Base
		rig.Pupil.Local = CFrame.new(dx * 1.15, dy * 1.15, 0) * rig.Pupil.Base
	end

	local parts, cfs = table.create(#rig.Parts), table.create(#rig.Parts)
	for i, e in ipairs(rig.Parts) do
		local l = e.Local
		if e.Breath then
			local p = l.Position
			l = CFrame.new(p.X * breath, p.Y, p.Z * breath) * l.Rotation
		end
		parts[i] = e.Part
		cfs[i] = root * e.Group.Joint * e.Group.Anim * l
	end
	if rig.Model:IsDescendantOf(workspace) then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	else
		for i, p in ipairs(parts) do
			p.CFrame = cfs[i]
		end
	end
	-- Asi GetPivot() da su posicion real (la usan la atmosfera y las pruebas)
	rig.Model.WorldPivot = root

	local lit = state.Lit == true
	if lit ~= rig.LastLit then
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
