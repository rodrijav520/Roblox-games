-- Common (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Common
-- Colores, fuentes y ayudantes para armar la interfaz. Todo el texto usa tamano fijo para que se lea parejo.

local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local BookArt = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("BookArt"))

local Common = {}

-- Tamanos de letra unicos para toda la interfaz
Common.TEXT = {Small = 15, Body = 18, Large = 22, Title = 28, Huge = 34}

Common.DARK = Color3.fromRGB(20, 22, 30)
Common.PAPER = Color3.fromRGB(236, 224, 190)
Common.PAPER_DARK = Color3.fromRGB(196, 176, 132)
Common.INK = Color3.fromRGB(38, 30, 24)
Common.INK_SOFT = Color3.fromRGB(96, 80, 62)
Common.RED = Color3.fromRGB(150, 28, 24)
Common.WHITE = Color3.fromRGB(240, 240, 240)
Common.BROWN = Color3.fromRGB(120, 92, 52)

-- HUD: placas esmaltadas y etiquetas de papel
Common.PLATE = Color3.fromRGB(27, 22, 18)
Common.PLATE_LOW = Color3.fromRGB(62, 51, 42)          -- huecos: barra vacia, segmento apagado
Common.PLATE_ALPHA = 0.1
Common.BRASS = Color3.fromRGB(201, 168, 106)
Common.BRASS_ALPHA = 0.45
Common.BRASS_LIVE = Color3.fromRGB(224, 176, 74)       -- solo monedas y lo que esta activo
Common.CREAM = Color3.fromRGB(243, 231, 203)
Common.ENAMEL_RED = Color3.fromRGB(168, 51, 42)
Common.ENAMEL_GREEN = Color3.fromRGB(70, 128, 82)
Common.ENAMEL_GREEN_DEEP = Color3.fromRGB(50, 102, 62) -- fondo de boton: la crema encima pasa de 4.5:1
Common.GREEN_INK = Color3.fromRGB(38, 92, 54)          -- texto sobre papel
Common.RED_INK = Color3.fromRGB(142, 38, 30)
Common.SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)

-- Iconos con imagen: nombre en BookArt.Set (a color, fondo transparente). Los demas usan el dibujo de paintIcon.
Common.ICONS = {
	book = "Book", report = "Report", light = "Light", coin = "Coin", clock = "Clock", task = "Task",
	shutter = "Shutter", sell = "Sell", camera = "GateCamera", bell = "Bell",
}
-- Textura de papel del pedido y de las tareas. "" = solo degradado.
Common.TICKET_IMAGE = ""

local function font(name, fallback)
	local ok, f = pcall(function()
		return (Enum.Font :: any)[name]
	end)
	if ok and f then
		return f
	end
	return fallback
end

-- Maquina de escribir para la carta y el cuaderno; letra a mano para notas al margen
Common.TYPE = font("SpecialElite", Enum.Font.Code)
Common.HAND = font("Kalam", Enum.Font.Cartoon)
Common.TITLE = font("Creepster", Enum.Font.Fantasy)
Common.UI = Enum.Font.GothamMedium
Common.UI_BOLD = Enum.Font.GothamBold

-- Menor tamano de letra permitido en toda la interfaz (en celular la escala nunca baja de 1: son 12 px reales)
Common.MIN_TEXT = 12

-- Interfaz tactil: lo dice UserInputService.PreferredInput (cambia solo si el jugador cambia de control)
local warnedPreferred = false
function Common.IsTouchUI()
	local ok, preferred = pcall(function()
		return UserInputService.PreferredInput
	end)
	if ok and preferred ~= nil then
		return preferred == Enum.PreferredInput.Touch
	end
	if not warnedPreferred then
		warnedPreferred = true
		warn("PreferredInput no disponible: " .. tostring(preferred))
	end
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- fn() cuando el jugador cambia de tipo de control (teclado, toque, mando)
function Common.OnInputKindChanged(fn)
	local ok, err = pcall(function()
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fn)
	end)
	if not ok then
		warn("Sin aviso de cambio de control: " .. tostring(err))
		UserInputService.LastInputTypeChanged:Connect(fn)
	end
end

-- Texto distinto para PC y celular
function Common.Pick(pcText, touchText, padText)
	if padText and Common.IsGamepad() then
		return padText
	end
	return if Common.IsTouchUI() then touchText else pcText
end

function Common.IsGamepad()
	return UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
