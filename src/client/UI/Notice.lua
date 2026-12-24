-- Notice (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Notice
-- "Una sola voz": el unico hueco de mensajes del juego (arriba al centro). Nunca hay dos carteles.
--   Prioridad: peligro > objetivo > aviso. Maximo 2 lineas.
--   Chip = dato corto a la derecha (metros, segundos, porcentaje).
--   Con peligro, la segunda linea la ocupa el aviso nuevo, el objetivo o la explicacion (en ese orden).
--   Un objetivo nuevo se queda unos segundos; despues los avisos cortos pueden pasar por delante y el objetivo vuelve.
--   La primera vez que sale un tema (Topic) se explica completo; despues queda la version corta con su icono.
-- Los textos se escriben en ingles; LocalizeController los traduce en pantalla (aqui solo se mide ya traducido).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Common = require(script.Parent:WaitForChild("Common"))
local make, label = Common.make, Common.label

local translate = function(text)
	return text
end
do
	local ok, Locale = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
	end)
	if ok then
		translate = Locale.T
	else
		warn("Notice sin Locale: " .. tostring(Locale))
	end
end

local Notice = {}
Notice.__index = Notice

local HOLD = 2.5        -- segundos que un objetivo nuevo no se deja tapar por un aviso
local FULL = 8          -- segundos que dura la explicacion completa la primera vez
local SEEN_AFTER = 3    -- con estos segundos en pantalla el tema cuenta como explicado
local MAX_QUEUE = 3
local STALE = 12        -- un aviso que no alcanzo a salir en este tiempo ya no sirve

local ICON = 22
local ACTION_W = 44
local DANGER_BG = Color3.fromRGB(94, 28, 23)
local DANGER_EDGE = Color3.fromRGB(226, 96, 76)
-- Filo segun el tipo: {color, transparencia}
local EDGE = {
	danger = {DANGER_EDGE, 0.1},
	goal = {Common.BRASS_LIVE, 0.15},
	info = {Common.BRASS, Common.BRASS_ALPHA},
}

-- deps: {Seen(topic) -> bool, MarkSeen(topic), Blocked() -> bool}
function Notice.new(gui, deps)
	local self = setmetatable({}, Notice)
	self.Deps = deps
	self.Persist = {}   -- [clave] = objetivo o peligro que se queda mientras dure
	self.Queue = {}     -- avisos cortos esperando
	self.Active = nil   -- aviso corto en turno {Text, Sub, Left, ...}
	self.Alpha = 0
	self.Key = nil

	local slot = make("Frame", {
		Name = "Voice",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 28),
		Size = UDim2.fromOffset(300, 28),
		BackgroundColor3 = Common.PLATE,
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 8,
	}, gui)
	self.Corner = Common.corner(slot, 8)
	self.Slot = slot
	self.Stroke = Common.stroke(slot, Common.BRASS, 1.5, 1)
	self.Icon = Common.icon(slot, "info", ICON)
	self.Icon.AnchorPoint = Vector2.new(0, 0.5)
	self.Icon.Position = UDim2.new(0, 8, 0.5, 0)

	local function line(name, font, color)
		return label(slot, {
			Name = name,
			Font = font,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 9,
		})
	end
	self.Line1 = line("Line1", Common.UI_BOLD, Common.CREAM)
	self.Line2 = line("Line2", Common.UI, Color3.fromRGB(224, 212, 186))
	self.Chip = line("Chip", Common.UI_BOLD, Common.BRASS_LIVE)
	self.Chip.TextXAlignment = Enum.TextXAlignment.Right

	self.Actions = {}
	for i = 1, 2 do
		local b = Common.button(slot, "", Common.ENAMEL_GREEN_DEEP, {
			TextColor3 = Common.CREAM,
			AnchorPoint = Vector2.new(1, 0.5),
			Size = UDim2.fromOffset(ACTION_W, 44),
			TextSize = 13,
			Visible = false,
			ZIndex = 10,
		})
		local pad = b:FindFirstChildOfClass("UIPadding")
		if pad then
			pad:Destroy()
		end
		b.Activated:Connect(function()
			local action = self.ActionList and self.ActionList[i]
			if action then
				action.OnClick()
			end
		end)
		self.Actions[i] = b
	end

	Common.OnLayout(function(Z)
		slot.Position = UDim2.new(0.5, 0, 0, Z.SlotY)
		self.Key = nil -- se vuelve a medir
	end)
	RunService.Heartbeat:Connect(function(dt)
		self:Step(dt)
	end)
	return self
end

-- Objetivo o peligro que se queda hasta que se quite (item = nil).
-- item = {Priority = "danger"|"goal", Rank, Text, Sub, Short, Topic, Icon, Chip, Actions = {{Text, OnClick}}, Id}
-- Con Id, el texto puede cambiar (una cuenta regresiva) sin que cuente como objetivo nuevo.
function Notice:Set(key, item)
	if not item then
		self.Persist[key] = nil
		return
	end
	local old = self.Persist[key]
	if old and ((old.Text == item.Text and old.Sub == item.Sub) or (item.Id ~= nil and old.Id == item.Id)) then
		item.Since, item.Full, item.Shown, item.Marked = old.Since, old.Full, old.Shown, old.Marked
	else
		item.Since = os.clock()
		item.Shown = 0
		item.Full = item.Topic ~= nil and not self.Deps.Seen(item.Topic)
	end
	self.Persist[key] = item
