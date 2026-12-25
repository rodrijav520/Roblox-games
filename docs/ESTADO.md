# Estado del juego

Última actualización: 25 de diciembre de 2026. Se actualiza al cerrar cada turno (reglas en `CLAUDE.md`).

## Ronda 15 (25 dic 2026): publicada (versión 131)

Respaldo: versión 117 (ronda 14). Los servidores que ya estaban abiertos siguen con la vieja hasta vaciarse.

**Oscuridad** (`Config.Dark`). Con un monstruo adentro las lámparas se apagan según lo lejos que estén de cada jugador, la niebla es casi negra y cada quien lleva una luz tenue. De lejos se ven los ojos y la boca; de cerca, el cuerpo con un contorno frío (`CreatureLight.lua`). La bodega queda encendida al fondo, como refugio. Al espectador se le ilumina alrededor del compañero que mira.

**Luz corregida.** El velo rosado era la luz del letrero de afuera atravesando la pared. La ventanilla lechosa era el polvo del vidrio. El haz de la linterna ya no tiene borde duro.

**Tienda negra en las grabaciones: no era un error del juego.** El motor tarda unos 10 s en calcular las luces cuando la prueba teletransporta al jugador. En una partida normal ese tiempo se va leyendo las reglas.

**Ventanilla.** Barrotes delgados con hueco al centro, para ver la cara. Por ese hueco cabía una persona de lado y podía ganar escondida en la calle: se tapó con tres postes finos invisibles (`Store.HeadBlocks.WindowPost`), que también cubren cuando el monstruo dobla los barrotes. El monstruo sí pasa.

**Insignias creadas, gratis** (`Config.Badges`): First Shift, Full Week, Sharp Eye, Seen Through, Rooftop Run. Ya se pueden ganar.

**Video de la página:** `docs/clips/pagina.mp4`, 20 s, 1920x1080, juego real, sin texto. Se rehace con `tools/video/`. Falta subirlo.

**Portada pública ya cambiada (25 dic).** Ícono nuevo (132906795000250) y cuatro miniaturas: las tres de `docs/miniaturas/r15` (116051443927909, 76417120944958, 113101715632347) y una anterior que lleva el título del juego (81504918298752), que pidió conservar Rodrigo. Las tres nuevas también están activas en la portada de inicio de Roblox. Las otras dos viejas (132163310847088, 135138284110279) y el ícono viejo (101712770218847) siguen existiendo por si se quieren volver a poner.

**Memoria.** Los modelos que solo usa el servidor pasaron a `ServerStorage.Assets`: de 3185 a 215 objetos descargados. Chalecos con textura de 1024 (hecho en Studio; id viejo en `Antes_TextureID`).

**También:** mando, vibración, movimiento reducido, sonido por grupos, métricas (`Metrics.lua`), precio leído por cada jugador, botón INVITE, cuello de los vecinos con las articulaciones nuevas.

**Probado en Studio con 1 jugador:** los tres monstruos a oscuras, entrada por la ventanilla y barrotes que vuelven a su sitio, lámpara roja, cinemáticas de inicio y final, botones de mando (cuaderno, reporte, linterna), celular simulado a 59 fps y 223 MB de texturas, consola sin errores nuestros. Salen dos avisos sin efecto: imagen `81504106` (modelo del catálogo) y `97943015593462` (bolsas del patio, que sí se ven bien).

**Sin probar:** textos sin traducir (`tools/locale_check.py` no corre en esta PC: le falta un programa), 2 a 4 jugadores (incluida la luz del espectador), celular y mando reales, moverse por los menús con la cruceta, vibración, compras y entrega de insignias en el juego público. Nadie ha oído el sonido del video.

**Qué gustó y qué no.** Gustaron las miniaturas y que se gastara poco en IA (unos US$0.35). No gustó el video vertical `docs/clips/cerca-vertical.mp4`: no rehacerlo por ahora. Se pidió menos luz cuando sale un monstruo.

**Siguiente paso, de una persona con la sesión del dueño abierta:** subir el video en create.roblox.com, el juego, Configurations > Places > Videos (`docs/clips/pagina.mp4`; `pagina-web.mp4` es la versión de menos de 10 MB). No subirlo como recurso de video: eso cuesta 2,000 Robux. Lo demás de esa lista sigue en `docs/PROMOCION.md`.

## En qué quedamos

**Ronda 15 publicada** (25 de diciembre, versión 131). Respaldo: versión 117 (ronda 14). Sigue siendo para jugadores de 16 años o más.

**Siguiente paso:** oír la música nueva con audífonos y seguir `docs/PROMOCION.md`. Lo primero de esa lista es el cuestionario de clasificación: hoy el juego solo lo ven mayores de 16.

**Pendiente de una persona:** cuestionario, identidad y pagos (ver "Clasificación").

**Aviso al publicar resuelto.** El "1 recurso tiene problemas" que salía desde la ronda 11 era la bolsa de papas vieja del catálogo (imagen 9593827153, marcada con infracción). Ya no se usaba y se quitó del place.

**Lo aprendido** en todas las rondas está en la skill `juegos-roblox` (`.claude/skills/juegos-roblox`): flujo de trabajo, fallos con su causa y cura, y herramientas de prueba. Al cerrar cada ronda se actualiza ahí.

