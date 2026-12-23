-- Chores (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Chores
-- Tareas de la tienda de la noche (state.Chores), en papel de comanda. Queda como un contador chico ("2/4"); la lista aparece unos segundos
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
		Size = UDim2.fromOffset(84, 44),
		Position = UDim2.fromOffset(8, 0),
		BackgroundTransparency = 1,
		Text = "",
		Visible = false,
		ZIndex = 6,
	}, gui)
	self.Chip = chip
	local slip = make("Frame", {
		Size = UDim2.new(1, 0, 0, 32),
		Position = UDim2.new(0, 0, 0, 4),
		ZIndex = 6,
	}, chip)
	Common.ticket(slip)
	local icon = Common.icon(slip, "task", 20, Common.INK_SOFT)
	icon.Position = UDim2.fromOffset(8, 6)
	self.Count = label(slip, {
		Size = UDim2.new(1, -36, 1, 0),
		Position = UDim2.fromOffset(32, 0),
		FontFace = Common.SERIF,
		TextColor3 = Common.INK,
		TextSize = 16,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 8,
	})

	local list = make("Frame", {
		Name = "ChoreList",
		Size = UDim2.fromOffset(150, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 6,
	}, gui)
	-- El margen va en un marco interior para que el papel llegue a los bordes
	Common.ticket(list)
	local rows = make("Frame", {
		Name = "Rows",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 7,
	}, list)
	make("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, rows)
	make("UIPadding", {PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, rows)
	self.RowsFrame = rows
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
		-- Pegada al contador si el hueco de mensajes no llega hasta aqui; si llega, debajo de el
		local free = (Z.W - Z.SlotMaxW) / 2 >= x + Z.ChoreW + 4
		self.List.Position = UDim2.fromOffset(x, if free then 44 else Z.SlotY + 52)
	else
		-- En PC arriba a la izquierda esta el chat: las tareas van a media altura
		self.Chip.Position = UDim2.new(0, x, 0.44, 0)
		self.List.Position = UDim2.new(0, x, 0.44, 44)
	end
	self.List.Size = UDim2.fromOffset(Z.ChoreW, 0)
	self.RowH = if Z.Compact then 22 else 26
	for _, row in ipairs(self.Rows) do
		row.Frame.Size = UDim2.new(1, 0, 0, self.RowH)
		row.Limit.MaxTextSize = if Z.Compact then 15 else 18
	end
end

function Chores:Row(i)
	local row = self.Rows[i]
	if row then
		return row
	end
	local frame = make("Frame", {
		Size = UDim2.new(1, 0, 0, self.RowH or 22),
		BackgroundTransparency = 1,
		LayoutOrder = i,
		ZIndex = 7,
	}, self.RowsFrame)
	local box, setDone = Common.checkbox(frame, 13, 8)
	box.Position = UDim2.new(0, 1, 0.5, -6)
	local name = label(frame, {
		Size = UDim2.new(1, -24, 1, 0),
		Position = UDim2.fromOffset(24, 0),
		FontFace = Font.new("rbxasset://fonts/families/Kalam.json", Enum.FontWeight.Bold),
		TextColor3 = Common.INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		RichText = true, -- para el tachado
		ZIndex = 8,
	})
	Common.fit(name, 12, if Common.Z.Compact then 15 else 18)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	row = {Frame = frame, SetDone = setDone, Name = name, Limit = name:FindFirstChildOfClass("UITextSizeConstraint")}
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
		local text = chore.Name or chore.Id or ""
		row.Name.Text = if chore.Done then "<s>" .. text .. "</s>" else text
		row.Name.TextColor3 = if chore.Done then Common.INK_SOFT else Common.INK
		row.SetDone(chore.Done == true)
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
	self.Count.TextColor3 = if done == #chores then Common.GREEN_INK else Common.INK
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
