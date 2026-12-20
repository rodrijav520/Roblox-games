-- Intro (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Intro
-- Cinematica de introduccion (unos 28 s): la camara recorre la tienda de noche mientras unos textos cortos cuentan la historia.
-- Se puede saltar (boton SKIP, Space, Enter o tocar la pantalla). Cada jugador ve la suya.
-- Las posiciones de camara son relativas a partes del mapa que se buscan por nombre (el mapa puede cambiar de tamano).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Intro = {}
Intro.__index = Intro

local SHOT_TIME = 3.2
local FADE = 0.5

-- Cada plano: partes ancla (rutas dentro de Workspace.Store, la primera que exista), camara y mirada de inicio y fin
-- (desplazamientos en "pasos" respecto al ancla, se multiplican por la escala de la tienda) y el texto.
local SHOTS = {
	{Anchor = {"Sign", "Counter"}, CamA = Vector3.new(-24, -8, -36), CamB = Vector3.new(-13, -7, -23), LookA = Vector3.new(0, -5, 0), LookB = Vector3.new(0, -4, 0),
		Text = "Ms. Alice owns the corner store at the end of the street."},
	{Anchor = {"Counter"}, CamA = Vector3.new(6, 5, 6), CamB = Vector3.new(2, 4.2, 3.5), LookA = Vector3.new(0, 2.5, -3), LookB = Vector3.new(0, 3, -4),
		Text = "She never comes to the store at night. Tonight you cover her shift, from 10 PM to 5 AM."},
	{Anchor = {"WindowGlass", "Counter"}, CamA = Vector3.new(6, -2, -17), CamB = Vector3.new(2, -2.4, -10), LookA = Vector3.new(0, 0, 0), LookB = Vector3.new(0, 0.5, 0),
		Text = "The neighbors come to the window to buy their things."},
	{Anchor = {"Markers.CustomerSpot", "WindowGlass"}, CamA = Vector3.new(-15, 3.5, -4), CamB = Vector3.new(-9, 3.2, -1), LookA = Vector3.new(0, 3.5, 0), LookB = Vector3.new(0, 4, 0),
		Text = "But some of them are not who they say they are."},
	{Anchor = {"Products.Bread", "Counter"}, CamA = Vector3.new(-13, 4, -10), CamB = Vector3.new(13, 4, -10), LookA = Vector3.new(-2, 2, 0), LookB = Vector3.new(2, 2, 0),
		Text = "Keep an eye on the store, too. Things change when you are not looking."},
	{Anchor = {"Rooms.Cooler.Floor", "Rooms.Cooler"}, CamA = Vector3.new(-15, 6, -6), CamB = Vector3.new(-10, 5.5, -3), LookA = Vector3.new(3, 3, 0), LookB = Vector3.new(4, 3, 0),
		Text = "If the lights go out, hide in the cooler and close the door."},
	{Anchor = {"Rooms.Bodega.Floor", "Rooms.Bodega"}, CamA = Vector3.new(14, 6, -6), CamB = Vector3.new(10, 5.5, -3), LookA = Vector3.new(-3, 3, 2), LookB = Vector3.new(-4, 3, 2),
		Text = "Or in the storeroom. Shut the door behind you."},
	{Anchor = {"Entries.SideWindow", "Entries.BackDoor"}, CamA = Vector3.new(9, 2, -4), CamB = Vector3.new(6.5, 1.5, -2), LookA = Vector3.new(0, 0.5, 0), LookB = Vector3.new(0, 0.8, 0),
		Text = "Because something made of plastic bags walks this store at night.", Thunder = true},
}

local function findPath(root, path)
	local node = root
	for name in string.gmatch(path, "[^%.]+") do
		node = node and node:FindFirstChild(name)
		if not node then
			return nil
		end
	end
	return node
end

-- Posicion central de una parte, modelo o carpeta
local function positionOf(inst)
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetPivot().Position
	end
	local sum, n = Vector3.zero, 0
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			sum += d.Position
			n += 1
			if n >= 40 then
				break
			end
		end
	end
	return if n > 0 then sum / n else nil
end

-- Escala de la tienda: la ventanilla o el mostrador median 10 pasos de ancho
local function storeScale(store)
	for _, name in ipairs({"WindowGlass", "Counter"}) do
		local p = store:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			return math.clamp(math.max(p.Size.X, p.Size.Z) / 10, 1, 2.6)
		end
	end
	return 1
end

-- Lista de planos que se pudieron armar con el mapa actual
local function resolveShots()
	local store = workspace:FindFirstChild("Store")
	local list = {}
	if not store then
		return list
	end
	local u = storeScale(store)
	for _, def in ipairs(SHOTS) do
		local anchor = nil
		for _, path in ipairs(def.Anchor) do
			local inst = findPath(store, path)
			local pos = inst and positionOf(inst)
			if pos then
				anchor = pos
				break
			end
		end
		if anchor then
			table.insert(list, {
				CamA = anchor + def.CamA * u,
				CamB = anchor + def.CamB * u,
				LookA = anchor + def.LookA * u,
				LookB = anchor + def.LookB * u,
				Text = def.Text,
				Thunder = def.Thunder,
			})
		end
	end
	return list
end

-- deps: {Sounds}
function Intro.new(deps)
	local self = setmetatable({}, Intro)
	self.Deps = deps
	self.Playing = false
	self.Token = 0

	local sg = make("ScreenGui", {
		Name = "IntroGui",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 100,
		Enabled = false,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	self.Gui = sg

	-- Toda la pantalla es un boton: tocar salta la cinematica
	local tap = make("TextButton", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 1,
	}, sg)
	tap.Activated:Connect(function()
		self:Skip()
	end)

	for _, top in ipairs({true, false}) do
		make("Frame", {
			Size = UDim2.new(1, 0, 0.11, 0),
			Position = if top then UDim2.new(0, 0, 0, 0) else UDim2.new(0, 0, 0.89, 0),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 3,
		}, sg)
	end

	self.Caption = label(sg, {
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.new(0.8, 0, 0, 90),
		Position = UDim2.new(0.5, 0, 0.89, -18),
		Font = Common.TYPE,
		TextColor3 = Color3.fromRGB(240, 232, 215),
		TextStrokeTransparency = 0.3,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextTransparency = 1,
		ZIndex = 5,
	})
	Common.fit(self.Caption, 18, 32)

	self.Title = label(sg, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0.9, 0, 0, 90),
		Position = UDim2.new(0.5, 0, 0.45, 0),
		Font = Common.TITLE,
		TextColor3 = Color3.fromRGB(225, 215, 190),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = "DON'T TRUST THE NEIGHBORS",
		TextTransparency = 1,
		ZIndex = 6,
	})
	Common.fit(self.Title, 26, 64)
	self.Sub = label(sg, {
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.new(0.8, 0, 0, 40),
		Position = UDim2.new(0.5, 0, 0.45, 56),
		Font = Common.TYPE,
		TextColor3 = Color3.fromRGB(200, 190, 170),
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "Make it to 5 AM.",
		TextTransparency = 1,
		ZIndex = 6,
	})
	Common.fit(self.Sub, 14, 26)

	-- Negro para los fundidos (sobre la imagen, bajo las letras)
	self.Fade = make("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		BackgroundTransparency = 0,
		Active = false,
		ZIndex = 4,
	}, sg)

	local skip = Common.button(sg, "SKIP", Color3.fromRGB(30, 30, 34), {
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.new(0, 190, 0, 60),
		Position = UDim2.new(1, -24, 1, -22),
		Font = Common.UI_BOLD,
		TextSize = Common.TEXT.Large,
		ZIndex = 10,
	})
	Common.stroke(skip, Color3.fromRGB(235, 225, 200), 2, 0.2)
	self.SkipButton = skip
	skip.Activated:Connect(function()
		self:Skip()
	end)
	self.SkipHint = label(sg, {
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.new(0, 260, 0, 22),
		Position = UDim2.new(1, -24, 1, -84),
		TextSize = Common.TEXT.Small,
		TextColor3 = Color3.fromRGB(200, 195, 180),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTransparency = 0.2,
		ZIndex = 10,
	})

	UserInputService.InputBegan:Connect(function(input)
		if not self.Playing then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
			self:Skip()
		end
	end)
	return self
