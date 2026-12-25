-- StoreService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > StoreService
-- Maneja la tienda: productos, cortina, luz, puertas de los cuartos, Canelo, la nota y el reloj.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))

local StoreService = {}

local store = workspace:WaitForChild("Store")
local shutter = store:WaitForChild("Shutter")
local lamp = store:WaitForChild("Lamp")
local markers = store:WaitForChild("Markers")
local rooms = store:WaitForChild("Rooms")
local shopZone = store:WaitForChild("Zones"):WaitForChild("Shop")

-- La cortina se arma cerrada en el mapa; aqui se calcula como queda enrollada arriba (todo sale de su tamano)
local ROLLED_HEIGHT = 0.35
local shutterDownCF = shutter.CFrame
local shutterDownSize = shutter.Size
local shutterUpSize = Vector3.new(shutterDownSize.X, math.min(ROLLED_HEIGHT, shutterDownSize.Y), shutterDownSize.Z)
local shutterUpCF = shutterDownCF * CFrame.new(0, (shutterDownSize.Y - shutterUpSize.Y) / 2, 0)
local shutterIsDown = false
shutter.Size = shutterUpSize
shutter.CFrame = shutterUpCF

local held = {} -- [player] = {productId, ...} (hasta Config.MaxHeld, el mas viejo primero)

---------------------------------------------------------------------
-- Productos
---------------------------------------------------------------------
-- onGrab(player, product, dropped): dropped es el producto que solto por llevar las manos llenas (o nil)
-- canGrab(player): opcional, devuelve false si ese jugador no puede agarrar ahora (espectador, fuera de la partida)
-- limitOf(player): opcional, cuantos puede llevar (mejora Deep Pockets); si no, Config.MaxHeld
-- hooks: {Allow(player, clave, segundos) -> bool, Repeat(player, product)} (limite de frecuencia y "ya lo llevas")
-- El aviso de "Grab" y el toque directo (StoreService.Grab) pasan por la misma comprobacion.
local grabbers = {} -- [productId] = function(player)

function StoreService.SetupProducts(onGrab, canGrab, limitOf, hooks)
	local folder = store:WaitForChild("Products")
	local rules = Config.Grab
	for _, product in ipairs(Config.Products) do
		local part = folder:FindFirstChild(product.Id)
		if part then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Grab"
			prompt.ObjectText = product.Name
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = rules.Distance
			prompt.RequiresLineOfSight = false
			-- Apilados: el de abajo usa otra tecla y se corre hacia abajo, para que se vean los dos
			if Config.IsLowerProduct(product.Id) then
				prompt.KeyboardKeyCode = rules.LowerKey
				prompt.GamepadKeyCode = rules.LowerPad
				prompt.UIOffset = Vector2.new(0, -rules.Offset)
			elseif rules.Under[product.Id] then
				prompt.UIOffset = Vector2.new(0, rules.Offset)
			end
			prompt.Parent = part

			local function grab(player)
				if canGrab and not canGrab(player) then
					return
				end
				-- Apagado = el producto no esta (anomalia MissingProduct)
				if not prompt.Enabled then
					return
				end
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if not root or (root.Position - part.Position).Magnitude > rules.Distance + rules.Slack then
					return
				end
				if hooks and hooks.Allow and not hooks.Allow(player, "Grab", rules.Cooldown) then
					return
				end
				local list = held[player]
				if not list then
					list = {}
					held[player] = list
				end
				if table.find(list, product.Id) then
					if hooks and hooks.Repeat then
						hooks.Repeat(player, product)
					end
					return
				end
				local dropped = nil
				if #list >= (if limitOf then limitOf(player) else Config.MaxHeld) then
					dropped = table.remove(list, 1)
				end
				table.insert(list, product.Id)
				if onGrab then
					onGrab(player, product, if dropped then Config.GetProduct(dropped) else nil)
				end
			end
			grabbers[product.Id] = grab
			prompt.Triggered:Connect(grab)
		else
			warn("Missing product part: " .. product.Id)
		end
	end
