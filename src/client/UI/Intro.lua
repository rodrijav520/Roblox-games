-- Intro (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Intro
-- Cinematica de introduccion (unos 33 s). La camara llega por la calle bajo la lluvia, se acerca al letrero de neon,
-- entra a la tienda y termina en la calle con una silueta alta al fondo. Los textos cuentan la historia.
-- Efectos propios que se quitan al terminar: lluvia fuerte (solo en las tomas de afuera), relampagos, correccion de color,
-- profundidad de campo, vineta y franjas negras de cine.
-- Se puede saltar (boton SKIP, Space, Enter o tocar la pantalla). Cada jugador ve la suya.
-- El mismo reproductor de planos sirve para la cinematica final (UI/Ending): Intro.new recibe sus planos y opciones.
-- Mientras hay una cinematica el jugador tiene el atributo local InCinematic (las demas interfaces se esconden).
--
-- Las tomas se escriben con coordenadas del mapa de la tienda (interior x -25..25, z -7.5..26.5; la fachada mira hacia -Z)
-- y se anclan a una pieza que se busca por nombre: si el mapa se corre, las tomas se corren con la pieza. Las posiciones
-- de camara ya estan revisadas para no cruzar paredes, gondolas ni muebles.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local okBag, MrBagModel = pcall(function()
	return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MrBagModel"))
end)
if not okBag then
	MrBagModel = nil
end

-- Voz del narrador (opcional: si falla, la cinematica sigue sin voz)
local Voice = nil
pcall(function()
	Voice = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Voice"))
end)

local Intro = {}
Intro.__index = Intro

local FADE = 0.35

-- Cada plano:
--   Anchor = {ruta dentro de Workspace.Store, posicion que tiene esa pieza en el mapa actual}
--   Time = duracion; CamA/CamB y LookA/LookB = camara y mirada al empezar y al terminar; FovA/FovB
--   Rain = lluvia fuerte local; Flash = segundos (desde el inicio del plano) en que cae un relampago
--   Bolsa = silueta del monstruo en la calle (aparece con el relampago y prende el ojo)
local SHOTS = {
	-- 1. Travelling por la calle hacia el letrero de neon
	{Anchor = {"Sign", Vector3.new(0, 10.55, -9)}, Time = 4.2, Rain = true, Flash = {1.2},
		CamA = Vector3.new(-4, 3.4, -46), CamB = Vector3.new(-1.2, 5.6, -26.5), LookA = Vector3.new(0, 7.6, -8.5), LookB = Vector3.new(0, 9.8, -8.5), FovA = 56, FovB = 44,
		Text = "Ms. Alice runs the little corner store at the end of the street."},
	-- 2. La fachada de cerca: toldo, luces de Navidad medio fundidas, neon
	{Anchor = {"Sign", Vector3.new(0, 10.55, -9)}, Time = 3.6, Rain = true,
		CamA = Vector3.new(13, 4.4, -21.5), CamB = Vector3.new(6.8, 5.8, -14.6), LookA = Vector3.new(-1.5, 8.6, -8.7), LookB = Vector3.new(-3.5, 9.4, -8.7), FovA = 48, FovB = 42,
		Text = "But she never comes in at night. Tonight, you cover her shift, from 10 PM to 5 AM."},
	-- 3. La ventanilla desde la banqueta
	{Anchor = {"Sign", Vector3.new(0, 10.55, -9)}, Time = 3.0, Rain = true,
		CamA = Vector3.new(9.2, 2.8, -18), CamB = Vector3.new(4.4, 3.4, -12.6), LookA = Vector3.new(0.3, 4.4, -8.6), LookB = Vector3.new(0.3, 4.6, -8.6), FovA = 50, FovB = 44,
		Text = "The neighbors stop by the window to buy their stuff."},
	-- 4. Adentro: el mostrador y el cuaderno
	{Anchor = {"Counter", Vector3.new(0, 1.1, -6.5)}, Time = 3.0,
		CamA = Vector3.new(-6.5, 4.4, -3.2), CamB = Vector3.new(-3.6, 3.9, -3.6), LookA = Vector3.new(1.5, 2.8, -6.6), LookB = Vector3.new(2.4, 2.7, -6.5), FovA = 52, FovB = 46,
		Text = "But some of them... aren't who they say they are."},
	-- 5. Por un pasillo de gondolas hacia el fondo
	{Anchor = {"Markers.FloorSpot2", Vector3.new(4.75, 0, 7)}, Time = 3.2,
		CamA = Vector3.new(4.75, 3.7, 0.4), CamB = Vector3.new(4.75, 3.9, 11.2), LookA = Vector3.new(4.4, 3.2, 23), LookB = Vector3.new(3.4, 3.3, 24.5), FovA = 64, FovB = 58,
		Text = "Keep an eye on the store, too. Things change when you're not looking."},
	-- 6. La puerta del cuarto frio
	{Anchor = {"Rooms.Cooler.DoorPoint", Vector3.new(25.5, 0.5, 14.75)}, Time = 2.8,
		CamA = Vector3.new(6, 4.4, 11.4), CamB = Vector3.new(11, 4.1, 12.6), LookA = Vector3.new(25.5, 4.3, 14.75), LookB = Vector3.new(25.5, 4.3, 14.75), FovA = 54, FovB = 48,
		Text = "If the lights go out, hide in the cooler and shut the door."},
	-- 7. La puerta de la bodega
	{Anchor = {"Rooms.Bodega.DoorPoint", Vector3.new(-25.5, 0.5, 11.75)}, Time = 2.8,
		CamA = Vector3.new(-7, 4.3, 12.8), CamB = Vector3.new(-12.5, 4.0, 12.4), LookA = Vector3.new(-25.5, 4.4, 11.75), LookB = Vector3.new(-25.5, 4.4, 11.75), FovA = 54, FovB = 48,
		Text = "Or in the storeroom. Close the door behind you."},
	-- 8. La ventana lateral con el relampago
	{Anchor = {"Entries.SideWindow.Outside", Vector3.new(-29, 0.5, 1)}, Time = 3.0, Flash = {1.0}, Thunder = true,
		CamA = Vector3.new(-12, 4.3, -4.3), CamB = Vector3.new(-17, 4.6, -3.3), LookA = Vector3.new(-25.5, 5.7, 0.9), LookB = Vector3.new(-25.5, 5.7, 0.9), FovA = 50, FovB = 44,
		Text = "Because three old neighbors still come walking at night."},
	-- 9. Al final, en la calle: una silueta alta al fondo, bajo el poste que parpadea
	{Anchor = {"Sign", Vector3.new(0, 10.55, -9)}, Time = 4.6, Rain = true, Flash = {1.4}, Roll = 2,
		Bolsa = {Pos = Vector3.new(-35, 0, -21), AppearAt = 1.4, EyeAt = 2.9},
		CamA = Vector3.new(14, 3.4, -12.6), CamB = Vector3.new(10, 3.7, -12.9), LookA = Vector3.new(-34, 5.0, -21), LookB = Vector3.new(-35, 5.0, -21), FovA = 38, FovB = 32,
		Text = "Nobody answered them once. Now they want to come in."},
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

-- Posicion central de una parte o modelo
local function positionOf(inst)
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetPivot().Position
	end
	return nil
end

-- Lista de planos que se pudieron armar con el mapa actual (el plano se corre lo que se haya corrido su pieza ancla)
local function resolveShots(defs)
	local store = workspace:FindFirstChild("Store")
	local list = {}
	if not store then
		return list
	end
	for _, def in ipairs(defs) do
		local inst = findPath(store, def.Anchor[1])
		local pos = inst and positionOf(inst)
		if pos then
			local d = pos - def.Anchor[2]
			if d.Magnitude > 60 then
				d = Vector3.zero -- una pieza que cambio de lugar por completo no sirve de ancla
			end
			local shot = {}
			for k, v in pairs(def) do
				shot[k] = v
			end
			shot.CamA, shot.CamB = def.CamA + d, def.CamB + d
			shot.LookA, shot.LookB = def.LookA + d, def.LookB + d
			if def.Bolsa then
				shot.Bolsa = {Pos = def.Bolsa.Pos + d, AppearAt = def.Bolsa.AppearAt, EyeAt = def.Bolsa.EyeAt}
			end
			table.insert(list, shot)
		end
	end
	return list
end

local function trySet(inst, prop, value)
	pcall(function()
		inst[prop] = value
	end)
end

-- Franja que se oscurece hacia un borde (viñeta). rotation: direccion del degradado.
local function vignetteEdge(parent, position, size, rotation)
	local f = make("Frame", {
		Position = position,
		Size = size,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		ZIndex = 2,
	}, parent)
	make("UIGradient", {
		Rotation = rotation,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.45, 0.78),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, f)
	return f
end

-- deps: {Sounds, Name, Shots, Title, Subtitle, Dawn}
--   Name separa dos reproductores (pantalla, paso de render y efectos). Dawn: luz de amanecer en vez de noche con lluvia.
--   Un plano puede traer Overlay(screenGui) -> objeto que se muestra encima de la toma (foto, nota).
function Intro.new(deps)
	local self = setmetatable({}, Intro)
	self.Deps = deps
	self.Name = deps.Name or "DTN_Intro"
	self.Shots = deps.Shots or SHOTS
	self.Playing = false
	self.Token = 0

	local sg = make("ScreenGui", {
		Name = self.Name .. "Gui",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None, -- hasta el borde del telefono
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

	-- Relampago: un blanco que se apaga rapido (detras de las franjas y del negro de los fundidos)
	self.Flash = make("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(215, 225, 255),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = 2,
	}, sg)

	-- Vineta: los cuatro bordes se oscurecen
	vignetteEdge(sg, UDim2.new(0, 0, 0, 0), UDim2.new(0.22, 0, 1, 0), 0)
	vignetteEdge(sg, UDim2.new(0.78, 0, 0, 0), UDim2.new(0.22, 0, 1, 0), 180)
	vignetteEdge(sg, UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0.3, 0), 90)
	vignetteEdge(sg, UDim2.new(0, 0, 0.7, 0), UDim2.new(1, 0, 0.3, 0), 270)

	-- Franjas negras de cine (entran al empezar)
	self.Bars = {}
	for _, top in ipairs({true, false}) do
		table.insert(self.Bars, make("Frame", {
			Size = UDim2.new(1, 0, 0.11, 0),
			Position = if top then UDim2.new(0, 0, 0, 0) else UDim2.new(0, 0, 0.89, 0),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 3,
		}, sg))
	end

	-- Subtitulos: una franja abajo (sobre la barra negra) con ancho maximo; el boton SKIP va arriba a la derecha, fuera de la franja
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
	Common.fit(self.Caption, 14, 32)
	make("UISizeConstraint", {MaxSize = Vector2.new(980, 200)}, self.Caption)

	self.Title = label(sg, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0.9, 0, 0, 90),
		Position = UDim2.new(0.5, 0, 0.45, 0),
		Font = Common.TITLE,
		TextColor3 = Color3.fromRGB(225, 215, 190),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = deps.Title or "DON'T TRUST THE NEIGHBORS",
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
		Text = deps.Subtitle or "Make it to 5 AM.",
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
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.new(0, 130, 0, 40),
		Position = UDim2.new(1, -14, 0, 10),
		Font = Common.UI_BOLD,
		TextSize = Common.TEXT.Body,
		ZIndex = 10,
	})
	Common.stroke(skip, Color3.fromRGB(235, 225, 200), 2, 0.2)
	self.SkipButton = skip
	skip.Activated:Connect(function()
		self:Skip()
	end)
	-- La pista va a la izquierda del boton, en la misma fila de arriba (en celular se quita)
	self.SkipHint = label(sg, {
		AnchorPoint = Vector2.new(1, 0.5),
		Size = UDim2.new(0, 260, 0, 22),
		Position = UDim2.new(1, -158, 0, 30),
		TextSize = Common.TEXT.Small,
		TextColor3 = Color3.fromRGB(200, 195, 180),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTransparency = 0.2,
		ZIndex = 10,
	})
	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)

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