**Falta probar:** 2 a 4 jugadores (sobre todo el teléfono que avisa al que está en el patio y la espera de la cinemática en grupo) y un celular de verdad.

**Qué gustó y qué no.** A Rodrigo le gustan los monstruos no humanos y los sustos creativos que no se sientan raros. No le gusta que algo tape la pantalla o provoque clics por error, los monstruos que se mueven tiesos de frente, los que aparecen de la nada, ni las voces que suenan a robot. Tampoco la música con melodía ("de detective", da risa): quiere terror y persecución.

## Ronda 14: qué se hizo

**Música.** Se quitó toda la de Kevin MacLeod. Cada monstruo tiene su persecución, hecha con capas de grabaciones CC0 (`tools/sound/terror.py`), y encima entra una capa de pánico cuando lo tienes cerca. Al salir al patio hay un retumbo y gritos lejanos.

**Tomas.** Alumbrado sigue acercándose despacio; al rato grita y corre a cuatro patas a un lugar sin luz. La barra se llena por tramos: se escapa dos veces en las noches 1 y 2, y tres desde la 3. A oscuras embiste por rachas.

**Pete.** Si lo miran de 5 a 8 segundos seguidos, falla la luz un instante y aparece corrido de lugar, nunca a menos de 7.5 studs. Con una linterna encendida no se atreve. A veces rodea para llegar por la espalda, y grita al lanzarse.

**Carla.** Recorre toda la tienda, cruza el techo boca abajo y se acerca a oler una sola vez por cuenta. **El contador que nunca terminaba:** lo reiniciaban la radio, el teléfono y la tele. Ahora solo lo reinicia un jugador. Los aparatos la distraen una vez cada 16 segundos.

**Patio.** El que aparecía de la nada en la cerca era una silueta quieta del cliente (`YardClient`), que salía con los faros por temporizador. Ahora solo sale cuando lo pide `YardScares`, animado: sube, voltea y se agacha. El susto de la cerca se rehizo: rasguños, manos, cabeza, los sigue de lado, y a veces brinca. Los sustos empiezan antes (4, 18 y 48 segundos).

**Techo.** Los topes invisibles de los muebles altos dejaban una repisa donde uno se paraba con la cabeza fuera del techo. Ahora sobresalen y resbala. Además la cámara nunca pasa del techo (`CameraGuard`).

**Avisos de "Agarrar".** Solo salen si el jugador está en el mismo cuarto que el producto.

**Anomalía nueva.** La bolsa que respiraba se cambió por un brazo largo que cuelga de la rejilla o entra por la ventanilla y se estira hacia quien se acerca (`LongArm`).

**Escoba y bote de basura** nuevos y grandes (`tools/props/props.py`).

**Rendimiento.** 25% menos dibujo de sombras en todas las vistas: lo chico y lo pegado a la pared ya no hace sombra (final de `BuildMap.lua`). El cuarto frío dibuja 70% menos triángulos.

**Promoción.** Primer clip vertical en `docs/clips`. Servidor de 15, botón "Invitar amigos" al elegir turno y embudo de la primera partida en Analytics.

**No se tocó:** la carta de Ms. Alice y la frase "count the bags" siguen hablando de bolsas porque tienen voz grabada.

## Ronda 13: qué se hizo

**Los modelos se veían por dentro.** Las mallas de los tres monstruos y las mascotas salían con las caras hacia adentro y giradas media vuelta. Roblox dibujaba el interior, como una máscara hueca: por eso la cara de Tomas parecía salirse de la cabeza. Corregido en `monsters.py` y `armar.luau`, y horneados otra vez los cinco. Además, los trazos de la cara se proyectan sobre la malla final, y en el susto las piezas sueltas (cara, pelo, bigotes) ya siguen a la cabeza (`CreatureRig`).

**Mascotas y Carla.** Perro sabueso con collar rojo y gata atigrada, nuevos. Carla tiene el pelo en 384 hebras finas.

**Cámara.** `CameraGuard` la acerca cuando va a meterse en un estante, góndola, anaquel, refri o mueble del patio, o a cruzar la cerca. No cambia nada del mapa.

**Carta de reglas.** Ya no está en el mostrador: cuelga en una tabla de la pared, debajo del reloj, y se abre manteniendo el botón. Mientras se reporta, ningún aviso de "agarrar" o "leer" estorba. La pantalla es una grabadora con casete: ocho tarjetas que se encienden mientras Ms. Alice las dice. Empieza sola, se puede pausar, tocar una regla la repite, y se calla al dar "Estoy listo". Si entra un monstruo, se quita sola.

**Por qué no sonaba.** Las cartas se buscan por su texto exacto. En la ronda 11 se quitó "pedido" de la regla 1 y la grabación dejó de coincidir. Se rescató la misma voz con `tools/voice/carta.py`.

**Voces nuevas** en español e inglés (`tools/voice`, gratis, hechas en la PC): los cuatro vecinos nuevos con sus quejas, los favores y rarezas de los Copycats (al pedir un favor les cambia la voz: es otra pista), la llamada del teléfono y las cinemáticas. No se tocó ninguna de las anteriores.

**Sonido propio** (`tools/sound`). Persecución distinta para cada monstruo, suspenso, ambiente de tienda, neón, viento, música para las dos cinemáticas y 33 efectos cortos. Cada uno con un solo papel: Tomas pisa pesado y respira grave, Carla castañetea y se oyen sus patas, Pete se ríe. Los créditos de la música salen debajo del menú de modos: la licencia lo pide, no quitarlos.