end

-- Con mando, marca el boton por donde se empieza; sin mando no hace nada
function Common.Focus(button)
	GuiService.SelectedObject = if Common.IsGamepad() then button else nil
end

-- Panel que se maneja con mando: al abrirse marca su primer boton y con B se cierra
function Common.PadPanel(frame, close)
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		local selected = GuiService.SelectedObject
		if frame.Visible then
			if Common.IsGamepad() then
				task.defer(GuiService.Select, GuiService, frame)
			end
		elseif selected and selected:IsDescendantOf(frame) then
			GuiService.SelectedObject = nil
		end
	end)
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonB and frame.Visible and close then
			close()
		end
	end)
end

-- Boton de invitar amigos: solo se muestra si Roblox lo permite en esta cuenta
function Common.BindInvite(button)
	local social, player = game:GetService("SocialService"), game:GetService("Players").LocalPlayer
	task.spawn(function()
		local ok, yes = pcall(social.CanSendGameInviteAsync, social, player)
		if not ok then
			warn("[Common] invitaciones: " .. tostring(yes))
		end
		button.Visible = ok and yes == true
	end)
	button.Activated:Connect(function()
		local ok, err = pcall(social.PromptGameInvite, social, player)
		if not ok then
			warn("[Common] invitar: " .. tostring(err))
		end
	end)
end

-- Vibracion del celular o del mando (HapticEffect: solo suena donde hay motor)
local haptics = {}
function Common.Rumble(kind)
	local effect = haptics[kind]
	if not effect then
		effect = Instance.new("HapticEffect")
		effect.Type = Enum.HapticEffectType[kind]
		effect.Parent = workspace
		haptics[kind] = effect
	end
	effect:Play()
end

---------------------------------------------------------------------
-- Zonas de pantalla (un solo sistema para todas las interfaces)
-- Modo compacto = celular (tactil) o pantalla baja. Todas las medidas estan en puntos de diseno: ya dividas entre la escala.
-- Zonas (nada se encima y el centro queda libre):
--   linea de los botones de Roblox: HUD (hora, noche, monedas) en el espacio libre; si no cabe, baja a la primera fila
--   arriba al centro: UN solo hueco de mensajes (UI/Notice)
--   arriba a la izquierda: tareas de la tienda (contador plegable)
--   arriba a la derecha: columna de botones (Libro, Reportar, Linterna); a su izquierda la camara y revivir
--   abajo al centro: pedido; espectador y ofrecimiento de vida extra usan ese mismo hueco
--   abajo a la izquierda (joystick) y abajo a la derecha (salto) quedan libres
---------------------------------------------------------------------
function Common.IsCompact(vp)
	return Common.IsTouchUI() or vp.Y < 520
end

function Common.ComputeScale(vp, compact)
	if compact then
		-- Nunca menos de 1: asi 44 puntos de boton y 12 de letra son pixeles reales
		return math.clamp(math.min(vp.X / 800, vp.Y / 370), 1, 1.15)
	end
	return math.clamp(math.min(vp.X / 1280, vp.Y / 720), 1, 1.2)
end

-- Lo decide UIController al medir la barra de Roblox. Vive aqui porque ShopController tambien calcula las zonas.
Common.HudInTopbar = false
Common.HUD_MIN_W = 232