end

-- Agarre pedido por el cliente al tocar el producto (remoto GrabProduct). id no es de fiar.
function StoreService.Grab(player, id)
	local grab = type(id) == "string" and grabbers[id]
	if grab then
		grab(player)
	end
end

-- Lista de ids que lleva el jugador (copia; vacia si no lleva nada)
function StoreService.GetHeldList(player)
	return table.clone(held[player] or {})
end

-- Compatibilidad: el primer producto que lleva
function StoreService.GetHeld(player)
	local list = held[player]
	return list and list[1] or nil
end

-- Suelta un producto (por id); sin id, suelta todo lo que lleva
function StoreService.RemoveHeld(player, productId)
	local list = held[player]
	if not list then
		return
	end
	if productId == nil then
		held[player] = nil
		return
	end
	local idx = table.find(list, productId)
	if idx then
		table.remove(list, idx)
	end
	if #list == 0 then
		held[player] = nil
	end
end

function StoreService.ClearHeld(player)
	held[player] = nil
end

function StoreService.ClearAllHeld()
	held = {}
end

---------------------------------------------------------------------
-- Cortina, luz y sustos
---------------------------------------------------------------------
function StoreService.ShutterDown()
	if shutterIsDown then
		return
	end
	shutterIsDown = true
	Sounds.Play("ShutterDown", shutter)
	TweenService:Create(shutter, TweenInfo.new(0.6, Enum.EasingStyle.Quad), {CFrame = shutterDownCF, Size = shutterDownSize}):Play()
end

function StoreService.ShutterUp()
	if not shutterIsDown then
		return
	end
	shutterIsDown = false
	Sounds.Play("ShutterDown", shutter, {PlaybackSpeed = 0.8, Volume = 0.4})
	TweenService:Create(shutter, TweenInfo.new(1.2, Enum.EasingStyle.Quad), {CFrame = shutterUpCF, Size = shutterUpSize}):Play()
end

local function lampLight()
	return lamp:FindFirstChildOfClass("PointLight")
end

-- Brillo normal de cada luz de la tienda. Se anota al arrancar, antes de que nadie atenue nada: asi quien
-- restaura (SetDim, apagones, The Smiler) nunca toma por normal un brillo ya atenuado.
local baseBrightness = {}
function StoreService.BaseBrightness(light)
	local b = baseBrightness[light]
	if b == nil then
		b = light.Brightness
		baseBrightness[light] = b
	end
	return b
end

local lampBaseColor = lamp.Color
for _, root in ipairs({lamp, store:FindFirstChild("Lights")}) do
	for _, inst in ipairs(root:GetDescendants()) do
		if inst:IsA("Light") then
			StoreService.BaseBrightness(inst)
		end
	end
end

-- Todas las luces de adentro: la lampara principal y las que esten en Store.Lights
local lightCache, lightCacheTime = nil, 0
local function storeLights()
	if lightCache and os.clock() - lightCacheTime < 2 then
		return lightCache
	end
	local old = {}
	for _, e in ipairs(lightCache or {}) do
		old[e.Light] = e
	end
	local list = {}
	local function addLight(light, part)
		local e = old[light] or {
			Light = light,
			Part = part,
			Neon = part ~= nil and part.Material == Enum.Material.Neon,
			Brightness = StoreService.BaseBrightness(light),
			On = true,
		}
		table.insert(list, e)
	end
	local main = lampLight()
	if main then
		addLight(main, lamp)
	end
	local folder = store:FindFirstChild("Lights")
	if folder then
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("Light") then
				local holder = d.Parent
				if holder and holder:IsA("Attachment") then
					holder = holder.Parent
				end
				addLight(d, if holder and holder:IsA("BasePart") then holder else nil)
			end
		end
	end
	lightCache, lightCacheTime = list, os.clock()
	return list
end

local function setOn(e, on)
	e.On = on
	e.Light.Enabled = on
	if e.Part and e.Neon then
		e.Part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