**Cinemática inicial** (`UI/Intro`, `UI/Stage`). Va siempre al empezar el modo rápido, solo o en grupo, y nunca en el infinito. La cuenta para leer la carta espera a que todos terminen de verla. Una vecina ladea la cabeza de más, una lata rueda sola, Carla cruza frente al cuarto frío, Tomas se da la vuelta y al final los tres cuentan por qué vienen, más cerca con cada relámpago. En celular hacen falta dos toques para saltarla.

**Cinemática final** (`UI/Ending`). La cuenta Mr. Frank, el cartero: conoció a los tres y la noche que tocaron todas las puertas también los oyó y no abrió. Al amanecer se van con la luz.

**Patio** (`YardScares`). Vigila a quien sale, sea por una tarea o por curiosidad, y sube con el tiempo: a los 6 s, cosas que se mueven solas (el carrito trae una nota, la basura regresa, el neón dice ICE); a los 24 s, alguien (un brazo de más en el árbol, tres carros que lo muestran más cerca, la lámpara que barre, cierran desde adentro, suena el teléfono de la tienda); a los 65 s, el portón. Ningún monstruo aparece ni se borra: entran y salen trepando la cerca, por el portón o por la tienda. Nada de eso atrapa. Números en `Config.YardWatch`. El portón tiene hoja con bisagra (`GateLeaf`): se abre solo hacia lo oscuro, sale Tomas, y se cierra cuando se va.

**Voces, cómo se revisaron.** Cada frase se transcribe y se compara con su texto (`tools/voice/elegir.py`). También se mide cuánto sube y baja el tono: las primeras quedaron planas (2.8 semitonos contra 4.4 de las anteriores) y se rehicieron con más emoción. Van en tres audios por idioma, para que un rechazo no calle todo. Falta que una persona las oiga.

**Piezas blancas: causa y cura.** Los monstruos, el piso, la cerca y los muros del patio salían blancos a ratos. Con tres mapas por textura (color, relieve y brillo) Roblox tiene que armar un paquete, y a veces no llega. Ahora llevan uno solo, con el relieve pintado dentro del color (`tools/monsters/unmapa.py`), y `achicar.py` deja en 2048 solo las caras y el piso. No volver a subir modelos con mapa de normales sin pasarlos por ahí.

**Movimiento de los monstruos** (`CreatureRig`). Nada llega junto: la cabeza voltea primero, el pecho la sigue tarde y los brazos son péndulos que se pasan al frenar. Tomas cojea, se hunde en cada pisada y al correr galopa a cuatro patas. Pete avanza a tirones de cabeza, como paloma, y lanza las manos al perseguir. Carla se columpia entre sus patas y arranca de golpe. De vez en cuando hacen gestos (tabla `GESTURES`): olfatear, tronarse el cuello, tropezar, girar la cabeza de más, doblarse hasta tu cara, tantear el piso. Todo se calcula en cada pantalla y cuesta 0.06 ms por cuadro. Codos, rodillas y manos ya no dan saltos.

**Favores de los Copycats.** Se cambiaron los que se podían leer mal en una plataforma con niños (pedir que salgan, preguntar si están solos, el baño, la hora de dormir). Roblox rechazó el audio con esas frases. Los nuevos son raros pero inofensivos. No volver a escribir algo así.

**Memoria de la PC (7.4 GB).** Studio, Blender y el modelo de voz van de uno en uno. Al juntarlos se trabó la tarjeta de video y hubo que reiniciar.

**Otros arreglos.** Un monstruo encerrado en el patio se desvanecía; ahora se va por la cerca. Desde el patio ya no se puede vender ni bajar la cortina. Menos sombras escondidas y la mitad de gotas de lluvia en celular.

## Ronda 12: qué se hizo

**Monstruos nuevos.** Ninguno es humano. Tomas: masa negra, hombros más altos que la cabeza, garras y cara garabateada que brilla. Pete: cabeza de huevo partida por la sonrisa, cuello largo que se dobla para asomarse. Carla: araña de seis patas con máscara larga. Se modelan por código en `tools/monsters/monsters.py`. `CreatureRig` los anima sin animaciones grabadas: cada pata se planta en el piso y da el paso cuando el cuerpo se aleja.

**Salidas.** Se quitó la de debajo de la góndola, que los acostaba y los hundía en el piso. Ventana, puerta y ventanilla se rehicieron. La ventana ya no los mete a la bodega.

**Aguantar la puerta** (`DoorSiege`, `DreadClient`). Si todos se encierran, el monstruo va a esa puerta. Con Tomas y Pete se toca rápido; con Carla se mantiene presionado mientras escucha y se suelta para respirar. Si aguantan, se rinde. Si no, revienta la puerta y sigue. Números en `Config.Siege`.

**Turno en pausa.** Con un monstruo adentro se detienen el reloj, la paciencia, las ventas, las tareas, los reportes y los productos, y se esconden de la pantalla. Al irse hay 3.5 s de respiro.

**Miedo** (`Dread`). La tienda ya no está a plena luz y se oscurece con la hora (`Config.Light`). Apagones de 3 a 5 s, bajones de corriente, luces que se apagan en fila, pasos detrás, alguien que se asoma. A veces el relámpago enseña una silueta que en el siguiente ya no está. El susto de captura es nuevo.

