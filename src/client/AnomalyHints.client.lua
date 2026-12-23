-- AnomalyHints (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > AnomalyHints
-- Ayuda a encontrar lo que cambio en la tienda. El servidor publica cada anomalia activa en ReplicatedStorage.AnomalyHints
-- (ver AnomalyService) y aqui se decide que se ve segun la noche (Config.AnomalyHints):
--   * aviso con la zona (por el hueco de siempre: atributos ObjectiveText y ObjectiveDist)
--   * flecha flotante sobre el objeto
--   * contorno suave: un solo Highlight a la vez, el de la anomalia mas cercana. Sin luces ni relleno.
-- Se apaga en una persecucion y cuando el jugador esta atrapado. Todo es local.
-- Atributos que deja en el jugador para los demas scripts:
--   AnomalyNear : studs hasta la anomalia activa mas cercana si esta a menos de ReportNear (lo usa la mira del reporte)
--   AnomalyGuide: studs hasta la que se esta guiando con flecha (lo usa el tutorial)
--   AnomalyGoal : punto al que GuideController dibuja el camino en el piso

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local StateEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("State")
local hints = ReplicatedStorage:WaitForChild("AnomalyHints")
local SETTINGS = Config.AnomalyHints

local TICK = 0.15           -- cada cuanto se decide que marcar
local SWITCH = 4            -- studs que otra anomalia debe estar mas cerca para cambiar de marca
local PULSE_TIME = 3.4      -- segundos que tarda en ir y volver el contorno tenue
local HIGH = 9.6            -- lo que llega mas arriba de esto lleva la flecha por debajo (el techo esta a 12)
local GOAL_DONE = 5         -- a menos de estos studs ya no hace falta el camino

local lastState = nil
StateEvent.OnClientEvent:Connect(function(st)
	lastState = st
end)

---------------------------------------------------------------------
-- Piezas de la ayuda (se crean una vez)
---------------------------------------------------------------------
local folder = Instance.new("Folder")
folder.Name = "AnomalyHelpers"

local function localPart(name)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Size = Vector3.one * 0.2
	p.Parent = folder
	return p
end

local anchor = localPart("ArrowAnchor")
anchor.Transparency = 1
-- Un Highlight no dibuja piezas del todo invisibles (letras en la pared, huellas en el vidrio): se marca esta copia casi
-- transparente del mismo tamano
local ghost = localPart("OutlineGhost")
ghost.Transparency = 0.98

local outline = Instance.new("Highlight")
outline.Name = "AnomalyOutline"
outline.FillTransparency = 1
outline.OutlineColor = SETTINGS.Color
outline.OutlineTransparency = 1
outline.DepthMode = Enum.HighlightDepthMode.Occluded
outline.Enabled = false
outline.Parent = folder

local arrow = Instance.new("BillboardGui")
arrow.Name = "AnomalyArrow"
arrow.Adornee = anchor
arrow.AlwaysOnTop = true
arrow.LightInfluence = 0
arrow.Size = UDim2.fromOffset(34, 34)
arrow.ResetOnSpawn = false
arrow.Enabled = false
arrow.Parent = player:WaitForChild("PlayerGui")
local chevron = Instance.new("Frame")
chevron.BackgroundTransparency = 1
chevron.AnchorPoint = Vector2.new(0.5, 0.5)
chevron.Position = UDim2.fromScale(0.5, 0.5)
chevron.Size = UDim2.fromScale(1, 1)
chevron.Parent = arrow
for _, side in ipairs({-1, 1}) do
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Size = UDim2.fromScale(0.62, 0.2)
	bar.Position = UDim2.fromScale(0.5 + side * 0.19, 0.5)
	bar.Rotation = side * -45
	bar.BackgroundColor3 = SETTINGS.Color
	bar.BorderSizePixel = 0
	bar.Parent = chevron
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = bar
	local edge = Instance.new("UIStroke")
	edge.Color = Color3.fromRGB(8, 24, 32)
	edge.Thickness = 1.5
	edge.Parent = bar
end

---------------------------------------------------------------------
-- Donde esta cada anomalia
---------------------------------------------------------------------
local function boxOf(inst)
	if inst and inst:IsDescendantOf(workspace) then
		if inst:IsA("BasePart") then
			return inst.CFrame, inst.Size
		elseif inst:IsA("Model") then
			return inst:GetBoundingBox()
		end
	end
	return nil, nil
end

-- Mitad del alto de una caja girada, medida en el mundo
local function halfHeight(cf, size)
	return (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) / 2
end

-- {Point, Dist, Inst, Half} de una anomalia publicada. Se lee en vivo: algunas se mueven (la silla, la escoba).
local function locate(hint, from)
	local inst = hint.Value
	local fixed = hint:GetAttribute("Point") or Vector3.zero
	local cf, size = boxOf(inst)
	if not cf then
		return {Hint = hint, Point = fixed, Dist = (fixed - from).Magnitude, Half = 0.5}
	end
	local p = cf:PointToObjectSpace(from)
	local h = size / 2
	local near = Vector3.new(math.clamp(p.X, -h.X, h.X), math.clamp(p.Y, -h.Y, h.Y), math.clamp(p.Z, -h.Z, h.Z))
	local useFixed = hint:GetAttribute("Fixed") == true
	return {
		Hint = hint, Inst = inst, Dist = (p - near).Magnitude,
		Point = if useFixed then fixed else cf.Position,
		Half = if useFixed then 0.6 else halfHeight(cf, size),
	}
end

---------------------------------------------------------------------
-- Que se muestra
---------------------------------------------------------------------
local current = nil     -- lo que se marca ahora: resultado de locate + Level y Reveal
local firstSeen = {}    -- [hint] = desde cuando se avisa (para quitar el aviso a tiempo)
local myText = nil      -- lo que este script dejo en ObjectiveText
local strength = 0      -- 0 a 1: el contorno entra y sale poco a poco

-- El hueco del objetivo tambien lo usa la guia de la caja de fusibles: nunca se le quita
local function say(text, dist)
	local now = player:GetAttribute("ObjectiveText")
	if text then
		if now == nil or now == myText then
			myText = text
			player:SetAttribute("ObjectiveText", text)
			player:SetAttribute("ObjectiveDist", math.floor(dist + 0.5))
		end
	elseif myText then
		if now == myText then
			player:SetAttribute("ObjectiveText", nil)
			player:SetAttribute("ObjectiveDist", nil)
		end
		myText = nil
	end
end

local function clear()
	current = nil
	say(nil)
	player:SetAttribute("AnomalyNear", nil)
	player:SetAttribute("AnomalyGuide", nil)
	player:SetAttribute("AnomalyGoal", nil)
end

local function decide()
	local st = lastState
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local caught = st and type(st.Caught) == "table" and st.Caught[tostring(player.UserId)]
	if not st or st.Phase ~= "Night" or not root or caught or st.Chase then
		clear()
		return
	end
	local now = workspace:GetServerTimeNow()
	local level = Config.AnomalyHintLevel(st.Night)
	local revealed = nil
	if (tonumber(player:GetAttribute("AnomalyRevealUntil")) or 0) > now then
		revealed = player:GetAttribute("AnomalyReveal")
	end

	local nearest = math.huge
	local best, keep, forced = nil, nil, nil
	for _, hint in ipairs(hints:GetChildren()) do
		if hint:IsA("ObjectValue") then
			local info = locate(hint, root.Position)
			nearest = math.min(nearest, info.Dist)
			if hint.Name == revealed then
				forced = info
			end
			if now - (tonumber(hint:GetAttribute("Since")) or now) >= level.Delay then
				if not best or info.Dist < best.Dist then
					best = info
				end
				if current and current.Hint == hint then
					keep = info
				end
			end
		end
	end
	player:SetAttribute("AnomalyNear", if nearest <= SETTINGS.ReportNear then math.floor(nearest * 2 + 0.5) / 2 else nil)

	-- La mas cercana, sin brincar entre dos que estan casi a la misma distancia
	local chosen = forced or best
	if not forced and keep and best and keep.Dist <= best.Dist + SWITCH then
		chosen = keep
	end
	if not chosen then
		current = nil
		say(nil)
		player:SetAttribute("AnomalyGuide", nil)
		player:SetAttribute("AnomalyGoal", nil)
		return
	end
	local rules = if forced then SETTINGS.Reveal else level
	chosen.Level = rules
	current = chosen

	local hint = chosen.Hint
	if not forced and not firstSeen[hint] then
		firstSeen[hint] = now
	end
	-- La lupa muestra el aviso mientras dura; en la guia normal se quita solo
	if rules.Notice and (forced or now - firstSeen[hint] < rules.Notice) then
		local text = Config.AreaHints[hint:GetAttribute("Area") or ""] or Config.VagueHint
		say(text .. " Report it!", chosen.Dist)
	else
		say(nil)
	end
	player:SetAttribute("AnomalyGuide", if rules.ArrowRange and chosen.Dist <= rules.ArrowRange then math.floor(chosen.Dist) else nil)
	player:SetAttribute("AnomalyGoal", if rules.Path and chosen.Dist > GOAL_DONE then chosen.Point else nil)
end

hints.ChildRemoved:Connect(function(hint)
	firstSeen[hint] = nil
end)

local function draw(dt)
	local cam = workspace.CurrentCamera
	if cam and folder.Parent ~= cam then
		folder.Parent = cam
	end
	local info = current
	local calm = GuiService.ReducedMotionEnabled
	local t = os.clock()

	-- Contorno
	local rules = info and info.Level
	local inst = info and info.Inst
	local visible = inst ~= nil and inst:IsDescendantOf(workspace) and info.Dist <= rules.OutlineRange
	if visible then
		local adornee = inst
		if inst:IsA("BasePart") and inst.Transparency >= 0.98 then
			ghost.Size = inst.Size
			ghost.CFrame = inst.CFrame
			adornee = ghost
		end
		if outline.Adornee ~= adornee then
			outline.Adornee = adornee
			strength = 0
		end
	end
	strength = math.clamp(strength + (if visible then dt / 0.7 else -dt / 0.4), 0, 1)
	outline.Enabled = strength > 0 and outline.Adornee ~= nil
	if outline.Enabled then
		local target
		local wave = 0.5 + 0.5 * math.sin(t * math.pi * 2 / PULSE_TIME)
		if rules and rules.Pulse then
			target = if calm then 0.65 else 1 - 0.65 * wave
		elseif rules then
			target = if calm then 0.3 else 0.2 + 0.25 * wave
		else
			target = outline.OutlineTransparency
		end
		outline.OutlineTransparency = 1 - (1 - target) * strength
	elseif outline.Adornee then
		outline.Adornee = nil
	end

	-- Flecha
	local pointing = info ~= nil and rules.ArrowRange ~= nil and info.Dist <= rules.ArrowRange
	arrow.Enabled = pointing
	if pointing then
		local up = info.Point.Y + info.Half + 1.1 > HIGH
		local y = if up then info.Point.Y - info.Half - 1.1 else info.Point.Y + info.Half + 1.1
		if up and y < 2 then
			y = info.Point.Y -- algo tan alto como la pared (una puerta): la flecha va en medio
		end
		local bob = if calm then 0 else math.sin(t * 3) * 0.22
		anchor.CFrame = CFrame.new(info.Point.X, y + bob, info.Point.Z)
		chevron.Rotation = if up then 180 else 0
		local size = if UserInputService.PreferredInput == Enum.PreferredInput.Touch then 28 else 34
		arrow.Size = UDim2.fromOffset(size, size)
	end
end

-- Las que se mueven (silla, escoba, bolsa) se siguen cuadro a cuadro solo mientras estan marcadas
RunService.RenderStepped:Connect(function(dt)
	if current and current.Inst and current.Hint:GetAttribute("Fixed") ~= true then
		local cf, size = boxOf(current.Inst)
		if cf then
			current.Point, current.Half = cf.Position, halfHeight(cf, size)
		end
	end
	draw(dt)
end)

task.spawn(function()
	while true do
		task.wait(TICK)
		local ok, err = pcall(decide)
		if not ok then
			warn("AnomalyHints: " .. tostring(err))
			clear()
			task.wait(1)
		end
	end
end)