function Common.Zones(vp)
	local compact = Common.IsCompact(vp)
	local s = Common.ComputeScale(vp, compact)
	local w, h = vp.X / s, vp.Y / s
	local Z = {Compact = compact, Scale = s, W = w, H = h}
	if compact then
		Z.Margin = 8
		Z.HudY, Z.HudH = 2, 28 -- una sola linea delgada
		Z.HudW = 228
		Z.ColW, Z.BtnH, Z.BtnGap = 46, 46, 8 -- solo iconos
		Z.ColTop = 4
		Z.SideW, Z.SideBtnH = 112, 46
		Z.ChoreW = 168
		Z.FontHud, Z.FontNotice, Z.FontRow, Z.FontSmall, Z.FontButton, Z.FontBody = 17, 14, 14, 12, 14, 14
		Z.OrderW = math.clamp(w * 0.52, 360, 420)
		Z.OrderHead, Z.OrderTile, Z.OrderBtnW, Z.OrderBtnH = 28, 36, 66, 56
		-- Cinta del cliente (pedido plegado, lejos de la ventanilla)
		Z.CardW, Z.CardH = math.clamp(w * 0.42, 300, 350), 46
		Z.SpecW, Z.SpecH = math.clamp(w * 0.46, 300, 420), 46
		Z.Bottom = 4
		Z.SlotMaxW = math.clamp(w - 250, 300, 440) -- deja libres las esquinas (tareas y camara)
		Z.PillW = math.clamp(w - 420, 280, 380) -- aviso normal: pildora mas corta
	else
		Z.Margin = 12
		Z.HudY, Z.HudH = 6, 42
		Z.HudW = 372
		Z.ColW, Z.BtnH, Z.BtnGap = 84, 64, 8
		Z.ColTop = math.min(210, math.floor(h * 0.28)) -- bajo la lista de jugadores de Roblox
		Z.SideW, Z.SideBtnH = 170, 44
		Z.ChoreW = 236
		Z.FontHud, Z.FontNotice, Z.FontRow, Z.FontSmall, Z.FontButton, Z.FontBody = 20, 17, 16, 14, 17, 17
		Z.OrderW = math.clamp(w * 0.44, 520, 600)
		Z.OrderHead, Z.OrderTile, Z.OrderBtnW, Z.OrderBtnH = 36, 52, 100, 72
		Z.SpecW, Z.SpecH = 460, 56
		Z.Bottom = 12
		Z.SlotMaxW = math.clamp(w - 2 * (Z.ColW + Z.SideW + Z.Margin * 3), 300, 560)
	end
	Z.SlotY = if Common.HudInTopbar then 4 else Z.HudY + Z.HudH + 4
	return Z
end

local layoutListeners = {}
Common.Z = Common.Zones(Vector2.new(1280, 720))

-- Quien arma la pantalla (UIController, ShopController) publica aqui las zonas; los modulos se acomodan solos
function Common.SetZones(Z)
	Common.Z = Z
	for _, fn in ipairs(layoutListeners) do
		task.spawn(fn, Z)
	end
end

-- fn(Z) se llama ahora y cada vez que cambia la pantalla
function Common.OnLayout(fn)
	table.insert(layoutListeners, fn)
	task.spawn(fn, Common.Z)
end

-- Que la pantalla respete las zonas de Roblox (barra de arriba, muescas): CoreUISafeInsets
function Common.SafeGui(screenGui)
	screenGui.IgnoreGuiInset = false
	pcall(function()
		screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
		screenGui.ClipToDeviceSafeArea = false -- los fondos (Common.Bleed) si llegan al borde del telefono
	end)
end

-- Alarga un fondo oscuro mas alla de la zona segura: cuatro franjas alrededor que copian su color y transparencia
function Common.Bleed(frame)
	local M = 400
	for _, r in ipairs({
		{UDim2.new(0, -M, 0, -M), UDim2.new(0, M, 1, M * 2)}, {UDim2.new(1, 0, 0, -M), UDim2.new(0, M, 1, M * 2)},
		{UDim2.new(0, 0, 0, -M), UDim2.new(1, 0, 0, M)}, {UDim2.new(0, 0, 1, 0), UDim2.new(1, 0, 0, M)},
	}) do
		local f = Instance.new("Frame")
		f.Name = "Bleed"
		f.BorderSizePixel = 0
		f.Position, f.Size = r[1], r[2]
		f.ZIndex = frame.ZIndex
		local function sync()
			f.BackgroundColor3 = frame.BackgroundColor3
			f.BackgroundTransparency = frame.BackgroundTransparency
		end
		sync()
		frame:GetPropertyChangedSignal("BackgroundTransparency"):Connect(sync)
		frame:GetPropertyChangedSignal("BackgroundColor3"):Connect(sync)
		f.Parent = frame
	end
end

-- Marca guardada del jugador (flag replicado como atributo); nil si no existe
function Common.Flag(player, key)
	local ok, v = pcall(function()
		return player:GetAttribute(key)
	end)
	return ok and v or nil
end

-- Limita el tamano de un texto escalado (nunca menos de MIN_TEXT)
function Common.fit(textObject, minSize, maxSize)
	textObject.TextScaled = true
	local min = math.max(minSize or Common.MIN_TEXT, Common.MIN_TEXT)
	Common.make("UITextSizeConstraint", {MinTextSize = min, MaxTextSize = math.max(maxSize or 24, min)}, textObject)
	return textObject
end

