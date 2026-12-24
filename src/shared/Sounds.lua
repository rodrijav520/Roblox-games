-- Sounds (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Sounds
-- Lista de sonidos del juego y ayudantes para tocarlos. Si un Id esta vacio, no suena nada (no da error).
-- Con parent = una Part o Attachment el sonido es 3D; sin parent suena para todos igual.

local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local Sounds = {}

-- Audios propios de la ronda 13 (tools/sound: fuentes, licencias y recortes). Los escribe tools/sound/ids.py.
-- BEGIN IDS
local ID = {Sfx = "", ChaseTomas = "", ChasePete = "", ChaseCarla = "", Lurk = "", IntroMusic = "", EndingMusic = "", Drone = "", RoomTone = "", NeonHum = "", YardWind = ""}
-- END IDS
local SFX = ID.Sfx -- todos los efectos cortos van en un solo audio: At = segundo donde empieza cada uno, Length = lo que dura

-- Id, Volume, Looped, Range (alcance en studs si es 3D), Duration (corta el audio), At y Length (tramo del audio), Variants
-- (se toca uno de esos al azar). Cada sonido tiene un solo papel: nada de estirar el mismo para diez cosas distintas.
Sounds.List = {
	-- Ambiente (en bucle)
	Rain = {Id = "rbxassetid://9112853422", Volume = 0.35, Looped = true},
	RoomTone = {Id = ID.RoomTone, Volume = 0.35, Looped = true},                       -- la tienda cerrada de noche
	AmbientDrone = {Id = ID.Drone, Volume = 0.3, Looped = true},
	Wind = {Id = ID.YardWind, Volume = 0.3, Looped = true},
	LobbyWind = {Id = ID.YardWind, Volume = 0.6, Looped = true},
	LampBuzz = {Id = "rbxassetid://9112823813", Volume = 0.18, Looped = true, Range = 28},
	NeonHum = {Id = ID.NeonHum, Volume = 0.35, Looped = true, Range = 26},
	Heartbeat = {Id = "rbxassetid://9043365842", Volume = 0.6, Looped = true},
	LobbyMusic = {Id = "rbxassetid://117654061589364", Volume = 0.22, Looped = true},  -- caja musical navideña (APM)
	-- Musica de cada monstruo mientras esta adentro (Kevin MacLeod, CC BY 4.0: los creditos salen en la tienda). La mezcla
	-- AtmosphereController. Todas estan al mismo nivel.
	ChaseTomas = {Id = ID.ChaseTomas, Volume = 0.75, Looped = true},                   -- "Chase Pulse (faster)": pesado, parejo
	ChasePete = {Id = ID.ChasePete, Volume = 0.8, Looped = true},                      -- "Scheming Weasel" dos semitonos abajo, sobre un zumbido
	ChaseCarla = {Id = ID.ChaseCarla, Volume = 0.7, Looped = true},                    -- "Malicious": cuerdas y percusion
	Lurk = {Id = ID.Lurk, Volume = 0.7, Looped = true},                                -- suspenso cuando solo se asoma
	-- Cinematicas (CC0)
	IntroMusic = {Id = ID.IntroMusic, Volume = 0.5, Looped = true},
	EndingMusic = {Id = ID.EndingMusic, Volume = 0.45, Looped = true},
	-- Peekaboo Pete: estatica mientras se mueve y su risita
	SmilerStatic = {Id = "rbxassetid://133315589251772", Volume = 0.45, Looped = true, Range = 45},
	Breaker = {Id = "rbxassetid://9119717286", Volume = 0.8, Range = 40, Duration = 2},
	-- Eventos
	Bark = {Id = "rbxassetid://8678449977", Volume = 0.8, Range = 80, Duration = 3},
	DoorOpen = {Id = "rbxassetid://9120839581", Volume = 0.6, Range = 35, Duration = 2},
	DoorClose = {Id = "rbxassetid://9120839871", Volume = 0.7, Range = 35, Duration = 2},
	LightZap = {Id = "rbxassetid://9125516674", Volume = 0.5, Range = 40, Duration = 1.2},
	PageFlip = {Id = "rbxassetid://9118835414", Volume = 0.5, Duration = 1.5},
	FlashClick = {Id = "rbxassetid://9114479857", Volume = 0.6, Range = 20, Duration = 0.8},
	GlassBreak = {Id = "rbxassetid://9114592245", Volume = 1, Range = 90, Duration = 3},
	DoorBurst = {Id = "rbxassetid://9120805690", Volume = 1, Range = 90, Duration = 3},
	VentRattle = {Id = "rbxassetid://9116892636", Volume = 0.9, Range = 70, Duration = 3},
	MetalScreech = {Id = "rbxassetid://9125685549", Volume = 0.9, Range = 90, Duration = 3},
	Thunder = {Id = "rbxassetid://9120018411", Volume = 0.6, Duration = 8},
	-- Golpes
	Knock = {Id = SFX, At = 14.8, Length = 2, Volume = 0.9, Range = 60},  -- tres toques en madera
	WoodKnock = {Id = SFX, At = 14.8, Length = 2, Volume = 0.9, Range = 60},
	DoorPound = {Id = SFX, At = 17.05, Length = 1.405, Volume = 0.9, Range = 80},  -- a punetazos, seguido
	MetalKnock = {Id = SFX, At = 18.705, Length = 1.25, Volume = 0.8, Range = 60},  -- cortina o lamina
	MetalPound = {Id = SFX, At = 20.205, Length = 3.85, Volume = 0.8, Range = 80},
	GlassTap = {Id = SFX, At = 26.705, Length = 1.3, Volume = 0.6, Range = 45},  -- una una en el vidrio
	ShutterDown = {Id = SFX, At = 24.305, Length = 2.15, Volume = 0.8, Range = 50},
	-- Sustos
	Stinger = {Variants = {"Stinger1", "Stinger2", "Stinger3"}},
	Stinger1 = {Id = SFX, At = 0, Length = 2.15, Volume = 0.8},
	Stinger2 = {Id = SFX, At = 2.4, Length = 1.9, Volume = 0.8},
	Stinger3 = {Id = SFX, At = 4.55, Length = 2, Volume = 0.8},
	StingerLong = {Id = SFX, At = 6.8, Length = 2.9, Volume = 0.8},
	ScareHit = {Id = SFX, At = 9.95, Length = 4.6, Volume = 0.8},
	-- Pasos: gente, Tomas y Carla suenan distinto
	Footstep = {Variants = {"Step1", "Step2", "Step3"}},
	Step1 = {Id = SFX, At = 76.348, Length = 0.103, Volume = 0.45, Range = 30},
	Step2 = {Id = SFX, At = 76.701, Length = 0.105, Volume = 0.45, Range = 30},
	Step3 = {Id = SFX, At = 77.056, Length = 0.11, Volume = 0.45, Range = 30},
	HeavyStep = {Variants = {"HeavyStep1", "HeavyStep2", "HeavyStep3"}},
	HeavyStep1 = {Id = SFX, At = 77.416, Length = 1, Volume = 0.6, Range = 55},
	HeavyStep2 = {Id = SFX, At = 78.666, Length = 1, Volume = 0.6, Range = 55},
	HeavyStep3 = {Id = SFX, At = 79.916, Length = 1, Volume = 0.6, Range = 55},
	SpiderSteps = {Id = SFX, At = 47.102, Length = 4.1, Volume = 0.8, Range = 45},
	-- Voces de los monstruos y de quien se esconde
	TomasBreath = {Id = SFX, At = 29.58, Length = 5.922, Volume = 0.7, Range = 34},
	CarlaChatter = {Id = SFX, At = 41.252, Length = 5.6, Volume = 0.8, Range = 36},
	SmilerLaugh = {Id = SFX, At = 51.452, Length = 1.487, Volume = 0.6, Range = 45},
	PlayerBreath = {Id = SFX, At = 35.752, Length = 5.25, Volume = 0.4},
	Whisper = {Id = SFX, At = 67.828, Length = 3.2, Volume = 0.4, Range = 25},
	-- Cosas
	BagRustle = {Id = SFX, At = 53.188, Length = 2.1, Volume = 0.6, Range = 40},  -- solo bolsas de verdad
	BinOpen = {Id = SFX, At = 55.538, Length = 1.23, Volume = 0.7, Range = 45},
	BinClose = {Id = SFX, At = 57.018, Length = 0.39, Volume = 0.8, Range = 45},
	PaperRustle = {Id = SFX, At = 57.658, Length = 2, Volume = 0.6},
	CustomerBell = {Id = SFX, At = 59.908, Length = 1.82, Volume = 0.5, Range = 50},
	ShopBell = {Id = SFX, At = 59.908, Length = 1.82, Volume = 0.5},
	CarPass = {Id = SFX, At = 61.978, Length = 5.6, Volume = 0.7, Range = 90},
	TapeIn = {Id = SFX, At = 71.278, Length = 0.77, Volume = 0.6},
	CanRoll = {Id = SFX, At = 72.298, Length = 3.8, Volume = 0.6, Range = 40},
	Zap = {Id = SFX, At = 81.166, Length = 1.2, Volume = 0.5, Range = 40},
}

local function make(name, parent, opts)
	local info = Sounds.List[name]
	if info and info.Variants then
		info = Sounds.List[info.Variants[math.random(1, #info.Variants)]]
	end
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
	if info.At then
		s.PlaybackRegionsEnabled = true
		s.PlaybackRegion = NumberRange.new(info.At, info.At + info.Length)
		s.LoopRegion = s.PlaybackRegion
	end
	if info.Range then
		s.RollOffMaxDistance = info.Range
		s.RollOffMinDistance = math.min(8, info.Range / 4)
	end
	s.Parent = parent or (if RunService:IsClient() then SoundService else workspace)
	return s, info
end

-- Toca un sonido una vez y lo borra al terminar. Devuelve el Sound o nil.
function Sounds.Play(name, parent, opts)
	local s, info = make(name, parent, opts)
	if not s then
		return nil
	end
	s.Looped = false
	if info.At then
		s.TimePosition = info.At
	end
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	local life = if info.Length then info.Length / s.PlaybackSpeed + 0.6 else info.Duration or 30
	task.delay((opts and opts.Duration) or life, function()
		if s.Parent then
			s:Destroy()
		end
	end)
	return s
end

-- Empieza un sonido en bucle y lo devuelve para poder pararlo (s:Destroy()). Devuelve nil si no hay Id.
function Sounds.Loop(name, parent, opts)
	local s, info = make(name, parent, opts)
	if not s then
		return nil
	end
	s.Looped = true
	if info.At then
		s.TimePosition = info.At
	end
	s:Play()
	return s
end

return Sounds
