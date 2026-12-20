-- Book (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Book
-- El cuaderno de cuentas: pagina grande por vecino (retrato, ficha con iconos), busqueda por nombre, flechas,
-- pestana de anomalias descubiertas y una pagina de reglas. Lo abre una sola persona a la vez (el servidor decide).
-- Funciona con mouse y con toque; el texto usa TextScaled con limites para leerse en celular.

local UserInputService = game:GetService("UserInputService")

local Common = require(script.Parent:WaitForChild("Common"))
local make, label, button = Common.make, Common.label, Common.button

local Book = {}
Book.__index = Book

local LEATHER = Color3.fromRGB(58, 38, 26)
local PAPER_LINE = Color3.fromRGB(110, 90, 62)
local ROWS = {
	{Key = "Shirt", Title = "SHIRT", Icon = "Shirt"},
	{Key = "Pants", Title = "PANTS", Icon = "Pants"},
	{Key = "Glasses", Title = "GLASSES", Icon = "Glasses"},
	{Key = "Hat", Title = "HAT", Icon = "Hat"},
	{Key = "Pet", Title = "PET", Icon = "Pet"},
	{Key = "Buys", Title = "ALWAYS BUYS", Icon = "Product"},
	{Key = "Owes", Title = "OWES", Icon = "Debt"},
}

local function yesNo(v)
	return if v then "Yes" else "No"
end

local function piece(parent, pos, size, color, round)
	local f = make("Frame", {
		Position = pos,
		Size = size,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = parent.ZIndex + 1,
	}, parent)
	if round then
		Common.corner(f, 100)
	end
	return f
end

-- Iconos sencillos hechos con cuadros (sin imagenes). Devuelve {Holder, Tint = {piezas que cambian de color}}
local function makeIcon(parent, kind, z)
	local holder = make("CanvasGroup", {
		Size = UDim2.new(0.12, 0, 0.84, 0),
		Position = UDim2.new(0, 6, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		ZIndex = z,
	}, parent)
	make("UIAspectRatioConstraint", {AspectRatio = 1, AspectType = Enum.AspectType.FitWithinMaxSize}, holder)
	make("UISizeConstraint", {MaxSize = Vector2.new(46, 46)}, holder)
	local ink = Common.INK
	local tint = {}
	local function P(x, y, w, h, color, round)
		local f = piece(holder, UDim2.new(x, 0, y, 0), UDim2.new(w, 0, h, 0), color or ink, round)
		f.ZIndex = z + 1
		return f
	end
	if kind == "Shirt" then
		table.insert(tint, P(0.26, 0.16, 0.48, 0.72))
		table.insert(tint, P(0.04, 0.16, 0.26, 0.34))
		table.insert(tint, P(0.70, 0.16, 0.26, 0.34))
		P(0.40, 0.12, 0.20, 0.12, Common.PAPER)
	elseif kind == "Pants" then
		table.insert(tint, P(0.22, 0.08, 0.56, 0.22))
		table.insert(tint, P(0.22, 0.08, 0.25, 0.84))
		table.insert(tint, P(0.53, 0.08, 0.25, 0.84))
	elseif kind == "Glasses" then
		for _, x in ipairs({0.04, 0.54}) do
			local ring = P(x, 0.28, 0.42, 0.42, ink, true)
			ring.BackgroundTransparency = 1
			Common.stroke(ring, ink, 3, 0)
		end
		P(0.44, 0.45, 0.12, 0.07)
	elseif kind == "Hat" then
		P(0.04, 0.62, 0.92, 0.16)
		P(0.24, 0.22, 0.52, 0.44)
	elseif kind == "Pet" then
		P(0.28, 0.48, 0.44, 0.38, ink, true)
		P(0.10, 0.28, 0.2, 0.24, ink, true)
		P(0.40, 0.14, 0.2, 0.26, ink, true)
		P(0.70, 0.28, 0.2, 0.24, ink, true)
	elseif kind == "Product" then
		P(0.1, 0.26, 0.8, 0.6, Color3.fromRGB(150, 110, 60))
		P(0.44, 0.26, 0.12, 0.6, Color3.fromRGB(210, 190, 140))
	elseif kind == "Debt" then
		local coin = P(0.08, 0.08, 0.84, 0.84, Color3.fromRGB(200, 160, 50), true)
		local t = label(coin, {
			Size = UDim2.new(1, 0, 1, 0),
			Font = Common.UI_BOLD,
			Text = "$",
			TextColor3 = Common.INK,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = z + 2,
		})
		Common.fit(t, 8, 26)
	end
	return {Holder = holder, Tint = tint}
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

	local root = make("Frame", {
		Name = "Book",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 56),
		Size = UDim2.new(0.97, 0, 1, -64),
		BackgroundColor3 = LEATHER,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 10,
	}, gui)
	make("UISizeConstraint", {MaxSize = Vector2.new(1120, 700), MinSize = Vector2.new(360, 240)}, root)
	Common.corner(root, 10)
	Common.stroke(root, Color3.fromRGB(25, 16, 10), 3, 0)
	self.Root = root

	-- Encabezado: pestanas, contadores y cerrar
	local function tab(text, x)
		local b = button(root, text, Common.PAPER_DARK, {
			Size = UDim2.new(0, 124, 0, 36),
			Position = UDim2.new(0, x, 0, 6),
			Font = Common.TYPE,
			TextColor3 = Common.INK,
			ZIndex = 12,
		})
		Common.fit(b, 12, 17)
		return b
	end
	self.TabNeighbors = tab("NEIGHBORS", 12)
	self.TabAnomalies = tab("ANOMALIES", 142)
	self.TabRules = tab("RULES", 272)
	self.Counters = label(root, {
		Size = UDim2.new(1, -470, 0, 36),
		Position = UDim2.new(0, 402, 0, 6),
		Font = Common.TYPE,
		TextColor3 = Color3.fromRGB(235, 220, 185),
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 12,
	})
	Common.fit(self.Counters, 11, 16)
	local close = button(root, "X", Color3.fromRGB(130, 44, 34), {
		Size = UDim2.new(0, 52, 0, 36),
		Position = UDim2.new(1, -60, 0, 6),
		TextSize = Common.TEXT.Large,
		ZIndex = 12,
	})
	close.Activated:Connect(function()
		if deps.OnClose then
			deps.OnClose()
		end
	end)

	-- Dos paginas con lomo
	local function page(name, x, w, seed)
		local p = make("Frame", {
			Name = name,
			Position = UDim2.new(x, 0, 0, 50),
			Size = UDim2.new(w, 0, 1, -104),
			BackgroundColor3 = Common.PAPER,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			ZIndex = 11,
		}, root)
		Common.agePaper(p, seed)
		return p
	end
	self.Left = page("LeftPage", 0.015, 0.40, 21)
	self.Right = page("RightPage", 0.425, 0.56, 22)

	-- Pestana vecinos, pagina izquierda: busqueda y cuadricula
	self.SearchBox = make("TextBox", {
		Name = "Search",
		Size = UDim2.new(1, -16, 0, 34),
		Position = UDim2.new(0, 8, 0, 8),
		BackgroundColor3 = Color3.fromRGB(250, 246, 232),
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		Font = Common.TYPE,
		TextSize = Common.TEXT.Body,
		TextColor3 = Common.INK,
		PlaceholderText = "Search by name",
		PlaceholderColor3 = Common.INK_SOFT,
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
		ScrollBarImageColor3 = Common.INK_SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 13,
	}, self.Left)
	make("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -8, 0, 112),
		CellPadding = UDim2.new(0, 6, 0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	make("UIPadding", {PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 4)}, grid)
	self.NeighborGrid = grid
	self.NoResults = label(self.Left, {
		Size = UDim2.new(1, -20, 0, 40),
		Position = UDim2.new(0, 10, 0, 60),
		Font = Common.HAND,
		TextSize = Common.TEXT.Body,
		TextColor3 = Common.INK_SOFT,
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
	local bigCard, bigPhoto, bigCam = Common.polaroid(detail, {
		Name = "BigPhoto",
		Size = UDim2.new(0.38, 0, 0.74, 0),
		Position = UDim2.new(0.03, 0, 0.03, 0),
		Rotation = -2,
		Caption = "",
		CaptionSize = Common.TEXT.Body,
		CaptionHeight = 30,
		PhotoColor = Color3.fromRGB(214, 204, 178),
		Ambient = Color3.fromRGB(190, 190, 190),
		Tint = Color3.fromRGB(245, 240, 230),
		ZIndex = 14,
	})
	Common.tape(bigCard, UDim2.new(0.5, 0, 0, 0), 3, 17)
	self.BigPhoto, self.BigCam = bigPhoto, bigCam
	self.BigCaption = bigCard.Caption
	Common.fit(self.BigCaption, 11, 20)
	self.Seen = label(detail, {
		Size = UDim2.new(0.38, 0, 0.14, 0),
		Position = UDim2.new(0.03, 0, 0.82, 0),
		Font = Common.HAND,
		TextColor3 = Common.RED,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 14,
	})
	Common.fit(self.Seen, 11, 18)

	local rowsArea = make("Frame", {
		Name = "Rows",
		Size = UDim2.new(0.54, 0, 0.94, 0),
		Position = UDim2.new(0.44, 0, 0.03, 0),
		BackgroundTransparency = 1,
		ZIndex = 14,
	}, detail)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, rowsArea)
	self.Rows = {}
	for i, def in ipairs(ROWS) do
		local row = make("Frame", {
			Size = UDim2.new(1, 0, 1 / #ROWS, -4),
			BackgroundColor3 = Common.PAPER_DARK,
			BackgroundTransparency = 0.65,
			BorderSizePixel = 0,
			LayoutOrder = i,
			ZIndex = 15,
		}, rowsArea)
		Common.corner(row, 6)
		local icon = makeIcon(row, def.Icon, 16)
		local title = label(row, {
			Size = UDim2.new(0.8, -52, 0.34, 0),
			Position = UDim2.new(0, 52, 0.04, 0),
			Font = Common.TYPE,
			TextColor3 = Common.INK_SOFT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = def.Title,
			ZIndex = 16,
		})
		Common.fit(title, 8, 13)
		local value = label(row, {
			Size = UDim2.new(0.8, -52, 0.6, 0),
			Position = UDim2.new(0, 52, 0.36, 0),
			Font = Common.TYPE,
			TextColor3 = Common.INK,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 16,
		})
		Common.fit(value, 11, 22)
		self.Rows[def.Key] = {Value = value, Icon = icon}
	end

	-- Pestana anomalias: tarjetas en una cuadricula con scroll
	local anomalyArea = make("ScrollingFrame", {
		Name = "Anomalies",
		Position = UDim2.new(0.015, 0, 0, 50),
		Size = UDim2.new(0.97, 0, 1, -104),
		BackgroundColor3 = Common.PAPER,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Common.INK_SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 15,
	}, root)
	Common.agePaper(anomalyArea, 23)
	make("UIGridLayout", {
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
			BackgroundColor3 = Color3.fromRGB(244, 240, 230),
			BorderSizePixel = 0,
			LayoutOrder = i,
			ZIndex = 16,
		}, anomalyArea)
		Common.stroke(card, Color3.fromRGB(150, 140, 120), 1, 0.4)
		local photo = make("Frame", {
			Name = "Photo",
			Size = UDim2.new(1, -10, 0.42, 0),
			Position = UDim2.new(0, 5, 0, 5),
			BackgroundColor3 = Color3.fromRGB(12, 12, 14),
			BorderSizePixel = 0,
			ZIndex = 17,
		}, card)
		local stamp = label(photo, {
			Size = UDim2.new(1, -6, 1, -6),
			Position = UDim2.new(0, 3, 0, 3),
			Font = Common.TYPE,
			TextColor3 = Color3.fromRGB(90, 90, 90),
			Text = "?",
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 18,
		})
		Common.fit(stamp, 10, 22)
		local caption = label(card, {
			Size = UDim2.new(1, -8, 0.5, -6),
			Position = UDim2.new(0, 4, 0.46, 2),
			Font = Common.HAND,
			TextColor3 = Common.INK_SOFT,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = "???",
			ZIndex = 18,
		})
		Common.fit(caption, 11, 17)
		self.AnomalyCards[a.Id] = {Photo = photo, Stamp = stamp, Caption = caption, Name = a.Name}
	end

	-- Pestana reglas
	local rules = make("ScrollingFrame", {
		Name = "Rules",
		Position = UDim2.new(0.015, 0, 0, 50),
		Size = UDim2.new(0.97, 0, 1, -104),
		BackgroundColor3 = Common.PAPER,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Common.INK_SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 15,
	}, root)
	Common.agePaper(rules, 24)
	self.RulesBody = label(rules, {
		Size = UDim2.new(1, -28, 0, 0),
		Position = UDim2.new(0, 14, 0, 10),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Common.TYPE,
		TextSize = Common.TEXT.Body,
		LineHeight = 1.15,
		TextColor3 = Common.INK,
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
		TextColor3 = Common.INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 21,
	})
	Common.fit(self.CoachText, 10, 15)
	self.CoachNext = button(coach, "Next", Color3.fromRGB(58, 84, 52), {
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
		Font = Common.TYPE,
		TextColor3 = Color3.fromRGB(235, 220, 185),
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

	self:SetTab("Neighbors")
	return self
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

-- Encuadra la camara del visor segun el origen del modelo
local function frame(cam, model, kind, big)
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

function Book:BuildPortraits()
	if self.Built then
		return
	end
	self.Built = true
	local deps = self.Deps
	for i, n in ipairs(deps.Config.Neighbors) do
		local card, photo, cam = Common.polaroid(self.NeighborGrid, {
			Name = n.Id,
			Size = UDim2.new(),
			Caption = n.Name,
			CaptionSize = Common.TEXT.Small,
			CaptionHeight = 24,
			PhotoColor = Color3.fromRGB(214, 204, 178),
			Ambient = Color3.fromRGB(190, 190, 190),
			Tint = Color3.fromRGB(245, 240, 230),
			LayoutOrder = i,
			ZIndex = 14,
		})
		Common.fit(card.Caption, 9, 15)
		local model, kind = self:Portrait(n)
		model.Parent = photo
		frame(cam, model, kind, false)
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
		self.Cards[i] = {Card = card, Caption = card.Caption}
	end
	self:ApplyFilter()
	self:Select(self.Selected)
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

function Book:Select(i)
	local deps = self.Deps
	local n = deps.Config.Neighbors[i]
	if not n then
		return
	end
	self.Selected = i
	for j, c in ipairs(self.Cards) do
		local stroke = c.Card:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if j == i then Common.RED else Color3.fromRGB(150, 140, 120)
			stroke.Thickness = if j == i then 3 else 1
			stroke.Transparency = if j == i then 0 else 0.4
		end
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
	Common.clearModels(self.BigPhoto)
	local model, kind = self:Portrait(n)
	model.Parent = self.BigPhoto
	frame(self.BigCam, model, kind, true)
	self.BigCaption.Text = n.Name

	local product = deps.Config.GetProduct(n.Order)
	local values = {
		Shirt = n.Shirt,
		Pants = n.Pants,
		Glasses = yesNo(n.Glasses),
		Hat = yesNo(n.Hat),
		Pet = n.Pet,
		Buys = product and product.Name or n.Order,
		Owes = if (n.Owes or 0) > 0 then "$" .. tostring(n.Owes) else "Nothing",
	}
	for key, row in pairs(self.Rows) do
		row.Value.Text = values[key]
	end
	local colors = deps.Config.Colors
	for _, p in ipairs(self.Rows.Shirt.Icon.Tint) do
		p.BackgroundColor3 = colors[n.Shirt] or Color3.new(1, 1, 1)
	end
	for _, p in ipairs(self.Rows.Pants.Icon.Tint) do
		p.BackgroundColor3 = colors[n.Pants] or Color3.fromRGB(50, 50, 50)
	end
	-- Lo que no tiene se ve apagado
	self.Rows.Glasses.Icon.Holder.GroupTransparency = if n.Glasses then 0 else 0.75
	self.Rows.Hat.Icon.Holder.GroupTransparency = if n.Hat then 0 else 0.75
	self.Rows.Pet.Icon.Holder.GroupTransparency = if n.Pet and n.Pet ~= "None" then 0 else 0.75
	self.Rows.Owes.Icon.Holder.GroupTransparency = if (n.Owes or 0) > 0 then 0 else 0.6
	self:RefreshSeen()
	self:UpdatePageLabel()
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
	self.RulesArea.Visible = tab == "Rules"
	self.Prev.Visible = neighbors
	self.Next.Visible = neighbors
	self.PageLabel.Visible = neighbors
	local function paint(b, on)
		b.BackgroundColor3 = if on then Common.PAPER else Common.PAPER_DARK
	end
	paint(self.TabNeighbors, neighbors)
	paint(self.TabAnomalies, tab == "Anomalies")
	paint(self.TabRules, tab == "Rules")
end

function Book:SetOpen(open)
	if open then
		self:BuildPortraits()
	end
	self.Root.Visible = open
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
			card.Caption.TextColor3 = if seen then Common.INK else Common.INK_SOFT
		end
	end
	for i, n in ipairs(config.Neighbors) do
		local seen = self.Discovered.Customers[n.Id] == true
		if seen then
			seenC += 1
		end
		local c = self.Cards[i]
		if c then
			c.Caption.TextColor3 = if seen then Common.INK else Common.INK_SOFT
		end
	end
	self.Counters.Text = string.format("Anomalies %d/%d    Customers %d/%d", seenA, #config.Anomalies, seenC, #config.Neighbors)
	self:RefreshSeen()
end

return Book
