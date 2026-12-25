# Don't Trust the Neighbors

Reglas del proyecto. Lo que está pasando ahora (hecho, pendiente, errores, siguiente paso) vive en `docs/ESTADO.md`, no aquí.

**Antes de tocar modelos, monstruos, sonido, Studio o publicar, cargar la skill `juegos-roblox`** (`.claude/skills/juegos-roblox`). Ahí está lo aprendido, con herramientas para probar.

## Turnos: dos personas, dos computadoras, un repo

Trabajan dos personas por turnos, cada una con su Claude. GitHub es el único punto en común: lo que no se sube, la otra persona no lo ve.

**Al empezar cada turno**
1. `git pull` en la rama principal.
2. Leer `docs/ESTADO.md` y los últimos commits (`git log -10`).
3. Decir en pocas líneas en qué quedaron y cuál es el siguiente paso, antes de tocar nada.
4. Comprobar que Studio tiene los mismos scripts que el repo. Si hay diferencias, preguntar cuál manda.

**Al terminar cada turno**
1. Traer al repo todo script que se haya creado o cambiado dentro de Studio.
2. Actualizar `docs/ESTADO.md`: qué se hizo, decisiones, qué falta, errores conocidos, siguiente paso, y qué se aprendió o qué gustó y qué no.
3. Anotar ahí los cambios de mapa, modelos, luces, materiales o interfaz hechos dentro de Studio. No salen en los commits.
4. Commit y push. Confirmar que subió (`git fetch` y comparar con `origin`) y que no queda nada en otra rama, en stash o sin guardar.
5. Solo entonces avisar que la otra persona puede seguir.

## Cómo hablar y qué pedir

- Español, corto y directo. El texto que lean otras personas tiene que sonar natural, no a IA.
- Las dos personas usan Windows.
- Publicar el juego, aceptar términos, verificar identidad y pagar lo hace siempre una persona.
- Crear o cambiar pases, productos y precios solo cuando una de las dos personas lo pide.
- Pedir permiso antes de instalar programas o plugins.
- El repo es público: nada de claves, tokens ni datos personales.

## El juego

Terror cooperativo para 1 a 4 jugadores. Turno de noche (10 PM a 5 AM) en una tienda de esquina.

- **Para todo público.** Sin sangre ni gore. Susto y suspenso constantes, de leve a moderado.
- **Para cualquier país.** Nombres en inglés, precios en dólares, productos que cualquiera reconoce. Traducción automática ES/EN.
- **Realista y con identidad propia.** Nada que parezca bloques lisos o hecho por IA: materiales con textura, sombras, desgaste, objetos con forma.
- **Vecinos y Copycats.** Los vecinos llegan a la ventanilla. Cada página trae dos productos y el vecino solo pide uno o ambos. Algunos son Copycats: cambia algo de su apariencia o su deuda, piden algo que la tienda no vende, o piden entrar o un favor. Nunca piden otro producto de la tienda (confunde). Si coincide con el cuaderno se vende; si no, se baja la cortina.
- **Cuaderno (Q).** Una página por vecino: dibujo, ropa, lentes, sombrero, mascota, qué compra y cuánto debe.
- **Anomalías.** Cosas que cambian en la tienda. Se reportan con R y clic. En las noches 1 y 2 se guía al jugador (aviso con la zona, flecha y contorno suave). Desde la 3 solo un contorno tenue y lento, de cerca, y las pistas de sonido, luz o gente. Nunca un brillo fuerte. Los niveles están en `Config.AnomalyHints`. Un reporte falso quita monedas.
- **Monstruos.** Tall Tomas, Peekaboo Pete y Creaky Carla, antiguos vecinos de la calle. Entran por vender a un Copycat, por juntar anomalías o sin motivo. La bodega y el cuarto frío con la puerta cerrada protegen. Quien es atrapado queda de espectador y revive al final de la noche. Siempre entran y salen con animación.
- **Ms. Alice**, la dueña, nunca aparece de noche: deja notas con la historia. Si alguien dice ser ella, no lo es.
- **Robux:** comodidad y apariencia. Las ventajas se notan, pero no ganan la partida solas. Catálogo en `docs/MONETIZATION.md`.
- **Oscuridad:** con un monstruo adentro solo se ve claro a pocos metros. Los niveles están en `Config.Dark`; no subirlos para "que se vea mejor".
- Se parece a *That's Not My Neighbor*: la portada y las mecánicas tienen que marcar la diferencia (tienda, cuaderno compartido, anomalías, monstruos).

## Interfaz

- Un solo mensaje a la vez en pantalla. Peligro primero, luego objetivo, luego aviso (`UI/Notice.lua`).
- Se explica completo la primera vez; después, versión corta o icono.
- Nada tapa el centro, el joystick ni el salto. Probar siempre en celular (800x360).

## Código

- Los datos del juego van en `src/shared/Config.lua`, no regados en la lógica.
- El servidor manda. Todo RemoteEvent valida tipo, estado y frecuencia; el cliente nunca decide monedas, compras ni resultados.
- No esconder errores con `pcall` sin avisar. La iluminación realista estuvo apagada varios días por un `pcall` mudo.
- No usar API obsoletas de Roblox. Ante la duda, consultar `get_best_practices` y la documentación con el MCP de Studio.
- Todo texto nuevo que vea el jugador se agrega también a `src/shared/Locale.lua`.
- Celular primero: probar la interfaz en pantalla chica y cuidar piezas, luces con sombra y texturas.
- Sonidos: ids en `src/shared/Sounds.lua`, con licencia de Roblox o generados por nosotros.

## Studio

- El repo manda en scripts y en el generador del mapa (`map/BuildMap.lua`). El place manda en los modelos (`ServerStorage.Assets`; en `ReplicatedStorage.Assets` solo lo que usa el cliente: `Shop11` y `Creatures`), documentados en `docs/ASSETS.md`.
- Volver a correr `BuildMap.lua` borra y rehace `Workspace.Store` y `Workspace.Street`. Lo que se mueva a mano ahí se pierde: hay que llevarlo al script.
- El lobby lo arma `LobbyService` al arrancar el servidor; en modo edición no se ve.
- Cómo sincronizar: README, sección de Studio. Guardar en Studio no publica.
- Comandos de prueba, solo en Studio: `ServerScriptService.DebugGame:Invoke("chase" | "smiler" | "listener" | "intrusion" | "blackout" | "anomaly" | "reveal" | "chore" | "skip" | "night" | "endless" | "licha" | "customer" | "state" | "mode" | "ready" | "wear")`.