**Patio trasero.** Puerta de atrás usable y cuatro tareas afuera: basura, hielo, pedido y medidor. Cerca de 6 de cada 10 salidas traen un susto; la primera siempre. Todo lo que se ve está modelado: asfalto con grietas, baches y charcos, muro de ladrillo con un anuncio viejo de Alice's, pared de bloque, cerca de tablones quebrados, contenedor, bolsas, llantas, tarimas, carrito, tanque, árbol, portón, medidor y lo que se lleva en las manos. Una pared dice "SHE IS NOT ALICE" con tiza.

**Luz del patio** (`YardClient`, números en `Config.Yard`). La lámpara de la puerta se mece con el viento. El neón "ALICE'S 24/7" falla, y en los sustos solo quedan prendidas L, I y E. Pasan carros por la calle de atrás: la luz entra por las rendijas y a veces recorta a alguien parado detrás de la cerca.

**Celular.** Barra delgada, botones solo con icono, cinta del cliente que se abre junto a la ventanilla, tareas en un contador. Los productos apilados salen con dos botones (E y G en PC) y también se pueden tocar en el estante.

**Economía.** Una partida normal deja unas 160 monedas. Multas por noche en `Config.Fines`, paga mínima de 15 y la cuenta en el resumen. Vida extra: 460 monedas. Simulador: `python tools/economy_sim.py`.

**Muebles.** Teléfono, cajero, nevera de hielo, tablero eléctrico y bebidas, en `tools/props/props.py`.

**Revisión con agentes.** Dos revisores encontraron ocho fallos y todos se corrigieron. El peor: si atrapaban a quien llevaba la basura, el hielo o el pedido, esa tarea quedaba trabada toda la noche. Los demás: la linterna no espantaba a Tomas si ya estaba en la puerta, Carla castigaba a destiempo, quien estaba afuera entraba al minijuego, dos monstruos podían pisarse en la misma puerta y se podía reportar en pausa.

**Probado en Studio con 1 jugador y los monstruos nuevos:** entradas y salidas por ventana, puerta, ducto y ventanilla; persecución de Tomas; los tres asedios (dos ganados y uno perdido); el susto al atrapar de los tres; las cuatro tareas del patio completas; tres sustos del patio; 60 cuadros por segundo en el patio en PC y con un Galaxy A16 simulado.

**Falta probar:** 2 a 4 jugadores, un celular de verdad, el resumen con multas en celular y una partida completa sin adelantar el reloj. Las correcciones de linterna, de quien está afuera y de dos monstruos necesitan más de un jugador.

## Antes: ronda 11

- **Ronda 11 publicada y juego abierto al público** (23 de diciembre, versión 64). Respaldo: versión 42 (ronda 10).
- **Quién puede entrar:** jugadores de 16 años o más con edad comprobada. Para bajar a menores, ver "Clasificación".
- **Servidor:** máximo 20 jugadores (antes 50).
- **Ventas activas:** 3 pases y 5 productos. El paquete de 5,000 sigue fuera.
- **Ícono y miniatura** nuevos en `docs/arte/`: el mismo vecino dos veces en la ventanilla. Se subieron desde Studio: Archivo > Administrar audiencia.
- **Tres miniaturas más** en `docs/miniaturas/` (1920x1080, sin subir): Tall Tomas detrás de un vecino en la ventanilla, Tomas entrando por la cortina y Peekaboo Pete en el cuarto frío como grabación de cámara. Hechas con IA (fal.ai) a partir de capturas del juego; el título se puso aparte. Ícono a juego en `docs/miniaturas/icono_512.png` (sin subir): media cara del vecino y media de Tomas.
- **Siguiente paso:** probar con 2 y 3 jugadores, y hacer una compra real barata.

## Página del juego y compras (23 de diciembre, tarde)

- **Ícono y miniaturas:** los de `docs/miniaturas/`, aprobados por Roblox. Se suben desde Studio: Archivo > Administrar audiencia > Editar detalles. Cada miniatura nueva se agrega al principio de la lista.
- **Descripción** nueva en inglés; Roblox la traduce sola.
- **Iconos de pases y productos:** subidos los 8 de `docs/tienda/` (se generan con `tools/icons/tarjetas.py`). Para cambiarlos por API, el dueño comparte la carpeta en Studio: Asistente > Permisos de MCP > Acceso a archivos locales.
- **Compras probadas en Studio** con la ventana real de Roblox en modo prueba: 500 y 1,500 monedas, 2x, Vida extra (guardada y comprada estando atrapado) y el crédito de Revivir a un amigo. Todo se entrega exacto y queda guardado. VIP da etiqueta y x2; el perro sale y gruñe.
- **Fallo corregido:** al revivir pagando, el monstruo seguía adentro y volvía a atrapar al jugador con la ventana de compra en pantalla. Ahora el monstruo se va y hay protección mientras sale (`PlayerService.OnRevived`, `ReviveShield` 8 s).
- **Falta:** usar Revivir a un amigo con 2 jugadores reales. Esta PC no tiene memoria para abrir servidor y 2 clientes a la vez.

## Clasificación