local nightLevel = 1 -- la tienda ya no esta siempre a plena luz: baja con la hora y con la noche (Config.Light)
local lightsOut = false
local dimmed = false -- penumbra porque hay un monstruo adentro (SetDim)
local softDim = false
local haunted = {} -- [entry] = true mientras un monstruo esta cerca
local lightsOutToken = 0

function StoreService.IsLightsOut()
	return lightsOut == true
end

function StoreService.Flicker(times)
	local lights = storeLights()
	if #lights == 0 then
		return
	end
	Sounds.Play("LightZap", lamp)
	task.spawn(function()
		for _ = 1, times or 6 do
			if lightsOut then
				return
			end
			for _, e in ipairs(lights) do
				if not haunted[e] then
					setOn(e, false)
				end
			end
			task.wait(0.08 + math.random() * 0.12)
			if lightsOut then
				return
			end
			for _, e in ipairs(lights) do
				if not haunted[e] then
					setOn(e, true)
				end
			end
			task.wait(0.05 + math.random() * 0.15)
		end
	end)
end

function StoreService.LightsOut(seconds)
	local lights = storeLights()
	lightsOut = true
	-- Si se pide otra vez mientras sigue apagado, solo la ultima llamada vuelve a prender
	lightsOutToken += 1
	local myToken = lightsOutToken
	Sounds.Play("LightZap", lamp, {PlaybackSpeed = 0.7})
	for _, e in ipairs(lights) do
		setOn(e, false)
	end
	task.delay(seconds, function()
		if myToken ~= lightsOutToken then
			return
		end
		lightsOut = false
		for _, e in ipairs(storeLights()) do
			if not haunted[e] then
				setOn(e, true)
			end
		end
	end)
end

-- Rayo y apagon corto que vuelve solo (con parpadeo). El cliente ve la luz por las ventanas y oye el trueno
-- al cambiar el atributo "Lightning" del workspace (AtmosphereController). Con un monstruo adentro o con la luz
-- ya apagada solo cae el rayo: no se le suma oscuridad a nadie. Devuelve true si apago las luces.
local strikes = 0
function StoreService.Blackout(seconds)
	strikes += 1
	workspace:SetAttribute("Lightning", strikes)
	if (dimmed and not softDim) or lightsOut then
		return false
	end
	local duration = math.clamp(tonumber(seconds) or 3.5, 2, 6)
	lightsOut = true
	-- Si despues llega otro apagon (LightsOut), ese manda y este se olvida
	lightsOutToken += 1
	local token = lightsOutToken

	local function switch(on)
		for _, e in ipairs(storeLights()) do
			if not (on and haunted[e]) then
				setOn(e, on)
			end
		end
	end

	task.spawn(function()
		task.wait(0.35) -- primero el rayo, luego se va la luz
		if token ~= lightsOutToken then
			return
		end
		Sounds.Play("LightZap", lamp, {PlaybackSpeed = 0.7})
		switch(false)
		task.wait(duration)
		-- Vuelve titilando
		for _, step in ipairs({{true, 0.09}, {false, 0.14}, {true, 0.06}, {false, 0.22}}) do
			if token ~= lightsOutToken then
				return
			end
			switch(step[1])
			task.wait(step[2])
		end
		if token ~= lightsOutToken then
			return
		end
		lightsOut = false
		switch(true)
	end)
	return true
end

