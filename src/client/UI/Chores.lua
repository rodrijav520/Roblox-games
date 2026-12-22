-- Chores (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Chores
-- Tareas de la tienda de la noche (state.Chores). Queda como un contador chico ("2/4"); la lista aparece unos segundos
-- cuando algo cambia (o al tocar el contador) y se vuelve a plegar sola.

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Chores = {}
Chores.__index = Chores

local AUTO_OPEN = 4   -- segundos visible cuando cambia
local TAP_OPEN = 8    -- segundos visible si la abre el jugador

function Chores.new(gui)
	local self = setmetatable({}, Chores)
	self.Rows = {}
	self.OpenUntil = 0
	self.Signature = ""

	local chip = make("TextButton", {
		Name = "ChoreChip",
		Size = UDim2.fromOffset(78, 44),
		Position = UDim2.fromOffset(8, 0),
		BackgroundTransparency = 1,
		Text = "",
		Visible = false,
		ZIndex = 6,
	}, gui)
	self.Chip = chip
	local pill = make("Frame", {
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.new(0, 0, 0, 2),
		BackgroundColor3 = Common.DARK,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		ZIndex = 6,
	}, chip)
	Common.corner(pill, 14)
	self.Stroke = Common.stroke(pill, Color3.fromRGB(150, 220, 160), 1.5, 0.5)
	local icon = Common.icon(pill, "task", 18)
	icon.Position = UDim2.fromOffset(9, 5)
	self.Count = label(pill, {
		Size = UDim2.new(1, -36, 1, 0),
		Position = UDim2.fromOffset(30, 0),
		Font = Common.UI_BOLD,
		TextSize = 14,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 8,
	})

	local list = make("Frame", {
		Name = "ChoreList",
		Size = UDim2.fromOffset(150, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Common.DARK,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 6,
	}, gui)
	Common.corner(list, 8)
	make("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1)}, list)
	make("UIPadding", {PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 6)}, list)
	self.List = list

	chip.Activated:Connect(function()
		if os.clock() < self.OpenUntil then
			self.OpenUntil = 0
		else
			self.OpenUntil = os.clock() + TAP_OPEN
		end
		self:Refresh()
	end)
	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)
	return self
end

function Chores:Layout(Z)
	local x = Z.Margin
	if Z.Compact then
		self.Chip.Position = UDim2.fromOffset(x, 0)
		-- Debajo del hueco de mensajes, para no cruzarse con el aunque sea ancho
		self.List.Position = UDim2.fromOffset(x, Z.SlotY + 52)
	else
		-- En PC arriba a la izquierda esta el chat: las tareas van a media altura
		self.Chip.Position = UDim2.new(0, x, 0.44, 0)
		self.List.Position = UDim2.new(0, x, 0.44, 36)
	end
	self.List.Size = UDim2.fromOffset(Z.ChoreW, 0)
	self.RowH = if Z.Compact then 18 else 22
	for _, row in ipairs(self.Rows) do
		row.Frame.Size = UDim2.new(1, 0, 0, self.RowH)
	end
end

function Chores:Row(i)
	local row = self.Rows[i]
	if row then
		return row
	end
	local frame = make("Frame", {
		Size = UDim2.new(1, 0, 0, self.RowH or 18),
		BackgroundTransparency = 1,
		LayoutOrder = i,
		ZIndex = 7,
	}, self.List)
	local box = make("Frame", {
		Size = UDim2.fromOffset(12, 12),
		Position = UDim2.new(0, 0, 0.5, -6),
		BorderSizePixel = 0,
		ZIndex = 8,
	}, frame)
	Common.corner(box, 3)
	Common.stroke(box, Color3.fromRGB(190, 190, 200), 1, 0.2)
	local name = label(frame, {
		Size = UDim2.new(1, -18, 1, 0),
		Position = UDim2.fromOffset(18, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		ZIndex = 8,
	})
	Common.fit(name, 12, 15)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	row = {Frame = frame, Box = box, Name = name}
	self.Rows[i] = row
	return row
end

function Chores:Refresh()
	self.Chip.Visible = self.Visible == true and self.Total > 0
	self.List.Visible = self.Chip.Visible and os.clock() < self.OpenUntil
end

-- chores = state.Chores ({Id, Name, Done}) o nil
function Chores:Update(chores, visible)
	self.Visible = visible
	chores = chores or {}
	local done, parts = 0, {}
	for i, chore in ipairs(chores) do
		local row = self:Row(i)
		row.Frame.Visible = true
		row.Name.Text = chore.Name or chore.Id or ""
		row.Name.TextColor3 = if chore.Done then Color3.fromRGB(140, 200, 150) else Common.WHITE
		row.Box.BackgroundColor3 = if chore.Done then Color3.fromRGB(80, 170, 100) else Color3.fromRGB(45, 48, 60)
		if chore.Done then
			done += 1
		end
		table.insert(parts, tostring(chore.Id) .. (if chore.Done then "+" else "-"))
	end
	for i = #chores + 1, #self.Rows do
		self.Rows[i].Frame.Visible = false
	end
	self.Total = #chores
	self.Count.Text = string.format("%d/%d", done, #chores)
	self.Stroke.Transparency = if done == #chores then 0 else 0.6
	local signature = table.concat(parts, ",")
	if visible and signature ~= self.Signature then
		self.Signature = signature
		if #chores > 0 then
			self.OpenUntil = os.clock() + AUTO_OPEN
			-- Si nadie vuelve a mandar estado, se pliega igual
			task.delay(AUTO_OPEN + 0.05, function()
				self:Refresh()
			end)
		end
	end
	self:Refresh()
end

return Chores
