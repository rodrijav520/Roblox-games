-- Stage (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Stage
-- Actores de las cinematicas (UI/Intro y UI/Ending): los tres monstruos, los vecinos y objetos sueltos. Todo existe solo en
-- la pantalla de quien mira y se borra con Clear().
--
--   local stage = Stage.new(deps)                     deps: {CharacterBuilder, PortraitSource, Config}
--   stage:Monster("MrBag" | "Smiler" | "Listener")    -> actor:Pose(cf de los pies, estado), actor:Fade(0..1)
--   stage:Neighbor("MrFrank", "Copycat"?)             -> actor:Place(cf de los pies), actor:Head(yaw, pitch, roll) en grados
--   stage:Prop(instancia)                             la pone en el mundo y la borra con lo demas

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Stage = {}
Stage.__index = Stage

local MODELS = {MrBag = "MrBagModel", Smiler = "SmilerModel", Listener = "ListenerModel"}

function Stage.new(deps)
	return setmetatable({Deps = deps or {}, Things = {}}, Stage)
end

function Stage:Prop(inst)
	inst.Parent = workspace
	table.insert(self.Things, inst)
	return inst
end

function Stage:Clear()
	for _, thing in ipairs(self.Things) do
		thing:Destroy()
	end
	table.clear(self.Things)
end

---------------------------------------------------------------------
-- Monstruos
---------------------------------------------------------------------
function Stage:Monster(kind)
	local lib = require(ReplicatedStorage.Shared:WaitForChild(MODELS[kind]))
	local model, rig = lib.Build()
	model.Name = "CinematicActor"
	local actor = {Model = model}
	local shown = nil
	local solid = {} -- transparencia normal de cada pieza
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Light") then
			solid[d] = if d:IsA("Light") then (if d.Enabled then 1 else 0) else d.Transparency
		end
	end
	function actor:Pose(cf, state)
		local st = if state then table.clone(state) else {}
		st.Time = os.clock()
		lib.Pose(rig, cf, st)
		if not model.Parent then
			model.Parent = workspace
			lib.Pose(rig, cf, st) -- dentro del mundo se coloca de otra forma
		end
	end
	function actor:Fade(alpha)
		if shown ~= alpha then
			shown = alpha
			for d, base in pairs(solid) do
				if d:IsA("Light") then
					d.Enabled = base == 1 and alpha < 0.5
				else
					d.Transparency = base + (1 - base) * alpha
				end
			end
		end
	end
	table.insert(self.Things, model)
	return actor
end

---------------------------------------------------------------------
-- Vecinos: el retrato realista si el servidor ya lo dejo; si no, el de piezas
---------------------------------------------------------------------
function Stage:Neighbor(id, variant)
	local deps = self.Deps
	local model = deps.PortraitSource and deps.PortraitSource.GetPortrait(id, variant)
	if not model then
		model = deps.CharacterBuilder.Build(deps.Config.GetNeighbor(id), variant == "Copycat")
	end
	model.Name = "CinematicActor"
	local head, low = model:FindFirstChild("Head", true), math.huge
	local parts, headSet = {}, {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			parts[d] = true
			low = math.min(low, d.Position.Y - d.Size.Y / 2)
			if d == head or d:FindFirstAncestorOfClass("Accessory") then
				headSet[d] = true
			end
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	local base = CFrame.new(root.Position.X, low, root.Position.Z) * root.CFrame.Rotation
	local offset = {}
	for part in pairs(parts) do
		offset[part] = base:ToObjectSpace(part.CFrame)
	end
	local neck = if head then offset[head] * CFrame.new(0, -head.Size.Y * 0.45, 0) else CFrame.new(0, 4.5, 0)
	local actor = {Model = model, At = CFrame.new(), Turn = CFrame.new()}
	local function draw()
		local pivot = neck * actor.Turn * neck:Inverse()
		local list, cfs = {}, {}
		for part, off in pairs(offset) do
			table.insert(list, part)
			table.insert(cfs, actor.At * (if headSet[part] then pivot * off else off))
		end
		workspace:BulkMoveTo(list, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	function actor:Place(cf)
		self.At = cf
		draw()
		if not model.Parent then
			model.Parent = workspace
		end
	end
	function actor:Head(yaw, pitch, roll)
		self.Turn = CFrame.Angles(0, math.rad(yaw or 0), 0) * CFrame.Angles(math.rad(pitch or 0), 0, math.rad(roll or 0))
		draw()
	end
	table.insert(self.Things, model)
	return actor
end

-- 0 antes de a, 1 despues de b, suave en medio
function Stage.Ramp(t, a, b)
	local k = math.clamp((t - a) / (b - a), 0, 1)
	return k * k * (3 - 2 * k)
end

return Stage
