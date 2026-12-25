# Modelos de la Creator Store y generados

**Dónde vive cada cosa (desde la ronda 15).** `ReplicatedStorage.Assets` solo tiene `Shop11` y `Creatures`: lo que está ahí lo descarga cada jugador. Todo lo demás (`Products`, `Props`, `Lobby`, `Pets`, `PetsReal`, `Cloth`, `Wear`, `Shop12`, `Yard`) está en `ServerStorage.Assets`. Los avatares viejos de respaldo (`MrBag`, `Smiler`) están en `ServerStorage.Ronda11`.

## Ronda 15

| Qué | Id | Nota |
|---|---|---|
| Textura de `Wear.VestGreen` | 125185781387273 | Pasó de 4096 a 1024. La anterior queda en el atributo `Antes_TextureID` |
| Textura de `Wear.VestNavy` | 95045918530602 | Igual |
| Haz de la linterna | 127842324129984 | Degradado propio, de borde suave |
| `Shop11.IronBar` | | Ya no se usa: los barrotes son varillas delgadas hechas en `BuildMap.lua` |

Miniaturas e ícono: `docs/miniaturas/r15`. Video: `docs/clips/pagina.mp4`, hecho con `tools/video/`. Insignias: `docs/insignias`.

## Ronda 12 (muebles modelados por código, pendientes de importar)

Salen de `tools/props/props.py` (Blender sin ventana: `blender -b -P tools/props/props.py -- Phone|ATM|IceFreezer|FuseBox|DrinksFridge|Broom|TrashCan [preview]`). Cada uno deja en `docs/modelos/props/` el GLB, su lámina y un JSON con las medidas en ejes de Roblox.

Para usarlos: importar cada GLB con el 3D Importer de Studio, meter el `Model` en `ServerStorage.Assets.Shop12.<Nombre>` sin cambiar los nombres de las piezas y volver a correr `BuildMap.lua`. El frente debe mirar a -Z; si llega girado, poner el atributo `Turn` (grados) en el modelo. El mapa los escala solo. Si falta un modelo queda el mueble anterior.

| Nombre | Piezas | Triángulos | Lámina | Reemplaza a |
|---|---|---|---|---|
| `Phone` | `Body`, `Receiver`, `Cord` | 3,468 | 1024 | `Store.Phone` |
| `ATM` | `Body` | 1,610 | 1024 | `Decor.ATM` |
| `IceFreezer` | `Body`, `Door` | 2,430 | 1024 | `Decor.Freezer` (pasa a ser nevera vertical de hielo) |
| `FuseBox` | `Body`, `Door`, `Lever`, `Lamp` | 3,216 | 1024 | `Store.FuseBox` |
| `Broom` | `Body` | 4,760 | 1024 | La escoba (ronda 14, asset 74310477822758) |
| `TrashCan` | `Body` | 3,380 | 1024 | El bote de basura (ronda 14, asset 72265852073325) |
| `DrinksFridge` | `Bottle`, `Can`, `Water`, `Juice` | 182 a 716 cada una | 512 | Las bebidas de cilindros del refri |

## Ronda 11

| Nombre | Origen | Uso |
|---|---|---|
| `Assets.Shop11.CanTomato`, `CanCorn`, `CanPeas`, `PastaBlue`, `PastaRed`, `Cereal`, `Crackers`, `JuiceGrape`, `JuiceApple` | Generados en Studio | Góndolas. Un `MeshPart` cada uno; el atributo `Turn` son los grados para que el frente mire a -Z |
| `Assets.Shop11.BoxClosed`, `BoxOpen` | Generados | Cajas de los estantes y la bodega |
| `Assets.Shop11.IronBar` | Generado | Barrotes de la ventanilla. Cada barrote debe ser una sola pieza alta: `MonsterNav` los dobla |
| `Assets.Products.<Id>R9` | Los de `ServerStorage.Ronda10` acomodados | Estantes (menos pan, galletas y donas, que siguen con sus piezas) |
| `Assets.Wear.VestGreen`, `VestNavy` | Los mismos moldes con textura nueva | Las anteriores están en `ServerStorage.Ronda11.WearR10` |

**Imágenes propias:** cortina 107983741369385, polvo del vidrio 104507653707268 y las láminas de `src/shared/BookArt.lua`. Los iconos de la lámina 2 se modelaron en Blender; las fotos de los monstruos se tomaron dentro del juego. Caja de cartón 101730019074795, retrato de Alice 127043405796408.

## Ronda 10

| Nombre | Origen | Uso |
|---|---|---|
| `Assets.Wear.VestGreen` | Generado en Studio, 79314848348774 | Chaleco de empleado |
| `Assets.Wear.VestNavy` | El mismo molde con textura nueva (103988484063966) | Uniforme de noche |
| `Assets.Wear.VestOrange` | Generado, 137974073942269 | Chaleco reflectante |
| `Assets.Wear.Cap` | Generado, 129331560266677 | Las cuatro gorras; se tiñe con `SurfaceAppearance.Color` |
| `Assets.Cloth.Shirt`, `Pants`, `Skin` | Texturas propias | Tela, mezclilla y piel de los vecinos |
| `Assets.PetsReal.Dog`, `Cat`, `Bird` | `Pets.Dog` y `Pets.Bird` acomodados; gato generado, 100234929815798 | Mascotas de los vecinos |

