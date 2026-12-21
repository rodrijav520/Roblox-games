-- Tutorial (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Tutorial
-- Tutorial guiado de la noche 1, se puede saltar. Cada paso avanza cuando el jugador hace la accion (se lee del estado
-- del servidor y de los botones) o con "Next". Resalta botones (borde que parpadea) y el producto (Highlight 3D).
-- Cada jugador tiene el suyo; la marca TutorialDone se guarda para no repetirlo.

local TweenService = game:GetService("TweenService")

local Common = require(script.Parent:WaitForChild("Common"))
local make, label, button = Common.make, Common.label, Common.button

local Tutorial = {}
Tutorial.__index = Tutorial

local GOLD = Color3.fromRGB(255, 214, 90)

local STEP_COUNT = 7

-- deps: {Config, myId, Book, Targets = {Book, Report, Light, Sell, Shutter: function() -> GuiObject}, OnFinish = function(completed)}
function Tutorial.new(gui, deps)
	local self = setmetatable({}, Tutorial)
	self.Deps = deps
	self.Step = 0
	self.Finished = false
	self.SeenCustomer = false
	self.Pulses = {}
	self.Highlights = {}
	self.State = nil

	local panel = make("Frame", {
		Name = "TutorialPanel",
		Position = UDim2.new(0, 8, 0, 84),
		Size = UDim2.new(0, 240, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(24, 22, 18),
		BackgroundTransparency = 0.08,
		Visible = false,
		ZIndex = 45,
	}, gui)
	Common.corner(panel, 10)
	Common.stroke(panel, GOLD, 2, 0.2)
	local padding = make("UIPadding", {
		PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
	}, panel)
	local listLayout = make("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6)}, panel)
	self.Panel = panel

	self.Header = label(panel, {
		Size = UDim2.new(1, 0, 0, 20),
		Font = Common.UI_BOLD,
		TextSize = Common.TEXT.Small,
		TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 1,
		ZIndex = 46,
	})
	self.Body = label(panel, {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextSize = Common.TEXT.Body,
		TextColor3 = Color3.fromRGB(245, 238, 220),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = 2,
		ZIndex = 46,
	})
	local row = make("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		ZIndex = 46,
	}, panel)
	self.Row = row
	self.Pad = padding
	self.List = listLayout
	self.NextButton = button(row, "Next", Color3.fromRGB(58, 84, 52), {
		Size = UDim2.new(0.4, -4, 1, 0),
		TextSize = Common.TEXT.Small,
		ZIndex = 47,
	})
	self.SkipButton = button(row, "Skip tutorial", Color3.fromRGB(90, 40, 36), {
		Size = UDim2.new(0.6, -4, 1, 0),
		Position = UDim2.new(0.4, 4, 0, 0),
		TextSize = Common.TEXT.Small,
		ZIndex = 47,
	})
	self.NextButton.Activated:Connect(function()
		self:Advance()
	end)
	self.SkipButton.Activated:Connect(function()
		self:Finish(false)
	end)
	Common.OnLayout(function(Z)
		self:Layout(Z)
	end)
	return self
end

-- Lugar y tamano segun la zona: a la izquierda, debajo del hueco de avisos (chico en celular)
function Tutorial:Layout(Z)
	local c = Z.Compact
	self.Panel.Position = UDim2.new(0, Z.Margin, 0, Z.TutorialY)
	self.Panel.Size = UDim2.new(0, Z.TutorialW, 0, 0)
	self.Pad.PaddingTop = UDim.new(0, if c then 5 else 8)
	self.Pad.PaddingBottom = UDim.new(0, if c then 6 else 10)
	self.Pad.PaddingLeft = UDim.new(0, if c then 8 else 12)
	self.Pad.PaddingRight = UDim.new(0, if c then 8 else 12)
	self.List.Padding = UDim.new(0, if c then 4 else 6)
	self.Header.Size = UDim2.new(1, 0, 0, if c then 14 else 20)
	self.Header.TextSize = if c then 12 else Common.TEXT.Small
	self.Body.TextSize = if c then 13 else Common.TEXT.Body
	self.Row.Size = UDim2.new(1, 0, 0, if c then 28 else 40)
	self.NextButton.TextSize = if c then 13 else Common.TEXT.Small
	self.SkipButton.TextSize = if c then 13 else Common.TEXT.Small
	if self.State then
		self:Render(self.State)
	end
end

function Tutorial:IsFinished()
	return self.Finished
end

---------------------------------------------------------------------
-- Resaltados
---------------------------------------------------------------------
function Tutorial:ClearHighlights()
	for _, p in ipairs(self.Pulses) do
		p:Destroy()
	end
	table.clear(self.Pulses)
	for _, h in ipairs(self.Highlights) do
		h:Destroy()
	end
	table.clear(self.Highlights)
	self.Marked = nil
end

-- Borde dorado que parpadea alrededor de un boton
function Tutorial:PulseGui(target)
	if not target or not target.Parent then
		return
	end
	local ring = make("Frame", {
		Name = "TutorialRing",
		Position = UDim2.new(0, -5, 0, -5),
		Size = UDim2.new(1, 10, 1, 10),
		BackgroundTransparency = 1,
		ZIndex = 60,
	}, target)
	local corner = target:FindFirstChildOfClass("UICorner")
	Common.corner(ring, corner and corner.CornerRadius.Offset + 5 or 12)
	local stroke = Common.stroke(ring, GOLD, 4, 0)
	local tw = TweenService:Create(stroke, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {Transparency = 0.8, Thickness = 7})
	tw:Play()
	ring.Destroying:Connect(function()
		tw:Cancel()
	end)
	table.insert(self.Pulses, ring)
end

-- Highlight 3D sobre un objeto del mapa
function Tutorial:HighlightWorld(adornee)
	if not adornee or not adornee.Parent then
		return
	end
	local h = Instance.new("Highlight")
	h.Name = "TutorialHighlight"
	h.Adornee = adornee
	h.FillColor = GOLD
	h.FillTransparency = 0.6
	h.OutlineColor = GOLD
	h.OutlineTransparency = 0
	h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	h.Parent = adornee
	table.insert(self.Highlights, h)
end

-- Producto que falta entregar (primero de state.Order.Items que la tienda tenga en una repisa)
function Tutorial:NextProduct(state)
	local order = state.Order
	if not order or type(order.Items) ~= "table" then
		return nil
	end
	local products = workspace:FindFirstChild("Store") and workspace.Store:FindFirstChild("Products")
	if not products then
		return nil
	end
	for _, id in ipairs(order.Items) do
		local delivered = order.Delivered and order.Delivered[id]
		local part = products:FindFirstChild(tostring(id))
		if part and not delivered then
			return part:FindFirstChild("Visual") or part, tostring(id)
		end
	end
	return nil
end

---------------------------------------------------------------------
-- Pasos
---------------------------------------------------------------------
local function iHold(state, myId, order)
	local items = state.HeldItems and state.HeldItems[myId]
	if type(items) == "table" and #items > 0 then
		if order and type(order.Items) == "table" then
			for _, id in ipairs(items) do
				if table.find(order.Items, id) then
					return true
				end
			end
		end
		return true
	end
	return false
end

-- Texto y resaltados del paso actual
function Tutorial:Render(state)
	local step = self.Step
	local target = self.Deps.Targets
	local config = self.Deps.Config
	local customer = state.Customer
	local text, marks, world = "", {}, nil

	-- En celular los textos son mas cortos (el panel es chico y no debe tapar la tienda)
	local short = Common.Z.Compact
	if step == 1 then
		text = if short then "Wait near the counter. A neighbor will come to the window."
			else "Neighbors will come to the window to buy things. Stay near the counter and wait for the first one."
	elseif step == 2 then
		text = Common.Pick(
			"A neighbor is at the window. Press Q to open the tab book.",
			"A neighbor is at the window. Tap the BOOK button to open the tab book.")
		marks = {"Book"}
	elseif step == 3 then
		local who = customer and customer.Name or "the neighbor"
		text = if short then string.format("Find %s in the book. Compare shirt, pants, glasses, hat, pet, order and debt. Press Next.", who)
			else string.format("Find %s in the book and compare everything: shirt, pants, glasses, hat, pet, what they ask for and what they owe. Press Next when you are done.", who)
	elseif step == 4 then
		local loc = customer and customer.Location
		if loc then
			if short then
				text = Common.Pick(
					string.format("Grab their order. Find it: %s. Press E near it.", tostring(loc)),
					string.format("Grab their order. Find it: %s. Tap the grab button near it.", tostring(loc)))
			else
				text = Common.Pick(
					string.format("Grab what they asked for. Find it: %s. Press E when you are close.", tostring(loc)),
					string.format("Grab what they asked for. Find it: %s. Tap the grab button when you are close.", tostring(loc)))
			end
		else
			text = "They asked for something the store does not sell. That is a bad sign."
		end
		local part = self:NextProduct(state)
		world = part
	elseif step == 5 then
		text = if short then "Everything matches? Sell. Something is different? Close the shutter. A Copycat changes 1 or 2 details."
			else "If everything matches, press Sell. If anything is different, close the shutter. A Copycat always has one or two details changed."
		marks = {"Sell", "Shutter"}
	elseif step == 6 then
		if short then
			text = Common.Pick(
				"Did something in the store change? Press R, then click it. A wrong report costs coins.",
				"Did something in the store change? Tap REPORT, then tap it. A wrong report costs coins.")
		else
			text = Common.Pick(
				"Sometimes something in the store changes on its own. Press R, then click on the thing that looks different. A wrong report costs coins.",
				"Sometimes something in the store changes on its own. Tap REPORT, then tap the thing that looks different. A wrong report costs coins.")
		end
		marks = {"Report"}
	elseif step == 7 then
		local secs = config.Flashlight and config.Flashlight.Battery or 14
		if short then
			text = Common.Pick(
				string.format("Press F: the flashlight pushes The Hollow Man back. The battery lasts %d seconds each night.", secs),
				string.format("Tap LIGHT: the flashlight pushes The Hollow Man back. The battery lasts %d seconds each night.", secs))
		else
			text = Common.Pick(
				string.format("Flashlight (F): shine it at The Hollow Man to push him back. The battery drains while it is on (%d seconds per night) and refills every night. Press F to try it.", secs),
				string.format("Flashlight: shine it at The Hollow Man to push him back. The battery drains while it is on (%d seconds per night) and refills every night. Tap the LIGHT button to try it.", secs))
		end
		marks = {"Light"}
	elseif step == 8 then
		text = "That is everything you need. Good luck out there!"
	end

	self.Header.Text = string.format("TUTORIAL  -  Step %d of %d", math.min(step, STEP_COUNT), STEP_COUNT)
	self.Body.Text = text
	self.NextButton.Text = if step >= 8 then "Done" else "Next"
	self.SkipButton.Visible = step < 8
	self.NextButton.Size = if step < 8 then UDim2.new(0.4, -4, 1, 0) else UDim2.new(1, 0, 1, 0)

	-- Resaltados: solo se rehacen cuando cambia lo que se marca
	local key = tostring(step) .. "|" .. table.concat(marks, ",") .. "|" .. (world and world:GetFullName() or "")
	if self.Marked ~= key then
		self:ClearHighlights()
		self.Marked = key
		for _, name in ipairs(marks) do
			local getter = target and target[name]
			if getter then
				self:PulseGui(getter())
			end
		end
		if world then
			self:HighlightWorld(world)
		end
	end

	-- Aviso dentro del cuaderno mientras esta abierto el paso de comparar
	local book = self.Deps.Book
	local bookOpen = state.BookHolder == self.Deps.myId
	if book then
		if step == 3 and bookOpen then
			if customer and self.SelectedFor ~= customer.Name then
				self.SelectedFor = customer.Name
				pcall(function()
					book:SelectByName(customer.Name)
				end)
			end
			book:SetCoach("Compare every detail with the neighbor at the window.", function()
				self:Advance()
			end)
			self.CoachOn = true
		elseif self.CoachOn then
			book:SetCoach(nil)
			self.CoachOn = false
		end
	end
end

function Tutorial:Advance()
	if self.Finished then
		return
	end
	if self.Step >= 8 then
		self:Finish(true)
		return
	end
	self.Step += 1
	self.StepAt = os.clock()
	self.Marked = nil
	if self.State then
		self:Render(self.State)
	end
end

-- Acciones que el estado no muestra: "Decision" (Sell o Shutter) y "Reported"
function Tutorial:Event(name)
	if self.Finished then
		return
	end
	if name == "Decision" and self.Step >= 2 and self.Step <= 5 then
		self.Step = 5
		self:Advance()
	elseif name == "Reported" and self.Step == 6 then
		self:Advance()
	end
end

function Tutorial:Finish(completed)
	if self.Finished then
		return
	end
	self.Finished = true
	self:ClearHighlights()
	if self.Deps.Book then
		self.Deps.Book:SetCoach(nil)
	end
	self.Panel.Visible = false
	if self.Deps.OnFinish then
		self.Deps.OnFinish(completed)
	end
end

-- Se llama con cada estado del servidor
function Tutorial:Update(state)
	if self.Finished then
		return
	end
	self.State = state
	local myId = self.Deps.myId
	local night = state.Night or 0
	local caught = state.Caught and state.Caught[myId]

	-- Pasada la noche 1 ya no tiene sentido
	if night >= 2 and state.Phase == "Night" then
		self:Finish(true)
		return
	end
	local active = state.Phase == "Night" and night == 1 and not caught
	if not active then
		self.Panel.Visible = false
		self:ClearHighlights()
		if self.Deps.Book and self.CoachOn then
			self.Deps.Book:SetCoach(nil)
			self.CoachOn = false
		end
		return
	end
	if self.Step == 0 then
		self.Step = 1
		self.StepAt = os.clock()
	end
	-- Con el cuaderno abierto el aviso va dentro del cuaderno (Book:SetCoach)
	self.Panel.Visible = state.BookHolder ~= myId

	local customer = state.Customer
	if customer then
		self.SeenCustomer = true
	end
	local bookOpen = state.BookHolder == myId

	-- Avance automatico segun lo que hace el jugador
	local step = self.Step
	if step == 1 and customer then
		self:Advance()
	elseif step == 2 and bookOpen then
		self:Advance()
	elseif step == 4 and customer and (iHold(state, myId, state.Order) or (state.Order ~= nil and not self:NextProduct(state))) then
		self:Advance()
	elseif step >= 2 and step <= 5 and self.SeenCustomer and not customer then
		-- El vecino ya se fue: se sigue con lo que no depende de el
		self.Step = 5
		self:Advance()
	elseif step == 7 and state.Light and state.Light[myId] and os.clock() - (self.StepAt or 0) > 0.5 then
		self:Advance()
	end
	if self.Step == 8 and not self.DoneTimer then
		self.DoneTimer = true
		task.delay(6, function()
			if not self.Finished then
				self:Finish(true)
			end
		end)
	end
	self:Render(state)
end

return Tutorial
