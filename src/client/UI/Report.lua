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

-- deps: {Remotes, Sounds, OnStart, OnStop, OnMiss, OnSubmit(instancia)}
function Report.new(gui, deps)
	local self = setmetatable({}, Report)
	self.Deps = deps
	self.Active = false

	-- La barra ocupa el hueco de avisos (justo debajo del HUD) mientras dura el modo reporte
	local bar = make("Frame", {
		Name = "ReportBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 32),
		Size = UDim2.new(0, 440, 0, 32),
		BackgroundColor3 = Color3.fromRGB(18, 14, 14),
		BackgroundTransparency = 0.1,
		Visible = false,
		ZIndex = 25,
	}, gui)
	Common.corner(bar, 10)
	Common.stroke(bar, Color3.fromRGB(200, 60, 50), 2, 0.1)
	self.Title = label(bar, {
		Font = Common.UI_BOLD,
		TextColor3 = Color3.fromRGB(255, 120, 100),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		Text = "REPORT MODE",
		ZIndex = 26,
	})
	Common.fit(self.Title, 10, 18)
	self.Hint = label(bar, {
		Font = Common.UI,
		TextColor3 = Color3.fromRGB(235, 230, 220),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Click the thing that changed. Press R or Esc to cancel.",
		ZIndex = 26,
	})
	Common.fit(self.Hint, 9, 15)
	self.Cancel = Common.button(bar, "CANCEL", Color3.fromRGB(110, 40, 32), {
		AnchorPoint = Vector2.new(1, 0.5),
		ZIndex = 27,
		TextWrapped = false,
	})
	Common.fit(self.Cancel, 9, 15)
	self.Cancel.Activated:Connect(function()
		self:Stop()
	end)
	self.Bar = bar
	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)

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

-- Acomoda la barra segun la zona: una sola linea en celular, dos en PC
function Report:Layout(Z)
	local bar = self.Bar
	bar.Position = UDim2.new(0.5, 0, 0, Z.SlotY)
	local cancelW = if Z.Compact then 74 else 104
	if Z.Compact then
		bar.Size = UDim2.new(0, Z.SlotMaxW, 0, 30)
		self.Title.Size = UDim2.new(0, 96, 1, -6)
		self.Title.Position = UDim2.new(0, 10, 0, 3)
		self.Hint.Size = UDim2.new(1, -(96 + cancelW + 26), 1, -6)
		self.Hint.Position = UDim2.new(0, 108, 0, 3)
		self.Cancel.Size = UDim2.new(0, cancelW, 0, 24)
	else
		bar.Size = UDim2.new(0, Z.SlotMaxW, 0, 54)
		self.Title.Size = UDim2.new(1, -(cancelW + 28), 0, 22)
		self.Title.Position = UDim2.new(0, 12, 0, 5)
		self.Hint.Size = UDim2.new(1, -(cancelW + 28), 0, 20)
		self.Hint.Position = UDim2.new(0, 12, 0, 28)
		self.Cancel.Size = UDim2.new(0, cancelW, 0, 34)
	end
	self.Cancel.Position = UDim2.new(1, -8, 0.5, 0)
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