end

function Intro:IsPlaying()
	return self.Playing
end

function Intro:_tween(obj, props, time)
	local tw = TweenService:Create(obj, TweenInfo.new(time, Enum.EasingStyle.Sine), props)
	tw:Play()
	return tw
end

-- Espera cancelable. Devuelve false si se cancelo la cinematica.
function Intro:_wait(token, seconds)
	local untilTime = os.clock() + seconds
	while os.clock() < untilTime do
		if self.Token ~= token or not self.Playing then
			return false
		end
		task.wait(0.05)
	end
	return self.Token == token and self.Playing
end

-- onDone(skipped): se llama una sola vez al terminar, saltar o cortarse
function Intro:Play(onDone)
	if self.Playing then
		return
	end
	self.Playing = true
	self.Token += 1
	local token = self.Token
	self.OnDone = onDone
	self.Skipped = false

	self.SkipHint.Text = Common.Pick("Press Space or Enter to skip", "Tap anywhere to skip")
	self.Fade.BackgroundTransparency = 0
	self.Caption.TextTransparency = 1
	self.Title.TextTransparency = 1
	self.Sub.TextTransparency = 1
	self.Gui.Enabled = true

	local cam = workspace.CurrentCamera
	local shots = resolveShots()
	self.Saved = cam and {FieldOfView = cam.FieldOfView} or nil
	local current = nil
	if cam and #shots >= 2 then
		cam.CameraType = Enum.CameraType.Scriptable
		cam.FieldOfView = 58
		RunService:BindToRenderStep("DTN_Intro", Enum.RenderPriority.Camera.Value + 2, function()
			local s = current
			if not s or not cam then
				return
			end
			local a = math.clamp((os.clock() - s.Start) / (SHOT_TIME + FADE), 0, 1)
			a = a * a * (3 - 2 * a)
			local t = os.clock()
			local sway = Vector3.new(math.sin(t * 0.9) * 0.06, math.cos(t * 0.7) * 0.05, 0)
			local pos = s.CamA:Lerp(s.CamB, a) + sway
			local look = s.LookA:Lerp(s.LookB, a)
			cam.CFrame = CFrame.lookAt(pos, look)
		end)
		self.Bound = true
	end

	task.spawn(function()
		local ok = true
		-- Planos
		for _, shot in ipairs(shots) do
			if not (self.Bound or false) then
				break
			end
			shot.Start = os.clock()
			current = shot
			self.Caption.Text = shot.Text
			if shot.Thunder then
				pcall(self.Deps.Sounds.Play, "Thunder")
			end
			self:_tween(self.Fade, {BackgroundTransparency = 1}, FADE)
			if not self:_wait(token, 0.5) then
				ok = false
				break
			end
			self:_tween(self.Caption, {TextTransparency = 0}, 0.5)
			if not self:_wait(token, SHOT_TIME - 1.4) then
				ok = false
				break
			end
			self:_tween(self.Caption, {TextTransparency = 1}, 0.4)
			self:_tween(self.Fade, {BackgroundTransparency = 0}, FADE)
			if not self:_wait(token, 0.9) then
				ok = false
				break
			end
		end
		-- Sin mapa: solo los textos sobre negro
		if ok and not self.Bound then
			for _, def in ipairs(SHOTS) do
				self.Caption.Text = def.Text
				self:_tween(self.Caption, {TextTransparency = 0}, 0.5)
				if not self:_wait(token, 2.6) then
					ok = false
					break
				end
				self:_tween(self.Caption, {TextTransparency = 1}, 0.4)
				if not self:_wait(token, 0.6) then
					ok = false
					break
				end
			end
		end
		-- Tarjeta final
		if ok then
			self:_tween(self.Title, {TextTransparency = 0}, 0.8)
			if self:_wait(token, 0.9) then
				self:_tween(self.Sub, {TextTransparency = 0}, 0.6)
				ok = self:_wait(token, 2.6)
			else
				ok = false
			end
		end
		if self.Token == token and self.Playing then
			self:_finish(false)
		end
	end)