El cuestionario se contesta con lo más fuerte que un jugador puede ver, y mentir puede costar la cuenta. Hoy no sostiene "leve": hay un susto a pantalla completa al ser atrapado, persecuciones, susurros y monstruos con bocas deformes. Lo que habría que suavizar está listado por el revisor: quitar el susto y los susurros, monstruos caricaturescos, menos apariciones y textos sin amenazas.

"Leve" y "moderada" se diferencian en los niños de 5 a 8. Para llegar a cualquier menor de 16 Roblox pide además: identidad verificada y verificación en dos pasos del dueño, Roblox Plus o Premium por 2 meses seguidos (o 1,000 Robux reembolsables), el cuestionario completo y 100 jugadores muy activos en 60 días.

## Cierre antes de abrir al público

**Corregido.** Cierre del servidor sin esperar el guardado de quien acaba de salir; recibo que podía guardarse sin su entrega; Revive a Friend que cobraba aunque ya no se pudiera revivir; pase que se daba sin confirmarlo con Roblox; perfil que no volvía a cargar si Roblox fallaba al entrar; partida jugada encima del lobby si fallaba el viaje; jugadores encerrados al terminar. Refrigerador nuevo (el de catálogo salía a media altura y negro). Dos anomalías quedaban tapadas por los letreros del fondo.

**Probado.** 39 de 39 anomalías aparecen, se reportan y se quitan. Noches 3 a 5 con el reloj adelantado, final y regreso al lobby. En el juego publicado: entrar, tienda, votación y **viaje al servidor privado**.

**Aprendido.** `require` desde la herramienta de Studio usa una copia aparte del módulo: los saldos leídos así no son los del juego. Un clic simulado en Roblox Player se registra al siguiente movimiento del mouse. Roblox pide que las imágenes sean de uso libre si el ícono se cambia por API; desde Studio no.

## Ronda 11: qué se hizo (comentarios de la prueba individual)

**Fallos corregidos.** Linterna: en los avatares con articulaciones nuevas el brazo no se levantaba y la luz iba al piso; ahora usa la animación de sostener y la luz va aparte, hacia donde mira la cámara. Música: sonaba unas 6 veces más bajo de lo necesario; ahora entra con un golpe y también hay suspenso cuando un monstruo solo se asoma. Fotos del cuaderno: 50 imágenes sueltas pasaron a 4 láminas (`BookArt.Set`), con dibujo en vivo si una no carga.

**Monedas.** Una partida rápida deja unas 230 a 260 (antes 500 a 700). La cuenta está en `docs/MONETIZATION.md`. Se quitó el paquete de 5,000. El parkour paga 40 una vez al día.

**Menú de compras.** Provisiones de una noche, mejoras, mascotas, títulos, gorras y linternas nuevas (hasta una arcoíris). La tienda física no cambió de tamaño.

**Pedidos.** Cada vecino tiene dos productos en su página y solo pide uno o ambos. Copycat = apariencia o deuda distinta, algo que no se vende, o pide entrar o un favor.

**Anomalías.** Noche 1: aviso con la zona, camino, flecha y contorno. Noche 2: aviso y flecha. Desde la 3: contorno tenue de cerca. Niveles en `Config.AnomalyHints`.

**Cuaderno.** Pestaña de monstruos: qué hace cada uno, cómo se va y dónde estar a salvo.

**Parkour.** 48 pasos (antes 37), 7 checkpoints: troncos nevados, barquillas que se mecen y un tobogán de hielo.

**HUD.** Rediseñado como placas y comandas de papel, en la misma línea de los botones de Roblox.

**Texturas.** Góndolas con empaques impresos, productos realistas en los estantes, cajas de cartón, ventana con barrotes de hierro, vidrio sucio y cortina de láminas, retrato de Ms. Alice, chalecos y gorra con costuras.

**Probado en Studio con 1 jugador:** linterna, música de Tomas, cuaderno y monstruos en celular emulado, menú, pedidos (60 clientes simulados, ninguno fuera de su página), parkour (7 checkpoints, barquillas y tobogán con física; los saltos uno a uno solo por cálculo), aviso de anomalía en la noche 1, barrotes que se doblan, chaleco y gorra.

**Falta probar:** 2 y 3 jugadores, noches completas sin adelantar el reloj, el tutorial, oír la música y compras reales.

**Solo en Studio:** `Assets.Shop11`, `Assets.Products.<Id>R9`, `Assets.Wear` (chalecos verde y azul con textura nueva; las viejas en `ServerStorage.Ronda11.WearR10`) y `ServerStorage.Ronda11`. Detalle en `docs/ASSETS.md`.

## Ronda 10: qué se hizo (comentarios de la primera prueba con amigos)

**Libro.** Papel, cuero, clip y fotos de verdad. Las fotos se toman dentro del juego con el mismo vecino que llega a la ventanilla. Ilustraciones de ropa, mascotas, productos y dinero. Letra Merriweather y Kalam, más grande. Las hojas dan vuelta.

**Vecinos.** Las caras ya no salen blancas. Las manos salían del color de la camisa y la cadera también: corregido con texturas de tela y piel. Lentes oscuros y sombreros que sí se ven, porque son pistas. Perro, gato y perico realistas.

**Nombre del cliente** junto al pedido. Tocarlo abre su página.

**Ropa.** Tres chalecos y una gorra con forma real, que se ajustan a cada avatar. El botón pasa a "Quitar" cuando algo está puesto. La tienda muestra fotos. El perro guardián es un cachorro de verdad.