end

-- Aviso corto. opts = {Sub, Icon, Topic, Short, Duration}. Uno que empieza igual al que se ve lo reemplaza en su
-- lugar (cuentas regresivas). Con Topic ya visto se usa Short.
function Notice:Push(text, opts)
	if type(text) ~= "string" or text == "" then
		return
	end
	opts = opts or {}
	local sub, topic = opts.Sub, opts.Topic
	if topic and self.Deps.Seen(topic) then
		if opts.Short == false then
			return
		end
		text, sub, topic = opts.Short or text, nil, nil
	end
	local chars = #text + #(sub or "")
	-- En celular los avisos normales duran menos (el peligro no pasa por aqui: se queda mientras dure)
	local duration = opts.Duration or (if Common.Z.Compact
		then math.clamp(1.4 + chars * 0.028, 2, 4.5)
		else math.clamp(1.8 + chars * 0.04, 2.6, 6.5))
	local head = string.sub(text, 1, 18)
	local act = self.Active
	if act and string.sub(act.Text, 1, 18) == head and act.Sub == sub then
		act.Text = text
		act.Left = math.max(act.Left, 1.8)
		return
	end
	for _, q in ipairs(self.Queue) do
		if q.Text == text and q.Sub == sub then
			return
		end
	end
	if #self.Queue >= MAX_QUEUE then
		table.remove(self.Queue, 1)
	end
	table.insert(self.Queue, {Text = text, Sub = sub, Icon = opts.Icon or "info", Topic = topic, Left = duration, At = os.clock()})
end

-- Texto corto del peligro actual (el cuaderno lo muestra en su cabecera porque tapa este hueco)
function Notice:DangerText()
	local d = self:Best("danger")
	return d and (d.Short or d.Text) or nil
end

function Notice:Best(priority)
	local best = nil
	for _, item in pairs(self.Persist) do
		if item.Priority == priority and (not best or (item.Rank or 0) > (best.Rank or 0)) then
			best = item
		end
	end
	return best
end

-- Lineas que le tocan a un objetivo o peligro segun si todavia se esta explicando
local function linesOf(item)
	if item.Full and item.Shown < FULL then
		return item.Text, item.Sub
	end
	if item.Short then
		return item.Short, nil
	end
	return item.Text, item.Sub
end

function Notice:Compose()
	local danger = self:Best("danger")
	local goal = self:Best("goal")
	local act = self.Active
	if danger then
		local first, second = linesOf(danger)
		-- "X is inside" ya lo dice el peligro: no se repite como segunda linea
		if act and string.find(act.Text, " inside", 1, true) then
			self.Active, act = nil, nil
		end
		local chip = danger.Chip
		local usesAct = false
		if act then
			second, usesAct = act.Text, true
		elseif goal and not second then
			second, chip = goal.Text, chip or goal.Chip
		end
		return {Line1 = first, Line2 = second, Chip = chip, Icon = "danger", Style = "danger"}, danger, usesAct
	end
	if goal and (not act or os.clock() - goal.Since < HOLD) then
		local first, second = linesOf(goal)
		return {Line1 = first, Line2 = second, Chip = goal.Chip, Icon = goal.Icon or "goal", Style = "goal", Actions = goal.Actions}, goal, false
	end
	if act then
		return {Line1 = act.Text, Line2 = act.Sub, Icon = act.Icon, Style = "info"}, nil, true
	end
	return nil, nil, false
end

