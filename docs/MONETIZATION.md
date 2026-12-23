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

Regla de diseño: Robux solo para comodidad y apariencia. Las ventajas se notan pero no ganan la partida por ti. Todo lo que se compra con Robux también se puede conseguir jugando, salvo el perro guardián, la etiqueta VIP y la linterna dorada.

## Balance de monedas (ronda 11)

Meta: una partida rápida completa deja de 220 a 260 monedas a un jugador que juega bien, y una noche suelta de 35 a 55.

| Por | Antes | Ahora |
|---|---|---|
| Venta correcta | 10 | 4 |
| Extra por pedido doble | 5 | 2 |
| Copycat rechazado | 15 | 4 |
| Anomalía reportada | 10 | 2 |
| Tarea | 3 a 5 | 1 o 2 |
| Noche superada (rápido) | 25 | 6 |
| Noche superada (infinito) | 25 + 5 por escalón | 6 + 2 por escalón |
| Falsa Ms. Alice | 50 | 12 |
| Reporte falso (noches 1 a 5) | 1, 2, 3, 4, 5 | 1, 2, 2, 3, 3 |
| Cortina a un vecino real | 5 | 3 |
| Vecino sin atender | 5 | 2 |

**La cuenta, con un jugador.** Un ciclo de cliente es la espera (`CustomerGap`) + 4.3 s de llegada + 20 s de atención + 5.5 s de salida, unos 38 a 42 s: de 5 a 6.5 clientes por noche. Se descuentan los segundos de persecución. Se supone que acierta 97 % de las ventas y 92 % de los Copycats, encuentra 60 % de las anomalías, hace 80 % de las tareas y se equivoca en un reporte cada dos noches.

| Jugador solo | N1 | N2 | N3 | N4 | N5 | Total |
|---|---|---|---|---|---|---|
| Flojo | 26 | 28 | 30 | 31 | 41 | 155 |
| Bueno | 38 | 42 | 45 | 48 | 59 | **232** |
| Casi perfecto | 46 | 51 | 57 | 61 | 72 | 287 |

La noche 5 pasa de 55 por las 12 monedas de la falsa Ms. Alice. En una partida buena salen unas 18 ventas, 11 Copycats, 26 anomalías y 18 tareas.

**Con más jugadores** pasa más (más clientes, casi el doble de anomalías, más tareas) y todos cobran lo del equipo. `Rewards.TeamScale` baja un poco cada ganancia: 1, 0.9, 0.82 y 0.76.

| Jugadores | Sin ajuste | Con ajuste | Contra uno solo |
|---|---|---|---|
| 1 | 232 | 232 | 1.00 |
| 2 | 277 | 249 | 1.07 |
| 3 | 325 | 265 | 1.14 |
| 4 | 384 | 290 | 1.25 |

El punto de partida que se había pensado (Copycat 6, reporte 4, noche 8, Ms. Alice 25) daba 328 con la misma cuenta, por eso quedó más bajo.

Son números calculados, no medidos. El 60 % de anomalías encontradas es de antes de las pistas nuevas de las noches 1 y 2: el total real puede quedar un poco más alto. Si cambia la frecuencia de anomalías o qué tan fáciles son de ver, el total se mueve: cada 10 % más de anomalías encontradas son unas 9 monedas por partida. Los saldos guardados no se tocaron: quien ya tenía monedas las conserva.

## Catálogo

### Game passes (se compran una vez)

| Clave en Config | Nombre | Qué da | Precio propuesto |
|---|---|---|---|
| VIP | VIP | Monedas x2 para siempre, etiqueta VIP sobre la cabeza, linterna dorada | 299 R$ |
| GuardDog | Guard Dog | Un perro te sigue en la noche. Una vez por noche gruñe si una anomalía lleva más de 10 s sin reportar y te dice la zona ("something changed by the window"). No marca el objeto exacto. (En las noches 1 y 2 el juego ya avisa la zona a todos al aparecer la anomalía; el perro sigue sirviendo desde la noche 3.) | 149 R$ |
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

Los precios se piensan en partidas de unas 240 monedas.

**Provisiones** (duran una noche, se guardan hasta 9 de cada una). Al empezar la noche se gasta una de cada tipo; en la tarjeta se puede apagar para guardarla. La lupa y la vida extra solo se gastan al usarlas.

| Clave | Nombre | Qué da | Precio |
|---|---|---|---|
| SupplySlippers | Quiet Slippers | Los pasos suenan 40 % menos para Carla | 15 |
| SupplyBattery | Fresh Batteries | +40 % de batería | 20 |
| SupplyCoffee | Strong Coffee | Camina 12 % más rápido | 20 |
| SupplyCandy | Candy Jar | Los vecinos esperan 20 % más, para todo el equipo; no se acumula entre jugadores | 25 |
| SupplyMagnifier | Magnifying Glass | 3 usos (tecla V o botón): señala la anomalía más cercana. Si no hay ninguna, no gasta | 35 |
| SupplyLife | Extra Life | La misma vida extra de Robux | 350 |

**Mejoras** (para siempre): Door Bell 120, Gate Camera 200, Spare Film 250 (la cámara se usa dos veces), Good Excuse 200 (el primer error de la noche no cuesta), Quick Hands 350 (tareas 30 % más rápidas), Deep Pockets 500 (3 productos en la mano), Tip Jar 900 (+10 % de monedas), Spare Batteries I, II y III 120, 240 y 400.

**Mascotas:** Shop Cat 400, Parakeet 500 (va en el hombro), Stray Dog 600. Solo apariencia, también se ven en el lobby. Pueden ir junto al Guard Dog.

**Títulos:** New Hire 50, Night Owl 120, Copycat Hunter 250, Employee of the Month 500, Store Manager 1,000.

**Ropa:** gorras de color 80, blanca 120, Night Guard 200; Employee Vest 180, Night Shift Uniform 220, Hi-Vis Vest 260.

**Linternas:** colores 120, Ice 160, Rainbow 1,200 (cambia de color sola). La dorada viene con el VIP.

### Recompensa diaria (racha de 7 días, día UTC)

1. 40 monedas
2. 60 monedas
3. +10% de monedas en una noche
4. 90 monedas
5. +25% de batería en una noche
6. Extra Life
7. 160 monedas + Extra Life

Son 350 monedas por semana. Si se salta un día vuelve al día 1. Después del día 7 también vuelve al día 1. La ventana se abre sola al entrar al lobby si hay premio.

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
