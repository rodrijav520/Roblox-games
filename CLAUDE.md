# Don't Trust the Neighbors (Tiendita de Noche)

Hablar con la usuaria en español, corto y directo. Todo texto que se le entregue debe sonar natural, no a IA.
Ella está en Windows. Publicar en Roblox, configurar la página del juego, Robux y aceptar términos o compras los hace ella.
Pedir su sí antes de instalar cualquier programa o plugin.

## El juego

Terror suave cooperativo, 1 a 4 jugadores, madurez Mínima, sin sangre. Turno de noche (10 PM a 5 AM) en una tienda de barrio guatemalteca.
- Los vecinos llegan a la ventanilla a comprar. Algunos son Copycats: 1 o 2 detalles cambiados (camisa, lentes, sombrero, mascota, deuda, o piden algo que la tienda no vende).
- Cuaderno del fiado (mecánica central): una página por vecino con dibujo, ropa, lentes/sombrero, mascota, qué compra siempre y cuánto debe. Solo un jugador lo tiene abierto a la vez, para que tengan que hablar. Se abre con Q.
- Si coincide se vende; si no, se baja la cortina.
- Anomalías en la tienda entre clientes (producto movido, calendario con otro mes, foto de Doña Licha de cabeza, gaseosa que brilla, luz roja). Se reportan en el cuaderno; reporte falso quita monedas.
- Vender a un Copycat o juntar 3 anomalías sin reportar trae a Mr. Bag (Señor Bolsa): figura alta de bolsas plásticas con un solo ojo, la cara del ícono. Persigue al más cercano, no entra a bodega ni refri con la puerta cerrada, la linterna (batería limitada) lo hace retroceder. Susto corto, sin violencia. Atrapado = espectador, revive al final de la noche.
- Doña Licha (dueña) nunca aparece; deja notas y páginas arrancadas con su historia. Canelo, el perro, ladra una vez por noche cuando se acerca un Copycat.
- Partida: 5 noches de unos 2.5 min. Primer susto antes del minuto 1 (se va la luz y tocan la reja). Noche 5: Mr. Bag disfrazado de Doña Licha.
- Monedas por venta correcta, Copycat atrapado, anomalía reportada y noche sobrevivida. Mejoras (linterna, campanita, cámara), cosméticos (delantales, gorras), turno del día con regla especial y doble monedas. Robux solo para comodidad o apariencia, nunca pay-to-win.
- Estilo low poly, cálido adentro y azul oscuro afuera, llovizna, marcas inventadas. Se parece a That's Not My Neighbor, así que la portada debe mostrar tienda, cuaderno y Mr. Bag.
- Eventos GT: posadas, alfombras de Semana Santa, barriletes, fiestas patrias. Título en inglés, con localización.

## Estado

Fase 2 corre en Studio desde el 19 dic 2026 y se probó por MCP: 5 noches con dificultad creciente, 12 vecinos con dibujo en el cuaderno, cuaderno para un solo lector, 25 anomalías, Mr. Bag que persigue (linterna lo empuja, bodega y cuarto frío con puerta cerrada salvan), espectadores que reviven al final de la noche, Canelo, primer susto (apagón y golpes en la reja), notas de Doña Licha y final de la noche 5. Comandos de prueba en Studio: `ServerScriptService.DebugGame:Invoke("chase" | "anomaly" | "skip" | "night" | "licha" | "customer" | "state")`.

Sin probar todavía: partidas con 2 o más jugadores (espectador y candado del cuaderno) y monedas guardadas, que necesitan el juego publicado con acceso a API activado.

## Cómo se trabaja con Studio

Ver README, sección de sincronización. Flujo: editar aquí, commit y push, luego en la PC `git fetch` + `node sync.js <sha> <archivos> --save` y probar con `scenario.js`. Studio tiene que estar abierto con el place y decir "MCP Ready".

## Pendiente, en orden

1. Probar con 2 jugadores (Test > Clients and Servers) y, cuando ella publique, las monedas guardadas.
2. Sonidos (ladrido, golpes, Mr. Bag): ella elige o sube los audios.
3. Localización ES/PT/FR/DE/ID/KO.
4. Mejoras, cosméticos y turno del día.
5. Revisar si el globo de diálogo del vecino se ve en pantalla real (en la captura del MCP no aparece).