-- Toque de la lampara mas cercana a pos (2 o 3 parpadeos cortos): pista sutil de que ahi cambio algo
local tapRandom = Random.new()
function StoreService.LampTap(pos)
	if lightsOut then
		return
	end
	local best, bestDist = nil, math.huge
	for _, e in ipairs(storeLights()) do
		local part = e.Part
		-- Solo lamparas que se ven (no los resplandores invisibles, el letrero de salida ni las tiras del refri)
		if part and e.On and not haunted[e] and part.Transparency < 0.5 and part.Name ~= "ExitSign" and string.sub(part.Name, 1, 6) ~= "Fridge" then
			local dist = (part.Position - pos).Magnitude
			if dist < bestDist then
				best, bestDist = e, dist
			end
		end
	end
	if not best then
		return
	end
	task.spawn(function()
		for _ = 1, tapRandom:NextInteger(2, 3) do
			-- Si entretanto hay apagon o monstruo, ellos quedan a cargo de esta luz
			if lightsOut or haunted[best] then
				return
			end
			setOn(best, false)
			task.wait(0.06)
			if lightsOut or haunted[best] then
				return
			end
			setOn(best, true)
			task.wait(0.11)
		end
	end)
end

-- El zumbido de la tienda se corta medio segundo (lo hace cada cliente al cambiar el atributo "HumCut")
local humCuts = 0
function StoreService.CutHum()
	humCuts += 1
	workspace:SetAttribute("HumCut", humCuts)
end

-- Mientras hay un monstruo adentro la tienda queda en penumbra (asi se nota la linterna)
-- soft = penumbra de una regla de la noche: no cuenta como "hay un monstruo" para Blackout
local function applyBrightness()
	local k = nightLevel * (if dimmed then Config.Light.Chase else 1)
	for _, e in ipairs(storeLights()) do
		e.Light.Brightness = e.Brightness * k
	end
end

-- Nivel general de luz de la tienda (1 = como se diseno). Lo mueve GameManager con la hora.
function StoreService.SetNightLevel(level)
	level = math.clamp(tonumber(level) or 1, 0.05, 1)
	if math.abs(level - nightLevel) > 0.004 then
		nightLevel = level
		applyBrightness()
	end
end

-- Bajon de corriente: la luz se hunde despacio, tiembla y vuelve. Devuelve false si no era momento.
local browning = false
function StoreService.Brownout(seconds)
	if lightsOut or dimmed or browning then
		return false
	end
	browning = true
	Sounds.Play("LightZap", lamp, {PlaybackSpeed = 0.45, Volume = 0.6})
	task.spawn(function()
		local list = storeLights()
		local function level(k)
			for _, e in ipairs(list) do
				e.Light.Brightness = e.Brightness * nightLevel * k
			end
		end
		for i = 1, 10 do
			level(1 - i / 10 * 0.82)
			task.wait(0.06)
			if lightsOut or dimmed then
				break
			end
		end
		local untilTime = os.clock() + (seconds or 2.5)
		while os.clock() < untilTime and not lightsOut and not dimmed do
			level(0.12 + math.random() * 0.12)
			task.wait(0.05 + math.random() * 0.12)
		end
		browning = false
		applyBrightness()
	end)
	return true
end

-- Las luces se van apagando una por una hacia un punto (algo camina por la tienda) y vuelven de golpe
function StoreService.LightsWalk(target, seconds)
	if lightsOut or dimmed then
		return false
	end
	local list = {}
	for _, e in ipairs(storeLights()) do
		if e.Part and e.On and e.Part.Transparency < 0.9 then
			table.insert(list, {E = e, D = (Vector3.new(e.Part.Position.X, 0, e.Part.Position.Z) - Vector3.new(target.X, 0, target.Z)).Magnitude})
		end
	end
	if #list == 0 then
		return false
	end
	table.sort(list, function(a, b)
		return a.D > b.D
	end)
	task.spawn(function()
		local step = (seconds or 3) / #list
		for _, item in ipairs(list) do
			if lightsOut or dimmed then
				break
			end
			setOn(item.E, false)
			Sounds.Play("LightZap", item.E.Part, {Volume = 0.35, PlaybackSpeed = 0.7})
			task.wait(step)
		end
		task.wait(0.9)
		if not lightsOut then
			for _, item in ipairs(list) do
				if not haunted[item.E] then
					setOn(item.E, true)
				end
			end
		end
	end)
	return true
end

