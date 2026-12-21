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

-- Interfaz tactil: celular o tableta sin teclado (o si lo ultimo que se uso fue un toque)
function Common.IsTouchUI()
	if not UserInputService.TouchEnabled then
		return false
	end
	return (not UserInputService.KeyboardEnabled) or UserInputService.LastInputType == Enum.UserInputType.Touch
end

-- Texto distinto para PC y celular
function Common.Pick(pcText, touchText)
	return if Common.IsTouchUI() then touchText else pcText
end

---------------------------------------------------------------------
-- Zonas de pantalla (un solo sistema para todas las interfaces)
-- Modo compacto = celular (tactil) o pantalla baja. Todas las medidas estan en puntos de diseno: ya dividas entre la escala.
-- Zonas (en orden, nada se encima):
--   HUD arriba al centro (una linea) -> aviso/modo reporte justo debajo (un solo hueco, uno a la vez)
--   columna de botones a la derecha (Libro, Reportar, Linterna + bateria) con la pila lateral (ventajas, revivir) a su izquierda
--   pedido abajo al centro; espectador y ofrecimiento de vida extra usan ese mismo hueco (nunca coinciden con el pedido)
--   tutorial a la izquierda, debajo del hueco de avisos; el centro-izquierda de abajo queda libre para el joystick
---------------------------------------------------------------------
function Common.IsCompact(vp)
	return Common.IsTouchUI() or vp.Y < 520
end

function Common.ComputeScale(vp, compact)
	if compact then
		return math.clamp(math.min(vp.X / 800, vp.Y / 370), 0.8, 1.15)
	end
	return math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.9, 1.2)
end

function Common.Zones(vp)
	local compact = Common.IsCompact(vp)
	local s = Common.ComputeScale(vp, compact)
	local w, h = vp.X / s, vp.Y / s
	local Z = {Compact = compact, Scale = s, W = w, H = h}
	if compact then
		Z.Margin = 8
		Z.HudY, Z.HudH = 4, 24
		Z.HudW = math.min(300, w * 0.42)
		Z.ColW, Z.BtnH, Z.BtnGap, Z.BatH = 64, 36, 5, 14
		Z.ColTop = 8
		Z.SideW, Z.SideBtnH = 112, 30
		Z.FontHud, Z.FontNotice, Z.FontRow, Z.FontSmall, Z.FontButton, Z.FontBody = 14, 14, 13, 12, 15, 14
		Z.OrderW = math.clamp(w * 0.55, 340, 480)
		Z.OrderRow, Z.OrderBtnW, Z.OrderBtnH = 20, 76, 40
		Z.SpecW, Z.SpecH = math.clamp(w * 0.46, 300, 420), 40
		Z.TutorialW = math.clamp(w * 0.29, 190, 250)
		Z.Bottom = 6
		Z.SlotLine = 17
		Z.SlotMaxW = math.min(440, w - 2 * (Z.ColW + Z.SideW + Z.Margin * 3))
	else
		Z.Margin = 12
		Z.HudY, Z.HudH = 6, 32
		Z.HudW = 380
		Z.ColW, Z.BtnH, Z.BtnGap, Z.BatH = 140, 40, 8, 22
		Z.ColTop = math.min(210, math.floor(h * 0.28)) -- bajo la lista de jugadores de Roblox
		Z.SideW, Z.SideBtnH = 190, 38
		Z.FontHud, Z.FontNotice, Z.FontRow, Z.FontSmall, Z.FontButton, Z.FontBody = 18, 17, 16, 14, 18, 17
		Z.OrderW = math.clamp(w * 0.36, 440, 560)
		Z.OrderRow, Z.OrderBtnW, Z.OrderBtnH = 28, 120, 52
		Z.SpecW, Z.SpecH = 460, 56
		Z.TutorialW = 340
		Z.Bottom = 12
		Z.SlotLine = 22
		Z.SlotMaxW = math.min(560, w - 2 * (Z.ColW + Z.SideW + Z.Margin * 3))
	end
	Z.SlotMaxW = math.max(Z.SlotMaxW, 240)
	Z.SlotY = Z.HudY + Z.HudH + 4
	-- Hueco de arriba donde empieza el tutorial (debajo de un aviso de dos lineas)
	Z.TutorialY = Z.SlotY + Z.SlotLine * 2 + 14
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
	end)
end

-- Marca guardada del jugador (flag replicado como atributo); nil si no existe
function Common.Flag(player, key)
	local ok, v = pcall(function()
		return player:GetAttribute(key)
	end)
	return ok and v or nil
end

-- Limita el tamano de un texto escalado (legible en celular)
function Common.fit(textObject, minSize, maxSize)
	textObject.TextScaled = true
	Common.make("UITextSizeConstraint", {MinTextSize = minSize or 12, MaxTextSize = maxSize or 24}, textObject)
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

function Common.clearModels(viewport)
	for _, c in ipairs(viewport:GetChildren()) do
		if c:IsA("Model") or c:IsA("WorldModel") then
			c:Destroy()
		end
	end
end

return Common
