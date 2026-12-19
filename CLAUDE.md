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

Fase 1 (prototipo): 1 noche, 4 vecinos, Copycats con un detalle cambiado, 5 anomalías, cortina, susto de Mr. Bag, monedas. Compila con Rojo 7.4.4 y pasa luau-analyze, pero NUNCA se ha corrido en Studio real.

## Pendiente, en orden

1. Sincronizar con Studio: MCP oficial de Roblox Studio (github.com/Roblox/studio-rust-mcp-server) para correr Luau y leer Output/árbol, y Rojo (`rojo serve` + plugin) para los scripts. Correr `map/BuildMap.lua` una vez para el mapa.
2. Probar el prototipo en Studio (Test > Clients and Servers, 2 jugadores), leer Output y corregir.
3. Fase 2, cuando ella confirme que corre: 5 noches, 12 vecinos, unas 25 anomalías, persecución de Mr. Bag, linterna, modo espectador, monedas guardadas (DataStore), notas de Doña Licha.
4. Localización ES/PT/FR/DE/ID/KO.

Cada cambio en el código debe quedar reflejado en Studio al momento (Rojo conectado).
