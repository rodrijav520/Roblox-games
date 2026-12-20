-- Report (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Report
-- Modo reporte: con R aparece la mira, se resalta lo que esta bajo el mouse y con un clic se reporta.
-- El resaltado no dice si es una anomalia o no: solo marca el objeto apuntado.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Report = {}
Report.__index = Report

local MAX_DISTANCE = 90
local BIG_PART = 28 -- piezas mas grandes que esto (paredes, piso) no se resaltan

-- deps: {Remotes, Sounds, BarParent (donde va la barra), BarOrder, OnStart, OnStop, OnMiss, OnSubmit(instancia)}
function Report.new(gui, deps)
	local self = setmetatable({}, Report)
	self.Deps = deps
	self.Active = false

	local bar = make("Frame", {
		Name = "ReportBar",
		Size = UDim2.new(0, 560, 0, 64),
		BackgroundColor3 = Color3.fromRGB(18, 14, 14),
		BackgroundTransparency = 0.1,
		Visible = false,
		LayoutOrder = deps.BarOrder or 0,
		ZIndex = 25,
	}, deps.BarParent or gui)
	if not deps.BarParent then
		bar.AnchorPoint = Vector2.new(0.5, 0)
		bar.Position = UDim2.new(0.5, 0, 0, 100)
	end
	Common.corner(bar, 10)
	Common.stroke(bar, Color3.fromRGB(200, 60, 50), 2, 0.1)
	label(bar, {
		Size = UDim2.new(1, -150, 0, 24),
		Position = UDim2.new(0, 12, 0, 6),
		Font = Common.UI_BOLD,
		TextSize = Common.TEXT.Body,
		TextColor3 = Color3.fromRGB(255, 120, 100),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "REPORT MODE",
		ZIndex = 26,
	})
	self.Hint = label(bar, {
		Size = UDim2.new(1, -150, 0, 24),
		Position = UDim2.new(0, 12, 0, 32),
		Font = Common.UI,
		TextSize = Common.TEXT.Small,
		TextColor3 = Color3.fromRGB(235, 230, 220),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Click the thing that changed. Press R or Esc to cancel.",
		ZIndex = 26,
	})
	local cancel = Common.button(bar, "CANCEL", Color3.fromRGB(110, 40, 32), {
		Size = UDim2.new(0, 120, 0, 46),
		Position = UDim2.new(1, -132, 0.5, -23),
		TextSize = Common.TEXT.Small,
		ZIndex = 27,
	})
	cancel.Activated:Connect(function()
		self:Stop()
	end)
	self.Bar = bar

	-- Mira al centro, para cuando el mouse esta fijo (primera persona o shift lock)
	local cross = make("Frame", {
		Name = "Crosshair",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 16, 0, 16),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 25,
	}, gui)
	Common.corner(cross, 8)
	Common.stroke(cross, Color3.fromRGB(255, 120, 100), 2, 0)
	self.Cross = cross

	local highlight = Instance.new("Highlight")
	highlight.Name = "ReportHover"
	highlight.FillTransparency = 0.85
	highlight.FillColor = Color3.fromRGB(255, 255, 255)
	highlight.OutlineColor = Color3.fromRGB(255, 235, 200)
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	self.Highlight = highlight

	RunService.RenderStepped:Connect(function()
		if not self.Active then
			return
		end
		local cam = workspace.CurrentCamera
		if highlight.Parent ~= cam then
			highlight.Parent = cam
		end
		cross.Visible = UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
		local result
		if self.TouchPoint then
			result = self:Cast(self.TouchPoint, false)
		elseif not Common.IsTouchUI() then
			result = self:Cast(UserInputService:GetMouseLocation(), true)
		end
		local target = result and self:TargetOf(result.Instance)
		highlight.Adornee = target
		highlight.Enabled = target ~= nil
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not self.Active then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			self:Stop()
			return
		end
		if processed then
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
	self.Hint.Text = Common.Pick("Click the thing that changed. Press R or Esc to cancel.", "Tap the thing that changed.")
	self.Bar.Visible = true
	if self.Deps.OnStart then
		self.Deps.OnStart()
	end
end

function Report:Stop()
	if not self.Active then
		return
	end
	self.Active = false
	self.TouchInput, self.TouchStart, self.TouchPoint = nil, nil, nil
	self.Bar.Visible = false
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
