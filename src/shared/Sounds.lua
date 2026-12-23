-- Sounds (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Sounds
-- Lista de sonidos del juego y ayudantes para tocarlos. Si un Id esta vacio, no suena nada (no da error).
-- Con parent = una Part o Attachment el sonido es 3D; sin parent suena para todos igual.

local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local Sounds = {}

Sounds.List = {
	-- Ambiente (en bucle)
	Rain = {Id = "rbxassetid://9112853422", Volume = 0.35, Looped = true},
	LampBuzz = {Id = "rbxassetid://9112823813", Volume = 0.18, Looped = true, Range = 28},
	AmbientDrone = {Id = "rbxassetid://9112775375", Volume = 0.25, Looped = true},
	Wind = {Id = "rbxassetid://9113732233", Volume = 0.2, Looped = true},
	Heartbeat = {Id = "rbxassetid://9043365842", Volume = 0.6, Looped = true},
	-- Lobby: viento frio (mismo audio que Wind, mas fuerte) y caja musical navideña (APM)
	LobbyWind = {Id = "rbxassetid://9113732233", Volume = 0.45, Looped = true},
	LobbyMusic = {Id = "rbxassetid://117654061589364", Volume = 0.22, Looped = true},
	-- Musica de cada monstruo mientras esta adentro (APM, licencia de Roblox). La mezcla AtmosphereController.
	-- Estan grabadas bajito (su nivel medio es de unos 100 sobre 1000): con volumen menor a 1 no se oyen en un celular.
	-- Start = segundo donde entra con fuerza.
	ChaseTomas = {Id = "rbxassetid://1846059805", Volume = 2.2, Looped = true, Start = 3},    -- "No Escape A"
	ChasePete = {Id = "rbxassetid://1846266539", Volume = 2.6, Looped = true, Start = 22},    -- "Lurk In The Dark"
	ChaseCarla = {Id = "rbxassetid://9044407196", Volume = 1.8, Looped = true, Start = 2},    -- "Back to the Shadows 60A"
	-- Suspenso cuando un monstruo solo se asoma (no entro)
	Lurk = {Id = "rbxassetid://1846048839", Volume = 1.4, Looped = true, Start = 1},          -- "Mistrust"
	-- The Smiler: estatica mientras se mueve, risa y el interruptor de la caja de fusibles
	SmilerStatic = {Id = "rbxassetid://133315589251772", Volume = 0.45, Looped = true, Range = 45},
	SmilerLaugh = {Id = "rbxassetid://7491116690", Volume = 0.6, Range = 45, Duration = 3},
	Breaker = {Id = "rbxassetid://9119717286", Volume = 0.8, Range = 40, Duration = 2},
	-- Eventos (Duration corta el audio si es largo)
	Knock = {Id = "rbxassetid://9116635173", Volume = 0.9, Range = 60, Duration = 2.5},
	Bark = {Id = "rbxassetid://8678449977", Volume = 0.8, Range = 80, Duration = 3},
	BagRustle = {Id = "rbxassetid://9117511078", Volume = 0.7, Range = 40, Duration = 2.5},
	BagBreath = {Id = "rbxassetid://9113984056", Volume = 0.6, Range = 30, Duration = 4},
	Stinger = {Id = "rbxassetid://92700004957359", Volume = 0.9, Duration = 4},
	ShutterDown = {Id = "rbxassetid://121979367830736", Volume = 0.7, Range = 50, Duration = 3},
	DoorOpen = {Id = "rbxassetid://9120839581", Volume = 0.6, Range = 35, Duration = 2},
	DoorClose = {Id = "rbxassetid://9120839871", Volume = 0.7, Range = 35, Duration = 2},
	LightZap = {Id = "rbxassetid://9125516674", Volume = 0.5, Range = 40, Duration = 1.2},
	CustomerBell = {Id = "rbxassetid://9119081659", Volume = 0.5, Range = 50, Duration = 2.5},
	Footstep = {Id = "rbxassetid://87061775498714", Volume = 0.4, Range = 30, Duration = 1},
	PageFlip = {Id = "rbxassetid://9118835414", Volume = 0.5, Duration = 1.5},
	Whisper = {Id = "rbxassetid://9126213995", Volume = 0.35, Range = 25, Duration = 4},
	FlashClick = {Id = "rbxassetid://9114479857", Volume = 0.6, Range = 20, Duration = 0.8},
	GlassBreak = {Id = "rbxassetid://9114592245", Volume = 1, Range = 90, Duration = 3},
	DoorBurst = {Id = "rbxassetid://9120805690", Volume = 1, Range = 90, Duration = 3},
	VentRattle = {Id = "rbxassetid://9116892636", Volume = 0.9, Range = 70, Duration = 3},
	MetalScreech = {Id = "rbxassetid://9125685549", Volume = 0.9, Range = 90, Duration = 3},
	Thunder = {Id = "rbxassetid://9120018411", Volume = 0.6, Duration = 8},
	PaperRustle = {Id = "rbxassetid://9117233449", Volume = 0.6, Duration = 2},
}


local function make(name, parent, opts)
	local info = Sounds.List[name]
	if not info or info.Id == "" then
		return nil
	end
	opts = opts or {}
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = info.Id
	s.Volume = opts.Volume or info.Volume or 0.5
	s.Looped = if opts.Looped ~= nil then opts.Looped else (info.Looped == true)
	s.PlaybackSpeed = opts.PlaybackSpeed or 1
	if info.Range then
		s.RollOffMaxDistance = info.Range
		s.RollOffMinDistance = math.min(8, info.Range / 4)
	end
	s.Parent = parent or (if RunService:IsClient() then SoundService else workspace)
	return s
end

-- Toca un sonido una vez y lo borra al terminar. Devuelve el Sound o nil.
function Sounds.Play(name, parent, opts)
	local s = make(name, parent, opts)
	if not s then
		return nil
	end
	s.Looped = false
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	task.delay((opts and opts.Duration) or Sounds.List[name].Duration or 30, function()
		if s.Parent then
			s:Destroy()
		end
	end)
	return s
end

-- Empieza un sonido en bucle y lo devuelve para poder pararlo (s:Destroy()). Devuelve nil si no hay Id.
function Sounds.Loop(name, parent, opts)
	local s = make(name, parent, opts)
	if not s then
		return nil
	end
	s.Looped = true
	s:Play()
	return s
end

return Sounds
