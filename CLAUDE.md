# Don't Trust the Neighbors (Tiendita de Noche)

Hablar con la usuaria en español, corto y directo. Todo texto que se le entregue debe sonar natural, no a IA.
Ella está en Windows. Publicar en Roblox, configurar la página del juego, Robux y aceptar términos o compras los hace ella.
Pedir su sí antes de instalar cualquier programa o plugin.

## El juego

Terror cooperativo para 1 a 4 jugadores. Sin sangre ni gore: tiene que ser apto para todo público (decisión de la usuaria, 19 dic 2026; antes había pedido algo de sangre y lo retiró). Turno de noche (10 PM a 5 AM) en una tienda de esquina. Pensado para público general de cualquier país: nombres en inglés, precios en dólares, productos que cualquiera reconoce (nada de comida o referencias latinas). Tiene que verse realista y dar miedo de verdad: sombras, luz, niebla, lluvia, sonido y suspenso (decisión de la usuaria, 19 dic 2026).
- Los vecinos llegan a la ventanilla a comprar. Algunos son Copycats: 1 o 2 detalles cambiados (camisa, lentes, sombrero, mascota, deuda, o piden algo que la tienda no vende).
- Cuaderno de cuentas (mecánica central): una página por vecino con dibujo, ropa, lentes/sombrero, mascota, qué compra siempre y cuánto debe. Solo un jugador lo tiene abierto a la vez, para que tengan que hablar. Se abre con Q.
- Si coincide se vende; si no, se baja la cortina.
- Anomalías en la tienda entre clientes. Se reportan con R y luego clic sobre el objeto (se resalta al pasar el mouse); reporte falso quita monedas.
- Lobby con 4 plataformas (modo 1, 2, 3 o 4 jugadores). El modo sube la cantidad de anomalías y clientes; cada noche sube un poco la dificultad (Config.Difficulty).
- Antes de la noche 1 hay una carta ilustrada con las reglas y un botón I'M READY (75 s máximo).
- The Hollow Man entra rompiendo algo al azar: ventana lateral, puerta de atrás, ducto del techo o la cortina del frente.
- Vender a un Copycat o juntar 3 anomalías sin reportar trae a The Hollow Man: figura alta de bolsas plásticas con un solo ojo, la cara del ícono. Persigue al más cercano, no entra a la bodega ni al cuarto frío con la puerta cerrada, la linterna (batería limitada) lo hace retroceder. Atrapado = espectador, revive al final de la noche. Durante la noche se deja ver de lejos para crear suspenso.
- Ms. Alice (dueña) nunca aparece; deja notas con su historia. El perro de afuera ladra una vez por noche cuando se acerca un Copycat.
- Partida: 5 noches de unos 2.5 min. Primer susto antes del minuto 1 (se va la luz y golpean la reja). Noche 5: The Hollow Man disfrazado de Ms. Alice.
- Monedas por venta correcta, Copycat atrapado, anomalía reportada y noche sobrevivida. Mejoras (linterna, campanita, cámara), cosméticos, turno del día con regla especial y doble monedas. Robux: vida extra, revivir a un amigo, pases (VIP x2 monedas, linterna pro, cámara de seguridad) y cosméticos. Ventajas que se notan pero no ganan la partida solas (decisión de la usuaria, 20 dic 2026; antes era solo comodidad o apariencia). Catálogo y precios en docs/MONETIZATION.md.
- Se parece a That's Not My Neighbor, así que la portada debe mostrar tienda, cuaderno y The Hollow Man. Título en inglés, con localización.
- The Hollow Man es un humanoide pálido y demacrado (referencias: criaturas tipo Shawarma Anomalies), un avatar R15 generado con IA guardado en el place. Modelos externos documentados en docs/ASSETS.md.
- Sonidos: ids en src/shared/Sounds.lua, casi todos de las bibliotecas con licencia de Roblox (ProSoundEffects, APM), elegidos con search_asset del MCP de Studio.

## Estado

Fase 2 corre en Studio desde el 19 dic 2026 y se probó por MCP: 5 noches con dificultad creciente, 12 vecinos con dibujo en el cuaderno, cuaderno para un solo lector, 25 anomalías, The Hollow Man que persigue (linterna lo empuja, bodega y cuarto frío con puerta cerrada salvan), espectadores que reviven al final de la noche, el perro que ladra, primer susto (apagón y golpes en la reja), notas de la dueña y final de la noche 5. Comandos de prueba en Studio: `ServerScriptService.DebugGame:Invoke("chase" | "anomaly" | "skip" | "night" | "licha" | "customer" | "state" | "mode" | "ready")`.

