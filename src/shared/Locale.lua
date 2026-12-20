-- Locale (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > Locale
-- Traduce al espanol los textos del juego (todos estan escritos en ingles). Solo el cliente la usa, via
-- LocalizeController.client.lua, que recorre las interfaces y cambia el texto que se ve.
--
--   Locale.IsSpanish()    true si el jugador usa Roblox en espanol (o si forzo el idioma)
--   Locale.T(texto)       devuelve la traduccion, o el mismo texto si no hay traduccion o el jugador no esta en espanol
--   Locale.Translate(t)   igual que T pero sin mirar el idioma del jugador (para pruebas y herramientas)
--   Locale.IsKnown(t)     true si el texto tiene traduccion (o no hace falta traducirlo)
--
-- Para forzar el idioma en Studio: game.Players.LocalPlayer:SetAttribute("Language", "es")   ("en" para volver)
-- Si no existe el atributo, manda LocalizationService.RobloxLocaleId (luego el LocaleId del jugador y el del sistema).
--
-- Como esta armada la traduccion, de lo mas especifico a lo mas general:
--   1. ES: diccionario con el texto exacto en ingles (tambien se prueba linea por linea y oracion por oracion).
--   2. RULES: patrones de Lua para textos con numeros, nombres o productos. En la plantilla:
--        %1   captura tal cual              %t1  captura traducida            %l1  traducida y con minuscula inicial
--        %L1  lista ("Milk and Eggs") traducida y en minuscula     %m1  lista traducida
--        %n1  nombre con articulo ("el Sr. Tony")   %N1  igual con mayuscula    %a1  con "a"/"al" ("al Sr. Tony")
--   3. Las mayusculas sostenidas se sacan del diccionario ("SELL" sale de "Sell") si no hay entrada propia.
-- tools/locale_check.py revisa que todos los textos del repo tengan traduccion.

local Locale = {}

---------------------------------------------------------------------
-- Diccionario
---------------------------------------------------------------------
local ES = {
	-- Nombres propios que se quedan igual
	["The Hollow Man"] = "The Hollow Man",
	["The Smiler"] = "The Smiler",
	["Louie"] = "Louie",
	["Ned"] = "Ned",
	["Penny"] = "Penny",
	["Lily"] = "Lily",
	["Sam"] = "Sam",
	["VIP"] = "VIP",
	["Robux"] = "Robux",
	["SNACKS"] = "SNACKS",
	["Copycat"] = "Copycat",
	["Copycats"] = "Copycats",
	["SOLO"] = "SOLO",

	-- Titulos de vecinos y la duena (los nombres con titulo salen de RULES)
	["Ms. Alice"] = "Sra. Alice",
	["Ms. Alice :)"] = "Sra. Alice :)",
	["the neighbor"] = "el vecino",

	-- Colores, mascotas, si/no
	["Orange"] = "Naranja", ["Purple"] = "Morado", ["Green"] = "Verde", ["Pink"] = "Rosa", ["Blue"] = "Azul",
	["Red"] = "Rojo", ["Yellow"] = "Amarillo", ["Navy"] = "Azul marino", ["Black"] = "Negro", ["Gray"] = "Gris",
	["White"] = "Blanco", ["Brown"] = "Marrón",
	["None"] = "Ninguna", ["Cat"] = "Gato", ["Dog"] = "Perro", ["Bird"] = "Pájaro",
	["Yes"] = "Sí", ["No"] = "No", ["Nothing"] = "Nada",

	-- Voces (boton de la carta y susurros de los monstruos)
	["Listen"] = "Escuchar", ["Stop"] = "Parar",
	["I see you..."] = "Te veo...",
	["Come back..."] = "Vuelve...",
	["Don't look away..."] = "No apartes la vista...",
	["Behind you..."] = "Detrás de ti...",
	["Stay still..."] = "Quédate quieto...",
	["Hee hee hee..."] = "Ji ji ji...",
	["Smile for me..."] = "Sonríeme...",
	["Why aren't you smiling?"] = "¿Por qué no sonríes?",
	["Found you..."] = "Te encontré...",

	-- Productos y lugares
	["Bubble Soda"] = "Soda burbuja",
	["Donuts"] = "Donas",
	["Eggs"] = "Huevos",
	["Crunchy Chips"] = "Papas crujientes",
	["White Bread"] = "Pan blanco",
	["Choco Cookies"] = "Galletas de chocolate",
	["Morning Coffee"] = "Café de la mañana",
	["Milk"] = "Leche",
	["Tomato Soup"] = "Sopa de tomate",
	["Orange Juice"] = "Jugo de naranja",
	["Frozen Pizza"] = "Pizza congelada",
	["Toilet Paper"] = "Papel higiénico",
	["Peanut Butter"] = "Mantequilla de maní",
	["Moon Cheese"] = "Queso de luna",
	["Left-Handed Spoons"] = "Cucharas para zurdos",
	["Whispering Water"] = "Agua susurrante",
	["Bottled Fog"] = "Niebla embotellada",
	["Blue Moon Juice"] = "Jugo luna azul",
	["Glow Gum"] = "Chicle brillante",
	["Square Eggs"] = "Huevos cuadrados",
	["Invisible Bread"] = "Pan invisible",
	["A Bag of Bags"] = "Una bolsa de bolsas",
	["Bread"] = "Pan",
	["Soup"] = "Sopa",
	["Coffee"] = "Café",
	["Cooler"] = "Cuarto frío",
	["Storeroom"] = "Bodega",
	["Shelf"] = "Estante",
	["Their order"] = "Su pedido",

	-- Barra superior y panel de la ventanilla
	["Lobby"] = "Sala",
	["Before the shift"] = "Antes del turno",
	["Holding: nothing"] = "Llevas: nada",
	["Sell"] = "Vender",
	["Close the shutter"] = "Bajar la cortina",
	["Open the gate"] = "Abrir la reja",
	["Delivered"] = "Entregado",
	["Not sold here"] = "No lo vendemos",
	["Rules"] = "Reglas",
	["Tab Book (Q)"] = "Cuaderno (Q)",
	["Report (R)"] = "Reportar (R)",
	["Flashlight (F)"] = "Linterna (F)",
	["No battery"] = "Sin batería",
	["or as soon as everyone presses I'M READY"] = "o apenas todos presionen ¡ESTOY LISTO!",
	["Nothing there. Aim at something in the store."] = "No hay nada ahí. Apunta a algo de la tienda.",
	["The Hollow Man got you. Waiting for the night to end..."] = "The Hollow Man te atrapó. Esperando a que termine la noche...",

	-- Avisos de monstruos
	["The Smiler is in the store!"] = "¡The Smiler está en la tienda!",
	["Do not look away from it."] = "No le quites la vista de encima.",
	["Your battery is empty! Hide in the storeroom or the cooler."] = "¡Se acabó la batería! Escóndete en la bodega o en el cuarto frío.",
	["Press F to push him back!"] = "¡Presiona F para empujarlo!",
	["Tap the flashlight button to push him back!"] = "¡Toca el botón de la linterna para empujarlo!",
	["You can also hide in the storeroom or the cooler. Shut the door with E."] = "También puedes esconderte en la bodega o en el cuarto frío. Cierra la puerta con E.",
	["You can also hide in the storeroom or the cooler. Shut the door behind you."] = "También puedes esconderte en la bodega o en el cuarto frío. Cierra la puerta detrás de ti.",
	["The Hollow Man is after you!"] = "¡The Hollow Man te persigue!",
	["The Hollow Man is in the store!"] = "¡The Hollow Man está en la tienda!",
	["HIDE in the storeroom or cooler and shut the door, or push him back with your flashlight (F)!"] = "¡ESCÓNDETE en la bodega o en el cuarto frío y cierra la puerta, o empújalo con la linterna (F)!",
	["It only moves when nobody is looking. Keep your eyes on it and restore power at the fuse box!"] = "Solo se mueve cuando nadie lo mira. No le quites los ojos de encima y restablece la luz en la caja de fusibles.",
	["The Hollow Man left... for now."] = "The Hollow Man se fue... por ahora.",
	["The Smiler left... for now."] = "The Smiler se fue... por ahora.",
	["The power is back. The Smiler is gone."] = "Volvió la luz. The Smiler se fue.",
	["Power restored! The Smiler is gone."] = "¡Volvió la luz! The Smiler se fue.",
	["The lights are dying... The Smiler is in the store!"] = "Las luces se están apagando... ¡The Smiler está en la tienda!",
	["Something smashed through the side window!"] = "¡Algo rompió la ventana lateral!",
	["Something kicked in the back door!"] = "¡Algo tumbó la puerta de atrás de una patada!",
	["Something crawled out of the ceiling vent!"] = "¡Algo salió arrastrándose del ducto del techo!",
	["Something tore through the front gate!"] = "¡Algo reventó la reja del frente!",
	["Something got in..."] = "Algo entró...",
	["Too many strange things in the store. Something got in!"] = "Demasiadas cosas raras en la tienda. ¡Algo entró!",
	["The lights went out... someone is banging on the gate."] = "Se fue la luz... alguien golpea la reja.",
	["The phone rang and rang... then it went quiet."] = "El teléfono sonó y sonó... y luego se quedó en silencio.",
	["The radio turned itself on. Only static... and a whisper."] = "La radio se prendió sola. Solo estática... y un susurro.",
	["Someone is walking on the roof."] = "Alguien camina por el techo.",
	["A light drizzle tonight."] = "Esta noche cae una llovizna ligera.",
	["The rain is coming down hard."] = "La lluvia cae con fuerza.",
	["Thick fog is rolling in."] = "Llega una niebla espesa.",
	["WOOF! WOOF!"] = "¡GUAU! ¡GUAU!",

	-- Mensajes de la noche (GameManager)
	["Don't trust the neighbors."] = "No confíes en los vecinos.",
	["The dog outside seems nervous tonight."] = "El perro de afuera se ve nervioso esta noche.",
	["The store feels different tonight."] = "La tienda se siente distinta esta noche.",
	["Ms. Alice left in a hurry."] = "La Sra. Alice se fue con prisa.",
	["Last night."] = "Última noche.",
	["Remember her note."] = "Recuerda su nota.",
	["Last night. Remember her note."] = "Última noche. Recuerda su nota.",
	["There is no one at the window."] = "No hay nadie en la ventanilla.",
	["Thank you, sweetie..."] = "Gracias, cariño...",
	["That was NOT Ms. Alice!"] = "¡Esa NO era la Sra. Alice!",
	["Ms. Alice never comes at night. Good call."] = "La Sra. Alice nunca viene de noche. Buena decisión.",
	["Thank youuuu..."] = "Graciaaaas...",
	["Thanks, see you tomorrow!"] = "¡Gracias, hasta mañana!",
	["Good call. That was a Copycat."] = "Buena decisión. Era un Copycat.",
	["Hey! It's really me..."] = "¡Oye! De verdad soy yo...",
	["Nothing strange there. You lost a few coins."] = "No hay nada raro ahí. Perdiste unas monedas.",
	["Sweetie? ...Fine. I'll wait."] = "¿Cariño? ...Bueno. Esperaré.",
	["Nobody is attending? I'll come back later."] = "¿Nadie atiende? Vuelvo más tarde.",
	["The Hollow Man took over the store. Try again."] = "The Hollow Man se apoderó de la tienda. Inténtalo de nuevo.",
	["Read the rules and the tab book. The shift starts when everyone is ready."] = "Lee las reglas y el cuaderno. El turno empieza cuando todos estén listos.",
	["Pick a pad with your group to start the night shift."] = "Elige una plataforma con tu grupo para empezar el turno de noche.",

	-- Frases de los vecinos
	["Evening!"] = "¡Buenas noches!",
	["Good evening!"] = "¡Buenas noches!",
	["Hi there!"] = "¡Hola!",
	["Hello!"] = "¡Hola!",
	["Cold night, huh?"] = "Qué noche tan fría, ¿no?",
	["Sorry to bother you."] = "Perdón por molestar.",
	["Quiet night, isn't it?"] = "Noche tranquila, ¿verdad?",
	["Put it on my tab."] = "Anótalo en mi cuenta.",
	["My tab is clear."] = "Mi cuenta está limpia.",
	["I'm all paid up."] = "Estoy al corriente.",
	["Thank you! Stay warm."] = "¡Gracias! Abrígate.",
	["Appreciate it. Goodnight!"] = "Te lo agradezco. ¡Buenas noches!",
	["Perfect, thanks. Lock up tonight!"] = "Perfecto, gracias. ¡Cierra bien esta noche!",
	["Thanks. Thanks. Thanks."] = "Gracias. Gracias. Gracias.",
	["Much obliged... much obliged..."] = "Muy agradecido... muy agradecido...",
	["Everything okay in there?"] = "¿Todo bien ahí adentro?",
	["I'll catch my death out here."] = "Me voy a congelar aquí afuera.",
	["Aren't you going to open?"] = "¿No vas a abrir?",
	["Look at me. Look at me."] = "Mírame. Mírame.",
	["I don't owe anything."] = "No te debo nada.",
	["Hello? I don't have all night."] = "¿Hola? No tengo toda la noche.",
	["Could you hurry up a little?"] = "¿Podrías apurarte un poco?",
	["It's cold out here..."] = "Hace frío aquí afuera...",
	["Is anyone working tonight?"] = "¿Alguien trabaja esta noche?",
	["I can wait. I can wait a long time."] = "Puedo esperar. Puedo esperar mucho tiempo.",
	["Open up. Open up. Open up."] = "Abre. Abre. Abre.",
	["Why are you looking at me like that?"] = "¿Por qué me miras así?",
	["Sweetie, it's freezing. Please open the gate."] = "Cariño, me estoy congelando. Por favor, abre la reja.",
	["Sweetie, it's Ms. Alice. My car broke down and my phone is dead. Could you let me in to call someone?"] = "Cariño, soy la Sra. Alice. Se me descompuso el carro y mi teléfono no tiene batería. ¿Me dejas entrar para llamar a alguien?",
	["Hello, dear. Ms. Alice here. I came to check the register. Open up, would you?"] = "Hola, querida. Habla la Sra. Alice. Vine a revisar la caja. ¿Me abres?",
	["Please, sweetie. It's so cold out here."] = "Por favor, cariño. Hace mucho frío aquí afuera.",
	["Don't make an old woman wait outside, dear."] = "No hagas esperar afuera a una anciana, querida.",
	["Don't bother with the tab book, sweetie. Just open the gate."] = "No te molestes con el cuaderno, cariño. Solo abre la reja.",
	["And could you turn that flashlight off? It hurts my eyes."] = "¿Y podrías apagar esa linterna? Me lastima los ojos.",
	["I only want to count the bags. All of them."] = "Solo quiero contar las bolsas. Todas.",
	["Hi sweetie, it's me, Ms. Alice. I forgot my keys. Could you open the gate for me?"] = "Hola, cariño, soy yo, la Sra. Alice. Olvidé mis llaves. ¿Me abres la reja?",

	-- Cuaderno
	["SHIRT"] = "CAMISA", ["PANTS"] = "PANTALÓN", ["GLASSES"] = "LENTES", ["HAT"] = "SOMBRERO", ["PET"] = "MASCOTA",
	["ALWAYS BUYS"] = "SIEMPRE COMPRA", ["OWES"] = "DEBE",
	["NEIGHBORS"] = "VECINOS", ["ANOMALIES"] = "ANOMALÍAS", ["RULES"] = "REGLAS",
	["Search by name"] = "Buscar por nombre",
	["No neighbor with that name."] = "Ningún vecino con ese nombre.",
	["Next"] = "Siguiente",
	["No pages found"] = "No hay páginas",
	["Seen at the window"] = "Visto en la ventanilla",
	["Hasn't come by yet"] = "Aún no ha venido",
	["Compare every detail with the neighbor at the window."] = "Compara cada detalle con el vecino de la ventanilla.",
	-- Zona de cada anomalia (el cuaderno la muestra en mayusculas, sin espacios)
	["WINDOW"] = "VENTANA", ["WALLLEFT"] = "PARED IZQ.", ["WALLRIGHT"] = "PARED DER.", ["WALLBACK"] = "PARED FONDO",
	["FRIDGE"] = "REFRI", ["CEILING"] = "TECHO", ["SHELVES"] = "ESTANTES", ["CORNER"] = "ESQUINA", ["FLOOR"] = "PISO",
	["COUNTER"] = "MOSTRADOR", ["STORE"] = "TIENDA",

	-- Carta, reportes, tutorial, cinematica
	["I'M READY"] = "¡ESTOY LISTO!",
	["WAITING..."] = "ESPERANDO...",
	["CLOSE"] = "CERRAR",
	["CANCEL"] = "CANCELAR",
	["don't look at it for long"] = "no lo mires por mucho tiempo",
	["this is NOT your neighbor"] = "este NO es tu vecino",
	["Don't open the gate unless you have to. Check every customer in the book first."] = "No abras la reja si no es necesario. Primero revisa a cada cliente en el cuaderno.",
	["Your shift runs from 10 PM to 5 AM."] = "Tu turno va de 10 PM a 5 AM.",
	["REPORT MODE"] = "MODO REPORTE",
	["Click the thing that changed. Press R or Esc to cancel."] = "Haz clic en lo que cambió. Presiona R o Esc para cancelar.",
	["Tap the thing that changed."] = "Toca lo que cambió.",
	["Skip tutorial"] = "Saltar tutorial",
	["Done"] = "Listo",
	["Neighbors will come to the window to buy things. Stay near the counter and wait for the first one."] = "Los vecinos vendrán a la ventanilla a comprar. Quédate cerca del mostrador y espera al primero.",
	["A neighbor is at the window. Press Q to open the tab book."] = "Hay un vecino en la ventanilla. Presiona Q para abrir el cuaderno.",
	["A neighbor is at the window. Tap the BOOK button to open the tab book."] = "Hay un vecino en la ventanilla. Toca el botón CUADERNO para abrir el cuaderno.",
	["They asked for something the store does not sell. That is a bad sign."] = "Pidió algo que la tienda no vende. Mala señal.",
	["If everything matches, press Sell. If anything is different, close the shutter. A Copycat always has one or two details changed."] = "Si todo coincide, presiona Vender. Si algo es distinto, baja la cortina. Un Copycat siempre tiene uno o dos detalles cambiados.",
	["Sometimes something in the store changes on its own. Press R, then click on the thing that looks different. A wrong report costs coins."] = "A veces algo de la tienda cambia solo. Presiona R y haz clic en lo que se vea distinto. Un reporte equivocado cuesta monedas.",
	["Sometimes something in the store changes on its own. Tap REPORT, then tap the thing that looks different. A wrong report costs coins."] = "A veces algo de la tienda cambia solo. Toca REPORTAR y luego toca lo que se vea distinto. Un reporte equivocado cuesta monedas.",
	["That is everything you need. Good luck out there!"] = "Eso es todo lo que necesitas. ¡Buena suerte!",
	["Ms. Alice owns the corner store at the end of the street."] = "La Sra. Alice tiene la tiendita de la esquina, al final de la calle.",
	["She never comes to the store at night. Tonight you cover her shift, from 10 PM to 5 AM."] = "Ella nunca viene a la tienda de noche. Esta noche cubres su turno, de 10 PM a 5 AM.",
	["The neighbors come to the window to buy their things."] = "Los vecinos llegan a la ventanilla a comprar sus cosas.",
	["But some of them are not who they say they are."] = "Pero algunos no son quienes dicen ser.",
	["Keep an eye on the store, too. Things change when you are not looking."] = "Vigila también la tienda. Las cosas cambian cuando no estás mirando.",
	["If the lights go out, hide in the cooler and close the door."] = "Si se va la luz, escóndete en el cuarto frío y cierra la puerta.",
	["Or in the storeroom. Shut the door behind you."] = "O en la bodega. Cierra la puerta detrás de ti.",
	["Because something pale and hollow walks this store at night."] = "Porque algo pálido y hueco camina por esta tienda de noche.",
	["DON'T TRUST THE NEIGHBORS"] = "NO CONFÍES EN LOS VECINOS",
	["Make it to 5 AM."] = "Llega hasta las 5 AM.",
	["Press Space or Enter to skip"] = "Presiona Espacio o Enter para saltar",
	["Tap anywhere to skip"] = "Toca en cualquier lugar para saltar",

	-- Ayuda de reglas (linterna y controles)
	["FLASHLIGHT"] = "LINTERNA",
	["Press F to turn it on."] = "Presiona F para encenderla.",
	["Tap the LIGHT button to turn it on."] = "Toca el botón LUZ para encenderla.",
	["Shine it at The Hollow Man to push him back."] = "Apúntala a The Hollow Man para empujarlo.",
	["It only drains while the light is on, and it refills every night."] = "Solo se gasta mientras está encendida y se recarga cada noche.",
	["Save it for when he is chasing you."] = "Guárdala para cuando te persiga.",
	["CONTROLS"] = "CONTROLES",
	["Q opens the tab book."] = "Q abre el cuaderno.",
	["R starts a report."] = "R inicia un reporte.",
	["F turns the flashlight on or off."] = "F enciende o apaga la linterna.",
	["E grabs products and opens doors."] = "E agarra productos y abre puertas.",
	["Use the BOOK, REPORT and LIGHT buttons on the right side of the screen."] = "Usa los botones CUADERNO, REPORTAR y LUZ del lado derecho de la pantalla.",
	["Tap the prompts on the screen to grab products and use doors."] = "Toca los avisos en pantalla para agarrar productos y usar las puertas.",

	-- Botones del celular
	["BOOK"] = "CUADERNO", ["REPORT"] = "REPORTAR", ["LIGHT"] = "LUZ", ["EMPTY"] = "VACÍA",

	-- Tienda, recompensa diaria y ofertas
	["Shop"] = "Tienda",
	["Coins"] = "Monedas",
	["Cosmetics"] = "Cosméticos",
	["SHOP"] = "TIENDA",
	["DAILY"] = "DIARIO",
	["Open shop"] = "Abrir tienda",
	["Game passes (yours forever)"] = "Pases de juego (tuyos para siempre)",
	["Lives and boosts"] = "Vidas y potenciadores",
	["Coin packs"] = "Paquetes de monedas",
	["Flashlight"] = "Linterna",
	["Store gear"] = "Equipo de la tienda",
	["Flashlight colors"] = "Colores de linterna",
	["Caps"] = "Gorras",
	["Uniforms"] = "Uniformes",
	["Classic Flashlight"] = "Linterna clásica",
	["No cap"] = "Sin gorra",
	["Default clothes"] = "Ropa normal",
	["No extra cost."] = "Sin costo extra.",
	["Owned"] = "Comprado",
	["Coming soon"] = "Próximamente",
	["Coming soon!"] = "¡Próximamente!",
	["Locked"] = "Bloqueado",
	["Equipped"] = "Puesto",
	["Equip"] = "Equipar",
	["Loading..."] = "Cargando...",
	["Your data is still loading"] = "Tus datos aún se están cargando",
	["Your data is still loading. Try again in a moment."] = "Tus datos aún se están cargando. Inténtalo de nuevo en un momento.",
	["Daily reward"] = "Recompensa diaria",
	["Come back every day. If you skip a day, the streak starts over."] = "Vuelve cada día. Si te saltas un día, la racha empieza de nuevo.",
	["Claim"] = "Reclamar",
	["Claimed"] = "Reclamado",
	["Come back tomorrow"] = "Vuelve mañana",
	["Reveal an anomaly"] = "Revelar una anomalía",
	["One use. Press V in a night to see where something changed."] = "Un uso. Presiona V durante una noche para ver dónde cambió algo.",
	["+10% tips"] = "+10% de propinas",
	["One night. 10% more coins at the end of the shift."] = "Una noche. 10% más de monedas al final del turno.",
	["Extra battery"] = "Batería extra",
	["One night. +25% flashlight battery."] = "Una noche. +25% de batería en la linterna.",
	["Extra Life"] = "Vida extra",
	["Come back once after The Hollow Man gets you."] = "Vuelve una vez después de que The Hollow Man te atrape.",
	["500 Coins + Extra Life"] = "500 monedas + Vida extra",
	["The Hollow Man got you!"] = "¡The Hollow Man te atrapó!",
	["Come back now with an Extra Life."] = "Vuelve ahora con una Vida extra.",
	["Revive now"] = "Revivir ahora",
	["No thanks"] = "No, gracias",
	["Waiting for the purchase..."] = "Esperando la compra...",
	["Get 2x Coins"] = "Monedas x2",
	["Reveal (V)"] = "Revelar (V)",
	["Gate Camera (C)"] = "Cámara (C)",

	-- Pases, productos y mejoras (Config.Shop)
	["Guard Dog"] = "Perro guardián",
	["Pro Flashlight"] = "Linterna Pro",
	["Revive a Friend"] = "Revivir a un amigo",
	["2x Coins (30 min)"] = "Monedas x2 (30 min)",
	["Spare Batteries I"] = "Pilas de repuesto I",
	["Spare Batteries II"] = "Pilas de repuesto II",
	["Spare Batteries III"] = "Pilas de repuesto III",
	["+15% flashlight battery"] = "+15% de batería en la linterna",
	["Door Bell"] = "Campanita",
	["A bell rings when a neighbor reaches the window."] = "Suena una campanita cuando un vecino llega a la ventanilla.",
	["Gate Camera"] = "Cámara de la reja",
	["Press C once per night to see who is at the gate."] = "Presiona C una vez por noche para ver quién está en la reja.",
	["Red Flashlight"] = "Linterna roja", ["Blue Flashlight"] = "Linterna azul", ["Green Flashlight"] = "Linterna verde",
	["Purple Flashlight"] = "Linterna morada", ["Golden Flashlight"] = "Linterna dorada",
	["Black Cap"] = "Gorra negra", ["Red Cap"] = "Gorra roja", ["Green Cap"] = "Gorra verde", ["Night Guard Cap"] = "Gorra de guardia nocturno",
	["Employee Vest"] = "Chaleco de empleado", ["Night Shift Uniform"] = "Uniforme de turno de noche", ["Hi-Vis Vest"] = "Chaleco reflectante",
	["2x coins forever, a VIP tag and a golden flashlight."] = "Monedas x2 para siempre, una etiqueta VIP y una linterna dorada.",
	["A dog follows you and growls once a night when something in the store has changed."] = "Un perro te sigue y gruñe una vez por noche cuando algo de la tienda cambió.",
	["+50% battery and a wider beam."] = "+50% de batería y un haz más ancho.",
	["Come back right away when The Hollow Man gets you. One per night."] = "Vuelve de inmediato cuando The Hollow Man te atrape. Una por noche.",
	["Bring back a teammate who was caught."] = "Trae de vuelta a un compañero atrapado.",
	["Double coins for 30 minutes."] = "Monedas dobles por 30 minutos.",
	["A small pile of coins."] = "Un montoncito de monedas.",
	["A bag of coins."] = "Una bolsa de monedas.",
	["A big chest of coins."] = "Un gran cofre de monedas.",

	-- Avisos de monetizacion (MonetizationService)
	["by the window"] = "junto a la ventana",
	["on the left wall"] = "en la pared izquierda",
	["on the right wall"] = "en la pared derecha",
	["on the back wall"] = "en la pared del fondo",
	["near the fridge"] = "cerca del refri",
	["up on the ceiling"] = "arriba, en el techo",
	["around the shelves"] = "entre los estantes",
	["in a corner"] = "en una esquina",
	["on the floor"] = "en el piso",
	["near the counter"] = "cerca del mostrador",
	["somewhere in the store"] = "en algún lugar de la tienda",
	["You already used an Extra Life tonight."] = "Ya usaste una Vida extra esta noche.",
	["Extra Life used. Stay safe!"] = "Vida extra usada. ¡Cuídate!",
	["That player is not caught."] = "Ese jugador no está atrapado.",
	["2x coins for 30 minutes!"] = "¡Monedas x2 por 30 minutos!",
	["Pro Flashlight is ready from the next night."] = "La Linterna Pro estará lista desde la próxima noche.",
	["You already own this."] = "Ya tienes esto.",
	["The store is not available right now."] = "La tienda no está disponible por ahora.",
	["Buy the previous upgrade first."] = "Compra primero la mejora anterior.",
	["Not enough coins."] = "No te alcanzan las monedas.",
	["You have no Reveal left. Claim it in the daily rewards."] = "No te quedan Revelaciones. Reclámalas en las recompensas diarias.",
	["Nothing strange in the store right now."] = "No hay nada raro en la tienda por ahora.",
	["The gate camera is out of battery for tonight."] = "La cámara de la reja se quedó sin batería por esta noche.",
	["Camera: the gate is empty."] = "Cámara: no hay nadie en la reja.",
	["Ding-dong! Someone is coming to the window."] = "¡Ding-dong! Alguien viene a la ventanilla.",
	["Daily reward active: +10% tips tonight."] = "Recompensa diaria activa: +10% de propinas esta noche.",
	["Daily reward active: extra flashlight battery tonight."] = "Recompensa diaria activa: batería extra en la linterna esta noche.",
	["You can use an Extra Life when The Hollow Man catches you. It is saved for later."] = "Puedes usar una Vida extra cuando The Hollow Man te atrape. Queda guardada para después.",
	["Nobody to revive right now."] = "No hay a quién revivir ahora.",

	-- Prompts de la tienda y el lobby
	["Grab"] = "Agarrar",
	["Open"] = "Abrir",
	["Close"] = "Cerrar",
	["Read"] = "Leer",
	["Note"] = "Nota",
	["Restore power"] = "Restablecer la luz",
	["Fuse box"] = "Caja de fusibles",

	-- Lobby: pantalla, letreros y aros
	["ALICE'S CORNER STORE"] = "TIENDITA DE ALICE",
	["OPEN"] = "ABIERTO",
	["DUO"] = "DÚO", ["TRIO"] = "TRÍO", ["SQUAD"] = "ESCUADRA",
	["WAITING"] = "ESPERANDO", ["IN PROGRESS"] = "EN CURSO", ["READY"] = "LISTO",
	["HOW TO PLAY"] = "CÓMO JUGAR",
	["Stand on a ring with your group to start the night shift."] = "Párate en un aro con tu grupo para empezar el turno de noche.",
	["MS. ALICE'S CORNER STORE"] = "LA TIENDITA DE LA SRA. ALICE",
	["Ms. Alice has handed you the keys to her little corner store. Just for a few nights."] = "La Sra. Alice te dio las llaves de su tiendita. Solo por unas noches.",
	["THE NEIGHBORS"] = "LOS VECINOS",
	["After dark, the neighbors come to the window to buy something. You know every one of them."] = "Al caer la noche, los vecinos llegan a la ventanilla a comprar algo. Los conoces a todos.",
	["THE COPYCATS"] = "LOS COPYCATS",
	["Some of them are not who they say they are. A shirt, a hat, a pet. One detail is always off."] = "Algunos no son quienes dicen ser. Una camisa, un sombrero, una mascota. Siempre hay un detalle que no cuadra.",
	["MR. BAG"] = "MR. BAG",
	["Sell to a Copycat and he gets in. Hide, and keep your flashlight on him."] = "Véndele a un Copycat y él entra. Escóndete y apúntale con la linterna.",
	["Check the tab book."] = "Revisa el cuaderno.",
	["Sell or shut the shutter."] = "Vende o baja la cortina.",
	["Report anomalies."] = "Reporta las anomalías.",

	-- Notas de Ms. Alice
	["NIGHT SHIFT RULES"] = "REGLAS DEL TURNO DE NOCHE",
	["Welcome to the night shift. Stay calm and follow the rules."] = "Bienvenido al turno de noche. Mantén la calma y sigue las reglas.",
	["1. Check the tab book before you sell. Clothes, glasses, hat, pet, order, debt. All of it."] = "1. Revisa el cuaderno antes de vender. Ropa, lentes, sombrero, mascota, pedido, deuda. Todo.",
	["2. If anything is wrong, pull the shutter down. Don't argue with it."] = "2. Si algo no cuadra, baja la cortina. No discutas con eso.",
	["3. Never open the gate after midnight."] = "3. Nunca abras la reja después de la medianoche.",
	["4. If something in the store changes, press R and click on it. Don't let changes pile up."] = "4. Si algo de la tienda cambia, presiona R y haz clic en eso. No dejes que los cambios se acumulen.",
	["5. If the lights die, hide in the storeroom or the cooler and shut the door. He won't open it."] = "5. Si se va la luz, escóndete en la bodega o en el cuarto frío y cierra la puerta. Él no la abre.",
	["6. The flashlight keeps him back. The battery doesn't last."] = "6. La linterna lo mantiene lejos. La batería no dura.",
	["7. Ms. Alice never comes at night."] = "7. La Sra. Alice nunca viene de noche.",
	["Your shift ends at 5 AM."] = "Tu turno termina a las 5 AM.",
	["Torn page"] = "Página rota",
	["Tuesday. Mrs. Martha came to the window twice tonight. The second one smiled too wide and asked for square eggs. I shut the gate and the dog barked at the street for an hour."] = "Martes. La Sra. Martha vino dos veces a la ventanilla esta noche. La segunda sonreía demasiado y pidió huevos cuadrados. Cerré la reja y el perro le ladró a la calle durante una hora.",
	["Keep the flashlight close. It doesn't like the light."] = "Ten la linterna a la mano. No le gusta la luz.",
	["Note under the register"] = "Nota bajo la caja",
	["If the store starts changing, write it in the book right away. The calendar, the clock, my photo. Anything."] = "Si la tienda empieza a cambiar, anótalo en el cuaderno enseguida. El calendario, el reloj, mi foto. Lo que sea.",
	["When too many things change, HE gets in. If that happens, hide in the storeroom or the cooler and close the door. He won't open it."] = "Cuando cambian demasiadas cosas, ÉL entra. Si pasa, escóndete en la bodega o en el cuarto frío y cierra la puerta. Él no la abre.",
	["I found plastic bags behind the cooler today. Dozens of them, all tied in knots. They were still warm."] = "Hoy encontré bolsas de plástico detrás del cuarto frío. Docenas, todas amarradas con nudos. Todavía estaban tibias.",
	["I'm leaving the store to you for a few nights. Don't wait up for me."] = "Te dejo la tienda por unas noches. No me esperes.",
	["Last page"] = "Última página",
	["Note on the counter"] = "Nota en el mostrador",
	["You made it to morning. I knew you would."] = "Llegaste a la mañana. Sabía que lo lograrías.",
	["The real keys were under the register all along. Lock up when you leave, and never open the gate for anyone who says they're me."] = "Las llaves de verdad estuvieron bajo la caja todo el tiempo. Cierra cuando te vayas y nunca le abras la reja a nadie que diga ser yo.",
	["If you shut the gate on her, good. She sounds just like me, doesn't she?"] = "Si le cerraste la reja, bien hecho. Suena igualita a mí, ¿verdad?",
	["Keep the flashlight close. You may need it again."] = "Ten la linterna a la mano. Quizá la necesites otra vez.",
	["Dawn already? I lost count of the nights."] = "¿Ya amaneció? Perdí la cuenta de las noches.",
	["The bags behind the cooler are gone now. I don't know where they went, and I'd rather not ask."] = "Las bolsas detrás del cuarto frío ya no están. No sé adónde se fueron y prefiero no preguntar.",
	["Thank you for staying."] = "Gracias por quedarte.",
	["Listen to me. I never come to the store at night. Never."] = "Escúchame. Yo nunca vengo a la tienda de noche. Nunca.",
	["If someone at the gate says they're me, don't open it. Not even if they know your name."] = "Si alguien en la reja dice que soy yo, no abras. Ni aunque sepa tu nombre.",
	["- Alice"] = "- Alice",

	-- Anomalias (nombres del cuaderno)
	["Sooty handprints"] = "Huellas de manos con hollín",
	["Ms. Alice's photo changed"] = "La foto de la Sra. Alice cambió",
	["The fridge sodas are glowing"] = "Las sodas del refri brillan",
	["The lights turned red"] = "Las luces se pusieron rojas",
	["Products are on the floor"] = "Hay productos en el piso",
	["A product is missing"] = "Falta un producto",
	["The clock hands are spinning"] = "Las manecillas del reloj giran",
	["The radio is whispering"] = "La radio susurra",
	["The plant died"] = "La planta se murió",
	["A chair moved"] = "Una silla se movió",
	["The cash drawer is open"] = "El cajón de la caja está abierto",
	["A plastic bag is breathing"] = "Una bolsa de plástico respira",
	["The lucky cat is staring"] = "El gato de la suerte te mira fijo",
	["The phone is off the hook"] = "El teléfono está descolgado",
	["A price changed"] = "Cambió un precio",
	["The gumball machine is full of eyes"] = "La máquina de chicles está llena de ojos",
	["Muddy footprints"] = "Huellas de lodo",
	["Something is dripping from the ceiling"] = "Algo gotea del techo",
	["Someone is inside the fridge"] = "Hay alguien dentro del refri",
	["The tab book was torn apart"] = "El cuaderno está hecho pedazos",
	["The broom is standing by itself"] = "La escoba se para sola",
	["Candles are lit on the floor"] = "Hay velas encendidas en el piso",
	["A shelf collapsed"] = "Se cayó un estante",
	["Writing on the wall"] = "Algo escrito en la pared",
	["A doll appeared"] = "Apareció una muñeca",
	-- Escritos que aparecen en la tienda con las anomalias
	["TAKEN"] = "SE LO LLEVARON", ["GONE"] = "SE FUE", ["MINE"] = "MÍO",
	["DON'T STAY"] = "NO TE QUEDES", ["GO HOME"] = "VETE A CASA", ["HE'S HUNGRY"] = "TIENE HAMBRE",
	["HE'S INSIDE"] = "ESTÁ ADENTRO", ["DON'T TRUST THEM"] = "NO CONFÍES EN ELLOS", ["BEHIND YOU"] = "DETRÁS DE TI", ["HE SEES YOU"] = "TE VE",

	-- Letreros y carteles del mapa (map/BuildMap.lua)
	["BUBBLE"] = "BURBUJA", ["WATER"] = "AGUA",
	["CRUNCHY\nCHIPS"] = "PAPAS\nCRUJIENTES", ["CHOCO COOKIES"] = "GALLETAS CHOCO", ["DONUTS"] = "DONAS",
	["WHITE\nBREAD"] = "PAN\nBLANCO", ["FARM EGGS"] = "HUEVOS DE GRANJA", ["MILK"] = "LECHE", ["SOUP"] = "SOPA",
	["MORNING\nCOFFEE"] = "CAFÉ DE\nLA MAÑANA",
	["DRINKS"] = "BEBIDAS", ["BREAD & SWEETS"] = "PAN Y DULCES", ["SOUP & COFFEE"] = "SOPA Y CAFÉ", ["MILK & EGGS"] = "LECHE Y HUEVOS",
	["Check the book before you sell."] = "Revisa el cuaderno antes de vender.",
	["Never open the gate after midnight."] = "Nunca abras la reja después de la medianoche.",
	["If the lights die, hide."] = "Si se va la luz, escóndete.",
	["If someone knocks twice, don't answer."] = "Si alguien toca dos veces, no respondas.",
	["Ms. Alice never comes at night."] = "La Sra. Alice nunca viene de noche.",
	["MISSING"] = "DESAPARECIDO",
	["HAVE YOU SEEN HIM?"] = "¿LO HAS VISTO?",
	["Last seen near this store"] = "Visto por última vez cerca de esta tienda",
	["after midnight."] = "pasada la medianoche.",
	["Call 555-0137"] = "Llama al 555-0137",
	["BUBBLE SODA"] = "SODA BURBUJA",
	["Feel the bubbles!"] = "¡Siente las burbujas!",
	["TODAY'S PRICES"] = "PRECIOS DE HOY",
	["DECEMBER"] = "DICIEMBRE",
	["ICE COLD DRINKS"] = "BEBIDAS HELADAS",
	["FRAGILE"] = "FRÁGIL", ["HANDLE WITH CARE"] = "MANEJAR CON CUIDADO",
	["THIS SIDE UP"] = "ESTE LADO ARRIBA",
	["HOT COFFEE"] = "CAFÉ CALIENTE",
	["TIPS :)"] = "PROPINAS :)",
	["STRANGE FIGURE SEEN NEAR ELM STREET"] = "FIGURA EXTRAÑA VISTA CERCA DE ELM STREET",
	["STORE OWNER STILL MISSING"] = "LA DUEÑA DE LA TIENDA SIGUE DESAPARECIDA",
	["STORM WARNING: STAY INDOORS"] = "ALERTA DE TORMENTA: QUÉDATE EN CASA",
	["THE DAILY POST"] = "EL DIARIO",
	["EXIT"] = "SALIDA",
	["STOREROOM"] = "BODEGA", ["COOLER"] = "CUARTO FRÍO",
	["HIDE HERE"] = "ESCÓNDETE AQUÍ", ["SHUT THE DOOR"] = "CIERRA LA PUERTA",
	["EMPLOYEES ONLY"] = "SOLO EMPLEADOS", ["KEEP CLOSED"] = "MANTENER CERRADO",
	["DELIVERIES"] = "ENTREGAS",
	["OPEN 24H"] = "ABIERTO 24 H",
	-- Fachada, vitrinas y relleno de la tienda grande
	["PANTRY"] = "DESPENSA", ["ORANGE\nJUICE"] = "JUGO DE\nNARANJA", ["SOFT ROLLS"] = "ROLLOS SUAVES", ["PEANUT\nBUTTER"] = "CREMA DE\nCACAHUATE",
	["2  PASTA & SNACKS"] = "2  PASTA Y SNACKS", ["3  JUICE & PANTRY"] = "3  JUGOS Y DESPENSA", ["4  CANDY & PET FOOD"] = "4  DULCES Y COMIDA DE MASCOTA",
	["5  HOME & CARE"] = "5  HOGAR Y CUIDADO", ["6  SWEETS & SNACKS"] = "6  DULCES Y SNACKS", ["7  CANNED & PASTA"] = "7  ENLATADOS Y PASTA",
	["8  BREAKFAST"] = "8  DESAYUNO", ["9  PAPER & CLEANING"] = "9  PAPEL Y LIMPIEZA",
	["LOST CAT\nAnswers to Biscuit"] = "GATO PERDIDO\nResponde a Biscuit", ["GUITAR\nLESSONS"] = "CLASES DE\nGUITARRA",
	["ROOM FOR\nRENT"] = "SE RENTA\nCUARTO", ["BAKE SALE\nSATURDAY"] = "VENTA DE PAN\nEL SÁBADO", ["FREE\nFIREWOOD"] = "LEÑA\nGRATIS",
	["CHOIR\nPRACTICE"] = "ENSAYO DEL\nCORO", ["FIRE\nEXIT"] = "SALIDA DE\nINCENDIOS",
	["STAFF SCHEDULE\nMon  Ms. Alice\nTue  Ms. Alice\nWed  Ms. Alice\nFri  ???"] = "TURNOS\nLun  Sra. Alice\nMar  Sra. Alice\nMié  Sra. Alice\nVie  ???",
	["2 FOR $5\nSODA"] = "2 POR $5\nSODA", ["ICE COLD\nDRINKS"] = "BEBIDAS\nHELADAS", ["FRESH\nBREAD"] = "PAN\nFRESCO",
	["BIG\nSALE"] = "GRAN\nVENTA", ["OPEN\nLATE"] = "ABIERTO\nHASTA TARDE", ["HOT\nCOFFEE"] = "CAFÉ\nCALIENTE",
	["MAIL"] = "CORREO", ["WASH & DRY"] = "LAVANDERÍA", ["OLD BOOKS"] = "LIBROS USADOS",
	["The Hollow Man is already outside."] = "The Hollow Man ya está afuera.",
	["1  BREAKFAST & CANNED"] = "1  DESAYUNO Y ENLATADOS",
	["2  SNACKS & PANTRY"] = "2  SNACKS Y DESPENSA",
	["3  HOME & PAPER"] = "3  HOGAR Y PAPEL",
	["ALICE\n555-0142"] = "ALICE\n555-0142",
	["CAM 1"] = "CÁM 1", ["CAM 2"] = "CÁM 2", ["CAM 3"] = "CÁM 3", ["CAM 4"] = "CÁM 4",
	["NO SIGNAL"] = "SIN SEÑAL",
	["OFFICE"] = "OFICINA", ["STAFF ONLY"] = "SOLO PERSONAL",
	["Call back"] = "Devolver la llamada", ["the plumber"] = "al plomero",
	["Rent due"] = "Pagar la renta", ["1st"] = "el 1",
	["He's not"] = "No es", ["the mailman"] = "el cartero",
	["DON'T"] = "NO", ["OPEN AFTER 12"] = "ABRAS DESPUÉS DE LAS 12",
	["Order"] = "Pedir", ["milk!"] = "leche",
	["Ask Tony"] = "Preguntar a Tony", ["about tab"] = "por su cuenta",
	["DEC"] = "DIC",
	["DANGER"] = "PELIGRO", ["240V"] = "240V",
	["CAUTION"] = "PRECAUCIÓN", ["WET FLOOR"] = "PISO MOJADO",
	["INSERT CARD"] = "INSERTE TARJETA",
	["PACKAGED ICE"] = "HIELO EMPACADO",
	["ICE CREAM"] = "HELADOS", ["$3.99"] = "$3.99", ["ALL FLAVORS"] = "TODOS LOS SABORES",
	["NO LOITERING"] = "PROHIBIDO MERODEAR",
	["CASH ONLY"] = "SOLO EFECTIVO",
	["HAPPY HOLIDAYS"] = "FELICES FIESTAS",
	["DELIVERIES AT THE BACK"] = "ENTREGAS POR ATRÁS",
	["SKIP"] = "SALTAR",
}

---------------------------------------------------------------------
-- Reglas con patrones (textos con numeros, nombres o productos)
---------------------------------------------------------------------
local RULES = {
	-- Hora y numeros que no cambian
	{"^(%d+:%d+ [AP]M)$", "%1"},
	{"^(R%$ ?[%d,%.]+)$", "%1"},
	{"^(R%$ ?[%d,%.]+%))$", "%1"},

	-- Titulos de los vecinos (un solo nombre propio; "The Hollow Man" ya esta en el diccionario)
	{"^Mr%. ([%w']+)$", "Sr. %1"},
	{"^Mrs%. ([%w']+)$", "Sra. %1"},
	{"^Ms%. ([%w']+)$", "Sra. %1"},
	{"^Miss ([%w']+)$", "Srta. %1"},
	{"^Professor ([%w']+)$", "Profesor %1"},
	{"^Grandpa ([%w']+)$", "Abuelo %1"},
	{"^Dr%. ([%w']+)$", "Dr. %1"},
	{"^Granny ([%w']+)$", "Abuela %1"},
	-- Productos con cantidad
	{"^([%d,]+) Coins$", "%1 monedas"},
	{"^(%d+) coins$", "%1 monedas"},

	-- Barra superior y panel
	{"^Coins (%d+)$", "Monedas %1"},
	{"^Saved (%d+)$", "Guardadas %1"},
	{"^Night (%d+)/(%d+)$", "Noche %1/%2"},
	{"^Night (%d+)%.$", "Noche %1."},
	{"^Holding: (.+)$", "Llevas: %L1"},
	{"^Find it: (.+)$", "Búscalo: %m1"},
	{"^Shift starts in (%d+:%d+)$", "El turno empieza en %1"},
	{"^The Hollow Man got you%. Watching (.+)$", "The Hollow Man te atrapó. Viendo a %1"},
	{"^(.+) has the tab book%. Ask them to check it!$", "%1 tiene el cuaderno. ¡Pídele que lo revise!"},
	{"^Page (%d+) of (%d+)$", "Página %1 de %2"},
	{"^Anomalies (%d+)/(%d+)(%s+)Customers (%d+)/(%d+)$", "Anomalías %1/%2%3Clientes %4/%5"},

	-- Carta y tutorial
	{"^Everyone is ready %((%d+)/(%d+)%)$", "Todos están listos (%1/%2)"},
	{"^Waiting for others: (%d+)/(%d+) ready(%s+·%s+)shift starts in (%d+:%d+)$", "Esperando a los demás: %1/%2 listos%3el turno empieza en %4"},
	{"^Waiting for others: (%d+)/(%d+) ready$", "Esperando a los demás: %1/%2 listos"},
	{"^TUTORIAL(%s+%-%s+)Step (%d+) of (%d+)$", "TUTORIAL%1Paso %2 de %3"},
	{"^Find (.+) in the book and compare everything: shirt, pants, glasses, hat, pet, what they ask for and what they owe%. Press Next when you are done%.$",
		"Busca %a1 en el cuaderno y compara todo: camisa, pantalón, lentes, sombrero, mascota, lo que pide y lo que debe. Presiona Siguiente cuando termines."},
	{"^Grab what they asked for%. Find it: (.+)%. Press E when you are close%.$", "Agarra lo que pidieron. Búscalo: %m1. Presiona E cuando estés cerca."},
	{"^Grab what they asked for%. Find it: (.+)%. Tap the grab button when you are close%.$", "Agarra lo que pidieron. Búscalo: %m1. Toca el botón de agarrar cuando estés cerca."},
	{"^Flashlight %(F%): shine it at The Hollow Man to push him back%. The battery drains while it is on %((%d+) seconds per night%) and refills every night%. Press F to try it%.$",
		"Linterna (F): apúntala a The Hollow Man para empujarlo. La batería se gasta mientras está encendida (%1 segundos por noche) y se recarga cada noche. Presiona F para probarla."},
	{"^Flashlight: shine it at The Hollow Man to push him back%. The battery drains while it is on %((%d+) seconds per night%) and refills every night%. Tap the LIGHT button to try it%.$",
		"Linterna: apúntala a The Hollow Man para empujarlo. La batería se gasta mientras está encendida (%1 segundos por noche) y se recarga cada noche. Toca el botón LUZ para probarla."},
	{"^It reaches about (%d+) steps in front of you%.$", "Alcanza unos %1 pasos frente a ti."},
	{"^The battery lasts (%d+) seconds of light%.$", "La batería dura %1 segundos de luz."},

	-- Frases de los vecinos
	{"^I'm (.+)%.$", "Soy %n1."},
	{"^Can I get (.+), please%?$", "¿Me das %L1, por favor?"},
	{"^Put it on my tab, I owe %$(%d+)%.$", "Anótalo en mi cuenta, te debo $%1."},
	{"^It's me, (.+)%.$", "Soy yo, %t1."},
	{"^My name is (.+)%.$", "Me llamo %t1."},
	{"^Could I have (.+), please%?$", "¿Me podrías dar %L1, por favor?"},
	{"^I'll take (.+)%.$", "Me llevo %L1."},
	{"^I came for (.+)%.$", "Vengo por %L1."},
	{"^Just (.+), please%.$", "Solo %L1, por favor."},
	{"^Add it to my tab, I owe %$(%d+) so far%.$", "Agrégalo a mi cuenta, te debo $%1 hasta ahora."},
	{"^I owe you %$(%d+), I haven't forgotten%.$", "Te debo $%1, no se me ha olvidado."},
	{"^It's up to %$(%d+) now%.$", "Ya voy en $%1."},

	-- Avisos del servidor (GameManager)
	{"^(.+) was taken by (.+)!$", "%t2 atrapó a %1."},
	{"^Your hands are full%. You put back (.+)%.$", "Tienes las manos llenas. Devolviste %l1."},
	{"^Not now! (.+) is inside the store%.$", "¡Ahora no! %1 está dentro de la tienda."},
	{"^We don't sell (.+)%.%.%.$", "No vendemos %l1..."},
	{"^This order needs (.+)%. Grab them first%.$", "Este pedido necesita %L1. Agárralos primero."},
	{"^Grab (.+) from the shelf first%.$", "Primero agarra %L1."},
	{"^Thanks! I still need (.+)%.$", "¡Gracias! Todavía necesito %L1."},
	{"^(.+) handed over part of the order%. Still missing: (.+)%.$", "%1 entregó parte del pedido. Falta: %L2."},
	{"^That was not (.+)! Something got in%.%.%.$", "¡Ese no era %n1! Algo entró..."},
	{"^Sold to (.+)%.$", "Le vendiste %a1."},
	{"^Oops%. That was the real (.+)%.$", "Ups. Era %n1 de verdad."},
	{"^(.+) got tired of waiting%.$", "%N1 se cansó de esperar."},
	{"^5:00 AM%. Night (%d+) done! Night (%d+) starts in (%d+)%. There's a new note on the counter%.$",
		"5:00 AM. ¡Noche %1 terminada! La noche %2 empieza en %3. Hay una nota nueva en el mostrador."},
	{"^You made it through all (%d+) nights! Coins: (%d+)$", "¡Sobreviviste las %1 noches! Monedas: %2"},
	{"^(.+) is restoring the power%. Keep your eyes on it!$", "%1 está restableciendo la luz. ¡No le quites los ojos de encima!"},

	-- Avisos de monetizacion
	{"^Your dog is growling%.%.%. something changed (.+)%.$", "Tu perro gruñe... algo cambió %t1."},
	{"^Something changed (.+)%.$", "Algo cambió %t1."},
	{"^(.+) was already revived tonight%.$", "%1 ya fue revivido esta noche."},
	{"^(.+) brought you back!$", "¡%1 te trajo de vuelta!"},
	{"^You revived (.+)%.$", "Reviviste a %1."},
	{"^That one comes with the (.+) pass%.$", "Ese viene con el pase %t1."},
	{"^Daily reward: (.+)$", "Recompensa diaria: %t1"},
	{"^Camera: (.+) is at the gate%.$", "Cámara: %n1 está en la reja."},

	-- Tienda y ofertas
	{"^Test %((R%$ ?[%d,%.]+)%)$", "Prueba (%1)"},
	{"^(%u[%w ]*) only$", "Solo %t1"},
	{"^Comes with the (.+) pass%.$", "Viene con el pase %t1."},
	{"^Extra Lives: (%d+)$", "Vidas extra: %1"},
	{"^Friend revives: (%d+)$", "Revivir amigos: %1"},
	{"^2x coins: (.+) left$", "Monedas x2: %1 restantes"},
	{"^Coin multiplier x([%d%.]+)$", "Multiplicador de monedas x%1"},
	{"^Day (%d+)$", "Día %1"},
	{"^Claim Day (%d+)$", "Reclamar día %1"},
	{"^2x Coins (%d+:%d+)$", "Monedas x2 %1"},
	{"^Use Extra Life %((%d+)%)$", "Usar Vida extra (%1)"},
	{"^Revive now(%s+)(R%$ ?[%d,%.]+)$", "Revivir ahora%1%2"},
	{"^Reveal %(V%) x(%d+)$", "Revelar (V) x%1"},
	{"^Revive (.+) %((%d+) left%)$", "Revivir a %1 (%2 restantes)"},
	{"^Revive (.+)(%s+R%$ ?[%d,%.]+)$", "Revivir a %1%2"},
	{"^Revive (.+)$", "Revivir a %1"},

	-- Lobby
	{"^Players: (%d+)/(%d+)$", "Jugadores: %1/%2"},
	{"^Next shift in (%d+)$", "Siguiente turno en %1"},

	-- Letreros con precio ("Donuts  $1.50")
	{"^(%a[%a ]-)(%s+)(%$[%d%.]+)$", "%t1%2%3"},
}

---------------------------------------------------------------------
-- Utilidades
---------------------------------------------------------------------
local UP_MAP = {["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ú"] = "Ú", ["ñ"] = "Ñ", ["ü"] = "Ü"}

local function upperEs(s: string): string
	s = string.upper(s)
	for lower, upper in pairs(UP_MAP) do
		s = string.gsub(s, lower, upper)
	end
	return s
end

-- Entradas en mayusculas derivadas del diccionario ("Sell" -> "SELL" -> "VENDER")
local UP = {}
for en, es in pairs(ES) do
	local key = string.upper(en)
	if key ~= en and ES[key] == nil and UP[key] == nil then
		UP[key] = upperEs(es)
	end
end

local function lcfirst(s: string): string
	return (string.gsub(s, "^%u", string.lower))
end

local translate: (text: any) -> any -- se define abajo

-- Traduce una lista separada por ", ", " and " o " + ". fn se aplica a cada elemento.
local function mapList(s: string, fn: (string) -> string): string
	local marked = string.gsub(s, ", ", "\1, \1")
	marked = string.gsub(marked, " and ", "\1 y \1")
	marked = string.gsub(marked, " %+ ", "\1 + \1")
	local out = {}
	for piece in string.gmatch(marked, "[^\1]+") do
		table.insert(out, piece)
	end
	for i = 1, #out, 2 do
		out[i] = fn(out[i])
	end
	return table.concat(out)
end

local function withArticle(es: string): string
	if string.find(es, "^Sr%.") or string.find(es, "^Profesor") or string.find(es, "^Abuelo") or string.find(es, "^Dr%.") then
		return "el " .. es
	elseif string.find(es, "^Sra%.") or string.find(es, "^Srta%.") or string.find(es, "^Abuela") then
		return "la " .. es
	end
	return es
end

local function applyTemplate(template: string, caps: {string}): string
	return (string.gsub(template, "%%([tlLmnNa]?)(%d)", function(flag, idx)
		local cap = caps[tonumber(idx)]
		if cap == nil then
			return nil
		end
		if flag == "" then
			return cap
		elseif flag == "t" then
			return translate(cap)
		elseif flag == "l" then
			return lcfirst(translate(cap))
		elseif flag == "L" then
			return mapList(cap, function(item)
				return lcfirst(translate(item))
			end)
		elseif flag == "m" then
			return mapList(cap, translate)
		end
		local name = withArticle(translate(cap))
		if flag == "n" then
			return name
		elseif flag == "N" then
			return (string.gsub(name, "^%l", string.upper))
		else -- "a"
			if string.sub(name, 1, 3) == "el " then
				return "al " .. string.sub(name, 4)
			end
			return "a " .. name
		end
	end))
end

---------------------------------------------------------------------
-- Traduccion de un texto
---------------------------------------------------------------------
-- Una pieza sin saltos de linea ni espacios sobrantes: diccionario, mayusculas, reglas. Devuelve nil si no hay.
local function core(s: string): string?
	local hit = ES[s] or UP[s]
	if hit then
		return hit
	end
	for _, rule in ipairs(RULES) do
		local caps = {string.match(s, rule[1])}
		if caps[1] ~= nil then
			return applyTemplate(rule[2], caps)
		end
	end
	return nil
end

local ABBREVIATIONS = {{"Mrs%. ", "Mrs.\2"}, {"Mr%. ", "Mr.\2"}, {"Ms%. ", "Ms.\2"}, {"Dr%. ", "Dr.\2"}}

-- Parte un texto en oraciones. Devuelve {texto, separador, texto, separador, ...} (el ultimo separador es "").
-- "The Hollow Man" no cuenta como fin de oracion y "left... for now" tampoco (lo que sigue debe empezar con mayuscula o numero).
local function splitSentences(s: string): {string}
	for _, pair in ipairs(ABBREVIATIONS) do
		s = string.gsub(s, pair[1], pair[2])
	end
	local parts, pos, from = {}, 1, 1
	while true do
		local a, b, punct, space = string.find(s, "([%.!%?]+)(%s+)", from)
		if not a then
			break
		end
		local nextChar = string.sub(s, b + 1, b + 1)
		if nextChar ~= "" and string.find(nextChar, "[%u%d\"'%(%.]") then
			table.insert(parts, string.sub(s, pos, a + #punct - 1))
			table.insert(parts, space)
			pos = b + 1
		end
		from = b + 1
	end
	table.insert(parts, string.sub(s, pos))
	table.insert(parts, "")
	for i = 1, #parts do
		parts[i] = string.gsub(parts[i], "\2", " ")
	end
	return parts
end

-- Una linea: prueba la pieza entera y luego prefijos, comillas, barras, oraciones y listas. Devuelve (texto, conocido).
local function line(s: string): (string, boolean)
	local lead, body, trail = string.match(s, "^(%s*)(.-)(%s*)$")
	if body == "" or not string.find(body, "%a") then
		return s, true
	end

	local function wrap(text)
		return lead .. text .. trail
	end

	local direct = core(body)
	if direct then
		return wrap(direct), true
	end

	-- "1.  Check the book." -> conserva el numero
	local num, rest = string.match(body, "^(%d+%.%s+)(.+)$")
	if num then
		local out, known = line(rest)
		return wrap(num .. out), known
	end

	-- Texto entre comillas ("Hello?")
	local quoted = string.match(body, "^\"(.+)\"$")
	if quoted then
		local out, known = line(quoted)
		return wrap("\"" .. out .. "\""), known
	end

	-- Varios textos separados por " | "
	if string.find(body, "%s|%s") then
		local allKnown = true
		local out = {}
		local pos = 1
		while true do
			local a, b = string.find(body, "%s+|%s+", pos)
			local piece = string.sub(body, pos, (a or #body + 1) - 1)
			local tr, known = line(piece)
			allKnown = allKnown and known
			table.insert(out, tr)
			if not a then
				break
			end
			table.insert(out, string.sub(body, a, b))
			pos = b + 1
		end
		return wrap(table.concat(out)), allKnown
	end

	-- Varias oraciones
	local parts = splitSentences(body)
	if #parts > 2 then
		local out, allKnown = {}, true
		for i = 1, #parts, 2 do
			local sentence = parts[i]
			local tr = core(sentence)
			if tr == nil then
				-- una oracion puede tener texto delante ("...Fine.")
				local dots, tail = string.match(sentence, "^(%.%.%.)(.+)$")
				local inner = dots and core(tail)
				if inner then
					tr = dots .. inner
				end
			end
			if tr == nil then
				allKnown = false
				tr = sentence
			end
			out[#out + 1] = tr
			out[#out + 1] = parts[i + 1]
		end
		return wrap(table.concat(out)), allKnown
	end

	-- Lista de nombres ("Soup, Coffee")
	if string.find(body, ", ", 1, true) or string.find(body, " + ", 1, true) then
		local allKnown = true
		local out = mapList(body, function(item)
			local tr = core(item)
			if tr == nil then
				allKnown = false
				return item
			end
			return tr
		end)
		if allKnown then
			return wrap(out), true
		end
	end

	return s, false
end

local function plain(text: string): (string, boolean)
	if not string.find(text, "\n", 1, true) then
		return line(text)
	end
	-- Texto completo en el diccionario (por ejemplo "CRUNCHY\nCHIPS")
	local whole = ES[text] or UP[text]
	if whole then
		return whole, true
	end
	local lines, allKnown = {}, true
	for piece in string.gmatch(text .. "\n", "(.-)\n") do
		local tr, known = line(piece)
		allKnown = allKnown and known
		table.insert(lines, tr)
	end
	return table.concat(lines, "\n"), allKnown
end

-- Texto con RichText: traduce lo que hay entre etiquetas y deja las etiquetas como estan
local function rich(text: string): (string, boolean)
	local out, pos, changed, allKnown = {}, 1, false, true
	while true do
		local a, b = string.find(text, "<[%a/][^>]*>", pos)
		local run = string.sub(text, pos, (a or #text + 1) - 1)
		if run ~= "" then
			local tr, known = plain(run)
			allKnown = allKnown and known
			if tr ~= run then
				changed = true
			end
			table.insert(out, tr)
		end
		if not a then
			break
		end
		table.insert(out, string.sub(text, a, b))
		pos = b + 1
	end
	if changed then
		return table.concat(out), allKnown
	end
	-- Quiza la frase queda partida por las etiquetas: probar el texto sin ellas
	local stripped = string.gsub(text, "<[^>]*>", "")
	local tr, known = plain(stripped)
	if tr ~= stripped then
		return tr, known
	end
	return text, false
end

local cache = {}
local cacheSize = 0

local function compute(text: string): (string, boolean)
	if not string.find(text, "%a") then
		return text, true
	end
	if string.find(text, "<[%a/][^>]*>") then
		return rich(text)
	end
	return plain(text)
end

translate = function(text)
	if type(text) ~= "string" or text == "" then
		return text
	end
	local entry = cache[text]
	if entry == nil then
		local out, known = compute(text)
		entry = {out, known}
		if cacheSize > 4000 then
			cache, cacheSize = {}, 0
		end
		cache[text] = entry
		cacheSize += 1
	end
	return entry[1]
end

---------------------------------------------------------------------
-- Idioma del jugador
---------------------------------------------------------------------
local autoSpanish = nil

local function detectAuto()
	local ids = {}
	pcall(function()
		table.insert(ids, game:GetService("LocalizationService").RobloxLocaleId)
	end)
	pcall(function()
		local lp = game:GetService("Players").LocalPlayer
		if lp then
			table.insert(ids, lp.LocaleId)
		end
	end)
	pcall(function()
		table.insert(ids, game:GetService("LocalizationService").SystemLocaleId)
	end)
	for _, id in ipairs(ids) do
		if type(id) == "string" and id ~= "" then
			return string.lower(string.sub(id, 1, 2)) == "es"
		end
	end
	return false
end

-- Atributo "Language" del jugador ("es" / "en"): si existe, manda sobre la deteccion
local function override()
	local ok, value = pcall(function()
		local lp = game:GetService("Players").LocalPlayer
		return lp and lp:GetAttribute("Language")
	end)
	if ok and type(value) == "string" and value ~= "" then
		return string.lower(string.sub(value, 1, 2)) == "es"
	end
	return nil
end

function Locale.IsSpanish()
	local forced = override()
	if forced ~= nil then
		return forced
	end
	if autoSpanish == nil then
		autoSpanish = detectAuto()
	end
	return autoSpanish
end

function Locale.GetLanguage()
	return if Locale.IsSpanish() then "es" else "en"
end

-- Traduccion sin mirar el idioma (pruebas y herramientas)
function Locale.Translate(text)
	return translate(text)
end

-- Traduccion segun el idioma del jugador
function Locale.T(text)
	if type(text) ~= "string" or text == "" or not Locale.IsSpanish() then
		return text
	end
	return translate(text)
end

-- true si el texto tiene traduccion completa (o no necesita traduccion, por ejemplo "10:30 PM" o "$5")
function Locale.IsKnown(text)
	if type(text) ~= "string" or text == "" then
		return true
	end
	translate(text)
	local entry = cache[text]
	return entry == nil or entry[2] == true
end

return Locale
