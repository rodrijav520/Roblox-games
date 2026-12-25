-- MonsterClient (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > MonsterClient
-- Lo de los monstruos que solo se puede saber o dibujar en cada jugador:
--   * Cada 0.2 s le dice al servidor si mi camara esta viendo a Peekaboo Pete (etiqueta "Smiler"). El servidor no se
--     lo cree sin mas: vuelve a comprobarlo con un rayo desde la cabeza del jugador.
--   * Publica la tension (atributo "Tension" del Player, 0 a 1) segun lo cerca y visible que este un monstruo.
--   * Guia de la caja de fusibles cuando hay que restaurar la luz: linea en el piso, flecha en el borde de la pantalla
--     y un brillo leve en la caja. Sin carteles propios: el objetivo se publica en los atributos del Player
--     "ObjectiveText" y "ObjectiveDist" y lo muestra UIController.
--   * Posturas de monstruos con AnimationConstraint (ver AvatarRig): suaviza los giros de los atributos "Joint_*" (llegan
--     a unas 20 veces por segundo) y anima aqui mismo, a los cuadros de cada pantalla, el paso al gatear y arrastrarse.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local UserInputService = game:GetService("UserInputService")

local INTERVAL = 0.2
local MAX_DISTANCE = 90
local PASS_TRANSPARENCY = 0.3 -- el vidrio y lo transparente no tapan la vista (igual que en el servidor)

local player = Players.LocalPlayer

---------------------------------------------------------------------
-- Guia de la caja de fusibles
-- Se enciende con el atributo workspace.FuseBoxActive (lo pone SmilerService) y la etiqueta "FuseBoxTarget" en la caja.
-- Todo es local de cada jugador y se borra al restaurar la luz.
---------------------------------------------------------------------
do
	local FUSE_TAG = "FuseBoxTarget"
	local GLOW = Color3.fromRGB(255, 90, 50)
	local DOTS = 14

	local gui = Instance.new("ScreenGui")
	gui.Name = "FuseGuide"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = -1 -- debajo del HUD principal
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Flecha del borde: dos barras en "V" que apuntan hacia +X y se giran hacia la caja
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Size = UDim2.fromOffset(44, 44)
	holder.BackgroundTransparency = 1
	holder.Visible = false
	holder.Parent = gui
	local chevron = Instance.new("Frame")
	chevron.AnchorPoint = Vector2.new(0.5, 0.5)
	chevron.Position = UDim2.fromScale(0.5, 0.5)
	chevron.Size = UDim2.fromScale(1, 1)
	chevron.BackgroundTransparency = 1
	chevron.Parent = holder
	for _, rot in ipairs({45, -45}) do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Size = UDim2.fromOffset(26, 8)
		bar.Position = UDim2.new(0.5, -4, 0.5, if rot > 0 then -8 else 8)
		bar.Rotation = rot
		bar.BackgroundColor3 = GLOW
		bar.BorderSizePixel = 0
		bar.Parent = chevron
		Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 4)
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(30, 10, 10)
		st.Thickness = 2
		st.Parent = bar
	end

	-- Cosas del mundo (solo en este cliente)
	local world = Instance.new("Folder")
	world.Name = "FuseGuideLocal"
	local light, attachPart, targetPart
	local beams, dots = {}, {}
	local points, total = {}, 0
	local computing, lastCompute, lastFrom = false, -10, nil
	local current = nil
	local nextObjective = 0
	local published = false

	local function publish(text, dist)
		player:SetAttribute("ObjectiveText", text)
		player:SetAttribute("ObjectiveDist", dist)
		published = text ~= nil
	end

	local function clearWorld()
		if light then
			light:Destroy()
			light = nil
		end
		world:ClearAllChildren()
		world.Parent = nil
		attachPart, beams, dots, points, total, targetPart = nil, {}, {}, {}, 0, nil
	end

	local function partOf(target)
		if target:IsA("BasePart") then
			return target
		end
		if target:IsA("Model") then
			return target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart", true)
		end
		return nil
	end

	local function build(target)
		clearWorld()
		targetPart = partOf(target)
		if not targetPart then
			return
		end
		world.Parent = workspace
		light = Instance.new("PointLight")
		light.Color = GLOW
		light.Range = 8
		light.Brightness = 1
		light.Parent = targetPart
		attachPart = Instance.new("Part")
		attachPart.Anchored, attachPart.CanCollide, attachPart.CanQuery, attachPart.CanTouch = true, false, false, false
		attachPart.Transparency = 1
		attachPart.Size = Vector3.one
		attachPart.Parent = world
		for i = 1, DOTS do
			local d = Instance.new("Part")
			d.Shape = Enum.PartType.Cylinder
			d.Size = Vector3.new(0.12, 0.9, 0.9)
			d.Material = Enum.Material.Neon
			d.Color = GLOW
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
			d.Transparency = 1
			d.Parent = world
			dots[i] = d
		end
	end

	-- Camino del jugador a la caja (por el frente de la caja); si no hay camino, linea recta
	local function computeGuide(from, target)
		computing = true
		local cf = if target:IsA("Model") then target:GetPivot() else target.CFrame
		local pts
		for _, sign in ipairs({1, -1}) do
			local goal = cf.Position + cf.LookVector * 3.5 * sign
			goal = Vector3.new(goal.X, from.Y, goal.Z)
			for _, radius in ipairs({2, 1.2}) do
				local path = PathfindingService:CreatePath({AgentRadius = radius, AgentHeight = 5.5, AgentCanJump = false, AgentCanClimb = false})
				local ok, err = pcall(function()
					path:ComputeAsync(from, goal)
				end)
				if not ok then
					warn("FuseGuide path: " .. tostring(err))
				elseif path.Status == Enum.PathStatus.Success then
					pts = {}
					for _, wp in ipairs(path:GetWaypoints()) do
						table.insert(pts, Vector3.new(wp.Position.X, from.Y + 0.15, wp.Position.Z))
					end
					break
				end
			end
			if pts then
				break
			end
		end
		if not pts then
			pts = {Vector3.new(from.X, from.Y + 0.15, from.Z), Vector3.new(cf.Position.X, from.Y + 0.15, cf.Position.Z)}
		end
		points, total = pts, 0
		for i = 2, #pts do
			total += (pts[i] - pts[i - 1]).Magnitude
		end
		-- Una linea suave bajo los puntos
		if attachPart then
			for _, b in ipairs(beams) do
				b:Destroy()
			end
			attachPart:ClearAllChildren()
			beams = {}
			local prev
			for _, p in ipairs(pts) do
				local a = Instance.new("Attachment")
				a.Parent = attachPart
				a.WorldPosition = p
				if prev then
					local b = Instance.new("Beam")
					b.Attachment0, b.Attachment1 = prev, a
					b.Width0, b.Width1 = 0.35, 0.35
					b.FaceCamera = true
					b.LightEmission = 1
					b.Color = ColorSequence.new(GLOW)
					b.Transparency = NumberSequence.new(0.65)
					b.Parent = attachPart
					table.insert(beams, b)
				end
				prev = a
			end
		end
		lastCompute, lastFrom = os.clock(), from
		computing = false
	end

	local function along(dist)
		local d = dist
		for i = 2, #points do
			local seg = (points[i] - points[i - 1]).Magnitude
			if d <= seg and seg > 0 then
				return points[i - 1]:Lerp(points[i], d / seg)
			end
			d -= seg
		end
		return points[#points]
	end

	local function placeArrow(camera, tpos, pulse)
		local v, onScreen = camera:WorldToViewportPoint(tpos)
		if onScreen and v.Z > 0 then
			holder.Visible = false
			return
		end
		local size = camera.ViewportSize
		local center = size / 2
		local d = Vector2.new(v.X, v.Y) - center
		if v.Z < 0 then
			d = -d
		end
		if d.Magnitude < 1 then
			d = Vector2.new(0, 1)
		end
		d = d.Unit
		-- Rectangulo seguro: lejos del mensaje de arriba y de los botones de la derecha; en celular tambien arriba del
		-- joystick y del boton de saltar
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local left, right = 40, size.X - math.max(100, size.X * 0.14)
		local top = math.min(170, size.Y * 0.3)
		local bottom = if touch then size.Y * 0.55 else size.Y - math.min(150, size.Y * 0.22)
		local sx = if d.X ~= 0 then ((if d.X > 0 then right else left) - center.X) / d.X else math.huge
		local sy = if d.Y ~= 0 then ((if d.Y > 0 then bottom else top) - center.Y) / d.Y else math.huge
		local s = math.min(sx, sy)
		holder.Position = UDim2.fromOffset(center.X + d.X * s, center.Y + d.Y * s)
		chevron.Rotation = math.deg(math.atan2(d.Y, d.X))
		chevron.Position = UDim2.new(0.5, d.X * pulse * 5, 0.5, d.Y * pulse * 5)
		holder.Visible = true
	end

	local function update()
		local active = workspace:GetAttribute("FuseBoxActive") == true
		local target = if active then CollectionService:GetTagged(FUSE_TAG)[1] else nil
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local camera = workspace.CurrentCamera
		-- Un espectador (atrapado, anclado fuera de la tienda) no necesita la guia
		if not target or not root or root.Anchored or not camera or not target:IsDescendantOf(workspace) then
			if current then
				current = nil
				clearWorld()
				gui.Enabled = false
			end
			if published then
				publish(nil, nil)
			end
			return
		end
		if current ~= target then
			current = target
			build(target)
			gui.Enabled = true
			nextObjective = 0
		end
		if not targetPart then
			return
		end
		local now = os.clock()
		local pulse = 0.5 + 0.5 * math.sin(now * 5)
		light.Brightness = 0.6 + pulse * 0.8
		local tpos = targetPart.Position
		if now >= nextObjective then
			nextObjective = now + INTERVAL
			local dist = (Vector3.new(tpos.X, 0, tpos.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
			local text = "Restore the power"
			if dist < 10 then
				text = if UserInputService.PreferredInput == Enum.PreferredInput.Touch
					then "Hold the button. Keep watching!"
					else "Hold E. Keep watching!"
			end
			publish(text, math.floor(dist + 0.5))
		end
		placeArrow(camera, tpos, pulse)
		-- Linea del piso: se recalcula cada ~1.3 s o si el jugador se movio mucho
		local feet = Vector3.new(root.Position.X, root.Position.Y - 2.8, root.Position.Z)
		if not computing and (now - lastCompute > 1.3 or (lastFrom and (feet - lastFrom).Magnitude > 6)) then
			task.spawn(computeGuide, feet, target)
		end
		-- Puntos que corren hacia la caja (el sentido se ve con el movimiento)
		local spacing = 3.2
		local count = if total > 1 then math.min(#dots, math.max(1, math.floor(total / spacing))) else 0
		local offset = (now * 5) % spacing
		for i, d in ipairs(dots) do
			local dd = (i - 1) * spacing + offset
			if i <= count and dd < total then
				d.CFrame = CFrame.new(along(dd)) * CFrame.Angles(0, 0, math.pi / 2)
				-- Se apagan al llegar al jugador y a la caja
				d.Transparency = math.max(0.25, 1 - math.min(dd / 3, (total - dd) / 3, 1))
			else
				d.Transparency = 1
			end
		end
	end

	RunService.RenderStepped:Connect(function()
		local ok, err = pcall(update)
		if not ok then
			warn("FuseGuide: " .. tostring(err))
		end
	end)
end

---------------------------------------------------------------------
-- Posturas en avatares con AnimationConstraint (los de Motor6D las mueve el servidor)
---------------------------------------------------------------------
local jointCache = setmetatable({}, {__mode = "k"}) -- [modelo] = {[nombre] = articulacion}

local function jointsOf(model)
	local joints = jointCache[model]
	if joints then
		return joints
	end
	joints = {}
	local complete = false
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("AnimationConstraint") then
			joints[d.Name] = d
			complete = true
		end
	end
	if complete then
		jointCache[model] = joints
	end
	return joints
end

local SMOOTH = 13          -- que tan rapido alcanza la postura que manda el servidor
local CRAWL_STRIDE = 4.6   -- studs que avanza en un ciclo completo gateando
local PRONE_STRIDE = 3.2   -- y arrastrandose
local motion = setmetatable({}, {__mode = "k"}) -- [modelo] = {Now = {[nombre] = CFrame}, Phase, Pos, Speed}

-- Giros extra del paso: la mano de un lado avanza con la rodilla del otro, y el cuerpo se mece con ellas
local function gaitOffsets(phase, crawl, prone)
	local s, c = math.sin(phase), math.cos(phase)
	local liftL, liftR = math.max(0, c), math.max(0, -c) -- el brazo que va hacia adelante se despega del piso
	local arm, bend = 0.5 * crawl + 0.42 * prone, 0.55 * crawl + 0.75 * prone
	local leg, knee = 0.46 * crawl + 0.2 * prone, 0.5 * crawl + 0.35 * prone
	return {
		LeftShoulder = CFrame.Angles(s * arm, 0, liftL * 0.14 * (crawl + prone)),
		RightShoulder = CFrame.Angles(-s * arm, 0, -liftR * 0.14 * (crawl + prone)),
		LeftElbow = CFrame.Angles(liftL * bend, 0, 0),
		RightElbow = CFrame.Angles(liftR * bend, 0, 0),
		LeftHip = CFrame.Angles(-s * leg, 0, 0),
		RightHip = CFrame.Angles(s * leg, 0, 0),
		LeftKnee = CFrame.Angles(-liftR * knee, 0, 0),
		RightKnee = CFrame.Angles(-liftL * knee, 0, 0),
		Waist = CFrame.Angles(math.sin(phase * 2) * 0.03, s * 0.13, s * 0.09),
		Neck = CFrame.Angles(-math.sin(phase * 2) * 0.03, -s * 0.1, -s * 0.06),
	}
end

RunService.PreSimulation:Connect(function(dt)
	local posed = CollectionService:GetTagged("Monster")
	table.move(CollectionService:GetTagged("Posed"), 1, 1e3, #posed + 1, posed) -- vecinos que giran la cabeza
	for _, model in ipairs(posed) do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
		local root = model.PrimaryPart
		if animator and root then
			local m = motion[model]
			if not m then
				m = {Now = {}, Phase = 0, Pos = root.Position, Speed = 0}
				motion[model] = m
			end
			local k = 1 - math.exp(-dt * SMOOTH)
			for name, offset in pairs(model:GetAttributes()) do
				if string.sub(name, 1, 6) == "Joint_" then
					local joint = string.sub(name, 7)
					local now = m.Now[joint]
					m.Now[joint] = if now then now:Lerp(offset, k) else offset
				end
			end
			-- El paso va con lo que de verdad avanza el cuerpo, asi manos y rodillas no patinan
			local moved = root.Position - m.Pos
			m.Pos = root.Position
			local speed = Vector3.new(moved.X, 0, moved.Z).Magnitude / math.max(dt, 1 / 240)
			if speed < 60 then -- mas que eso es un cambio de lugar, no un paso
				m.Speed += (speed - m.Speed) * math.min(1, dt * 8)
			end
			local crawl, prone = model:GetAttribute("GaitCrawl") or 0, model:GetAttribute("GaitProne") or 0
			local gait = nil
			if crawl + prone > 0.02 then
				local stride = if prone > crawl then PRONE_STRIDE else CRAWL_STRIDE
				m.Phase = (m.Phase + m.Speed / stride * math.pi * 2 * dt) % (math.pi * 2)
				local amount = math.clamp(m.Speed / 2.5, 0, 1)
				if amount > 0.02 then
					gait = gaitOffsets(m.Phase, crawl * amount, prone * amount)
				end
			end
			-- A cuatro patas la animacion de pie estorba (dejaba un brazo en alto): se apaga y manda la postura
			local calm = math.clamp(crawl + prone, 0, 1)
			m.Calm = (m.Calm or calm) + (calm - (m.Calm or calm)) * k
			local quiet = m.Calm * 0.94
			-- Con la animacion frenada por distancia, Transform no se recalcula y el giro se acumularia
			if not animator.EvaluationThrottled then
				local joints = jointsOf(model)
				for name, joint in pairs(joints) do
					if quiet > 0.01 then
						joint.Transform = joint.Transform:Lerp(CFrame.identity, quiet)
					end
					local offset, step = m.Now[name], gait and gait[name]
					if offset and step then
						joint.Transform = offset * step * joint.Transform
					elseif offset or step then
						joint.Transform = (offset or step) * joint.Transform
					end
				end
			end
		end
	end
end)

---------------------------------------------------------------------
-- Mirada (para Pete) y tension
---------------------------------------------------------------------
local lookEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MonsterLook", 30)
if not lookEvent then
	warn("MonsterClient: falta Remotes.MonsterLook")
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

local tension, sentTension = 0, 0
local reporting = false
while true do
	task.wait(INTERVAL)
	local camera = workspace.CurrentCamera
	if camera then
		-- Tension: cuanto mas cerca, mas; a la vista pesa completo y escondido apenas
		local goal = 0
		local petes, peteVisible = 0, false
		for _, model in ipairs(CollectionService:GetTagged("Monster")) do
			if model:IsDescendantOf(workspace) then
				local d = (model:GetPivot().Position - camera.CFrame.Position).Magnitude
				local closeness = math.clamp(1 - (d - 8) / 32, 0, 1)
				local isPete = CollectionService:HasTag(model, "Smiler")
				local visible = (closeness > 0 or isPete) and sees(model, camera)
				if isPete then
					petes += 1
					peteVisible = peteVisible or visible
				end
				goal = math.max(goal, if visible then closeness else closeness * 0.25)
			end
		end
		tension += (goal - tension) * 0.5
		local value = if tension < 0.02 and goal == 0 then 0 else tension
		if math.abs(value - sentTension) > 0.02 or (value == 0 and sentTension ~= 0) then
			sentTension = value
			player:SetAttribute("Tension", value)
		end

		if petes > 0 then
			lookEvent:FireServer(peteVisible, camera.CFrame.LookVector)
			reporting = true
		elseif reporting then
			-- Ya no esta: un ultimo "no lo veo" y se calla hasta la proxima vez
			reporting = false
			lookEvent:FireServer(false, camera.CFrame.LookVector)
		end
	end
end
