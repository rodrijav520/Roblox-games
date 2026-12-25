-- Config (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Config
-- Todos los datos del juego estan aqui para poder cambiarlos sin tocar la logica.

local Config = {}

-- Tiempos (segundos de tiempo real)
Config.NightLength = 240        -- de 10 PM a 5 AM (largo por defecto; cada noche puede traer su propio Length en Config.Nights)
Config.StartHour = 22
Config.NightHours = 7
Config.TotalNights = 5
Config.LobbyCountdown = 10
Config.TimeBetweenNights = 20
Config.IntroMaxTime = 75        -- modo rapido: lo mas que se espera a quien ve la cinematica inicial (dura unos 45 s)
Config.BriefingTime = 75        -- antes de la noche 1: tiempo para leer la carta y el cuaderno (termina antes si todos dan "Listo")
Config.MatchCountdown = 5       -- segundos parados en una plataforma del lobby antes de empezar
Config.MaxPlayers = 4
-- Plaza de espera al aire libre, lejos de la tienda. Radius: hasta donde se considera "en el lobby" (cliente y servidor).
Config.Lobby = {
	Origin = Vector3.new(0, 0, 700),
	Size = Vector3.new(200, 0, 150),
	Radius = 140,
	Slides = {
		{Title = "ALICE'S 24/7", Body = "Ms. Alice has handed you the keys to her little corner store. Just for a few nights."},
		{Title = "THE NEIGHBORS", Body = "After dark, the neighbors come to the window to buy something. You know every one of them."},
		{Title = "THE COPYCATS", Body = "Some of them are not who they say they are. A shirt, a hat, a pet. One detail is always off."},
		{Title = "THE OLD NEIGHBORS", Body = "Tomas, Pete and Carla lived on this street too. Sell to a Copycat and one of them gets in."},
	},
	HowTo = {"Check the tab book.", "Sell or shut the shutter.", "Report anomalies."},
}
-- Places del mismo experience. 0 = el mismo place de siempre. Si MatchPlaceId es otro, las partidas corren ahi
-- (servidor reservado) y LobbyPlaceId es a donde vuelven al terminar. El mismo archivo se publica en los dos.
Config.MatchPlaceId = 0
Config.LobbyPlaceId = 0
Config.ReportCooldown = 0.75    -- segundos entre reportes de un mismo jugador

-- Clientes
Config.WalkTime = 4
Config.DecisionTime = 60        -- paciencia por defecto (cada noche usa su propio Patience de Config.Nights; la falsa Ms. Alice usa esta)
Config.ImpatientAt = 0.25       -- con este pedazo de paciencia restante el cliente se queja
Config.GapMin = 6               -- respaldo: segundos entre clientes si una noche no define CustomerGap
Config.GapMax = 10
Config.MaxHeld = 2              -- productos que un jugador puede llevar a la vez
Config.DoubleOrderExtraTime = 30 -- segundos extra de paciencia en un pedido doble (2 productos)

-- Agarre de productos (StoreService valida, ProductPicker elige cual se ve)
Config.Grab = {
	Distance = 8,   -- alcance del aviso de cada producto
	Slack = 4,      -- margen del servidor por retraso de red
	Cooldown = 0.2, -- segundos entre agarres de un jugador
	Offset = 30,    -- pixeles que se separan los avisos de dos productos apilados
	LowerKey = Enum.KeyCode.G,
	LowerPad = Enum.KeyCode.ButtonY,
	-- [producto de arriba] = producto que tiene debajo en la misma repisa
	Under = {Donuts = "Bread", Cookies = "CrunchyChips", Soup = "ToiletPaper", Coffee = "ToiletPaper"},
}

-- true si el producto es el de abajo de una pila (usa otra tecla para que se vean los dos avisos)
function Config.IsLowerProduct(id)
	for _, lower in pairs(Config.Grab.Under) do
		if lower == id then
			return true
		end
	end
	return false
end

-- Anomalias: si se juntan estas sin reportar, entra Tall Tomas
Config.MaxActiveAnomalies = 3

-- Dificultad base por noche (para 1 jugador). Config.Difficulty la ajusta segun jugadores y modo de juego.
-- Length: segundos que dura la noche. Patience: segundos que espera un cliente (NO bajarla: asi gusto).
-- CustomerGap: segundos entre clientes. OpeningCalm: segundos al inicio sin cliente.
-- AnomalyStart / AnomalyGap: cuando sale la primera anomalia y cada cuanto las demas (rango al azar).
-- AnomalyBurst: probabilidad de que salga una segunda casi pegada. Lull: probabilidad de que una espera sea mucho mas larga
--   (el silencio tambien da miedo y rompe el patron "un cliente, una anomalia").
-- MaxAnomalies: con cuantas sin reportar entra un monstruo. EasyOnly: solo las marcadas Easy.
-- Path: flechas en el piso hasta el producto. Lo que cuestan los errores de cada noche esta en Config.Fines.
-- SubtleChance: que el cambio del Copycat sea dificil de ver. DoubleOrder: que pidan 2 productos.
-- Chores: tareas de la tienda que salen en la noche {min, max}. Intrusion: probabilidad de que un monstruo entre sin motivo.
-- Blackout: probabilidad de un rayo que apaga la luz unos segundos.
Config.Nights = {
	{Length = 260, Patience = 120, CustomerGap = {9, 15}, OpeningCalm = 28, AnomalyStart = {42, 60}, AnomalyGap = {34, 56},
		AnomalyBurst = 0, Lull = 0.10, MaxAnomalies = 3, EasyOnly = true, Path = true, Chores = {3, 4}, Intrusion = 0, Blackout = 0,
		CopycatChance = 0.30, Changes = {1, 1}, SubtleChance = 0.00, ChaseTime = 16, BagSpeed = 9, FirstScare = 48, DoubleOrder = 0},
	{Length = 255, Patience = 100, CustomerGap = {8, 14}, OpeningCalm = 8, AnomalyStart = {28, 44}, AnomalyGap = {27, 46},
		AnomalyBurst = 0.10, Lull = 0.12, MaxAnomalies = 3, EasyOnly = true, Path = true, Chores = {3, 5}, Intrusion = 0.25, Blackout = 0.5,
		CopycatChance = 0.35, Changes = {1, 1}, SubtleChance = 0.10, ChaseTime = 19, BagSpeed = 10, FirstScare = 55, DoubleOrder = 0.10},
	{Length = 250, Patience = 80, CustomerGap = {6, 12}, AnomalyStart = {20, 34}, AnomalyGap = {20, 38},
		AnomalyBurst = 0.18, Lull = 0.14, MaxAnomalies = 3, Path = true, Chores = {4, 5}, Intrusion = 0.40, Blackout = 0.35,
		CopycatChance = 0.38, Changes = {1, 2}, SubtleChance = 0.28, ChaseTime = 22, BagSpeed = 11, FirstScare = 35, DoubleOrder = 0.20},
	{Length = 250, Patience = 70, CustomerGap = {5, 11}, AnomalyStart = {16, 30}, AnomalyGap = {17, 33},
		AnomalyBurst = 0.24, Lull = 0.15, MaxAnomalies = 3, Path = true, Chores = {4, 6}, Intrusion = 0.50, Blackout = 0.5,
		CopycatChance = 0.42, Changes = {1, 2}, SubtleChance = 0.45, ChaseTime = 25, BagSpeed = 12, FirstScare = 50, DoubleOrder = 0.30},
	{Length = 250, Patience = 65, CustomerGap = {5, 10}, AnomalyStart = {14, 26}, AnomalyGap = {15, 30},
		AnomalyBurst = 0.30, Lull = 0.15, MaxAnomalies = 3, Path = true, Chores = {4, 6}, Intrusion = 0.60, Blackout = 0.6,
		CopycatChance = 0.46, Changes = {2, 2}, SubtleChance = 0.55, ChaseTime = 28, BagSpeed = 12.5, FirstScare = 45, DoubleOrder = 0.45, Licha = true},
}

-- Modos de juego (se elige despues de escoger cuantos juegan). Rapido = 5 noches con final. Infinito = noches sin fin.
Config.GameModes = {
	Quick = {Id = "Quick", Name = "QUICK SHIFT", Desc = "5 nights and an ending.", Nights = 5},
	Endless = {Id = "Endless", Name = "ENDLESS", Desc = "How many nights can you last?", Nights = nil},
}
Config.DefaultGameMode = "Quick"
Config.ModeVoteTime = 12        -- segundos para elegir modo; si nadie elige, el modo por defecto
Config.ArrivalWait = 40         -- segundos que la partida espera a que lleguen todos los del grupo

-- Modo infinito. Las noches 1 a 3 usan Config.Nights[1..3]; despues la dificultad sube por escalones de 3 noches
-- (4-6, 7-9, ...) hasta TierMax. Cada noche lleva 1 o 2 reglas al azar (Modifiers) sin repetir las de la noche anterior.
-- Cada 5 noches hay una noche especial. Mult multiplica valores de la noche; Set los fija.
Config.Endless = {
	TierNights = 3, TierMax = 6, SpecialEvery = 5, TwoModifiersFrom = 7,
	NightBonus = 5, NightBonusPerTier = 1,    -- monedas por noche superada (las multas suben en Config.Fines)
	Modifiers = {
		{Id = "Restless", Name = "Restless store", Desc = "Things won't stay where you left them.", Mult = {AnomalyGap = 0.72}},
		{Id = "RushHour", Name = "Rush hour", Desc = "The whole street is hungry tonight.", Mult = {CustomerGap = 0.6}},
		{Id = "Storm", Name = "Thunderstorm", Desc = "The lights won't hold.", Set = {Blackout = 1, Weather = "Heavy"}, Blackouts = 3},
		{Id = "Fog", Name = "Thick fog", Desc = "You won't see them until they're close.", Set = {Weather = "Fog"}},
		{Id = "Lookalikes", Name = "Lookalikes", Desc = "Trust the book, not your eyes.", Mult = {CopycatChance = 1.3}},
		{Id = "Visitor", Name = "Uninvited", Desc = "Someone is already on the way.", Set = {Intrusion = 1}},
		{Id = "WeakBattery", Name = "Weak batteries", Desc = "Save your light.", Battery = 0.6},
		{Id = "Inventory", Name = "Inventory night", Desc = "Ms. Alice left a long list.", ChoresAdd = 3},
		{Id = "Quiet", Name = "Too quiet", Desc = "Almost nothing happens. Almost.", Mult = {AnomalyGap = 1.35}, Set = {Lull = 0.4, Intrusion = 0.8}},
	},
	Specials = {
		{Id = "Twins", Name = "Double shift", Desc = "Twice the line, half the honesty.", Mult = {CustomerGap = 0.75, CopycatChance = 1.25}},
		{Id = "Dark", Name = "Lights out", Desc = "The power company gave up on us.", Dim = true, Set = {Blackout = 1}, Blackouts = 2},
		{Id = "Hunt", Name = "The hunt", Desc = "They all know the way in now.", Set = {Intrusion = 1}, Intrusions = 2},
	},
}

-- Tareas de la tienda entre clientes (ChoreService). Time = segundos manteniendo el boton. Coins al terminar.
Config.Chores = {
	{Id = "Mop", Name = "Mop the spill", Time = 2.5, Coins = 2},
	{Id = "Restock", Name = "Restock the shelf", Time = 2, Coins = 1},
	{Id = "Trash", Name = "Take the trash to the back", Time = 1.5, Coins = 2, Outdoor = true},
	{Id = "Coffee", Name = "Start the coffee", Time = 1.5, Coins = 1},
	{Id = "Lamp", Name = "Tap the loose lamp", Time = 1.5, Coins = 1},
	{Id = "Phone", Name = "Answer the phone", Time = 1, Coins = 1},
	{Id = "Window", Name = "Wipe the window", Time = 2.5, Coins = 1},
	{Id = "Freezer", Name = "Close the freezer", Time = 1, Coins = 1},
	{Id = "Ice", Name = "Restock the ice", Time = 1.5, Coins = 2, Outdoor = true},
	{Id = "Delivery", Name = "Bring in the delivery", Time = 1.5, Coins = 2, Outdoor = true},
	{Id = "Meter", Name = "Reset the power meter", Time = 2, Coins = 1, Outdoor = true},
}

-- Tareas del patio por noche (nunca dos seguidas): la primera noche FirstNight, despues entre Min y Max
Config.OutdoorChores = {FirstNight = 1, Min = 1, Max = 2}

-- Imagenes propias de manchas (docs/modelos/tex, hechas con gen.py). Con "" se arman con piezas; al subirlas a Roblox
-- se pone aqui su rbxassetid://.
Config.Textures = {
	Spill = "",     -- derrame de soda
	Puddle = "",    -- agua oscura que gotea del techo
	Footprint = "", -- pisada de lodo (punta hacia arriba de la imagen)
}

-- Nombres que ve el jugador. Por dentro los ids no cambian (MrBag, Smiler, Listener).
Config.Monsters = {
	-- Does y Leave son la ficha de la pestana de monstruos del cuaderno; si cambia la regla en su servicio, cambiarla aqui
	MrBag = {Name = "Tall Tomas", Hint = "Keep your light on him. He dodges, so follow him. No battery? Shut a door and hold it.",
		Does = "He goes after whoever is closest. Light slows him down, but then he bolts for the dark.",
		Leave = "Follow him with your flashlight until he has had enough. What he already took still counts."},
	Smiler = {Name = "Peekaboo Pete", Hint = "He only moves when nobody looks. Fix the fuse box and he leaves.",
		Does = "He freezes while someone looks at him. Look away and he gets closer.",
		Leave = "Fix the fuse box. Keep your eyes on him while you walk there."},
	Listener = {Name = "Creaky Carla", Hint = "She can't see you, only hear you. Stand still and she leaves on her own.",
		Does = "She is blind and hunts by sound: steps, the flashlight click, grabbing things. She also uses the ceiling.",
		Leave = "Stand still, even when she gets in your face. After 10 seconds without a sound, she leaves."},
}
Config.MonsterOrder = {"MrBag", "Smiler", "Listener"}
Config.MonsterSafe = "Shut yourself in the storeroom or the cooler, then hold the door until they give up."
Config.MonsterWhy = "They get in when you sell to a Copycat or let changes pile up. Some nights they just show up."
function Config.MonsterName(kind)
	local m = Config.Monsters[kind]
	return if m then m.Name else "Something"
end
Config.LichaAt = 0.8            -- en la noche 5, a que parte de la noche llega la falsa "Ms. Alice"

-- Tall Tomas
Config.MrBag = {
	CatchDistance = 3.4,
	WindowTime = 1.6,           -- segundos que se asoma en la ventanilla antes de entrar
	FinaleChaseTime = 35,
	FinaleSpeed = 14,
}

-- Luz de la tienda (1 = a plena luz). Baja de Start a End durante la noche, y PerNight mas en cada noche.
Config.Light = {Start = 0.3, End = 0.2, PerNight = 0.015, Min = 0.13, Chase = 0.38}

-- Oscuridad. La niebla es casi negra: lo que esta a pocos metros se ve y lo del fondo se pierde. Night y Hunt (con un monstruo
-- adentro) son que tan espesa es. Halo = luz tenue que acompana a cada jugador en su propia pantalla.
Config.Dark = {
	Night = 0.36, Hunt = 0.56,
	-- Luz que hay donde no llega ninguna lampara, con un monstruo adentro. En celular un poco mas: la pantalla es chica
	Ambient = Color3.fromRGB(7, 8, 13), AmbientTouch = Color3.fromRGB(15, 16, 24),
	-- Las lamparas se apagan con la distancia a cada jugador: enteras hasta Near, y desde Far quedan en Floor
	Lamps = {Night = {Near = 14, Far = 36, Floor = 0.3}, Hunt = {Near = 5, Far = 20, Floor = 0}},
	Fog = Color3.fromRGB(15, 18, 26), FogDecay = Color3.fromRGB(7, 9, 14),
	Halo = {Color = Color3.fromRGB(196, 208, 236), Range = 15, Night = 0.25, Hunt = 0.7},
	Creature = {
		Far = 26, Near = 9,           -- studs: mas lejos que Far solo se ve la cara; a Near ya se ve entero
		FaceOut = 1.5, FaceRange = 4.5, FaceFar = 1.6, FaceNear = 2.4,
		Rim = 1.7, RimRange = 10, RimBack = 2.8, RimColor = Color3.fromRGB(140, 172, 230),
		Colors = {Tomas = Color3.fromRGB(226, 234, 255), Pete = Color3.fromRGB(214, 246, 222), Carla = Color3.fromRGB(255, 232, 200)},
	},
}

-- Aguantar la puerta de la bodega o del cuarto frio (DoorSiege). Barra de 0 a 1: a cero, entra.
Config.Siege = {
	Start = 0.8, Time = 11, TimePerNight = 0.8, MaxTime = 15, -- segundos que hay que aguantar
	Tap = 0.036,                 -- lo que sube cada toque
	DrainPerNight = 0.012,
	Tomas = {Drain = 0.085, Slam = 0.17, Every = {2.1, 3.2}},
	Pete = {Drain = 0.135, Slam = 0.07, Every = {2.6, 4}},
	Carla = {Listen = {1.9, 2.9}, Rest = {1.6, 2.4}, Grace = 0.55, Slam = 0.34, Recover = 0.06},
	BrokenTime = 6,              -- segundos sin poder volver a cerrar
	BreakGrace = 1.8,            -- segundos sin que lo atrapen cuando la revienta
}

-- Sustos sueltos de la noche (Dread): segundos entre uno y otro, y probabilidad de susto al salir al patio
Config.Dread = {Gap = {26, 50}, FasterPerNight = 3, Outdoor = 0.8, Silhouette = 0.45}
-- Patio (YardScares): segundos afuera para el primer suceso, para pasar al nivel 2 y al 3 (el porton), espera entre uno y
-- otro, y cuanto tiene que quedarse adentro alguien para que su cuenta vuelva a cero
Config.YardWatch = {First = 4, Tiers = {18, 48}, Gap = {9, 18}, Forget = 9}
-- Luz del patio (YardClient): vaiven de la lampara en grados, segundos entre fallas del neon y entre carros que pasan,
-- y que tan seguido el neon se queda en "LIE"
Config.Yard = {LampSwing = 7, NeonEvery = {9, 22}, NeonLieChance = 0.45, CarEvery = {22, 46}}
Config.ResumeTime = 3.5          -- respiro despues de una persecucion antes de que todo siga

-- Linterna
Config.Flashlight = {
	Battery = 14,               -- segundos de luz por noche
	Range = 22,
	Cone = 0.72,                -- coseno del angulo del cono (mas alto = mas angosto)
}

-- Monedas. Meta: unas 150 a 165 por partida rapida completa jugando normal (tools/economy_sim.py hace la cuenta)
Config.Rewards = {
	GoodSale = 3,
	DoubleSaleBonus = 1,        -- extra por entregar un pedido doble completo
	CaughtCopycat = 3,
	ReportOk = 1.5,             -- se acumula la fraccion; en pantalla y al cobrar son enteros
	NightSurvived = 5,
	LichaCaught = 10,
	NightFloor = 15,            -- paga minima por noche superada si el equipo trabajo (antes del multiplicador)
	TeamScale = {1, 0.9, 0.82, 0.76}, -- por jugadores: todos cobran lo del equipo, y entre mas son mas pasa
}

-- Multas por noche (noches 1 a 5). IgnoredNeighbor sale de las monedas del equipo; las demas, de quien se equivoco.
-- Caught se cobra una sola vez por noche a cada jugador, aunque reviva y lo vuelvan a atrapar.
-- En infinito se usa la columna de la dificultad de la noche y desde el escalon 3 suben 1 por escalon, con tope.
Config.Fines = {
	PerNight = {
		FalseReport = {1, 3, 3, 4, 4},
		WrongShutter = {3, 5, 5, 6, 6},
		IgnoredNeighbor = {2, 3, 3, 4, 4},
		CopycatSold = {0, 4, 5, 6, 6},
		Caught = {0, 3, 3, 4, 4},
	},
	EndlessExtraMax = 2,
}

-- Insignias de Roblox (server/Modules/Badges), creadas el 25 dic 2026
Config.Badges = {FirstShift = 3937179727253878, FullWeek = 2771467441570714, SharpEye = 669922935348060, SeenThrough = 4424922862302540, Rooftop = 862122403481294}
Config.DataStoreName = "DTN_Players_v1"

---------------------------------------------------------------------
-- Monetizacion. Los ids se crean en Creator Dashboard despues de publicar (ver docs/MONETIZATION.md).
-- Con id 0 el boton dice "Coming soon" y no pasa nada (en Studio simula la compra para probar).
---------------------------------------------------------------------
Config.Monetization = {
	Passes = {VIP = 2130558998, ProFlashlight = 2130247115, GuardDog = 2128638889},
	Products = {ExtraLife = 3750064027, ReviveFriend = 3750064036, Coins500 = 3750064049, Coins1500 = 3750064054, Coins5000 = 3750064064, Boost2x = 3750064041},
	CoinPacks = {Coins500 = 500, Coins1500 = 1500, Coins5000 = 5000},
	StudioTest = true,          -- en Studio, un id en 0 simula la compra gratis (en el juego publicado nunca)
	ExtraLifeOffer = 8,         -- segundos que dura el ofrecimiento al ser atrapado (y la gracia si caen todos)
	PurchaseWaitMax = 45,       -- tope de espera mientras Roblox muestra la ventana de compra
	ReviveShield = 8,           -- segundos sin poder ser atrapado despues de revivir
	Boost2xSeconds = 1800,      -- duracion del impulso 2x monedas
	VipFlashColor = Color3.fromRGB(255, 205, 80),
	ProFlashlight = {BatteryBonus = 0.5, ConeWider = 0.08, RangeBonus = 4},
	DailyBatteryBonus = 0.25,   -- premio diario "Extra battery" (una noche)
	Dog = {GrowlAfter = 10},    -- segundos que una anomalia debe llevar sin reportar para que el perro gruña
	CameraUsesPerNight = 1,     -- mejora "Gate Camera" (monedas)
	SaleCheckEvery = 300,       -- cada cuanto se pregunta a Roblox que esta a la venta (30 s si fallo la consulta)
	SupplyMax = 9,              -- cuantos se pueden guardar de cada consumible
	Supplies = {                -- lo que hace cada consumible
		BatteryBonus = 0.4,
		CoffeeSpeed = 1.12,
		SlippersNoise = 0.6,    -- caminar suena 40% menos (Creaky Carla)
		CandyPatience = 1.2,    -- para todo el equipo; no se suma si dos la llevan
		MagnifierUses = 3,
	},
	QuickHands = 0.7,           -- mejora: las tareas duran esto
	PocketsMax = 3,             -- mejora: productos en la mano
	TipJar = 0.1,               -- mejora: monedas de mas
}

-- Recompensa diaria: 7 dias. Si se salta un dia (UTC), vuelve al dia 1.
Config.DailyRewards = {
	{Type = "Coins", Amount = 30, Label = "30 Coins"},
	{Type = "Coins", Amount = 40, Label = "40 Coins"},
	{Type = "Tips", Amount = 1, Label = "+10% tips", Desc = "One night. 10% more coins at the end of the shift."},
	{Type = "Coins", Amount = 60, Label = "60 Coins"},
	{Type = "Battery", Amount = 1, Label = "Extra battery", Desc = "One night. +25% flashlight battery."},
	{Type = "ExtraLife", Amount = 1, Label = "Extra Life", Desc = "Come back once after Tall Tomas gets you."},
	{Type = "Coins", Amount = 100, Label = "100 Coins + Extra Life", Extra = "ExtraLife"},
}

-- Tienda. Una partida rapida normal deja unas 150 a 165 monedas: los precios se piensan en partidas.
-- El dibujo de cada articulo se busca por su Id en las laminas de BookArt; Icon es el respaldo.
Config.Shop = {
	-- Consumibles de una noche. Se guardan como contador en Boosts[Key]. Auto = se gasta uno solo al empezar la noche
	-- (si el jugador no lo apago en la tienda). Los demas se gastan al usarlos.
	Supplies = {
		{Id = "SupplySlippers", Key = "SupplySlippers", Name = "Quiet Slippers", Desc = "Your steps are 40% quieter for Creaky Carla.", Price = 15, Auto = true},
		{Id = "SupplyBattery", Key = "SupplyBattery", Name = "Fresh Batteries", Desc = "+40% flashlight battery for one night.", Price = 20, Auto = true, Icon = "light"},
		{Id = "SupplyCoffee", Key = "SupplyCoffee", Name = "Strong Coffee", Desc = "Walk 12% faster for one night.", Price = 20, Auto = true},
		{Id = "SupplyCandy", Key = "SupplyCandy", Name = "Candy Jar", Desc = "Neighbors wait 20% longer. Helps the whole team.", Price = 25, Auto = true},
		{Id = "SupplyMagnifier", Key = "SupplyMagnifier", Name = "Magnifying Glass", Desc = "3 uses in one night. Points to the closest anomaly.", Price = 35, Icon = "report"},
		{Id = "SupplyLife", Key = "ExtraLives", Name = "Extra Life", Desc = "Come back when a monster catches you. One per night.", Price = 460},
	},
	-- Mejoras con monedas del juego
	BatteryUpgrades = {
		{Id = "Battery1", Name = "Spare Batteries I", Desc = "+15% flashlight battery", Price = 120, Icon = "light", Bonus = 0.15},
		{Id = "Battery2", Name = "Spare Batteries II", Desc = "+15% flashlight battery", Price = 260, Icon = "light", Bonus = 0.15, Requires = "Battery1"},
		{Id = "Battery3", Name = "Spare Batteries III", Desc = "+15% flashlight battery", Price = 440, Icon = "light", Bonus = 0.15, Requires = "Battery2"},
	},
	Upgrades = {
		{Id = "Bell", Name = "Door Bell", Desc = "A bell rings when a neighbor reaches the window.", Price = 120},
		{Id = "GateCamera", Name = "Gate Camera", Desc = "Press C once per night to see who is at the gate.", Price = 220, Icon = "camera"},
		{Id = "GateCamera2", Name = "Spare Film", Desc = "Use the Gate Camera twice per night.", Price = 280, Requires = "GateCamera", Icon = "camera"},
		{Id = "Excuse", Name = "Good Excuse", Desc = "Your first mistake each night costs no coins.", Price = 250},
		{Id = "QuickHands", Name = "Quick Hands", Desc = "Store tasks take 30% less time.", Price = 390, Icon = "task"},
		{Id = "Pockets", Name = "Deep Pockets", Desc = "Carry 3 products instead of 2.", Price = 550},
		{Id = "TipJar", Name = "Tip Jar", Desc = "+10% coins every night, forever.", Price = 1000, Icon = "coin"},
	},
	Cosmetics = {
		{Id = "FlashRed", Slot = "FlashColor", Name = "Red Flashlight", Price = 120, Color = Color3.fromRGB(255, 120, 110)},
		{Id = "FlashBlue", Slot = "FlashColor", Name = "Blue Flashlight", Price = 120, Color = Color3.fromRGB(140, 180, 255)},
		{Id = "FlashGreen", Slot = "FlashColor", Name = "Green Flashlight", Price = 120, Color = Color3.fromRGB(150, 255, 160)},
		{Id = "FlashPurple", Slot = "FlashColor", Name = "Purple Flashlight", Price = 120, Color = Color3.fromRGB(200, 150, 255)},
		{Id = "FlashGold", Slot = "FlashColor", Name = "Golden Flashlight", Price = 0, Color = Color3.fromRGB(255, 205, 80), Pass = "VIP"},
		{Id = "FlashOrange", Slot = "FlashColor", Name = "Orange Flashlight", Price = 120, Color = Color3.fromRGB(255, 170, 90)},
		{Id = "FlashPink", Slot = "FlashColor", Name = "Pink Flashlight", Price = 120, Color = Color3.fromRGB(255, 150, 205)},
		{Id = "FlashIce", Slot = "FlashColor", Name = "Ice Flashlight", Price = 160, Color = Color3.fromRGB(170, 245, 255)},
		-- Rainbow = la linterna cambia de color sola (la arma PlayerService.buildFlashlight); Color es el de arranque
		{Id = "FlashRainbow", Slot = "FlashColor", Name = "Rainbow Flashlight", Price = 1300, Color = Color3.fromRGB(255, 150, 150), Rainbow = true},
		{Id = "CapBlack", Slot = "Hat", Name = "Black Cap", Price = 80, Color = Color3.fromRGB(28, 28, 32)},
		{Id = "CapRed", Slot = "Hat", Name = "Red Cap", Price = 80, Color = Color3.fromRGB(160, 36, 32)},
		{Id = "CapGreen", Slot = "Hat", Name = "Green Cap", Price = 80, Color = Color3.fromRGB(40, 110, 62)},
		{Id = "CapBlue", Slot = "Hat", Name = "Blue Cap", Price = 80, Color = Color3.fromRGB(44, 96, 168)},
		{Id = "CapYellow", Slot = "Hat", Name = "Yellow Cap", Price = 80, Color = Color3.fromRGB(222, 176, 48)},
		{Id = "CapPink", Slot = "Hat", Name = "Pink Cap", Price = 80, Color = Color3.fromRGB(222, 118, 164)},
		{Id = "CapPurple", Slot = "Hat", Name = "Purple Cap", Price = 80, Color = Color3.fromRGB(104, 62, 140)},
		{Id = "CapWhite", Slot = "Hat", Name = "White Cap", Price = 120, Color = Color3.fromRGB(236, 234, 226)},
		{Id = "CapGuard", Slot = "Hat", Name = "Night Guard Cap", Price = 220, Color = Color3.fromRGB(30, 44, 80)},
		{Id = "VestGreen", Slot = "Uniform", Name = "Employee Vest", Price = 180, Color = Color3.fromRGB(46, 120, 70)},
		{Id = "VestNavy", Slot = "Uniform", Name = "Night Shift Uniform", Price = 240, Color = Color3.fromRGB(34, 48, 84)},
		{Id = "VestOrange", Slot = "Uniform", Name = "Hi-Vis Vest", Price = 290, Color = Color3.fromRGB(230, 120, 30)},
		-- Mascotas companeras (Assets.PetsReal.<Pet>): solo apariencia. Perch = va en el hombro.
		{Id = "PetCat", Slot = "Companion", Name = "Shop Cat", Desc = "Follows you everywhere.", Price = 440, Pet = "Cat"},
		{Id = "PetBird", Slot = "Companion", Name = "Parakeet", Desc = "Rides on your shoulder.", Price = 550, Pet = "Bird", Perch = true},
		{Id = "PetDog", Slot = "Companion", Name = "Stray Dog", Desc = "Follows you everywhere.", Price = 660, Pet = "Dog"},
		-- Titulos sobre la cabeza. Color = tono de la placa.
		{Id = "TitleNewHire", Slot = "Title", Name = "New Hire", Price = 50, Color = Color3.fromRGB(92, 98, 104)},
		{Id = "TitleNightOwl", Slot = "Title", Name = "Night Owl", Price = 120, Color = Color3.fromRGB(44, 58, 104)},
		{Id = "TitleHunter", Slot = "Title", Name = "Copycat Hunter", Price = 280, Color = Color3.fromRGB(116, 34, 30)},
		{Id = "TitleEmployee", Slot = "Title", Name = "Employee of the Month", Price = 550, Color = Color3.fromRGB(34, 88, 58)},
		{Id = "TitleManager", Slot = "Title", Name = "Store Manager", Price = 1100, Color = Color3.fromRGB(122, 84, 22)},
	},
	-- Robux. Key = clave en Config.Monetization.Passes o Products. El paquete de 5,000 ya no se vende; su id sigue en
	-- Monetization solo para entregar un recibo viejo.
	Robux = {
		{Key = "VIP", Kind = "Pass", Name = "VIP", Desc = "2x coins forever, a VIP tag and a golden flashlight.", Price = 299},
		{Key = "GuardDog", Kind = "Pass", Name = "Guard Dog", Desc = "A dog follows you and growls once a night when something in the store has changed.", Price = 149},
		{Key = "ProFlashlight", Kind = "Pass", Name = "Pro Flashlight", Desc = "+50% battery and a wider beam.", Price = 149},
		{Key = "ExtraLife", Kind = "Product", Name = "Extra Life", Desc = "Come back right away when a monster catches you. One per night.", Price = 39},
		{Key = "ReviveFriend", Kind = "Product", Name = "Revive a Friend", Desc = "Bring back a teammate who was caught.", Price = 49},
		{Key = "Boost2x", Kind = "Product", Name = "2x Coins (30 min)", Desc = "Double coins for 30 minutes.", Price = 49},
		{Key = "Coins500", Kind = "Product", Name = "500 Coins", Desc = "A small pile of coins.", Price = 49, Coins = 500},
		{Key = "Coins1500", Kind = "Product", Name = "1,500 Coins", Desc = "A bag of coins.", Price = 129, Coins = 1500},
	},
}

-- Indice por id de todo lo que se compra con monedas
Config.Shop.Items = {}
for _, group in ipairs({Config.Shop.Supplies, Config.Shop.BatteryUpgrades, Config.Shop.Upgrades, Config.Shop.Cosmetics}) do
	for _, item in ipairs(group) do
		Config.Shop.Items[item.Id] = item
	end
end

-- Colores con nombre (el cuaderno muestra el nombre)
Config.Colors = {
	Orange = Color3.fromRGB(230, 126, 34),
	Purple = Color3.fromRGB(142, 68, 173),
	Green = Color3.fromRGB(39, 174, 96),
	Pink = Color3.fromRGB(232, 120, 170),
	Blue = Color3.fromRGB(52, 120, 219),
	Red = Color3.fromRGB(192, 57, 43),
	Yellow = Color3.fromRGB(241, 196, 15),
	Navy = Color3.fromRGB(30, 50, 90),
	Black = Color3.fromRGB(30, 30, 30),
	Gray = Color3.fromRGB(127, 140, 141),
	White = Color3.fromRGB(236, 240, 241),
	Brown = Color3.fromRGB(110, 70, 40),
}

Config.ShirtColors = {"Orange", "Purple", "Green", "Pink", "Blue", "Red", "Yellow", "White"}
Config.PantsColors = {"Navy", "Black", "Gray", "White", "Brown"}
Config.Pets = {"None", "Cat", "Dog", "Bird"}

-- Productos. Id = nombre de la pieza en Workspace > Store > Products
Config.Products = {
	{Id = "BubbleSoda", Name = "Bubble Soda", Location = "Shelf"},
	{Id = "Donuts", Name = "Donuts", Location = "Shelf"},
	{Id = "Eggs", Name = "Eggs", Location = "Cooler"},
	{Id = "CrunchyChips", Name = "Crunchy Chips", Location = "Shelf"},
	{Id = "Bread", Name = "White Bread", Location = "Shelf"},
	{Id = "Cookies", Name = "Choco Cookies", Location = "Shelf"},
	{Id = "Coffee", Name = "Morning Coffee", Location = "Storeroom"},
	{Id = "Milk", Name = "Milk", Location = "Cooler"},
	{Id = "Soup", Name = "Tomato Soup", Location = "Storeroom"},
	-- Ronda 7 (Price = precio de etiqueta en dolares, solo informativo)
	{Id = "OrangeJuice", Name = "Orange Juice", Location = "Cooler", Price = 3.25},
	{Id = "FrozenPizza", Name = "Frozen Pizza", Location = "Cooler", Price = 6.99},
	{Id = "ToiletPaper", Name = "Toilet Paper", Location = "Storeroom", Price = 4.50},
	{Id = "PeanutButter", Name = "Peanut Butter", Location = "Shelf", Price = 3.75},
}

-- Cosas que la tienda NO vende (solo las pide un Copycat)
Config.FakeProducts = {"Blue Moon Juice", "Glow Gum", "Square Eggs", "Invisible Bread", "A Bag of Bags",
	"Moon Cheese", "Left-Handed Spoons", "Whispering Water", "Bottled Fog", "Canned Thunder", "A Spare Shadow",
	"Dehydrated Water", "Half a Hole", "A Pound of Quiet", "Tomorrow's Milk", "Someone Else's Keys", "Warm Ice"}

-- Lo que pide un Copycat ademas de su compra (cambio "Request"): entrar o un favor. Un vecino de verdad nunca lo hace.
Config.CopycatRequests = {
	"Could you open the gate? I only want to warm my hands.",
	"Let me in for a second. I promise to use the door.",
	"Could you turn the sign to closed? Closed forever.",
	"Turn the lights off, please. They bother me.",
	"Could you tell the clock to stop? It's so loud.",
	"How many fingers do people have? I put on six.",
	"Am I smiling right? I've been practicing.",
	"Do you sell names? Mine ran out.",
	"Could you ring the bell again? I like the bell.",
	"Say my name three times. It helps me remember it.",
	"Do the cans still talk at night? They used to.",
	"Can I borrow your face? Your uniform, I mean.",
}

-- Vecinos (las paginas del cuaderno). Order y Order2 = lo unico que piden: uno de los dos, o ambos en un pedido doble.
Config.Neighbors = {
	{Id = "MrTony", Name = "Mr. Tony", Skin = Color3.fromRGB(198, 140, 100),
		Shirt = "Orange", Pants = "Navy", Glasses = false, Hat = true, Pet = "None", Order = "Donuts", Order2 = "Coffee", Owes = 15},
	{Id = "MrsMartha", Name = "Mrs. Martha", Skin = Color3.fromRGB(230, 190, 150),
		Shirt = "Purple", Pants = "Black", Glasses = true, Hat = false, Pet = "Cat", Order = "Eggs", Order2 = "Bread", Owes = 0},
	{Id = "Louie", Name = "Louie", Skin = Color3.fromRGB(170, 110, 75),
		Shirt = "Green", Pants = "Gray", Glasses = false, Hat = true, Pet = "Dog", Order = "CrunchyChips", Order2 = "OrangeJuice", Owes = 5},
	{Id = "MrsRose", Name = "Mrs. Rose", Skin = Color3.fromRGB(215, 160, 120),
		Shirt = "Pink", Pants = "White", Glasses = true, Hat = false, Pet = "None", Order = "Milk", Order2 = "Cookies", Owes = 30},
	{Id = "MrJoe", Name = "Mr. Joe", Skin = Color3.fromRGB(150, 100, 70),
		Shirt = "Blue", Pants = "Brown", Glasses = false, Hat = false, Pet = "Dog", Order = "Coffee", Order2 = "Donuts", Owes = 20},
	{Id = "MissJune", Name = "Miss June", Skin = Color3.fromRGB(225, 175, 135),
		Shirt = "Yellow", Pants = "Navy", Glasses = true, Hat = true, Pet = "None", Order = "Bread", Order2 = "Eggs", Owes = 10},
	{Id = "Ned", Name = "Ned", Skin = Color3.fromRGB(185, 125, 85),
		Shirt = "Red", Pants = "Black", Glasses = false, Hat = false, Pet = "None", Order = "BubbleSoda", Order2 = "FrozenPizza", Owes = 0},
	{Id = "MrsTheresa", Name = "Mrs. Theresa", Skin = Color3.fromRGB(205, 150, 110),
		Shirt = "Green", Pants = "Brown", Glasses = true, Hat = false, Pet = "Cat", Order = "Soup", Order2 = "Bread", Owes = 25},
	{Id = "MrBob", Name = "Mr. Bob", Skin = Color3.fromRGB(160, 105, 70),
		Shirt = "White", Pants = "Navy", Glasses = false, Hat = true, Pet = "Bird", Order = "Coffee", Order2 = "PeanutButter", Owes = 40},
	{Id = "Penny", Name = "Penny", Skin = Color3.fromRGB(235, 195, 160),
		Shirt = "Pink", Pants = "Navy", Glasses = false, Hat = true, Pet = "Bird", Order = "Cookies", Order2 = "Milk", Owes = 5},
	{Id = "ProfRay", Name = "Professor Ray", Skin = Color3.fromRGB(195, 135, 95),
		Shirt = "Blue", Pants = "Gray", Glasses = true, Hat = false, Pet = "None", Order = "Bread", Order2 = "Coffee", Owes = 0},
	{Id = "GrandpaGus", Name = "Grandpa Gus", Skin = Color3.fromRGB(175, 120, 85),
		Shirt = "Yellow", Pants = "Brown", Glasses = true, Hat = true, Pet = "Dog", Order = "Donuts", Order2 = "Milk", Owes = 50},
	-- Ronda 7: ocho vecinos mas (el aspecto de cada uno esta en NeighborRig.STYLES)
	{Id = "MsDiana", Name = "Ms. Diana", Skin = Color3.fromRGB(118, 78, 56),
		Shirt = "Red", Pants = "Gray", Glasses = true, Hat = false, Pet = "Dog", Order = "OrangeJuice", Order2 = "Soup", Owes = 15},
	{Id = "MrHank", Name = "Mr. Hank", Skin = Color3.fromRGB(96, 62, 44),
		Shirt = "Green", Pants = "Navy", Glasses = false, Hat = true, Pet = "None", Order = "PeanutButter", Order2 = "Milk", Owes = 45},
	{Id = "Lily", Name = "Lily", Skin = Color3.fromRGB(240, 205, 175),
		Shirt = "White", Pants = "Black", Glasses = false, Hat = true, Pet = "Cat", Order = "OrangeJuice", Order2 = "Cookies", Owes = 5},
	{Id = "Sam", Name = "Sam", Skin = Color3.fromRGB(222, 168, 128),
		Shirt = "Purple", Pants = "Gray", Glasses = true, Hat = false, Pet = "Dog", Order = "FrozenPizza", Order2 = "BubbleSoda", Owes = 10},
	{Id = "MrsChen", Name = "Mrs. Chen", Skin = Color3.fromRGB(232, 196, 150),
		Shirt = "Orange", Pants = "Brown", Glasses = true, Hat = false, Pet = "Bird", Order = "ToiletPaper", Order2 = "Eggs", Owes = 0},
	{Id = "DrPatel", Name = "Dr. Patel", Skin = Color3.fromRGB(150, 104, 72),
		Shirt = "Blue", Pants = "Black", Glasses = true, Hat = false, Pet = "None", Order = "PeanutButter", Order2 = "OrangeJuice", Owes = 0},
	{Id = "MrOmar", Name = "Mr. Omar", Skin = Color3.fromRGB(176, 122, 86),
		Shirt = "Red", Pants = "Navy", Glasses = false, Hat = true, Pet = "Bird", Order = "FrozenPizza", Order2 = "Soup", Owes = 35},
	{Id = "GrannyMae", Name = "Granny Mae", Skin = Color3.fromRGB(238, 205, 178),
		Shirt = "Pink", Pants = "Gray", Glasses = true, Hat = true, Pet = "Cat", Order = "ToiletPaper", Order2 = "Cookies", Owes = 20},
	-- Ronda 9
	{Id = "MrFrank", Name = "Mr. Frank", Skin = Color3.fromRGB(212, 158, 118), Shirt = "White", Pants = "Gray", Glasses = true, Hat = true, Pet = "Dog", Order = "Bread", Order2 = "Soup", Owes = 25},
	{Id = "NurseKim", Name = "Nurse Kim", Skin = Color3.fromRGB(224, 180, 140), Shirt = "Blue", Pants = "White", Glasses = false, Hat = false, Pet = "None", Order = "Soup", Order2 = "CrunchyChips", Owes = 0},
	{Id = "Rico", Name = "Rico", Skin = Color3.fromRGB(168, 116, 80), Shirt = "Orange", Pants = "Black", Glasses = false, Hat = true, Pet = "None", Order = "CrunchyChips", Order2 = "FrozenPizza", Owes = 10},
	{Id = "MrsDolores", Name = "Mrs. Dolores", Skin = Color3.fromRGB(190, 138, 100), Shirt = "Yellow", Pants = "Gray", Glasses = true, Hat = false, Pet = "Bird", Order = "Cookies", Order2 = "ToiletPaper", Owes = 15},
}

-- La visita final de la noche 5. No tiene pagina: Ms. Alice nunca viene de noche.
Config.Licha = {
	Id = "Licha", Name = "Ms. Alice", Special = "Licha", Skin = Color3.fromRGB(210, 160, 120),
	Shirt = "Brown", Pants = "Black", Glasses = false, Hat = false, Pet = "None",
	Line = "Hi sweetie, it's me, Ms. Alice. I forgot my keys. Could you open the gate for me?",
}

-- Finales posibles de la noche 5 (uno al azar por partida). At = a que parte de la noche llega la falsa Ms. Alice.
-- Line: lo que pide. Impatient: lo que dice al perder la paciencia. Clue: la pista que la delata, unos segundos despues.
-- EndNote: la nota de Ms. Alice que queda en el mostrador si se gana la partida.
Config.LichaVariants = {
	{Id = "Keys", At = 0.80,
		Line = "Hi sweetie, it's me, Ms. Alice. I forgot my keys. Could you open the gate for me?",
		Impatient = "Sweetie, it's freezing. Please open the gate.",
		Clue = "Don't bother with the tab book, sweetie. Just open the gate.",
		EndNote = {Title = "Note on the counter",
			Text = "You made it to morning. I knew you would.\n\nThe real keys were under the register all along. Lock up when you leave, and never open the gate for anyone who says they're me.\n\n- Alice"}},
	{Id = "Lost", At = 0.66,
		Line = "Sweetie, it's Ms. Alice. My car broke down and my phone is dead. Could you let me in to call someone?",
		Impatient = "Please, sweetie. It's so cold out here.",
		Clue = "And could you turn that flashlight off? It hurts my eyes.",
		EndNote = {Title = "Torn page",
			Text = "If you shut the gate on her, good. She sounds just like me, doesn't she?\n\nKeep the flashlight close. You may need it again.\n\n- Alice"}},
	{Id = "Count", At = 0.90,
		Line = "Hello, dear. Ms. Alice here. I came to check the register. Open up, would you?",
		Impatient = "Don't make an old woman wait outside, dear.",
		Clue = "I only want to count the bags. All of them.",
		EndNote = {Title = "Last page",
			Text = "Dawn already? I lost count of the nights.\n\nThe bags behind the cooler are gone now. I don't know where they went, and I'd rather not ask.\n\nThank you for staying.\n\n- Alice"}},
}

-- Clima de cada noche (al azar por partida) y sustos de arranque posibles (ver RunPlan y FirstScare)
Config.Weathers = {"Drizzle", "Heavy", "Fog"}
Config.FirstScareKinds = {"Gate", "Phone", "Radio", "Roof", "Window", "Roll", "Dog"}

-- Zona de la tienda donde pasa cada anomalia (para no juntar dos seguidas en el mismo lugar)
Config.AnomalyAreas = {
	Calendar = "Window", Photo = "WallLeft", ExtraSoda = "Fridge", RedLight = "Ceiling", MovedProduct = "Shelves",
	MissingProduct = "Shelves", WallClock = "Window", Radio = "Shelves", Plant = "Corner", Chair = "Floor",
	Register = "Counter", LongArm = "Counter", LuckyCat = "Counter", Phone = "WallRight", PriceBoard = "WallLeft",
	GumMachine = "Corner", Footprints = "Floor", Puddle = "Ceiling", FrostedFridge = "Fridge", BookColor = "Counter",
	Broom = "Floor", Candle = "Floor", ShelfTilt = "Shelves", Poster = "Window", Basket = "Counter",
	TVShow = "WallRight", ClockBackwards = "Window", SignLetters = "WallLeft", PhotoEyes = "Window", CoatStand = "Floor",
	CanTower = "Floor", FridgeDoor = "Fridge", CeilingFan = "Ceiling", GiantProduct = "Floor", WelcomeMat = "Floor",
	FloorShadow = "Floor", CeilingPrints = "Ceiling", RegisterRings = "Counter", StoreroomLight = "WallLeft",
}

Config.AreaHints = {
	Window = "Something changed near the front window.",
	WallLeft = "Something changed on the left wall.",
	WallRight = "Something changed on the right wall.",
	WallBack = "Something changed on the back wall.",
	Fridge = "Something changed near the fridge.",
	Ceiling = "Something changed up near the ceiling.",
	Shelves = "Something changed around the shelves.",
	Corner = "Something changed in a corner of the store.",
	Floor = "Something changed on the floor.",
	Counter = "Something changed near the counter.",
}
Config.VagueHint = "Something feels off..."

-- Cuanto se le ayuda al jugador a encontrar una anomalia, segun la noche (igual en infinito). Lo pinta AnomalyHints.client.
-- Vale el ultimo nivel cuyo From ya se alcanzo. Distancias en studs, tiempos en segundos.
--   Delay: cuanto espera desde que aparece. Notice: cuanto dura el aviso con la zona (nil = sin aviso).
--   Path: camino en el piso (si no hay ya uno hacia un producto). ArrowRange: flecha sobre el objeto (nil = sin flecha).
--   OutlineRange: desde donde se ve el contorno. Pulse: contorno tenue que va y viene, en vez de fijo.
Config.AnomalyHints = {
	Levels = {
		{From = 1, Delay = 4, Notice = 45, Path = true, ArrowRange = 250, OutlineRange = 60},
		{From = 2, Delay = 10, Notice = 10, ArrowRange = 30, OutlineRange = 30},
		{From = 3, Delay = 12, OutlineRange = 18, Pulse = true},
		{From = 5, Delay = 25, OutlineRange = 12, Pulse = true},
	},
	Reveal = {Notice = true, ArrowRange = 250, OutlineRange = 250}, -- la lupa: AnomalyService.RevealNearest
	RevealTime = 8,
	ReportNear = 14,       -- en modo reporte la mira late si hay una anomalia mas cerca que esto (no dice cual)
	ReportVeryNear = 6,
	Color = Color3.fromRGB(122, 206, 238), -- celeste: el dorado es de los pedidos y el rojo del peligro
}

function Config.AnomalyHintLevel(night)
	local level = Config.AnomalyHints.Levels[1]
	for _, l in ipairs(Config.AnomalyHints.Levels) do
		if (tonumber(night) or 1) >= l.From then
			level = l
		end
	end
	return level
end

-- Anomalias de la tienda (el servidor sabe aplicarlas, el cliente solo muestra los nombres).
-- Easy = de las mas evidentes: las unicas que salen en las noches 1 y 2 (ver Nights[n].EasyOnly). Para ser Easy el cambio
-- es grande, esta a la vista y se nota sin saber como era la tienda antes (nada que solo se oiga ni que parezca adorno).
-- Todas cambian algo grande, con sonido en el lugar; ninguna usa sangre.
Config.Anomalies = {
	{Id = "Calendar", Name = "Handprints appeared", Easy = true},
	{Id = "Photo", Name = "Ms. Alice's photo changed"},
	{Id = "ExtraSoda", Name = "The fridge drinks turned green"},
	{Id = "RedLight", Name = "A lamp turned red", Easy = true},
	{Id = "MovedProduct", Name = "Products are on the floor", Easy = true},
	{Id = "MissingProduct", Name = "A product is missing"},
	{Id = "WallClock", Name = "The clock hands are spinning", Easy = true},
	{Id = "Radio", Name = "The radio is whispering"},
	{Id = "Plant", Name = "The plant was knocked over", Easy = true},
	{Id = "Chair", Name = "A chair is floating", Easy = true},
	{Id = "Register", Name = "The cash drawer is open", Easy = true},
	{Id = "LongArm", Name = "Someone's arm is sticking out", Easy = true},
	{Id = "LuckyCat", Name = "The lucky cat is staring", Easy = true},
	{Id = "Phone", Name = "The phone is off the hook"},
	{Id = "PriceBoard", Name = "The price board changed"},
	{Id = "GumMachine", Name = "The gumball machine is full of eyes"},
	{Id = "Footprints", Name = "Muddy footprints", Easy = true},
	{Id = "Puddle", Name = "Something is dripping from the ceiling"},
	{Id = "FrostedFridge", Name = "Someone is inside the fridge"},
	{Id = "BookColor", Name = "The tab book was torn apart", Easy = true},
	{Id = "Broom", Name = "The broom is standing by itself", Easy = true},
	{Id = "Candle", Name = "Candles are lit on the floor", Easy = true},
	{Id = "ShelfTilt", Name = "A shelf collapsed", Easy = true},
	{Id = "Poster", Name = "Red writing on the wall", Easy = true},
	{Id = "Basket", Name = "A doll appeared", Easy = true},
	{Id = "TVShow", Name = "The TV is playing an old show"},
	{Id = "CoatStand", Name = "A coat keeps moving"},
	{Id = "CanTower", Name = "Cans are stacked way too high", Easy = true},
	{Id = "GiantProduct", Name = "A product is way too big", Easy = true},
	{Id = "FridgeDoor", Name = "The fridge door keeps opening", Easy = true},
	{Id = "CeilingFan", Name = "A ceiling fan started spinning"},
	{Id = "RegisterRings", Name = "The register is ringing by itself"},
	{Id = "StoreroomLight", Name = "A light is on under the storeroom door"},
	{Id = "WelcomeMat", Name = "The doormat says something else"},
	{Id = "CeilingPrints", Name = "Footprints on the ceiling"},
	{Id = "ClockBackwards", Name = "The clock is running backwards"},
	{Id = "SignLetters", Name = "A sign has the wrong letters"},
	{Id = "PhotoEyes", Name = "The missing poster is watching you"},
	{Id = "FloorShadow", Name = "A shadow with no one there"},
}

-- Notas de Ms. Alice, una por noche (aparecen en el mostrador)
Config.Notes = {
	{Title = "NIGHT SHIFT RULES",
		Text = "Welcome to the night shift. Stay calm and follow the rules.\n\n1. Check the tab book before you sell. Clothes, glasses, hat, pet, debt. All of it.\n2. If anything is wrong, pull the shutter down. Don't argue with it.\n3. Never open the gate after midnight.\n4. If something in the store changes, press R and click on it. Don't let changes pile up.\n5. If the lights die, hide in the storeroom or the cooler and shut the door. He won't open it.\n6. The flashlight keeps him back. The battery doesn't last.\n7. Ms. Alice never comes at night.\n\nYour shift ends at 5 AM."},
	{Title = "Torn page",
		Text = "Tuesday. Mrs. Martha came to the window twice tonight. The second one smiled too wide and asked for square eggs. I shut the gate and the dog barked at the street for an hour.\n\nKeep the flashlight close. It doesn't like the light."},
	{Title = "Note under the register",
		Text = "If the store starts changing, write it in the book right away. The calendar, the clock, my photo. Anything.\n\nWhen too many things change, HE gets in. If that happens, hide in the storeroom or the cooler and close the door. He won't open it."},
	{Title = "Torn page",
		Text = "I found plastic bags behind the cooler today. Dozens of them, all tied in knots. They were still warm.\n\nI'm leaving the store to you for a few nights. Don't wait up for me."},
	{Title = "Last page",
		Text = "Listen to me. I never come to the store at night. Never.\n\nIf someone at the gate says they're me, don't open it. Not even if they know your name.\n\n- Alice"},
}

-- Las reglas tal como se ven en la carta: una tarjeta por regla, que se enciende mientras Ms. Alice la dice (Voice = id
-- en VoiceLines). A_R0 es el saludo. El texto completo de arriba (Notes[1]) sigue siendo el del cuaderno.
Config.RuleCards = {
	{Icon = "book", Title = "Check the tab book", Text = "Clothes, glasses, pet and debt.", Voice = "A_R1"},
	{Icon = "shutter", Title = "Something's off? Shutter down", Text = "Don't argue with it.", Voice = "A_R2"},
	{Icon = "camera", Title = "Keep the gate shut", Text = "Never open it after midnight.", Voice = "A_R3"},
	{Icon = "report", Title = "Report what changes", Text = "Press R, then click it.", TouchText = "Tap REPORT, then tap it.", Voice = "A_R4"},
	{Icon = "door", Title = "Lights out? Hide", Text = "Storeroom or cooler, door shut.", Voice = "A_R5"},
	{Icon = "light", Title = "Your light keeps him back", Text = "The battery doesn't last.", Voice = "A_R6"},
	{Icon = "bell", Title = "Ms. Alice never comes at night", Text = "If you see her, it isn't her.", Voice = "A_R7"},
	{Icon = "clock", Title = "Hold on until 5 AM", Text = "Then you can go home.", Voice = "A_R8"},
}

function Config.GetProduct(id)
	for _, p in ipairs(Config.Products) do
		if p.Id == id then
			return p
		end
	end
	return nil
end

function Config.GetNeighbor(id)
	for _, n in ipairs(Config.Neighbors) do
		if n.Id == id then
			return n
		end
	end
	return nil
end

function Config.GetNight(n)
	return Config.Nights[math.clamp(n, 1, #Config.Nights)]
end

-- Escalon de dificultad del modo infinito: 0 en las noches 1 a 3, 1 en 4 a 6, 2 en 7 a 9...
function Config.EndlessTier(night)
	local e = Config.Endless
	return math.clamp(math.floor((math.max(1, night) - 1) / e.TierNights), 0, e.TierMax)
end

local function scaled(range, k, floorA, floorB)
	return {math.max(floorA, range[1] * k), math.max(floorB, range[2] * k)}
end

-- Parametros de una noche. players = 1 a 4, night = numero de noche, gameMode = "Quick" | "Endless",
-- rules = lista de reglas de la noche (entradas de Config.Endless.Modifiers / Specials) o nil.
-- La paciencia del cliente nunca baja de la de la noche 5. Mas jugadores = bastante mas movimiento.
function Config.Difficulty(players, night, gameMode, rules)
	players = math.clamp(math.floor(tonumber(players) or 1), 1, Config.MaxPlayers)
	night = math.max(1, math.floor(tonumber(night) or 1))
	local endless = gameMode == "Endless"
	local tier = if endless then Config.EndlessTier(night) else 0
	local base = if endless and night > 3 then Config.Nights[math.min(#Config.Nights, 3 + tier)] else Config.GetNight(night)
	-- Los escalones 3 en adelante siguen subiendo, pero poco
	local over = math.max(0, tier - 2)
	local extra = players - 1
	local anomalyScale = (1 - 0.15 * extra) * (1 - 0.05 * over)     -- 4 jugadores: 45% mas seguidas
	local customerScale = (1 - 0.10 * extra) * (1 - 0.04 * over)    -- 4 jugadores: 30% mas seguidos
	-- Multas: la columna de la noche (en infinito, la de su dificultad) mas un poco por escalon, con tope
	local fineNight = if endless and night > 3 then math.min(#Config.Nights, 3 + tier) else math.min(#Config.Nights, night)
	local fineExtra = math.min(Config.Fines.EndlessExtraMax, over)
	local fines = {}
	for kind, list in pairs(Config.Fines.PerNight) do
		fines[kind] = if list[fineNight] > 0 then list[fineNight] + fineExtra else 0
	end
	local p = {
		Mode = players, Night = night, GameMode = gameMode or Config.DefaultGameMode, Tier = tier,
		Length = base.Length or Config.NightLength,
		Patience = base.Patience or Config.DecisionTime,
		CopycatChance = base.CopycatChance + 0.03 * extra + 0.015 * over,
		Changes = base.Changes,
		SubtleChance = math.min(0.75, base.SubtleChance + 0.05 * extra + 0.03 * over),
		CustomerGap = scaled(base.CustomerGap or {Config.GapMin, Config.GapMax}, customerScale, 3, 6),
		OpeningCalm = base.OpeningCalm or 0,
		AnomalyStart = scaled(base.AnomalyStart or base.AnomalyGap, 1 - 0.08 * extra, 10, 16),
		AnomalyGap = scaled(base.AnomalyGap, anomalyScale, 8, 15),
		AnomalyBurst = math.min(0.65, (base.AnomalyBurst or 0) + (if night >= 2 then 0.10 * extra else 0)),
		Lull = base.Lull or 0,
		MaxActiveAnomalies = (base.MaxAnomalies or Config.MaxActiveAnomalies) + (if players >= 3 then 1 else 0),
		EasyOnly = base.EasyOnly == true,
		Path = base.Path == true,
		Fines = fines,
		DoubleOrderChance = if base.DoubleOrder > 0 then math.min(0.7, base.DoubleOrder + 0.08 * extra) else 0,
		Chores = {base.Chores[1] + extra, base.Chores[2] + extra * 2},
		Intrusion = math.min(1, base.Intrusion + (if night >= 2 then 0.10 * extra else 0)),
		Intrusions = 1,
		Blackout = base.Blackout or 0,
		Blackouts = 1,
		Battery = 1,
		Dim = false,
		ChaseTime = base.ChaseTime + 2 * extra + over,
		BagSpeed = math.min(14, base.BagSpeed + 0.5 * extra + 0.3 * over),
		FirstScare = base.FirstScare,
		Licha = base.Licha and not endless,
	}
	for _, rule in ipairs(rules or {}) do
		for k, m in pairs(rule.Mult or {}) do
			local v = p[k]
			p[k] = if type(v) == "table" then {v[1] * m, v[2] * m} else v * m
		end
		for k, v in pairs(rule.Set or {}) do
			p[k] = v
		end
		p.Blackouts = math.max(p.Blackouts, rule.Blackouts or 1)
		p.Intrusions = math.max(p.Intrusions, rule.Intrusions or 1)
		p.Battery *= rule.Battery or 1
		p.Dim = p.Dim or rule.Dim == true
		if rule.ChoresAdd then
			p.Chores = {p.Chores[1] + rule.ChoresAdd, p.Chores[2] + rule.ChoresAdd}
		end
	end
	p.CopycatChance = math.min(0.62, p.CopycatChance)
	return p
end

return Config