`PlayerService` escala la ropa al cuerpo de cada avatar: un `MeshPart` por prenda, mirando hacia -Z.

**`Assets.Cloth` no es solo adorno.** Sin `SurfaceAppearance`, un `Humanoid` pinta cada extremidad completa de un solo color: las manos salían del color de la camisa y la cadera también.

**Imágenes del cuaderno** (`src/shared/BookArt.lua`): papel, cuero, marco, clip e ilustraciones son nuestras. Las fotos de los vecinos se toman en Play con `NeighborRig.Create`, en un cuarto aparte con dos focos, y se suben con `upload_image` (acepta solo direcciones http: se sirve la carpeta con `python -m http.server` en 127.0.0.1). Si cambia el aspecto de un vecino hay que repetir su foto.

## Ronda 9

| Nombre | Origen | Piezas |
|---|---|---|
| `Assets.Lobby.TreeR9` | Creator Store 110886239599780 | 1 |
| `Assets.Lobby.GiftR9` | Generado en Studio (modelo 93265675986534 más textura) | 1 |
| `ServerStorage.Ronda9.CookiesR9` | Generado en Studio (91008718499255 más textura) | 1 |

El mapa busca primero `Assets.Products.<Id>R9`. Ya no se usan los modelos viejos de Cookies, Donuts, CrunchyChips, Soup, Milk, BubbleSoda, Coffee y Bread.

Creaky Carla usa el avatar de `MrBag` oscurecido y con los brazos más largos. Si algún día existe `Assets.Listener`, se usa ese. Se generaron dos avatares propios y se descartaron: parecían personas normales y no daban miedo.

**Borrados del place:** `Building`, `Building2`, `Safe`, `Corkboard` y `MagazineRack` (mostraban una caja roja "OOF!"). Tampoco modelos con marcas reales.

Viven dentro del place (`ServerStorage.Assets`; `Shop11` y `Creatures` en `ReplicatedStorage.Assets`), no en el repo. El mapa y Mr. Bag los usan si existen; si faltan, se arman con piezas.

## Productos (`ServerStorage.Assets.Products.<Id>`)

| Id | Asset id | Partes |
|---|---|---|
| BubbleSoda | 12427623814 | 3 |
| Donuts | 4674491193 | 83 |
| Eggs | 8831271822 | 5 |
| CrunchyChips | 9595151125 | Quitado el 24 de diciembre: su imagen tiene una infracción de Roblox. No volver a insertarlo |
| Bread | 13702423214 | 3 |
| Cookies | 9325774246 | 78 |
| Coffee | 1767034381 | 3 |
| Milk | 14217949336 | 9 |
| Soup | 628159860 | 3 |

Volver a insertarlos desde la PC: `node assets.js Staging BubbleSoda=12427623814 ...` (en `roblox-studio/`), que quita todos los scripts, y luego moverlos de `Assets.Staging` a `Assets.Products`.

Los de cube3D no sirven: cargan el modelo con un script y quedan vacíos al limpiarlos.

## Muebles y objetos (`ServerStorage.Assets.Props.<Nombre>`)

| Nombre | Asset id | Partes |
|---|---|---|
| Plant | 79714290508842 | 5 |
| DeadPlant | 4830665938 | 12 |
| Chair | 12305178806 | 1 |
| Register | 3559550517 | 1 |
| Phone | 8947489471 | 22 |
| Radio | 9079050628 | 35 |
| Broom (ya no se usa) | 1588077468 | 1 |
| LuckyCat | 14577176487 | 7 |
| GumballMachine | 10583241801 | 222 |
| Candle | 2301545900 | 4 |
| Fridge | 70489290285571 | 96 |
| TrashCan | 7492027100 | 1 |
| CoffeeMachine | 12520208389 | 47 |
| Microwave | 9587284235 | 2 |
| Boxes | 12084344112 | 1 |
| Doll | 105514673549185 | 1 |
| ShelfUnit | 14379014554 | 1 |
| WallClock | 340197716 | 6 |

Se insertan con `node assets.js PropsStaging Nombre=id ...` y se mueven a `Assets.Props`. El mapa los escala al tamaño de cada mueble y, si falta alguno, arma una versión con piezas.

## Mr. Bag (`ServerStorage.Ronda11.MrBag`)

Avatar R15 generado con `generate_avatar` del MCP de Studio (pipeline npc), 15 MeshParts con texturas. Prompt: hombre altísimo y demacrado, piel gris pálida, brazos y dedos muy largos, encorvado, ojos negros hundidos, sonrisa enorme con dientes. El generador no puso la bolsa ni la sangre del prompt.

`MrBagModel` lo escala a 8.6 studs, mueve solo el HumanoidRootPart y reproduce las animaciones de Roblox de caminar (507777826) y de reposo (507766666).

