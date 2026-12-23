-- AvatarRig (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > AvatarRig
-- Lo que comparten los monstruos que son un avatar R15 guardado en ReplicatedStorage.Assets (Tall Tomas, Peekaboo Pete y Creaky Carla).
-- Build(asset, opts) clona y escala el avatar y devuelve (model, rig). Pose(rig, root, state) lo coloca y lo anima.
--
-- Movimiento suave: en el servidor el HumanoidRootPart va suelto (sin anclar, dueno de red = servidor) y lo guian
-- un AlignPosition y un AlignOrientation hacia la pose que pide el juego. Asi los clientes interpolan el avance y
-- no se ve a saltos como con una pieza anclada cuyo CFrame cambia cada frame. Si algo falla, vuelve al CFrame anclado.
-- Si el modelo no esta en el workspace (por ejemplo en el ViewportFrame del susto) solo se acomoda con PivotTo.
--
-- state (todo opcional): {Time, Agitation (0 a 1), Tilt y Nod (radianes), LookAt (Vector3 del mundo), Lit (bool),
--   Walk (0 a 1), Speed (studs por segundo, negativo = camina de espaldas), Lean (radianes hacia adelante),
--   Frozen (bool: congela la animacion donde esta), Head = {pitch, yaw, roll} extra para el cuello,
--   posturas de 0 a 1: Cower (se encoge y se cubre la cara), Crouch, Crawl (a cuatro patas), Prone (arrastrandose),
--   Reach (brazos por delante de la cabeza), StepL / StepR (pasa una pierna por encima de algo)}
--
-- Las posturas se suman a las articulaciones. En avatares con Motor6D se escribe el C0 en el servidor. En avatares con
-- AnimationConstraint (C0 no existe) se publica el giro en atributos "Joint_<nombre>" del modelo y MonsterClient lo
-- aplica en Transform, asi que esos modelos necesitan la etiqueta "Monster".

local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")

local AvatarRig = {}

-- Animaciones de Roblox (paquete Zombie: caminar arrastrado y brazos caidos). Si alguna no carga se usa la de siempre.
local ANIM = {
	Walk = "rbxassetid://616168032",
	Run = "rbxassetid://616163682",
	Idle = "rbxassetid://616158929",
	Air = "rbxassetid://616157476",   -- caida del paquete Zombie (para el salto por la ventana y la caida del ducto)
}
local ANIM_FALLBACK = {
	Walk = "rbxassetid://507777826",
	Run = "rbxassetid://507767714",
	Idle = "rbxassetid://507766666",
	Air = "rbxassetid://507767968",
}
local LOAD_WAIT = 3        -- segundos que se espera a que una animacion cargue antes de cambiarla por la de siempre
-- Velocidades (studs por segundo SIN escalar el modelo) a las que cada ciclo se ve sin patinar. Se pueden ajustar sin tocar
-- el codigo con los atributos WalkNominal y RunNominal del modelo guardado en Assets.
local WALK_NOMINAL = 8.5
local RUN_NOMINAL = 14
local RUN_FROM = 6.5   -- desde aqui empieza a mezclar el correr
local RUN_FULL = 8.5   -- desde aqui es todo correr
local FADE = 0.25      -- fundido entre animaciones (0.2 a 0.3 s)
local SLOUCH = 0.12    -- encorvamiento en reposo (radianes)
local FAR_TELEPORT = 6 -- si la pose pedida queda mas lejos que esto, se salta de golpe (colocacion inicial)

local JOINTS = {
	"Neck", "Waist", "LeftShoulder", "RightShoulder", "LeftElbow", "RightElbow",
	"LeftHip", "RightHip", "LeftKnee", "RightKnee",
}
local CRAWL_PITCH = 1.2 -- cuanto se inclina el cuerpo al gatear (radianes)
local POSE_KEYS = {"Cower", "Crouch", "Crawl", "Prone", "Reach", "StepL", "StepR"}
-- Giros {x, y, z} de cada articulacion en cada postura. En R15, x positivo lleva brazos y muslos hacia adelante.
local POSES = {
	Cower = {
		Waist = {-0.55, 0, 0}, Neck = {-0.45, 0, 0},
		LeftShoulder = {1.45, 0, 0.45}, RightShoulder = {1.45, 0, -0.45}, LeftElbow = {2.1, 0, 0}, RightElbow = {2.1, 0, 0},
		LeftHip = {0.5, 0, 0}, RightHip = {0.5, 0, 0}, LeftKnee = {-0.95, 0, 0}, RightKnee = {-0.95, 0, 0},
	},
	Crouch = {
		Waist = {-0.45, 0, 0}, Neck = {0.35, 0, 0},
		LeftShoulder = {0.4, 0, 0}, RightShoulder = {0.4, 0, 0}, LeftElbow = {0.3, 0, 0}, RightElbow = {0.3, 0, 0},
		LeftHip = {0.95, 0, 0}, RightHip = {0.95, 0, 0}, LeftKnee = {-1.7, 0, 0}, RightKnee = {-1.7, 0, 0},
	},
	-- A cuatro patas: Adjust inclina el cuerpo CRAWL_PITCH hacia adelante; aqui brazos y muslos vuelven a la vertical
	Crawl = {
		Waist = {0.12, 0, 0}, Neck = {0.95, 0, 0},
		LeftShoulder = {1.2, 0, -0.16}, RightShoulder = {1.2, 0, 0.16}, LeftElbow = {0.15, 0, 0}, RightElbow = {0.15, 0, 0},
		LeftHip = {1.6, 0, -0.14}, RightHip = {1.6, 0, 0.14}, LeftKnee = {-1.2, 0, 0}, RightKnee = {-1.2, 0, 0},
	},
	Prone = {
		Waist = {0.1, 0, 0}, Neck = {1.25, 0, 0},
		LeftShoulder = {2.75, 0, -0.1}, RightShoulder = {2.75, 0, 0.1}, LeftElbow = {0.3, 0, 0}, RightElbow = {0.3, 0, 0},
		LeftKnee = {-0.25, 0, 0}, RightKnee = {-0.25, 0, 0},
	},
	Reach = {
		LeftShoulder = {2.9, 0, -0.12}, RightShoulder = {2.9, 0, 0.12}, LeftElbow = {0.2, 0, 0}, RightElbow = {0.2, 0, 0},
	},
	StepL = {LeftHip = {1.7, 0, 0}, LeftKnee = {-1.3, 0, 0}},
	StepR = {RightHip = {1.7, 0, 0}, RightKnee = {-1.3, 0, 0}},
}

-- Cuanto pesa de verdad cada postura (arrastrarse tapa gatear, gatear tapa agacharse)
local function weights(s)
	local function v(k)
		return math.clamp(s[k] or 0, 0, 1)
	end
	local prone, crawl = v("Prone"), v("Crawl")
	return {
		Prone = prone,
		Crawl = crawl * (1 - prone),
		Crouch = v("Crouch") * (1 - crawl) * (1 - prone),
		Cower = v("Cower"),
		Reach = v("Reach") * (1 - prone),
		StepL = v("StepL"),
		StepR = v("StepR"),
	}
end

-- Baja o acuesta el CFrame de los pies segun la postura (lo usan los avatares y los modelos de piezas)
function AvatarRig.Adjust(root, state, height)
	local w = weights(state)
	local y = (w.Prone * 0.165 - w.Cower * 0.09 - w.Crouch * 0.19 + w.Crawl * 0.15) * height
	if y == 0 and w.Prone == 0 and w.Crawl == 0 then
		return root
	end
	-- Al gatear el giro es desde los pies: se corre hacia atras para que el cuerpo quede sobre el punto pedido
	return root * CFrame.new(0, y, w.Crawl * 0.54 * height) * CFrame.Angles(-w.Prone * math.pi / 2 - w.Crawl * CRAWL_PITCH, 0, 0)
end

-- Alarga una pieza en Y y mueve las articulaciones que cuelgan de ella para que sigan en las puntas. Solo con Motor6D:
-- en un avatar con AnimationConstraint no se toca nada (moveria las piezas sin las articulaciones).
function AvatarRig.Stretch(model, part, k)
	if not part or not part:IsA("BasePart") or k == 1 then
		return
	end
	local motors = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and (d.Part0 == part or d.Part1 == part) then
			table.insert(motors, d)
		end
	end
	if #motors == 0 then
		return
	end
	local function scaleY(cf)
		local p = cf.Position
		return CFrame.new(p.X, p.Y * k, p.Z) * cf.Rotation
	end
	local s = part.Size
	part.Size = Vector3.new(s.X, s.Y * k, s.Z)
	for _, d in ipairs(motors) do
		if d.Part0 == part then
			d.C0 = scaleY(d.C0)
		end
		if d.Part1 == part then
			d.C1 = scaleY(d.C1)
		end
	end
end

-- Un Humanoid vuelve a encender el choque del torso y la cabeza aunque CanCollide sea false: el monstruo quedaba atorado
-- bajo el piso al salir de un estante y, de pie, flotaba. Con su propio grupo no choca con nada.
local GROUP = "Monsters"
local groupReady = false
local function ensureGroup()
	if groupReady or not RunService:IsServer() then
		return groupReady
	end
	if not PhysicsService:IsCollisionGroupRegistered(GROUP) then
		PhysicsService:RegisterCollisionGroup(GROUP)
	end
	for _, info in ipairs(PhysicsService:GetRegisteredCollisionGroups()) do
		PhysicsService:CollisionGroupSetCollidable(GROUP, info.name, false)
	end
	groupReady = true
	return true
end

function AvatarRig.Build(asset, opts)
	opts = opts or {}
	local model = asset:Clone()
	model.Name = opts.Name or asset.Name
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
	-- Los monstruos nunca trepan (ni estantes ni nada)
	pcall(function()
		hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	end)

	local height = opts.Height or 8.6
	local _, size = model:GetBoundingBox()
	if size.Y > 0.1 then
		pcall(function()
			model:ScaleTo(model:GetScale() * (height / size.Y))
		end)
	end
	local grouped = ensureGroup()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if grouped then
				d.CollisionGroup = GROUP
			end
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

	local scale = 1
	pcall(function()
		scale = model:GetScale()
	end)

	local rig = {
		Model = model,
		Parts = {},
		Groups = {},
		Order = {},
		Strips = {},
		LastLit = nil,
		RestTilt = 0.16,
		Mode = "avatar",
		Root = root,
		Humanoid = hum,
		Scale = math.max(0.2, scale),
		FeetToRoot = feet:ToObjectSpace(root.CFrame),
		FeetToPivot = feet:ToObjectSpace(model:GetPivot()),
		Glow = nil,
		LitColor = opts.LitColor or Color3.fromRGB(255, 70, 50),
		CalmColor = opts.CalmColor or Color3.fromRGB(255, 225, 200),
		TW = {},
		TS = {},
		WalkNominal = tonumber(asset:GetAttribute("WalkNominal")) or opts.WalkNominal or WALK_NOMINAL,
		RunNominal = tonumber(asset:GetAttribute("RunNominal")) or opts.RunNominal or RUN_NOMINAL,
		IdleSpeed = opts.IdleSpeed or 0.4,
		Anims = opts.Anims or ANIM,
		Yaw = 0,
		Pitch = 0,
		Roll = 0,
		WaistAngle = -SLOUCH,
		HeadY = 7.6,
		Height = height,
		Joints = {},
		P = {},
		LastT = nil,
	}

	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		local hs = head.Size
		local hc = CFrame.new(head.Position) * rot
		rig.HeadPart = head
		rig.HeadY = feet:PointToObjectSpace(head.Position).Y
		if opts.Glow then
			local glow = Instance.new("PointLight")
			glow.Range = opts.Glow.Range or 9
			glow.Brightness = opts.Glow.Brightness or 0.7
			glow.Color = rig.CalmColor
			glow.Parent = head
			rig.Glow = glow
			rig.CalmBrightness = glow.Brightness
			rig.LitBrightness = opts.Glow.LitBrightness or 2
		end
		rig.Eye = feet:PointToObjectSpace((hc * CFrame.new(0, 0.12 * hs.Y, -0.5 * hs.Z)).Position)
	end
	for _, d in ipairs(model:GetDescendants()) do
		local motor = d:IsA("Motor6D")
		if (motor or d:IsA("AnimationConstraint")) and table.find(JOINTS, d.Name) and not rig.Joints[d.Name] then
			-- El C0 base se lee al escribir la primera vez (despues de que el modelo deforme el avatar)
			rig.Joints[d.Name] = {Joint = d, Motor = motor}
		end
		if d:IsA("BasePart") and d ~= root then
			table.insert(rig.Parts, {Part = d, BaseTransparency = d.Transparency})
		end
	end
	local shoulder = rig.Joints.LeftShoulder
	rig.ClientGait = shoulder ~= nil and not shoulder.Motor
	local neck = rig.Joints.Neck
	rig.Neck = if neck and neck.Motor then neck.Joint else nil
	if not neck or not rig.Joints.Waist then
		warn("AvatarRig: " .. asset.Name .. " no tiene las articulaciones R15 esperadas (Neck, Waist)")
	end
	model.PrimaryPart = root
	return model, rig
end

---------------------------------------------------------------------
-- Fisica suave (solo en el workspace)
---------------------------------------------------------------------
local function setupPhysics(rig)
	local ok = pcall(function()
		local root = rig.Root
		root.Anchored = false
		local att = Instance.new("Attachment")
		att.Name = "GoalAttachment"
		att.Parent = root
		local ap = Instance.new("AlignPosition")
		ap.Mode = Enum.PositionAlignmentMode.OneAttachment
		ap.Attachment0 = att
		ap.ApplyAtCenterOfMass = true
		ap.RigidityEnabled = false
		ap.MaxForce = math.huge
		ap.MaxVelocity = math.huge
		ap.Responsiveness = 60
		ap.Position = root.Position
		ap.Parent = root
		local ao = Instance.new("AlignOrientation")
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.Attachment0 = att
		ao.RigidityEnabled = false
		ao.MaxTorque = math.huge
		ao.MaxAngularVelocity = math.huge
		ao.Responsiveness = 45
		ao.CFrame = root.CFrame
		ao.Parent = root
		rig.AlignPos, rig.AlignOri = ap, ao
		-- Que el Humanoid no intente caminar ni mantenerse parado: lo mueve el servidor
		rig.Humanoid.PlatformStand = true
		rig.Humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
		pcall(function()
			rig.Humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		end)
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
	end)
	if not ok then
		-- Vuelve al modo anclado de siempre
		pcall(function()
			rig.Root.Anchored = true
			if rig.AlignPos then
				rig.AlignPos:Destroy()
			end
			if rig.AlignOri then
				rig.AlignOri:Destroy()
			end
		end)
		rig.AlignPos, rig.AlignOri = nil, nil
	end
	return ok
end

local function placeRoot(rig, goal, frozen)
	local root = rig.Root
	if rig.Smooth == nil then
		-- Primera vez en el workspace: se coloca anclado y recien despues se suelta
		root.CFrame = goal
		rig.Smooth = setupPhysics(rig)
		return
	end
	if not rig.Smooth then
		root.CFrame = goal
		return
	end
	if (goal.Position - root.Position).Magnitude > FAR_TELEPORT then
		root.CFrame = goal
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	if frozen then
		-- Congelado de verdad: se queda exactamente donde esta (sin deslizar ni temblar) hasta que lo suelten.
		-- Si lo piden en otro lugar (cambio de escena) se coloca ahi.
		local held = rig.FrozenPos
		if held and (goal.Position - held).Magnitude > 1 then
			held = nil
		end
		if not held then
			if (goal.Position - root.Position).Magnitude > 1 then
				root.CFrame = goal
				held = goal.Position
			else
				held = root.Position
			end
			rig.FrozenPos = held
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
		rig.AlignPos.Position = held
		rig.AlignOri.CFrame = goal.Rotation
		return
	end
	rig.FrozenPos = nil
	rig.AlignPos.Position = goal.Position
	rig.AlignOri.CFrame = goal.Rotation
end

---------------------------------------------------------------------
-- Animaciones R15 sincronizadas con la velocidad
---------------------------------------------------------------------
local function loadTrack(rig, name, id)
	local animator = rig.Animator
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	if ok and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Movement
		track:Play(FADE, 0.01, 1)
		rig.Tracks[name] = track
		rig.TW[name], rig.TS[name] = nil, nil
		return track
	end
	return nil
end

local function ensureTracks(rig)
	if rig.Tracks then
		return rig.Tracks
	end
	rig.Tracks = {}
	local hum = rig.Humanoid
	if not hum then
		return rig.Tracks
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	rig.Animator = animator
	for name, id in pairs(rig.Anims) do
		local track = loadTrack(rig, name, id)
		if track then
			-- Si no carga (id malo o sin permiso) se cambia por la animacion de siempre en cuanto se nota
			task.delay(LOAD_WAIT, function()
				if rig.Tracks and rig.Tracks[name] == track and track.Length <= 0 and ANIM_FALLBACK[name] and rig.Model.Parent then
					pcall(function()
						track:Stop(0)
						track:Destroy()
					end)
					rig.Tracks[name] = nil
					loadTrack(rig, name, ANIM_FALLBACK[name])
				end
			end)
		elseif ANIM_FALLBACK[name] then
			loadTrack(rig, name, ANIM_FALLBACK[name])
		end
	end
	return rig.Tracks
end

local function setTrack(rig, name, weight, speed)
	local track = rig.Tracks[name]
	if not track then
		return
	end
	local lastW = rig.TW[name]
	if lastW == nil or math.abs(weight - lastW) > 0.04 or (weight <= 0.011) ~= (lastW <= 0.011) then
		rig.TW[name] = weight
		track:AdjustWeight(weight, FADE)
	end
	local lastS = rig.TS[name]
	if lastS == nil or math.abs(speed - lastS) > 0.03 then
		rig.TS[name] = speed
		track:AdjustSpeed(speed)
	end
end

local function driveAnimations(rig, state)
	ensureTracks(rig)
	local ag = state.Agitation or 0
	local speed = state.Speed
	if speed == nil then
		speed = math.clamp(state.Walk or 0, 0, 1) * 9
	end
	local sign = if speed < 0 then -1 else 1
	local n = math.abs(speed) / rig.Scale -- velocidad sin escalar
	local frozen = state.Frozen == true
	-- En el aire (salto por la ventana, caida del ducto) solo cuenta la animacion de caida
	local air = math.clamp(state.Air or 0, 0, 1)
	local moving = math.clamp(n / 1.5, 0, 1) * (1 - air)
	local runW = moving * math.clamp((n - RUN_FROM) / (RUN_FULL - RUN_FROM), 0, 1)
	local walkW = moving - runW
	-- Con una postura encima (encogido, gateando...) la animacion pesa menos para que la postura se lea
	local w = weights(rig.P)
	local keep = 1 - math.max(w.Prone * 0.9, w.Crawl * 0.92, w.Reach * 0.8, w.Cower * 0.6, w.Crouch * 0.4)
	setTrack(rig, "Walk", math.max(0.01, walkW * keep), if frozen then 0 else sign * math.clamp(n / rig.WalkNominal, 0.35, 1.8))
	setTrack(rig, "Run", math.max(0.01, runW * keep), if frozen then 0 else sign * math.clamp(n / rig.RunNominal, 0.5, 1.6))
	setTrack(rig, "Idle", math.max(0.01, (1 - moving) * (1 - air) * keep), if frozen then 0 else rig.IdleSpeed + ag * 0.8)
	setTrack(rig, "Air", math.max(0.01, air), if frozen then 0 else 1)
end

---------------------------------------------------------------------
-- Detalles procedurales: respiracion, encorvamiento, cabeza que sigue y posturas
---------------------------------------------------------------------
local function writeJoint(rig, name, x, y, z)
	local j = rig.Joints[name]
	if not j then
		return
	end
	local last = j.Last
	if last then
		if math.abs(last[1] - x) + math.abs(last[2] - y) + math.abs(last[3] - z) <= 0.004 then
			return
		end
	elseif math.abs(x) + math.abs(y) + math.abs(z) <= 0.004 then
		return -- nunca se movio: no se toca
	end
	j.Last = {x, y, z}
	local offset = CFrame.Angles(x, y, z)
	if j.Motor then
		j.Base = j.Base or j.Joint.C0
		j.Joint.C0 = j.Base * offset
	else
		rig.Model:SetAttribute("Joint_" .. name, offset)
	end
end

local function procedural(rig, root, state, t, dt)
	local ag = state.Agitation or 0
	local breathe = math.sin(t * (1.3 + ag * 2.2)) * (0.012 + ag * 0.02)
	local waistGoal = -(SLOUCH + (state.Lean or 0) * 0.8) + breathe
	rig.WaistAngle = rig.WaistAngle + (waistGoal - rig.WaistAngle) * math.min(1, dt * 8)

	local yawGoal, pitchGoal = math.sin(t * 0.6) * 0.04, 0
	if state.LookAt then
		local rel = root:PointToObjectSpace(state.LookAt) - Vector3.new(0, rig.HeadY, 0)
		local flat = math.sqrt(rel.X * rel.X + rel.Z * rel.Z)
		if flat > 0.1 then
			yawGoal = math.clamp(math.atan2(-rel.X, -rel.Z), -1.1, 1.1)
			pitchGoal = math.clamp(math.atan2(rel.Y, flat), -0.6, 0.45)
		end
	end
	local rollGoal = (state.Tilt or 0) * 0.7
	local k = math.min(1, dt * 5.5)
	rig.Yaw = rig.Yaw + (yawGoal - rig.Yaw) * k
	rig.Pitch = rig.Pitch + (pitchGoal - rig.Pitch) * k
	rig.Roll = rig.Roll + (rollGoal - rig.Roll) * k

	local pk = math.min(1, dt * 12)
	for _, key in ipairs(POSE_KEYS) do
		local goal = math.clamp(state[key] or 0, 0, 1)
		local cur = rig.P[key] or goal -- la primera vez, sin transicion
		cur = cur + (goal - cur) * pk
		rig.P[key] = if math.abs(cur - goal) < 0.01 then goal else cur
	end
end

local function publishGait(rig, name, weight)
	local value = math.floor(weight * 20 + 0.5) / 20
	if rig[name] ~= value then
		rig[name] = value
		rig.Model:SetAttribute(name, value)
	end
end

local function applyJoints(rig, state, t)
	local w = weights(rig.P)
	-- Al gatear o arrastrarse brazos y piernas se turnan. Con AnimationConstraint lo anima cada cliente (MonsterClient)
	local gait = 0
	if rig.ClientGait then
		publishGait(rig, "GaitCrawl", w.Crawl)
		publishGait(rig, "GaitProne", w.Prone)
	elseif math.abs(state.Speed or 0) > 0.5 then
		gait = math.sin(t * 7) * 0.35 * math.max(w.Crawl, w.Prone)
	end
	local extra = state.Head
	for _, name in ipairs(JOINTS) do
		local x, y, z = 0, 0, 0
		for key, pose in pairs(POSES) do
			local a = pose[name]
			local weight = w[key]
			if a and weight > 0 then
				x, y, z = x + a[1] * weight, y + a[2] * weight, z + a[3] * weight
			end
		end
		if name == "Waist" then
			x = x + rig.WaistAngle * (1 - math.clamp(w.Prone + w.Crawl, 0, 1))
		elseif name == "Neck" then
			x = x + rig.Pitch + (state.Nod or 0) * 0.3 + (if extra then extra[1] else 0)
			y = y + rig.Yaw + (if extra then extra[2] else 0)
			z = z + rig.Roll + (if extra then extra[3] else 0)
		elseif name == "LeftShoulder" then
			x = x + gait
		elseif name == "RightShoulder" then
			x = x - gait
		end
		writeJoint(rig, name, x, y, z)
	end
end

function AvatarRig.Pose(rig, root, state)
	local t = state.Time or os.clock()
	local dt = if rig.LastT then math.clamp(t - rig.LastT, 0, 0.1) else 0.03
	rig.LastT = t
	local ag = state.Agitation or 0
	local twitch = math.sin(t * 23) * 0.015 * ag

	local frozen = state.Frozen == true
	if not frozen then
		procedural(rig, root, state, t, dt)
	end
	-- Congelado tambien se escribe: la cabeza puede seguir girando hacia quien mira (state.Head)
	applyJoints(rig, state, t)

	-- Acostado o a cuatro patas no se encorva: el pecho se metia en el piso
	local upright = 1 - math.clamp((rig.P.Prone or 0) + (rig.P.Crawl or 0), 0, 1)
	local target = AvatarRig.Adjust(root, rig.P, rig.Height)
		* CFrame.Angles((state.Nod or 0) * 0.15 - (0.05 + (state.Lean or 0) * 0.45) * upright, 0, (state.Tilt or 0) * 0.25 * upright + twitch)

	if workspace and rig.Model:IsDescendantOf(workspace) then
		placeRoot(rig, target * rig.FeetToRoot, frozen)
		driveAnimations(rig, state)
	else
		rig.Model:PivotTo(target * rig.FeetToPivot)
	end

	local lit = state.Lit == true
	if lit ~= rig.LastLit and rig.Glow then
		rig.LastLit = lit
		rig.Glow.Color = if lit then rig.LitColor else rig.CalmColor
		rig.Glow.Brightness = if lit then rig.LitBrightness else rig.CalmBrightness
	end
end

return AvatarRig
