-- Config (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Config
-- Todos los datos del juego estan aqui para poder cambiarlos sin tocar la logica.

local Config = {}

-- Tiempos (segundos de tiempo real)
Config.NightLength = 150        -- de 10 PM a 5 AM
Config.StartHour = 22
Config.NightHours = 7
Config.TotalNights = 5
Config.LobbyCountdown = 10
Config.TimeBetweenNights = 15

-- Clientes
Config.WalkTime = 4
Config.DecisionTime = 25
Config.GapMin = 3
Config.GapMax = 6

-- Anomalias: si se juntan estas sin reportar, entra Mr. Bag
Config.MaxActiveAnomalies = 3

-- Dificultad por noche
Config.Nights = {
	{CopycatChance = 0.30, Changes = {1, 1}, AnomalyGap = {22, 30}, ChaseTime = 16, BagSpeed = 9, FirstScare = 40},
	{CopycatChance = 0.35, Changes = {1, 1}, AnomalyGap = {18, 26}, ChaseTime = 18, BagSpeed = 10, FirstScare = 55},
	{CopycatChance = 0.40, Changes = {1, 2}, AnomalyGap = {15, 22}, ChaseTime = 20, BagSpeed = 11, FirstScare = 35},
	{CopycatChance = 0.45, Changes = {2, 2}, AnomalyGap = {13, 20}, ChaseTime = 22, BagSpeed = 12, FirstScare = 65},
	{CopycatChance = 0.50, Changes = {2, 2}, AnomalyGap = {12, 18}, ChaseTime = 24, BagSpeed = 13, FirstScare = 45, Licha = true},
}
Config.LichaAt = 0.8            -- en la noche 5, a que parte de la noche llega "Doña Licha"

-- Mr. Bag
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
	CaughtCopycat = 15,
	ReportOk = 10,
	FalseReport = -5,
	WrongShutter = -5,
	IgnoredNeighbor = -5,
	NightSurvived = 25,
	LichaCaught = 50,
}

Config.DataStoreName = "DTN_Players_v1"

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
	{Id = "BubbleSoda", Name = "Bubble Soda"},
	{Id = "SweetBread", Name = "Sweet Bread"},
	{Id = "Eggs", Name = "Eggs"},
	{Id = "CrujisChips", Name = "Crujis Chips"},
	{Id = "Tortillas", Name = "Tortillas"},
	{Id = "ChapincitasCookies", Name = "Chapincitas Cookies"},
	{Id = "Coffee", Name = "Volcancito Coffee"},
	{Id = "Milk", Name = "Milk"},
	{Id = "Beans", Name = "Frijolitos Beans"},
}

-- Cosas que la tienda NO vende (solo las pide un Copycat)
Config.FakeProducts = {"Blue Moon Juice", "Glow Gum", "Square Eggs", "Invisible Bread", "A Bag of Bags"}

-- Vecinos (las paginas del cuaderno)
Config.Neighbors = {
	{Id = "DonTono", Name = "Don Tono", Skin = Color3.fromRGB(198, 140, 100),
		Shirt = "Orange", Pants = "Navy", Glasses = false, Hat = true, Pet = "None", Order = "SweetBread", Owes = 15},
	{Id = "SenoraMarta", Name = "Señora Marta", Skin = Color3.fromRGB(230, 190, 150),
		Shirt = "Purple", Pants = "Black", Glasses = true, Hat = false, Pet = "Cat", Order = "Eggs", Owes = 0},
	{Id = "Luisito", Name = "Luisito", Skin = Color3.fromRGB(170, 110, 75),
		Shirt = "Green", Pants = "Gray", Glasses = false, Hat = true, Pet = "Dog", Order = "CrujisChips", Owes = 5},
	{Id = "DonaRosa", Name = "Doña Rosa", Skin = Color3.fromRGB(215, 160, 120),
		Shirt = "Pink", Pants = "White", Glasses = true, Hat = false, Pet = "None", Order = "Milk", Owes = 30},
	{Id = "DonChepe", Name = "Don Chepe", Skin = Color3.fromRGB(150, 100, 70),
		Shirt = "Blue", Pants = "Brown", Glasses = false, Hat = false, Pet = "Dog", Order = "Coffee", Owes = 20},
	{Id = "SenoJuanita", Name = "Seño Juanita", Skin = Color3.fromRGB(225, 175, 135),
		Shirt = "Yellow", Pants = "Navy", Glasses = true, Hat = true, Pet = "None", Order = "Tortillas", Owes = 10},
	{Id = "Neto", Name = "Neto", Skin = Color3.fromRGB(185, 125, 85),
		Shirt = "Red", Pants = "Black", Glasses = false, Hat = false, Pet = "None", Order = "BubbleSoda", Owes = 0},
	{Id = "DonaTere", Name = "Doña Tere", Skin = Color3.fromRGB(205, 150, 110),
		Shirt = "Green", Pants = "Brown", Glasses = true, Hat = false, Pet = "Cat", Order = "Beans", Owes = 25},
	{Id = "DonBeto", Name = "Don Beto", Skin = Color3.fromRGB(160, 105, 70),
		Shirt = "White", Pants = "Navy", Glasses = false, Hat = true, Pet = "Bird", Order = "Coffee", Owes = 40},
	{Id = "Paquita", Name = "Paquita", Skin = Color3.fromRGB(235, 195, 160),
		Shirt = "Pink", Pants = "Navy", Glasses = false, Hat = true, Pet = "Bird", Order = "ChapincitasCookies", Owes = 5},
	{Id = "ProfeRamiro", Name = "Profe Ramiro", Skin = Color3.fromRGB(195, 135, 95),
		Shirt = "Blue", Pants = "Gray", Glasses = true, Hat = false, Pet = "None", Order = "Tortillas", Owes = 0},
	{Id = "AbueloChus", Name = "Abuelo Chus", Skin = Color3.fromRGB(175, 120, 85),
		Shirt = "Yellow", Pants = "Brown", Glasses = true, Hat = true, Pet = "Dog", Order = "SweetBread", Owes = 50},
}

