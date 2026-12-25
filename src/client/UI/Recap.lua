-- Recap (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Recap
-- El resumen de la noche como un recibo de caja: entre noches, al perder (noches logradas y record) y al ganar.
-- Datos: state.Recap = {Sold, CopycatsCaught, CopycatsSold = {{Name, Why}}, AnomaliesFound, AnomaliesMissed = {nombres},
-- TasksDone, Coins = {Sales, Copycats, Reports, Tasks, Night}, Pay = {[userId] = {Fines, Floor, Bonus, Total}}},
-- state.NightsDone, state.NewRecord, state.Best[userId] y, entre noches, state.Message como pie (la cuenta atras).

local Players = game:GetService("Players")

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local Recap = {}
Recap.__index = Recap

local PAPER = Color3.fromRGB(244, 240, 228)
local INK = Common.INK
local SOFT = Common.INK_SOFT
local MAX_MISTAKES = 3

local TITLES = {Night = "CLOSING REPORT", Lost = "THE STORE WENT DARK", Won = "YOU MADE IT TO MORNING"}

-- deps: {myId, OnClose}
function Recap.new(gui, deps)
	local self = setmetatable({}, Recap)
	self.Deps = deps

	local back = make("Frame", {
		Name = "Recap",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 24,
	}, gui)
	self.Back = back
	Common.Bleed(back)

	local card = make("Frame", {
		Name = "Receipt",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -3),
		Size = UDim2.fromOffset(320, 300),
		BackgroundColor3 = PAPER,
		BorderSizePixel = 0,
		ZIndex = 25,
	}, back)
	self.Card = card
	-- Borde de papel arrancado abajo
	for i = 0, 15 do
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new((i + 0.5) / 16, 0, 1, 0),
			Size = UDim2.fromOffset(11, 11),
			Rotation = 45,
			BackgroundColor3 = PAPER,
			BorderSizePixel = 0,
			ZIndex = 25,
		}, card)
	end

	local scroll = make("ScrollingFrame", {
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.new(1, -28, 1, -64),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 26,
	}, card)
	make("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1)}, scroll)
	self.Scroll = scroll

	local close = Common.button(card, "OK", Color3.fromRGB(58, 84, 52), {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.fromOffset(150, 44),
		TextSize = 17,
		ZIndex = 27,
	})
	close.Activated:Connect(function()
		self:Hide()
		if deps.OnClose then
			deps.OnClose()
		end
	end)

	Common.PadPanel(back, function()
		self:Hide()
		if deps.OnClose then
			deps.OnClose()
		end
	end)
	Common.OnLayout(function()
		if back.Visible then
			self:Render()
		end
	end)
	return self
end

function Recap:IsOpen()
	return self.Back.Visible
end

function Recap:Hide()
	self.Back.Visible = false
	self.Kind = nil
	self.Signature = nil
end

function Recap:Add(height, props)
	self.Order += 1
	self.Height += height + 1
	local base = {
		Size = UDim2.new(1, -6, 0, height),
		Font = Common.TYPE,
		TextSize = 14,
		TextColor3 = INK,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = self.Order,
		ZIndex = 27,
	}
	for k, v in pairs(props or {}) do
		base[k] = v
	end
	return label(self.Scroll, base)
end

-- Una linea de recibo: concepto a la izquierda, cantidad o detalle a la derecha
function Recap:Line(left, right, color)
	local holder = self:Add(18, {Text = ""})
	for _, side in ipairs({{left, Enum.TextXAlignment.Left, 0, 0.62}, {right, Enum.TextXAlignment.Right, 0.62, 0.38}}) do
		local l = label(holder, {
			Size = UDim2.new(side[4], 0, 1, 0),
			Position = UDim2.new(side[3], 0, 0, 0),
			Font = Common.TYPE,
			TextColor3 = color or INK,
			TextXAlignment = side[2],
			TextWrapped = false,
			Text = side[1] or "",
			ZIndex = 28,
		})
		Common.fit(l, 12, 14)
		l.TextTruncate = Enum.TextTruncate.AtEnd
	end
end

-- Renglon de la cuenta: concepto, cuantas veces (opcional) y monedas
function Recap:Money(name, count, amount, color, font)
	local holder = self:Add(18, {Text = ""})
	for _, side in ipairs({{name, Enum.TextXAlignment.Left, 0, 0.62}, {count, Enum.TextXAlignment.Right, 0.62, 0.14},
		{amount, Enum.TextXAlignment.Right, 0.76, 0.24}}) do
		local l = label(holder, {
			Size = UDim2.new(side[4], 0, 1, 0),
			Position = UDim2.new(side[3], 0, 0, 0),
			Font = font or Common.TYPE,
			TextColor3 = color or INK,
			TextXAlignment = side[2],
			TextWrapped = false,
			Text = side[1] or "",
			ZIndex = 28,
		})
		Common.fit(l, 12, 14)
		l.TextTruncate = Enum.TextTruncate.AtEnd
	end
end

function Recap:Separator()
	local holder = self:Add(9, {Text = ""})
	for i = 0, 23 do
		make("Frame", {
			Position = UDim2.new(i / 24, 0, 0.5, 0),
			Size = UDim2.new(1 / 40, 0, 0, 1),
			BackgroundColor3 = SOFT,
			BorderSizePixel = 0,
			ZIndex = 28,
		}, holder)
	end
end

function Recap:Render()
	local state, kind = self.State, self.Kind
	if not state or not kind then
		return
	end
	for _, c in ipairs(self.Scroll:GetChildren()) do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	self.Order, self.Height = 0, 0
	local recap = state.Recap
	local endless = state.GameMode == "Endless"

	self:Add(24, {Text = TITLES[kind], Font = Common.UI_BOLD, TextSize = 18, TextColor3 = if kind == "Lost" then Common.RED else INK})
	if kind ~= "Night" then
		local nights = state.NightsDone or math.max(0, (state.Night or 1) - 1)
		self:Add(34, {Text = tostring(nights), Font = Common.UI_BOLD, TextSize = 32})
		self:Add(16, {Text = "Nights survived", TextColor3 = SOFT, TextSize = 13})
		if state.NewRecord then
			self:Add(24, {Text = "NEW RECORD!", Font = Common.UI_BOLD, TextSize = 19, TextColor3 = Common.RED})
		elseif endless then
			local best = (state.Best and state.Best[self.Deps.myId]) or Players.LocalPlayer:GetAttribute("BestNights")
			if best and best > 0 then
				self:Add(18, {Text = string.format("Your best: %d", best), TextColor3 = SOFT})
			end
		end
	end

	if recap then
		self:Separator()
		local coins = recap.Coins or {}
		local pay = recap.Pay and recap.Pay[self.Deps.myId]
		local function plus(amount)
			return "+" .. (amount or 0)
		end
		self:Money("Sales", tostring(recap.Sold or 0), plus(coins.Sales))
		self:Money("Copycats caught", tostring(recap.CopycatsCaught or 0), plus(coins.Copycats))
		self:Money("Changes reported", tostring(recap.AnomaliesFound or 0), plus(coins.Reports))
		if (recap.TasksDone or 0) > 0 then
			self:Money("Tasks", tostring(recap.TasksDone), plus(coins.Tasks))
		end
		if (coins.Night or 0) > 0 then
			self:Money("Night bonus", "", plus(coins.Night))
		end
		if pay then
			if pay.Fines > 0 then
				self:Money("Fines", "", "-" .. pay.Fines, Common.RED)
			end
			if pay.Floor > 0 then
				self:Money("Minimum pay", "", plus(pay.Floor))
			end
			if pay.Bonus > 0 then
				self:Money("Coin bonus", "", plus(pay.Bonus))
			end
			self:Money("Total tonight", "", plus(pay.Total), INK, Common.UI_BOLD)
		end
		local fooled = recap.CopycatsSold or {}
		if #fooled > 0 then
			self:Separator()
			self:Add(18, {Text = "Copycats that fooled you", Font = Common.UI_BOLD, TextSize = 13, TextColor3 = Common.RED, TextXAlignment = Enum.TextXAlignment.Left})
			for i = 1, math.min(#fooled, MAX_MISTAKES) do
				self:Line(fooled[i].Name, fooled[i].Why)
			end
		end
		local missed = recap.AnomaliesMissed or {}
		if #missed > 0 then
			self:Separator()
			self:Add(18, {Text = "Changes you missed", Font = Common.UI_BOLD, TextSize = 13, TextColor3 = Common.RED, TextXAlignment = Enum.TextXAlignment.Left})
			for i = 1, math.min(#missed, MAX_MISTAKES) do
				local l = self:Add(18, {Text = missed[i], TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false})
				Common.fit(l, 12, 14)
				l.TextTruncate = Enum.TextTruncate.AtEnd
			end
		end
	end

	-- Entre noches: la cuenta atras que manda el servidor
	if kind == "Night" and state.Message and state.Message ~= "" then
		self:Separator()
		local foot = self:Add(34, {Text = state.Message, TextSize = 13, TextColor3 = SOFT})
		self.Footer = foot
	else
		self.Footer = nil
	end

	local Z = Common.Z
	self.Card.Size = UDim2.fromOffset(math.min(320, Z.W - 24), math.min(self.Height + 76, Z.H - 14))
end

-- Lo que define el contenido (el pie cambia cada segundo y no obliga a rehacer todo)
local function signatureOf(state, myId)
	local r = state.Recap or {}
	local pay = r.Pay and r.Pay[myId]
	return table.concat({
		tostring(r.Sold), tostring(r.CopycatsCaught), tostring(r.AnomaliesFound),
		tostring(#(r.CopycatsSold or {})), tostring(#(r.AnomaliesMissed or {})),
		tostring(state.NightsDone), tostring(state.NewRecord),
		tostring(r.TasksDone), tostring(pay and pay.Total), tostring(pay and pay.Fines),
	}, "|")
end

-- kind: "Night" | "Lost" | "Won"
function Recap:Show(state, kind)
	self.State, self.Kind = state, kind
	self.Signature = signatureOf(state, self.Deps.myId)
	self.Back.Visible = true
	self.Scroll.CanvasPosition = Vector2.zero
	self:Render()
end

function Recap:Update(state)
	if not self.Back.Visible then
		return
	end
	self.State = state
	local signature = signatureOf(state, self.Deps.myId)
	if signature ~= self.Signature then
		self.Signature = signature
		self:Render()
	elseif self.Footer then
		self.Footer.Text = state.Message or ""
	end
end

return Recap
