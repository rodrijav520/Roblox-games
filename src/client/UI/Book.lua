-- Book (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Book
-- El cuaderno de cuentas: tapas de cuero, papel viejo, una pagina por vecino (foto y ficha ilustrada), busqueda por
-- nombre, flechas y pestanas de anomalias descubiertas, monstruos (UI/BookMonsters) y reglas. Todos pueden tenerlo abierto a la vez.
-- La pestana roja lleva a la pagina del vecino que esta en la ventanilla.
-- Las imagenes estan en Shared/BookArt. Un vecino sin foto se dibuja en vivo con su modelo.
-- Como tapa la pantalla (y el hueco de mensajes), los peligros salen en su cabecera (SetAlert).
-- Funciona con mouse y con toque; el texto usa TextScaled con limites para leerse en celular.

local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local ContentProvider = game:GetService("ContentProvider")

local Common = require(script.Parent:WaitForChild("Common"))
local BookArt = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BookArt"))
local BookMonsters = require(script.Parent:WaitForChild("BookMonsters"))
local make, label, button = Common.make, Common.label, Common.button

local Book = {}
Book.__index = Book

local PAPER_LINE = Color3.fromRGB(110, 90, 62)
local INK = Color3.fromRGB(34, 25, 18)
local INK_SOFT = Color3.fromRGB(92, 68, 46)
-- Letra del cuaderno: Merriweather para los datos (se lee de un vistazo) y Kalam en negrita para lo escrito a mano
local PRINT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular)
local PRINT_BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local HAND_BOLD = Font.new("rbxasset://fonts/families/Kalam.json", Enum.FontWeight.Bold)
local HAT_TINT = Color3.fromRGB(112, 78, 58)
local FLIP_TIME = 0.24
local ROWS = {
	{Key = "Shirt", Title = "Shirt"},
	{Key = "Pants", Title = "Pants"},
	{Key = "Glasses", Title = "Glasses"},
	{Key = "Hat", Title = "Hat"},
	{Key = "Pet", Title = "Pet"},
	{Key = "Buys", Title = "Buys", Tall = 1.7}, -- dos productos, uno por renglon
	{Key = "Owes", Title = "Owes"},
}

local ROWS_TOTAL = 0
for _, def in ipairs(ROWS) do
	ROWS_TOTAL += def.Tall or 1
end

local function yesNo(v)
	return if v then "Yes" else "No"
end

-- Imagen de fondo (papel, cuero)
local function backdrop(parent, image, props)
	local base = {
		Name = "Art",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = image,
		ZIndex = parent.ZIndex,
	}
	for k, v in pairs(props or {}) do
		base[k] = v
	end
	return make("ImageLabel", base, parent)
end

-- Foto impresa: marco blanco con sombra, la foto y el nombre escrito a mano debajo.
-- Devuelve {Card, Image (la foto), Caption}. SetPrint pone la foto de un vecino.
local HOLE = BookArt.PhotoHole
local function photoPrint(parent, props)
	local z = props.ZIndex
	local card = make("ImageLabel", {
		Name = props.Name,
		Size = props.Size or UDim2.new(),
		Position = props.Position or UDim2.new(),
		Rotation = props.Rotation or 0,
		LayoutOrder = props.LayoutOrder or 0,
		BackgroundTransparency = 1,
		Image = BookArt.Photo,
		ZIndex = z,
	}, parent)
	local image = make("ImageLabel", {
		Name = "Photo",
		Position = UDim2.fromScale(HOLE.X, HOLE.Y),
		Size = UDim2.fromScale(HOLE.W, HOLE.H),
		BackgroundColor3 = Color3.fromRGB(116, 118, 118),
		BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = z + 1,
	}, card)
	-- Sombra suave hacia adentro, como una foto metida en su marco
	local shade = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		ZIndex = z + 3,
	}, image)
	make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72), NumberSequenceKeypoint.new(0.12, 1),
			NumberSequenceKeypoint.new(0.8, 1), NumberSequenceKeypoint.new(1, 0.7),
		}),
	}, shade)
	local caption = label(card, {
		Name = "Caption",
		Position = UDim2.fromScale(0.07, HOLE.CaptionY),
		Size = UDim2.fromScale(0.86, HOLE.CaptionH),
		FontFace = HAND_BOLD,
		TextColor3 = INK,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = props.Caption or "",
		ZIndex = z + 4,
	})
	Common.fit(caption, 12, props.CaptionSize or 20)
	return {Card = card, Image = image, Caption = caption}
end

-- Icono de la ficha: una ilustracion con su sombra. Devuelve {Holder, Image}
local function makeIcon(parent, z)
	local holder = make("Frame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 4, 0.5, 0),
		Size = UDim2.fromOffset(58, 58),
		BackgroundTransparency = 1,
		ZIndex = z,
	}, parent)
	local shadow = make("ImageLabel", {
		Name = "Shadow",
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.new(0, 2, 0, 3),
		BackgroundTransparency = 1,
		ImageColor3 = Color3.fromRGB(60, 38, 18),
		ImageTransparency = 0.72,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = z,
	}, holder)
	local image = make("ImageLabel", {
		Name = "Image",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = z + 1,
	}, holder)
	local icon = {Holder = holder}
	-- faded = el vecino no lo tiene: queda como un dibujo tenue
	function icon.Set(id, tint, faded)
		BookArt.Set(image, id)
		BookArt.Set(shadow, id)
		image.ImageColor3 = tint or Color3.new(1, 1, 1)
		image.ImageTransparency = if faded then 0.72 else 0
		shadow.ImageTransparency = if faded then 1 else 0.72
	end
	-- Dos dibujos en el mismo lugar (lo que compra): uno arriba a la izquierda y otro abajo a la derecha
	local second = nil
	function icon.SetPair(a, b)
		icon.Set(a)
		if not second then
			second = make("ImageLabel", {
				Name = "Second",
				Position = UDim2.fromScale(0.42, 0.36),
				Size = UDim2.fromScale(0.64, 0.64),
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = z + 2,
			}, holder)
		end
		second.Visible = b ~= nil and BookArt.Set(second, b)
		local size = if second.Visible then 0.64 else 1
		for _, o in ipairs({image, shadow}) do
			o.Size = UDim2.fromScale(size, size)
		end
	end
	return icon
end

