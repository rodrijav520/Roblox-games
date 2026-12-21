-- VoiceController (LocalScript)
-- Lugar en Studio: StarterPlayer > StarterPlayerScripts > VoiceController
-- Pone las voces grabadas (ver Shared/Voice.lua y Shared/VoiceLines.lua) a:
--   * los vecinos y la falsa Ms. Alice: el servidor (CustomerService.Say) deja en el globo "Speech" los atributos
--     VoiceLine (id de la frase, "" si no tiene voz), VoiceSeq (cambia en cada frase), VoiceSpeaker y VoiceCopy;
--   * The Smiler: susurros espaciados cuando esta cerca.
-- La cinematica, la carta y las notas llaman a Voice desde su propio codigo.
-- Si no hay audios para el idioma del jugador (o tiene el atributo VoicesOff), todo sigue en silencio y sin errores.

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

-- Baja los audios largos del idioma del jugador (y otra vez si cambia de idioma)
task.spawn(Voice.Preload)
player:GetAttributeChangedSignal("Language"):Connect(function()
	task.spawn(Voice.Preload)
end)

---------------------------------------------------------------------
-- Vecinos
---------------------------------------------------------------------
local watched = setmetatable({}, {__mode = "k"})

local function watchSpeech(gui)
	if watched[gui] or not gui:IsA("BillboardGui") then
		return
	end
	watched[gui] = true
	local function play()
		local id = gui:GetAttribute("VoiceLine")
		if type(id) ~= "string" or id == "" or not gui.Parent or not gui:IsDescendantOf(workspace) then
			return
		end
		local speaker = gui:GetAttribute("VoiceSpeaker")
		Voice.PlayLine(id, {
			Emitter = gui.Parent, -- la cabeza del vecino
			Speaker = if type(speaker) == "string" then speaker else nil,
			Copycat = gui:GetAttribute("VoiceCopy") == true,
		})
	end
	gui:GetAttributeChangedSignal("VoiceSeq"):Connect(play)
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
-- The Smiler: susurros (ids S_1 a S_3). The Hollow Man no habla: solo se oye el plastico.
---------------------------------------------------------------------
local WHISPERERS = {
	-- Nombre del modelo en el workspace, frases, pausa entre una y otra y alcance (studs)
	{Model = "TheSmiler", Lines = {"S_1", "S_2", "S_3"}, Gap = {12, 20}, Range = 40},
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
local lastLine = {}
task.spawn(function()
	while true do
		task.wait(0.7)
		local cam = workspace.CurrentCamera
		if cam and phase == "Night" and Voice.Enabled() then
			for _, def in ipairs(WHISPERERS) do
				local model = workspace:FindFirstChild(def.Model)
				if model and model:IsA("Model") and os.clock() >= (nextAt[def.Model] or 0) then
					local part = voicePart(model)
					if part and (part.Position - cam.CFrame.Position).Magnitude <= def.Range then
						-- Se oye de verdad solo si no habla nadie mas; si no, se intenta de nuevo en unos segundos
						if Voice.IsBusy("Narration") or Voice.IsBusy("Letter") then
							nextAt[def.Model] = os.clock() + 4
						else
							local pick = math.random(1, #def.Lines)
							if pick == lastLine[def.Model] and #def.Lines > 1 then
								pick = pick % #def.Lines + 1
							end
							lastLine[def.Model] = pick
							Voice.PlayLine(def.Lines[pick], {Emitter = part, Channel = "Smiler", Range = def.Range * 1.4})
							nextAt[def.Model] = os.clock() + math.random(def.Gap[1], def.Gap[2])
						end
					end
				end
			end
		end
	end
end)