-- Medida de un texto (ancho y alto) dentro de un ancho maximo
local TextService = game:GetService("TextService")
function Common.measure(text, size, font, maxWidth)
	local ok, v = pcall(function()
		return TextService:GetTextSize(text, size, font, Vector2.new(maxWidth, 10000))
	end)
	if ok and v then
		return v
	end
	return Vector2.new(maxWidth, size * 1.25)
end

function Common.make(className, props, parent)
	local obj = Instance.new(className)
	for k, v in pairs(props) do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end

function Common.corner(parent, radius)
	return Common.make("UICorner", {CornerRadius = UDim.new(0, radius or 8)}, parent)
end

function Common.stroke(parent, color, thickness, transparency)
	return Common.make("UIStroke", {
		Color = color,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

function Common.label(parent, props)
	local base = {
		BackgroundTransparency = 1,
		TextColor3 = Common.WHITE,
		Font = Common.UI,
		TextScaled = false,
		TextSize = 18,
		TextWrapped = true,
		Text = "",
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	if props.FontFace then
		base.Font = nil -- escribir Font despues borraria el FontFace pedido
	end
	return Common.make("TextLabel", base, parent)
end

function Common.button(parent, text, color, props)
	local base = {
		Text = text,
		BackgroundColor3 = color,
		TextColor3 = Common.WHITE,
		Font = Common.UI_BOLD,
		TextScaled = false,
		TextSize = 18,
		TextWrapped = true,
		AutoButtonColor = true,
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	if props.FontFace then
		base.Font = nil
	end
	local b = Common.make("TextButton", base, parent)
	Common.corner(b, 8)
	Common.make("UIPadding", {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, b)
	return b
end

---------------------------------------------------------------------
-- Piezas del HUD: placa, papel, boton esmaltado y casilla
---------------------------------------------------------------------
local SHADE_DOWN = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 190, 184))

-- Placa oscura con filo de laton. Devuelve el filo.
function Common.plate(frame)
	frame.BackgroundColor3 = Common.PLATE
	frame.BackgroundTransparency = Common.PLATE_ALPHA
	frame.BorderSizePixel = 0
	Common.corner(frame, 8)
	return Common.stroke(frame, Common.BRASS, 1.5, Common.BRASS_ALPHA)
end

-- Etiqueta de papel. tint = color base (por defecto el papel de siempre)
function Common.ticket(frame, tint)
	frame.BackgroundColor3 = tint or Common.PAPER
	frame.BackgroundTransparency = 0
	frame.BorderSizePixel = 0
	Common.corner(frame, 4)
	Common.make("UIGradient", {Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(232, 222, 202))}, frame)
	if Common.TICKET_IMAGE ~= "" then
		local paper = Common.make("ImageLabel", {
			Name = "Paper",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Image = Common.TICKET_IMAGE,
			ImageColor3 = tint or Color3.new(1, 1, 1),
			ScaleType = Enum.ScaleType.Crop,
			ZIndex = frame.ZIndex,
		}, frame)
		Common.corner(paper, 4)
	end
	return Common.stroke(frame, Color3.fromRGB(96, 66, 36), 1.5, 0.35)
end

-- Boton con volumen: el boton queda invisible (area de toque fija) y se escala solo la cara, asi nada se mueve
-- alrededor. inner = segundo filo por dentro, como letrero esmaltado. Devuelve {Face, Stroke}.
function Common.enamel(b, color, inner)
	local z = b.ZIndex
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	if not b:FindFirstChildOfClass("UICorner") then
		Common.corner(b, 8)
	end
	local shade = Common.make("Frame", {
		Name = "Shade",
		Position = UDim2.fromOffset(0, 2),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(8, 6, 4),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = z,
	}, b)
	Common.corner(shade, 8)
	local face = Common.make("Frame", {
		Name = "Face",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z + 1,
	}, b)
	Common.corner(face, 8)
	Common.make("UIGradient", {Rotation = 90, Color = SHADE_DOWN}, face)
	local stroke = Common.stroke(face, Common.BRASS, 1.5, Common.BRASS_ALPHA)
	if inner then
		local line = Common.make("Frame", {
			Name = "Inner",
			Position = UDim2.fromOffset(3, 3),
			Size = UDim2.new(1, -6, 1, -6),
			BackgroundTransparency = 1,
			ZIndex = z + 1,
		}, face)
		Common.corner(line, 5)
		Common.stroke(line, Common.CREAM, 1, 0.72)
	end
	local scale = Common.make("UIScale", {Scale = 1}, face)
	local pressed = false
	local function press(v)
		if pressed == (v < 1) then
			return
		end
		pressed = v < 1
		if GuiService.ReducedMotionEnabled then
			scale.Scale = v
		else
			TweenService:Create(scale, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = v}):Play()
		end
	end
	b.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			press(0.96)
		end
	end)
	b.InputEnded:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			press(1)
		end
	end)
	b.MouseLeave:Connect(function()
		press(1) -- el dedo o el mouse se salio sin soltar
	end)
	return {Face = face, Stroke = stroke}