-- deps: {Config, CharacterBuilder, Sounds, myId, OnClose, RulesText, PortraitSource (opcional)}
function Book.new(gui, deps)
	local self = setmetatable({}, Book)
	self.Deps = deps
	self.Tab = "Neighbors"
	self.Selected = 1
	self.Built = false
	self.Order = {}
	self.Discovered = {Customers = {}, Anomalies = {}}

	local root = make("ImageLabel", {
		Name = "Book",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 56),
		Size = UDim2.new(0.97, 0, 1, -64),
		BackgroundTransparency = 1,
		Image = BookArt.Leather,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(64, 64, 448, 448),
		SliceScale = 0.5,
		Active = true,
		Visible = false,
		ZIndex = 10,
	}, gui)
	make("UISizeConstraint", {MaxSize = Vector2.new(1120, 700), MinSize = Vector2.new(360, 240)}, root)
	self.Root = root
	self.OpenScale = make("UIScale", {Scale = 1}, root)

	-- Encabezado: pestanas, contadores y cerrar
	local function tab(text, x)
		local b = button(root, text, Common.PAPER_DARK, {
			Name = "Tab" .. text,
			Size = UDim2.new(0, 124, 0, 36),
			Position = UDim2.new(0, x, 0, 6),
			FontFace = PRINT_BOLD,
			TextColor3 = INK,
			ZIndex = 12,
		})
		make("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(206, 194, 170)),
		}, b)
		Common.fit(b, 12, 17)
		return b
	end
	self.TabNeighbors = tab("NEIGHBORS", 12)
	self.TabAnomalies = tab("ANOMALIES", 142)
	self.TabMonsters = tab("MONSTERS", 272)
	self.TabRules = tab("RULES", 402)
	self.Counters = label(root, {
		Size = UDim2.new(1, -470, 0, 36),
		Position = UDim2.new(0, 402, 0, 6),
		FontFace = PRINT,
		TextColor3 = Color3.fromRGB(240, 226, 194),
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 12,
	})
	Common.fit(self.Counters, 11, 16)
	self.Bookmark = button(root, "", Common.RED, {
		Name = "AtWindow",
		Font = Common.UI_BOLD,
		Visible = false,
		ZIndex = 13,
	})
	Common.fit(self.Bookmark, 12, 16)
	Common.stroke(self.Bookmark, Color3.fromRGB(255, 214, 90), 2, 0)
	self.Bookmark.Activated:Connect(function()
		if self.WindowName then
			self:SetTab("Neighbors")
			self:SelectByName(self.WindowName)
			deps.Sounds.Play("PageFlip")
		end
	end)
	self.Alert = label(root, {
		Name = "Alert",
		BackgroundColor3 = Color3.fromRGB(150, 28, 24),
		BackgroundTransparency = 0,
		Font = Common.UI_BOLD,
		TextColor3 = Color3.fromRGB(255, 236, 180),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		ZIndex = 14,
	})
	Common.corner(self.Alert, 8)
	Common.fit(self.Alert, 12, 17)
	local close = button(root, "X", Color3.fromRGB(130, 44, 34), {
		Size = UDim2.new(0, 52, 0, 36),
		Position = UDim2.new(1, -60, 0, 6),
		TextSize = Common.TEXT.Large,
		ZIndex = 12,
	})
	self.CloseButton = close
	close.Activated:Connect(function()
		if deps.OnClose then
			deps.OnClose()
		end
	end)

	-- Dos paginas con lomo
	local function page(name, x, w, image)
		local p = make("Frame", {
			Name = name,
			Position = UDim2.new(x, 0, 0, 50),
			Size = UDim2.new(w, 0, 1, -104),
			BackgroundColor3 = Common.PAPER,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			ZIndex = 11,
		}, root)
		backdrop(p, image)
		return p
	end
	self.Left = page("LeftPage", 0.015, 0.40, BookArt.PageLeft)
	self.Right = page("RightPage", 0.415, 0.57, BookArt.PageRight)

	-- Pestana vecinos, pagina izquierda: busqueda y cuadricula
	self.SearchBox = make("TextBox", {
		Name = "Search",
		Size = UDim2.new(1, -16, 0, 34),
		Position = UDim2.new(0, 8, 0, 8),
		BackgroundColor3 = Color3.fromRGB(250, 246, 232),
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		FontFace = PRINT,
		TextSize = Common.TEXT.Body,
		TextColor3 = INK,
		PlaceholderText = "Search by name",
		PlaceholderColor3 = INK_SOFT,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 14,
	}, self.Left)
	Common.corner(self.SearchBox, 6)
	Common.stroke(self.SearchBox, PAPER_LINE, 1, 0.3)
	make("UIPadding", {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, self.SearchBox)
	local grid = make("ScrollingFrame", {
		Name = "NeighborGrid",
		Position = UDim2.new(0, 6, 0, 50),
		Size = UDim2.new(1, -12, 1, -56),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = INK_SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 13,
	}, self.Left)
	self.NeighborGridLayout = make("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -4, 0, 176),
		CellPadding = UDim2.new(0, 6, 0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	make("UIPadding", {PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 4)}, grid)
	self.NeighborGrid = grid
	self.NoResults = label(self.Left, {
		Size = UDim2.new(1, -20, 0, 40),
		Position = UDim2.new(0, 10, 0, 60),
		FontFace = HAND_BOLD,
		TextSize = Common.TEXT.Body,
		TextColor3 = INK_SOFT,
		Text = "No neighbor with that name.",
		Visible = false,
		ZIndex = 14,
	})
	self.Cards = {}

	-- Pagina derecha: retrato grande y ficha
	local detail = make("Frame", {
		Name = "Detail",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 13,
	}, self.Right)
	self.Detail = detail
	local big = photoPrint(detail, {Name = "BigPhoto", Rotation = -1.5, CaptionSize = 34, ZIndex = 14})
	self.Big = big
	self.BigClip = make("ImageLabel", {
		Name = "Clip",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.2, 0, 0, -8),
		Size = UDim2.fromOffset(35, 75),
		Rotation = 4,
		BackgroundTransparency = 1,
		Image = BookArt.Clip,
		ZIndex = 20,
	}, big.Card)
	big.Image:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if self.BigRefit then
			self.BigRefit()
		end
	end)
	self.Seen = label(detail, {
		Name = "Seen",
		FontFace = HAND_BOLD,
		TextColor3 = Color3.fromRGB(142, 34, 26),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 14,
	})
	Common.fit(self.Seen, 12, 23)

	local rowsArea = make("Frame", {
		Name = "Rows",
		BackgroundTransparency = 1,
		ZIndex = 14,
	}, detail)
	self.RowsArea = rowsArea
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, rowsArea)
	self.Rows = {}
	for i, def in ipairs(ROWS) do
		local row = make("Frame", {
			Size = UDim2.fromScale(1, (def.Tall or 1) / ROWS_TOTAL),
			BackgroundTransparency = 1,
			LayoutOrder = i,
			ZIndex = 15,
		}, rowsArea)
		if i < #ROWS then
			-- Renglon de la libreta
			make("Frame", {
				Name = "Rule",
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.fromScale(0, 1),
				Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = Color3.fromRGB(120, 86, 48),
				BackgroundTransparency = 0.55,
				BorderSizePixel = 0,
				ZIndex = 15,
			}, row)
		end
		local icon = makeIcon(row, 16)
		local title = label(row, {
			FontFace = PRINT,
			TextColor3 = INK_SOFT,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = false,
			Text = def.Title,
			ZIndex = 16,
		})
		Common.fit(title, 12, 16)
		local value = label(row, {
			FontFace = PRINT_BOLD,
			TextColor3 = INK,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = false,
			ZIndex = 16,
		})
		Common.fit(value, 13, 28)
		self.Rows[def.Key] = {Value = value, Icon = icon, Title = title}
	end

	-- Hoja que se da vuelta al cambiar de vecino (tapa la pagina derecha y se encoge hacia el lomo)
	local flip = make("Frame", {
		Name = "Flip",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Common.PAPER,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Visible = false,
		ZIndex = 30,
	}, self.Right)
	backdrop(flip, BookArt.PageRight, {ZIndex = 30})
	local flipShade = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(40, 24, 10),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = 31,
	}, flip)
	make("UIGradient", {Transparency = NumberSequence.new(1, 0)}, flipShade)
	self.Flip = flip

	-- Papel de las pestanas de una sola hoja (queda quieto mientras el contenido se desliza)
	self.WidePage = make("Frame", {Name = "WidePage", BackgroundColor3 = Common.PAPER, BorderSizePixel = 0, Visible = false, ZIndex = 14}, root)
	backdrop(self.WidePage, BookArt.PageWide)

	-- Pestana anomalias: tarjetas en una cuadricula con scroll
	local anomalyArea = make("ScrollingFrame", {
		Name = "Anomalies",
		Position = UDim2.new(0.015, 0, 0, 50),
		Size = UDim2.new(0.97, 0, 1, -104),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = INK_SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 15,
	}, root)
	self.AnomalyGridLayout = make("UIGridLayout", {
		CellSize = UDim2.new(0.2, -10, 0, 104),
		CellPadding = UDim2.new(0, 8, 0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, anomalyArea)
	make("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8)}, anomalyArea)
	self.AnomalyArea = anomalyArea
	self.AnomalyCards = {}
	for i, a in ipairs(deps.Config.Anomalies) do
		local card = make("Frame", {
			Name = a.Id,
			BackgroundColor3 = Color3.fromRGB(243, 238, 224),
			BorderSizePixel = 0,
			LayoutOrder = i,
			ZIndex = 16,
		}, anomalyArea)
		Common.corner(card, 3)
		Common.stroke(card, Color3.fromRGB(120, 92, 58), 1, 0.45)
		local photo = make("Frame", {
			Name = "Photo",
			Size = UDim2.new(1, -12, 0.4, 0),
			Position = UDim2.new(0, 6, 0, 6),
			BackgroundColor3 = Color3.fromRGB(12, 12, 14),
			BorderSizePixel = 0,
			ZIndex = 17,
		}, card)
		make("UIGradient", {Rotation = 60, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 150))}, photo)
		local stamp = label(photo, {
			Size = UDim2.new(1, -6, 1, -6),
			Position = UDim2.new(0, 3, 0, 3),
			FontFace = PRINT_BOLD,
			TextColor3 = Color3.fromRGB(110, 110, 110),
			Text = "?",
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 18,
		})
		Common.fit(stamp, 12, 22)
		local caption = label(card, {
			Size = UDim2.new(1, -10, 0.6, -14),
			Position = UDim2.new(0, 5, 0.4, 9),
			FontFace = HAND_BOLD,
			TextColor3 = INK_SOFT,
			TextYAlignment = Enum.TextYAlignment.Center,
			Text = "???",
			ZIndex = 18,
		})
		Common.fit(caption, 12, 19)
		self.AnomalyCards[a.Id] = {Photo = photo, Stamp = stamp, Caption = caption, Name = a.Name}
	end

	-- Pestana monstruos: que hace cada uno y como se va
	self.Monsters = BookMonsters.new(root, deps.Config)

	-- Pestana reglas
	local rules = make("ScrollingFrame", {
		Name = "Rules",
		Position = UDim2.new(0.015, 0, 0, 50),
		Size = UDim2.new(0.97, 0, 1, -104),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = INK_SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 15,
	}, root)
	self.RulesBody = label(rules, {
		Size = UDim2.new(1, -28, 0, 0),
		Position = UDim2.new(0, 14, 0, 10),
		AutomaticSize = Enum.AutomaticSize.Y,
		FontFace = PRINT,
		TextSize = Common.TEXT.Body,
		LineHeight = 1.25,
		TextColor3 = INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = deps.RulesText or "",
		ZIndex = 16,
	})
	make("UIPadding", {PaddingBottom = UDim.new(0, 16)}, self.RulesBody)
	self.RulesArea = rules

	-- Pie: aviso del tutorial (izquierda) y flechas de pagina (derecha)
	local coach = make("Frame", {
		Name = "Coach",
		Position = UDim2.new(0.015, 0, 1, -46),
		Size = UDim2.new(0.5, 0, 0, 42),
		BackgroundColor3 = Color3.fromRGB(255, 232, 160),
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 20,
	}, root)
	Common.corner(coach, 8)
	Common.stroke(coach, Color3.fromRGB(200, 150, 40), 2, 0)
	self.CoachText = label(coach, {
		Size = UDim2.new(1, -124, 1, -6),
		Position = UDim2.new(0, 8, 0, 3),
		Font = Common.UI_BOLD,
		TextColor3 = INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 21,
	})
	Common.fit(self.CoachText, 10, 15)
	self.CoachNext = button(coach, "OK", Color3.fromRGB(58, 84, 52), {
		Size = UDim2.new(0, 106, 0, 34),
		Position = UDim2.new(1, -112, 0.5, -17),
		TextSize = Common.TEXT.Small,
		ZIndex = 22,
	})
	self.Coach = coach

	self.Prev = button(root, "<", Common.BROWN, {
		Size = UDim2.new(0, 60, 0, 40),
		Position = UDim2.new(0.425, 0, 1, -48),
		TextSize = Common.TEXT.Large,
		ZIndex = 12,
	})
	self.Next = button(root, ">", Common.BROWN, {
		Size = UDim2.new(0, 60, 0, 40),
		Position = UDim2.new(0.985, -60, 1, -48),
		TextSize = Common.TEXT.Large,
		ZIndex = 12,
	})
	self.PageLabel = label(root, {
		Size = UDim2.new(0.56, -130, 0, 40),
		Position = UDim2.new(0.425, 65, 1, -48),
		FontFace = PRINT,
		TextColor3 = Color3.fromRGB(240, 226, 194),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 12,
	})
	Common.fit(self.PageLabel, 11, 18)

	self.Prev.Activated:Connect(function()
		self:Step(-1)
	end)
	self.Next.Activated:Connect(function()
		self:Step(1)
	end)
	self.TabNeighbors.Activated:Connect(function()
		self:SetTab("Neighbors")
	end)
	self.TabAnomalies.Activated:Connect(function()
		self:SetTab("Anomalies")
	end)
	self.TabMonsters.Activated:Connect(function()
		self:SetTab("Monsters")
	end)
	self.TabRules.Activated:Connect(function()
		self:SetTab("Rules")
	end)
	self.SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
		self:ApplyFilter()
	end)
	-- Flechas del teclado para pasar de pagina (no cuando se escribe en la busqueda)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not self:IsOpen() or self.Tab ~= "Neighbors" then
			return
		end
		if input.KeyCode == Enum.KeyCode.Left then
			self:Step(-1)
		elseif input.KeyCode == Enum.KeyCode.Right then
			self:Step(1)
		end
	end)

	self.Right:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:LayoutDetail()
	end)

	self:SetTab("Neighbors")
	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)
	return self
