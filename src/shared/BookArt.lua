-- BookArt (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > BookArt
-- Imagenes del cuaderno: papel, cuero, marco de foto, fotos de los vecinos e ilustraciones de la ficha.
-- Todas son nuestras. Las fotos se tomaron dentro del juego con el mismo modelo que llega a la ventanilla: si se
-- cambia el aspecto de un vecino (Config o NeighborRig.STYLES) hay que volver a tomarla (docs/ASSETS.md) o borrar su
-- linea aqui; sin foto, el cuaderno dibuja el modelo en vivo.

local BookArt = {}

BookArt.PageLeft = "rbxassetid://138477242186404"
BookArt.PageRight = "rbxassetid://120963968762181"
BookArt.PageWide = "rbxassetid://111793584176678"
BookArt.Leather = "rbxassetid://128053451913105"   -- 512x512, borde cosido: SliceCenter 64..448
BookArt.Photo = "rbxassetid://110205950117376"     -- marco de 440x560; el hueco de la foto es PhotoHole
BookArt.PhotoHole = {X = 34 / 440, Y = 34 / 560, W = 372 / 440, H = 434 / 560, CaptionY = 470 / 560, CaptionH = 70 / 560}
BookArt.Clip = "rbxassetid://117717325034607"
BookArt.Tape = "rbxassetid://109467771077631"

---------------------------------------------------------------------
-- Laminas: muchas imagenes chicas en una sola. Un celular no alcanzaba a cargar 50 imagenes sueltas y las fotos
-- quedaban en gris. Se ponen con BookArt.Set(imageLabel, id); nunca escribir estos ids a mano.
---------------------------------------------------------------------
local FACES = {"rbxassetid://119490404644909", "rbxassetid://100523773657913"} -- 4 x 3 fotos de 256x298
local ICONS = "rbxassetid://127129209131722" -- 5 x 5 iconos de 204
local ICONS2 = "rbxassetid://131244933484923" -- igual, para el HUD y los articulos de la ronda 11
BookArt.Sheets = {FACES[1], FACES[2], ICONS, ICONS2}

-- {lamina, columna, fila}
local FACE_CELLS = {
	DrPatel = {1, 0, 0},
	GrandpaGus = {1, 1, 0},
	GrannyMae = {1, 2, 0},
	Lily = {1, 3, 0},
	Louie = {1, 0, 1},
	MissJune = {1, 1, 1},
	MrBob = {1, 2, 1},
	MrFrank = {1, 3, 1},
	MrHank = {1, 0, 2},
	MrJoe = {1, 1, 2},
	MrOmar = {1, 2, 2},
	MrTony = {1, 3, 2},
	MrsChen = {2, 0, 0},
	MrsDolores = {2, 1, 0},
	MrsMartha = {2, 2, 0},
	MrsRose = {2, 3, 0},
	MrsTheresa = {2, 0, 1},
	MsDiana = {2, 1, 1},
	Ned = {2, 2, 1},
	NurseKim = {2, 3, 1},
	Penny = {2, 0, 2},
	ProfRay = {2, 1, 2},
	Rico = {2, 2, 2},
	Sam = {2, 3, 2},
}
-- {columna, fila}. Shirt, Pants y Hat vienen en gris claro y se tinen con ImageColor3
local ICON_CELLS = {
	Shirt = {0, 0},
	Pants = {1, 0},
	Glasses = {2, 0},
	Money = {3, 0},
	Hat = {4, 0},
	Dog = {0, 1},
	Cat = {1, 1},
	Bird = {2, 1},
	Bread = {3, 1},
	BubbleSoda = {4, 1},
	Coffee = {0, 2},
	Cookies = {1, 2},
	CrunchyChips = {2, 2},
	Donuts = {3, 2},
	Eggs = {4, 2},
	FrozenPizza = {0, 3},
	Milk = {1, 3},
	OrangeJuice = {2, 3},
	PeanutButter = {3, 3},
	Soup = {4, 3},
	ToiletPaper = {0, 4},
	VestGreen = {1, 4},
	VestNavy = {2, 4},
	VestOrange = {3, 4},
}

-- Segunda lamina: iconos del HUD y articulos de la tienda
local ICON2_CELLS = {
	Book = {0, 0},
	Report = {1, 0},
	Light = {2, 0},
	Coin = {3, 0},
	Clock = {4, 0},
	Task = {0, 1},
	Shutter = {1, 1},
	Sell = {2, 1},
	SupplySlippers = {3, 1},
	SupplyBattery = {4, 1},
	SupplyCandy = {0, 2},
	SupplyLife = {1, 2},
	Bell = {2, 2},
	GateCamera = {3, 2},
	Excuse = {4, 2},
	QuickHands = {0, 3},
	Pockets = {1, 3},
	TipJar = {2, 3},
	VIP = {3, 3},
	CoinBag = {4, 3},
	MrBag = {0, 4},
	Smiler = {1, 4},
	Listener = {2, 4},
}
-- Articulos que comparten dibujo
local ALIAS = {
	SupplyMagnifier = "Report", Battery1 = "SupplyBattery", Battery2 = "SupplyBattery", Battery3 = "SupplyBattery",
	GateCamera2 = "GateCamera", SupplyCoffee = "Coffee", ProFlashlight = "Light", ExtraLife = "SupplyLife",
	ReviveFriend = "SupplyLife", Boost2x = "Coin", Coins500 = "Coin", Coins1500 = "CoinBag", GuardDog = "Dog",
	PetCat = "Cat", PetBird = "Bird", PetDog = "Dog",
}

-- Lamina de cada id, o nil si no existe o su lamina todavia no se ha subido
local function sheetOf(id)
	local face = FACE_CELLS[id]
	local sheet = if face then FACES[face[1]] elseif ICON_CELLS[id] then ICONS elseif ICON2_CELLS[id] then ICONS2 else nil
	return if sheet and string.find(sheet, "^rbxassetid://%d+$") then sheet else nil
end

-- Pone la foto de un vecino o un icono en un ImageLabel. Devuelve false (y lo deja vacio) si ese id no esta.
function BookArt.Set(image, id)
	id = ALIAS[id] or id
	local face, icon = FACE_CELLS[id], ICON_CELLS[id] or ICON2_CELLS[id]
	local sheet = sheetOf(id)
	if sheet and face then
		image.Image = sheet
		image.ImageRectOffset = Vector2.new(face[2] * 256 + 1, face[3] * 298 + 1)
		image.ImageRectSize = Vector2.new(254, 296)
	elseif sheet and icon then
		image.Image = sheet
		image.ImageRectOffset = Vector2.new(icon[1] * 204, icon[2] * 204)
		image.ImageRectSize = Vector2.new(204, 204)
	else
		image.Image = ""
		image.ImageRectOffset, image.ImageRectSize = Vector2.zero, Vector2.zero
		return false
	end
	return true
end

function BookArt.Has(id)
	id = ALIAS[id] or id
	return sheetOf(id) ~= nil
end

-- Lamina de la foto de un vecino (para saber si cargo)
function BookArt.FaceSheet(id)
	local face = FACE_CELLS[id]
	return face and FACES[face[1]] or nil
end

return BookArt