end

-- Casilla de papel con la marca hecha a pluma. Devuelve la casilla y set(hecho).
function Common.checkbox(parent, size, zindex)
	local box = Common.make("Frame", {
		Name = "Check",
		Size = UDim2.fromOffset(size, size),
		Rotation = -3,
		BackgroundColor3 = Color3.fromRGB(250, 245, 230),
		BorderSizePixel = 0,
		ZIndex = zindex,
	}, parent)
	Common.corner(box, 2)
	Common.stroke(box, Common.INK_SOFT, 1.5, 0)
	local marks = {}
	for i, m in ipairs({{0.34, 0.6, 0.42, 48}, {0.68, 0.4, 0.86, -54}}) do
		local bar = Common.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(m[1], m[2]),
			Size = UDim2.fromScale(m[3], 0.18),
			Rotation = m[4],
			BackgroundColor3 = Common.GREEN_INK,
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = zindex + 1,
		}, box)
		Common.corner(bar, 2)
		marks[i] = bar
	end
	return box, function(done)
		marks[1].Visible = done == true
		marks[2].Visible = done == true
	end
end

-- Papel viejo: color base, manchas, borde oscuro y degradado hacia las orillas
function Common.agePaper(frame, seed)
	local rng = Random.new(seed or 3)
	Common.make("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(205, 186, 140)),
			ColorSequenceKeypoint.new(0.25, Color3.fromRGB(240, 230, 198)),
			ColorSequenceKeypoint.new(0.7, Color3.fromRGB(232, 218, 180)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 168, 120)),
		}),
		Rotation = rng:NextInteger(30, 60),
	}, frame)
	Common.stroke(frame, Color3.fromRGB(110, 86, 54), 2, 0.2)
	-- Manchas de agua y cafe
	for i = 1, 4 do
		local size = rng:NextInteger(50, 130)
		local stain = Common.make("Frame", {
			Name = "Stain",
			Size = UDim2.new(0, size, 0, size),
			Position = UDim2.new(rng:NextNumber(0.05, 0.85), 0, rng:NextNumber(0.05, 0.85), 0),
			BackgroundColor3 = Color3.fromRGB(150, 118, 72),
			BackgroundTransparency = rng:NextNumber(0.82, 0.92),
			BorderSizePixel = 0,
			ZIndex = frame.ZIndex,
		}, frame)
		Common.corner(stain, size)
		if i == 1 then
			-- Aro de taza
			stain.BackgroundTransparency = 1
			Common.stroke(stain, Color3.fromRGB(120, 86, 50), 3, 0.55)
		end
	end
end

-- Cinta adhesiva en una esquina
function Common.tape(parent, position, rotation, zindex)
	return Common.make("Frame", {
		Name = "Tape",
		Size = UDim2.new(0, 96, 0, 26),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Rotation = rotation,
		BackgroundColor3 = Color3.fromRGB(230, 222, 190),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = zindex,
	}, parent)
end

