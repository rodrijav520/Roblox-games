-- Tutorial (ModuleScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > UI > Tutorial
-- Tutorial guiado de la noche 1, se puede saltar. Cada paso avanza cuando el jugador hace la accion (se lee del estado
-- del servidor y de los botones) o con el boton OK. Resalta botones (borde que parpadea) y el producto (Highlight 3D).
-- La primera anomalia tiene su propia leccion (seguir la flecha, ir, tocar Reportar y tocar el objeto). Sale cuando aparece
-- de verdad, en cualquier paso sin vecino en la ventanilla; si los pasos se acaban antes, el tutorial la espera callado.
-- Cada jugador tiene el suyo; la marca TutorialDone se guarda para no repetirlo.
-- No tiene panel propio: cada paso sale por el hueco unico de mensajes (UI/Notice) con dos botones: OK (seguir) y X (saltar).

local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Common = require(script.Parent:WaitForChild("Common"))
local make = Common.make

local Tutorial = {}
Tutorial.__index = Tutorial

local GOLD = Color3.fromRGB(255, 214, 90)

local STEP_COUNT = 7
local WAITING = 9        -- paso callado: ya no hay mas que ensenar, salvo la primera anomalia
local LESSON_NEAR = 12   -- studs: desde aqui se pide reportar en vez de seguir la flecha
local REPORT_WAIT = 4    -- segundos que tarda como mucho en saberse si el reporte acerto
local PRAISE_TIME = 5

-- deps: {Notice, Config, myId, Book, Targets = {Book, Report, Light, Sell, Shutter: function() -> GuiObject}, OnFinish = function(completed)}
function Tutorial.new(deps)
	local self = setmetatable({}, Tutorial)
	self.Deps = deps
	self.Step = 0
	self.Finished = false
	self.SeenCustomer = false
	self.Pulses = {}
	self.Highlights = {}
	self.State = nil
	self.LessonDone = false  -- ya reporto bien una anomalia
	self.NextAction = {Text = "OK", OnClick = function()
		self:Advance()
	end}
	self.DoneAction = {Text = "OK", OnClick = function()
		self:Advance()
	end}
	self.SkipAction = {Text = "X", OnClick = function()
		self:Finish(false)
	end}
	return self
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

-- Studs hasta la anomalia que AnomalyHints esta guiando, o nil
local function guideDistance()
	return tonumber(Players.LocalPlayer:GetAttribute("AnomalyGuide"))
end

local function activeAnomalies()
	local folder = ReplicatedStorage:FindFirstChild("AnomalyHints")
	return if folder then #folder:GetChildren() else 0
end

-- Texto y resaltados del paso actual. Las frases son cortas: caben en dos lineas en un celular.
function Tutorial:Render(state)
	local step = self.Step
	local target = self.Deps.Targets
	local config = self.Deps.Config
	local customer = state.Customer
	local text, marks, world = "", {}, nil
	local bag = config.MonsterName("MrBag")
	local dist = guideDistance()
	local lesson = not self.LessonDone and dist ~= nil and (step >= 6 or not customer)
	local praise = self.PraiseUntil ~= nil and os.clock() < self.PraiseUntil

	if praise then
		text = "Got it! Report every change you spot."
	elseif lesson and dist > LESSON_NEAR then
		text = "Something changed! Follow the blue arrow."
	elseif lesson then
		text = Common.Pick("There it is. Press R, then click it.", "There it is. Tap REPORT, then tap it.")
		marks = {"Report"}
	elseif step == 1 then
		text = "Wait by the window. A neighbor is coming."
	elseif step == 2 then
		text = Common.Pick("Press Q to open the tab book.", "Tap BOOK to open the tab book.")
		marks = {"Book"}
	elseif step == 3 then
		text = string.format("Find %s in the book and compare.", customer and customer.Name or "the neighbor")
	elseif step >= 3 and step <= 5 and not customer then
		text = "Wait by the window. A neighbor is coming."
	elseif step == 4 then
		local loc = customer and customer.Location
		local part, id = self:NextProduct(state)
		if loc then
			-- El de abajo de una pila se agarra con otra tecla
			local key = if id and config.IsLowerProduct(id) then config.Grab.LowerKey.Name else "E"
			text = Common.Pick(
				string.format("Get their order (%s). Press %s.", tostring(loc), key),
				string.format("Get their order (%s). Tap it.", tostring(loc)))
		else
			text = "We don't sell that. A bad sign."
		end
		world = part
	elseif step == 5 then
		text = "All matches? Sell. Anything off? Close the shutter."
		marks = {"Sell", "Shutter"}
	elseif step == 6 then
		text = "Things in here change on their own. A blue arrow will show you."
	elseif step == 7 then
		local secs = config.Flashlight and config.Flashlight.Battery or 14
		text = Common.Pick(
			string.format("Press F: your light pushes %s back. %ds a night.", bag, secs),
			string.format("Tap LIGHT: it pushes %s back. %ds a night.", bag, secs))
		marks = {"Light"}
	elseif step == 8 then
		text = "That's all. Good luck out there!"
	end

	-- Con el cuaderno abierto el aviso va dentro del cuaderno (Book:SetCoach)
	local bookOpen = state.BookOpen ~= nil and state.BookOpen[self.Deps.myId] == true
	if self.Active and not bookOpen and text ~= "" then
		local actions = if step <= 5 and not customer then {self.SkipAction} elseif step < 8 then {self.NextAction, self.SkipAction} else {self.DoneAction}
		if praise then
			actions = nil
		elseif lesson then
			actions = {self.SkipAction} -- se pasa haciendolo, no con OK
		end
		self.Deps.Notice:Set("Tutorial", {
			Priority = "goal",
			Rank = 30,
			Text = text,
			Chip = string.format("%d/%d", if lesson or praise then 6 else math.min(step, STEP_COUNT), STEP_COUNT),
			Actions = actions,
		})
	else
		self.Deps.Notice:Set("Tutorial", nil)
	end

	-- Resaltados: solo se rehacen cuando cambia lo que se marca
	local key = (if lesson then "lesson" else tostring(step)) .. "|" .. table.concat(marks, ",") .. "|" .. (world and world:GetFullName() or "")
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
		if self.LessonDone then
			self:Finish(true)
			return
		end
		self.Step = WAITING
	else
		self.Step += 1
		if self.Step == 6 and self.LessonDone then
			self.Step = 7
		end
	end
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
	elseif name == "Reported" and not self.LessonDone then
		-- El servidor quita la anomalia si el reporte acerto: Update compara cuantas quedan
		self.ReportedAt = os.clock()
		self.CountBefore = activeAnomalies()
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
	self.Deps.Notice:Set("Tutorial", nil)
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
	self.Active = active
	if not active then
		self.Deps.Notice:Set("Tutorial", nil)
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
	local customer = state.Customer
	if customer then
		self.SeenCustomer = true
	end
	local bookOpen = state.BookOpen ~= nil and state.BookOpen[myId] == true

	-- Primera anomalia reportada: se felicita y la leccion no vuelve a salir
	if self.ReportedAt then
		if state.Chase or os.clock() - self.ReportedAt > REPORT_WAIT then
			self.ReportedAt = nil
		elseif activeAnomalies() < self.CountBefore then
			self.ReportedAt = nil
			self.LessonDone = true
			self.PraiseUntil = os.clock() + PRAISE_TIME
			if self.Step == 6 then
				self:Advance()
			end
		end
	end
	if self.Step == WAITING and self.LessonDone and os.clock() >= self.PraiseUntil then
		self:Finish(true)
		return
	end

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
			if not self.Finished and self.Step == 8 then
				self:Advance() -- cierra, o espera callado si falta la primera anomalia
			end
		end)
	end
	self:Render(state)
end

return Tutorial
