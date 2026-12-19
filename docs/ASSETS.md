# Modelos de la Creator Store y generados

Viven dentro del place (`ReplicatedStorage.Assets`), no en el repo. El mapa y Mr. Bag los usan si existen; si faltan, se arman con piezas.

## Productos (`ReplicatedStorage.Assets.Products.<Id>`)

| Id | Asset id | Partes |
|---|---|---|
| BubbleSoda | 12427623814 | 3 |
| Donuts | 4674491193 | 83 |
| Eggs | 8831271822 | 5 |
| CrunchyChips | 9595151125 | 1 |
| Bread | 13702423214 | 3 |
| Cookies | 9325774246 | 78 |
| Coffee | 1767034381 | 3 |
| Milk | 14217949336 | 9 |
| Soup | 628159860 | 3 |

Volver a insertarlos desde la PC: `node assets.js Staging BubbleSoda=12427623814 ...` (en `roblox-studio/`), que quita todos los scripts, y luego moverlos de `Assets.Staging` a `Assets.Products`.

Los de cube3D no sirven: cargan el modelo con un script y quedan vacíos al limpiarlos.

## Muebles y objetos (`ReplicatedStorage.Assets.Props.<Nombre>`)

| Nombre | Asset id | Partes |
|---|---|---|
| Plant | 79714290508842 | 5 |
| DeadPlant | 4830665938 | 12 |
| Chair | 12305178806 | 1 |
| Register | 3559550517 | 1 |
| Phone | 8947489471 | 22 |
| Radio | 9079050628 | 35 |
| Broom | 1588077468 | 1 |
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

## Mr. Bag (`ReplicatedStorage.Assets.MrBag`)

Avatar R15 generado con `generate_avatar` del MCP de Studio (pipeline npc), 15 MeshParts con texturas. Prompt: hombre altísimo y demacrado, piel gris pálida, brazos y dedos muy largos, encorvado, ojos negros hundidos, sonrisa enorme con dientes. El generador no puso la bolsa ni la sangre del prompt.

`MrBagModel` lo escala a 8.6 studs, mueve solo el HumanoidRootPart y reproduce las animaciones de Roblox de caminar (507777826) y de reposo (507766666).

En el Output salen avisos "ContentId ... No asset content representation found" de sus mallas; no afectan cómo se ve.
