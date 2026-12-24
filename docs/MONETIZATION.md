# Monetización de Don't Trust the Neighbors

## Estado: a la venta desde el 23 de diciembre de 2026 (menos Coins5000)

| Clave | Id | Precio | Tipo |
|---|---|---|---|
| VIP | 2130558998 | 299 | Pase |
| GuardDog | 2128638889 | 149 | Pase |
| ProFlashlight | 2130247115 | 149 | Pase |
| ExtraLife | 3750064027 | 39 | Producto |
| ReviveFriend | 3750064036 | 49 | Producto |
| Boost2x | 3750064041 | 49 | Producto |
| Coins500 | 3750064049 | 49 | Producto |
| Coins1500 | 3750064054 | 129 | Producto |
| Coins5000 | 3750064064 | 399 | Producto. **Retirado de la tienda (ronda 11).** El id se queda en Config solo para entregar un recibo viejo |

Los ids ya están en `Config.Monetization`. Un **pase** se compra una vez y dura para siempre; un **producto** se puede comprar muchas veces. No se pueden borrar, solo quitar de la venta. Para venderlos: Creator Dashboard > el juego > Monetización, o pedirlo a Claude. Roblox entrega al creador cerca del 70 %.

**Detección.** El servidor pregunta a Roblox (`GetProductInfoAsync`, campo `IsForSale`) al arrancar y cada 5 minutos. Lo que no está a la venta sale apagado con "Coming soon" y no abre ninguna ventana; al ponerlo a la venta se enciende solo. En la consola del servidor queda una línea por cambio: `[Tienda] VIP: a la venta`.

El premio diario "Reveal" ya no existe.

Regla de diseño: Robux solo para comodidad y apariencia. Las ventajas se notan pero no ganan la partida por ti. Con monedas del juego se consiguen la vida extra y casi todo lo de apariencia. Solo con Robux: Revive a Friend, 2x Coins, los tres pases (VIP con su etiqueta y linterna dorada, Guard Dog y Pro Flashlight) y los paquetes de monedas. La Pro Flashlight se parece a las mejoras Spare Batteries, pero no es la misma.

## Balance de monedas

Meta: un jugador solo que juega normal saca unas 150 a 165 monedas en una partida rápida completa. Equivocarse cuesta y cuesta más cada noche. Los montos están en `Config.Rewards`, `Config.Fines` y `Config.Chores`.

| Se gana por | Monedas |
|---|---|
| Venta correcta | 3 (+1 si el pedido es doble) |
| Copycat rechazado | 3 |
| Anomalía reportada | 1.5 (se acumulan las fracciones) |
| Tarea | 1 o 2 |
| Noche superada (rápido) | 5 |
| Noche superada (infinito) | 5 + 1 por escalón |
| Falsa Ms. Alice | 10 |
| Parkour del lobby | 20, una vez por día (UTC), sin multiplicadores |

| Se pierde (noches 1 a 5) | N1 | N2 | N3 | N4 | N5 | Quién paga |
|---|---|---|---|---|---|---|
| Reporte falso | 1 | 3 | 3 | 4 | 4 | quien reporta |
| Cortina a un vecino real | 3 | 5 | 5 | 6 | 6 | quien baja la cortina |
| Vecino sin atender | 2 | 3 | 3 | 4 | 4 | el equipo |
| Vender a un Copycat | 0 | 4 | 5 | 6 | 6 | quien vende |
| Ser atrapado | 0 | 3 | 3 | 4 | 4 | el atrapado, una vez por noche |

- En infinito las multas siguen la dificultad de la noche y desde el escalón 3 suben 1 por escalón, hasta 2 más.
- Good Excuse perdona la primera multa personal de la noche, sea cual sea.
- Si la noche se supera y el equipo vendió, rechazó un Copycat o reportó algo, cada quien cobra al menos 15 (antes del multiplicador).
- El resumen de cada noche muestra lo que entró por cada cosa, las multas y el total.

**La cuenta.** Sale de `python3 tools/economy_sim.py`, que lee los montos de `Config.lua`. Las frecuencias y los porcentajes de cada tipo de jugador son supuestos y están arriba en el script.

| Jugador solo | Ganado | Multas | Cobra por partida |
|---|---|---|---|
| Mediocre | 132 | 54 | **80** |
| Normal | 181 | 20 | **161** |
| Excelente | 207 | 3 | **204** |

El mediocre queda sostenido por el piso de 15. Son números calculados, no medidos, y con 2 a 4 jugadores no se volvieron a calcular (`Rewards.TeamScale` sigue en 1, 0.9, 0.82 y 0.76). Los saldos guardados no se tocan.

**Vida extra.** Cuesta 460 monedas o 39 R$. Con el paquete de 1,500 monedas, 460 salen en unos 40 R$, así que comprarla directo conviene un poco más. Revive a Friend no tiene precio en monedas.

## Catálogo

### Game passes (se compran una vez)