end

-- Acomodo segun la pantalla. Celular: el cuaderno ocupa casi toda la pantalla (encabezado y pie bajos, paginas altas)
-- y la letra es mas chica pero legible; PC: como siempre.
function Book:Layout(Z)
	local c = Z.Compact
	local head = if c then 48 else 50
	local foot = if c then 48 else 54
	local root = self.Root
	if c then
		root.Position = UDim2.new(0.5, 0, 0, 4)
		root.Size = UDim2.new(1, -12, 1, -8)
	else
		root.Position = UDim2.new(0.5, 0, 0, 56)
		root.Size = UDim2.new(0.97, 0, 1, -64)
	end
	-- Encabezado (en celular los botones miden 44 para tocarlos sin fallar)
	-- Cuatro pestanas: en pantallas angostas se encogen para dejar lugar a quien esta en la ventanilla y a la X
	local tabW, tabH, tabY = if c then math.clamp(math.floor((Z.W - 250) / 4) - 4, 74, 94) else 118, if c then 42 else 36, if c then 3 else 6
	local gap = tabW + (if c then 4 else 6)
	for i, b in ipairs({self.TabNeighbors, self.TabAnomalies, self.TabMonsters, self.TabRules}) do
		b.Size = UDim2.new(0, tabW, 0, tabH)
		b.Position = UDim2.new(0, 8 + (i - 1) * gap, 0, tabY)
		local k = b:FindFirstChildOfClass("UITextSizeConstraint")
		if k then
			k.MaxTextSize = if c then 14 else 17
		end
	end
	local used = 8 + 4 * gap + 6
	local closeW = if c then 54 else 52
	local closeH = if c then 44 else 36
	for _, o in ipairs({self.Counters, self.Bookmark, self.Alert}) do
		o.Size = UDim2.new(1, -(used + closeW + 14), 0, tabH - (if o == self.Counters then 0 else 4))
		o.Position = UDim2.new(0, used, 0, tabY + (if o == self.Counters then 0 else 2))
	end
	self.CloseButton.Size = UDim2.new(0, closeW, 0, closeH)
	self.CloseButton.Position = UDim2.new(1, -(closeW + 6), 0, if c then 2 else tabY)
	self.CloseButton.TextSize = if c then 18 else Common.TEXT.Large
	-- Paginas
	if c then
		self.Left.Position, self.Left.Size = UDim2.new(0.014, 0, 0, head), UDim2.new(0.36, 0, 1, -(head + foot))
		self.Right.Position, self.Right.Size = UDim2.new(0.374, 0, 0, head), UDim2.new(0.612, 0, 1, -(head + foot))
	else
		self.Left.Position, self.Left.Size = UDim2.new(0.015, 0, 0, head), UDim2.new(0.40, 0, 1, -(head + foot))
		self.Right.Position, self.Right.Size = UDim2.new(0.415, 0, 0, head), UDim2.new(0.57, 0, 1, -(head + foot))
	end
	for _, area in ipairs({self.AnomalyArea, self.Monsters.Frame, self.RulesArea, self.WidePage}) do
		area.Position = UDim2.new(0.015, 0, 0, head)
		area.Size = UDim2.new(0.97, 0, 1, -(head + foot))
	end
	self.Monsters.Layout(c)
	-- Foto a la izquierda y ficha a la derecha. La foto guarda su proporcion (440x560) y llena el alto que hay.
	self.CompactRows = c
	self:LayoutDetail()
	for _, row in pairs(self.Rows) do
		local title, value = row.Title, row.Value
		-- El icono nunca es mas alto que su renglon
		local rowH = (self.Right.AbsoluteSize.Y / math.max(Z.Scale, 0.01) - (if c then 8 else 28)) / ROWS_TOTAL
		local icon = math.clamp(math.floor(rowH - 4), 26, if c then 36 else 66)
		row.Icon.Holder.Size = UDim2.fromOffset(icon, icon)
		row.Icon.Holder.Position = UDim2.new(0, if c then 2 else 6, 0.5, 0)
		local x = icon + (if c then 10 else 20)
		if c then
			-- Una sola linea: el nombre del dato y su valor
			title.Position, title.Size = UDim2.new(0, x, 0, 0), UDim2.new(0.42, -x + 34, 1, 0)
			value.Position, value.Size = UDim2.new(0.42, 36, 0, 0), UDim2.new(0.58, -40, 1, 0)
		else
			title.Position, title.Size = UDim2.new(0, x, 0.1, 0), UDim2.new(1, -x - 8, 0.28, 0)
			value.Position, value.Size = UDim2.new(0, x, 0.38, 0), UDim2.new(1, -x - 8, 0.52, 0)
		end
		local k = value:FindFirstChildOfClass("UITextSizeConstraint")
		if k then
			k.MaxTextSize = if c then 18 else 28
		end
	end
	-- Busqueda y cuadricula de vecinos
	local sh = if c then 30 else 34
	self.SearchBox.Size = UDim2.new(1, -16, 0, sh)
	self.SearchBox.Position = UDim2.new(0, 8, 0, 6)
	self.SearchBox.TextSize = if c then 14 else Common.TEXT.Body
	self.NeighborGrid.Position = UDim2.new(0, 4, 0, sh + 12)
	self.NeighborGrid.Size = UDim2.new(1, -8, 1, -(sh + 16))
	self.NoResults.Position = UDim2.new(0, 10, 0, sh + 18)
	self.NoResults.TextSize = if c then 14 else Common.TEXT.Body
	if c then
		-- Que la primera fila entre completa, con su nombre
		local room = Z.H - 8 - (head + foot) - (sh + 16) - 14
		self.NeighborGridLayout.CellSize = UDim2.new(1 / 2, -4, 0, math.clamp(room, 96, 140))
		self.NeighborGridLayout.CellPadding = UDim2.new(0, 2, 0, 0)
		self.AnomalyGridLayout.CellSize = UDim2.new(0.25, -8, 0, 98)
		self.AnomalyGridLayout.CellPadding = UDim2.new(0, 6, 0, 6)
		self.RulesBody.TextSize = 14
	else
		self.NeighborGridLayout.CellSize = UDim2.new(1 / 3, -4, 0, 176)
		self.NeighborGridLayout.CellPadding = UDim2.new(0, 2, 0, 2)
		self.AnomalyGridLayout.CellSize = UDim2.new(0.2, -10, 0, 124)
		self.AnomalyGridLayout.CellPadding = UDim2.new(0, 8, 0, 8)
		self.RulesBody.TextSize = Common.TEXT.Body
	end
	-- Pie: aviso del tutorial (bajo la pagina izquierda) y flechas (bajo la derecha)
	local fh = if c then 44 else 42
	self.Coach.Position = UDim2.new(0.012, 0, 1, -(fh + 2))
	self.Coach.Size = UDim2.new(if c then 0.37 else 0.40, 0, 0, fh)
	self.CoachNext.Size = UDim2.new(0, if c then 68 else 96, 0, fh - 6)
	self.CoachNext.Position = UDim2.new(1, -(if c then 72 else 102), 0.5, -(fh - 6) // 2)
	self.CoachText.Size = UDim2.new(1, -(if c then 82 else 114), 1, -4)
	self.CoachText.Position = UDim2.new(0, 8, 0, 2)
	local arrowW = if c then 56 else 60
	self.Prev.Size = UDim2.new(0, arrowW, 0, fh)
	self.Prev.Position = UDim2.new(if c then 0.374 else 0.415, 0, 1, -(fh + 2))
	self.Next.Size = UDim2.new(0, arrowW, 0, fh)
	self.Next.Position = UDim2.new(0.988, -arrowW, 1, -(fh + 2))
	self.PageLabel.Size = UDim2.new(if c then 0.598 else 0.56, -(arrowW * 2 + 10), 0, fh)
	self.PageLabel.Position = UDim2.new(if c then 0.374 else 0.415, arrowW + 5, 1, -(fh + 2))
end

-- Foto grande y ficha: la foto usa todo el alto libre sin pasar del 42% del ancho; debajo, si ya vino a la ventanilla
function Book:LayoutDetail()
	local c = self.CompactRows
	local size = self.Right.AbsoluteSize / math.max(Common.Z.Scale, 0.01)
	if size.X < 60 or size.Y < 60 then
		return
	end
	local seenH = if c then 22 else 40
	local gutter = if c then 14 else 26 -- la sombra del lomo
	local h = size.Y - seenH - (if c then 6 else 20)
	local w = math.min(h * 440 / 560, size.X * (if c then 0.36 else 0.43))
	h = w * 560 / 440
	local top = math.max(if c then 0 else 6, (size.Y - seenH - h) / 2)
	self.Big.Card.Size = UDim2.fromOffset(w, h)
	self.Big.Card.Position = UDim2.fromOffset(gutter, top)
	self.BigClip.Size = if c then UDim2.fromOffset(21, 45) else UDim2.fromOffset(35, 75)
	self.Seen.Position = UDim2.fromOffset(gutter, top + h - (if c then 2 else 0))
	self.Seen.Size = UDim2.fromOffset(w, seenH)
	local x = gutter + w + (if c then 8 else 20)
	self.RowsArea.Position = UDim2.new(0, x, 0, if c then 4 else 14)
	self.RowsArea.Size = UDim2.new(1, -x - (if c then 8 else 18), 1, if c then -8 else -28)
end

-- Modelo para el retrato: PortraitSource si existe, si no el CharacterBuilder de siempre
function Book:Portrait(n)
	local deps = self.Deps
	local src = deps.PortraitSource
	if src and src.GetPortrait then
		local ok, model = pcall(src.GetPortrait, n.Id, nil)
		if ok and typeof(model) == "Instance" then
			if model.Parent then
				model = model:Clone() -- si la fuente guarda un modelo compartido, cada visor usa su copia
			end
			return model, "source"
		end
	end
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("NeighborPortraits")
	local prebuilt = folder and folder:FindFirstChild(n.Id)
	if prebuilt then
		return prebuilt:Clone(), "source"
	end
	return deps.CharacterBuilder.Build(n, false), "builder"
end

-- Cabeza del modelo (el encuadre sale de ahi y no de la caja de todo el modelo: sombreros, mascotas y piezas sueltas la corren)
local function findHead(model)
	local h = model:FindFirstChild("Head")
	if not (h and h:IsA("BasePart")) then
		h = model:FindFirstChild("Head", true)
	end
	if h and h:IsA("BasePart") then
		return h
	end
	return nil
end

-- Encuadre de busto centrado en la cabeza: cubre desde un poco arriba de la cabeza hasta el pecho y se ajusta a la
-- forma del recuadro (alto y ancho), asi la cara queda siempre en el centro de la foto
local function frameHead(cam, photo, model, kind, big)
	local head = findHead(model)
	if not head then
		return false
	end
	local hs = math.max(head.Size.Y, 0.8)
	local look = Vector3.new(0, 0, -1)
	if kind == "source" then
		local root = model:FindFirstChild("HumanoidRootPart") or (model:IsA("Model") and model.PrimaryPart) or head
		look = root.CFrame.LookVector
		look = Vector3.new(look.X, 0, look.Z)
		look = if look.Magnitude > 0.05 then look.Unit else Vector3.new(0, 0, -1)
	end
	local above, below = hs * 0.78, hs * (if big then 2.2 else 1.95)
	local regionH = above + below
	local regionW = hs * (if big then 3.1 else 2.8)
	local focus = Vector3.new(head.Position.X, head.Position.Y + (above - below) / 2, head.Position.Z)
	local fov = 30
	local tanHalf = math.tan(math.rad(fov / 2))
	local size = photo.AbsoluteSize
	local aspect = if size.X > 4 and size.Y > 4 then size.X / size.Y else 0.85
	local dist = math.max((regionH / 2) / tanHalf, (regionW / 2) / (tanHalf * aspect)) + hs * 0.4
	cam.FieldOfView = fov
	cam.CFrame = CFrame.lookAt(focus + look * dist, focus)
	return true
end

-- Plan B si el modelo no tiene cabeza: la caja del modelo, pero sin contar piezas sueltas lejos del cuerpo
local function frameBox(cam, model, kind, big)
	if kind == "builder" then
		cam.FieldOfView = 34
		if big then
			cam.CFrame = CFrame.lookAt(Vector3.new(0.8, 3.2, -9.4), Vector3.new(0.8, 2.9, 0))
		else
			cam.CFrame = CFrame.lookAt(Vector3.new(0.7, 3.3, -9.6), Vector3.new(0.7, 3.0, 0))
		end
		return
	end
	local ok = pcall(function()
		local cf, size = model:GetBoundingBox()
		local look = cf.LookVector
		local primary = model:IsA("Model") and model.PrimaryPart
		if primary then
			look = primary.CFrame.LookVector
		end
		local focus = cf.Position + Vector3.new(0, size.Y * 0.26, 0)
		local dist = size.Y * (if big then 0.82 else 0.95)
		cam.FieldOfView = 34
		cam.CFrame = CFrame.lookAt(focus + look * dist + Vector3.new(0, size.Y * 0.04, 0), focus)
	end)
	if not ok then
		cam.CFrame = CFrame.new(0, 3, -9) * CFrame.Angles(0, math.pi, 0)
	end
end

-- Encuadra el visor; devuelve la funcion que lo vuelve a hacer (cuando el recuadro cambia de forma)
local function frame(cam, photo, model, kind, big)
	local function refit()
		if not model.Parent then
			return
		end
		if not frameHead(cam, photo, model, kind, big) then
			frameBox(cam, model, kind, big)
		end
	end
	refit()
	return refit
end

-- Laminas que Roblox no pudo bajar: esas fotos se dibujan en vivo. Se piden en cuanto carga el juego, no al abrir.
local failedSheets = {}
local sheetsFailed = Instance.new("BindableEvent")
task.spawn(function()
	local pending = {BookArt.PageLeft, BookArt.PageRight, BookArt.PageWide, BookArt.Leather, BookArt.Photo, BookArt.Clip}
	for _, id in ipairs(BookArt.Sheets) do
		table.insert(pending, id)
	end
	for attempt = 1, 4 do
		local missing = {}
		ContentProvider:PreloadAsync(pending, function(id, status)
			if status ~= Enum.AssetFetchStatus.Success then
				table.insert(missing, id)
			end
		end)
		if #missing == 0 then
			return
		end
		pending = missing
		task.wait(2 * attempt)
	end
	warn("Cuaderno: no cargaron " .. #pending .. " imagenes; las fotos se dibujan en vivo")
	for _, id in ipairs(pending) do
		failedSheets[id] = true
	end
	sheetsFailed:Fire()
end)

-- Pone la foto del vecino en un marco. Sin foto en BookArt (o si no cargo), dibuja su modelo en vivo.
-- Devuelve la funcion que reencuadra el modelo (nil con foto).
function Book:SetPrint(print, n, big)
	local old = print.Image:FindFirstChild("Live")
	if old then
		old:Destroy()
	end
	local sheet = BookArt.FaceSheet(n.Id)
	if BookArt.Set(print.Image, n.Id) and not failedSheets[sheet] then
		return nil
	end
	return self:DrawLive(print, n, big)
end

function Book:DrawLive(print, n, big)
	local live = make("ViewportFrame", {
		Name = "Live",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 170),
		LightColor = Color3.fromRGB(235, 230, 220),
		LightDirection = Vector3.new(-0.4, -1, 0.5),
		ZIndex = print.Image.ZIndex + 1,
	}, print.Image)
	local cam = make("Camera", {}, live)
	live.CurrentCamera = cam
	local model, kind = self:Portrait(n)
	model.Parent = live
	local refit = frame(cam, live, model, kind, big)
	live:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
	return refit
end

function Book:BuildPortraits()
	if self.Built then
		return
	end
	self.Built = true
	local deps = self.Deps
	for i, n in ipairs(deps.Config.Neighbors) do
		local print = photoPrint(self.NeighborGrid, {
			Name = n.Id,
			Caption = n.Name,
			CaptionSize = 19,
			LayoutOrder = i,
			ZIndex = 14,
		})
		local card = print.Card
		self:SetPrint(print, n, false)
		local hit = make("TextButton", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 20,
		}, card)
		hit.Activated:Connect(function()
			self:Select(i)
			deps.Sounds.Play("PageFlip")
		end)
		-- Marco de la foto elegida
		local frameLine = make("Frame", {
			Name = "Selected",
			Position = UDim2.fromScale(0.045, 0.036),
			Size = UDim2.fromScale(0.91, 0.928),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 19,
		}, card)
		Common.stroke(frameLine, Color3.fromRGB(176, 36, 28), 3, 0)
		-- Cinta roja: este es el que esta en la ventanilla
		local ribbon = make("Frame", {
			Name = "Ribbon",
			Size = UDim2.fromOffset(16, 34),
			Position = UDim2.new(1, -34, 0, 2),
			BackgroundColor3 = Common.RED,
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 21,
		}, card)
		Common.stroke(ribbon, Color3.fromRGB(255, 214, 90), 2, 0)
		self.Cards[i] = {Print = print, Card = card, Caption = print.Caption, Frame = frameLine, Ribbon = ribbon}
	end
	self:ApplyFilter()
	self:Select(self.Selected)
	-- Si alguna lamina no se pudo bajar, se rehacen las fotos con el modelo
	local function redraw()
		for i, n in ipairs(deps.Config.Neighbors) do
			if failedSheets[BookArt.FaceSheet(n.Id)] then
				self:SetPrint(self.Cards[i].Print, n, false)
			end
		end
		self.BigRefit = self:SetPrint(self.Big, deps.Config.Neighbors[self.Selected], true)
	end
	sheetsFailed.Event:Connect(redraw)