function StoreService.SetDim(on, soft)
	dimmed = on == true
	softDim = on == true and soft == true
	applyBrightness()
	lamp.Color = if on then Color3.fromRGB(120, 115, 100) else lampBaseColor
end

-- Las luces cerca de The Hollow Man parpadean o se mueren; al alejarse vuelven. pos = nil restaura todo.
function StoreService.HauntLights(pos, radius)
	radius = radius or 12
	for _, e in ipairs(storeLights()) do
		local near = false
		local closeness = 0
		if pos and e.Part then
			local d = Vector3.new(e.Part.Position.X - pos.X, 0, e.Part.Position.Z - pos.Z).Magnitude
			near = d < radius
			closeness = 1 - d / radius
		end
		if near then
			haunted[e] = true
			-- Mas cerca = mas tiempo apagada
			if math.random() < 0.12 then
				local on = math.random() > 0.35 + closeness * 0.55
				if on ~= e.On and not (on and lightsOut) then
					setOn(e, on)
					if not on and math.random() < 0.3 then
						Sounds.Play("LightZap", e.Part, {Volume = 0.3})
					end
				end
			end
		elseif haunted[e] then
			haunted[e] = nil
			if not lightsOut then
				setOn(e, true)
			end
		end
	end
end

-- Alguien golpea la reja: la cortina tiembla. volume: volumen del golpe (por defecto el normal; los sustos suaves usan menos)
function StoreService.Knock(times, volume)
	Sounds.Play("MetalKnock", shutter, if volume then {Volume = volume} else nil)
	task.spawn(function()
		local base = if shutterIsDown then shutterDownCF else shutterUpCF
		local shake = if volume and volume < 0.6 then 0.06 else 0.15
		for _ = 1, times or 4 do
			shutter.CFrame = base * CFrame.new(0, 0, -shake)
			task.wait(0.07)
			shutter.CFrame = base
			task.wait(0.35)
		end
	end)
end

---------------------------------------------------------------------
-- Cuartos con puerta (bodega y cuarto frio)
---------------------------------------------------------------------
local doorInfo = {} -- [roomName] = {Door, Closed, Opened}

local function setDoor(name, open)
	local info = doorInfo[name]
	if not info then
		return
	end
	if info.Door:GetAttribute("Open") ~= open and info.Ready then
		Sounds.Play(if open then "DoorOpen" else "DoorClose", info.Door)
	end
	info.Door:SetAttribute("ClosedCF", info.Closed) -- el cliente la sacude desde aqui durante un asedio
	info.Door:SetAttribute("Open", open)
	-- Abierta no choca con nadie; cerrada cierra el paso
	info.Door.CanCollide = not open
	TweenService:Create(info.Door, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {CFrame = if open then info.Opened else info.Closed}):Play()
	info.Prompt.ActionText = if open then "Close" else "Open"
end

function StoreService.SetupDoors()
	for _, room in ipairs(rooms:GetChildren()) do
		local d = room:FindFirstChild("Door")
		if d then
			local closed = d.CFrame
			local half = d.Size.Z / 2
			-- Gira desde la orilla del frente, hacia adentro del cuarto
			-- Gira 90 grados hacia adentro del cuarto (la bisagra esta en la esquina de la pared del cuarto) y queda pegada
			-- a esa pared, sin estorbar el paso. Hacia -X en la bodega (izquierda) y hacia +X en el cuarto frio (derecha).
			local inward = if room.Zone.Position.X < d.Position.X then -1 else 1
			local opened = closed * CFrame.new(0, 0, -half) * CFrame.Angles(0, math.rad(90) * inward, 0) * CFrame.new(0, 0, half)
			local prompt = Instance.new("ProximityPrompt")
			prompt.ObjectText = if room.Name == "Bodega" then "Storeroom" else "Cooler"
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 7
			prompt.RequiresLineOfSight = false
			prompt.Parent = d
			doorInfo[room.Name] = {Door = d, Closed = closed, Opened = opened, Prompt = prompt}
			prompt.Triggered:Connect(function(player)
				-- Sitiada: solo se aguanta. Recien reventada: no cierra. Un espectador no toca puertas.
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				if d:GetAttribute("Siege") or d:GetAttribute("Broken") or not root or root.Anchored then
					return
				end
				setDoor(room.Name, not d:GetAttribute("Open"))
			end)
			setDoor(room.Name, true)
			doorInfo[room.Name].Ready = true
		end
	end