-- Una foto polaroid: marco blanco, foto (ViewportFrame) y pie de foto escrito a mano
function Common.polaroid(parent, props)
	local card = Common.make("Frame", {
		Name = props.Name or "Polaroid",
		Size = props.Size,
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Rotation = props.Rotation or 0,
		BackgroundColor3 = Color3.fromRGB(244, 240, 230),
		BorderSizePixel = 0,
		ZIndex = props.ZIndex or 1,
		LayoutOrder = props.LayoutOrder or 0,
	}, parent)
	Common.stroke(card, Color3.fromRGB(150, 140, 120), 1, 0.4)
	local captionHeight = props.CaptionHeight or 26
	local photo = Common.make("ViewportFrame", {
		Name = "Photo",
		Size = UDim2.new(1, -12, 1, -(captionHeight + 12)),
		Position = UDim2.new(0, 6, 0, 6),
		BackgroundColor3 = props.PhotoColor or Color3.fromRGB(30, 30, 32),
		Ambient = props.Ambient or Color3.fromRGB(150, 150, 150),
		LightColor = props.LightColor or Color3.fromRGB(235, 230, 220),
		LightDirection = props.LightDirection or Vector3.new(-0.4, -1, 0.5),
		ImageColor3 = props.Tint or Color3.fromRGB(225, 220, 208),
		BorderSizePixel = 0,
		ZIndex = (props.ZIndex or 1) + 1,
	}, card)
	local cam = Common.make("Camera", {FieldOfView = props.FieldOfView or 38}, photo)
	photo.CurrentCamera = cam
	local caption = Common.label(card, {
		Name = "Caption",
		Size = UDim2.new(1, -10, 0, captionHeight),
		Position = UDim2.new(0, 5, 1, -captionHeight - 3),
		Font = Common.HAND,
		TextSize = props.CaptionSize or 16,
		TextColor3 = Common.INK,
		Text = props.Caption or "",
		ZIndex = (props.ZIndex or 1) + 2,
	})
	return card, photo, cam, caption
end

---------------------------------------------------------------------
-- Iconos: imagen de Common.ICONS si ya hay id; si no, un dibujo de respaldo hecho con cuadros
---------------------------------------------------------------------
local ICON_INK = Color3.fromRGB(240, 236, 224)
local ICON_DARK = Color3.fromRGB(30, 26, 22)