**Monstruos.** Chocaban con el piso: al salir de un estante quedaban atrapados debajo y de pie flotaban. Ya no chocan con nada. Carla gatea de verdad; Pete camina distinto a Tomas. Las entradas ya no frenan entre un paso y otro. Los avisos dicen cómo hacer que se vayan, con cuenta de segundos (Carla) o porcentaje de luz (Tomas). Carla se va tras 10 s de silencio (antes 14).

**Música y ambiente** propios de cada monstruo: música, tono de color y niebla; la lluvia baja.

**Parkour.** Sube la torre y luego da la vuelta por encima de toda la plaza. 6 checkpoints, letrero para bajarse en cada uno y premio de 40 monedas.

**Solo en Studio:** `Assets.Wear`, `Assets.Cloth`, `Assets.PetsReal` y `ServerStorage.Ronda10` (12 productos realistas, listos para usarse en los estantes). Detalle en `docs/ASSETS.md`.

## Ronda 9: qué se hizo

**Lobby.** 200x150. Parkour en espiral de 40 plataformas y 5 puntos de control; un validador comprueba que no haya atajos ni saltos imposibles. Dos grupos de aros (izquierda y derecha) que funcionan a la vez. Edificios propios, árbol y regalos nuevos.

**Modos.** Al llenarse un aro se vota: Rápido (5 noches, con cinemática final) o Infinito (noches sin fin, reglas al azar, dificultad cada 3 noches, noche especial cada 5, récord personal).

**Ritmo.** Las anomalías ya no van atadas a los clientes. Hay 8 tareas entre clientes, intrusiones sin motivo y rayos que apagan la luz. Un director evita que pasen más de unos 45 s sin nada. Más jugadores, más movimiento.

**Anomalías.** De 25 a 39. Ya no brillan ni se anuncian: se corta el zumbido de la tienda, suena algo en el lugar, parpadea la lámpara cercana, gruñe el perro o lo comenta el vecino.

**Monstruos.** Nombres nuevos y una historia común: fueron vecinos de la calle.
- **Tall Tomas** (`MrBag`): se tapa la cara con la luz y huye si se la sostienen unos 3.5 s.
- **Peekaboo Pete** (`Smiler`): solo avanza si nadie lo mira. Ya respeta la dificultad.
- **Creaky Carla** (`Listener`, nueva): ciega, caza por el ruido. Hay que quedarse quieto.
- Todos entran y salen con animación por ventana, puerta, ducto o debajo de una góndola.

**Interfaz.** Un solo mensaje a la vez; se explica la primera vez y luego se acorta. Botones con icono. Cuaderno para todos a la vez. Se quitó "Revelar (V)" (los guardados se vuelven 50 monedas). Recibo al cerrar cada noche con lo que se pasó por alto.

**Vecinos.** 4 nuevos (24). Piden lo suyo el 65 % de las veces y otra cosa el resto: **pedir otro producto ya no delata a un Copycat**; solo pedir algo que la tienda no vende.

**Mapa.** Luz realista, techo que no se atraviesa, oficina más amplia, reloj, cartel, tele, letreros, etiquetas y empaques nuevos. La tienda bajó de 3,824 a unas 2,340 piezas.

**Guardado y seguridad.** Límites de frecuencia en los mensajes del cliente, reportes con distancia máxima, multas individuales, impulsos guardados por diferencias y guardado antes de viajar.

## Pendiente

- [ ] Prueba real con 2 a 4 jugadores: voto de modo, espera del grupo, cuaderno compartido, dificultad.
- [x] Viaje a servidor privado en el juego publicado.
- [x] Pases y productos a la venta.
- [ ] Prueba publicada: guardado del récord y una compra real.
- [ ] Segunda parte del aspecto: forma del cuerpo de los vecinos, cajas de las góndolas, fachada, pisos y paredes con materiales propios.
- [x] Avatar propio para Creaky Carla.
- [x] Voz para los favores de los Copycats.
- [x] Iconos de los pases y productos a la venta.
- [x] Voces para las líneas nuevas: cinemáticas y los 4 vecinos nuevos.
- [ ] Voz para los 50 comentarios sobre anomalías. No se hicieron: los 20 vecinos de siempre tienen voces de ElevenLabs que no se pueden repetir gratis, y otra voz en el mismo vecino parecería pista de Copycat.
- [ ] La voz de la cinemática inicial en español todavía dice "tiendita de la esquina". Cambiarla al grabar las voces que faltan.
- [ ] Parkour: la segunda mitad (la vuelta a la plaza) solo está comprobada por cálculo.
- [ ] Oír la música de persecución con audio de verdad: en Studio solo se comprobó que carga y suena.
- [ ] Jugar completas las 5 noches y varias de infinito para ajustar el ritmo.

## Errores conocidos

| Error | Dónde | Nota |
|---|---|---|
| Roblox limita cuántas texturas PBR sube esta cuenta por hora (error 429) | Studio | Generar pocas piezas por sesión y revisar la consola |
| Con la espalda pegada al mostrador, la cámara puede salirse por la ventanilla | Mapa | Menor |
| Los letreros de los aros SOLO tapan parte de la pantalla del lobby desde ciertos ángulos | `LobbyService` | Menor |
| Imagen `81504106` no existe | Un modelo de la Creator Store | Solo aviso en consola |

## Falta probar