-- Acomodo segun la pantalla: en celular todo mas chico y sin la pista de saltar
function Intro:Layout(Z)
	local c = Z.Compact
	self.SkipButton.Size = UDim2.new(0, if c then 92 else 130, 0, if c then 44 else 40)
	self.SkipButton.Position = UDim2.new(1, -(if c then 56 else 14), 0, if c then 10 else 10)
	self.SkipButton.TextSize = if c then 15 else Common.TEXT.Body
	self.SkipHint.Visible = not c
	self.SkipHint.Position = UDim2.new(1, -(if c then 112 else 158), 0, if c then 28 else 30)
	-- Franja de subtitulos: mas ancha y baja en celular, con letra mas chica
	self.Caption.Size = UDim2.new(if c then 0.86 else 0.7, 0, 0, if c then 70 else 96)
	self.Caption.Position = UDim2.new(0.5, 0, 0.89, if c then -8 else -18)
	local k = self.Caption:FindFirstChildOfClass("UITextSizeConstraint")
	if k then
		k.MaxTextSize = if c then 22 else 32
	end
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

-- Narracion: lee el texto de la toma con voz grave. Devuelve el handle de la voz o nil.
function Intro:_say(text)
	if not Voice then
		return nil
	end
	local ok, handle = pcall(Voice.Say, text, "Narrator", {Channel = "Narration", Interrupt = true, Priority = 2})
	return if ok then handle else nil
