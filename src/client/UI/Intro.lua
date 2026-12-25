-- Intro (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Intro
-- Cinematica inicial del modo rapido (unos 45 s) y el reproductor de planos que tambien usa la final (UI/Ending).
-- La historia: la tienda y su ventanilla, una vecina que no es quien dice ser, los tres monstruos rondando adentro y, al
-- final, ellos mismos cuentan por que vienen, cada vez mas cerca con cada relampago.
-- Efectos propios que se quitan al terminar: lluvia fuerte (solo en las tomas de afuera), relampagos, correccion de color,
-- profundidad de campo, vineta, franjas de cine, musica y actores (UI/Stage).
-- Se salta con el boton, Space o Enter; tocar la pantalla pide un segundo toque (se saltaba sin querer en celular).
-- Mientras hay una cinematica el jugador tiene el atributo local InCinematic (las demas interfaces se esconden).
--
-- Las tomas se escriben con coordenadas del mapa de la tienda (interior x -20..20, z -7.5..20; la fachada mira hacia -Z)
-- y se anclan a una pieza que se busca por nombre: si el mapa se corre, las tomas y los actores se corren con la pieza.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Stage = require(script.Parent:WaitForChild("Stage"))
local Ramp = Stage.Ramp

-- Voz del narrador (opcional: si falla, la cinematica sigue sin voz)
local Voice = nil
pcall(function()
	Voice = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Voice"))
end)

local Intro = {}
Intro.__index = Intro

local FADE = 0.35
local TOP_BAR, LOW_BAR = 0.1, 0.17 -- la franja de abajo es mas alta: ahi van los subtitulos, nunca sobre la imagen

-- Cada plano:
--   Anchor = {ruta dentro de Workspace.Store, posicion que tiene esa pieza en el mapa actual}
--   Time = duracion minima (se alarga si la voz dura mas); CamA/CamB y LookA/LookB = camara y mirada al empezar y al terminar
--   FovA/FovB; Move = "out" (arranca y frena suave al final), "line" (parejo); si no, suave en las dos puntas
--   Lines = {{At = segundo, Id = voz, Text = subtitulo}, ...}; cada una espera a que termine la anterior
--   Rain = lluvia fuerte local; Flash = segundos en que cae un relampago; Cues = {{At, "Sonido", opciones}}
--   Cut = true entra sin fundido, cortando desde el plano anterior; End = "black" termina de golpe en negro
--   Act(stage, at) prepara los actores y devuelve paso(t); at(x, y, z) da la posicion ya corrida con el ancla
local SIGN = {"Sign", Vector3.new(0, 10.55, -9)}
local COUNTER = {"Counter", Vector3.new(0, 1.1, -6.5)}

local SHOTS = {
	-- 1. Travelling bajo la lluvia hacia el letrero de neon
	{Anchor = SIGN, Time = 4.4, Rain = true, Flash = {1.2}, Cues = {{2.1, "CarPass", {Volume = 0.35}}},
		CamA = Vector3.new(-6, 2.2, -47), CamB = Vector3.new(-1.2, 5.6, -27), LookA = Vector3.new(1, 5.2, -8.5), LookB = Vector3.new(0, 9.6, -8.5), FovA = 58, FovB = 44,
		Lines = {{At = 0.5, Id = "NAR_1", Text = "Ms. Alice runs the little corner store at the end of the street."}}},
	-- 2. Adentro: el reloj, y debajo el recado que dejo
	{Anchor = COUNTER, Time = 6, Move = "out",
		CamA = Vector3.new(-6.2, 6.6, 3.4), CamB = Vector3.new(-9.1, 5.5, -3.0), LookA = Vector3.new(-10, 8.7, -7.4), LookB = Vector3.new(-9.7, 5.1, -7.4), FovA = 46, FovB = 38,
		Lines = {{At = 0.4, Id = "NAR_2", Text = "But she never comes in at night. Tonight, you cover her shift, from 10 PM to 5 AM."}}},
	-- 3. Una vecina espera en la ventanilla; voltea a ver la calle
	{Anchor = SIGN, Time = 3.6, Rain = true,
		CamA = Vector3.new(9.2, 3.0, -18.5), CamB = Vector3.new(6.0, 3.7, -14.8), LookA = Vector3.new(0.3, 4.2, -9.6), LookB = Vector3.new(0.2, 4.4, -9.8), FovA = 46, FovB = 40,
		Lines = {{At = 0.5, Id = "NAR_3", Text = "The neighbors stop by the window to buy their stuff."}},
		Act = function(stage, at)
			local her = stage:Neighbor("MrsMartha")
			local cf = CFrame.lookAt(at(0, 0.2, -10.2), at(0, 0.2, 0))
			her:Place(cf)
			return function(t)
				her:Head(62 * Ramp(t, 1.3, 2.1) - 62 * Ramp(t, 3.1, 3.7), 0, 0)
			end
		end},
	-- 4. Lo mismo desde adentro: la cabeza se ladea de mas, y el relampago ensena quien esta detras
	{Anchor = SIGN, Time = 5, Cut = true, Rain = true, Flash = {2.7}, Move = "line",
		CamA = Vector3.new(0.5, 4.9, -3.4), CamB = Vector3.new(0.15, 4.85, -5.2), LookA = Vector3.new(0, 4.7, -10), LookB = Vector3.new(0.3, 5.0, -10.4), FovA = 48, FovB = 40,
		Lines = {{At = 0.3, Id = "NAR_4", Text = "But some of them... aren't who they say they are."}},
		Act = function(stage, at)
			local her = stage:Neighbor("MrsMartha", "Copycat")
			her:Place(CFrame.lookAt(at(0, 0.2, -10.2), at(0, 0.2, 0)))
			local pete = stage:Monster("Smiler")
			pete:Fade(1)
			local spot = CFrame.lookAt(at(2.7, 0.2, -12.9), at(0.4, 0.2, -4))
			return function(t)
				her:Head(0, -4 * Ramp(t, 1, 3), 38 * Ramp(t, 1.1, 3.2))
				pete:Pose(spot, {Peek = 0.7, Tilt = 0.6, LookAt = at(0, 5, -4)})
				pete:Fade(if t >= 2.72 then 0 else 1)
			end
		end},
	-- 5. Un pasillo: una lata que nadie empujo rueda sola y se detiene frente a la camara
	{Anchor = {"Markers.FloorSpot2", Vector3.new(4.75, 0, 7)}, Time = 4.2, Move = "out", Cues = {{0.3, "CanRoll", {Volume = 0.7}}},
		CamA = Vector3.new(4.75, 1.3, 1.6), CamB = Vector3.new(4.75, 1.9, 3.6), LookA = Vector3.new(4.6, 1.6, 20), LookB = Vector3.new(4.6, 1.5, 16), FovA = 54, FovB = 46,
		Lines = {{At = 0.4, Id = "NAR_5", Text = "Keep an eye on the store, too. Things change when you're not looking."}},
		Act = function(stage, at)
			local assets = ReplicatedStorage:FindFirstChild("Assets")
			local shop = assets and assets:FindFirstChild("Shop11")
			local source = shop and shop:FindFirstChild("CanTomato")
			if not source then
				return nil
			end
			local can = source:Clone()
			can.Anchored, can.CanCollide, can.CanQuery, can.CanTouch = true, false, false, false
			local r = can.Size.X / 2
			stage:Prop(can)
			return function(t)
				local k = 1 - (1 - math.clamp(t / 3.1, 0, 1)) ^ 2.4
				local z = 17.5 - 7.2 * k
				local sway = math.sin(z * 0.8) * 0.12
				can.CFrame = CFrame.new(at(4.7 + sway, r, z)) * CFrame.Angles(-(17.5 - z) / r, 0, 0) * CFrame.Angles(0, 0, math.rad(90))
			end
		end},
	-- 6. El cuarto frio: Carla cruza entre la camara y la puerta
	{Anchor = {"Rooms.Cooler.DoorPoint", Vector3.new(25.5, 0.5, 14.75)}, Time = 4, Cues = {{0.5, "SpiderSteps", {Volume = 0.8}}},
		CamA = Vector3.new(4.5, 2.2, 15.0), CamB = Vector3.new(6.6, 2.4, 15.2), LookA = Vector3.new(25.5, 3.8, 14.75), LookB = Vector3.new(25.5, 3.9, 14.75), FovA = 50, FovB = 44,
		Lines = {{At = 0.4, Id = "NAR_6", Text = "If the lights go out, hide in the cooler and shut the door."}},
		Act = function(stage, at)
			local carla = stage:Monster("Listener")
			return function(t)
				local z = 5.5 + 15 * math.clamp((t - 0.3) / 4.6, 0, 1)
				carla:Pose(CFrame.lookAt(at(14.6, 0, z), at(14.4, 0, z + 5)), {})
			end
		end},
	-- 7. La bodega: Tomas de espaldas; se da la vuelta
	{Anchor = {"Rooms.Bodega.DoorPoint", Vector3.new(-25.5, 0.5, 11.75)}, Time = 3.8, Cut = true, Cues = {{1.3, "TomasBreath", {Volume = 0.7}}}, End = "black",
		CamA = Vector3.new(-6.4, 4.2, 14.2), CamB = Vector3.new(-9.2, 4.4, 14.0), LookA = Vector3.new(-18, 5.2, 12.4), LookB = Vector3.new(-17.6, 7.1, 12.6), FovA = 52, FovB = 38,
		Lines = {{At = 0.3, Id = "NAR_7", Text = "Or in the storeroom. Close the door behind you."}},
		Act = function(stage, at)
			local tomas = stage:Monster("MrBag")
			return function(t)
				local turn = Ramp(t, 1.5, 3.2)
				local cf = CFrame.lookAt(at(-17.6, 0, 12.6), at(-27, 0, 12)) * CFrame.Angles(0, math.rad(-176) * turn, 0)
				tomas:Pose(cf, {Crouch = 0.25, Tilt = 0.5 * turn, LookAt = if turn > 0.4 then at(-9.2, 4.4, 14.0) else nil})
			end
		end},
	-- 8. La calle, pegados a la ventanilla: los tres, mas cerca con cada relampago, cuentan por que vienen
	{Anchor = SIGN, Time = 10, Rain = true, Flash = {0.9, 4.1, 7.6}, Move = "line", Roll = 2, End = "black",
		CamA = Vector3.new(0.6, 4.6, -8.6), CamB = Vector3.new(0.2, 4.4, -9.4), LookA = Vector3.new(0, 4.6, -30), LookB = Vector3.new(0, 5.0, -20), FovA = 44, FovB = 54,
		Lines = {
			{At = 1.5, Id = "W_1", Text = "We used to live on this street."},
			{At = 4.7, Id = "W_2", Text = "One cold night, we knocked. Nobody answered."},
			{At = 8.2, Id = "W_3", Text = "Now... we want to come in."},
		},
		Act = function(stage, at, shot)
			local cast = {
				{Actor = stage:Monster("MrBag"), Spots = {Vector3.new(-8, 0, -43), Vector3.new(-4.6, 0, -27), Vector3.new(-3.0, 0, -18.6)}, Tilt = 0.35},
				{Actor = stage:Monster("Listener"), Spots = {Vector3.new(7.5, 0, -44), Vector3.new(5.2, 0, -26), Vector3.new(3.5, 0, -16.4)}, Tilt = -0.3},
				{Actor = stage:Monster("Smiler"), Spots = {Vector3.new(0.6, 0, -46), Vector3.new(0.8, 0, -30), Vector3.new(0.6, 0, -20.2)}, Tilt = 0.7},
			}
			for _, one in ipairs(cast) do
				one.Actor:Fade(1)
			end
			-- La luz de la tienda sale por la ventanilla y los alcanza
			local glow = Instance.new("Part")
			glow.Anchored, glow.CanCollide, glow.CanQuery, glow.CanTouch, glow.Transparency = true, false, false, false, 1
			glow.Size = Vector3.one * 0.4
			glow.CFrame = CFrame.lookAt(at(0, 6.2, -8.4), at(0, 3, -26))
			local spill = Instance.new("SpotLight")
			spill.Face, spill.Angle, spill.Range, spill.Brightness = Enum.NormalId.Front, 95, 46, 1.5
			spill.Color = Color3.fromRGB(255, 226, 184)
			spill.Parent = glow
			stage:Prop(glow)
			return function(t)
				local step = 0
				for i, ft in ipairs(shot.Flash) do
					if t >= ft + 0.04 then
						step = i
					end
				end
				for _, one in ipairs(cast) do
					local spot = one.Spots[math.max(step, 1)]
					local pos = at(spot.X, 0.05, spot.Z)
					one.Actor:Pose(CFrame.lookAt(pos, at(0, 0.05, -4)), {Tilt = one.Tilt, Reach = if step == 3 then 0.35 else 0, LookAt = at(0.3, 4.5, -9)})
					one.Actor:Fade(if step > 0 then 0 else 1)
				end
			end
		end},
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
			shot.Shift = d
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

-- deps: {Sounds, Name, Shots, Title, Subtitle, Dawn, Music, CharacterBuilder, PortraitSource, Config}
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

	-- Toda la pantalla es un boton para saltar la cinematica
	local tap = make("TextButton", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 1,
	}, sg)
	-- Tocar una vez avisa; el segundo toque la salta
	tap.Activated:Connect(function()
		if self.TapAt and os.clock() - self.TapAt < 2.5 then
			self:Skip()
			return
		end
		self.TapAt = os.clock()
		self.SkipHint.Text = Common.Pick("Click again to skip", "Tap again to skip")
		self.SkipHint.Visible = true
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
			Size = UDim2.new(1, 0, if top then TOP_BAR else LOW_BAR, 0),
			Position = if top then UDim2.new(0, 0, 0, 0) else UDim2.new(0, 0, 1 - LOW_BAR, 0),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 3,
		}, sg))
	end

	-- Subtitulos: una franja abajo (sobre la barra negra) con ancho maximo; el boton SKIP va arriba a la derecha, fuera de la franja
	self.Caption = label(sg, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0.84, 0, LOW_BAR - 0.02, 0),
		Position = UDim2.new(0.5, 0, 1 - LOW_BAR / 2, 0),
		Font = Common.TYPE,
		TextColor3 = Color3.fromRGB(240, 232, 215),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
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
		Size = UDim2.new(0, 130, 0, 44),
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
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter
			or input.KeyCode == Enum.KeyCode.ButtonA then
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
	local k = self.Caption:FindFirstChildOfClass("UITextSizeConstraint")
	if k then
		k.MaxTextSize = if c then 19 else 28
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

