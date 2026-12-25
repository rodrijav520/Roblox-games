# Studio, pruebas y publicar

## Abrir y sincronizar

- Abrir un place (PowerShell): `Start-Process "roblox-studio:1+launchmode:edit+task:EditPlace+placeId:<PLACE>+universeId:<UNIVERSO>"`. Tarda de 60 a 75 s. El id de Studio cambia en cada apertura: pedirlo con `list_roblox_studios`.
- `sync.js` lee del commit, no de la carpeta. Orden fijo: commit, push y `node tools/studio-bridge/sync.js $(git rev-parse HEAD) src/shared/X.lua`. Con `all` van todos los scripts y se rehace el mapa.
- El código nuevo entra al volver a dar Play. `KEEP=1` en `jugar.js` sigue con el viejo.
- El repo manda en scripts y en el generador del mapa; el place manda en los modelos. Lo que se mueva a mano en el mapa generado se pierde.
- Quien entra a Play mientras un generador de Studio trabaja, lo rompe.

## Probar

- `DebugGame:Invoke(...)` (solo en Studio) para saltar de noche, provocar cada monstruo, cada susto y cada tarea. Hacerlo desde la primera semana: sin esto cada prueba cuesta minutos.
- **Hoja de fotos** con `jugar.js`: 5 a 18 fotos seguidas. Una foto sola no muestra un tirón ni un pie bajo el piso.
- Fotos a la altura y con la luz del jugador. Una vista aérea engaña.
- Dejar pasar el tiempo real antes de un susto: probarlo a los 5 s de arrancar enseña texturas a medio cargar que el jugador nunca verá.
- **Prueba dura de una animación:** mover el esqueleto con entradas al azar (velocidad, giros, frenazos, congelarse) a 60 y a 30 cuadros y contar NaN, saltos entre cuadros y cuánto se corre el pie apoyado. Encuentra lo que el ojo no ve.
- Minimizado, Studio saca capturas grises.
- Guardar cada hoja con otro nombre: al releer el mismo archivo puede salir la versión vieja.
- Clics de prueba: `user_mouse_input` usa el mismo origen que `AbsolutePosition`, debajo de la barra de Roblox. Un botón en esa barra tiene Y negativa. No usar el pixel de la captura.
- Probar un botón o una tecla con la entrada real, no llamando a su función.

## Celular

- `celular.luau`, jugar con `pasos-ejemplo.json` y `celular-fin.luau` al terminar. Meta: 60 fps y menos de 550 MB en `GraphicsTexture`.
- Interfaz a 800x360 y en ventana mediana: cuando PC y celular están bien, la que se rompe es la de en medio.
- No sustituye a un celular real ni a 2 jugadores. Decirlo así en el informe.

## Mando, idiomas y accesibilidad

- **Mando:** todo botón se alcanza con la cruceta y se ve cuál está elegido; al abrir una ventana, el foco entra en ella, y al cerrarla vuelve al juego (`UI/Common.lua` del primer juego). Los avisos muestran la tecla de lo que se está usando (`PreferredInput`). Probarlo con el emulador de mando de Studio; el temblor, solo con uno real.
- **Idiomas:** un texto nuevo va al módulo de traducción en el mismo commit. Revisar que quepa: el español ocupa cerca de un 25 % más.
- **Accesibilidad:** respetar `GuiService.ReducedMotionEnabled` y `PreferredTransparency`; nada importante dicho solo con color o solo con sonido; letra que crezca con `PreferredTextSize`; destellos cortos y pocos.

## Publicar

1. Sincronizar `all` y correr `antes-de-publicar.luau`. Quitar los `Import_*` ya armados: se publicarían y cada celular pagaría esa memoria.
2. Prueba corta y consola sin errores nuestros.
3. `save_place` (herramienta del MCP). Anotar la versión: es el respaldo.
4. Con Studio al frente, Alt+P (`powershell -ExecutionPolicy Bypass -File tools/studio-bridge/ui.ps1 keys -Keys "%p"`; deja la captura en `tools/studio-bridge/out/screen.png`). **Con un solo Studio abierto:** el atajo le llega a la primera ventana que encuentre). Sale "Publicado". Si sale "recurso tiene problemas", abrir "Ver problemas" antes de 3 s, buscar ese id en el place, quitarlo y publicar otra vez.
5. Confirmar con `open_cloud_invoke` (GET, `/assets/v1/assets/<PLACE>/versions?maxPageSize=5`, permiso `asset:read`): la última con `"published": true` y `Approved`.
6. Los servidores que ya estaban abiertos siguen en la versión vieja hasta vaciarse.

Pases, productos, íconos y miniaturas: `docs/MONETIZATION.md` del primer juego.
Subir archivos necesita que el dueño comparta la carpeta en Studio: Asistente, Permisos de MCP, Acceso a archivos locales.
