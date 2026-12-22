# Monetización de Don't Trust the Neighbors

## Estado: creados el 22 de diciembre de 2026, fuera de venta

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
| Coins5000 | 3750064064 | 399 | Producto |

Los ids ya están en `Config.Monetization`. Un **pase** se compra una vez y dura para siempre; un **producto** se puede comprar muchas veces. No se pueden borrar, solo quitar de la venta. Para venderlos: Creator Dashboard > el juego > Monetización, o pedirlo a Claude. Roblox entrega al creador cerca del 70 %.

El premio diario "Reveal" ya no existe: ahora da 150 monedas.

Regla de diseño: Robux solo para comodidad y apariencia. Las ventajas se notan pero no ganan la partida por ti. Todo lo que se compra con Robux también se puede conseguir jugando, salvo el perro, la etiqueta VIP y la linterna dorada.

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
| Coins5000 | 5,000 Coins | 5,000 monedas | 399 R$ |

Precios ajustados el 20 dic 2026: VIP 299 y Guard Dog 149 (antes 399 y 249), Pro Flashlight 149, Extra Life 39 por uso y los paquetes de monedas se quedan igual.

Con una partida completa se juntan unas 500 a 700 monedas, y la tienda de monedas cuesta unas 1,500 en total; por eso el paquete de 500 por 49 R$ no rompe el juego.

### Tienda con monedas (sin Robux)

- Spare Batteries I, II y III: +15% de batería cada una (150, 300, 500).
- Door Bell (200): avisa cuando un vecino va hacia la ventanilla.
- Gate Camera (250): tecla C, una vez por noche, dice quién está en la puerta.
- Linternas de color: roja, azul, verde (150) y morada (200). La dorada viene con el VIP.
- Gorras: negra, roja, verde (100) y Night Guard (250).
- Uniformes: Employee Vest (200), Night Shift Uniform (250), Hi-Vis Vest (300).

### Recompensa diaria (racha de 7 días, día UTC)

1. 100 monedas
2. Reveal an anomaly (un uso, tecla V, dice la zona de una anomalía activa)
3. +10% de monedas en una noche
4. 200 monedas
5. +25% de batería en una noche
6. Extra Life
7. 500 monedas + Extra Life

Si se salta un día vuelve al día 1. Después del día 7 también vuelve al día 1. La ventana se abre sola al entrar al lobby si hay premio.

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

- Con ids en 0, en Studio los botones de Robux dicen "Test (R$ ...)" y dan el producto gratis sin cobrar. En el juego publicado con id 0 dicen "Coming soon". Se apaga con `Config.Monetization.StudioTest = false`.
- Los pases simulados no se guardan; los productos de prueba sí cambian el perfil (si el acceso a API está activo).
- Extra Life: dejar que The Hollow Man te atrape (`DebugGame:Invoke("chase")`). Sale el ofrecimiento con cuenta de 8 s. Si caen todos, la noche espera esos 8 s antes de perderse.
- Revive a Friend: con 2 jugadores (Test > Clients and Servers), uno atrapado y el otro aparece un botón arriba a la derecha.
- Recompensa diaria: se abre sola al entrar al lobby. Para repetirla hay que bajar `LastDaily` en el perfil.

## Cómo está hecho

- `PlayerService`: perfil con versión (campo `Version = 2`) y valores por defecto para cada campo nuevo; no se pierden monedas ni descubrimientos viejos. Se guarda con `UpdateAsync` (con reintentos), cada 60 s y al cerrar. Solo se escriben los campos que cambiaron; las monedas se guardan como diferencia para que dos servidores no se pisen.
- `MonetizationService`: `ProcessReceipt` guarda cada PurchaseId en el perfil y solo responde `PurchaseGranted` cuando el guardado salió bien. Los pases se leen con `UserOwnsGamePassAsync` (con reintentos, una vez por entrada) y `PromptGamePassPurchaseFinished`.
- Remotes nuevos: `Pref` (SeenIntro y TutorialDone, solo booleanos), `ShopData`, `ShopAction`, `Offer`, `OpenShop`.
- Quien haga un kiosco en el lobby solo tiene que disparar `Remotes.OpenShop:FireClient(player)`.