| Clave en Config | Nombre | Qué da | Precio propuesto |
|---|---|---|---|
| VIP | VIP | Monedas x2 para siempre, etiqueta VIP sobre la cabeza, linterna dorada | 299 R$ |
| GuardDog | Guard Dog | Un perro te sigue en la noche. Una vez por noche gruñe si una anomalía lleva más de 10 s sin reportar. No dice qué ni dónde. (En las noches 1 y 2 el juego ya avisa la zona a todos al aparecer la anomalía; el perro sigue sirviendo desde la noche 3.) | 149 R$ |
| ProFlashlight | Pro Flashlight | +50% de batería, haz más ancho (cono -0.08) y +4 de alcance | 149 R$ |

El pase llamativo que propongo es el perro: es lo que la gente quiere enseñar a sus amigos, se ve en pantalla y la ayuda es chica. La cámara de la puerta quedó como mejora con monedas (más abajo) para no repetir idea.

### Developer products (se pueden comprar varias veces)

| Clave en Config | Nombre | Qué da | Precio propuesto |
|---|---|---|---|
| ExtraLife | Extra Life | Revive al instante cuando te atrapa The Hollow Man, en un lugar seguro de la tienda y con 5 s de protección. Máximo 1 por noche por jugador. Si se compra fuera de una noche, queda guardada para la siguiente. | 39 R$ |
| ReviveFriend | Revive a Friend | Revive a un compañero atrapado. Máximo 1 vez por noche por compañero. | 49 R$ |
| Boost2x | 2x Coins (30 min) | Monedas x2 durante 30 minutos (se suma al VIP: VIP + impulso = x3) | 49 R$ |
| Coins500 | 500 Coins | 500 monedas | 49 R$ |
| Coins1500 | 1,500 Coins | 1,500 monedas | 129 R$ |

Precios ajustados el 20 dic 2026: VIP 299 y Guard Dog 149 (antes 399 y 249), Pro Flashlight 149, Extra Life 39 por uso y los paquetes de monedas se quedan igual.

### Tienda con monedas (sin Robux)

Los precios se piensan en partidas de unas 160 monedas.

**Provisiones** (duran una noche, se guardan hasta 9 de cada una). Al empezar la noche se gasta una de cada tipo; en la tarjeta se puede apagar para guardarla. La lupa y la vida extra solo se gastan al usarlas.

| Clave | Nombre | Qué da | Precio |
|---|---|---|---|
| SupplySlippers | Quiet Slippers | Los pasos suenan 40 % menos para Carla | 15 |
| SupplyBattery | Fresh Batteries | +40 % de batería | 20 |
| SupplyCoffee | Strong Coffee | Camina 12 % más rápido | 20 |
| SupplyCandy | Candy Jar | Los vecinos esperan 20 % más, para todo el equipo; no se acumula entre jugadores | 25 |
| SupplyMagnifier | Magnifying Glass | 3 usos (tecla V o botón): señala la anomalía más cercana. Si no hay ninguna, no gasta | 35 |
| SupplyLife | Extra Life | La misma vida extra de Robux | 460 |

**Mejoras** (para siempre): Door Bell 120, Gate Camera 220, Spare Film 280 (la cámara se usa dos veces), Good Excuse 250 (el primer error de la noche no cuesta), Quick Hands 390 (tareas 30 % más rápidas), Deep Pockets 550 (3 productos en la mano), Tip Jar 1,000 (+10 % de monedas), Spare Batteries I, II y III 120, 260 y 440.

**Mascotas:** Shop Cat 440, Parakeet 550 (va en el hombro), Stray Dog 660. Solo apariencia, también se ven en el lobby. Pueden ir junto al Guard Dog.

**Títulos:** New Hire 50, Night Owl 120, Copycat Hunter 280, Employee of the Month 550, Store Manager 1,100.

**Ropa:** gorras de color 80, blanca 120, Night Guard 220; Employee Vest 180, Night Shift Uniform 240, Hi-Vis Vest 290.

**Linternas:** colores 120, Ice 160, Rainbow 1,300 (cambia de color sola). La dorada viene con el VIP.

### Recompensa diaria (racha de 7 días, día UTC)

1. 30 monedas
2. 40 monedas
3. +10% de monedas en una noche
4. 60 monedas
5. +25% de batería en una noche
6. Extra Life
7. 100 monedas + Extra Life

Son 230 monedas por semana. Si se salta un día vuelve al día 1. Después del día 7 también vuelve al día 1. La ventana se abre sola al entrar al lobby si hay premio.

### Botón "Get 2x Coins"

Es el producto Boost2x (30 min). No hay anuncios recompensados en esta versión: la API de anuncios de Roblox exige elegibilidad y no pude comprobar sus nombres sin Studio, así que no la usé. Con id 0 el botón se oculta.

## Referencias de precios

La búsqueda web dio pocos datos exactos. Lo que sí encontré, con fuente, y lo que no:

