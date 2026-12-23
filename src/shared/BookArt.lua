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
--NEIGHBORS
}

-- Shirt y Pants vienen en gris claro: el cuaderno los tine con el color de la ropa
BookArt.Icons = {
--ICONS
}

BookArt.Pets = {
--PETS
}

BookArt.Products = {
--PRODUCTS
}

-- Fotos de la ropa en la tienda. Cap viene en gris claro y se tine.
BookArt.Shop = {
--SHOP
}

return BookArt
