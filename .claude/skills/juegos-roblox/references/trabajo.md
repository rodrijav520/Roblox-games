# Forma de trabajar

## Lo que más tiempo ahorró

- Generar por código (mapa, modelos, voces, iconos): el arreglo número 20 cuesta lo mismo que el primero.
- Atajos de depuración y hojas de fotos: probar pasó de minutos a segundos.
- Guardar en `tools/` cada script que se use dos veces. Los que se quedaron en la carpeta temporal hubo que rehacerlos.
- Commit chico y push después de cada cambio que funciona. Un apagón o un congelamiento no cuestan nada.
- Escribir en `ESTADO.md` qué gustó y qué no, con las palabras del dueño.

## Lo que más tiempo costó

- **Mandar en paralelo pasos que dependen uno del otro.** Si el commit falla, la prueba corre con el código viejo y engaña. En paralelo, solo lo independiente.
- **Quedarse con la primera causa.** Las piezas blancas se achacaron a la tarjeta de video; era el formato de textura. Antes de arreglar, provocar el fallo y cambiar una sola cosa.
- Comandos largos con edición, commit, sincronización y prueba juntos: si uno se rechaza, no corre nada. Mejor cortos.
- Pulir números que nadie nota. Parar cuando ya se ve bien en el juego.
- Horas sin informar. Decir en qué fase va, qué falta y cuánto, sin que lo pregunten.

## Límites de la PC (7.4 GB de memoria, 4 GB de video)

- Studio, Blender y el modelo de voz, de uno en uno. Juntos la congelaron y hubo que reiniciarla.
- Con texturas de 2048 en todos los mapas, Studio se cae por memoria de video ("Device removed"). Lo guardado en Team Create no se pierde.
- Lo que pase de dos minutos, en segundo plano. No abre servidor y 2 clientes a la vez: el modo de varios jugadores se prueba con personas.
- Windows bloquea ejecutables sin firma: buscar versión en Python o Node antes de compilar.
- Cerrar solo los programas que uno abrió. Si Studio lo abrió el dueño y hace falta la memoria, guardar y pedirle que lo cierre.

## Agentes

- Sirven para barrer mucho código, investigar referencias y revisar. Modelo económico (Sonnet) para eso; decisiones y arte, en la sesión principal.
- Dar el rango exacto de commits, qué cambió y qué intentar romper. Pedir archivo, línea y caso que falla.
- **Un revisor siempre encontró algo real.** Aun así, comprobar cada hallazgo en el código antes de aplicarlo.
- Nunca dos agentes sobre los mismos archivos, ni agentes que abran Studio o Blender.

## Con el dueño

- Auditoría antes de cambios grandes; en lo visual, enseñar fotos.
- Decir sin adornos lo que no se probó: audio sin oír, varios jugadores, celular real.
- Las ideas que da son la intención, no la receta: buscar buenas prácticas y proponer algo mejor.
- Preguntar solo lo que nada más él puede decidir.
