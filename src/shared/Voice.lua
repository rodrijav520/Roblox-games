-- Voice (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Voice
-- Voces grabadas (ElevenLabs): ingles y espanol latino. Cada jugador oye solo el idioma de su juego (el mismo que usa
-- Locale). Las frases viven dentro de unos pocos audios largos ("sprites") subidos a Roblox; VoiceLines.lua dice en que
-- segundo empieza cada una. Se reproduce con PlaybackRegion. Solo se usa en el cliente.
-- Sin datos en VoiceLines (o con VoicesOff) no suena nada y nada da error. No se usa texto a voz de Roblox.
--
--   Voice.PlayLine(id, opts) -> handle   reproduce una frase por su id ("N_Louie_1", "NAR_3", "A_Note2", "S_1"...)
--   Voice.Cancel(canal?)                 corta un canal (o todos si no se pasa)
--   Voice.IsBusy(canal)                  true si ese canal esta hablando
--   Voice.Enabled()                      false si el jugador tiene VoicesOff o no hay audios para su idioma
--   Voice.Has(id)                        true si esa frase tiene audio en el idioma del jugador
--   Voice.Preload()                      baja los audios del idioma del jugador (VoiceController lo llama al empezar)
--   Voice.IdForText(texto)               id de la frase cuyo texto (en ingles o en espanol) es exactamente ese, o nil
--   Voice.Duration(id)                   segundos que dura esa frase (0 si no hay audio)
--   Voice.Say(texto, perfil, opts)       compatibilidad: igual que PlayLine pero buscando la frase por su texto
--   Voice.CanAfford(prioridad)           siempre true (ya no hay limite de pedidos como con el texto a voz)
--
-- opts de PlayLine:
--   Emitter   BasePart o Attachment: voz 3D desde ahi (cabeza del vecino). Sin Emitter suena 2D (narrador, notas).
--   Channel   un hablante dice una sola frase a la vez: una frase nueva en el mismo canal corta la anterior.
--             Por defecto el canal es el hablante de la frase (ver speakerOf)
--   Copycat   true: misma voz un poco mas lenta (PlaybackSpeed 0.94), apenas "mal"
--   Volume    multiplicador (1 por defecto); Range: alcance maximo 3D en studs (45 por defecto)
--   Speaker   fuerza el hablante (cambia el tono base y el volumen)
-- handle: .Done, .Cancelled, .Skipped (no habia audio), .Length (segundos), :Cancel(), :Wait(), :Pause(), :Resume(), .Elapsed
--
-- Donde llamarlo desde otros scripts:
--   Cinematica (Intro.lua):  Voice.PlayLine("NAR_" .. n)   (n = numero de toma, 1 a 9; o Voice.Say(shot.Text, "Narrator", ...))
--   Cartas y notas (Letter): Voice.PlayLine(id) con A_Note1..5 y A_<Keys|Lost|Count>_End (o Voice.Say(texto, "Alice", ...))
--   Vecinos y falsa Alice:   los reproduce VoiceController a partir de los atributos del globo "Speech" (CustomerService).

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")

local Locale = require(script.Parent:WaitForChild("Locale"))
local okLines, VoiceLines = pcall(function()
	return require(script.Parent:WaitForChild("VoiceLines"))
end)
if not okLines or type(VoiceLines) ~= "table" then
	VoiceLines = {}
end
local Sprites = VoiceLines.Sprites or {}
local Lines = VoiceLines.Lines or {}
local Speakers = VoiceLines.Speakers or {}
local Index = VoiceLines.Index or {}

-- Quien dice cada frase, por el prefijo del id: N_<Vecino>_n, NAR_n (narrador), A_... (Ms. Alice), S_n (The Smiler)
local PREFIX_SPEAKER = {NAR = "Narrator", A = "Alice", S = "Smiler"}

local function speakerOf(id: string): string?
	local neighbor = string.match(id, "^N_(%w+)_")
	if neighbor then
		return neighbor
	end
	local prefix = string.match(id, "^(%a+)_")
	return prefix and PREFIX_SPEAKER[prefix]
end

local Voice = {}

local COPYCAT_SPEED = 0.94
local MIN_DISTANCE, MAX_DISTANCE = 6, 45
-- Volumen base por hablante (el resto usa DEFAULT_VOLUME). Los vecinos suenan en 3D y se apagan con la distancia.
local VOLUME = {Narrator = 0.9, Alice = 1, Smiler = 0.8}
local DEFAULT_VOLUME = 0.95

local active = {}      -- [canal] = handle
local preloaded = {}   -- [asset] = Sound (se queda vivo para que no se descargue)
local nextId = 0

local function language(): string
	return Locale.GetLanguage()
end

-- Datos del audio de una frase en el idioma del jugador: (clip, asset del sprite) o nil
local function clipFor(id: string)
	local entry = Lines[id]
	local lang = language()
	local clip = entry and entry[lang]
	local list = Sprites[lang]
	local asset = clip and list and list[clip.s]
	if type(asset) ~= "string" or asset == "" or type(clip.t) ~= "number" or type(clip.d) ~= "number" or clip.d <= 0 then
		return nil
	end
	return clip, asset
end

function Voice.Has(id: string): boolean
	return clipFor(id) ~= nil
end

-- Lo que dura una frase en el idioma del jugador (0 si no tiene audio)
function Voice.Duration(id: string): number
	local clip = clipFor(id)
	return if clip then clip.d else 0
end

function Voice.Enabled(): boolean
	local lp = Players.LocalPlayer
	if lp and lp:GetAttribute("VoicesOff") == true then
		return false
	end
	local list = Sprites[language()]
	return type(list) == "table" and #list > 0
end

function Voice.CanAfford(_priority: number?): boolean
	return true
end

-- Baja los audios largos del idioma del jugador (si cambia de idioma, se vuelve a llamar)
function Voice.Preload()
	local list = Sprites[language()]
	if type(list) ~= "table" then
		return
	end
	local batch = {}
	for _, asset in ipairs(list) do
		if type(asset) == "string" and asset ~= "" and not preloaded[asset] then
			local s = Instance.new("Sound")
			s.Name = "VoiceSprite"
			s.SoundId = asset
			preloaded[asset] = s
			table.insert(batch, s)
		end
	end
	if #batch > 0 then
		pcall(function()
			ContentProvider:PreloadAsync(batch)
		end)
	end
end

-- Mismo hash que tools/voice/sync_lines.py (djb2 de 32 bits sobre los bytes + largo)
local function textKey(text: string): string
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 4294967296
	end
	return string.format("%d:%d", h, #text)
end

function Voice.IdForText(text: any): string?
	if type(text) ~= "string" or text == "" then
		return nil
	end
	return Index[textKey(text)] or Index[textKey(string.match(text, "^%s*(.-)%s*$") or text)]
end

---------------------------------------------------------------------
-- Handles
---------------------------------------------------------------------
local handleMethods = {}
handleMethods.__index = handleMethods

function handleMethods:Cancel()
	if not self.Done then
		self._finish(true)
	end
end

-- Pausa y sigue en el mismo punto (la carta de Ms. Alice)
function handleMethods:Pause()
	if not self.Done and not self.Paused then
		self.Paused = true
		if self._sound then
			self._sound:Pause()
		end
	end
end

function handleMethods:Resume()
	if not self.Done and self.Paused then
		self.Paused = false
		if self._sound and self._started then
			self._sound:Resume()
		end
	end
end

function handleMethods:Wait()
	while not self.Done do
		task.wait(0.05)
	end
end

local function newHandle(channel: string)
	nextId += 1
	local h = setmetatable({Done = false, Cancelled = false, Skipped = false, Length = 0, Channel = channel, Id = nextId}, handleMethods)
	return h
end

local function skipped(channel: string)
	local h = newHandle(channel)
	h.Done, h.Skipped = true, true
	return h
end

---------------------------------------------------------------------
-- Reproduccion
---------------------------------------------------------------------
function Voice.Cancel(channel: string?)
	if channel then
		local h = active[channel]
		if h then
			h:Cancel()
		end
		return
	end
	local list = {}
	for _, h in pairs(active) do
		table.insert(list, h)
	end
	for _, h in ipairs(list) do
		h:Cancel()
	end
end

function Voice.IsBusy(channel: string): boolean
	local h = active[channel]
	return h ~= nil and not h.Done
end

function Voice.PlayLine(id: string, opts: any?)
	opts = opts or {}
	local speaker = opts.Speaker or speakerOf(id) or "?"
	local channel = opts.Channel or speaker
	if not Voice.Enabled() then
		return skipped(channel)
	end
	local clip, asset = clipFor(id)
	if not clip then
		return skipped(channel)
	end

	-- Un hablante dice una sola frase a la vez
	Voice.Cancel(channel)

	local speed = ((Speakers[speaker] and Speakers[speaker].Pitch) or 1) * (if opts.Copycat then COPYCAT_SPEED else 1)
	local sound = Instance.new("Sound")
	sound.Name = "VoiceLine"
	sound.SoundId = asset
	sound.PlaybackRegionsEnabled = true
	sound.PlaybackRegion = NumberRange.new(clip.t, clip.t + clip.d)
	sound.Looped = false
	sound.PlaybackSpeed = speed
	sound.SoundGroup = require(script.Parent:WaitForChild("Sounds")).Bus("Voces")
	sound.Volume = (VOLUME[speaker] or DEFAULT_VOLUME) * (opts.Volume or 1)

	-- 3D si hay de donde sale la voz (y sigue en el mundo); si no, suena pareja (2D)
	local emitter = opts.Emitter
	local parent = SoundService
	if typeof(emitter) == "Instance" and emitter:IsDescendantOf(workspace) and (emitter:IsA("BasePart") or emitter:IsA("Attachment")) then
		parent = emitter
		sound.RollOffMode = Enum.RollOffMode.LinearSquare
		sound.RollOffMinDistance = MIN_DISTANCE
		sound.RollOffMaxDistance = opts.Range or MAX_DISTANCE
	end

	local handle = newHandle(channel)
	handle.Length = clip.d / speed
	handle._sound = sound
	handle.Elapsed = 0
	active[channel] = handle

	local conns = {}
	local function finish(cancelled: boolean)
		if handle.Done then
			return
		end
		handle.Done = true
		handle.Cancelled = cancelled
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		if active[channel] == handle then
			active[channel] = nil
		end
		pcall(function()
			sound:Stop()
			sound:Destroy()
		end)
		if opts.OnDone then
			task.spawn(opts.OnDone, handle)
		end
	end
	handle._finish = finish

	sound.Parent = parent
	table.insert(conns, sound.Ended:Connect(function()
		finish(false)
	end))
	table.insert(conns, sound.Destroying:Connect(function()
		finish(true) -- se fue el vecino (o se limpio el mundo) a media frase
	end))

	task.spawn(function()
		-- Los sprites se precargan al empezar; si todavia no llegan, se espera un poco
		local t0 = os.clock()
		while not sound.IsLoaded and not handle.Done and os.clock() - t0 < 6 do
			task.wait(0.05)
		end
		if handle.Done then
			return
		end
		if not sound.IsLoaded then
			handle.Skipped = true
			finish(true)
			return
		end
		sound.TimePosition = clip.t
		sound:Play()
		handle._started = true
		if handle.Paused then
			sound:Pause()
		end
		-- Lleva la cuenta (sin las pausas) y corta si el motor no corta en el final de la region
		while not handle.Done and handle.Elapsed < handle.Length + 0.25 do
			local dt = task.wait()
			if not handle.Paused then
				handle.Elapsed += dt
			end
		end
		finish(false)
	end)
	return handle
end

-- Compatibilidad con el codigo viejo (Intro, Letter): reproduce la frase cuyo texto es este. perfil: "Narrator" o "Alice".
function Voice.Say(text: string, profile: any?, opts: any?)
	opts = opts or {}
	local id = Voice.IdForText(text)
	if not id then
		return skipped(opts.Channel or (if type(profile) == "string" then profile else "?"))
	end
	return Voice.PlayLine(id, {
		Channel = opts.Channel,
		Emitter = opts.Emitter,
		Copycat = opts.Copycat,
		Volume = opts.Volume,
		Range = opts.Range,
		Speaker = if type(profile) == "string" and Speakers[profile] then profile else nil,
	})
end

-- Compatibilidad: la precarga ahora es de los audios largos, no de cada frase
function Voice.PreloadText(_text: any, _profile: any?, _opts: any?) end

return Voice
