-- ModeSelect (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > ModeSelect
-- Voto del modo de juego al llenarse un aro del lobby: dos tarjetas grandes arriba al centro (celular primero: no
-- tapan el joystick, el salto ni los botones de Roblox). El servidor manda por Remotes.ModeVote:
--   {Open=true, Seconds, Count} / {Votes={Quick=n, Endless=n}} / {Open=false, Choice=id o nada}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local SocialService = game:GetService("SocialService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Common = require(script.Parent:WaitForChild("UI"):WaitForChild("Common"))
local ModeVote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ModeVote")

local player = Players.LocalPlayer
local make, label, corner, stroke = Common.make, Common.label, Common.corner, Common.stroke

local ORDER = {"Quick", "Endless"}
local COLORS = {
	Quick = Color3.fromRGB(132, 52, 44),
	Endless = Color3.fromRGB(46, 54, 112),
}
local GOLD = Color3.fromRGB(255, 214, 110)

local gui = make("ScreenGui", {Name = "ModeSelect", ResetOnSpawn = false, DisplayOrder = 20, Enabled = false}, nil)
Common.SafeGui(gui)
local scale = make("UIScale", {Scale = 1}, gui)

local panel = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundColor3 = Common.DARK,
	BackgroundTransparency = 0.08,
	BorderSizePixel = 0,
}, gui)
corner(panel, 12)
stroke(panel, Color3.fromRGB(235, 225, 200), 1, 0.6)

local header = label(panel, {Name = "Header", Font = Common.UI_BOLD, TextColor3 = GOLD, TextWrapped = false})
local timer = label(panel, {Name = "Timer", Font = Common.UI_BOLD, TextXAlignment = Enum.TextXAlignment.Right})
local bar = make("Frame", {BackgroundColor3 = GOLD, BorderSizePixel = 0}, panel)

local cards = {}
for _, id in ipairs(ORDER) do
	local mode = Config.GameModes[id]
	local button = make("TextButton", {Name = id, Text = "", BackgroundColor3 = COLORS[id], AutoButtonColor = true}, panel)
	corner(button, 10)
	local edge = stroke(button, Color3.fromRGB(235, 225, 200), 2, 0.7)
	local function line(name, text, font, color)
		local l = label(button, {Name = name, Text = text, Font = font, TextColor3 = color or Common.WHITE,
			TextXAlignment = Enum.TextXAlignment.Center})
		Common.fit(l, 9, 24)
		return l
	end
	local count = label(button, {Name = "Count", Font = Common.UI_BOLD, TextColor3 = Common.INK, BackgroundColor3 = GOLD,
		BackgroundTransparency = 0, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(22, 22),
		Position = UDim2.new(1, 5, 0, -5), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Visible = false, ZIndex = 3})
	corner(count, 11)
	cards[id] = {
		Button = button,
		Edge = edge,
		Title = line("Title", mode.Name, Enum.Font.GothamBlack),
		Desc = line("Desc", mode.Desc, Common.UI),
		Record = line("Record", "", Common.UI_BOLD, GOLD),
		Pick = line("Pick", Common.Pick("CLICK TO VOTE", "TAP TO VOTE"), Common.UI_BOLD, Color3.fromRGB(225, 225, 235)),
		Count = count,
	}
end

-- Invitar amigos: solo mientras se elige el turno y si Roblox lo permite en esta cuenta
local invite = make("TextButton", {Name = "Invite", Text = "Invite friends", Font = Common.UI_BOLD, TextColor3 = Common.INK, BackgroundColor3 = GOLD,
	AnchorPoint = Vector2.new(0.5, 0), Visible = false}, panel)
corner(invite, 8)
local canInvite = false
task.spawn(function()
	local ok, yes = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
	if not ok then
		warn("[ModeSelect] invitaciones: " .. tostring(yes))
	end
	canInvite = ok and yes == true
end)
invite.Activated:Connect(function()
	local ok, err = pcall(SocialService.PromptGameInvite, SocialService, player)
	if not ok then
		warn("[ModeSelect] invitar: " .. tostring(err))
	end
end)

local open = false
local myChoice = nil
local serial = 0        -- cambia con cada apertura o cierre: cancela los temporizadores viejos
local groupSize = 1

local function layout(Z)
	scale.Scale = Z.Scale
	local compact = Z.Compact
	local width = math.min(if compact then 420 else 560, Z.W - 2 * 96)
	width = math.max(width, 280)
	local headH = if compact then 22 else 30
	local cardH = if compact then 92 else 140
	local pad = 8
	panel.Size = UDim2.fromOffset(width, headH + 6 + cardH + pad * 2)
	panel.Position = UDim2.new(0.5, 0, 0, if compact then 4 else 10)
	header.TextSize = if compact then 15 else 21
	header.Size = UDim2.new(1, -80, 0, headH)
	header.Position = UDim2.fromOffset(40, 4)
	timer.TextSize = header.TextSize
	timer.Size = UDim2.fromOffset(34, headH)
	timer.Position = UDim2.new(1, -44, 0, 4)
	bar.Position = UDim2.fromOffset(pad, headH + 5)
	invite.TextSize = if compact then 13 else 16
	invite.Size = UDim2.fromOffset(if compact then 150 else 190, if compact then 32 else 36)
	invite.Position = UDim2.new(0.5, 0, 1, 6)
	local cardW = (width - pad * 3) / 2
	for i, id in ipairs(ORDER) do
		local c = cards[id]
		c.Button.Size = UDim2.fromOffset(cardW, cardH)
		c.Button.Position = UDim2.fromOffset(pad + (i - 1) * (cardW + pad), headH + 12)
		local rows = {{c.Title, 0.04, 0.28}, {c.Desc, 0.32, 0.27}, {c.Record, 0.59, 0.19}, {c.Pick, 0.79, 0.17}}
		for _, r in ipairs(rows) do
			r[1].Size = UDim2.new(1, -12, r[3], 0)
			r[1].Position = UDim2.new(0, 6, r[2], 0)
		end
	end