-- Reproduce la voz de un subtitulo. Devuelve su handle o nil si no hay audio.
function Intro:_say(line)
	if not Voice or not line.Id or not Voice.Has(line.Id) then
		return nil
	end
	return Voice.PlayLine(line.Id, {Channel = "Narration", Speaker = "Narrator"})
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
	if self.Stage then
		self.Stage:Clear()
	end
	self.Step = nil
	if self.Music then
		local music = self.Music
		self.Music = nil
		self:_tween(music, {Volume = 0}, 1.2)
		task.delay(1.3, function()
			music:Destroy()
		end)
	end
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

-- Actores del plano: borra los de antes y arma los nuevos
function Intro:_setActors(shot)
	self.Stage = self.Stage or Stage.new(self.Deps)
	self.Stage:Clear()
	self.Step = nil
	if shot.Act then
		local d = shot.Shift
		local ok, step = pcall(shot.Act, self.Stage, function(x, y, z)
			return Vector3.new(x, y, z) + d
		end, shot)
		if ok then
			self.Step = step
		else
			warn("Cinematica: no se pudieron armar los actores: " .. tostring(step))
			self.Stage:Clear()
		end
	end
end

-- Segundos que dura el plano: su tiempo minimo o lo que tarden las voces
local function lengthOf(shot)
	local finish = shot.Time
	local free = 0
	for _, line in ipairs(shot.Lines or {}) do
		local start = math.max(line.At, free)
		free = start + (if Voice and line.Id then Voice.Duration(line.Id) else 0) + 0.25
		finish = math.max(finish, free + 0.35)
	end
	return finish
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

	self.SkipHint.Text = Common.Pick("Press Space or Enter to skip", "Tap anywhere to skip", "Press A to skip")
	self.Fade.BackgroundTransparency = 0
	self.Caption.TextTransparency = 1
	self.Title.TextTransparency = 1
	self.Sub.TextTransparency = 1
	self.Gui.Enabled = true
	for i, bar in ipairs(self.Bars) do
		bar.Size = UDim2.new(1, 0, 0, 0)
		self:_tween(bar, {Size = UDim2.new(1, 0, if i == 1 then TOP_BAR else LOW_BAR, 0)}, 1.2)
	end
	self.Bars[2].Position = UDim2.new(0, 0, 1, 0)
	self.Bars[2].AnchorPoint = Vector2.new(0, 1)
	self:_tween(self.Bars[2], {Position = UDim2.new(0, 0, 1, 0)}, 0.01)

	local cam = workspace.CurrentCamera
	local shots = resolveShots(self.Shots)
	self.TapAt = nil
	if Voice then
		task.spawn(Voice.Preload) -- por si todavia no bajan los audios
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
			local a = math.clamp((t - s.Start) / s.Length, 0, 1)
			local ease = if s.Move == "line" then a elseif s.Move == "out" then 1 - (1 - a) ^ 2.2 else a * a * (3 - 2 * a)
			-- Pulso de camara de mano: muy suave; el trueno la sacude un instante
			local sway = Vector3.new(math.sin(t * 0.9) * 0.05, math.cos(t * 0.7) * 0.04, math.sin(t * 0.6) * 0.03)
			local bump = 0
			if self.Shake and not GuiService.ReducedMotionEnabled then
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
			if self.Step then
				local ok, err = pcall(self.Step, t - s.Start)
				if not ok then
					self.Step = nil
					warn("Cinematica: " .. tostring(err))
				end
			end
		end)
		self.Bound = true
	end
	if self.Deps.Music then
		self.Music = self.Deps.Sounds.Loop(self.Deps.Music, nil, {Volume = 0})
		if self.Music then
			self:_tween(self.Music, {Volume = self.Deps.Sounds.VolumeOf(self.Deps.Music)}, 2)
		end
	end

	task.spawn(function()
		-- Un respiro en negro: el mapa y las luces terminan de cargar cuando se viene de la sala
		local ok = self:_wait(token, 1.8)
		if not ok then
			return
		end
		-- Planos
		for i, shot in ipairs(shots) do
			if not (self.Bound or false) then
				break
			end
			if i > 1 and not shot.Cut then
				self.Fade.BackgroundTransparency = 0
			end
			self:_setActors(shot)
			shot.Length = lengthOf(shot)
			shot.Start = os.clock()
			current = shot
			self:_setRain(shot.Rain == true)
			self:_hideCharacter(true)
			self:_showOverlay(shot)
			for _, ft in ipairs(shot.Flash or {}) do
				task.delay(ft, function()
					self:_lightning(token, true)
				end)
			end
			for _, cue in ipairs(shot.Cues or {}) do
				task.delay(cue[1], function()
					if self.Token == token and self.Playing then
						self.Deps.Sounds.Play(cue[2], nil, cue[3])
					end
				end)
			end
			self:_tween(self.Fade, {BackgroundTransparency = 1}, if shot.Cut then 0.01 else FADE)
			-- Subtitulos y voz, uno tras otro
			for _, line in ipairs(shot.Lines or {}) do
				if not self:_wait(token, line.At - (os.clock() - shot.Start)) then
					ok = false
					break
				end
				self.Caption.Text = line.Text
				self:_tween(self.Caption, {TextTransparency = 0}, 0.25)
				local handle = self:_say(line)
				if not handle and not self:_wait(token, math.max(1.6, #line.Text * 0.05)) then
					ok = false
					break
				end
				if not self:_waitVoice(token, handle, 12) or not self:_wait(token, 0.2) then
					ok = false
					break
				end
				self:_tween(self.Caption, {TextTransparency = 1}, 0.25)
			end
			local nextShot = shots[i + 1]
			local fadeOut = if shot.End == "black" or (nextShot and nextShot.Cut) then 0 else 0.35
			if not ok or not self:_wait(token, shot.Length - (os.clock() - shot.Start) - fadeOut) then
				ok = false
				break
			end
			if shot.End == "black" then
				self.Fade.BackgroundTransparency = 0
				if not self:_wait(token, 0.35) then
					ok = false
					break
				end
			elseif fadeOut > 0 then
				self:_tween(self.Fade, {BackgroundTransparency = 0}, fadeOut)
				if not self:_wait(token, fadeOut) then
					ok = false
					break
				end
			end
		end
		self:_setRain(false)
		-- Sin mapa: solo los textos sobre negro
		if ok and not self.Bound then
			for _, def in ipairs(self.Shots) do
				self:_showOverlay(def)
				for _, line in ipairs(def.Lines or {}) do
					self.Caption.Text = line.Text
					self:_tween(self.Caption, {TextTransparency = 0}, 0.4)
					local handle = self:_say(line)
					if not self:_wait(token, 2.4) or not self:_waitVoice(token, handle, 12) then
						ok = false
						break
					end
					self:_tween(self.Caption, {TextTransparency = 1}, 0.4)
					if not self:_wait(token, 0.5) then
						ok = false
						break
					end
				end
				if not ok then
					break
				end
			end
		end
		-- Tarjeta final
		if ok then
			self:_clearOverlay()
			self.Fade.BackgroundTransparency = 0
			self:_removeEffects()
			for _, cue in ipairs(self.Deps.TitleCues or {}) do
				task.delay(cue[1], function()
					if self.Token == token and self.Playing then
						self.Deps.Sounds.Play(cue[2], nil, cue[3])
					end
				end)
			end
			self:_tween(self.Title, {TextTransparency = 0}, 0.8)
			if self:_wait(token, 0.9) then
				self:_tween(self.Sub, {TextTransparency = 0}, 0.6)
				ok = self:_wait(token, 2.4)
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
