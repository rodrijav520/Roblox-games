-- Voice (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Voice
-- Voces con texto a voz de Roblox (AudioTextToSpeech + Wire + AudioEmitter/AudioListener). Solo se usa en el cliente.
-- Si la API no existe, falla o se pasa del limite de pedidos, el juego sigue sin voz (todo va con pcall).
--
--   Voice.Say(texto, perfil, opts)  -> handle   genera, carga y reproduce (cola por canal, cancelable)
--   Voice.Preload(texto, perfil)                carga el texto en la cache sin reproducirlo
--   Voice.Cancel(canal?)                        corta un canal (o todos si no se pasa)
--   Voice.IsBusy(canal)                         true si hay voz sonando o en cola en ese canal
--   Voice.Enabled()                             false si el jugador tiene el atributo VoicesOff o no hay API
--   Voice.CanAfford(prioridad)                  true si queda presupuesto de pedidos para esa prioridad
--   Voice.NeighborProfile(id, copycat)          perfil de un vecino (el Copycat suena apenas raro)
--   Voice.Audition(texto)                       prueba las voces "1" a "11" una tras otra (para la barra de comandos)
--
-- perfil: nombre de Voice.Profiles, id de vecino de Voice.Neighbors, o una tabla {VoiceId, Pitch (semitonos, -12 a 12),
--   Speed (0.5 a 2), Volume (0 a 3), Effects = {{Class = "AudioReverb", Props = {...}}}, Tail (segundos extra), Pauses}
-- opts: Emitter (BasePart o Attachment: voz 3D desde ahi; sin Emitter suena 2D), Channel (cola; "Default"),
--   Interrupt (corta lo que ya hay en el canal), Priority (0 baja, 1 normal, 2 esencial), SkipIfBusy + BusyChannels
--   (no habla si esos canales estan ocupados), CancelChannels (corta esos otros canales), Range (alcance 3D en studs),
--   Volume (multiplicador), Delay (segundos antes de hablar), SplitTail (la ultima frase usa perfil.TailProfile),
--   Translate (false para no pasar por Locale), OnDone(handle).
-- handle: .Done, .Cancelled, .Skipped, .Length, :Cancel(), :Wait()
--
-- Limites de Roblox: 300 caracteres por pedido, 4 pedidos por segundo por jugador y, en el servidor, 1 + 6 * jugadores
-- pedidos por minuto en toda la experiencia. Por eso hay una cuenta de pedidos con prioridades (ver BUDGET), una cache
-- de frases ya cargadas y un maximo de cargas a la vez.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Voice = {}

---------------------------------------------------------------------
-- Ajustes
---------------------------------------------------------------------
local MAX_LOADS = 3            -- cargas a la vez
local CACHE_MAX = 18           -- frases cargadas que se guardan
local CHUNK = 280              -- largo maximo por pedido (el limite de Roblox es 300)
local LOAD_TIMEOUT = 12        -- segundos antes de rendirse con una carga
local FAIL_COOLDOWN = 45       -- si una frase falla, no se reintenta por estos segundos

-- Presupuesto de pedidos: cada frase nueva gasta 1 y se recupera REFILL por segundo (unos 6 por minuto, como el limite).
-- Prioridad 2 puede endeudarse un poco, 1 necesita al menos 1 disponible y 0 necesita 3 (susurros, agradecimientos).
local BUDGET = {Max = 8, Refill = 0.1, Need = {[0] = 3, [1] = 1, [2] = -2}}

---------------------------------------------------------------------
-- Perfiles
---------------------------------------------------------------------
-- Voces de Roblox: 1 britanico, 2 britanica, 3 y 5 hombres de EE.UU., 4 y 6 mujeres de EE.UU., 7 australiano,
-- 8 australiana, 9 y 10 retro, 11 presentador. Con AutoLocalize (por defecto) el texto en espanol usa la voz equivalente.
local function fx(class, props)
	return {Class = class, Props = props}
end

Voice.Profiles = {
	-- Narrador de la historia: grave, lento, con reverb
	Narrator = {VoiceId = "1", Pitch = -5, Speed = 0.82, Volume = 1.5, Tail = 1.0,
		Effects = {fx("AudioReverb", {DecayTime = 2.6, Density = 0.8, Diffusion = 0.8, DryLevel = 0, WetLevel = -9})}},
	-- Ms. Alice: senora mayor, voz cansada
	Alice = {VoiceId = "4", Pitch = -3, Speed = 0.82, Volume = 1.3, Tail = 0.3},
	-- La falsa Ms. Alice al final de la frase: la voz se rompe
	AliceCorrupt = {VoiceId = "4", Pitch = -8, Speed = 0.72, Volume = 1.3, Tail = 0.6,
		Effects = {fx("AudioDistortion", {Level = 0.55}),
			fx("AudioEcho", {DelayTime = 0.14, Feedback = 0.35, DryLevel = 0, WetLevel = -6})}},
	-- The Hollow Man: susurro grave y hueco
	HollowMan = {VoiceId = "1", Pitch = -12, Speed = 0.7, Volume = 1.0, Tail = 0.8,
		Effects = {fx("AudioDistortion", {Level = 0.4}),
			fx("AudioEcho", {DelayTime = 0.22, Feedback = 0.4, DryLevel = 0, WetLevel = -5}),
			fx("AudioReverb", {DecayTime = 2.2, Density = 0.7, Diffusion = 0.7, DryLevel = 0, WetLevel = -10})}},
	-- The Smiler: voz retro, aguda y estatica
	Smiler = {VoiceId = "10", Pitch = -4, Speed = 1.15, Volume = 1.0, Tail = 0.6,
		Effects = {fx("AudioDistortion", {Level = 0.6}),
			fx("AudioEcho", {DelayTime = 0.11, Feedback = 0.5, DryLevel = 0, WetLevel = -4})}},
}

-- Una voz por vecino (los ids son los de Config.Neighbors; "Licha" es la falsa Ms. Alice y usa la voz de Alice)
Voice.Neighbors = {
	MrTony      = {VoiceId = "3", Pitch = 0,  Speed = 1.0},
	MrsMartha   = {VoiceId = "4", Pitch = 0,  Speed = 0.95},
	Louie       = {VoiceId = "5", Pitch = 3,  Speed = 1.1},
	MrsRose     = {VoiceId = "2", Pitch = -1, Speed = 0.9},
	MrJoe       = {VoiceId = "1", Pitch = -2, Speed = 1.0},
	MissJune    = {VoiceId = "6", Pitch = 1,  Speed = 1.05},
	Ned         = {VoiceId = "7", Pitch = 2,  Speed = 1.1},
	MrsTheresa  = {VoiceId = "8", Pitch = -1, Speed = 0.95},
	MrBob       = {VoiceId = "3", Pitch = -4, Speed = 0.9},
	Penny       = {VoiceId = "4", Pitch = 4,  Speed = 1.12},
	ProfRay     = {VoiceId = "1", Pitch = -1, Speed = 0.95},
	GrandpaGus  = {VoiceId = "5", Pitch = -5, Speed = 0.8},
	MsDiana     = {VoiceId = "6", Pitch = -1, Speed = 1.0},
	MrHank      = {VoiceId = "7", Pitch = -4, Speed = 0.95},
	Lily        = {VoiceId = "2", Pitch = 5,  Speed = 1.1},
	Sam         = {VoiceId = "3", Pitch = 3,  Speed = 1.05},
	MrsChen     = {VoiceId = "8", Pitch = 0,  Speed = 1.0},
	DrPatel     = {VoiceId = "1", Pitch = 0,  Speed = 1.05},
	MrOmar      = {VoiceId = "5", Pitch = -2, Speed = 1.0},
	GrannyMae   = {VoiceId = "8", Pitch = -2, Speed = 0.85},
}
Voice.Neighbors.Licha = "Alice"

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

local function shallowCopy(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = v
	end
	return c
end

local function resolve(profile)
	local guard = 0
	while type(profile) == "string" and guard < 4 do
		guard += 1
		profile = Voice.Profiles[profile] or Voice.Neighbors[profile]
	end
	if type(profile) ~= "table" then
		return nil
	end
	return profile
end

-- Perfil de un vecino. El Copycat usa la misma voz pero un poco mas grave, mas lenta, con eco leve y pausas.
function Voice.NeighborProfile(id, copycat)
	local base = resolve(id) or Voice.Profiles.Alice
	if not copycat then
		return base
	end
	local p = shallowCopy(base)
	p.Pitch = (base.Pitch or 0) - 1.5
	p.Speed = (base.Speed or 1) * 0.94
	p.Pauses = true
	local effects = {}
	for _, e in ipairs(base.Effects or {}) do
		table.insert(effects, e)
	end
	table.insert(effects, fx("AudioEcho", {DelayTime = 0.09, Feedback = 0.25, DryLevel = 0, WetLevel = -14}))
	p.Effects = effects
	return p
end

---------------------------------------------------------------------
-- Estado interno
---------------------------------------------------------------------
local supported = nil
local holder = nil
local out2D = nil
local listener, listenerOut = nil, nil
local cache = {}        -- key -> {Tts, Length, Busy, Used}
local pending = {}      -- key -> {Done}
local failedUntil = {}  -- key -> os.clock
local activeLoads = 0
local channels = {}     -- canal -> lista de handles vivos (en orden)
local tokens, lastRefill = BUDGET.Max, os.clock()

local function isSupported()
	if supported == nil then
		supported = RunService:IsClient() and pcall(function()
			Instance.new("AudioTextToSpeech"):Destroy()
			Instance.new("Wire"):Destroy()
		end)
	end
	return supported
end

function Voice.Enabled()
	if not isSupported() then
		return false
	end
	local lp = Players.LocalPlayer
	if lp and lp:GetAttribute("VoicesOff") == true then
		return false
	end
	return true
end

local function getHolder()
	if holder and holder.Parent then
		return holder
	end
	holder = Instance.new("Folder")
	holder.Name = "DTN_Voice"
	holder.Parent = SoundService
	out2D, listener, listenerOut = nil, nil, nil
	return holder
end

local function link(from, to, parent)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = parent
	return w
end

local function get2D()
	if out2D and out2D.Parent then
		return out2D
	end
	out2D = Instance.new("AudioDeviceOutput")
	out2D.Name = "Out2D"
	out2D.Parent = getHolder()
	return out2D
end

-- Oyente 3D en la camara. Si el motor ya puso uno conectado (SoundService.ListenerLocation), se usa ese.
local function ensureListener()
	local cam = workspace.CurrentCamera
	if not cam then
		return false
	end
	if listener and listener.Parent == cam then
		return true
	end
	local existing = nil
	for _, c in ipairs(cam:GetChildren()) do
		if c:IsA("AudioListener") and c ~= listener then
			local okWires, wires = pcall(function()
				return c:GetConnectedWires("Output")
			end)
			if okWires and type(wires) == "table" and #wires > 0 then
				existing = c
				break
			end
		end
	end
	if existing then
		if listener then
			pcall(function()
				listener:Destroy()
			end)
			listener = nil
		end
		return true
	end
	if not listener or not listener.Parent then
		pcall(function()
			if listener then
				listener:Destroy()
			end
			if listenerOut then
				listenerOut:Destroy()
			end
		end)
		listener = Instance.new("AudioListener")
		listener.Name = "DTN_VoiceListener"
		listenerOut = Instance.new("AudioDeviceOutput")
		listenerOut.Name = "DTN_VoiceListenerOut"
		listenerOut.Parent = getHolder()
		link(listener, listenerOut, listenerOut)
	end
	listener.Parent = cam
	return true
end

local function refill()
	local now = os.clock()
	tokens = math.min(BUDGET.Max, tokens + (now - lastRefill) * BUDGET.Refill)
	lastRefill = now
end

function Voice.CanAfford(priority)
	refill()
	local need = BUDGET.Need[priority or 1] or 1
	return tokens >= need
end

---------------------------------------------------------------------
-- Carga y cache
---------------------------------------------------------------------
local function evict()
	local count = 0
	for _ in pairs(cache) do
		count += 1
	end
	while count > CACHE_MAX do
		local oldestKey, oldest = nil, math.huge
		for key, e in pairs(cache) do
			if e.Busy <= 0 and e.Used < oldest then
				oldestKey, oldest = key, e.Used
			end
		end
		if not oldestKey then
			return
		end
		local e = cache[oldestKey]
		cache[oldestKey] = nil
		pcall(function()
			e.Tts:Destroy()
		end)
		count -= 1
	end
end

local function makeKey(text, p)
	return string.format("%s|%.1f|%.2f|%s", tostring(p.VoiceId or "1"), p.Pitch or 0, p.Speed or 1, text)
end

-- Arranca la carga en segundo plano (una sola por clave). Devuelve el registro "pending" o nil si no se puede.
local function startLoad(key, text, p, priority)
	if cache[key] then
		return nil
	end
	local rec = pending[key]
	if rec then
		return rec
	end
	local blockedUntil = failedUntil[key]
	if blockedUntil and os.clock() < blockedUntil then
		return nil
	end
	if not Voice.CanAfford(priority) then
		return nil
	end
	tokens -= 1
	rec = {Done = false}
	pending[key] = rec
	local function finish()
		rec.Done = true
		if pending[key] == rec then
			pending[key] = nil
		end
	end
	-- Vigilante: si la carga se cuelga, los que esperan se rinden
	task.delay(LOAD_TIMEOUT, function()
		if not rec.Done then
			failedUntil[key] = os.clock() + FAIL_COOLDOWN
			finish()
		end
	end)
	task.spawn(function()
		local waited = 0
		while activeLoads >= MAX_LOADS and waited < LOAD_TIMEOUT - 2 and not rec.Done do
			task.wait(0.05)
			waited += 0.05
		end
		if rec.Done then
			return
		end
		activeLoads += 1
		local tts = nil
		local ok, err = pcall(function()
			tts = Instance.new("AudioTextToSpeech")
			tts.Text = text
			tts.VoiceId = tostring(p.VoiceId or "1")
			pcall(function()
				tts.Pitch = clamp(p.Pitch or 0, -12, 12)
			end)
			pcall(function()
				tts.Speed = clamp(p.Speed or 1, 0.5, 2)
			end)
			tts.Parent = getHolder()
			local status = tts:LoadAsync()
			if status ~= Enum.AssetFetchStatus.Success or not (tts.TimeLength > 0) then
				error("carga fallida: " .. tostring(status))
			end
		end)
		activeLoads = math.max(0, activeLoads - 1)
		if ok and tts then
			cache[key] = {Tts = tts, Length = tts.TimeLength, Busy = 0, Used = os.clock()}
			evict()
		else
			failedUntil[key] = os.clock() + FAIL_COOLDOWN
			if tts then
				pcall(function()
					tts:Destroy()
				end)
			end
			if err and RunService:IsStudio() then
				warn("[Voice] " .. tostring(err))
			end
		end
		finish()
	end)
	return rec
end

---------------------------------------------------------------------
-- Texto: traduccion, pausas y trozos
---------------------------------------------------------------------
local LocaleMod = nil
do
	local mod = script.Parent:FindFirstChild("Locale")
	if mod and mod:IsA("ModuleScript") then
		local ok, result = pcall(require, mod)
		if ok and type(result) == "table" then
			LocaleMod = result
		end
	end
end

local function prepare(text, p, translate)
	if translate ~= false and LocaleMod and LocaleMod.T then
		local ok, out = pcall(LocaleMod.T, text)
		if ok and type(out) == "string" and out ~= "" then
			text = out
		end
	end
	text = string.gsub(text, "<[^>]+>", "")
	text = string.gsub(text, "[\r\n]+", ". ")
	text = string.gsub(text, "%.%. ", ". ")
	if p.Pauses then
		text = string.gsub(text, "(%a)%. ", "%1... ")
	end
	return text
end

-- Oraciones con su puntuacion
local function sentences(text)
	local list = {}
	local pos = 1
	while pos <= #text do
		local s, e = string.find(text, "[%.!%?]+%s+", pos)
		if not s then
			table.insert(list, string.sub(text, pos))
			break
		end
		table.insert(list, string.sub(text, pos, e))
		pos = e + 1
	end
	return list
end

-- Parte un texto en trozos de hasta CHUNK caracteres, cortando entre oraciones
local function chunk(text)
	local parts = {}
	local current = ""
	for _, s in ipairs(sentences(text)) do
		while #s > CHUNK do
			local cut = string.find(string.sub(s, 1, CHUNK), "[%s,;]%S*$") or CHUNK
			if current ~= "" then
				table.insert(parts, current)
				current = ""
			end
			table.insert(parts, string.sub(s, 1, cut))
			s = string.sub(s, cut + 1)
		end
		if #current + #s > CHUNK and current ~= "" then
			table.insert(parts, current)
			current = ""
		end
		current ..= s
	end
	if current ~= "" then
		table.insert(parts, current)
	end
	return parts
end

-- Separa la ultima frase (o la parte final de una frase sola) para darle otra voz
local function splitTail(text)
	local list = sentences(text)
	if #list >= 2 then
		local tail = list[#list]
		return string.sub(text, 1, #text - #tail), tail
	end
	local cut = nil
	for i = math.floor(#text * 0.62), 1, -1 do
		if string.sub(text, i, i) == " " then
			cut = i
			break
		end
	end
	if not cut then
		return text, ""
	end
	return string.sub(text, 1, cut), string.sub(text, cut + 1)
end

---------------------------------------------------------------------
-- Handles y canales
---------------------------------------------------------------------
local function newHandle(channel)
	local h = {Done = false, Cancelled = false, Skipped = false, Length = 0, Channel = channel}
	function h:Cancel()
		if self.Done then
			return
		end
		self.Cancelled = true
		self.Done = true
		if self._stop then
			pcall(self._stop)
		end
		if self.Parts then
			for _, sub in ipairs(self.Parts) do
				sub:Cancel()
			end
		end
	end
	function h:Wait()
		while not self.Done do
			task.wait(0.05)
		end
		return self.Length
	end
	return h
end

local function skipped()
	local h = newHandle("none")
	h.Done, h.Skipped = true, true
	return h
end

local function register(handle)
	local list = channels[handle.Channel]
	if not list then
		list = {}
		channels[handle.Channel] = list
	end
	table.insert(list, handle)
end

local function unregister(handle)
	local list = channels[handle.Channel]
	if list then
		local i = table.find(list, handle)
		if i then
			table.remove(list, i)
		end
	end
end

function Voice.IsBusy(channel)
	local list = channels[channel]
	if not list then
		return false
	end
	for _, h in ipairs(list) do
		if not h.Done then
			return true
		end
	end
	return false
end

function Voice.Cancel(channel)
	for name, list in pairs(channels) do
		if channel == nil or name == channel then
			for _, h in ipairs(table.clone(list)) do
				h:Cancel()
			end
		end
	end
end

---------------------------------------------------------------------
-- Reproduccion
---------------------------------------------------------------------
-- Conecta y toca. Devuelve false si algo fallo. cleanup se llama al terminar o cancelar.
local function startPlayback(handle, entry, p, opts)
	local folder = Instance.new("Folder")
	folder.Name = "Play"
	folder.Parent = getHolder()
	local emitter = nil
	local function cleanup()
		pcall(function()
			entry.Tts:Stop()
		end)
		if emitter then
			pcall(function()
				emitter:Destroy()
			end)
		end
		pcall(function()
			folder:Destroy()
		end)
		entry.Busy = math.max(0, entry.Busy - 1)
	end
	entry.Busy += 1
	entry.Used = os.clock()
	local ok = pcall(function()
		local sink
		if opts.Emitter then
			if not opts.Emitter:IsDescendantOf(workspace) or not ensureListener() then
				error("sin emisor")
			end
			emitter = Instance.new("AudioEmitter")
			emitter.Name = "DTN_VoiceEmitter"
			local range = opts.Range or 90
			pcall(function()
				emitter:SetDistanceAttenuation({[0] = 1, [range * 0.25] = 0.75, [range * 0.6] = 0.3, [range] = 0})
			end)
			emitter.Parent = opts.Emitter
			sink = emitter
		else
			sink = get2D()
		end
		local prev = entry.Tts
		for _, def in ipairs(p.Effects or {}) do
			local inst = Instance.new(def.Class)
			for k, v in pairs(def.Props or {}) do
				pcall(function()
					inst[k] = v
				end)
			end
			inst.Parent = folder
			link(prev, inst, folder)
			prev = inst
		end
		link(prev, sink, folder)
		entry.Tts.Volume = clamp((p.Volume or 1) * (opts.Volume or 1), 0, 3)
		entry.Tts.TimePosition = 0
		entry.Tts:Play()
	end)
	if not ok then
		cleanup()
		return false
	end
	handle._stop = cleanup
	return true
end

local function runPart(handle, text, p, opts, after, onFinish)
	local priority = opts.Priority or 1
	local key = makeKey(text, p)
	local function finish()
		handle.Done = true
		unregister(handle)
		if opts.OnDone then
			task.spawn(opts.OnDone, handle)
		end
		if onFinish then
			onFinish()
		end
	end

	-- Carga (mientras la voz anterior termina)
	local rec = startLoad(key, text, p, priority)
	if rec then
		while not rec.Done and not handle.Cancelled do
			task.wait(0.05)
		end
	end
	local entry = cache[key]
	if handle.Cancelled or not entry then
		handle.Skipped = entry == nil
		return finish()
	end
	-- Turno: espera a la voz anterior del canal
	while after and not after.Done and not handle.Cancelled do
		task.wait(0.05)
	end
	if opts.Delay and opts.Delay > 0 and not handle.Cancelled then
		local untilTime = os.clock() + opts.Delay
		while os.clock() < untilTime and not handle.Cancelled do
			task.wait(0.05)
		end
	end
	if handle.Cancelled or not Voice.Enabled() then
		return finish()
	end

	if not startPlayback(handle, entry, p, opts) then
		handle.Skipped = true
		return finish()
	end
	local speed = 1
	pcall(function()
		speed = math.max(entry.Tts.PlaybackSpeed, 0.1)
	end)
	handle.Length = entry.Length / speed
	local endTime = os.clock() + handle.Length + (p.Tail or 0.2)
	while os.clock() < endTime and not handle.Cancelled do
		task.wait(0.05)
		-- Si el que habla desaparece (se fue el vecino, murio el monstruo), se corta
		if opts.Emitter and not opts.Emitter:IsDescendantOf(workspace) then
			break
		end
	end
	if handle._stop then
		pcall(handle._stop)
		handle._stop = nil
	end
	finish()
end

---------------------------------------------------------------------
-- API
---------------------------------------------------------------------
function Voice.Say(text, profile, opts)
	opts = opts or {}
	local p = resolve(profile)
	if not p or type(text) ~= "string" or not Voice.Enabled() then
		return skipped()
	end
	local channel = opts.Channel or "Default"

	if opts.SkipIfBusy then
		if Voice.IsBusy(channel) then
			return skipped()
		end
		for _, other in ipairs(opts.BusyChannels or {}) do
			if Voice.IsBusy(other) then
				return skipped()
			end
		end
	end
	for _, other in ipairs(opts.CancelChannels or {}) do
		Voice.Cancel(other)
	end
	if opts.Interrupt then
		Voice.Cancel(channel)
	end

	-- Texto final y trozos (cada uno con su perfil)
	local ready = prepare(text, p, opts.Translate)
	if not string.find(ready, "%a") then
		return skipped()
	end
	local pieces = {}
	local tailProfile = opts.SplitTail and resolve(p.TailProfile) or nil
	if tailProfile then
		local head, tail = splitTail(ready)
		for _, t in ipairs(chunk(head)) do
			table.insert(pieces, {Text = t, Profile = p})
		end
		for _, t in ipairs(chunk(tail)) do
			table.insert(pieces, {Text = t, Profile = tailProfile})
		end
	else
		for _, t in ipairs(chunk(ready)) do
			table.insert(pieces, {Text = t, Profile = p})
		end
	end
	if #pieces == 0 then
		return skipped()
	end

	-- Cada trozo carga en segundo plano mientras suena el anterior
	local list = channels[channel]
	local after = list and list[#list] or nil
	local handles = {}
	local lastIndex = #pieces
	for i, piece in ipairs(pieces) do
		local h = newHandle(channel)
		register(h)
		table.insert(handles, h)
		local partOpts = opts
		if i > 1 then
			partOpts = shallowCopy(opts)
			partOpts.Delay = nil
		end
		local prevHandle = after
		after = h
		task.spawn(runPart, h, piece.Text, piece.Profile, partOpts, prevHandle, nil)
	end
	if #handles == 1 then
		return handles[1]
	end
	-- Handle compuesto: termina cuando termina el ultimo trozo
	local group = newHandle(channel)
	group.Parts = handles
	group._isGroup = true
	task.spawn(function()
		local last = handles[lastIndex]
		while not last.Done and not group.Done do
			task.wait(0.05)
		end
		local total = 0
		for _, h in ipairs(handles) do
			total += h.Length
		end
		group.Length = total
		group.Skipped = last.Skipped
		group.Done = true
	end)
	return group
end

-- Carga una frase en la cache para que suene al instante cuando haga falta
function Voice.Preload(text, profile, opts)
	opts = opts or {}
	local p = resolve(profile)
	if not p or type(text) ~= "string" or not Voice.Enabled() then
		return
	end
	local ready = prepare(text, p, opts.Translate)
	if not string.find(ready, "%a") then
		return
	end
	local tailProfile = opts.SplitTail and resolve(p.TailProfile) or nil
	local priority = opts.Priority or 1
	if tailProfile then
		local head, tail = splitTail(ready)
		for _, t in ipairs(chunk(head)) do
			startLoad(makeKey(t, p), t, p, priority)
		end
		for _, t in ipairs(chunk(tail)) do
			startLoad(makeKey(t, tailProfile), t, tailProfile, priority)
		end
	else
		for _, t in ipairs(chunk(ready)) do
			startLoad(makeKey(t, p), t, p, priority)
		end
	end
end

-- Prueba rapida desde la barra de comandos de Studio: require(game.ReplicatedStorage.Shared.Voice).Audition("Hello there")
function Voice.Audition(text)
	task.spawn(function()
		for i = 1, 11 do
			print("[Voice] VoiceId " .. i)
			local h = Voice.Say(text or "Good evening. Can I get some milk, please?", {VoiceId = tostring(i), Pitch = 0, Speed = 1},
				{Channel = "Audition", Translate = false, Priority = 2})
			h:Wait()
		end
	end)
end

return Voice
