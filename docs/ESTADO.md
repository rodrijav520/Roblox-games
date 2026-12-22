# Estado del juego

Última actualización: 22 de diciembre de 2026. Se actualiza al cerrar cada turno (reglas en `CLAUDE.md`).

## En qué quedamos

- El juego corre de principio a fin con 1 jugador: lobby, 5 noches, vecinos, anomalías, dos monstruos, tienda y guardado.
- Los 45 scripts de Studio son idénticos al repo (comprobado el 22 dic sobre el commit `0718ebd`).
- Se hizo una auditoría completa y se probó con otras personas. De ahí sale la ronda 9.
- **Siguiente paso:** construir la ronda 9, en el orden de la lista de abajo.

## Ronda 9: lo pedido el 22 de diciembre

### Lobby
- [ ] Parkour más largo, más difícil y para varios a la vez. Que un salto no permita saltarse peldaños ni niveles.
- [ ] Quitar de la vista las cajas rojas que dicen "OFF" y conservar el límite del mapa.
- [ ] Dos grupos de plataformas de 1, 2, 3 y 4 jugadores: uno a la izquierda y otro a la derecha.
- [ ] Lobby un poco más grande, con mejor árbol, regalos y acabados.

### Ritmo y anomalías
- [ ] Más aleatorio: qué vecinos llegan, qué piden, qué anomalías salen y cuándo.
- [ ] Siempre algo que hacer entre clientes (tareas, más anomalías), sin que se sienta apurado. No tocar la paciencia del cliente.
- [ ] Con 2, 3 y 4 jugadores, claramente más intenso.
- [ ] Nada de iluminar la anomalía ni avisarla en pantalla. En su lugar, una pista sutil.
- [ ] Mantener las flechas hacia el producto: gustan.
- [ ] Anomalía de la tele: se enciende sola con un programa.
- [ ] Más vecinos y más anomalías.
- [ ] Rayos que apagan la luz unos segundos de vez en cuando.

### Modos
- [ ] Después de elegir cuántos juegan, elegir modo:
  - **Rápido:** 5 noches, con cinemática al inicio y al final.
  - **Infinito:** noches sin fin, ninguna igual, dificultad por escalones, récord personal de noches.

### Monstruos
- [ ] Un tercer monstruo, que dé más miedo.
- [ ] Nombres nuevos para The Hollow Man y Mr. Bag.
- [ ] Entradas y salidas animadas (ventana, puerta, techo). Nunca aparecer ni desaparecer de golpe.
- [ ] Linterna: si se le apunta unos segundos seguidos, huye con una animación. Hoy solo se desliza hacia atrás y da risa.
- [ ] A veces entran sin motivo aparente. Más sonido y suspenso.

### Multijugador
- [ ] El cuaderno lo pueden abrir todos a la vez.
- [ ] La partida espera a que lleguen todos antes de empezar.

### Aspecto
- [ ] Rediseño general más realista: piso, fachada, estantes, productos, ventanas, vecinos, monstruos.
- [ ] Primero una muestra de varios objetos para aprobar el estilo.
- [ ] Rehacer el cartel de Ms. Alice (letras negras sobre blanco) y el reloj de pared.
- [ ] Tele más grande y oficina más amplia.

### Ventas
- [ ] Crear pases y productos en Roblox y poner sus ids en `Config.Monetization`. Hoy todos están en 0 y no se vende nada.
- [ ] Antes de vender: asegurar que vidas extra e impulsos no se pierdan al pasar del lobby a la partida.

## Errores conocidos