function Notice:Render(view)
	local Z = Common.Z
	local size = Z.FontNotice
	local compact = Z.Compact
	local lineH = size + (if compact then 3 else 4)
	local iconSize = if compact then 18 else ICON
	local actions = view.Actions or {}
	self.ActionList = actions
	local actionsW = #actions * (ACTION_W + 4)

	local chip = view.Chip and translate(view.Chip) or nil
	local chipW = chip and (math.ceil(Common.measure(chip, Common.MIN_TEXT, Common.UI_BOLD, 200).X) + 10) or 0
	local fixed = 8 + iconSize + 8 + chipW + actionsW + 10

	local first = translate(view.Line1 or "")
	local second = view.Line2 and translate(view.Line2) or nil
	local w1 = Common.measure(first, size, Common.UI_BOLD, 4000).X
	-- Celular: pildora corta, salvo que lleve botones o la frase no quepa en dos lineas
	local maxW = Z.SlotMaxW
	if compact and #actions == 0 and view.Style ~= "danger" and w1 <= (Z.PillW - fixed) * 1.7 then
		maxW = Z.PillW
	end
	local maxText = math.max(120, maxW - fixed)
	local textW, h1, h2 = 0, lineH, 0
	if second and w1 + 6 > maxText then
		second = nil -- lo primero no cabe en una linea: usa las dos
	end
	if second then
		local w2 = Common.measure(second, size - 1, Common.UI, 4000).X
		textW = math.min(maxText, math.ceil(math.max(w1, w2)) + 6)
		h2 = lineH
	else
		textW = math.min(maxText, math.ceil(w1) + 6)
		if w1 + 6 > maxText then
			h1 = lineH * 2 -- una sola frase larga: se parte en dos lineas
		end
	end
	local height = math.max(h1 + h2 + (if compact then 6 else 8), if #actions > 0 then 48 elseif compact then 28 else 30)
	self.Corner.CornerRadius = UDim.new(0, if compact then 14 else 8)
	self.Icon.Size = UDim2.fromOffset(iconSize, iconSize)
	self.Slot.Size = UDim2.fromOffset(fixed + textW, height)

	local left = 8 + iconSize + 8
	local top = math.floor((height - h1 - h2) / 2)
	self.Line1.TextSize = size
	self.Line1.TextWrapped = not second
	self.Line1.Position = UDim2.fromOffset(left, top)
	self.Line1.Size = UDim2.fromOffset(textW, h1)
	self.Line1.Text = view.Line1 or ""
	self.Line2.Visible = second ~= nil
	self.Line2.TextSize = size - 1
	self.Line2.TextWrapped = false
	self.Line2.Position = UDim2.fromOffset(left, top + h1)
	self.Line2.Size = UDim2.fromOffset(textW, h2)
	self.Line2.Text = view.Line2 or ""

	self.Chip.Visible = chip ~= nil
	self.Chip.TextSize = Common.MIN_TEXT
	self.Chip.Position = UDim2.fromOffset(left + textW, 0)
	self.Chip.Size = UDim2.new(0, chipW, 1, 0)
	self.Chip.Text = view.Chip or ""

	for i, b in ipairs(self.Actions) do
		local action = actions[i]
		b.Visible = action ~= nil
		if action then
			b.Text = action.Text
			b.Position = UDim2.new(1, -2 - (#actions - i) * (ACTION_W + 4), 0.5, 0)
			b.BackgroundColor3 = if i == #actions and i > 1 then Common.ENAMEL_RED else Common.ENAMEL_GREEN_DEEP
		end
	end

	if self.IconKind ~= view.Icon then
		self.IconKind = view.Icon
		Common.paintIcon(self.Icon, view.Icon)
	end
	local danger = view.Style == "danger"
	self.Slot.BackgroundColor3 = if danger then DANGER_BG else Common.PLATE
	self.Edge = EDGE[view.Style] or EDGE.info
	self.Stroke.Color = self.Edge[1]
	self.Chip.TextColor3 = if danger then Common.CREAM else Common.BRASS_LIVE
	self.Style = view.Style
end

function Notice:Step(dt)
	local now = os.clock()
	local blocked = self.Deps.Blocked ~= nil and self.Deps.Blocked()
	-- Los avisos que envejecieron esperando se descartan
	while self.Queue[1] and now - self.Queue[1].At > STALE do
		table.remove(self.Queue, 1)
	end
	if self.Active and blocked and now - self.Active.At > STALE then
		self.Active = nil
	end
	if not self.Active and self.Queue[1] and not blocked then
		self.Active = table.remove(self.Queue, 1)
	end

	local view, item, usesAct = nil, nil, false
	if not blocked then
		view, item, usesAct = self:Compose()
	end

	if item then
		item.Shown += dt
		if item.Full and item.Topic and item.Shown >= SEEN_AFTER and not item.Marked then
			item.Marked = true
			self.Deps.MarkSeen(item.Topic)
		end
	end
	-- El aviso solo gasta su tiempo mientras se ve
	if usesAct and self.Active then
		-- El tema cuenta como explicado cuando de verdad salio en pantalla
		if self.Active.Topic then
			self.Deps.MarkSeen(self.Active.Topic)
			self.Active.Topic = nil
		end
		self.Active.Left -= dt
		if self.Active.Left <= 0 then
			self.Active = nil
		end
	end

	local target = if view then 1 else 0
	if view then
		local parts = {view.Line1, view.Line2 or "", view.Chip or "", view.Icon, view.Style}
		for _, a in ipairs(view.Actions or {}) do
			table.insert(parts, a.Text)
		end
		local key = table.concat(parts, "|")
		self.ActionList = view.Actions
		if key ~= self.Key then
			self.Key = key
			self:Render(view)
		end
	end
	local speed = 7 * dt
	if self.Alpha < target then
		self.Alpha = math.min(target, self.Alpha + speed)
	else
		self.Alpha = math.max(target, self.Alpha - speed)
	end
	local a = self.Alpha
	self.Slot.Visible = a > 0.01
	self.Slot.BackgroundTransparency = 1 - (1 - Common.PLATE_ALPHA) * a
	self.Stroke.Transparency = 1 - (1 - (self.Edge or EDGE.info)[2]) * a
	self.Line1.TextTransparency = 1 - a
	self.Line2.TextTransparency = 1 - a
	self.Chip.TextTransparency = 1 - a
end

return Notice