- El viaje a servidor privado y el guardado de monedas, con el juego publicado.
- Volumen de sonidos y voces en celular.

## Cómo está organizado en Studio

Place `96932212060485`, experiencia `10791468333`, dueño `baitman0218`, Team Create activo.

- `Workspace.Store`: tienda, creada por `map/BuildMap.lua`. Carpetas principales: `Products`, `Decor`, `Gondolas`, `Office`, `Rooms`, `Stock`, `Clutter`, `Wear`, `Lights`, `Entries` (por dónde entran los monstruos), `Markers` y `Zones` (puntos que usan los scripts).
- `Workspace.Street`: calle y fachada, creada por el mismo script.
- Lobby: lo crea `LobbyService` al arrancar, alrededor de `(0, 0, 700)`. No se ve en modo edición.
- `ServerScriptService`: `GameManager` y `Modules`.
- `ReplicatedStorage`: `Remotes`, `Shared` y `Assets`.
- `StarterPlayer.StarterPlayerScripts`: scripts del cliente y carpeta `UI`.
- Sin scripts fuera del repo.

**Solo existe en Studio** (no está en el repo): `ServerStorage.Assets` y `ReplicatedStorage.Assets`, con productos, muebles, piezas del lobby (`TreeR9` y `GiftR9` son las nuevas), mascotas y los avatares `MrBag` y `Smiler`. En `ServerStorage.Ronda9` están las galletas generadas, guardadas para usarlas de cerca.

## Decisiones

| Fecha | Decisión |
|---|---|
| 19 dic | Sin sangre, para todo público y cualquier país |
| 20 dic | Las ventajas con Robux se notan, pero no ganan la partida solas |
| 21 dic | Tienda de 40x28; noches 1 y 2 más tranquilas |
| 22 dic | El cuaderno deja de ser para un solo lector: todos lo pueden abrir |
| 22 dic | Las anomalías ya no brillan ni se anuncian en pantalla |
| 22 dic | Habrá modo rápido (5 noches) y modo infinito |
| 22 dic | Los monstruos cambian de nombre y habrá tres |
| 22 dic | Monstruos: Tall Tomas, Peekaboo Pete y Creaky Carla, antiguos vecinos |
| 22 dic | Pedir otro producto de la tienda ya no es pista de Copycat |
| 22 dic | En los estantes van cajas con etiqueta; los modelos muy detallados se pierden a esa distancia |
| 22 dic | Se trabaja por turnos, nunca los dos a la vez |
| 22 dic | El nombre del cliente se ve en pantalla; tocarlo abre su página |
| 22 dic | El parkour da 40 monedas |
| 23 dic | La tienda se llama **Alice's 24/7**, igual en todos los idiomas |
| 23 dic | Las anomalías se guían en las noches 1 y 2; después, contorno tenue |
| 23 dic | Los vecinos solo piden lo de su página (dos productos). Anula lo decidido el 22: pedir otro producto confundía |
| 23 dic | La tienda física no se agranda |
| 23 dic | Una partida rápida deja unas 240 monedas; sin paquete de 5,000 |
| 23 dic | Con un monstruo adentro se detiene todo el turno, incluido el reloj |
| 23 dic | Una partida normal deja unas 160 monedas (anula las 240) |
| 23 dic | Los monstruos no pueden parecer personas |
| 24 dic | Las reglas de Ms. Alice van en la pared, nunca en el mostrador |
| 24 dic | Un monstruo nunca aparece ni desaparece a la vista: siempre entra y sale con animación, también en el patio |
| 24 dic | La cinemática inicial va siempre en el modo rápido y nunca en el infinito |
| 24 dic | El suelo, los muros y los objetos del patio van modelados en Blender, no con piezas de Roblox |

## Qué gusta y qué no

**Gusta:** el lobby y las mecánicas del parkour, la entrada de Tomas, que en celular se lea todo, las flechas hacia el producto, el tiempo que da cada cliente, el tamaño de la tienda, el nivel de miedo actual, la idea del cuaderno.

**No gusta (ronda 12):** monstruos que parecen humanos sucios, que se los trague el piso, tienda muy iluminada, mascotas que se arrastran, muebles a escala chica, manchas que son círculos.

**Gusta (ronda 12):** entradas de los monstruos, salida por el ducto, flecha azul de las anomalías, el libro, el ritmo, el HUD de PC, los tres monstruos nuevos.

**No gusta:** iconos hechos con círculos y rectángulos, letra pequeña, ropa que es un cubo, no poder quitarse algo comprado, no saber cómo se va un monstruo, el nombre "Tiendita", pantalla llena de letras, pantalla muy oscura en celular, objetos que parecen bloques, texturas planas, carteles de texto negro sobre blanco, el reloj, el brillo de las anomalías, los nombres de los monstruos, que un monstruo aparezca de la nada, que todo se sienta predecible.

## Lo que aprendimos (sirve para los próximos juegos)

Lo nuevo se escribe en la skill `juegos-roblox`. Esta lista se queda como historial.