end

-- Espera a que termine la narracion (maximo maxExtra segundos). Devuelve false si se cancelo la cinematica.
function Intro:_waitVoice(token, handle, maxExtra)
	if not handle then
		return true
	end
	local untilTime = os.clock() + (maxExtra or 8)
	while not handle.Done and os.clock() < untilTime do
		if self.Token ~= token or not self.Playing then
			return false
		end
		task.wait(0.05)
	end
	return self.Token == token and self.Playing
end

---------------------------------------------------------------------
-- Efectos de la cinematica (se crean al empezar y se quitan al terminar)
---------------------------------------------------------------------
function Intro:_makeEffects()
	local dawn = self.Deps.Dawn == true
	self.GradeBrightness = if dawn then 0.04 else -0.02
	self.Grade = make("ColorCorrectionEffect", {
		Name = self.Name .. "Grade",
		Brightness = self.GradeBrightness,
		Contrast = if dawn then 0.08 else 0.16,
		Saturation = if dawn then 0.08 else -0.14,
		TintColor = if dawn then Color3.fromRGB(255, 226, 190) else Color3.fromRGB(205, 218, 255),
	}, Lighting)
	if dawn then
		-- Amanece solo en este cliente; se deja como estaba al terminar
		self.SavedLight = {ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, OutdoorAmbient = Lighting.OutdoorAmbient}
		Lighting.ClockTime = 5.9
		Lighting.Brightness = 2
		Lighting.OutdoorAmbient = Color3.fromRGB(150, 122, 108)
		self.LightTween = self:_tween(Lighting, {ClockTime = 6.8}, 24)
	end
	self.DoF = make("DepthOfFieldEffect", {
		Name = self.Name .. "DoF",
		FarIntensity = 0.45,
		NearIntensity = 0.12,
		FocusDistance = 30,
		InFocusRadius = 14,
	}, Lighting)

	-- Lluvia fuerte: una pieza invisible sobre la camara que la sigue (todo es local, nadie mas la ve)
	local rainPart = make("Part", {
		Name = self.Name .. "Rain",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Transparency = 1,
		Size = Vector3.new(90, 1, 90),
	}, workspace)
	local rain = make("ParticleEmitter", {
		Name = "Rain",
		Rate = 0,
		Lifetime = NumberRange.new(0.8, 1.0),
		Speed = NumberRange.new(62, 72),
		EmissionDirection = Enum.NormalId.Bottom,
		SpreadAngle = Vector2.new(3, 3),
		Size = NumberSequence.new(0.1),
		Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0.7)}),
		Color = ColorSequence.new(Color3.fromRGB(195, 210, 235)),
		LightEmission = 0.3,
		LightInfluence = 0.5,
		Acceleration = Vector3.new(4, 0, 0),
	}, rainPart)
	trySet(rain, "Squash", NumberSequence.new(5))
	trySet(rain, "Orientation", Enum.ParticleOrientation.VelocityParallel)
	self.RainPart, self.Rain = rainPart, rain