-- kind: "book" | "report" | "light" | "camera" | "task" | "danger" | "goal" | "info" | "coin" | "clock" |
--       "sell" | "shutter" | "prev" | "next" | "up" | "down"
-- Devuelve el marco (size x size). Se puede volver a llamar Common.paintIcon para cambiarlo.
function Common.paintIcon(holder, kind, color)
	for _, c in ipairs(holder:GetChildren()) do
		c:Destroy()
	end
	local image = Common.ICONS[kind]
	if image and BookArt.Has(image) then
		BookArt.Set(Common.make("ImageLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = holder.ZIndex + 1,
		}, holder), image)
		return
	end
	local z = holder.ZIndex -- cada pieza va un nivel encima de la anterior (se dibujan en ese orden)
	local ink = color or ICON_INK
	local function P(x, y, w, h, col, radius, rot)
		z += 1
		local f = Common.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x + w / 2, y + h / 2),
			Size = UDim2.fromScale(w, h),
			Rotation = rot or 0,
			BackgroundColor3 = col or ink,
			BorderSizePixel = 0,
			ZIndex = z,
		}, holder)
		if radius then
			Common.make("UICorner", {CornerRadius = UDim.new(radius, 0)}, f)
		end
		return f
	end
	local function ring(x, y, w, h, thickness, col)
		local f = P(x, y, w, h, col, 0.5)
		f.BackgroundTransparency = 1
		Common.make("UIStroke", {Color = col or ink, Thickness = thickness}, f)
		return f
	end
	if kind == "book" then
		P(0.04, 0.16, 0.43, 0.68, ink, 0.1)
		P(0.53, 0.16, 0.43, 0.68, ink, 0.1)
		for _, y in ipairs({0.32, 0.48, 0.64}) do
			P(0.11, y, 0.28, 0.06, ICON_DARK)
			P(0.61, y, 0.28, 0.06, ICON_DARK)
		end
	elseif kind == "report" then
		ring(0.1, 0.1, 0.54, 0.54, 2.5)
		P(0.56, 0.68, 0.42, 0.14, ink, 0.4, 45)
	elseif kind == "light" then
		P(0.02, 0.4, 0.42, 0.24, ink, 0.2)
		P(0.42, 0.28, 0.18, 0.48, ink, 0.2)
		P(0.68, 0.22, 0.28, 0.09, ink, 0.5, -28)
		P(0.7, 0.475, 0.3, 0.09, ink, 0.5)
		P(0.68, 0.73, 0.28, 0.09, ink, 0.5, 28)
	elseif kind == "camera" then
		P(0.3, 0.16, 0.34, 0.16, ink, 0.2)
		P(0.04, 0.28, 0.92, 0.56, ink, 0.16)
		P(0.33, 0.38, 0.34, 0.36, ICON_DARK, 0.5)
		P(0.42, 0.48, 0.16, 0.16, ink, 0.5)
	elseif kind == "task" then
		ring(0.08, 0.08, 0.84, 0.84, 2).UICorner.CornerRadius = UDim.new(0.18, 0)
		P(0.2, 0.52, 0.3, 0.13, ink, 0.5, 45)
		P(0.34, 0.44, 0.52, 0.13, ink, 0.5, -48)
	elseif kind == "danger" then
		P(0, 0, 1, 1, Color3.fromRGB(214, 62, 48), 0.5)
		P(0.42, 0.18, 0.16, 0.42, ink, 0.3)
		P(0.42, 0.68, 0.16, 0.16, ink, 0.5)
	elseif kind == "goal" then
		P(0.18, 0.18, 0.64, 0.64, Color3.fromRGB(255, 214, 90), 0.12, 45)
		P(0.4, 0.4, 0.2, 0.2, ICON_DARK, 0.5)
	elseif kind == "clock" then
		ring(0.08, 0.08, 0.84, 0.84, 2)
		P(0.45, 0.24, 0.1, 0.32, ink, 0.5)
		P(0.46, 0.47, 0.27, 0.1, ink, 0.5)
	elseif kind == "sell" then
		ring(0.32, 0.08, 0.36, 0.44, 2)
		P(0.14, 0.32, 0.72, 0.6, ink, 0.12)
	elseif kind == "shutter" then
		P(0.06, 0.08, 0.88, 0.16, ink, 0.2)
		for _, y in ipairs({0.3, 0.46, 0.62}) do
			P(0.12, y, 0.76, 0.1, ink)
		end
		P(0.4, 0.78, 0.2, 0.12, ink, 0.4)
	elseif kind == "down" or kind == "up" then
		local turn = if kind == "down" then 45 else -45
		P(0.15, 0.43, 0.42, 0.14, ink, 0.5, turn)
		P(0.43, 0.43, 0.42, 0.14, ink, 0.5, -turn)
	elseif kind == "next" or kind == "prev" then
		local turn = if kind == "next" then 45 else -45
		P(0.29, 0.29, 0.42, 0.14, ink, 0.5, turn)
		P(0.29, 0.57, 0.42, 0.14, ink, 0.5, -turn)
	elseif kind == "door" then
		P(0.2, 0.06, 0.6, 0.88, ink, 0.06)
		P(0.28, 0.14, 0.44, 0.72, ICON_DARK, 0.04)
		P(0.58, 0.46, 0.09, 0.09, ink, 0.5)
	elseif kind == "play" then
		for i = 0, 5 do -- triangulo hecho de franjas
			P(0.24 + i * 0.1, 0.14 + i * 0.06, 0.105, 0.72 - i * 0.12, ink)
		end
	elseif kind == "pause" then
		P(0.24, 0.16, 0.17, 0.68, ink, 0.15)
		P(0.59, 0.16, 0.17, 0.68, ink, 0.15)
	elseif kind == "coin" then
		P(0, 0, 1, 1, Color3.fromRGB(236, 188, 60), 0.5)
		ring(0.24, 0.24, 0.52, 0.52, 1.5, Color3.fromRGB(120, 86, 20))
	else
		ring(0.06, 0.06, 0.88, 0.88, 2)
		P(0.43, 0.22, 0.14, 0.14, ink, 0.5)
		P(0.43, 0.42, 0.14, 0.36, ink, 0.3)
	end
end

function Common.icon(parent, kind, size, color)
	local holder = Common.make("Frame", {
		Name = "Icon",
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		ZIndex = parent.ZIndex + 1,
	}, parent)
	Common.paintIcon(holder, kind, color)
	return holder
end

-- Apaga o enciende un icono ya pintado (boton sin bateria)
function Common.dimIcon(holder, dim)
	local alpha = if dim then 0.6 else 0
	for _, c in ipairs(holder:GetChildren()) do
		local line = c:FindFirstChildOfClass("UIStroke")
		if c:IsA("ImageLabel") then
			c.ImageTransparency = alpha
		elseif line then
			line.Transparency = alpha
		elseif c:IsA("GuiObject") then
			c.BackgroundTransparency = alpha
		end
	end
end

function Common.clearModels(viewport)
	for _, c in ipairs(viewport:GetChildren()) do
		if c:IsA("Model") or c:IsA("WorldModel") then
			c:Destroy()
		end
	end
end

return Common
