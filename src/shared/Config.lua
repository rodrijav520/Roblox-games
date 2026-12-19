-- Config (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Config
-- Todos los datos del juego estan aqui para poder cambiarlos sin tocar la logica.

local Config = {}

-- Tiempos (segundos de tiempo real)
Config.NightLength = 240        -- de 10 PM a 5 AM
Config.StartHour = 22
Config.NightHours = 7
Config.TotalNights = 5
Config.LobbyCountdown = 10
Config.TimeBetweenNights = 20

-- Clientes
Config.WalkTime = 4
Config.DecisionTime = 60        -- cuanto espera un cliente en la ventanilla
Config.ImpatientAt = 0.25       -- con este pedazo de paciencia restante el cliente se queja
Config.GapMin = 6
Config.GapMax = 10

-- Anomalias: si se juntan estas sin reportar, entra Mr. Bag
Config.MaxActiveAnomalies = 3

-- Dificultad por noche
Config.Nights = {
	{CopycatChance = 0.30, Changes = {1, 1}, AnomalyGap = {33, 45}, ChaseTime = 13, BagSpeed = 8, FirstScare = 40},
	{CopycatChance = 0.35, Changes = {1, 1}, AnomalyGap = {27, 39}, ChaseTime = 15, BagSpeed = 9, FirstScare = 55},
	{CopycatChance = 0.40, Changes = {1, 2}, AnomalyGap = {23, 33}, ChaseTime = 20, BagSpeed = 10, FirstScare = 35},
	{CopycatChance = 0.45, Changes = {2, 2}, AnomalyGap = {20, 30}, ChaseTime = 22, BagSpeed = 11, FirstScare = 50},
	{CopycatChance = 0.50, Changes = {2, 2}, AnomalyGap = {18, 27}, ChaseTime = 24, BagSpeed = 12, FirstScare = 45, Licha = true},
}
Config.LichaAt = 0.8            -- en la noche 5, a que parte de la noche llega la falsa "Ms. Alice"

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
	{Id = "BubbleSoda", Name = "Bubble Soda", Location = "Shelf"},
	{Id = "Donuts", Name = "Donuts", Location = "Shelf"},
	{Id = "Eggs", Name = "Eggs", Location = "Cooler"},
	{Id = "CrunchyChips", Name = "Crunchy Chips", Location = "Shelf"},
	{Id = "Bread", Name = "White Bread", Location = "Shelf"},
	{Id = "Cookies", Name = "Choco Cookies", Location = "Shelf"},
	{Id = "Coffee", Name = "Morning Coffee", Location = "Storeroom"},
	{Id = "Milk", Name = "Milk", Location = "Cooler"},
	{Id = "Soup", Name = "Tomato Soup", Location = "Storeroom"},
}

-- Cosas que la tienda NO vende (solo las pide un Copycat)
Config.FakeProducts = {"Blue Moon Juice", "Glow Gum", "Square Eggs", "Invisible Bread", "A Bag of Bags"}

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
}

-- La visita final de la noche 5. No tiene pagina: Ms. Alice nunca viene de noche.
Config.Licha = {
	Id = "Licha", Name = "Ms. Alice", Special = "Licha", Skin = Color3.fromRGB(210, 160, 120),
	Shirt = "Brown", Pants = "Black", Glasses = false, Hat = false, Pet = "None",
	Line = "Hi sweetie, it's me, Ms. Alice. I forgot my keys. Could you open the gate for me?",
}

-- Anomalias de la tienda (el servidor sabe aplicarlas, el cliente solo muestra los nombres)
Config.Anomalies = {
	{Id = "Calendar", Name = "Handprints on the window"},
	{Id = "Photo", Name = "Ms. Alice's photo changed"},
	{Id = "ExtraSoda", Name = "The fridge sodas are glowing"},
	{Id = "RedLight", Name = "The lights turned red"},
	{Id = "MovedProduct", Name = "Products are on the floor"},
	{Id = "MissingProduct", Name = "A product is missing"},
	{Id = "WallClock", Name = "The clock hands are spinning"},
	{Id = "Radio", Name = "The radio is whispering"},
	{Id = "Plant", Name = "The plant died"},
	{Id = "Chair", Name = "A chair is facing the window"},
	{Id = "Register", Name = "The cash drawer is open"},
	{Id = "HookBag", Name = "A plastic bag is breathing"},
	{Id = "LuckyCat", Name = "The lucky cat is staring"},
	{Id = "Phone", Name = "The phone is off the hook"},
	{Id = "PriceBoard", Name = "A price changed"},
	{Id = "GumMachine", Name = "The gumball machine is full of eyes"},
	{Id = "Footprints", Name = "Footprints lead to the storeroom"},
	{Id = "Puddle", Name = "Something is dripping from the ceiling"},
	{Id = "FrostedFridge", Name = "Someone is inside the fridge"},
	{Id = "BookColor", Name = "The tab book is bleeding"},
	{Id = "Broom", Name = "The broom is standing by itself"},
	{Id = "Candle", Name = "Candles are lit on the floor"},
	{Id = "ShelfTilt", Name = "A shelf collapsed"},
	{Id = "Poster", Name = "Writing above the window"},
	{Id = "Basket", Name = "A doll is sitting on the counter"},
}

-- Notas de Ms. Alice, una por noche (aparecen en el mostrador)
Config.Notes = {
	{Title = "Note on the counter",
		Text = "Thanks for taking the night shift, sweetie. Most neighbors pay on credit, so look up their page in the tab book before you sell them anything. If someone at the window looks wrong, pull the shutter down. The real ones always come back.\n\n- Alice"},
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

return Config
