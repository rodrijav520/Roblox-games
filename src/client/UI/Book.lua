-- Book (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Book
-- El cuaderno como album: fotos polaroid de los vecinos (con su pagina de datos) y de las anomalias vistas,
-- con contadores arriba. Lo abre una sola persona a la vez (el servidor decide quien).

local Common = require(script.Parent:WaitForChild("Common"))
local make, label, button = Common.make, Common.label, Common.button

local Book = {}
Book.__index = Book

local LEATHER = Color3.fromRGB(58, 38, 26)
local ROWS = {"Shirt", "Pants", "Glasses", "Hat", "Pet", "Usually buys", "Owes"}

local function yesNo(v)
	return if v then "Yes" else "No"
end

-- deps: {Config, CharacterBuilder, Sounds, myId, OnClose = function()}
function Book.new(gui, deps)
	local self = setmetatable({}, Book)
	self.Deps = deps
	self.Tab = "Neighbors"
	self.Selected = 1
	self.Built = false
	self.Discovered = {Customers = {}, Anomalies = {}}

	local root = make("Frame", {
		Name = "Book",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.53, 0),
		Size = UDim2.new(0.56, 0, 0.8, 0),
		BackgroundColor3 = LEATHER,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 10,
	}, gui)
	make("UISizeConstraint", {MaxSize = Vector2.new(880, 600), MinSize = Vector2.new(640, 430)}, root)
	Common.corner(root, 10)
	Common.stroke(root, Color3.fromRGB(25, 16, 10), 3, 0)
	self.Root = root

	-- Encabezado: pestanas, contadores y cerrar
	self.TabNeighbors = button(root, "NEIGHBORS", Common.PAPER_DARK, {
		Size = UDim2.new(0, 130, 0, 32),
		Position = UDim2.new(0, 18, 0, 6),
		Font = Common.TYPE,
		TextSize = 18,
		TextColor3 = Common.INK,
		ZIndex = 12,
	})
	self.TabAnomalies = button(root, "ANOMALIES", Common.PAPER_DARK, {
		Size = UDim2.new(0, 130, 0, 32),
		Position = UDim2.new(0, 156, 0, 6),
		Font = Common.TYPE,
		TextSize = 18,
		TextColor3 = Common.INK,
		ZIndex = 12,
	})
	self.Counters = label(root, {
		Size = UDim2.new(1, -350, 0, 32),
		Position = UDim2.new(0, 296, 0, 6),
		Font = Common.TYPE,
		TextSize = 15,
		TextColor3 = Color3.fromRGB(235, 220, 185),
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 12,
	})
	local close = button(root, "X", Color3.fromRGB(110, 40, 32), {
		Size = UDim2.new(0, 36, 0, 32),
		Position = UDim2.new(1, -46, 0, 6),
		TextSize = 18,
		ZIndex = 12,
	})
	close.MouseButton1Click:Connect(function()
		if deps.OnClose then
			deps.OnClose()
		end
	end)

	-- Dos paginas con lomo al centro
	local function page(name, x, seed)
		local p = make("Frame", {
			Name = name,
			Position = UDim2.new(x, 0, 0, 46),
			Size = UDim2.new(0.475, 0, 1, -58),
			BackgroundColor3 = Common.PAPER,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			ZIndex = 11,
		}, root)
		Common.agePaper(p, seed)
		return p
	end
	self.Left = page("LeftPage", 0.02, 21)
	self.Right = page("RightPage", 0.505, 22)
	make("Frame", {
		Name = "Spine",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.4925, 0, 0, 46),
		Size = UDim2.new(0, 16, 1, -58),
		BackgroundColor3 = Color3.fromRGB(30, 20, 14),
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		ZIndex = 12,
	}, root)

	-- Pestana vecinos: cuadricula a la izquierda y ficha a la derecha
	local leftTitle = label(self.Left, {
		Size = UDim2.new(1, -20, 0, 34),
		Position = UDim2.new(0, 10, 0, 6),
		Font = Common.TYPE,
		TextSize = 22,
		TextColor3 = Common.INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "THE TAB BOOK",
		ZIndex = 13,
	})
	self.LeftTitle = leftTitle
	local grid = make("Frame", {
		Name = "NeighborGrid",
		Position = UDim2.new(0, 10, 0, 44),
		Size = UDim2.new(1, -20, 1, -52),
		BackgroundTransparency = 1,
		ZIndex = 13,
	}, self.Left)
	make("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -8, 0.25, -8),
		CellPadding = UDim2.new(0, 8, 0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	self.NeighborGrid = grid
	self.Cards = {}

	local detail = make("Frame", {
		Name = "Detail",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 13,
	}, self.Right)
	self.Detail = detail
	local bigCard, bigPhoto, bigCam = Common.polaroid(detail, {
		Name = "BigPhoto",
		Size = UDim2.new(0.56, 0, 0.42, 0),
		Position = UDim2.new(0.06, 0, 0.04, 0),
		Rotation = -2,
		Caption = "",
		CaptionSize = 17,
		PhotoColor = Color3.fromRGB(214, 204, 178),
		Ambient = Color3.fromRGB(190, 190, 190),
		Tint = Color3.fromRGB(245, 240, 230),
		ZIndex = 14,
	})
	Common.tape(bigCard, UDim2.new(0.5, 0, 0, 0), 3, 17)
	self.BigPhoto, self.BigCam = bigPhoto, bigCam
	self.BigCaption = bigCard.Caption
	self.Name = label(detail, {
		Size = UDim2.new(0.34, 0, 0, 60),
		Position = UDim2.new(0.64, 0, 0.06, 0),
		Font = Common.TYPE,
		TextSize = 22,
		TextColor3 = Common.INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 14,
	})
	self.Seen = label(detail, {
		Size = UDim2.new(0.34, 0, 0, 40),
		Position = UDim2.new(0.64, 0, 0.06, 64),
		Font = Common.HAND,
		TextSize = 17,
		TextColor3 = Common.RED,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 14,
	})
	self.Rows = {}
	for i, name in ipairs(ROWS) do
		local y = 0.5 + (i - 1) * 0.066
		label(detail, {
			Size = UDim2.new(0.38, 0, 0.06, 0),
			Position = UDim2.new(0.06, 0, y, 0),
			Font = Common.TYPE,
			TextSize = 17,
			TextColor3 = Common.INK_SOFT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = name,
			ZIndex = 14,
		})
		local value = label(detail, {
			Size = UDim2.new(0.44, 0, 0.06, 0),
			Position = UDim2.new(0.44, 0, y, 0),
			Font = Common.TYPE,
			TextSize = 18,
			TextColor3 = Common.INK,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 14,
		})
		local swatch = make("Frame", {
			Size = UDim2.new(0, 20, 0, 20),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0.88, 0, y + 0.03, 0),
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 14,
		}, detail)
		Common.corner(swatch, 10)
		Common.stroke(swatch, Common.INK, 1, 0.3)
		self.Rows[name] = {Value = value, Swatch = swatch}
	end

	-- Pestana anomalias: tarjetas sobre las dos paginas
	local anomalyArea = make("Frame", {
		Name = "Anomalies",
		Position = UDim2.new(0.03, 0, 0, 52),
		Size = UDim2.new(0.94, 0, 1, -70),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 15,
	}, root)
	make("UIGridLayout", {
		CellSize = UDim2.new(0.2, -8, 0.2, -8),
		CellPadding = UDim2.new(0, 8, 0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, anomalyArea)
	self.AnomalyArea = anomalyArea
	self.AnomalyCards = {}
	for i, a in ipairs(deps.Config.Anomalies) do
		local card = make("Frame", {
			Name = a.Id,
			BackgroundColor3 = Color3.fromRGB(244, 240, 230),
			BorderSizePixel = 0,
			Rotation = ((i * 37) % 5) - 2,
			LayoutOrder = i,
			ZIndex = 16,
		}, anomalyArea)
		Common.stroke(card, Color3.fromRGB(150, 140, 120), 1, 0.4)
		local photo = make("Frame", {
			Name = "Photo",
			Size = UDim2.new(1, -10, 0.4, 0),
			Position = UDim2.new(0, 5, 0, 5),
			BackgroundColor3 = Color3.fromRGB(12, 12, 14),
			BorderSizePixel = 0,
			ZIndex = 17,
		}, card)
		local stamp = label(photo, {
			Size = UDim2.new(1, -6, 1, -6),
			Position = UDim2.new(0, 3, 0, 3),
			Font = Common.TYPE,
			TextSize = 22,
			TextColor3 = Color3.fromRGB(90, 90, 90),
			Text = "?",
			ZIndex = 18,
		})
		local caption = label(card, {
			Size = UDim2.new(1, -8, 0.56, -8),
			Position = UDim2.new(0, 4, 0.42, 4),
			Font = Common.HAND,
			TextSize = 14,
			TextColor3 = Common.INK_SOFT,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = "???",
			ZIndex = 18,
		})
		self.AnomalyCards[a.Id] = {Photo = photo, Stamp = stamp, Caption = caption, Name = a.Name}
	end

	self.TabNeighbors.MouseButton1Click:Connect(function()
		self:SetTab("Neighbors")
	end)
	self.TabAnomalies.MouseButton1Click:Connect(function()
		self:SetTab("Anomalies")
	end)
	self:SetTab("Neighbors")
	return self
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
			CaptionSize = 15,
			CaptionHeight = 22,
			PhotoColor = Color3.fromRGB(214, 204, 178),
			Ambient = Color3.fromRGB(190, 190, 190),
			Tint = Color3.fromRGB(245, 240, 230),
			LayoutOrder = i,
			ZIndex = 14,
		})
		card.Rotation = ((i * 53) % 7) - 3
		local model = deps.CharacterBuilder.Build(n, false)
		model.Parent = photo
		cam.FieldOfView = 34
		cam.CFrame = CFrame.lookAt(Vector3.new(0.7, 3.3, -9.6), Vector3.new(0.7, 3.0, 0))
		local hit = make("TextButton", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 20,
		}, card)
		hit.MouseButton1Click:Connect(function()
			self:Select(i)
			deps.Sounds.Play("PageFlip")
		end)
		self.Cards[i] = {Card = card, Caption = card.Caption}
	end
	self:Select(self.Selected)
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
	Common.clearModels(self.BigPhoto)
	local model = deps.CharacterBuilder.Build(n, false)
	model.Parent = self.BigPhoto
	self.BigCam.FieldOfView = 34
	self.BigCam.CFrame = CFrame.lookAt(Vector3.new(0.8, 3.2, -9.4), Vector3.new(0.8, 2.9, 0))
	self.BigCaption.Text = n.Name
	self.Name.Text = n.Name

	local product = deps.Config.GetProduct(n.Order)
	local values = {
		["Shirt"] = n.Shirt,
		["Pants"] = n.Pants,
		["Glasses"] = yesNo(n.Glasses),
		["Hat"] = yesNo(n.Hat),
		["Pet"] = n.Pet,
		["Usually buys"] = product and product.Name or n.Order,
		["Owes"] = "$" .. tostring(n.Owes),
	}
	for name, row in pairs(self.Rows) do
		row.Value.Text = values[name]
		row.Swatch.Visible = false
	end
	self.Rows.Shirt.Swatch.BackgroundColor3 = deps.Config.Colors[n.Shirt] or Color3.new(1, 1, 1)
	self.Rows.Shirt.Swatch.Visible = true
	self.Rows.Pants.Swatch.BackgroundColor3 = deps.Config.Colors[n.Pants] or Color3.new(0.2, 0.2, 0.2)
	self.Rows.Pants.Swatch.Visible = true
	self:RefreshSeen()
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
	self.NeighborGrid.Visible = neighbors
	self.LeftTitle.Visible = neighbors
	self.Detail.Visible = neighbors
	self.AnomalyArea.Visible = not neighbors
	self.TabNeighbors.BackgroundColor3 = if neighbors then Common.PAPER else Common.PAPER_DARK
	self.TabAnomalies.BackgroundColor3 = if neighbors then Common.PAPER_DARK else Common.PAPER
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
			card.Stamp.TextSize = if seen then 16 else 22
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
	self.Counters.Text = string.format("Anomalies %d/%d · Customers %d/%d", seenA, #config.Anomalies, seenC, #config.Neighbors)
	self:RefreshSeen()
end

return Book