Ronda de realismo (19 dic 2026, también probada en Studio): contenido para público general, iluminación Future con sombras, niebla y llovizna, sonidos reales, The Hollow Man de plástico arrugado con ojo hundido que acecha durante la noche y apaga luces, vecinos más detallados con Copycats que no parpadean, susto final con primer plano.

Ronda 5 (19 dic 2026, probada en Studio con 1 jugador): lobby con modos, carta ilustrada, cuaderno tipo álbum con contadores, reporte por clic, sin sangre, props realistas (modelos en docs/ASSETS.md), entradas de The Hollow Man con vidrio roto, más dificultad por jugadores y por noche.

Ronda 6 (20 dic 2026, agentes en Sonnet; probada en Studio con 1 jugador): tienda 1.7x (40x28), lobby navideño al aire libre, vecinos R15 con cabeza dinámica (NeighborRig), retratos en ReplicatedStorage.NeighborPortraits, segundo monstruo The Smiler (noches 3-4, ambos en la 5; caja de fusibles en la oficina), pedidos de 2 productos en noches 4-5, cinemática y tutorial que se saltan, botones para celular, tienda con Robux y recompensa diaria (ids en Config.Monetization, en 0 hasta que ella los cree), traducción automática ES/EN (src/shared/Locale.lua; forzar con el atributo Language del jugador).

Sin probar todavía: el lobby con varios jugadores y el teleport a servidor privado (solo funciona publicado), partidas con 2 o más jugadores (espectador y candado del cuaderno) y monedas guardadas, que necesitan el juego publicado con acceso a API activado.

Publicado el 20 dic 2026: experience "Don't Trust the Neighbors" (GameId 10791468333, PlaceId 96932212060485, Team Create, máx. 60 jugadores). Se publica desde Studio con Alt+P. El monstruo principal se llama The Hollow Man (antes Mr. Bag; por dentro sigue MrBag). Ronda 7: tienda 50x34 con fachada, 20 vecinos, 13 productos, partidas aleatorias (GameRandom/RunPlan, DebugGame 'seed'), Smiler con 5 escenas de entrada, voces con AudioTextToSpeech (reemplazadas en la ronda 8).

Ronda 8 (21 dic 2026, agentes en Sonnet; probada en Studio con 1 jugador): tienda de vuelta a 40x28 sin estorbos (estantes con colisión lisa, nadie trepa), fusibles junto a la puerta de la oficina con guía al apagón, HUD por zonas para celular (nada se encima), noches 1-2 lentas para principiantes (120 y 100 s de paciencia, una anomalía a la vez y solo evidentes, flechas al producto), anomalías más obvias con sonido y aviso de zona, monstruos con pathfinding (MonsterNav) y animaciones de Roblox, lobby con árbol 3D y parkour, precios VIP 299 y Guard Dog 149, sustos más suaves para clasificación Mínima/Leve.
Voces: guion en tools/voice/lines.json (EN y español latino, con chistes), generadas con ElevenLabs v4 por fal.ai, cortadas y juntadas en 3 sprites por idioma con tools/voice/voicebuild.js (en la PC, necesita ffmpeg) y subidas con open_cloud_invoke del MCP de Studio (la carpeta roblox-studio\voice está autorizada en Asistente > Configuración > Permisos MCP). Ids y tiempos en src/shared/VoiceLines.lua (tools/voice/sync_lines.py --manifest).

## Cómo se trabaja con Studio

Ver README, sección de sincronización. Flujo: editar aquí, commit y push, luego en la PC `git fetch` + `node sync.js <sha> <archivos> --save` y probar con `scenario.js`. Studio tiene que estar abierto con el place y decir "MCP Ready".

## Pendiente, en orden

1. Probar con 2 jugadores (Test > Clients and Servers) y, cuando ella publique, las monedas guardadas.
2. Revisar en juego real que los sonidos suenen bien y a buen volumen.
3. Localización ES/PT/FR/DE/ID/KO.
4. Mejoras, cosméticos y turno del día.
5. Revisar si el globo de diálogo del vecino se ve en pantalla real (en la captura del MCP no aparece).
