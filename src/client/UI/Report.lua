-- Report (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Report
-- Modo reporte: con R aparece la mira, se resalta lo que esta bajo el mouse y con un clic se reporta.
-- El resaltado no dice si es una anomalia o no: solo marca el objeto apuntado.
-- La mira si avisa que hay algo cerca: se pone celeste y late mas rapido mientras mas cerca (atributo AnomalyNear, que
-- deja AnomalyHints). No dice que objeto es.
-- La instruccion sale por el hueco unico de mensajes (UI/Notice); se cancela con el mismo boton de reportar.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Common = require(script.Parent:WaitForChild("Common"))
local make = Common.make
local HINTS = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")).AnomalyHints

local Report = {}
Report.__index = Report

local MAX_DISTANCE = 90
local BIG_PART = 28 -- piezas mas grandes que esto (paredes, piso) no se resaltan
local CROSS_COLOR = Color3.fromRGB(240, 226, 200)

-- deps: {Notice, Remotes, Sounds, OnStart, OnStop, OnMiss, OnSubmit(instancia)}
function Report.new(gui, deps)
	local self = setmetatable({}, Report)
	self.Deps = deps
	self.Active = false

	-- Mira: un aro hueco. Va al centro con el mouse fijo (primera persona o shift lock) y en celular; si no, sigue al mouse.
	local cross = make("Frame", {
		Name = "Crosshair",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 16, 0, 16),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 25,
	}, gui)
	Common.corner(cross, 40)
	self.Cross = cross
	self.CrossStroke = Common.stroke(cross, CROSS_COLOR, 2, 0)
	self.Gui = gui
	self.Beat = 0

	local highlight = Instance.new("Highlight")
	highlight.Name = "ReportHover"
	highlight.FillTransparency = 0.85
	highlight.FillColor = Color3.fromRGB(255, 255, 255)
	highlight.OutlineColor = Color3.fromRGB(255, 235, 200)
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	self.Highlight = highlight

	RunService.RenderStepped:Connect(function(dt)
		if not self.Active then
			return
		end
		local cam = workspace.CurrentCamera
		if highlight.Parent ~= cam then
			highlight.Parent = cam
		end
		self:UpdateCross(dt)
		local result
		if self.TouchPoint then
			result = self:Cast(self.TouchPoint, false)
		elseif not Common.IsTouchUI() then
			result = self:Cast(if Common.IsGamepad() then cam.ViewportSize / 2 else UserInputService:GetMouseLocation(), true)
		end
		local target = result and self:TargetOf(result.Instance)
		highlight.Adornee = target
		highlight.Enabled = target ~= nil
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not self.Active then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
			self:Stop()
			return
		end
		if processed then
			return
		end
		-- Con mando se apunta con la camara: la mira va al centro y se reporta con el gatillo
		if input.KeyCode == Enum.KeyCode.ButtonR2 then
			self:Submit(workspace.CurrentCamera.ViewportSize / 2, true)
			return
		end
		local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
		if input.UserInputType == Enum.UserInputType.Touch then
			-- En celular se reporta al soltar el dedo, si casi no se movio (si no, era para girar la camara)
			self.TouchStart = Vector2.new(input.Position.X, input.Position.Y)
			self.TouchPoint = self.TouchStart
			self.TouchInput = input
			return
		end
		if not isMouse then
			return
		end
		self:Submit(UserInputService:GetMouseLocation(), true)
	end)

	UserInputService.InputChanged:Connect(function(input)
		if self.Active and self.TouchInput == input then
			self.TouchPoint = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if not self.Active or self.TouchInput ~= input then
			return
		end
		local start = self.TouchStart
		local pos = Vector2.new(input.Position.X, input.Position.Y)
		self.TouchInput, self.TouchStart, self.TouchPoint = nil, nil, nil
		if start and (pos - start).Magnitude < 16 then
			self:Submit(pos, false)
		end
	end)
	return self
end

-- Instruccion en el hueco unico de mensajes; chip = que tan cerca hay algo (o nil)
function Report:ShowNotice(chip)
	self.Chip = chip
	self.Deps.Notice:Set("Report", {
		Id = "Report", -- el chip cambia sin que cuente como mensaje nuevo
		Priority = "goal",
		Rank = 40,
		Icon = "report",
		Text = Common.Pick("Click the thing that changed. R to cancel.", "Tap the thing that changed.", "Aim at the thing that changed and pull RT. B to cancel."),
		Chip = chip,
	})
end