En el Output salen avisos "ContentId ... No asset content representation found" de sus mallas; no afectan cómo se ve.

## Vecinos (R15 del catálogo, no viven en el place)

`NeighborRig` (servidor) arma cada vecino con `Players:CreateHumanoidModelFromDescription`. Los ids se piden en cada arranque, no hay nada guardado en el place. Si no cargan (sin internet en Studio), el juego usa los vecinos de piezas de `CharacterBuilder`.

- Cuerpos (bundles gratis): 238 Man, 239 Woman, 337 City Life Woman. Cabezas dinámicas con cara animada: 949 Man Face, 948 Woman Face. Las piezas salen de `AssetService:GetBundleDetailsAsync` y su tipo de `MarketplaceService:GetProductInfo`.
- Pelo: 63690008 Pal Hair, 62234425 Brown Hair, 376526888 Straight Blonde Hair, 376548738 Brown Charmer Hair, 2956239660 Long Red Hair, 7193454569 Braided Hair Black, 9244150641 Braided Hair Cool Brown, 16630147 Beautiful Hair for Beautiful People, 1772336109 Down to Earth Hair.
- Lentes: 4197739997 Reading Glasses, 11884330 Nerd Glasses, 12014310349 Low Thin Round Glasses Black, 4143016822 Vintage Glasses.
- Gorras y sombreros: 607702162 Roblox Baseball Cap, 48474313 Red Roblox Cap, 4904891637 Black Trendy Hat, 4904907858 White Trendy Hat, 5945411921 Cute White Winter Beanie.
- Barba: 4995497755 Stubble Beard, 6351051364 Full Black Trimmed Beard.
- Animaciones de Roblox: caminar 507777826, reposo 507766666, saludo 507770239.

Ronda 7: 20 vecinos. Los 8 nuevos (Ms. Diana, Mr. Hank, Lily, Sam, Mrs. Chen, Dr. Patel, Mr. Omar, Granny Mae) reutilizan los mismos ids de pelo, lentes, gorras y barba de arriba, combinados distinto. El color de pelo cambia con `HairTint` (se pinta el accesorio; sin textura) y `Bald = true` deja al vecino sin pelo (Mr. Hank, solo barba y gorra). No se agregaron ids nuevos del catálogo.

Qué vecino usa cada uno está en la tabla `STYLES` de `src/server/Modules/NeighborRig.lua`. Los retratos del cuaderno los arma el servidor en `ReplicatedStorage.NeighborPortraits/<Id>` (los lee `src/shared/PortraitSource.lua`).

## Ronda 12: modelos propios de Blender

Se generan por código, se suben con `node tools/studio-bridge/subir.js Nombre=ruta.glb` (quedan en `workspace.Import_<Nombre>`) y se arman. Si ya están subidos, `subir.js Nombre=<asset id>` solo los inserta. La carpeta `docs/modelos` tiene que estar compartida en Asistente > Permisos de MCP > Acceso a archivos locales.

**Un solo mapa por textura.** Después de generar, pasar `tools/monsters/unmapa.py` (pinta el relieve dentro del color) y `achicar.py` (deja en 2048 solo caras y piso). Con tres mapas Roblox a veces no arma el paquete y la pieza sale blanca.

**Monstruos** (`Assets.Creatures`). Generar: `tools/monsters/monsters.py`. Armar: `tools/monsters/armar.luau`.

| Modelo | Asset id |
|---|---|
| Tomas | 124031090165095 |
| Pete | 129843429363760 |
| Carla | 77878831894630 |
| Dog (mascota) | 124140571599144 |
| Cat (mascota) | 86713513764424 |

**Muebles** (`Assets.Shop12`). Generar: `tools/props/props.py`.

| Modelo | Asset id |
|---|---|
| Phone | 126549555451776 |
| ATM | 98520113601517 |
| IceFreezer (también está en el patio) | 94266539565162 |
| FuseBox | 91125427381764 |
| DrinksFridge | 99804194871151 |

**Patio** (`Assets.Yard`, 40 piezas). Generar: `python tools/yard/surfaces.py ground west east back planks` y luego `blender -b -P tools/yard/yard.py -- <grupo>`. Armar: `node tools/yard/armar.js`, y después volver a correr `map/BuildMap.lua`. `YardGround.glb` y `YardWalls.glb` no están en el repo porque pesan; salen de esos dos scripts.

| Grupo | Qué trae | Asset id |
|---|---|---|
| YardGround | Piso en tres partes | 112400224945919 |
| YardWalls | Muros, pared de la tienda y cerca | 85930247176612 |
| YardBin | Contenedor, tapa, bolsas, llantas, tarimas | 106500670872928 |
| YardWall | Aire acondicionado, medidor, palanca, canaleta, escalera, lámpara, poste, base del neón | 95159144848766 |
| YardJunk | Tanque, cajas de refresco, carrito, árbol, portón (hoja aparte, `GateLeaf`), rejas, basura | 97618949558998 |
| YardNeon | Letras del letrero, una por una | 103183140012635 |
| YardKit | Bolsa, caja y hielo que se llevan en las manos | 87755217400829 |