| Juego | Dato | Fuente | Confianza |
|---|---|---|---|
| DOORS | Revives: 5 por 120 R$ en la tienda y en la pantalla de muerte (unos 24 R$ cada uno) | gamertweak.com/revive-doors-roblox y gameleap.com/articles/roblox-doors-how-to-get-use-revives | Media (guías de terceros) |
| DOORS | Otra guía dice 30 R$ por un revive | itemlevel.net | Baja |
| Pressure | Revivir cuesta fichas del juego y hay opción de pagar con Robux; no encontré el monto | urbanshade.org/Revives | Sin precio |
| Flicker (terror) | Pase de 999 R$ con monedas x1.5 y doble de victorias | robloxflicker.fandom.com/wiki/Gamepasses | Media |
| Piggy, The Mimic, That's Not My Neighbor | No encontré precios | Búsquedas sin resultado | Ninguna |

Con eso fijé Extra Life en 39 R$ (entre los 24 y 30 de DOORS, con margen porque aquí se usa una vez por noche y no se acumula en packs). El VIP quedó en 299 R$ y el Guard Dog en 149 R$ (el 20 dic 2026 bajaron desde 399 y 249): el 999 de Flicker incluye victorias dobles, que el nuestro no tiene, y un pase de ayuda como el perro no debería costar más que la linterna pro. Son propuestas, no cifras de mercado. Conviene probar 2 o 3 precios después de publicar y mirar las ventas en Creator Dashboard. Roblox aplica precios regionales a los productos dentro de la experiencia, así que cada jugador puede ver un monto distinto; el juego pide el precio real a Roblox cuando el id existe y solo usa estos números como respaldo.

## Cómo crear los ids (lo hace ella, después de publicar)

1. Publicar el juego en Roblox (Archivo > Publicar en Roblox).
2. Entrar a create.roblox.com > Creaciones > el juego.
3. Pases: Monetización > Pases > Crear un pase. Nombre y descripción como en la tabla (en inglés), imagen cuadrada, y activar "En venta" con el precio. Repetir para VIP, Guard Dog y Pro Flashlight.
4. Productos: Monetización > Productos del desarrollador > Crear. Nombre, precio y descripción como en la tabla. Repetir para los 6 productos.
5. Copiar el id de cada uno (está en la dirección de la página del pase o producto, el número largo).
6. Pegar cada id en `src/shared/Config.lua`, en `Config.Monetization.Passes` y `Config.Monetization.Products`. Mientras un id esté en 0 el botón dice "Coming soon".
7. Ir a Configuración del juego > Seguridad y activar "Habilitar el acceso de Studio a los servicios de API" para que se guarden los datos al probar.

Los nombres de las claves no se cambian (VIP, GuardDog, ProFlashlight, ExtraLife, ReviveFriend, Boost2x, Coins500, Coins1500, Coins5000). Si cambia la cantidad de monedas de un pack, se cambia también en `Config.Monetization.CoinPacks`.

## Probar en Studio

- Con ids en 0 o fuera de venta, en Studio los botones de Robux dicen "Test (R$ ...)" y dan el producto gratis sin cobrar. En el juego publicado dicen "Coming soon". Se apaga con `Config.Monetization.StudioTest = false`.
- Los pases simulados no se guardan; los productos de prueba sí cambian el perfil (si el acceso a API está activo).
- Para tener monedas en Studio: comprar "500 Coins" en modo Test.
- Ver una mascota, un título o una gorra sin comprarlos: `DebugGame:Invoke("wear", "PetCat")`, `"PetBird"`, `"TitleNightOwl"`; sin segundo dato se quita todo.
- Extra Life: dejar que The Hollow Man te atrape (`DebugGame:Invoke("chase")`). Sale el ofrecimiento con cuenta de 8 s. Si caen todos, la noche espera esos 8 s antes de perderse.
- Revive a Friend: con 2 jugadores (Test > Clients and Servers), uno atrapado y el otro aparece un botón arriba a la derecha.
- Recompensa diaria: se abre sola al entrar al lobby. Para repetirla hay que bajar `LastDaily` en el perfil.

## Cómo está hecho

- `PlayerService`: perfil con versión (campo `Version = 2`) y valores por defecto para cada campo nuevo; no se pierden monedas ni descubrimientos viejos. Se guarda con `UpdateAsync` (con reintentos), cada 60 s y al cerrar. Solo se escriben los campos que cambiaron; las monedas se guardan como diferencia para que dos servidores no se pisen. Las provisiones son contadores dentro de `Boosts` y se guardan igual, por diferencia: un perfil viejo empieza en 0 sin perder nada. `Equipped` guarda también `Companion`, `Title` y si cada provisión se usa sola (`UseSupplyCoffee = "On"` u `"Off"`).
- `MonetizationService`: `ProcessReceipt` guarda cada PurchaseId en el perfil y solo responde `PurchaseGranted` cuando el guardado salió bien. Los pases se leen con `UserOwnsGamePassAsync` (con reintentos, una vez por entrada) y `PromptGamePassPurchaseFinished`.
- `ShopAction` acepta además `ToggleSupply` y `Magnifier`. Las provisiones tienen un mínimo de 0.6 s entre compras, así un doble toque no compra dos.
- Remotes nuevos: `Pref` (SeenIntro y TutorialDone, solo booleanos), `ShopData`, `ShopAction`, `Offer`, `OpenShop`.
- Quien haga un kiosco en el lobby solo tiene que disparar `Remotes.OpenShop:FireClient(player)`.