end

function StoreService.OpenAllDoors()
	for name in pairs(doorInfo) do
		setDoor(name, true)
	end
end

-- Abre o cierra la puerta de un cuarto ("Bodega" | "Cooler") como si la hubiera movido alguien
function StoreService.SetDoor(roomName, open)
	setDoor(roomName, open == true)
end

-- La revientan desde afuera: se abre de golpe y por unos segundos no se puede volver a cerrar
function StoreService.BreakDoor(roomName, seconds)
	local info = doorInfo[roomName]
	if not info then
		return
	end
	Sounds.Play("DoorBurst", info.Door, {Volume = 1})
	info.Door:SetAttribute("Broken", true)
	setDoor(roomName, true)
	info.Prompt.ActionText = "Jammed"
	task.delay(seconds or 6, function()
		info.Door:SetAttribute("Broken", nil)
		info.Prompt.ActionText = if info.Door:GetAttribute("Open") then "Close" else "Open"
	end)
end

function StoreService.DoorPart(roomName)
	local info = doorInfo[roomName]
	return info and info.Door
end

function StoreService.ShopCenter()
	return shopZone.Position
end

function StoreService.IsDoorOpen(roomName)
	local info = doorInfo[roomName]
	return info ~= nil and info.Door:GetAttribute("Open") == true
end

---------------------------------------------------------------------
-- Puerta de atras (da al patio, Store.Yard). Va aparte de los cuartos a proposito: OpenAllDoors (que tambien usan los
-- monstruos al salir) no la toca. MonsterNav.openDoor/slamShut giran esta misma pieza: se coordinan con
-- StoreService.YardDoorPart() y su atributo "Open". Sin Store.Yard (mapa viejo) la puerta se queda como estaba.
---------------------------------------------------------------------
local yardDoor = nil -- {Door, Closed, Opened, Prompt}

-- Punto del umbral (centro del hueco, no de la hoja, que se mueve al abrir)
function StoreService.YardDoorPoint()
	local entries = store:FindFirstChild("Entries")
	local back = entries and entries:FindFirstChild("BackDoor")
	local sill = back and back:FindFirstChild("Threshold", true)
	return sill and sill.Position
end

function StoreService.YardDoorPart()
	local entries = store:FindFirstChild("Entries")
	local back = entries and entries:FindFirstChild("BackDoor")
	return back and back:FindFirstChild("Door")
end

function StoreService.IsYardDoorOpen()
	return yardDoor ~= nil and yardDoor.Door:GetAttribute("Open") == true
end

function StoreService.SetYardDoor(open)
	local info = yardDoor
	if not info then
		return
	end
	open = open == true
	local was = info.Door:GetAttribute("Open")
	if was ~= nil and was ~= open then
		Sounds.Play(if open then "DoorOpen" else "DoorClose", info.Door)
	end
	info.Door:SetAttribute("Open", open)
	info.Door.CanCollide = not open
	TweenService:Create(info.Door, TweenInfo.new(0.45, Enum.EasingStyle.Quad), {CFrame = if open then info.Opened else info.Closed}):Play()
	info.Prompt.ActionText = if open then "Close" else "Open"
end