-- La visita final de la noche 5. No tiene pagina: Doña Licha nunca viene de noche.
Config.Licha = {
	Id = "Licha", Name = "Doña Licha", Special = "Licha", Skin = Color3.fromRGB(210, 160, 120),
	Shirt = "Brown", Pants = "Black", Glasses = false, Hat = false, Pet = "None",
	Line = "Ay mija, it's me, Doña Licha. I forgot my keys. Open the gate for me?",
}

-- Anomalias de la tienda (el servidor sabe aplicarlas, el cliente solo muestra los nombres)
Config.Anomalies = {
	{Id = "Calendar", Name = "The calendar changed"},
	{Id = "Photo", Name = "The photo is upside down"},
	{Id = "ExtraSoda", Name = "Strange soda in the fridge"},
	{Id = "RedLight", Name = "The light turned red"},
	{Id = "MovedProduct", Name = "A product moved"},
	{Id = "MissingProduct", Name = "A product is missing"},
	{Id = "WallClock", Name = "The wall clock is wrong"},
	{Id = "Radio", Name = "The radio turned on"},
	{Id = "Plant", Name = "The plant died"},
	{Id = "Chair", Name = "The chair fell over"},
	{Id = "Register", Name = "The cash drawer is open"},
	{Id = "HookBag", Name = "A plastic bag is hanging"},
	{Id = "LuckyCat", Name = "The lucky cat turned around"},
	{Id = "Phone", Name = "The phone is off the hook"},
	{Id = "PriceBoard", Name = "A price changed"},
	{Id = "GumMachine", Name = "The gumball machine has eyes"},
	{Id = "Footprints", Name = "Muddy footprints"},
	{Id = "Puddle", Name = "A puddle on the floor"},
	{Id = "FrostedFridge", Name = "The fridge is frosted over"},
	{Id = "BookColor", Name = "The tab book changed color"},
	{Id = "Broom", Name = "The broom moved"},
	{Id = "Candle", Name = "A candle is lit"},
	{Id = "ShelfTilt", Name = "A shelf is crooked"},
	{Id = "Poster", Name = "The poster changed"},
	{Id = "Basket", Name = "Someone left a basket"},
}

-- Notas de Doña Licha, una por noche (aparecen en el mostrador)
Config.Notes = {
	{Title = "Note on the counter",
		Text = "Mija, thank you for covering the night shift. The neighbors pay with the tab book, so check their page before you sell. If something looks off, pull the shutter down. They will understand.\n\n- Licha"},
	{Title = "Torn page",
		Text = "Tuesday. Señora Marta came twice tonight. The second one smiled too wide and asked for square eggs. I closed the shutter and Canelo would not stop barking.\n\nKeep the flashlight close. It does not like the light."},
	{Title = "Note under the register",
		Text = "If the store starts changing (the calendar, the clock, my photo) write it down in the book right away. When too many things change, the door gets thin and HE comes in.\n\nHide in the storeroom or the cooler and close the door. He does not open doors."},
	{Title = "Torn page",
		Text = "I found plastic bags tied in knots behind the cooler. Dozens. They were warm.\n\nI am leaving the store to you for a few nights. Do not wait for me."},
	{Title = "Last page",
		Text = "Listen carefully. I NEVER come to the store at night. Never.\n\nIf someone at the gate says they are me, do not open. Not even if they know your name.\n\n- Licha"},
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

return Config