end

function Intro:_removeEffects()
	for _, name in ipairs({"Grade", "DoF", "RainPart"}) do
		local inst = self[name]
		if inst then
			pcall(function()
				inst:Destroy()
			end)
			self[name] = nil
		end
	end
	self.Rain = nil
	if self.SavedLight then
		if self.LightTween then
			self.LightTween:Cancel()
			self.LightTween = nil
		end
		for k, v in pairs(self.SavedLight) do
			Lighting[k] = v
		end
		self.SavedLight = nil
	end
	if self.Bolsa then
		pcall(function()
			self.Bolsa.Model:Destroy()
		end)
		self.Bolsa = nil
	end
	-- El poste de la calle vuelve a su luz normal
	if self.Lamp and self.Lamp.Light then
		pcall(function()
			self.Lamp.Light.Enabled = self.Lamp.WasOn
		end)
	end
	self.Lamp = nil
end

function Intro:_setRain(on)
	if self.Rain then
		self.Rain.Rate = if on then 1400 else 0
	end
end

-- Relampago: destello blanco, el color sube un instante y suena el trueno poco despues
function Intro:_lightning(token, withThunder)
	if self.Token ~= token or not self.Playing then
		return
	end
	self.Flash.BackgroundTransparency = 0.35
	self:_tween(self.Flash, {BackgroundTransparency = 1}, 0.5)
	if self.Grade then
		self.Grade.Brightness = 0.32
		self:_tween(self.Grade, {Brightness = self.GradeBrightness}, 0.55)
	end
	self.Shake = os.clock()
	if withThunder ~= false then
		task.delay(0.35, function()
			if self.Token == token and self.Playing then
				pcall(self.Deps.Sounds.Play, "Thunder")
			end
		end)
	end
	-- Segundo destello corto, como un relampago de verdad
	task.delay(0.22, function()
		if self.Token == token and self.Playing then
			self.Flash.BackgroundTransparency = 0.6
			self:_tween(self.Flash, {BackgroundTransparency = 1}, 0.35)
		end
	end)