-- canUse(player): opcional, igual que canGrab en SetupProducts
function StoreService.SetupYardDoor(canUse)
	local d = StoreService.YardDoorPart()
	if yardDoor then
		return
	end
	if not d or not store:FindFirstChild("Yard") then
		warn("StoreService: no hay patio (Store.Yard) o puerta de atras; volver a correr map/BuildMap.lua")
		return
	end
	-- La barrera invisible del mapa viejo no dejaria pasar
	local barrier = d.Parent:FindFirstChild("Barrier")
	if barrier then
		barrier.CanCollide = false
	end
	-- 100 grados sobre la orilla -Z local, hacia el lado que queda afuera (z mayor)
	local closed = d.CFrame
	local half = d.Size.Z / 2
	local opened = closed
	for _, sign in ipairs({1, -1}) do
		local cf = closed * CFrame.new(0, 0, -half) * CFrame.Angles(0, math.rad(100) * sign, 0) * CFrame.new(0, 0, half)
		if cf.Position.Z > opened.Position.Z then
			opened = cf
		end
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "YardDoorPrompt"
	prompt.ObjectText = "Back door"
	prompt.ActionText = "Open"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = d
	yardDoor = {Door = d, Closed = closed, Opened = opened, Prompt = prompt}
	prompt.Triggered:Connect(function(player)
		if canUse and not canUse(player) then
			return
		end
		StoreService.SetYardDoor(not StoreService.IsYardDoorOpen())
	end)
	StoreService.SetYardDoor(false)
end

local function inside(zonePart, pos, margin)
	local p = zonePart.CFrame:PointToObjectSpace(pos)
	local s = zonePart.Size / 2 - Vector3.new(margin, 0, margin)
	return math.abs(p.X) <= s.X and math.abs(p.Z) <= s.Z
end

-- "Shop", "Bodega", "Cooler", "Yard" (patio) o nil (pared, afuera)
function StoreService.RegionOf(pos, margin)
	margin = margin or 0
	if inside(shopZone, pos, margin) then
		return "Shop"
	end
	for _, room in ipairs(rooms:GetChildren()) do
		if inside(room.Zone, pos, margin) then
			return room.Name
		end
		-- La franja entre la puerta y la zona tambien es adentro: pegado a la puerta del cuarto frio lo atrapaban a traves de ella
		local door = room:FindFirstChild("DoorPoint")
		if door then
			local inward = if room.Zone.Position.X < door.Position.X then -1 else 1
			local deep = (pos.X - door.Position.X) * inward
			if deep > 0.2 and deep < 2 and math.abs(pos.Z - door.Position.Z) < 3.6 then
				return room.Name
			end
		end
	end
	local yard = store:FindFirstChild("Yard")
	local yardZone = yard and yard:FindFirstChild("Zone")
	if yardZone and inside(yardZone, pos, margin) then
		return "Yard"
	end
	return nil
end

function StoreService.DoorPoint(roomName)
	local room = rooms:FindFirstChild(roomName)
	return room and room.DoorPoint.Position
end

-- Un jugador esta a salvo si esta en un cuarto con la puerta cerrada (y The Hollow Man no esta adentro)
function StoreService.IsHidden(pos, bagPos)
	local region = StoreService.RegionOf(pos)
	-- El patio nunca esconde a nadie
	if region == nil or region == "Shop" or region == "Yard" then
		return false
	end
	if StoreService.IsDoorOpen(region) then
		return false
	end
	return bagPos == nil or StoreService.RegionOf(bagPos) ~= region
end

function StoreService.Marker(name)
	return markers:FindFirstChild(name)
end