end
Common.OnLayout(layout)

local function updateRecord()
	local best = tonumber(player:GetAttribute("BestNights")) or 0
	cards.Endless.Record.Text = if best <= 0 then "No record yet"
		elseif best == 1 then "Your record: 1 night"
		else ("Your record: " .. best .. " nights")
end
player:GetAttributeChangedSignal("BestNights"):Connect(updateRecord)
updateRecord()

local function mark(choice)
	myChoice = choice
	for id, c in pairs(cards) do
		local mine = id == choice
		c.Edge.Color = if mine then GOLD else Color3.fromRGB(235, 225, 200)
		c.Edge.Thickness = if mine then 4 else 2
		c.Edge.Transparency = if mine then 0 else 0.7
		c.Pick.Text = if mine then "YOUR PICK" else Common.Pick("CLICK TO VOTE", "TAP TO VOTE")
		c.Pick.TextColor3 = if mine then GOLD else Color3.fromRGB(225, 225, 235)
	end
end

local function setOpen(on)
	open = on
	gui.Enabled = on
	-- Otros avisos de la interfaz pueden mirar esto para no encimarse
	player:SetAttribute("ModeSelectOpen", on)
	if not on and GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function close()
	serial += 1
	setOpen(false)
end

local function show(seconds, count)
	serial += 1
	local mine = serial
	groupSize = count
	invite.Visible = canInvite and count < Config.MaxPlayers
	mark(nil)
	header.Text = if count > 1 then "VOTE A SHIFT" else "PICK YOUR SHIFT"
	timer.Visible = true
	for _, c in pairs(cards) do
		c.Button.Visible = true
		c.Button.Active = true
		c.Count.Visible = false
	end
	layout(Common.Z)
	setOpen(true)
	Sounds.Play("PageFlip", nil, {Volume = 0.4})
	bar.Size = UDim2.new(1, -16, 0, 3)
	TweenService:Create(bar, TweenInfo.new(seconds, Enum.EasingStyle.Linear), {Size = UDim2.new(0, 0, 0, 3)}):Play()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = cards.Quick.Button
	end
	task.spawn(function()
		local deadline = os.clock() + seconds
		while serial == mine and os.clock() < deadline do
			timer.Text = tostring(math.ceil(deadline - os.clock()))
			task.wait(0.25)
		end
		-- Respaldo: si el cierre del servidor nunca llega, no se queda pegado
		task.wait(5)
		if serial == mine then
			close()
		end
	end)
end

local function showResult(choice)
	serial += 1
	local mine = serial
	if not open then
		layout(Common.Z)
		setOpen(true)
	end
	header.Text = "STARTING!"
	invite.Visible = false
	timer.Visible = false
	bar.Size = UDim2.new(0, 0, 0, 3)
	mark(choice)
	for id, c in pairs(cards) do
		c.Button.Visible = id == choice
		c.Button.Active = false
		c.Count.Visible = false
		c.Pick.Text = ""
	end
	-- La tarjeta ganadora queda sola y centrada
	local c = cards[choice]
	c.Button.Position = UDim2.fromOffset((panel.Size.X.Offset - c.Button.Size.X.Offset) / 2, c.Button.Position.Y.Offset)
	task.delay(1.8, function()
		if serial == mine then
			close()
		end
	end)
end

for id, c in pairs(cards) do
	c.Button.Activated:Connect(function()
		if open and c.Button.Active and myChoice ~= id then
			mark(id)
			Sounds.Play("FlashClick", nil, {Volume = 0.4})
			ModeVote:FireServer(id)
		end
	end)
end

ModeVote.OnClientEvent:Connect(function(data)
	if type(data) ~= "table" then
		return
	end
	if data.Open == true then
		show(tonumber(data.Seconds) or Config.ModeVoteTime, tonumber(data.Count) or 1)
	elseif data.Open == false then
		if data.Choice and cards[data.Choice] then
			showResult(data.Choice)
		else
			close()
		end
	elseif data.Votes then
		for id, c in pairs(cards) do
			local n = data.Votes[id] or 0
			c.Count.Text = tostring(n)
			c.Count.Visible = groupSize > 1 and n > 0
		end
	end
end)

gui.Parent = player:WaitForChild("PlayerGui")
