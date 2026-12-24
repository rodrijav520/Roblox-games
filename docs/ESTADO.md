# Estado del juego

Última actualización: 23 de diciembre de 2026. Se actualiza al cerrar cada turno (reglas en `CLAUDE.md`).

## En qué quedamos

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
- **Iconos de pases y productos:** listos en `docs/tienda/` (8 imágenes, generadas con `tools/icons/tarjetas.py`). **Falta subirlos:** hay que compartir esa carpeta en Studio (Configuración del Asistente > Permisos de MCP > Acceso a archivos locales) o subirlos a mano en el panel de Roblox.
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
- [ ] Avatar propio para Creaky Carla (hoy usa el de Tomas oscurecido, que se ve bien). Faltan referencias.
- [ ] Voz para los favores de los Copycats (hoy solo texto).
- [ ] Iconos de los 9 pases y productos (hoy usan el de Roblox).
- [ ] Voces para las líneas nuevas: 2 de la cinemática inicial, 6 de la final y los 4 vecinos nuevos.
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

**Solo existe en Studio** (no está en el repo): `ReplicatedStorage.Assets`, con productos, muebles, piezas del lobby (`TreeR9` y `GiftR9` son las nuevas), mascotas y los avatares `MrBag` y `Smiler`. En `ServerStorage.Ronda9` están las galletas generadas, guardadas para usarlas de cerca.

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

## Qué gusta y qué no

**Gusta:** el lobby y las mecánicas del parkour, la entrada de Tomas, que en celular se lea todo, las flechas hacia el producto, el tiempo que da cada cliente, el tamaño de la tienda, el nivel de miedo actual, la idea del cuaderno.

**No gusta:** iconos hechos con círculos y rectángulos, letra pequeña, ropa que es un cubo, no poder quitarse algo comprado, no saber cómo se va un monstruo, el nombre "Tiendita", pantalla llena de letras, pantalla muy oscura en celular, objetos que parecen bloques, texturas planas, carteles de texto negro sobre blanco, el reloj, el brillo de las anomalías, los nombres de los monstruos, que un monstruo aparezca de la nada, que todo se sienta predecible.

## Lo que aprendimos (sirve para los próximos juegos)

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

- Para publicar: con Studio al frente, Alt+P. El menú Archivo se cierra si se captura la pantalla.

## Historial

- **Ronda 8 (21 dic):** tienda 40x28 sin estorbos, HUD para celular, monstruos con rutas, voces ES/EN con ElevenLabs (guion en `tools/voice/lines.json`, ids en `VoiceLines.lua`), lobby con árbol 3D y parkour, precios VIP 299 y Guard Dog 149.
- **Ronda 7 (20 dic):** fachada, 20 vecinos, 13 productos, partidas aleatorias, publicación inicial.
- **Ronda 6 (20 dic):** lobby navideño, vecinos R15, The Smiler, pedidos dobles, tutorial, tienda con Robux, traducción automática.
- **Ronda 5 (19 dic):** modos de 1 a 4, carta ilustrada, cuaderno tipo álbum, reporte por clic, sin sangre.
- **Antes:** prototipo y ronda de realismo. Detalle en los commits.