| Error | Dónde | Cómo se comprobó |
|---|---|---|
| La luz realista nunca se aplicó: `Technology` ya no se puede cambiar por script y un `pcall` esconde el fallo. Hay que usar `LightingStyle` | `map/BuildMap.lua:3256` | Studio y documentación |
| The Smiler dura siempre 100 s: se lee `SmilerDuration`, que nadie manda | `MonsterDirector.lua:135` | Código |
| La linterna empuja al monstruo a través de las paredes | `MrBagService.lua:654` | Código |
| La partida empieza cuando el primero en cargar marca "listo", sin esperar al resto | `GameManager.server.lua:861` | Código |
| Se puede reportar una anomalía desde cualquier distancia | `GameManager.server.lua:370` | Código |
| Los reportes falsos de un jugador vacían las monedas del equipo | `GameManager.server.lua:125` | Código |
| Varios mensajes del cliente no tienen límite de frecuencia (linterna, listo, cuaderno, decisión, preferencias) | `GameManager.server.lua`, `PlayerService.lua` | Auditoría |
| Los impulsos se guardan enteros, sin bloqueo entre servidores: podrían perderse al viajar a la partida | `PlayerService.lua:189` | Código, sin reproducir |
| El lobby arma unos 70 modelos de vecinos que no usa | `CustomerService.lua:21` | Auditoría |
| De pie sobre un objeto alto (zona de la caja de fusibles) la cámara atraviesa el techo | Mapa | Reportado al jugar |
| El cuaderno para un solo lector falla con 2 o 3 jugadores | `PlayerService.lua` | Reportado al jugar |
| La bolsa de papas sale blanca: Roblox no aprueba la textura `9593827153` | `Assets.Products.CrunchyChips` | Consola de Studio |
| `tools/studio-bridge/sync.js` busca el repo en `../roblox-games` y no funciona desde dentro del repo | `sync.js` | Código |

## Falta probar

- Partidas reales de 2 a 4 jugadores después de la ronda 9.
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

**Solo existe en Studio** (no está en el repo): `ReplicatedStorage.Assets`, con 13 productos, 36 muebles, 9 piezas del lobby, 6 mascotas y los avatares `MrBag` y `Smiler`.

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
| 22 dic | Se trabaja por turnos, nunca los dos a la vez |

## Qué gusta y qué no

**Gusta:** las flechas hacia el producto, el tiempo que da cada cliente, el tamaño de la tienda, el nivel de miedo actual, la idea del cuaderno.

**No gusta:** objetos que parecen bloques, texturas planas, carteles de texto negro sobre blanco, el reloj, el brillo de las anomalías, los nombres de los monstruos, que un monstruo aparezca de la nada, que todo se sienta predecible.

## Lo que aprendimos (sirve para los próximos juegos)

- Un `pcall` mudo esconde errores durante días. Si algo visual "no cambió", leer la propiedad en Studio.
- Un modelo gratis puede ser más pesado y más feo que uno propio: cada caja de galletas tiene 78 piezas lisas, 1,248 en total.
- Las texturas de la Creator Store pueden no estar aprobadas para nuestra cuenta. Revisar la consola después de insertar.
- Una mecánica "para que hablen entre ellos" puede estorbar en la práctica. Probar con personas antes de pulirla.
- Los límites del mapa tienen que ser invisibles desde el primer día.
- Los hallazgos de un agente se comprueban en el código antes de darlos por ciertos.

## Historial

- **Ronda 8 (21 dic):** tienda 40x28 sin estorbos, HUD para celular, monstruos con rutas, voces ES/EN con ElevenLabs (guion en `tools/voice/lines.json`, ids en `VoiceLines.lua`), lobby con árbol 3D y parkour, precios VIP 299 y Guard Dog 149.
- **Ronda 7 (20 dic):** fachada, 20 vecinos, 13 productos, partidas aleatorias, publicación inicial.
- **Ronda 6 (20 dic):** lobby navideño, vecinos R15, The Smiler, pedidos dobles, tutorial, tienda con Robux, traducción automática.
- **Ronda 5 (19 dic):** modos de 1 a 4, carta ilustrada, cuaderno tipo álbum, reporte por clic, sin sangre.
- **Antes:** prototipo y ronda de realismo. Detalle en los commits.
