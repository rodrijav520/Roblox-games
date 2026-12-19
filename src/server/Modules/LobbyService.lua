-- LobbyService (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > LobbyService
-- Sala de espera con 4 plataformas: "1 PLAYER" a "4 PLAYERS". Cuando una plataforma junta su cantidad de jugadores
-- (y se quedan parados unos segundos) empieza una partida con ese modo. Si el juego esta publicado, el grupo viaja a
-- un servidor privado; en Studio la partida se juega en este mismo servidor.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local LobbyService = {}

local ORIGIN = Config.Lobby.Origin
local PAD_COLORS = {
	Color3.fromRGB(120, 200, 255),
	Color3.fromRGB(140, 255, 160),
	Color3.fromRGB(255, 210, 110),
	Color3.fromRGB(255, 110, 110),
}

local lobby = nil
local pads = {} -- [mode] = {Part, Label, Sub}

local function part(parent, name, size, cf, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function at(x, y, z)
	return CFrame.new(ORIGIN + Vector3.new(x, y, z))
end

local function sign(parent, name, size, cf, text, textColor, font)
	local p = part(parent, name, size, cf, Color3.fromRGB(12, 12, 14), {Material = Enum.Material.SmoothPlastic})
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Back
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0
	sg.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextColor3 = textColor
	l.Font = font or Enum.Font.Creepster
	l.TextScaled = true
	l.Parent = sg
	return p
end

-- Construye la sala si no existe (se puede llamar varias veces)
function LobbyService.Build()
	if lobby and lobby.Parent then
		return lobby
	end
	local old = workspace:FindFirstChild("Lobby")
	if old then
		old:Destroy()
	end
	lobby = Instance.new("Model")
	lobby.Name = "Lobby"

	local concrete = Color3.fromRGB(78, 74, 70)
	local wall = Color3.fromRGB(92, 90, 88)
	part(lobby, "Floor", Vector3.new(64, 1, 44), at(0, -0.5, 0), concrete, {Material = Enum.Material.Concrete})
	part(lobby, "Ceiling", Vector3.new(64, 1, 44), at(0, 14.5, 0), Color3.fromRGB(20, 20, 22))
	part(lobby, "WallN", Vector3.new(64, 15, 1), at(0, 7, -22.5), wall, {Material = Enum.Material.Concrete})
	part(lobby, "WallS", Vector3.new(64, 15, 1), at(0, 7, 22.5), wall, {Material = Enum.Material.Concrete})
	part(lobby, "WallW", Vector3.new(1, 15, 44), at(-32.5, 7, 0), wall, {Material = Enum.Material.Concrete})
	part(lobby, "WallE", Vector3.new(1, 15, 44), at(32.5, 7, 0), wall, {Material = Enum.Material.Concrete})

	-- Titulo en la pared del fondo
	sign(lobby, "Title", Vector3.new(36, 6, 0.3), at(0, 10, -21.8), "DON'T TRUST THE NEIGHBORS", Color3.fromRGB(200, 30, 30))
	sign(lobby, "Subtitle", Vector3.new(30, 1.6, 0.3), at(0, 6.4, -21.8),
		"Stand on a pad with your group. The night shift starts when the pad is full.", Color3.fromRGB(220, 215, 200), Enum.Font.SpecialElite)

	-- Luz tenue que parpadea y unos focos sobre las plataformas
	for i, bx in ipairs({-18, 0, 18}) do
		local b = part(lobby, "Bulb" .. i, Vector3.new(1, 1, 1), at(bx, 13.6, 4), Color3.fromRGB(255, 220, 170), {Material = Enum.Material.Neon, Shape = Enum.PartType.Ball, CanCollide = false})
		local pl = Instance.new("PointLight")
		pl.Range = 34
		pl.Brightness = 2.6
		pl.Color = Color3.fromRGB(255, 210, 160)
		pl.Shadows = true
		pl.Parent = b
	end

	for mode = 1, 4 do
		local x = -21 + (mode - 1) * 14
		local color = PAD_COLORS[mode]
		local pad = part(lobby, "Pad" .. mode, Vector3.new(9, 0.4, 9), at(x, 0.2, -8), Color3.fromRGB(70, 70, 76), {Material = Enum.Material.DiamondPlate})
		part(lobby, "PadRim" .. mode, Vector3.new(9.6, 0.25, 9.6), at(x, 0.05, -8), color, {Material = Enum.Material.Neon, CanCollide = false})
		local spot = part(lobby, "PadLight" .. mode, Vector3.new(1.4, 0.3, 1.4), at(x, 13.8, -8), color, {Material = Enum.Material.Neon, CanCollide = false})
		local sl = Instance.new("SpotLight")
		sl.Face = Enum.NormalId.Bottom
		sl.Range = 24
		sl.Angle = 45
		sl.Brightness = 4
		sl.Color = color
		sl.Parent = spot

		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.new(0, 260, 0, 110)
		bb.StudsOffset = Vector3.new(0, 6, 0)
		bb.AlwaysOnTop = true
		bb.LightInfluence = 0
		bb.Adornee = pad
		bb.Parent = pad
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 0.6, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBlack
		label.TextColor3 = color
		label.TextStrokeTransparency = 0.3
		label.TextScaled = true
		label.Text = if mode == 1 then "1 PLAYER" else mode .. " PLAYERS"
		label.Parent = bb
		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, 0, 0.4, 0)
		sub.Position = UDim2.new(0, 0, 0.6, 0)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.GothamBold
		sub.TextColor3 = Color3.fromRGB(235, 235, 235)
		sub.TextStrokeTransparency = 0.3
		sub.TextScaled = true
		sub.Text = "0/" .. mode
		sub.Parent = bb
		pads[mode] = {Part = pad, Label = label, Sub = sub}
	end

	lobby.Parent = workspace
	return lobby
end

-- Mientras hay un turno jugandose en este servidor, las plataformas lo avisan
function LobbyService.SetBusy(on)
	for mode = 1, 4 do
		if pads[mode] then
			pads[mode].Sub.Text = if on then "Shift in progress..." else "0/" .. mode
		end
	end
end

-- Donde aparece un jugador en la sala
function LobbyService.SpawnCFrame()
	local x = math.random(-10, 10)
	local z = math.random(6, 14)
	-- Mirando hacia las plataformas y el titulo (pared norte, -Z)
	return at(x, 3, z)
end

local function onPad(mode, player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local pad = pads[mode] and pads[mode].Part
	if not root or not pad then
		return false
	end
	local rel = pad.CFrame:PointToObjectSpace(root.Position)
	return math.abs(rel.X) <= pad.Size.X / 2 and math.abs(rel.Z) <= pad.Size.Z / 2 and rel.Y > -1 and rel.Y < 7
end

local function setPadText(mode, text)
	if pads[mode] then
		pads[mode].Sub.Text = text
	end
end

-- Espera hasta que una plataforma se llena y aguanta la cuenta regresiva. Devuelve el modo y los jugadores.
-- eligible(player) dice quien puede entrar (por ejemplo, los que no estan jugando ya). busy() pausa la sala.
function LobbyService.WaitForMatch(eligible, busy, forcedMode)
	LobbyService.Build()
	local countdown = {} -- [mode] = segundos restantes
	while true do
		if forcedMode and forcedMode() then
			local mode = forcedMode()
			local group = {}
			for _, p in ipairs(Players:GetPlayers()) do
				if eligible(p) and #group < mode then
					table.insert(group, p)
				end
			end
			if #group > 0 then
				return mode, group
			end
		end
		local isBusy = busy and busy()
		for mode = 1, 4 do
			local group = {}
			if not isBusy then
				for _, p in ipairs(Players:GetPlayers()) do
					if eligible(p) and onPad(mode, p) then
						table.insert(group, p)
					end
				end
			end
			if isBusy then
				countdown[mode] = nil
				setPadText(mode, "Store busy...")
			elseif #group >= mode then
				local left = (countdown[mode] or Config.MatchCountdown) - 0.5
				countdown[mode] = left
				setPadText(mode, string.format("Starting in %d", math.max(1, math.ceil(left))))
				if left <= 0 then
					local chosen = {}
					for i = 1, mode do
						chosen[i] = group[i]
					end
					for m = 1, 4 do
						setPadText(m, "0/" .. m)
					end
					return mode, chosen
				end
			else
				countdown[mode] = nil
				setPadText(mode, #group .. "/" .. mode)
			end
		end
		task.wait(0.5)
	end
end

-- Esta partida corre en un servidor privado creado desde la sala?
function LobbyService.IsMatchServer()
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
end

function LobbyService.CanTeleport()
	return game.PlaceId ~= 0 and not RunService:IsStudio()
end

-- Manda al grupo a un servidor privado con el modo elegido. Devuelve true si el viaje empezo.
function LobbyService.TeleportToMatch(group, mode)
	if not LobbyService.CanTeleport() then
		return false
	end
	local ok, err = pcall(function()
		local code = TeleportService:ReserveServer(game.PlaceId)
		TeleportService:TeleportToPrivateServer(game.PlaceId, code, group, nil, {Mode = mode})
	end)
	if not ok then
		warn("No se pudo crear la partida privada, se juega aqui: " .. tostring(err))
	end
	return ok
end

-- En un servidor privado: el modo que traen los jugadores (o la cantidad de jugadores si no viene)
function LobbyService.IncomingMode(timeout)
	local deadline = os.clock() + (timeout or 20)
	while #Players:GetPlayers() == 0 and os.clock() < deadline do
		task.wait(0.5)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local ok, data = pcall(function()
			return p:GetJoinData().TeleportData
		end)
		if ok and type(data) == "table" and tonumber(data.Mode) then
			return math.clamp(math.floor(tonumber(data.Mode)), 1, Config.MaxPlayers)
		end
	end
	return math.clamp(#Players:GetPlayers(), 1, Config.MaxPlayers)
end

-- Al terminar en un servidor privado, todos vuelven a un servidor publico (la sala)
function LobbyService.ReturnToLobby(group)
	if not LobbyService.CanTeleport() then
		return false
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, group)
	end)
	if not ok then
		warn("No se pudo volver a la sala: " .. tostring(err))
	end
	return ok
end

return LobbyService
