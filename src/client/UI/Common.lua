-- Common (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Common
-- Colores, fuentes y ayudantes para armar la interfaz. Todo el texto usa tamano fijo para que se lea parejo.

local UserInputService = game:GetService("UserInputService")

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
function Common.Pick(pcText, touchText)
	return if Common.IsTouchUI() then touchText else pcText
end

---------------------------------------------------------------------
-- Zonas de pantalla (un solo sistema para todas las interfaces)
-- Modo compacto = celular (tactil) o pantalla baja. Todas las medidas estan en puntos de diseno: ya dividas entre la escala.
-- Zonas (nada se encima y el centro queda libre):
--   arriba al centro: HUD delgado -> UN solo hueco de mensajes justo debajo (UI/Notice)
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

function Common.Zones(vp)
	local compact = Common.IsCompact(vp)
	local s = Common.ComputeScale(vp, compact)
	local w, h = vp.X / s, vp.Y / s
	local Z = {Compact = compact, Scale = s, W = w, H = h}
	if compact then
		Z.Margin = 8
		Z.HudY, Z.HudH = 2, 22
		Z.HudW = math.min(270, w * 0.42)
		Z.ColW, Z.BtnH, Z.BtnGap = 64, 46, 4
		Z.ColTop = 4
		Z.SideW, Z.SideBtnH = 112, 46
		Z.ChoreW = 150
		Z.FontHud, Z.FontNotice, Z.FontRow, Z.FontSmall, Z.FontButton, Z.FontBody = 14, 14, 13, 12, 15, 14
		Z.OrderW = math.clamp(w * 0.55, 360, 440)
		Z.OrderRow, Z.OrderBtnW, Z.OrderBtnH = 18, 70, 46
		Z.SpecW, Z.SpecH = math.clamp(w * 0.46, 300, 420), 46
		Z.Bottom = 4
		Z.SlotMaxW = math.clamp(w - 250, 300, 440) -- deja libres las esquinas (tareas y camara)
	else
		Z.Margin = 12
		Z.HudY, Z.HudH = 6, 28
		Z.HudW = 340
		Z.ColW, Z.BtnH, Z.BtnGap = 76, 58, 8
		Z.ColTop = math.min(210, math.floor(h * 0.28)) -- bajo la lista de jugadores de Roblox
		Z.SideW, Z.SideBtnH = 170, 44
		Z.ChoreW = 220
		Z.FontHud, Z.FontNotice, Z.FontRow, Z.FontSmall, Z.FontButton, Z.FontBody = 17, 17, 16, 14, 18, 17
		Z.OrderW = math.clamp(w * 0.36, 440, 560)
		Z.OrderRow, Z.OrderBtnW, Z.OrderBtnH = 28, 120, 52
		Z.SpecW, Z.SpecH = 460, 56
		Z.Bottom = 12
		Z.SlotMaxW = math.clamp(w - 2 * (Z.ColW + Z.SideW + Z.Margin * 3), 300, 560)
	end
	Z.SlotY = Z.HudY + Z.HudH + 4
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
-- Iconos dibujados con cuadros (sin imagenes ni simbolos de texto: se ven igual en todos los equipos y no se traducen)
---------------------------------------------------------------------
local ICON_INK = Color3.fromRGB(240, 236, 224)
local ICON_DARK = Color3.fromRGB(30, 26, 22)

-- kind: "book" | "report" | "light" | "camera" | "task" | "danger" | "goal" | "info" | "coin"
-- Devuelve el marco (size x size). Se puede volver a llamar Common.paintIcon para cambiarlo.
function Common.paintIcon(holder, kind, color)
	for _, c in ipairs(holder:GetChildren()) do
		c:Destroy()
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

function Common.clearModels(viewport)
	for _, c in ipairs(viewport:GetChildren()) do
		if c:IsA("Model") or c:IsA("WorldModel") then
			c:Destroy()
		end
	end
end

return Common
