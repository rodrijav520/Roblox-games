-- Sounds (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Sounds
-- Lista de sonidos del juego y ayudantes para tocarlos. Si un Id esta vacio, no suena nada (no da error).
-- Con parent = una Part o Attachment el sonido es 3D; sin parent suena para todos igual.

local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Sounds = {}

-- Audios propios (tools/sound: fuentes, licencias y recortes). Van en tres archivos: ID = sus ids y
-- AT = {archivo, segundo donde empieza, lo que dura}. Los escribe tools/sound/ids.py.
-- BEGIN IDS
local ID = {Sfx = "rbxassetid://97673570201440", Bucles = "rbxassetid://140613486605124", Musica = "rbxassetid://122571439729299"}
local AT = {
	ChaseTomas = {"Musica", 0, 51.2},
	ChasePete = {"Musica", 51.8, 45.7143},
	ChaseCarla = {"Musica", 98.1143, 46.9565},
	Panic = {"Musica", 145.671, 24},
	Lurk = {"Musica", 170.271, 46},
	YardDread = {"Musica", 216.871, 60},
	IntroMusic = {"Musica", 277.471, 76},
	EndingMusic = {"Musica", 354.071, 70.2},
	Drone = {"Bucles", 0, 115},
	RoomTone = {"Bucles", 115.6, 28.5},
	NeonHum = {"Bucles", 144.7, 11.5},
	YardWind = {"Bucles", 156.8, 23},
	Stinger1 = {"Sfx", 0, 2.15},
	Stinger2 = {"Sfx", 2.4, 1.9},
	Stinger3 = {"Sfx", 4.55, 2},
	StingerLong = {"Sfx", 6.8, 2.9},
	Scare = {"Sfx", 9.95, 4.6},
	KnockOne = {"Sfx", 14.8, 0.238},
	Knock3 = {"Sfx", 15.288, 2},
	KnockDoor = {"Sfx", 17.538, 1.405},
	PoundOne = {"Sfx", 19.193, 0.185},
	MetalHit = {"Sfx", 19.628, 0.26},
	MetalKnock = {"Sfx", 20.138, 1.25},
	MetalPound = {"Sfx", 21.638, 3.85},
	ShutterSlide = {"Sfx", 25.738, 2.15},
	GlassTap = {"Sfx", 28.138, 1.3},
	GlassShatter = {"Sfx", 29.688, 1.075},
	TomasBreath = {"Sfx", 31.013, 5.9217},
	PlayerBreath = {"Sfx", 37.1847, 5.25},
	CarlaChatter = {"Sfx", 42.6847, 5.6},
	SpiderSteps = {"Sfx", 48.5347, 4.1},
	PeteLaugh = {"Sfx", 52.8847, 1.4865},
	BagMove = {"Sfx", 54.6212, 2.1},
	BinOpen = {"Sfx", 56.9712, 1.23},
	BinClose = {"Sfx", 58.4512, 0.39},
	PaperTear = {"Sfx", 59.0912, 2},
	ShopBell = {"Sfx", 61.3412, 1.82},
	CarPass = {"Sfx", 63.4112, 5.6},
	WhisperNear = {"Sfx", 69.2612, 3.2},
	TapeIn = {"Sfx", 72.7112, 0.77},
	CanRoll = {"Sfx", 73.7312, 3.8},
	Step1 = {"Sfx", 77.7812, 0.103},
	Step2 = {"Sfx", 78.1342, 0.1047},
	Step3 = {"Sfx", 78.489, 0.1099},
	HeavyStep1 = {"Sfx", 78.8489, 1},
	HeavyStep2 = {"Sfx", 80.0989, 1},
	HeavyStep3 = {"Sfx", 81.3489, 1},
	Zap = {"Sfx", 82.5989, 1.2},
	TomasRoar = {"Sfx", 84.0489, 2.4695},
	TomasDodge = {"Sfx", 86.7683, 1.5557},
	PeteScream = {"Sfx", 88.574, 1.9},
	CarlaShriek = {"Sfx", 90.724, 2.1827},
	GhostScream = {"Sfx", 93.1568, 2.07},
	FarScream = {"Sfx", 95.4768, 5.63},
	Riser = {"Sfx", 101.357, 3.5},
	MetalStinger = {"Sfx", 105.107, 5},
}
-- END IDS

-- Own = nombre en AT (audio propio); Id = audio de Roblox, que con Own solo se usa si el propio todavia no se ha subido
-- (OldSpeed, OldStart, OldVolume: como se tocaba ese). Ademas Volume, Looped, Range (alcance en studs si es 3D), Duration
-- (corta el audio de Roblox; el propio ya viene con su medida) y Variants (se toca uno de esos al azar).
-- Cada sonido tiene un solo papel: nada de estirar el mismo para diez cosas distintas.
Sounds.List = {
	-- Ambiente (en bucle)
	Rain = {Id = "rbxassetid://9112853422", Volume = 0.35, Looped = true},
	RoomTone = {Own = "RoomTone", Volume = 0.35, Looped = true},                       -- la tienda cerrada de noche
	AmbientDrone = {Own = "Drone", Id = "rbxassetid://9112775375", Volume = 0.3, Looped = true},
	Wind = {Own = "YardWind", Id = "rbxassetid://9113732233", Volume = 0.3, Looped = true},
	LobbyWind = {Own = "YardWind", Id = "rbxassetid://9113732233", Volume = 0.6, Looped = true},
	LampBuzz = {Id = "rbxassetid://9112823813", Volume = 0.18, Looped = true, Range = 28},
	NeonHum = {Own = "NeonHum", Id = "rbxassetid://9112823813", Volume = 0.35, Looped = true, Range = 26},
	Heartbeat = {Id = "rbxassetid://9043365842", Volume = 0.6, Looped = true},
	LobbyMusic = {Id = "rbxassetid://117654061589364", Volume = 0.22, Looped = true},  -- caja musical navideña (APM)
	-- Persecucion de cada monstruo: capas de metal, zumbidos, latidos y gritos, sin melodia (tools/sound/terror.py, todo CC0).
	-- Panic se suma encima cuando esta cerca. Las mezcla AtmosphereController; todas estan al mismo nivel.
	ChaseTomas = {Own = "ChaseTomas", Id = "rbxassetid://1846059805", OldVolume = 2.2, OldStart = 3, Volume = 0.85, Looped = true},   -- pesado, parejo, rugidos
	ChasePete = {Own = "ChasePete", Id = "rbxassetid://9044407196", OldVolume = 1.8, OldStart = 2, Volume = 0.85, Looped = true},     -- reloj descompuesto que se calla de golpe
	ChaseCarla = {Own = "ChaseCarla", Id = "rbxassetid://9044407196", OldVolume = 1.8, OldStart = 2, Volume = 0.8, Looped = true},   -- patas por todos lados
	Panic = {Own = "Panic", Id = "rbxassetid://9043365842", Volume = 0.7, Looped = true},
	Lurk = {Own = "Lurk", Id = "rbxassetid://1846048839", OldVolume = 1.4, Volume = 0.8, Looped = true},                             -- suspenso cuando solo se asoma
	YardDread = {Own = "YardDread", Volume = 0.6, Looped = true},                                                                   -- el patio: un retumbo que no se va
	-- Cinematicas (CC0)
	IntroMusic = {Own = "IntroMusic", Id = "rbxassetid://1846048839", OldVolume = 1.2, Volume = 0.5, Looped = true},
	EndingMusic = {Own = "EndingMusic", Id = "rbxassetid://117654061589364", Volume = 0.45, Looped = true},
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
	Knock = {Own = "Knock3", Id = "rbxassetid://9116635173", Volume = 0.9, Range = 60, Duration = 2.5},  -- tres toques en madera
	KnockOne = {Own = "KnockOne", Id = "rbxassetid://9116635173", Volume = 0.9, Range = 60, Duration = 0.5},  -- un solo golpe: para los que se repiten por codigo
	PoundOne = {Own = "PoundOne", Id = "rbxassetid://9116635173", OldSpeed = 0.8, Volume = 0.9, Range = 80, Duration = 0.5},
	MetalHit = {Own = "MetalHit", Id = "rbxassetid://9116635173", OldSpeed = 0.6, Volume = 0.8, Range = 70, Duration = 0.6},
	WoodKnock = {Own = "Knock3", Id = "rbxassetid://9116635173", Volume = 0.9, Range = 60, Duration = 2.5},
	DoorPound = {Own = "KnockDoor", Id = "rbxassetid://9116635173", Volume = 0.9, Range = 80, Duration = 2.5},  -- a punetazos, seguido
	MetalKnock = {Own = "MetalKnock", Id = "rbxassetid://9116635173", OldSpeed = 0.9, Volume = 0.8, Range = 60, Duration = 2},  -- cortina o lamina
	MetalPound = {Own = "MetalPound", Id = "rbxassetid://9120805690", Volume = 0.8, Range = 80, Duration = 3},
	GlassTap = {Own = "GlassTap", Id = "rbxassetid://9116635173", OldSpeed = 1.6, Volume = 0.6, Range = 45, Duration = 1.5},  -- una una en el vidrio
	ShutterDown = {Own = "ShutterSlide", Id = "rbxassetid://121979367830736", Volume = 0.8, Range = 50, Duration = 3},
	-- Sustos
	Stinger = {Variants = {"Stinger1", "Stinger2", "Stinger3"}},
	Stinger1 = {Own = "Stinger1", Id = "rbxassetid://92700004957359", Volume = 0.8, Duration = 4},
	Stinger2 = {Own = "Stinger2", Id = "rbxassetid://92700004957359", Volume = 0.8, Duration = 4},
	Stinger3 = {Own = "Stinger3", Id = "rbxassetid://92700004957359", Volume = 0.8, Duration = 4},
	StingerLong = {Own = "StingerLong", Id = "rbxassetid://92700004957359", Volume = 0.8, Duration = 5},
	ScareHit = {Own = "Scare", Id = "rbxassetid://92700004957359", Volume = 0.8, Duration = 4},
	MetalStinger = {Own = "MetalStinger", Id = "rbxassetid://92700004957359", Volume = 0.8, Duration = 5},
	Riser = {Own = "Riser", Volume = 0.7, Duration = 4},
	-- Gritos de criatura: uno por monstruo
	TomasRoar = {Own = "TomasRoar", Id = "rbxassetid://9125685549", OldSpeed = 0.7, Volume = 1, Range = 100, Duration = 3},
	TomasDodge = {Own = "TomasDodge", Id = "rbxassetid://9113984056", OldSpeed = 0.8, Volume = 0.9, Range = 70, Duration = 2},
	PeteScream = {Own = "PeteScream", Id = "rbxassetid://9125685549", OldSpeed = 1.3, Volume = 0.8, Range = 90, Duration = 2},
	CarlaShriek = {Own = "CarlaShriek", Id = "rbxassetid://9125685549", OldSpeed = 1.6, Volume = 0.8, Range = 100, Duration = 2.5},
	GhostScream = {Own = "GhostScream", Volume = 0.6, Range = 90, Duration = 3},
	FarScream = {Own = "FarScream", Volume = 0.5, Range = 160, Duration = 6},
	-- Pasos: gente, Tomas y Carla suenan distinto
	Footstep = {Variants = {"Step1", "Step2", "Step3"}},
	Step1 = {Own = "Step1", Id = "rbxassetid://87061775498714", Volume = 0.45, Range = 30, Duration = 1},
	Step2 = {Own = "Step2", Id = "rbxassetid://87061775498714", Volume = 0.45, Range = 30, Duration = 1},
	Step3 = {Own = "Step3", Id = "rbxassetid://87061775498714", Volume = 0.45, Range = 30, Duration = 1},
	HeavyStep = {Variants = {"HeavyStep1", "HeavyStep2", "HeavyStep3"}},
	HeavyStep1 = {Own = "HeavyStep1", Id = "rbxassetid://87061775498714", OldSpeed = 0.6, Volume = 0.6, Range = 55, Duration = 1.2},
	HeavyStep2 = {Own = "HeavyStep2", Id = "rbxassetid://87061775498714", OldSpeed = 0.65, Volume = 0.6, Range = 55, Duration = 1.2},
	HeavyStep3 = {Own = "HeavyStep3", Id = "rbxassetid://87061775498714", OldSpeed = 0.7, Volume = 0.6, Range = 55, Duration = 1.2},
	SpiderSteps = {Own = "SpiderSteps", Id = "rbxassetid://9116892636", OldSpeed = 1.5, Volume = 0.8, Range = 45, Duration = 2},
	-- Voces de los monstruos y de quien se esconde
	TomasBreath = {Own = "TomasBreath", Id = "rbxassetid://9113984056", OldSpeed = 0.65, Volume = 0.7, Range = 34, Duration = 4},
	CarlaChatter = {Own = "CarlaChatter", Id = "rbxassetid://9113984056", OldSpeed = 1.4, Volume = 0.8, Range = 36, Duration = 3},
	SmilerLaugh = {Own = "PeteLaugh", Id = "rbxassetid://7491116690", Volume = 0.6, Range = 45, Duration = 3},
	PlayerBreath = {Own = "PlayerBreath", Id = "rbxassetid://9113984056", OldSpeed = 1.5, Volume = 0.4, Duration = 4},
	Whisper = {Own = "WhisperNear", Id = "rbxassetid://9126213995", Volume = 0.4, Range = 25, Duration = 4},
	-- Cosas
	BagRustle = {Own = "BagMove", Id = "rbxassetid://9117511078", Volume = 0.6, Range = 40, Duration = 2.5},  -- solo bolsas de verdad
	BinOpen = {Own = "BinOpen", Id = "rbxassetid://9120839581", Volume = 0.7, Range = 45, Duration = 2},
	BinClose = {Own = "BinClose", Id = "rbxassetid://9120839871", Volume = 0.8, Range = 45, Duration = 2},
	PaperRustle = {Own = "PaperTear", Id = "rbxassetid://9117233449", Volume = 0.6, Duration = 2},
	CustomerBell = {Own = "ShopBell", Id = "rbxassetid://9119081659", Volume = 0.5, Range = 50, Duration = 2.5},
	ShopBell = {Own = "ShopBell", Id = "rbxassetid://9119081659", Volume = 0.5, Duration = 2.5},
	CarPass = {Own = "CarPass", Id = "rbxassetid://9113732233", OldSpeed = 1.7, Volume = 0.7, Range = 90, Duration = 5},
	TapeIn = {Own = "TapeIn", Id = "rbxassetid://9114479857", Volume = 0.6, Duration = 1},
	CanRoll = {Own = "CanRoll", Id = "rbxassetid://9116892636", OldSpeed = 1.6, Volume = 0.6, Range = 40, Duration = 2},
	Zap = {Own = "Zap", Id = "rbxassetid://9125516674", Volume = 0.5, Range = 40, Duration = 1.2},
}

-- De donde sale un sonido: (ficha, id, tramo del audio propio o nil, velocidad y volumen con que se toca)
local function source(name)
	local info = Sounds.List[name]
	if info and info.Variants then
		info = Sounds.List[info.Variants[math.random(1, #info.Variants)]]
	end
	if not info then
		return nil
	end
	local cut = info.Own and AT[info.Own]
	local own = cut and ID[cut[1]]
	if own and own ~= "" then
		return info, own, {At = cut[2], Length = cut[3]}, 1, info.Volume
	end
	if not info.Id then
		return nil
	end
	return info, info.Id, nil, info.OldSpeed or 1, info.OldVolume or info.Volume
end

-- Volumen normal de un sonido (para quien lo sube y lo baja por su cuenta)
function Sounds.VolumeOf(name)
	local info, _, _, _, volume = source(name)
	return if info then volume or 0.5 else 0
end

-- Mezcla: Principal > Musica, Ambiente, Efectos, Interfaz, Voces. El servidor arma los grupos y se replican.
-- El compresor general evita que se junten varios golpes y saturen; la musica y el ambiente bajan solos cuando alguien habla.
local buses = nil
local function buildMix()
	local main = Instance.new("SoundGroup")
	main.Name = "Principal"
	for _, name in {"Musica", "Ambiente", "Efectos", "Interfaz", "Voces"} do
		local g = Instance.new("SoundGroup")
		g.Name, g.Volume, g.Parent = name, 1, main
	end
	main.Volume = 1
	local function squeeze(group, threshold, ratio, release, side)
		local c = Instance.new("CompressorSoundEffect")
		c.Threshold, c.Ratio, c.Attack, c.Release, c.GainMakeup = threshold, ratio, 0.01, release, 0
		c.SideChain = side
		c.Parent = group
	end
	squeeze(main, -10, 4, 0.2)
	squeeze(main.Musica, -30, 3, 0.4, main.Voces)
	squeeze(main.Ambiente, -30, 3, 0.4, main.Voces)
	-- Eco corto de cuarto: AtmosphereController lo prende solo bajo techo
	local room = Instance.new("ReverbSoundEffect")
	room.Name = "Cuarto"
	room.DecayTime, room.Density, room.Diffusion, room.WetLevel, room.DryLevel = 1.1, 0.7, 0.6, -14, 0
	room.Enabled = false
	room.Parent = main.Efectos
	main.Parent = SoundService
	return main
end
function Sounds.Bus(name)
	if not buses then
		buses = SoundService:FindFirstChild("Principal")
			or (if RunService:IsServer() then buildMix() else SoundService:WaitForChild("Principal", 10))
	end
	return buses and buses:FindFirstChild(name)
end
if RunService:IsServer() and RunService:IsRunning() then
	Sounds.Bus("Efectos")
end

local function busFor(info, parent)
	if info.Own and AT[info.Own] and AT[info.Own][1] == "Musica" then
		return "Musica"
	elseif info.Looped and not info.Range then
		return "Ambiente"
	end
	return if parent then "Efectos" else "Interfaz"
end

-- Lo que hace una criatura se oye apagado detras de una pared (AtmosphereController)
local MUFFLED = {TomasBreath = true, CarlaChatter = true, SmilerStatic = true, SmilerLaugh = true, SpiderSteps = true, HeavyStep1 = true,
	HeavyStep2 = true, HeavyStep3 = true, TomasRoar = true, TomasDodge = true, PeteScream = true, CarlaShriek = true}

local function make(name, parent, opts)
	local info, id, cut, speed, volume = source(name)
	if not info then
		return nil
	end
	opts = opts or {}
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.Volume = opts.Volume or volume or 0.5
	s.Looped = if opts.Looped ~= nil then opts.Looped else (info.Looped == true)
	s.PlaybackSpeed = (opts.PlaybackSpeed or 1) * speed
	if cut then
		s.PlaybackRegionsEnabled = true
		s.PlaybackRegion = NumberRange.new(cut.At, cut.At + cut.Length)
		s.LoopRegion = s.PlaybackRegion
	end
	if info.Range then
		s.RollOffMaxDistance = info.Range
		s.RollOffMinDistance = math.min(8, info.Range / 4)
		s.RollOffMode = Enum.RollOffMode.InverseTapered -- llega a cero en el borde en vez de cortarse
	end
	s.SoundGroup = Sounds.Bus(busFor(info, parent))
	if parent and MUFFLED[name] then
		CollectionService:AddTag(s, "Muffle")
	end
	s.Parent = parent or (if RunService:IsClient() then SoundService else workspace)
	return s, if cut then cut.At else info.OldStart or 0, if cut then cut.Length / s.PlaybackSpeed + 0.6 else info.Duration or 30
end

-- Baja los audios propios desde el principio: el primer golpe no puede llegar tarde (lo llama AtmosphereController)
function Sounds.Preload()
	local list = {}
	for _, id in pairs(ID) do
		local s = Instance.new("Sound")
		s.SoundId = id
		table.insert(list, s)
	end
	game:GetService("ContentProvider"):PreloadAsync(list)
end

-- Toca un sonido una vez y lo borra al terminar. Devuelve el Sound o nil.
function Sounds.Play(name, parent, opts)
	local s, from, life = make(name, parent, opts)
	if not s then
		return nil
	end
	s.Looped = false
	s.TimePosition = from
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	task.delay((opts and opts.Duration) or life, function()
		if s.Parent then
			s:Destroy()
		end
	end)
	return s
end

-- Empieza un sonido en bucle y lo devuelve para poder pararlo (s:Destroy()). Devuelve nil si no hay Id.
function Sounds.Loop(name, parent, opts)
	local s, from = make(name, parent, opts)
	if not s then
		return nil
	end
	s.Looped = true
	s.TimePosition = from
	s:Play()
	return s
end

return Sounds
