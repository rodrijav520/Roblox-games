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
Config.BriefingTime = 75        -- antes de la noche 1: tiempo para leer la carta y el cuaderno (termina antes si todos dan "Listo")
Config.MatchCountdown = 5       -- segundos parados en una plataforma del lobby antes de empezar
Config.MaxPlayers = 4
-- Plaza de espera al aire libre, lejos de la tienda. Radius: hasta donde se considera "en el lobby" (cliente y servidor).
Config.Lobby = {
	Origin = Vector3.new(0, 0, 700),
	Size = Vector3.new(160, 0, 120),
	Radius = 110,
	Slides = {
		{Title = "MS. ALICE'S CORNER STORE", Body = "Ms. Alice has handed you the keys to her little corner store. Just for a few nights."},
		{Title = "THE NEIGHBORS", Body = "After dark, the neighbors come to the window to buy something. You know every one of them."},
		{Title = "THE COPYCATS", Body = "Some of them are not who they say they are. A shirt, a hat, a pet. One detail is always off."},
		{Title = "THE HOLLOW MAN", Body = "Sell to a Copycat and he gets in. Hide, and keep your flashlight on him."},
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

-- Anomalias: si se juntan estas sin reportar, entra The Hollow Man
Config.MaxActiveAnomalies = 3

-- Dificultad base por noche (para 1 jugador). Config.Difficulty la ajusta segun el modo.
-- Length          : segundos que dura la noche (las noches 1 y 2 un poco mas largas, para jugar sin prisa)
-- Patience        : segundos que espera un cliente en la ventanilla (un pedido doble suma Config.DoubleOrderExtraTime)
-- CustomerGap     : segundos entre un cliente y el siguiente
-- OpeningCalm     : segundos al inicio de la noche sin cliente (para caminar y mirar la tienda)
-- AnomalyStart    : cuando sale la primera anomalia (si no hay, usa AnomalyGap); AnomalyGap: espera entre anomalias
-- SingleAnomaly   : solo puede haber 1 anomalia sin reportar; no se junta otra ni entra The Hollow Man por eso
-- EasyOnly        : solo salen las anomalias marcadas Easy en Config.Anomalies (las mas evidentes)
-- Assist          : ayudas para principiantes (Zone: avisa la zona; Shimmer: segundos para que brille sola; Path: camino en el piso)
-- FalseReport     : monedas que cuesta un reporte falso
-- SubtleChance: probabilidad de que un cambio del Copycat sea de los dificiles de ver (deuda, pantalon, pedido)
-- DoubleOrder: probabilidad de que un vecino pida 2 productos (solo noches 4 y 5; con mas jugadores sube un poco)
--
-- Resumen de como escala (ver Config.Difficulty):
--   por noche   : mas Copycats, mas cambios sutiles, anomalias mas seguidas, The Hollow Man mas rapido, clientes mas seguidos y menos paciencia
--   por jugador : cada jugador extra suma +3% Copycats, +4% cambios sutiles, anomalias 7% mas seguidas,
--                 clientes 6% mas seguidos, The Hollow Man +0.3 de velocidad y +1 s de persecucion.
--                 Con 3 o 4 jugadores (noches 3 a 5): cabe 1 anomalia activa mas y a veces salen dos juntas (10% y 20%).
Config.Nights = {
	{Length = 270, Patience = 120, CustomerGap = {14, 20}, OpeningCalm = 35, AnomalyStart = {60, 72}, AnomalyGap = {60, 80},
		SingleAnomaly = true, EasyOnly = true, Assist = {Zone = "exact", Shimmer = 25, Path = true}, FalseReport = -1,
		CopycatChance = 0.30, Changes = {1, 1}, SubtleChance = 0.00, ChaseTime = 13, BagSpeed = 8, FirstScare = 48, DoubleOrder = 0},
	{Length = 255, Patience = 100, CustomerGap = {11, 16}, OpeningCalm = 8, AnomalyStart = {38, 52}, AnomalyGap = {45, 60},
		SingleAnomaly = true, EasyOnly = true, Assist = {Zone = "exact", Shimmer = 25, Path = true}, FalseReport = -1,
		CopycatChance = 0.35, Changes = {1, 1}, SubtleChance = 0.10, ChaseTime = 15, BagSpeed = 9, FirstScare = 55, DoubleOrder = 0},
	{Length = 240, Patience = 80, CustomerGap = {6, 10}, AnomalyStart = {26, 36}, AnomalyGap = {30, 42},
		Assist = {Zone = "vague"}, FalseReport = -3,
		CopycatChance = 0.38, Changes = {1, 2}, SubtleChance = 0.28, ChaseTime = 18, BagSpeed = 10, FirstScare = 35, DoubleOrder = 0},
	{Length = 240, Patience = 70, CustomerGap = {5, 9}, AnomalyGap = {26, 37},
		Assist = {Zone = "vague"}, FalseReport = -5,
		CopycatChance = 0.42, Changes = {1, 2}, SubtleChance = 0.45, ChaseTime = 20, BagSpeed = 11, FirstScare = 50, DoubleOrder = 0.30},
	{Length = 240, Patience = 65, CustomerGap = {5, 9}, AnomalyGap = {24, 34},
		Assist = {Zone = "vague"}, FalseReport = -5,
		CopycatChance = 0.46, Changes = {2, 2}, SubtleChance = 0.55, ChaseTime = 22, BagSpeed = 12, FirstScare = 45, DoubleOrder = 0.45, Licha = true},
}
Config.LichaAt = 0.8            -- en la noche 5, a que parte de la noche llega la falsa "Ms. Alice"

-- The Hollow Man
Config.MrBag = {
	CatchDistance = 3.4,
	WindowTime = 1.6,           -- segundos que se asoma en la ventanilla antes de entrar
	FinaleChaseTime = 35,
	FinaleSpeed = 14,
}

-- Linterna
Config.Flashlight = {
	Battery = 14,               -- segundos de luz por noche
	Range = 22,
	Cone = 0.72,                -- coseno del angulo del cono (mas alto = mas angosto)
}

-- Monedas
Config.Rewards = {
	GoodSale = 10,
	DoubleSaleBonus = 5,        -- extra por entregar un pedido doble completo
	CaughtCopycat = 15,
	ReportOk = 10,
	FalseReport = -5,
	WrongShutter = -5,
	IgnoredNeighbor = -5,
	NightSurvived = 25,
	LichaCaught = 50,
}

Config.DataStoreName = "DTN_Players_v1"

---------------------------------------------------------------------
-- Monetizacion. Los ids se crean en Creator Dashboard despues de publicar (ver docs/MONETIZATION.md).
-- Con id 0 el boton dice "Coming soon" y no pasa nada (en Studio simula la compra para probar).
---------------------------------------------------------------------
Config.Monetization = {
	Passes = {VIP = 0, ProFlashlight = 0, GuardDog = 0},
	Products = {ExtraLife = 0, ReviveFriend = 0, Coins500 = 0, Coins1500 = 0, Coins5000 = 0, Boost2x = 0},
	CoinPacks = {Coins500 = 500, Coins1500 = 1500, Coins5000 = 5000},
	StudioTest = true,          -- en Studio, un id en 0 simula la compra gratis (en el juego publicado nunca)
	ExtraLifeOffer = 8,         -- segundos que dura el ofrecimiento al ser atrapado (y la gracia si caen todos)
	PurchaseWaitMax = 45,       -- tope de espera mientras Roblox muestra la ventana de compra
	ReviveShield = 5,           -- segundos sin poder ser atrapado despues de revivir
	Boost2xSeconds = 1800,      -- duracion del impulso 2x monedas
	VipFlashColor = Color3.fromRGB(255, 205, 80),
	ProFlashlight = {BatteryBonus = 0.5, ConeWider = 0.08, RangeBonus = 4},
	DailyBatteryBonus = 0.25,   -- premio diario "Extra battery" (una noche)
	Dog = {GrowlAfter = 10},    -- segundos que una anomalia debe llevar sin reportar para que el perro gruña
	CameraUsesPerNight = 1,     -- mejora "Gate Camera" (monedas)
}

-- Recompensa diaria: 7 dias. Si se salta un dia (UTC), vuelve al dia 1.
Config.DailyRewards = {
	{Type = "Coins", Amount = 100, Label = "100 Coins"},
	{Type = "Reveal", Amount = 1, Label = "Reveal an anomaly", Desc = "One use. Press V in a night to see where something changed."},
	{Type = "Tips", Amount = 1, Label = "+10% tips", Desc = "One night. 10% more coins at the end of the shift."},
	{Type = "Coins", Amount = 200, Label = "200 Coins"},
	{Type = "Battery", Amount = 1, Label = "Extra battery", Desc = "One night. +25% flashlight battery."},
	{Type = "ExtraLife", Amount = 1, Label = "Extra Life", Desc = "Come back once after The Hollow Man gets you."},
	{Type = "Coins", Amount = 500, Label = "500 Coins + Extra Life", Extra = "ExtraLife"},
}

-- Tienda. Price = Robux de referencia (el cliente muestra el real si el id ya existe).
Config.Shop = {
	-- Mejoras con monedas del juego
	BatteryUpgrades = {
		{Id = "Battery1", Name = "Spare Batteries I", Desc = "+15% flashlight battery", Price = 150, Bonus = 0.15},
		{Id = "Battery2", Name = "Spare Batteries II", Desc = "+15% flashlight battery", Price = 300, Bonus = 0.15, Requires = "Battery1"},
		{Id = "Battery3", Name = "Spare Batteries III", Desc = "+15% flashlight battery", Price = 500, Bonus = 0.15, Requires = "Battery2"},
	},
	Upgrades = {
		{Id = "Bell", Name = "Door Bell", Desc = "A bell rings when a neighbor reaches the window.", Price = 200},
		{Id = "GateCamera", Name = "Gate Camera", Desc = "Press C once per night to see who is at the gate.", Price = 250},
	},
	Cosmetics = {
		{Id = "FlashRed", Slot = "FlashColor", Name = "Red Flashlight", Price = 150, Color = Color3.fromRGB(255, 120, 110)},
		{Id = "FlashBlue", Slot = "FlashColor", Name = "Blue Flashlight", Price = 150, Color = Color3.fromRGB(140, 180, 255)},
		{Id = "FlashGreen", Slot = "FlashColor", Name = "Green Flashlight", Price = 150, Color = Color3.fromRGB(150, 255, 160)},
		{Id = "FlashPurple", Slot = "FlashColor", Name = "Purple Flashlight", Price = 200, Color = Color3.fromRGB(200, 150, 255)},
		{Id = "FlashGold", Slot = "FlashColor", Name = "Golden Flashlight", Price = 0, Color = Color3.fromRGB(255, 205, 80), Pass = "VIP"},
		{Id = "CapBlack", Slot = "Hat", Name = "Black Cap", Price = 100, Color = Color3.fromRGB(28, 28, 32)},
		{Id = "CapRed", Slot = "Hat", Name = "Red Cap", Price = 100, Color = Color3.fromRGB(160, 36, 32)},
		{Id = "CapGreen", Slot = "Hat", Name = "Green Cap", Price = 100, Color = Color3.fromRGB(40, 110, 62)},
		{Id = "CapGuard", Slot = "Hat", Name = "Night Guard Cap", Price = 250, Color = Color3.fromRGB(30, 44, 80)},
		{Id = "VestGreen", Slot = "Uniform", Name = "Employee Vest", Price = 200, Color = Color3.fromRGB(46, 120, 70)},
		{Id = "VestNavy", Slot = "Uniform", Name = "Night Shift Uniform", Price = 250, Color = Color3.fromRGB(34, 48, 84)},
		{Id = "VestOrange", Slot = "Uniform", Name = "Hi-Vis Vest", Price = 300, Color = Color3.fromRGB(230, 120, 30)},
	},
	-- Robux. Key = clave en Config.Monetization.Passes o Products
	Robux = {
		{Key = "VIP", Kind = "Pass", Name = "VIP", Desc = "2x coins forever, a VIP tag and a golden flashlight.", Price = 299},
		{Key = "GuardDog", Kind = "Pass", Name = "Guard Dog", Desc = "A dog follows you and growls once a night when something in the store has changed.", Price = 149},
		{Key = "ProFlashlight", Kind = "Pass", Name = "Pro Flashlight", Desc = "+50% battery and a wider beam.", Price = 149},
		{Key = "ExtraLife", Kind = "Product", Name = "Extra Life", Desc = "Come back right away when The Hollow Man gets you. One per night.", Price = 39},
		{Key = "ReviveFriend", Kind = "Product", Name = "Revive a Friend", Desc = "Bring back a teammate who was caught.", Price = 49},
		{Key = "Boost2x", Kind = "Product", Name = "2x Coins (30 min)", Desc = "Double coins for 30 minutes.", Price = 49},
		{Key = "Coins500", Kind = "Product", Name = "500 Coins", Desc = "A small pile of coins.", Price = 49, Coins = 500},
		{Key = "Coins1500", Kind = "Product", Name = "1,500 Coins", Desc = "A bag of coins.", Price = 129, Coins = 1500},
		{Key = "Coins5000", Kind = "Product", Name = "5,000 Coins", Desc = "A big chest of coins.", Price = 399, Coins = 5000},
	},
}

-- Indice por id de todo lo que se compra con monedas
Config.Shop.Items = {}
for _, group in ipairs({Config.Shop.BatteryUpgrades, Config.Shop.Upgrades, Config.Shop.Cosmetics}) do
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
	"Moon Cheese", "Left-Handed Spoons", "Whispering Water", "Bottled Fog"}

-- Vecinos (las paginas del cuaderno)
Config.Neighbors = {
	{Id = "MrTony", Name = "Mr. Tony", Skin = Color3.fromRGB(198, 140, 100),
		Shirt = "Orange", Pants = "Navy", Glasses = false, Hat = true, Pet = "None", Order = "Donuts", Owes = 15},
	{Id = "MrsMartha", Name = "Mrs. Martha", Skin = Color3.fromRGB(230, 190, 150),
		Shirt = "Purple", Pants = "Black", Glasses = true, Hat = false, Pet = "Cat", Order = "Eggs", Owes = 0},
	{Id = "Louie", Name = "Louie", Skin = Color3.fromRGB(170, 110, 75),
		Shirt = "Green", Pants = "Gray", Glasses = false, Hat = true, Pet = "Dog", Order = "CrunchyChips", Owes = 5},
	{Id = "MrsRose", Name = "Mrs. Rose", Skin = Color3.fromRGB(215, 160, 120),
		Shirt = "Pink", Pants = "White", Glasses = true, Hat = false, Pet = "None", Order = "Milk", Owes = 30},
	{Id = "MrJoe", Name = "Mr. Joe", Skin = Color3.fromRGB(150, 100, 70),
		Shirt = "Blue", Pants = "Brown", Glasses = false, Hat = false, Pet = "Dog", Order = "Coffee", Owes = 20},
	{Id = "MissJune", Name = "Miss June", Skin = Color3.fromRGB(225, 175, 135),
		Shirt = "Yellow", Pants = "Navy", Glasses = true, Hat = true, Pet = "None", Order = "Bread", Owes = 10},
	{Id = "Ned", Name = "Ned", Skin = Color3.fromRGB(185, 125, 85),
		Shirt = "Red", Pants = "Black", Glasses = false, Hat = false, Pet = "None", Order = "BubbleSoda", Owes = 0},
	{Id = "MrsTheresa", Name = "Mrs. Theresa", Skin = Color3.fromRGB(205, 150, 110),
		Shirt = "Green", Pants = "Brown", Glasses = true, Hat = false, Pet = "Cat", Order = "Soup", Owes = 25},
	{Id = "MrBob", Name = "Mr. Bob", Skin = Color3.fromRGB(160, 105, 70),
		Shirt = "White", Pants = "Navy", Glasses = false, Hat = true, Pet = "Bird", Order = "Coffee", Owes = 40},
	{Id = "Penny", Name = "Penny", Skin = Color3.fromRGB(235, 195, 160),
		Shirt = "Pink", Pants = "Navy", Glasses = false, Hat = true, Pet = "Bird", Order = "Cookies", Owes = 5},
	{Id = "ProfRay", Name = "Professor Ray", Skin = Color3.fromRGB(195, 135, 95),
		Shirt = "Blue", Pants = "Gray", Glasses = true, Hat = false, Pet = "None", Order = "Bread", Owes = 0},
	{Id = "GrandpaGus", Name = "Grandpa Gus", Skin = Color3.fromRGB(175, 120, 85),
		Shirt = "Yellow", Pants = "Brown", Glasses = true, Hat = true, Pet = "Dog", Order = "Donuts", Owes = 50},
	-- Ronda 7: ocho vecinos mas (el aspecto de cada uno esta en NeighborRig.STYLES)
	{Id = "MsDiana", Name = "Ms. Diana", Skin = Color3.fromRGB(118, 78, 56),
		Shirt = "Red", Pants = "Gray", Glasses = true, Hat = false, Pet = "Dog", Order = "OrangeJuice", Owes = 15},
	{Id = "MrHank", Name = "Mr. Hank", Skin = Color3.fromRGB(96, 62, 44),
		Shirt = "Green", Pants = "Navy", Glasses = false, Hat = true, Pet = "None", Order = "PeanutButter", Owes = 45},
	{Id = "Lily", Name = "Lily", Skin = Color3.fromRGB(240, 205, 175),
		Shirt = "White", Pants = "Black", Glasses = false, Hat = true, Pet = "Cat", Order = "OrangeJuice", Owes = 5},
	{Id = "Sam", Name = "Sam", Skin = Color3.fromRGB(222, 168, 128),
		Shirt = "Purple", Pants = "Gray", Glasses = true, Hat = false, Pet = "Dog", Order = "FrozenPizza", Owes = 10},
	{Id = "MrsChen", Name = "Mrs. Chen", Skin = Color3.fromRGB(232, 196, 150),
		Shirt = "Orange", Pants = "Brown", Glasses = true, Hat = false, Pet = "Bird", Order = "ToiletPaper", Owes = 0},
	{Id = "DrPatel", Name = "Dr. Patel", Skin = Color3.fromRGB(150, 104, 72),
		Shirt = "Blue", Pants = "Black", Glasses = true, Hat = false, Pet = "None", Order = "PeanutButter", Owes = 0},
	{Id = "MrOmar", Name = "Mr. Omar", Skin = Color3.fromRGB(176, 122, 86),
		Shirt = "Red", Pants = "Navy", Glasses = false, Hat = true, Pet = "Bird", Order = "FrozenPizza", Owes = 35},
	{Id = "GrannyMae", Name = "Granny Mae", Skin = Color3.fromRGB(238, 205, 178),
		Shirt = "Pink", Pants = "Gray", Glasses = true, Hat = true, Pet = "Cat", Order = "ToiletPaper", Owes = 20},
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
Config.FirstScareKinds = {"Gate", "Phone", "Radio", "Roof"}

-- Zona de la tienda donde pasa cada anomalia (para no juntar dos seguidas en el mismo lugar)
Config.AnomalyAreas = {
	Calendar = "Window", Photo = "WallLeft", ExtraSoda = "Fridge", RedLight = "Ceiling", MovedProduct = "Shelves",
	MissingProduct = "Shelves", WallClock = "WallBack", Radio = "Shelves", Plant = "Corner", Chair = "Floor",
	Register = "Counter", HookBag = "Window", LuckyCat = "Counter", Phone = "WallRight", PriceBoard = "WallLeft",
	GumMachine = "Corner", Footprints = "Floor", Puddle = "Ceiling", FrostedFridge = "Fridge", BookColor = "Counter",
	Broom = "Floor", Candle = "Floor", ShelfTilt = "Shelves", Poster = "Window", Basket = "Counter",
}

-- Aviso al aparecer una anomalia en las noches de aprendizaje (Assist.Zone = "exact"): una frase fija por zona.
-- En las demas noches solo sale Config.VagueHint.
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

-- Anomalias de la tienda (el servidor sabe aplicarlas, el cliente solo muestra los nombres).
-- Easy = de las mas evidentes: las unicas que salen en las noches 1 y 2 (ver Nights[n].EasyOnly).
-- Todas cambian algo grande, con sonido en el lugar; ninguna usa sangre.
Config.Anomalies = {
	{Id = "Calendar", Name = "Glowing handprints", Easy = true},
	{Id = "Photo", Name = "Ms. Alice's photo changed"},
	{Id = "ExtraSoda", Name = "The fridge sodas are glowing", Easy = true},
	{Id = "RedLight", Name = "The lights turned red", Easy = true},
	{Id = "MovedProduct", Name = "Products are on the floor", Easy = true},
	{Id = "MissingProduct", Name = "A product is missing"},
	{Id = "WallClock", Name = "The clock hands are spinning", Easy = true},
	{Id = "Radio", Name = "The radio is whispering", Easy = true},
	{Id = "Plant", Name = "The plant was knocked over"},
	{Id = "Chair", Name = "A chair is floating", Easy = true},
	{Id = "Register", Name = "The cash drawer is open", Easy = true},
	{Id = "HookBag", Name = "A plastic bag is breathing", Easy = true},
	{Id = "LuckyCat", Name = "The lucky cat is staring", Easy = true},
	{Id = "Phone", Name = "The phone is off the hook", Easy = true},
	{Id = "PriceBoard", Name = "The price board changed"},
	{Id = "GumMachine", Name = "The gumball machine is full of eyes"},
	{Id = "Footprints", Name = "Muddy footprints", Easy = true},
	{Id = "Puddle", Name = "Something is dripping from the ceiling"},
	{Id = "FrostedFridge", Name = "Someone is inside the fridge"},
	{Id = "BookColor", Name = "The tab book was torn apart"},
	{Id = "Broom", Name = "The broom is standing by itself"},
	{Id = "Candle", Name = "Candles are lit on the floor", Easy = true},
	{Id = "ShelfTilt", Name = "A shelf collapsed", Easy = true},
	{Id = "Poster", Name = "Red writing on the wall"},
	{Id = "Basket", Name = "A doll appeared"},
}

-- Notas de Ms. Alice, una por noche (aparecen en el mostrador)
Config.Notes = {
	{Title = "NIGHT SHIFT RULES",
		Text = "Welcome to the night shift. Stay calm and follow the rules.\n\n1. Check the tab book before you sell. Clothes, glasses, hat, pet, order, debt. All of it.\n2. If anything is wrong, pull the shutter down. Don't argue with it.\n3. Never open the gate after midnight.\n4. If something in the store changes, press R and click on it. Don't let changes pile up.\n5. If the lights die, hide in the storeroom or the cooler and shut the door. He won't open it.\n6. The flashlight keeps him back. The battery doesn't last.\n7. Ms. Alice never comes at night.\n\nYour shift ends at 5 AM."},
	{Title = "Torn page",
		Text = "Tuesday. Mrs. Martha came to the window twice tonight. The second one smiled too wide and asked for square eggs. I shut the gate and the dog barked at the street for an hour.\n\nKeep the flashlight close. It doesn't like the light."},
	{Title = "Note under the register",
		Text = "If the store starts changing, write it in the book right away. The calendar, the clock, my photo. Anything.\n\nWhen too many things change, HE gets in. If that happens, hide in the storeroom or the cooler and close the door. He won't open it."},
	{Title = "Torn page",
		Text = "I found plastic bags behind the cooler today. Dozens of them, all tied in knots. They were still warm.\n\nI'm leaving the store to you for a few nights. Don't wait up for me."},
	{Title = "Last page",
		Text = "Listen to me. I never come to the store at night. Never.\n\nIf someone at the gate says they're me, don't open it. Not even if they know your name.\n\n- Alice"},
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

-- Parametros de una noche segun el modo (1 a 4 jugadores). Con mas jugadores salen un poco mas de anomalias
-- y de clientes; The Hollow Man es apenas mas rapido. Cada noche sube un poco. Solo, sigue siendo jugable.
function Config.Difficulty(mode, night)
	mode = math.clamp(math.floor(tonumber(mode) or 1), 1, Config.MaxPlayers)
	night = math.clamp(math.floor(tonumber(night) or 1), 1, #Config.Nights)
	local base = Config.GetNight(night)
	local extra = mode - 1
	local gapScale = 1 - 0.07 * extra          -- anomalias: 4 jugadores = 21% mas seguidas
	local customerScale = 1 - 0.06 * extra     -- clientes: 4 jugadores = 18% mas seguidos
	local single = base.SingleAnomaly == true
	local gap = base.CustomerGap or {Config.GapMin, Config.GapMax}
	local anomalyGap = {math.max(single and 40 or 14, math.floor(base.AnomalyGap[1] * gapScale)), math.max(single and 50 or 20, math.floor(base.AnomalyGap[2] * gapScale))}
	local start = base.AnomalyStart
	return {
		Mode = mode,
		Night = night,
		Length = base.Length or Config.NightLength,
		-- Paciencia del cliente en la ventanilla (segundos); un pedido doble suma Config.DoubleOrderExtraTime
		Patience = base.Patience or Config.DecisionTime,
		CopycatChance = math.min(0.60, base.CopycatChance + 0.03 * extra),
		Changes = base.Changes,
		SubtleChance = math.min(0.75, base.SubtleChance + 0.04 * extra),
		AnomalyGap = anomalyGap,
		-- Cuando sale la primera anomalia de la noche (no cambia con el modo en las noches que la fijan)
		AnomalyStart = if start then {start[1], start[2]} else anomalyGap,
		-- Espera entre clientes (segundos)
		CustomerGap = {math.max(4, math.floor(gap[1] * customerScale)), math.max(6, math.floor(gap[2] * customerScale))},
		-- Segundos al inicio de la noche sin clientes
		OpeningCalm = base.OpeningCalm or 0,
		-- Probabilidad de pedido doble (0 en las noches 1 a 3)
		DoubleOrderChance = if base.DoubleOrder > 0 then math.min(0.65, base.DoubleOrder + 0.05 * extra) else 0,
		-- Con 3 o 4 jugadores a veces aparecen dos anomalias juntas (nunca en las noches de aprendizaje)
		DoubleAnomalyChance = if single then 0 else math.max(0, 0.1 * (mode - 2)),
		MaxActiveAnomalies = if single then 1 else Config.MaxActiveAnomalies + (if mode >= 3 then 1 else 0),
		SingleAnomaly = single,
		EasyOnly = base.EasyOnly == true,
		Assist = base.Assist or {},
		FalseReport = base.FalseReport or Config.Rewards.FalseReport,
		ChaseTime = base.ChaseTime + extra,
		BagSpeed = base.BagSpeed + 0.3 * extra,
		FirstScare = base.FirstScare,
		Licha = base.Licha,
	}
end

return Config