end

function Intro:Skip()
	if self.Playing then
		self:_finish(true)
	end
end

-- Corta la cinematica sin avisar como "saltada" (por ejemplo, se acabo la cuenta del Briefing)
function Intro:Stop()
	if self.Playing then
		self:_finish(false)
	end
end

function Intro:_finish(skipped)
	if not self.Playing then
		return
	end
	self.Playing = false
	self.Token += 1
	if self.Bound then
		pcall(function()
			RunService:UnbindFromRenderStep("DTN_Intro")
		end)
		self.Bound = false
	end
	local cam = workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		local char = Players.LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			cam.CameraSubject = hum
		end
		if self.Saved then
			cam.FieldOfView = self.Saved.FieldOfView
		end
	end
	-- Cierra con un fundido corto desde negro
	self.Fade.BackgroundTransparency = 0
	self.Caption.TextTransparency = 1
	self.Title.TextTransparency = 1
	self.Sub.TextTransparency = 1
	local gui = self.Gui
	self:_tween(self.Fade, {BackgroundTransparency = 1}, 0.35)
	task.delay(0.4, function()
		if not self.Playing then
			gui.Enabled = false
		end
	end)
	local cb = self.OnDone
	self.OnDone = nil
	if cb then
		task.spawn(cb, skipped)
	end
end

return Intro
