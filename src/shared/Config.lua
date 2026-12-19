-- Config (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Config
-- Todos los datos del juego estan aqui para poder cambiarlos sin tocar la logica.

local Config = {}

-- Tiempos de la noche (en segundos de tiempo real)
Config.NightLength = 150        -- de 10 PM a 5 AM
Config.StartHour = 22           -- 10 PM
Config.NightHours = 7           -- 10 PM -> 5 AM
Config.LobbyCountdown = 10
Config.TimeBetweenNights = 12

-- Clientes
Config.WalkTime = 4             -- segundos que tarda en llegar a la ventanilla
Config.DecisionTime = 25        -- segundos que espera una respuesta
Config.GapMin = 3
Config.GapMax = 6
Config.CopycatChance = 0.35     -- probabilidad de que un cliente sea un Copycat

-- Anomalias
Config.AnomalyGapMin = 18
Config.AnomalyGapMax = 28
Config.MaxActiveAnomalies = 3   -- si se juntan 3 sin reportar, entra Mr. Bag

-- Errores permitidos por noche
Config.MaxStrikes = 3

-- Monedas
Config.Rewards = {
	GoodSale = 10,
	CaughtCopycat = 15,
	ReportOk = 10,
	FalseReport = -5,
	WrongShutter = -5,
	IgnoredNeighbor = -5,
}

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

Config.ShirtColors = {"Orange", "Purple", "Green", "Pink", "Blue", "Red", "Yellow"}

-- Productos que vende la tienda. Id = nombre de la pieza en Workspace > Store > Products
Config.Products = {
	{Id = "BubbleSoda", Name = "Bubble Soda", Color = Color3.fromRGB(200, 40, 40)},
	{Id = "SweetBread", Name = "Sweet Bread", Color = Color3.fromRGB(222, 170, 110)},
	{Id = "Eggs", Name = "Eggs", Color = Color3.fromRGB(245, 240, 225)},
	{Id = "CrujisChips", Name = "Crujis Chips", Color = Color3.fromRGB(240, 200, 40)},
	{Id = "ChapincitasCookies", Name = "Chapincitas Cookies", Color = Color3.fromRGB(140, 90, 50)},
	{Id = "Milk", Name = "Milk", Color = Color3.fromRGB(170, 210, 240)},
}

-- Cosas que la tienda NO vende (solo las pide un Copycat)
Config.FakeProducts = {"Blue Moon Juice", "Glow Gum", "Square Eggs", "Invisible Bread"}

-- Vecinos (las paginas del cuaderno)
Config.Neighbors = {
	{
		Id = "DonTono", Name = "Don Tono",
		Skin = Color3.fromRGB(198, 140, 100),
		Shirt = "Orange", Pants = "Navy",
		Glasses = false, Hat = true, Pet = "None",
		Order = "SweetBread", Owes = 15,
	},
	{
		Id = "SenoraMarta", Name = "Señora Marta",
		Skin = Color3.fromRGB(230, 190, 150),
		Shirt = "Purple", Pants = "Black",
		Glasses = true, Hat = false, Pet = "Cat",
		Order = "Eggs", Owes = 0,
	},
	{
		Id = "Luisito", Name = "Luisito",
		Skin = Color3.fromRGB(170, 110, 75),
		Shirt = "Green", Pants = "Gray",
		Glasses = false, Hat = true, Pet = "Dog",
		Order = "CrujisChips", Owes = 5,
	},
	{
		Id = "DonaRosa", Name = "Doña Rosa",
		Skin = Color3.fromRGB(215, 160, 120),
		Shirt = "Pink", Pants = "White",
		Glasses = true, Hat = false, Pet = "None",
		Order = "Milk", Owes = 30,
	},
}

-- Anomalias de la tienda (el servidor sabe aplicarlas, el cliente solo muestra los nombres)
Config.Anomalies = {
	{Id = "Calendar", Name = "The calendar changed"},
	{Id = "Photo", Name = "The photo is upside down"},
	{Id = "ExtraSoda", Name = "Strange soda in the fridge"},
	{Id = "RedLight", Name = "The light turned red"},
	{Id = "MovedProduct", Name = "A product moved"},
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

return Config