end

-- Que el jugador no estorbe a la camara cuando esta cerca del mostrador
function Intro:_hideCharacter(hide)
	local char = Players.LocalPlayer.Character
	if not char then
		return
	end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") then
			pcall(function()
				d.LocalTransparencyModifier = if hide then 1 else 0
			end)
		end
	end
end

function Intro:_clearOverlay()
	if self.Overlay then
		self.Overlay:Destroy()
		self.Overlay = nil
	end
end

function Intro:_showOverlay(shot)
	self:_clearOverlay()
	if shot.Overlay then
		local ok, result = pcall(shot.Overlay, self.Gui)
		if ok then
			self.Overlay = result
		else
			warn("Cinematica: no se pudo armar la imagen del plano: " .. tostring(result))
		end
	end
end

-- La silueta del monstruo (solo se crea en el plano final, si el modelo existe)
function Intro:_makeBolsa(spec)
	if not MrBagModel then
		return
	end
	local ok, model, rig = pcall(MrBagModel.Build)
	if not ok or not model then
		return
	end
	model.Name = "DTN_IntroBolsa"
	pcall(function()
		MrBagModel.SetFade(rig, 1)
		MrBagModel.SetEyeGlow(rig, false)
	end)
	model.Parent = workspace
	local face = CFrame.lookAt(spec.Pos, Vector3.new(spec.Pos.X + 40, 0, spec.Pos.Z + 9))
	self.Bolsa = {Model = model, Rig = rig, Root = face, Shown = false}
	pcall(MrBagModel.Pose, rig, face, {Time = os.clock(), Agitation = 0})