end

-- Muestra solo los vecinos cuyo nombre contiene el texto buscado
function Book:ApplyFilter()
	local query = string.lower(self.SearchBox.Text or "")
	query = string.gsub(query, "^%s+", "")
	query = string.gsub(query, "%s+$", "")
	local order = {}
	for i, n in ipairs(self.Deps.Config.Neighbors) do
		local show = query == "" or string.find(string.lower(n.Name), query, 1, true) ~= nil
		local c = self.Cards[i]
		if c then
			c.Card.Visible = show
		end
		if show then
			table.insert(order, i)
		end
	end
	self.Order = order
	self.NoResults.Visible = #order == 0
	if #order > 0 and not table.find(order, self.Selected) then
		self:Select(order[1])
	else
		self:UpdatePageLabel()
	end
end

function Book:UpdatePageLabel()
	local pos = table.find(self.Order, self.Selected)
	self.PageLabel.Text = if pos then string.format("Page %d of %d", pos, #self.Order) else "No pages found"
end

-- Pasa de pagina dentro de los vecinos visibles
function Book:Step(dir)
	local order = self.Order
	if #order == 0 then
		return
	end
	local pos = table.find(order, self.Selected) or 1
	pos = ((pos - 1 + dir) % #order) + 1
	self:Select(order[pos])
	self.Deps.Sounds.Play("PageFlip")
end

-- Da vuelta la hoja. dir 1 = siguiente (la hoja se encoge hacia el lomo), -1 = anterior (vuelve desde el lomo).
-- change() cambia el contenido cuando la hoja lo tapa. Con movimiento reducido se cambia sin animar.
function Book:Turn(dir, change)
	local flip = self.Flip
	self.TurnId = (self.TurnId or 0) + 1
	local id = self.TurnId
	if GuiService.ReducedMotionEnabled or not self.Root.Visible then
		flip.Visible = false
		change()
		return
	end
	if dir > 0 then
		change()
		flip.Size = UDim2.fromScale(1, 1)
		flip.Visible = true
		local tween = TweenService:Create(flip, TweenInfo.new(FLIP_TIME, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut), {Size = UDim2.fromScale(0, 1)})
		tween.Completed:Once(function()
			if self.TurnId == id then
				flip.Visible = false
			end
		end)
		tween:Play()
	else
		flip.Size = UDim2.fromScale(0, 1)
		flip.Visible = true
		local tween = TweenService:Create(flip, TweenInfo.new(FLIP_TIME, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut), {Size = UDim2.fromScale(1, 1)})
		tween.Completed:Once(function()
			if self.TurnId == id then
				change()
				flip.Visible = false
			end
		end)
		tween:Play()
	end
end

function Book:Select(i)
	local deps = self.Deps
	local n = deps.Config.Neighbors[i]
	if not n then
		return
	end
	self.Selected = i
	for j, c in ipairs(self.Cards) do
		c.Frame.Visible = j == i
	end
	-- Con 20 vecinos la grilla hace scroll: lleva la pagina elegida a la vista
	pcall(function()
		local c = self.Cards[i]
		local grid = self.NeighborGrid
		if c and grid and c.Card.Visible then
			local top = c.Card.AbsolutePosition.Y - grid.AbsolutePosition.Y + grid.CanvasPosition.Y
			local height = c.Card.AbsoluteSize.Y
			if top < grid.CanvasPosition.Y then
				grid.CanvasPosition = Vector2.new(0, math.max(0, top - 6))
			elseif top + height > grid.CanvasPosition.Y + grid.AbsoluteSize.Y then
				grid.CanvasPosition = Vector2.new(0, top + height - grid.AbsoluteSize.Y + 6)
			end
		end
	end)
	-- Mientras una hoja vuelve desde el lomo, lo ultimo elegido manda
	local from = self.ShownPage
	self.ShownPage = i
	local function fill()
		self:FillPage(deps.Config.Neighbors[self.Selected])
	end
	if from == nil or from == i then
		fill()
	else
		self:Turn(if i > from then 1 else -1, fill)
	end
	self:RefreshSeen()
	self:UpdatePageLabel()
	self:CheckFound()
end

-- Foto y ficha de la pagina derecha
function Book:FillPage(n)
	local config = self.Deps.Config
	self.BigRefit = self:SetPrint(self.Big, n, true)
	-- Ultimo respaldo: la lamina bajo pero el telefono no la pudo mostrar
	self.FillId = (self.FillId or 0) + 1
	local fillId = self.FillId
	task.delay(4, function()
		if self.FillId == fillId and self.Root.Visible and self.Right.Visible and not self.Big.Image.IsLoaded
			and not self.Big.Image:FindFirstChild("Live") then
			self.BigRefit = self:DrawLive(self.Big, n, true)
		end
	end)
	self.Big.Caption.Text = n.Name
	local product, other = config.GetProduct(n.Order), config.GetProduct(n.Order2)
	local owes = n.Owes or 0
	local pet = n.Pet or "None"
	local colors, rows = config.Colors, self.Rows
	rows.Shirt.Value.Text = n.Shirt
	rows.Shirt.Icon.Set("Shirt", colors[n.Shirt])
	rows.Pants.Value.Text = n.Pants
	rows.Pants.Icon.Set("Pants", colors[n.Pants])
	rows.Glasses.Value.Text = yesNo(n.Glasses)
	rows.Glasses.Icon.Set("Glasses", nil, not n.Glasses)
	rows.Hat.Value.Text = yesNo(n.Hat)
	rows.Hat.Icon.Set("Hat", HAT_TINT, not n.Hat)
	rows.Pet.Value.Text = pet
	rows.Pet.Icon.Set(if BookArt.Has(pet) then pet else "Dog", nil, pet == "None")
	rows.Buys.Value.Text = if product and other then product.Name .. "\n" .. other.Name elseif product then product.Name else n.Order
	rows.Buys.Icon.SetPair(n.Order, n.Order2)
	rows.Owes.Value.Text = if owes > 0 then "$" .. tostring(owes) else "Nothing"
	rows.Owes.Icon.Set("Money", nil, owes <= 0)
end

function Book:CheckFound()
	self:RefreshHeader()
end

-- Cabecera: peligro > pestana de la ventanilla > contadores; y la cinta en la tarjeta del vecino
function Book:RefreshHeader()
	local alert = self.AlertText
	self.Alert.Visible = alert ~= nil
	self.Alert.Text = alert or ""
	local marked = self.WindowName ~= nil and self.WindowHasPage == true
	self.Bookmark.Visible = alert == nil and marked
	if marked then
		self.Bookmark.Text = string.format("At the window: %s", self.WindowName)
	end
	self.Counters.Visible = alert == nil and not marked
	for i, n in ipairs(self.Deps.Config.Neighbors) do
		local c = self.Cards[i]
		if c and c.Ribbon then
			c.Ribbon.Visible = marked and n.Name == self.WindowName
		end
	end
end

function Book:SetAlert(text)
	if self.AlertText ~= text then
		self.AlertText = text
		self:RefreshHeader()
	end
end

-- Abre la pagina de un vecino por su nombre (borra la busqueda para que se vea)
function Book:SelectByName(name)
	for i, n in ipairs(self.Deps.Config.Neighbors) do
		if n.Name == name then
			if self.SearchBox.Text ~= "" then
				self.SearchBox.Text = ""
			end
			self:Select(i)
			return true
		end
	end
	return false
end

function Book:RefreshSeen()
	local n = self.Deps.Config.Neighbors[self.Selected]
	if not n then
		return
	end
	self.Seen.Text = if self.Discovered.Customers[n.Id] then "Seen at the window" else "Hasn't come by yet"
end

function Book:SetTab(tab)
	self.Tab = tab
	local neighbors = tab == "Neighbors"
	self.Left.Visible = neighbors
	self.Right.Visible = neighbors
	self.AnomalyArea.Visible = tab == "Anomalies"
	self.Monsters.Frame.Visible = tab == "Monsters"
	self.RulesArea.Visible = tab == "Rules"
	self.WidePage.Visible = not neighbors
	self.Prev.Visible = neighbors
	self.Next.Visible = neighbors
	self.PageLabel.Visible = neighbors
	if neighbors then
		self:CheckFound()
	end
	local function paint(b, on)
		b.BackgroundColor3 = if on then Common.PAPER else Common.PAPER_DARK
	end
	paint(self.TabNeighbors, neighbors)
	paint(self.TabAnomalies, tab == "Anomalies")
	paint(self.TabMonsters, tab == "Monsters")
	paint(self.TabRules, tab == "Rules")
end

function Book:SetOpen(open)
	local was = self.Root.Visible
	if open then
		self:BuildPortraits()
	end
	self.Root.Visible = open
	if open then
		self:LayoutDetail()
		self:CheckFound()
		if not was and not GuiService.ReducedMotionEnabled then
			self.OpenScale.Scale = 0.94
			TweenService:Create(self.OpenScale, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {Scale = 1}):Play()
		end
	end
end

function Book:IsOpen()
	return self.Root.Visible
end

-- Aviso de ayuda en el pie del cuaderno (lo usa el tutorial). text = nil lo quita.
function Book:SetCoach(text, onNext)
	if self.CoachConn then
		self.CoachConn:Disconnect()
		self.CoachConn = nil
	end
	self.Coach.Visible = text ~= nil
	if text then
		self.CoachText.Text = text
		self.CoachNext.Visible = onNext ~= nil
		if onNext then
			self.CoachConn = self.CoachNext.Activated:Connect(onNext)
		end
	end
end

-- Cambia el texto de las reglas (por ejemplo cuando cambia el teclado por toque)
function Book:SetRulesText(text)
	self.RulesBody.Text = text
end

-- state.Discovered[myId] = {Customers = {[id] = true}, Anomalies = {[id] = true}}
function Book:Update(state)
	local config = self.Deps.Config
	local mine = state.Discovered and state.Discovered[self.Deps.myId]
	self.Discovered = {
		Customers = (mine and mine.Customers) or {},
		Anomalies = (mine and mine.Anomalies) or {},
	}
	local seenA, seenC = 0, 0
	for _, a in ipairs(config.Anomalies) do
		local card = self.AnomalyCards[a.Id]
		local seen = self.Discovered.Anomalies[a.Id] == true
		if seen then
			seenA += 1
		end
		if card then
			card.Photo.BackgroundColor3 = if seen then Color3.fromRGB(46, 40, 34) else Color3.fromRGB(12, 12, 14)
			local area = config.AnomalyAreas and config.AnomalyAreas[a.Id]
			card.Stamp.Text = if seen then string.upper(area or "STORE") else "?"
			card.Stamp.TextColor3 = if seen then Color3.fromRGB(220, 200, 160) else Color3.fromRGB(90, 90, 90)
			card.Caption.Text = if seen then card.Name else "???"
			card.Caption.TextColor3 = if seen then INK else INK_SOFT
		end
	end
	for i, n in ipairs(config.Neighbors) do
		local seen = self.Discovered.Customers[n.Id] == true
		if seen then
			seenC += 1
		end
		local c = self.Cards[i]
		if c then
			c.Caption.TextColor3 = if seen then INK else INK_SOFT
		end
	end
	self.Counters.Text = string.format("Anomalies %d/%d    Customers %d/%d", seenA, #config.Anomalies, seenC, #config.Neighbors)
	self:RefreshSeen()
	local window = state.Customer and state.Customer.Name or nil
	if window ~= self.WindowName then
		self.WindowName = window
		self.WindowHasPage = false -- la visita final no tiene pagina
		for _, n in ipairs(config.Neighbors) do
			if n.Name == window then
				self.WindowHasPage = true
				break
			end
		end
		self:CheckFound()
	end
end

return Book
