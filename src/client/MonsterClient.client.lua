-- MonsterClient (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > MonsterClient
-- Le dice al servidor, cada 0.2 s, si mi camara esta viendo a The Smiler (esta en el workspace con la etiqueta "Smiler").
-- El servidor no se lo cree sin mas: vuelve a comprobarlo con un rayo desde la cabeza del jugador.
-- Ademas, cuando lo tienes cerca la imagen se apaga de a poco (menos color) y la camara tiembla apenas.
-- Tambien dibuja la guia de la caja de fusibles cuando hay que restaurar la luz (ver la seccion "Guia" mas abajo).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local TAG = "Smiler"
local INTERVAL = 0.2
local MAX_DISTANCE = 90
local PASS_TRANSPARENCY = 0.3 -- el vidrio y lo transparente no tapan la vista (igual que en el servidor)

local player = Players.LocalPlayer

---------------------------------------------------------------------
-- Guia de la caja de fusibles
-- Se enciende con el atributo workspace.FuseBoxActive (lo pone SmilerService) y la etiqueta "FuseBoxTarget" en la caja.
-- Muestra: brillo y luz pulsante en la caja (se ve a traves de las paredes), letrero sobre ella, el objetivo arriba al
-- centro (debajo del HUD), una flecha en el borde de la pantalla cuando la caja no se ve y una linea de puntos en el piso
-- desde el jugador hasta la caja. Todo es local de cada jugador y se borra al restaurar la luz.
---------------------------------------------------------------------
do
	local PathfindingService = game:GetService("PathfindingService")
	local UserInputService = game:GetService("UserInputService")
	local FUSE_TAG = "FuseBoxTarget"
	local GLOW = Color3.fromRGB(255, 90, 50)
	local EDGE = Color3.fromRGB(255, 210, 110)

	local playerGui = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "FuseGuide"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = -1 -- debajo del HUD principal
	gui.Enabled = false
	gui.Parent = playerGui

	-- Objetivo: centro arriba, debajo de la barra y los avisos
	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.new(0.5, 0, 0, 120)
	panel.Size = UDim2.new(0.6, 0, 0, 52)
	panel.BackgroundColor3 = Color3.fromRGB(20, 12, 12)
	panel.BackgroundTransparency = 0.3
	panel.BorderSizePixel = 0
	panel.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(260, 46)
	limit.MaxSize = Vector2.new(500, 56)
	limit.Parent = panel
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 8)
	local stroke = Instance.new("UIStroke")
	stroke.Color = GLOW
	stroke.Thickness = 1.5
	stroke.Parent = panel
	local function line(y, h, font, color)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.new(0, 8, y, 0)
		l.Size = UDim2.new(1, -16, h, 0)
		l.Font = font
		l.TextColor3 = color
		l.TextScaled = true
		l.TextWrapped = true
		l.Text = ""
		l.Parent = panel
		local c = Instance.new("UITextSizeConstraint")
		c.MaxTextSize = if font == Enum.Font.GothamBold then 20 else 15
		c.MinTextSize = 9
		c.Parent = l
		return l
	end
	local line1 = line(0.06, 0.52, Enum.Font.GothamBold, Color3.fromRGB(255, 235, 220))
	local line2 = line(0.58, 0.36, Enum.Font.Gotham, Color3.fromRGB(235, 200, 180))
	line1.Text = "Restore the power! Go to the fuse box in the office."

	-- Flecha del borde: dos barras en "V" que apuntan hacia +X y se giran hacia la caja
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Size = UDim2.fromOffset(60, 60)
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
		bar.Size = UDim2.fromOffset(34, 10)
		bar.Position = UDim2.new(0.5, -6, 0.5, if rot > 0 then -11 else 11)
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
	local tag = Instance.new("TextLabel")
	tag.AnchorPoint = Vector2.new(0.5, 0)
	tag.Position = UDim2.new(0.5, 0, 1, -4)
	tag.Size = UDim2.fromOffset(90, 18)
	tag.BackgroundTransparency = 1
	tag.Font = Enum.Font.GothamBold
	tag.TextSize = 13
	tag.TextColor3 = EDGE
	tag.TextStrokeTransparency = 0.3
	tag.Text = "Fuse box"
	tag.Parent = holder

	-- Cosas del mundo (solo en este cliente)
	local world = Instance.new("Folder")
	world.Name = "FuseGuideLocal"
	local highlight, light, billboard, targetPart
	local attachPart, beams, dots = nil, {}, {}
	local points, total = {}, 0
	local computing, lastCompute, lastFrom = false, -10, nil

	local function clearWorld()
		if highlight then highlight:Destroy() highlight = nil end
		if light then light:Destroy() light = nil end
		if billboard then billboard:Destroy() billboard = nil end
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

	local function pivotOf(target)
		return if target:IsA("Model") then target:GetPivot() else target.CFrame
	end

	local function build(target)
		clearWorld()
		targetPart = partOf(target)
		if not targetPart then
			return
		end
		world.Parent = workspace
		highlight = Instance.new("Highlight")
		highlight.Adornee = target
		highlight.FillColor = GLOW
		highlight.OutlineColor = EDGE
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Parent = world
		light = Instance.new("PointLight")
		light.Color = GLOW
		light.Range = 16
		light.Brightness = 2
		light.Parent = targetPart
		billboard = Instance.new("BillboardGui")
		billboard.Size = UDim2.fromOffset(130, 34)
		billboard.StudsOffset = Vector3.new(0, 3.2, 0)
		billboard.AlwaysOnTop = true
		billboard.Adornee = targetPart
		billboard.Parent = playerGui
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundColor3 = Color3.fromRGB(20, 12, 12)
		t.BackgroundTransparency = 0.25
		t.Font = Enum.Font.GothamBold
		t.TextSize = 16
		t.TextColor3 = EDGE
		t.Text = "Fuse box"
		t.Parent = billboard
		Instance.new("UICorner", t).CornerRadius = UDim.new(0, 6)
		attachPart = Instance.new("Part")
		attachPart.Anchored, attachPart.CanCollide, attachPart.CanQuery, attachPart.CanTouch = true, false, false, false
		attachPart.Transparency = 1
		attachPart.Size = Vector3.one
		attachPart.Parent = world
		for i = 1, 24 do
			local d = Instance.new("Part")
			d.Shape = Enum.PartType.Cylinder
			d.Size = Vector3.new(0.12, 1.1, 1.1)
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
		local cf = pivotOf(target)
		local pts
		for _, sign in ipairs({1, -1}) do
			local goal = cf.Position + cf.LookVector * 3.5 * sign
			goal = Vector3.new(goal.X, from.Y, goal.Z)
			for _, radius in ipairs({2, 1.2}) do
				local path = PathfindingService:CreatePath({AgentRadius = radius, AgentHeight = 5.5, AgentCanJump = false, AgentCanClimb = false})
				local ok = pcall(function()
					path:ComputeAsync(from, goal)
				end)
				if ok and path.Status == Enum.PathStatus.Success then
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
			beams = {}
			local prev
			for _, p in ipairs(pts) do
				local a = Instance.new("Attachment")
				a.Parent = attachPart
				a.WorldPosition = p
				if prev then
					local b = Instance.new("Beam")
					b.Attachment0, b.Attachment1 = prev, a
					b.Width0, b.Width1 = 0.45, 0.45
					b.FaceCamera = true
					b.LightEmission = 1
					b.Color = ColorSequence.new(GLOW)
					b.Transparency = NumberSequence.new(0.55)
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

	local current = nil
	local function update(dt)
		local active = workspace:GetAttribute("FuseBoxActive") == true
		local target = if active then CollectionService:GetTagged(FUSE_TAG)[1] else nil
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local camera = workspace.CurrentCamera
		if not target or not root or not camera or not target:IsDescendantOf(workspace) then
			if current then
				current = nil
				clearWorld()
				gui.Enabled = false
			end
			return
		end
		if current ~= target then
			current = target
			build(target)
			gui.Enabled = true
			panel.BackgroundTransparency = 1
			line1.TextTransparency, line2.TextTransparency = 1, 1
		end
		if not targetPart then
			return
		end
		local now = os.clock()
		local pulse = 0.5 + 0.5 * math.sin(now * 5)
		-- Panel de objetivo
		panel.BackgroundTransparency = 0.3
		line1.TextTransparency, line2.TextTransparency = 0, 0
		stroke.Transparency = 0.5 - pulse * 0.4
		local tpos = targetPart.Position
		local dist = (Vector3.new(tpos.X, 0, tpos.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
		if dist < 14 then
			line2.Text = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
				then "Hold the button for 3 seconds. Keep your eyes on The Smiler!"
				else "Hold E for 3 seconds. Keep your eyes on The Smiler!"
		else
			line2.Text = "Follow the glowing line on the floor."
		end
		-- Brillo de la caja
		if highlight then
			highlight.FillTransparency = 0.5 + pulse * 0.3
			highlight.OutlineTransparency = 0.1 + (1 - pulse) * 0.2
		end
		if light then
			light.Brightness = 1.5 + pulse * 2.5
		end
		-- Flecha en el borde (solo si la caja no esta a la vista)
		local v, onScreen = camera:WorldToViewportPoint(tpos)
		if onScreen and v.Z > 0 then
			holder.Visible = false
		else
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
			-- Rectangulo seguro: lejos del HUD de arriba, de los paneles de abajo y de la columna de botones de la derecha
			local left, right = 50, size.X - math.max(110, size.X * 0.14)
			local top, bottom = math.min(190, size.Y * 0.3), size.Y - math.min(150, size.Y * 0.22)
			local sx = if d.X ~= 0 then ((if d.X > 0 then right else left) - center.X) / d.X else math.huge
			local sy = if d.Y ~= 0 then ((if d.Y > 0 then bottom else top) - center.Y) / d.Y else math.huge
			local s = math.min(sx, sy)
			holder.Position = UDim2.fromOffset(center.X + d.X * s, center.Y + d.Y * s)
			chevron.Rotation = math.deg(math.atan2(d.Y, d.X))
			chevron.Position = UDim2.new(0.5, d.X * pulse * 5, 0.5, d.Y * pulse * 5)
			holder.Visible = true
		end
		-- Linea del piso: se recalcula cada ~1.3 s o si el jugador se movio mucho
		local feet = Vector3.new(root.Position.X, root.Position.Y - 2.8, root.Position.Z)
		if not computing and (now - lastCompute > 1.3 or (lastFrom and (feet - lastFrom).Magnitude > 6)) then
			task.spawn(computeGuide, feet, target)
		end
		-- Puntos que corren hacia la caja (el sentido se ve con el movimiento)
		if total > 1 then
			local spacing = 3.2
			local count = math.min(#dots, math.max(1, math.floor(total / spacing)))
			local offset = (now * 5) % spacing
			for i, d in ipairs(dots) do
				if i <= count then
					local dd = (i - 1) * spacing + offset
					if dd < total then
						local p = along(dd)
						d.CFrame = CFrame.new(p) * CFrame.Angles(0, 0, math.pi / 2)
						d.Transparency = 0.15 + 0.5 * math.clamp(1 - (total - dd) / 6, 0, 1) * 0
						-- Se apagan al llegar al jugador y a la caja
						d.Transparency = math.max(0.1, 1 - math.min(dd / 3, (total - dd) / 3, 1))
					else
						d.Transparency = 1
					end
				else
					d.Transparency = 1
				end
			end
		end
	end

	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(update, dt)
		if not ok then
			warn("FuseGuide: " .. tostring(err))
		end
	end)
end

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local lookEvent = remotes:WaitForChild("MonsterLook", 30)
if not lookEvent then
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

-- Tension: cuanto mas cerca y a la vista, menos color y mas temblor de camara (barato: un efecto y una rotacion minima)
local tension, tensionGoal = 0, 0
local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "SmilerTension"
grade.Enabled = false
grade.Parent = Lighting
RunService:BindToRenderStep("SmilerTension", Enum.RenderPriority.Camera.Value + 1, function(dt)
	tension = tension + (tensionGoal - tension) * (1 - math.exp(-dt * 3))
	if tension < 0.01 and tensionGoal == 0 then
		if grade.Enabled then
			grade.Enabled = false
			grade.Saturation = 0
			grade.Contrast = 0
		end
		return
	end
	grade.Enabled = true
	grade.Saturation = -0.5 * tension
	grade.Contrast = 0.12 * tension
	local camera = workspace.CurrentCamera
	if camera then
		local amp = 0.006 * tension
		camera.CFrame = camera.CFrame * CFrame.Angles((math.random() - 0.5) * amp, (math.random() - 0.5) * amp, (math.random() - 0.5) * amp * 2)
	end
end)

local sentSomething = false
while true do
	task.wait(INTERVAL)
	local camera = workspace.CurrentCamera
	local models = CollectionService:GetTagged(TAG)
	if camera and #models > 0 then
		local visible = false
		local nearest = math.huge
		for _, model in ipairs(models) do
			if model:IsDescendantOf(workspace) then
				local d = (model:GetPivot().Position - camera.CFrame.Position).Magnitude
				nearest = math.min(nearest, d)
				if sees(model, camera) then
					visible = true
				end
			end
		end
		local closeness = math.clamp(1 - (nearest - 8) / 32, 0, 1)
		tensionGoal = if visible then closeness else closeness * 0.25
		lookEvent:FireServer(visible, camera.CFrame.LookVector)
		sentSomething = true
	elseif sentSomething then
		tensionGoal = 0
		-- Ya no esta: un ultimo "no lo veo" y se calla hasta la proxima vez
		sentSomething = false
		lookEvent:FireServer(false, camera and camera.CFrame.LookVector or Vector3.zAxis)
	end
end