end

-- onDone(skipped): se llama una sola vez al terminar, saltar o cortarse
function Intro:Play(onDone)
	if self.Playing then
		return
	end
	self.Playing = true
	self.Token += 1
	local token = self.Token
	Players.LocalPlayer:SetAttribute("InCinematic", true)
	self.OnDone = onDone
	self.Skipped = false

	self.SkipHint.Text = Common.Pick("Press Space or Enter to skip", "Tap anywhere to skip")
	self.Fade.BackgroundTransparency = 0
	self.Caption.TextTransparency = 1
	self.Title.TextTransparency = 1
	self.Sub.TextTransparency = 1
	self.Gui.Enabled = true
	for _, bar in ipairs(self.Bars) do
		bar.Size = UDim2.new(1, 0, 0, 0)
		self:_tween(bar, {Size = UDim2.new(1, 0, 0.11, 0)}, 1.2)
	end
	self.Bars[2].Position = UDim2.new(0, 0, 1, 0)
	self.Bars[2].AnchorPoint = Vector2.new(0, 1)
	self:_tween(self.Bars[2], {Position = UDim2.new(0, 0, 1, 0)}, 0.01)

	local cam = workspace.CurrentCamera
	local shots = resolveShots(self.Shots)
	-- Carga la narracion mientras empieza la cinematica
	if Voice then
		for _, shot in ipairs(if #shots >= 2 then shots else self.Shots) do
			pcall(Voice.Preload, shot.Text, "Narrator", {Priority = 2})
		end
	end
	self.Saved = cam and {FieldOfView = cam.FieldOfView} or nil
	local current = nil
	if cam and #shots >= 2 then
		self:_makeEffects()
		self:_hideCharacter(true)
		cam.CameraType = Enum.CameraType.Scriptable
		cam.FieldOfView = 56
		RunService:BindToRenderStep(self.Name, Enum.RenderPriority.Camera.Value + 2, function()
			local s = current
			if not s or not cam then
				return
			end
			local t = os.clock()
			local a = math.clamp((t - s.Start) / s.Time, 0, 1)
			local ease = a * a * (3 - 2 * a)
			-- Pulso de camara de mano: muy suave; el trueno la sacude un instante
			local sway = Vector3.new(math.sin(t * 0.9) * 0.05, math.cos(t * 0.7) * 0.04, math.sin(t * 0.6) * 0.03)
			local bump = 0
			if self.Shake then
				bump = math.max(0, 1 - (t - self.Shake) / 0.5)
			end
			sway += Vector3.new(math.sin(t * 61) * 0.06 * bump, math.cos(t * 53) * 0.05 * bump, 0)
			local pos = s.CamA:Lerp(s.CamB, ease) + sway
			local look = s.LookA:Lerp(s.LookB, ease)
			local roll = math.rad((s.Roll or 0) * a)
			cam.CFrame = CFrame.lookAt(pos, look) * CFrame.Angles(0, 0, roll)
			cam.FieldOfView = s.FovA + (s.FovB - s.FovA) * ease
			if self.DoF then
				local dist = (look - pos).Magnitude
				self.DoF.FocusDistance = dist
				self.DoF.InFocusRadius = math.max(10, dist * 0.45)
			end
			if self.RainPart then
				self.RainPart.CFrame = CFrame.new(pos.X, pos.Y + 30, pos.Z)
			end
			-- La silueta: aparece con el relampago y mira hacia la camara
			local b = self.Bolsa
			if b and s.Bolsa then
				local since = t - s.Start
				if since >= s.Bolsa.AppearAt and not b.Shown then
					b.Shown = true
					pcall(MrBagModel.SetFade, b.Rig, 0)
				end
				if since >= s.Bolsa.EyeAt and not b.Eye then
					b.Eye = true
					pcall(MrBagModel.SetEyeGlow, b.Rig, true)
				end
				pcall(MrBagModel.Pose, b.Rig, b.Root, {Time = t, Agitation = 0.1, Tilt = 0.15})
			end
		end)
		self.Bound = true
	end

	task.spawn(function()
		local ok = true
		-- Planos
		for i, shot in ipairs(shots) do
			if not (self.Bound or false) then
				break
			end
			shot.Start = os.clock()
			current = shot
			self.Caption.Text = shot.Text
			self:_setRain(shot.Rain == true)
			if self.Rain and shot.Rain and i == 1 then
				self.Rain.Rate = 1400
			end
			self:_hideCharacter(true)
			self:_showOverlay(shot)
			if shot.Bolsa and not self.Bolsa then
				self:_makeBolsa(shot.Bolsa)
			end
			if shot.Bolsa and not self.Lamp then
				-- El poste de la calle parpadea un momento y se apaga cuando aparece la silueta
				local street = workspace:FindFirstChild("Street")
				local head = street and street:FindFirstChild("LampHead")
				local light = head and head:FindFirstChildWhichIsA("Light")
				if light then
					local wasOn = light.Enabled
					self.Lamp = {Light = light, WasOn = wasOn}
					task.spawn(function()
						local untilT = os.clock() + shot.Time
						while os.clock() < untilT and self.Token == token and self.Playing do
							light.Enabled = math.random() > 0.4
							task.wait(0.08 + math.random() * 0.25)
						end
						light.Enabled = wasOn
					end)
				end
			end
			for _, ft in ipairs(shot.Flash or {}) do
				task.delay(ft, function()
					self:_lightning(token, true)
				end)
			end
			self:_tween(self.Fade, {BackgroundTransparency = 1}, FADE)
			if not self:_wait(token, 0.5) then
				ok = false
				break
			end
			self:_tween(self.Caption, {TextTransparency = 0}, 0.4)
			local voiceHandle = self:_say(shot.Text)
			if not self:_wait(token, shot.Time - 1.2) then
				ok = false
				break
			end
			-- La toma dura al menos lo que dura la narracion
			if not self:_waitVoice(token, voiceHandle, 8) then
				ok = false
				break
			end
			self:_tween(self.Caption, {TextTransparency = 1}, 0.3)
			if not self:_wait(token, 0.3) then
				ok = false
				break
			end
			self:_tween(self.Fade, {BackgroundTransparency = 0}, 0.4)
			if not self:_wait(token, 0.4) then
				ok = false
				break
			end
		end
		self:_setRain(false)
		-- Sin mapa: solo los textos sobre negro
		if ok and not self.Bound then
			for _, def in ipairs(self.Shots) do
				self:_showOverlay(def)
				self.Caption.Text = def.Text
				self:_tween(self.Caption, {TextTransparency = 0}, 0.5)
				local voiceHandle = self:_say(def.Text)
				if not self:_wait(token, 2.6) then
					ok = false
					break
				end
				if not self:_waitVoice(token, voiceHandle, 8) then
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
			self:_clearOverlay()
			self:_removeEffects()
			self:_tween(self.Title, {TextTransparency = 0}, 0.8)
			if self:_wait(token, 0.9) then
				self:_tween(self.Sub, {TextTransparency = 0}, 0.6)
				ok = self:_wait(token, 2.0)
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
	if Voice then
		pcall(Voice.Cancel, "Narration")
	end
	if self.Bound then
		pcall(function()
			RunService:UnbindFromRenderStep(self.Name)
		end)
		self.Bound = false
	end
	self:_clearOverlay()
	self:_removeEffects()
	self:_hideCharacter(false)
	Players.LocalPlayer:SetAttribute("InCinematic", nil)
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
	self.Flash.BackgroundTransparency = 1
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