- Un modelo con las caras al revés casi parece normal: se ve su interior. Antes de subir una malla hecha por código, comprobar que su volumen con signo sea positivo.
- En el mundo, las piezas unidas de un personaje no se colocan una por una: mover una mueve a todas. Se animan con los motores.
- Buscar una voz por su texto exacto se rompe en silencio al cambiar una palabra. Usar ids.
- Windows bloquea los programas compilados en la PC sin firma. Buscar una versión en Python antes de compilar.
- Studio, Blender y un modelo de voz no caben juntos en 8 GB de memoria: uno a la vez.
- Un `pcall` mudo esconde errores durante días. Si algo visual "no cambió", leer la propiedad en Studio.
- Un modelo gratis puede ser más pesado y más feo que uno propio: cada caja de galletas tiene 78 piezas lisas, 1,248 en total.
- Las texturas de la Creator Store pueden no estar aprobadas para nuestra cuenta. Revisar la consola después de insertar.
- Una mecánica "para que hablen entre ellos" puede estorbar en la práctica. Probar con personas antes de pulirla.
- Los límites del mapa tienen que ser invisibles desde el primer día.
- Los hallazgos de un agente se comprueban en el código antes de darlos por ciertos.

- Las cajas rojas "OOF!" salen cuando a un modelo generado por código (`ProceduralModel`) se le quitan los scripts. No usar esos modelos.
- Receta que funciona para objetos realistas: `generate_mesh` de una sola pieza y luego `generate_texture` en calidad alta. De uno en uno: varios a la vez fallan.
- Los generadores fallan si se entra a Play mientras trabajan. Y con Studio minimizado las capturas salen grises.
- En el estante importa la silueta y la etiqueta; el detalle fino, solo en lo que se ve de cerca.
- El material Glass tapa los carteles (`SurfaceGui`) que tiene detrás.
- Dos piezas en el mismo plano parpadean: separarlas unas centésimas.
- Un revisor independiente encontró fallos que la prueba a mano no mostró. Vale la pena siempre.

- Un `Humanoid` vuelve a encender la colisión del torso y la cabeza aunque `CanCollide` sea false. Usar un grupo de colisión.
- Un `Humanoid` sin `SurfaceAppearance` pinta cada extremidad de un solo color. Sin `Humanoid`, la cara con textura sale blanca.
- Los giros mandados por atributos llegan a unos 20 por segundo: el cliente tiene que suavizarlos.
- Para revisar una animación, tomar fotos seguidas con una cámara que siga al personaje. A ojo no se veía que estaba bajo el piso.
- Fotografiar modelos sobre fondo magenta en Studio y recortarlos da iconos realistas gratis.
- Si algo es pista del juego, comprobar que se vea de frente.

- Un celular no alcanza a mostrar decenas de imágenes sueltas: juntar iconos y fotos en láminas de 1024.
- `PlaybackLoudness` dice qué tan fuerte viene grabada una pista; comparar antes de poner el volumen.
- Los avatares nuevos no traen `Motor6D`: mover brazos con animaciones, no con `C0`.
- Roblox limita las subidas de texturas PBR por hora; si falla, usar el modelo con textura simple.
- El generador de materiales de Studio falla desde diciembre de 2026; el de modelos sí funciona.
- `PreloadAsync` puede decir Failure en imágenes que sí se ven: mirar `IsLoaded` del ImageLabel.
- La ropa se pone antes de que termine de cargar el avatar y se pierde: revisar unos segundos después.
- Blender sin ventana (`blender -b -P script.py`) hace 20 iconos 3D en un minuto y se suben como una sola lámina.
- Studio puede cerrarse por el controlador de video ("Device removed"). Con Team Create no se pierde lo guardado.

- En Luau `#lista ^ 0.5` se lee como `#(lista ^ 0.5)`: usar paréntesis.
- Modelar con campos de distancia (SDF) en Blender y hornear color, relieve y brillo da criaturas detalladas sin pagar nada.
- Con Studio minimizado las capturas salen grises: restaurar la ventana.
- Para publicar: con Studio al frente, Alt+P. El menú Archivo se cierra si se captura la pantalla.

- Las texturas de 2048 están bien para el color; relieve y brillo a 1024. Con todo a 2048, Studio se cayó por memoria de video.
- Al insertar un modelo por id, Studio lo gira hacia donde mira la cámara. Hay que enderezarlo antes de colocarlo.
- Las mallas importadas llegan giradas media vuelta: lo que gire por código (tapas, palancas) tiene que tomarlo en cuenta.
- Las sombras de una luz no se ven en calidad baja. Un susto que dependa de ellas no existe en un celular: usar siluetas a contraluz.
- Mientras una textura carga, la pieza se ve de su color base. Ponerle el color promedio y pedir las texturas al arrancar.
- Una captura aérea no dice nada: probar todo a la altura y con la luz del jugador.

## Historial

- **Ronda 8 (21 dic):** tienda 40x28 sin estorbos, HUD para celular, monstruos con rutas, voces ES/EN con ElevenLabs (guion en `tools/voice/lines.json`, ids en `VoiceLines.lua`), lobby con árbol 3D y parkour, precios VIP 299 y Guard Dog 149.
- **Ronda 7 (20 dic):** fachada, 20 vecinos, 13 productos, partidas aleatorias, publicación inicial.
- **Ronda 6 (20 dic):** lobby navideño, vecinos R15, The Smiler, pedidos dobles, tutorial, tienda con Robux, traducción automática.
- **Ronda 5 (19 dic):** modos de 1 a 4, carta ilustrada, cuaderno tipo álbum, reporte por clic, sin sangre.
- **Antes:** prototipo y ronda de realismo. Detalle en los commits.
