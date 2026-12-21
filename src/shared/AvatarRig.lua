-- AvatarRig (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > AvatarRig
-- Lo que comparten los monstruos que son un avatar R15 guardado en ReplicatedStorage.Assets (The Hollow Man y The Smiler).
-- Build(asset, opts) clona y escala el avatar y devuelve (model, rig). Pose(rig, root, state) lo coloca y lo anima.
--
-- Movimiento suave: en el servidor el HumanoidRootPart va suelto (sin anclar, dueno de red = servidor) y lo guian
-- un AlignPosition y un AlignOrientation hacia la pose que pide el juego. Asi los clientes interpolan el avance y
-- no se ve a saltos como con una pieza anclada cuyo CFrame cambia cada frame. Si algo falla, vuelve al CFrame anclado.
-- Si el modelo no esta en el workspace (por ejemplo en el ViewportFrame del susto) solo se acomoda con PivotTo.
--
-- state (todo opcional): {Time, Agitation (0 a 1), Tilt y Nod (radianes), LookAt (Vector3 del mundo), Lit (bool),
--   Walk (0 a 1), Speed (studs por segundo, negativo = camina de espaldas), Lean (radianes hacia adelante),
--   Frozen (bool: congela la animacion donde esta)}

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
		Yaw = 0,
		Pitch = 0,
		Roll = 0,
		WaistAngle = -SLOUCH,
		HeadY = 7.6,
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
		if d:IsA("Motor6D") then
			if d.Name == "Neck" and not rig.Neck then
				rig.Neck, rig.NeckC0 = d, d.C0
			elseif d.Name == "Waist" and not rig.Waist then
				rig.Waist, rig.WaistC0 = d, d.C0
			end
		end
		if d:IsA("BasePart") and d ~= root then
			table.insert(rig.Parts, {Part = d, BaseTransparency = d.Transparency})
		end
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
	for name, id in pairs(ANIM) do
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
	setTrack(rig, "Walk", math.max(0.01, walkW), if frozen then 0 else sign * math.clamp(n / rig.WalkNominal, 0.35, 1.8))
	setTrack(rig, "Run", math.max(0.01, runW), if frozen then 0 else sign * math.clamp(n / rig.RunNominal, 0.5, 1.6))
	setTrack(rig, "Idle", math.max(0.01, (1 - moving) * (1 - air)), if frozen then 0 else rig.IdleSpeed + ag * 0.8)
	setTrack(rig, "Air", math.max(0.01, air), if frozen then 0 else 1)
end

---------------------------------------------------------------------
-- Detalles procedurales: respiracion, encorvamiento y cabeza que sigue
---------------------------------------------------------------------
local function procedural(rig, root, state, t, dt)
	local ag = state.Agitation or 0
	if rig.Waist then
		local breathe = math.sin(t * (1.3 + ag * 2.2)) * (0.012 + ag * 0.02)
		local goal = -(SLOUCH + (state.Lean or 0) * 0.8) + breathe
		rig.WaistAngle = rig.WaistAngle + (goal - rig.WaistAngle) * math.min(1, dt * 8)
		if rig.WaistSent == nil or math.abs(rig.WaistAngle - rig.WaistSent) > 0.003 then
			rig.WaistSent = rig.WaistAngle
			if not pcall(function()
				rig.Waist.C0 = rig.WaistC0 * CFrame.Angles(rig.WaistAngle, 0, 0)
			end) then
				rig.Waist = nil -- articulacion de solo lectura: se deja quieta
			end
		end
	end
	if rig.Neck then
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
		local sig = rig.Yaw + rig.Pitch + rig.Roll
		if rig.NeckSent == nil or math.abs(sig - rig.NeckSent) > 0.004 then
			rig.NeckSent = sig
			if not pcall(function()
				rig.Neck.C0 = rig.NeckC0 * CFrame.Angles(rig.Pitch + (state.Nod or 0) * 0.3, rig.Yaw, rig.Roll)
			end) then
				rig.Neck = nil
			end
		end
	end
end

function AvatarRig.Pose(rig, root, state)
	local t = state.Time or os.clock()
	local dt = if rig.LastT then math.clamp(t - rig.LastT, 0, 0.1) else 0.03
	rig.LastT = t
	local ag = state.Agitation or 0
	local twitch = math.sin(t * 23) * 0.015 * ag
	local target = root * CFrame.Angles((state.Nod or 0) * 0.15 - 0.05 - (state.Lean or 0) * 0.45, 0, (state.Tilt or 0) * 0.25 + twitch)

	local frozen = state.Frozen == true
	if not frozen then
		procedural(rig, root, state, t, dt)
	end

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