-- Lugar, color y latido de la mira segun lo cerca que este una anomalia
function Report:UpdateCross(dt)
	local cross, stroke = self.Cross, self.CrossStroke
	local dist = tonumber(Players.LocalPlayer:GetAttribute("AnomalyNear"))
	local heat = if dist then 1 - math.clamp((dist - 2) / (HINTS.ReportNear - 2), 0, 1) else 0
	local touch = Common.IsTouchUI()

	local place = UDim2.fromScale(0.5, 0.5)
	if not touch and not Common.IsGamepad() and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
		local scale = self.Gui:FindFirstChildOfClass("UIScale")
		local mouse = UserInputService:GetMouseLocation() - GuiService:GetGuiInset() - self.Gui.AbsolutePosition
		mouse /= if scale then math.max(scale.Scale, 0.01) else 1
		place = UDim2.fromOffset(mouse.X, mouse.Y)
	end
	cross.Position = place
	cross.Visible = dist ~= nil or not touch -- en celular solo sale si hay algo cerca

	-- De 0.8 a 2.6 latidos por segundo; con movimiento reducido solo cambia de color y tamano
	self.Beat = (self.Beat + dt * (0.8 + 1.8 * heat)) % 1
	local beat = if dist and not GuiService.ReducedMotionEnabled then 0.5 + 0.5 * math.cos(self.Beat * math.pi * 2) else 0
	local size = if dist then 24 + 6 * heat + 8 * beat else 18
	cross.Size = UDim2.fromOffset(size, size)
	stroke.Color = if dist then HINTS.Color else CROSS_COLOR
	stroke.Thickness = if dist then 2.5 + heat else 2
	stroke.Transparency = if dist then 0.1 else 0.25

	local chip = if not dist then nil elseif dist <= HINTS.ReportVeryNear then "Very close" else "Nearby"
	if chip ~= self.Chip then
		self:ShowNotice(chip)
	end
end

-- Dispara el reporte sobre lo que hay en ese punto de la pantalla
function Report:Submit(screen, withInset)
	local result = self:Cast(screen, withInset)
	self:Stop()
	self.Deps.Sounds.Play("FlashClick")
	if result then
		self.Deps.Remotes.ReportAnomaly:FireServer(result.Instance, result.Position)
		if self.Deps.OnSubmit then
			self.Deps.OnSubmit(result.Instance)
		end
	elseif self.Deps.OnMiss then
		self.Deps.OnMiss()
	end
end

-- Rayo desde la camara por un punto de la pantalla. withInset: GetMouseLocation ya incluye la barra de arriba.
function Report:Cast(screenPoint, withInset)
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local ray = if withInset
		then cam:ViewportPointToRay(screenPoint.X, screenPoint.Y)
		else cam:ScreenPointToRay(screenPoint.X, screenPoint.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	local char = Players.LocalPlayer.Character
	if char then
		table.insert(exclude, char)
	end
	local blocks = workspace:FindFirstChild("Store") and workspace.Store:FindFirstChild("HeadBlocks")
	if blocks then
		table.insert(exclude, blocks)
	end
	params.FilterDescendantsInstances = exclude
	return workspace:Raycast(ray.Origin, ray.Direction * MAX_DISTANCE, params)
end

-- El objeto "entero" que conviene resaltar: sube hasta el hijo directo de la tienda o de una carpeta
function Report:TargetOf(inst)
	if not inst then
		return nil
	end
	local store = workspace:FindFirstChild("Store")
	local node = inst
	while node.Parent and node.Parent ~= workspace and node.Parent ~= store and not node.Parent:IsA("Folder") do
		node = node.Parent
	end
	if node:IsA("BasePart") and node.Size.Magnitude > BIG_PART then
		return nil
	end
	if node:IsA("Model") then
		local _, size = node:GetBoundingBox()
		if size.Magnitude > BIG_PART * 1.6 then
			return if inst:IsA("BasePart") and inst.Size.Magnitude <= BIG_PART then inst else nil
		end
	end
	return node
end

function Report:Start()
	if self.Active then
		return
	end
	self.Active = true
	self.Beat = 0
	-- Reportando, ningun aviso de "agarrar", "leer" o "abrir" estorba: el toque es para senalar lo raro
	ProximityPromptService.Enabled = false
	self:ShowNotice(nil)
	if self.Deps.OnStart then
		self.Deps.OnStart()
	end
end

function Report:Stop()
	if not self.Active then
		return
	end
	self.Active = false
	ProximityPromptService.Enabled = true
	self.TouchInput, self.TouchStart, self.TouchPoint = nil, nil, nil
	self.Deps.Notice:Set("Report", nil)
	self.Cross.Visible = false
	self.Highlight.Enabled = false
	self.Highlight.Adornee = nil
	if self.Deps.OnStop then
		self.Deps.OnStop()
	end
end

function Report:Toggle()
	if self.Active then
		self:Stop()
	else
		self:Start()
	end
end

function Report:IsActive()
	return self.Active
end

return Report
