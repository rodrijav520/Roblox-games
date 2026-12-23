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

BookArt.Neighbors = {
	GrannyMae = "rbxassetid://98233516001081",
	Ned = "rbxassetid://72316179298892",
	NurseKim = "rbxassetid://120432210775318",
	MrOmar = "rbxassetid://86153221735642",
	MrsDolores = "rbxassetid://110347455314791",
	MrHank = "rbxassetid://95922042109602",
	DrPatel = "rbxassetid://78289761575841",
	Penny = "rbxassetid://88076448487729",
	MrsTheresa = "rbxassetid://96705427606464",
	Lily = "rbxassetid://130852061474985",
	MrJoe = "rbxassetid://138253382816179",
	MrsMartha = "rbxassetid://95097457271097",
	Louie = "rbxassetid://127946899528895",
	MrFrank = "rbxassetid://98471874421030",
	MissJune = "rbxassetid://135574151520841",
	MsDiana = "rbxassetid://116005772321081",
	MrsRose = "rbxassetid://100011781720692",
	MrBob = "rbxassetid://128497695631094",
	MrsChen = "rbxassetid://132466299173830",
	Rico = "rbxassetid://103660264127414",
	MrTony = "rbxassetid://124759896880180",
	GrandpaGus = "rbxassetid://108567101532078",
	Sam = "rbxassetid://140052122089689",
	ProfRay = "rbxassetid://98300649479279",
}

-- Shirt, Pants y Hat vienen en gris claro: el cuaderno los tine
BookArt.Icons = {
	Shirt = "rbxassetid://137713054751329",
	Pants = "rbxassetid://78810711383335",
	Glasses = "rbxassetid://73247274733693",
	Hat = "rbxassetid://93900337512353",
	Money = "rbxassetid://94609762596007",
}

BookArt.Pets = {
	Dog = "rbxassetid://127067987474383",
	Cat = "rbxassetid://131432797426079",
	Bird = "rbxassetid://132403762338136",
}

BookArt.Products = {
	BubbleSoda = "rbxassetid://114688078794896",
	Donuts = "rbxassetid://85104095235957",
	Eggs = "rbxassetid://118760941540798",
	CrunchyChips = "rbxassetid://75686555619944",
	Bread = "rbxassetid://113903607511049",
	Cookies = "rbxassetid://84197581419008",
	Coffee = "rbxassetid://81334651405111",
	Milk = "rbxassetid://102355518277940",
	Soup = "rbxassetid://111854531172467",
	OrangeJuice = "rbxassetid://121829842737080",
	FrozenPizza = "rbxassetid://81369937623160",
	ToiletPaper = "rbxassetid://114343313164833",
	PeanutButter = "rbxassetid://82534840954983",
}

-- Fotos de la ropa en la tienda. Cap viene en gris claro y se tine.
BookArt.Shop = {
	VestGreen = "rbxassetid://128542690911357",
	VestNavy = "rbxassetid://106475089317314",
	VestOrange = "rbxassetid://93046518974452",
	Cap = "rbxassetid://93900337512353",
}

return BookArt