---------------------------------------------------------------------
-- Canelo ladra
---------------------------------------------------------------------
function StoreService.CaneloBark()
	local canelo = workspace:FindFirstChild("Street") and workspace.Street:FindFirstChild("Canelo")
	if not canelo then
		return
	end
	local head = canelo:FindFirstChild("Head") or canelo.PrimaryPart or canelo:FindFirstChildWhichIsA("BasePart", true)
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 110, 0, 40)
	gui.StudsOffset = Vector3.new(0, 2, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = head
	gui.Parent = head
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.Text = "WOOF! WOOF!"
	l.TextColor3 = Color3.fromRGB(255, 235, 180)
	l.TextStrokeTransparency = 0.2
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.Parent = gui
	Sounds.Play("Bark", head)
	task.spawn(function()
		local base = canelo:GetPivot()
		for _ = 1, 6 do
			canelo:PivotTo(base * CFrame.new(0, 0.4, 0))
			task.wait(0.12)
			canelo:PivotTo(base)
			task.wait(0.12)
		end
		task.wait(1.5)
		gui:Destroy()
	end)
end

---------------------------------------------------------------------
-- Recado de Ms. Alice, en la tabla de la pared. Hay que mantener el boton: un toque de paso no lo abre.
---------------------------------------------------------------------
local notePart = store:WaitForChild("Note")
local notePrompt = Instance.new("ProximityPrompt")
notePrompt.ActionText = "Read"
notePrompt.ObjectText = "Note"
notePrompt.HoldDuration = 0.45
notePrompt.MaxActivationDistance = 5
notePrompt.RequiresLineOfSight = false
notePrompt.Enabled = false
notePrompt.Parent = notePart
local noteFace = notePart:FindFirstChildOfClass("SurfaceGui")
local noteIndex = nil

function StoreService.SetupNote(onRead)
	notePrompt.Triggered:Connect(function(player)
		if noteIndex and onRead then
			onRead(player, noteIndex)
		end
	end)
end

function StoreService.ShowNote(index)
	noteIndex = index
	notePart.Transparency = if index then 0 else 1
	if noteFace then
		noteFace.Enabled = index ~= nil
	end
	notePrompt.Enabled = index ~= nil
end

---------------------------------------------------------------------
-- Reloj de pared de agujas
---------------------------------------------------------------------
local clockModel = store:WaitForChild("WallClock")
local clockFace = clockModel:FindFirstChild("Face")
local hourHand = clockModel:FindFirstChild("HourHand")
local minuteHand = clockModel:FindFirstChild("MinuteHand")
local secondHand = clockModel:FindFirstChild("SecondHand")
-- Centro del reloj con el frente (-Z) hacia quien lo mira (el mapa pone la cara 0.07 adelante y girada 90 grados)
local clockCenter = clockFace and (clockFace.CFrame * CFrame.Angles(0, math.rad(-90), 0) * CFrame.new(0, 0, 0.07))

-- Minutos (0 a 719) que marcan ahora las agujas; las anomalias del reloj arrancan desde ahi
local clockMinutes = 600
function StoreService.ClockMinutes()
	return clockMinutes
end

-- text: "H:MM". Con el reloj congelado (anomalia) no se mueve, salvo con force.
function StoreService.SetWallClock(text, force)
	if not force and clockModel:GetAttribute("Frozen") then
		return
	end
	local h, m = string.match(text or "", "(%d+):(%d+)")
	h, m = tonumber(h), tonumber(m)
	if not (h and m and clockCenter and hourHand and minuteHand) then
		return
	end
	clockMinutes = (h % 12) * 60 + m
	-- Girar sobre +Z del centro se ve en sentido del reloj para quien lo mira
	local hourAngle = ((h % 12) + m / 60) / 12 * math.pi * 2
	local minuteAngle = (m / 60) * math.pi * 2
	hourHand.CFrame = clockCenter * CFrame.Angles(0, 0, hourAngle) * CFrame.new(0, hourHand.Size.Y / 2 - 0.04, -0.15)
	minuteHand.CFrame = clockCenter * CFrame.Angles(0, 0, minuteAngle) * CFrame.new(0, minuteHand.Size.Y / 2 - 0.04, -0.17)
end

-- La aguja de los segundos da un paso por segundo (solo adorno; no depende de la hora de la noche)
if secondHand and clockCenter then
	task.spawn(function()
		while secondHand.Parent do
			local angle = (math.floor(os.clock()) % 60) / 60 * math.pi * 2
			secondHand.CFrame = clockCenter * CFrame.Angles(0, 0, angle) * CFrame.new(0, secondHand.Size.Y / 2 - 0.2, -0.19)
			task.wait(1)
		end
	end)
end

return StoreService
