-- VoiceController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > VoiceController
-- Pone voz a los vecinos (cuando cambia el texto de su globo de dialogo) y a los monstruos (susurros espaciados).
-- La carta, las notas de Ms. Alice y la cinematica llaman a Shared/Voice.lua desde su propio codigo.
-- Si no hay voz (API no disponible, atributo VoicesOff, limite de pedidos), el juego sigue igual.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local okVoice, Voice = pcall(function()
	return require(Shared:WaitForChild("Voice"))
end)
if not okVoice or type(Voice) ~= "table" then
	return
end

local player = Players.LocalPlayer

---------------------------------------------------------------------
-- Vecinos: el servidor deja los datos de voz como atributos del globo "Speech" (ver CustomerService.tagSpeech)
---------------------------------------------------------------------
local watched = setmetatable({}, {__mode = "k"})

local function watchSpeech(gui)
	if watched[gui] or not gui:IsA("BillboardGui") then
		return
	end
	watched[gui] = true
	task.spawn(function()
		local label = gui:WaitForChild("Text", 10)
		if not label or not label:IsA("TextLabel") then
			return
		end
		local id = gui:GetAttribute("VoiceId")
		if type(id) ~= "string" then
			return
		end
		local copycat = gui:GetAttribute("VoiceCopy") == true
		local fake = gui:GetAttribute("VoiceFake") == true
		-- La falsa Ms. Alice habla con la voz de Alice y la ultima frase se le rompe
		local profile
		if fake then
			profile = table.clone(Voice.Profiles.Alice)
			profile.TailProfile = "AliceCorrupt"
		else
			profile = Voice.NeighborProfile(id, copycat)
		end

		-- Precarga mientras el vecino camina hacia la ventanilla
		local first = gui:GetAttribute("Preload")
		local function preload(attr, priority)
			local line = gui:GetAttribute(attr)
			if type(line) == "string" and line ~= "" then
				Voice.Preload(line, profile, {SplitTail = fake, Priority = priority})
			end
		end
		preload("Preload", 2)
		preload("PreloadClue", 1)
		preload("PreloadImpatient", 1)

		local function onText()
			local text = label.Text
			if text == "" or not gui:IsDescendantOf(workspace) or not gui.Parent then
				return
			end
			local isMain = text == first
			local isClue = text == gui:GetAttribute("PreloadClue")
			local priority = if isMain or isClue then 2 else 1
			-- Frases cortas de relleno ("...") no se dicen; Voice.Say las descarta si no tienen letras
			Voice.Say(text, profile, {
				Emitter = gui.Parent,
				Channel = "Dialog",
				Interrupt = true,
				Priority = priority,
				SplitTail = fake,
				Range = 70,
				CancelChannels = {"Monster"},
			})
		end
		label:GetPropertyChangedSignal("Text"):Connect(onText)
		onText()
	end)
end

workspace.DescendantAdded:Connect(function(inst)
	if inst.Name == "Speech" and inst:IsA("BillboardGui") then
		watchSpeech(inst)
	end
end)
for _, inst in ipairs(workspace:GetDescendants()) do
	if inst.Name == "Speech" and inst:IsA("BillboardGui") then
		watchSpeech(inst)
	end
end

---------------------------------------------------------------------
-- Monstruos: susurros y risitas cuando estan cerca. El Hollow Man y The Smiler son modelos del workspace.
---------------------------------------------------------------------
local MONSTERS = {
	-- Nombre del modelo en el workspace, perfil, frases y pausa entre una y otra
	{Model = "MrBag", Profile = "HollowMan", Gap = {16, 26}, Range = 38,
		Lines = {"I see you...", "Come back...", "Don't look away...", "Behind you...", "Stay still..."}},
	{Model = "TheSmiler", Profile = "Smiler", Gap = {12, 20}, Range = 40,
		Lines = {"Hee hee hee...", "Smile for me...", "Why aren't you smiling?", "Found you...", "Don't look away..."}},
}

local phase = nil
local remotes = ReplicatedStorage:FindFirstChild("Remotes")
local stateEvent = remotes and remotes:FindFirstChild("State")
if stateEvent then
	stateEvent.OnClientEvent:Connect(function(state)
		phase = state and state.Phase
	end)
end

local function voicePart(model)
	local head = model:FindFirstChild("Head", true)
	if head and head:IsA("BasePart") then
		return head
	end
	if model.PrimaryPart then
		return model.PrimaryPart
	end
	return model:FindFirstChildWhichIsA("BasePart", true)
end

local nextAt = {}
task.spawn(function()
	while true do
		task.wait(0.7)
		local cam = workspace.CurrentCamera
		if cam and phase == "Night" and Voice.Enabled() and player:GetAttribute("VoicesOff") ~= true then
			for _, def in ipairs(MONSTERS) do
				local model = workspace:FindFirstChild(def.Model)
				if model and model:IsA("Model") and os.clock() >= (nextAt[def.Model] or 0) then
					local part = voicePart(model)
					if part and (part.Position - cam.CFrame.Position).Magnitude <= def.Range and Voice.CanAfford(0) then
						-- Se oye de verdad solo si no hay otra voz encima; si no, se intenta de nuevo en unos segundos
						local h = Voice.Say(def.Lines[math.random(1, #def.Lines)], def.Profile, {
							Emitter = part,
							Channel = "Monster",
							SkipIfBusy = true,
							BusyChannels = {"Dialog", "Narration", "Letter"},
							Priority = 0,
							Range = def.Range * 1.4,
						})
						nextAt[def.Model] = os.clock() + (if h.Skipped then 4 else math.random(def.Gap[1], def.Gap[2]))
					end
				end
			end
		end
	end
end)
