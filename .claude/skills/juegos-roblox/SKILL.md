---
name: juegos-roblox
description: Use when starting, planning, designing, continuing, testing or publishing any Roblox game (guion, mecanicas, personajes, miniaturas, video), or when working in Roblox Studio through its MCP - modelos 3D y texturas (piezas blancas, malla al reves), monstruos y personajes que se ven tiesos, voces o sonidos (voz robotica, audio mudo o rechazado), memoria o fps en celular, Studio trabado, sincronizar scripts, publicar.
---

# Juegos de Roblox

Sale de *Don't Trust the Neighbors* (15 rondas). Regla central: **nada está hecho hasta verlo correr**. Casi todos los errores caros vinieron de suponer: que el código llegó a Studio, que la textura cargó, que la causa era la primera que parecía.

Sirve para cualquier género. Está más probada en terror, supervivencia, persecución y búsqueda; en otro género valen las fases y las herramientas, no las recetas de susto.

## Las fases

Un juego se hace por fases, y cada fase en varias vueltas. No se lanzan veinte agentes a construirlo todo a la vez: chocan entre ellos y nadie ve el conjunto. Una fase no empieza hasta que la anterior dejó lo que dice la tabla.

| Fase | Qué se hace | Qué deja | Leer |
|---|---|---|---|
| Antes de todo | Carpeta, git y repo en GitHub, con `docs/` adentro | Dónde guardar lo que sigue | [juego-nuevo.md](references/juego-nuevo.md), punto 2 |
| 0 Documentación | Leer la guía oficial completa por temas, con agentes | `docs/PLAN.md`: requisitos | [documentacion.md](references/documentacion.md) |
| 1 Guion | Idea, ciclo, personajes, mecánicas, mapa, emoción por minuto | `docs/GUION.md` **aprobado por el dueño** | [guion.md](references/guion.md) |
| 2 Plan | Partir el guion en entregas jugables, con riesgos y presupuesto de memoria | `docs/PLAN.md`, sección "Entregas", cada una con su prueba | abajo |
| 3 Cimientos | Place, sincronización, atajos de prueba, fotos, celular simulado | Un cuarto gris donde se camina y se prueba | [juego-nuevo.md](references/juego-nuevo.md) |
| 4 Ciclo jugable | La acción principal con piezas feas, de principio a fin | Alguien lo juega 5 minutos y quiere repetir | [studio.md](references/studio.md) |
| 5 Arte y vida | Mapa, modelos, luz, personajes, animación, sonido | Hoja de fotos y persona que escuchó | [graficos.md](references/graficos.md), [movimiento.md](references/movimiento.md), [audio.md](references/audio.md) |
| 6 Experiencia | Primera sesión, interfaz, celular, mando, idiomas, accesibilidad | Probado a 800x360 y con mando | [movimiento.md](references/movimiento.md), [studio.md](references/studio.md) |
| 7 Negocio | Tienda, métricas, insignias, portadas, video | Todo probado sin gastar | [portada.md](references/portada.md) |
| 8 Salida | Optimizar, revisar, publicar, mirar los números | Versión publicada y respaldo anotado | [studio.md](references/studio.md) |

**Plan (fase 2).** Cada entrega dice: qué podrá hacer el jugador, qué archivos toca, cómo se prueba y qué queda fuera. La más riesgosa va primero. Si no cabe en una sesión, se parte.

**Orquestar.** La sesión principal decide, escribe el guion, toca Studio y mira las fotos. Los agentes leen, investigan, escriben módulos separados y revisan. Pocos, con archivos que no se cruzan, y uno a la vez en Studio o Blender. Detalle en [trabajo.md](references/trabajo.md).

**Con qué se hace el arte.** Roblox solo corre Luau en su propio motor. Blender sí sirve: se modela, se exporta en GLB y se importa como malla. three.js no corre dentro del juego: sirve solo para material de afuera, como una web de promoción. Las imágenes con IA (fal) van en miniaturas, ícono y texturas, nunca en el video de la página.

## Juego que ya existe

`git pull`, leer `docs/ESTADO.md`, decir en qué quedó y en qué fase está. Si falta algo de una fase anterior (no hay guion, nadie leyó la documentación), decirlo y proponer hacerlo.

En cada cambio: editar, compilar, commit, push, sincronizar, jugar, mirar la foto. En ese orden y comprobando cada paso. Datos en `Config`, el servidor manda, texto nuevo en `Locale`. Para lo visual, 3 a 5 referencias reales primero. Revisor independiente sobre el diff antes de cerrar.

## Síntoma, causa y cura

| Se ve | Causa real | Cura |
|---|---|---|
| Pieza blanca a ratos | `SurfaceAppearance` con tres mapas: Roblox arma un paquete y a veces no llega | Un solo mapa en `TextureID`, con el relieve pintado en el color |
| La cara flota o se ve hueca | Malla con las caras hacia adentro | Pasar el GLB por `tools/monsters/volumen.py` antes de subirlo |
| Primeros segundos sin cara | Bajar la textura no es dibujarla: tarda la primera vez que sale en pantalla | Dejarla en un `ImageLabel` de 1 px con transparencia 0.97. Solo en PC, porque cuesta memoria; en celular, que la cinemática inicial los muestre primero |
| El cambio "no hace nada" | El código nuevo no llegó a Studio, o el commit no corrió | Leer la línea `Sincronizado <sha>: <archivos>`: mismo sha que `git rev-parse HEAD` y tu archivo en la lista, sin el aviso de "cambios sin commit". Después, salir de Play y volver a entrar |
| Voz muda sin error | Se busca por texto exacto y alguien cambió una palabra | Buscar por id |
| Audio rechazado | Una frase que se malinterpreta en una plataforma con niños | Cambiarla; repartir las voces en varios audios |
| Animación tiesa | Todo se mueve a la vez y con la misma curva | Retraso entre cabeza, pecho y brazos; peso al pisar |
| Brazo o codo que da un salto | El plano de flexión se voltea de un cuadro a otro | Limitar el giro por paso (±0.35 rad) |
| Celular se comporta como PC | `PreferredInput` dice teclado durante el arranque | Escuchar el cambio, no solo preguntar una vez |
| Algo visual falla en silencio | `pcall` que se traga el error | `warn` en cada `pcall` |
| La música da risa en vez de miedo | Tiene melodía o acordes: suena a película | Capas de grabaciones CC0 (metal, golpes, gritos) sin melodía: `tools/sound/terror.py` |
| Un contador del monstruo nunca llega a cero | Un aparato del mapa también cuenta como ruido | Registrar qué lo reinicia, con la radio sonando, antes de tocar el código |
| Una figura aparece y se borra | Un script del cliente la pone por temporizador, no el servidor | Buscar también en `src/client`. Todo lo que se asoma entra y sale moviéndose |
| Fotos de prueba grises | La ventana de Studio está minimizada | `ui.ps1 focus` unos segundos después de lanzar `jugar.js` |
| Se ve por encima del techo | Repisa en el borde de los topes invisibles y cámara dentro de la losa | Tope que sobresale del mueble y límite de altura en la cámara |
| Mucho costo sin mucho en pantalla | Las sombras de piezas chicas dibujan más que la escena | Comparar `Stats.ShadowsDrawcallCount` con `SceneDrawcallCount`; `CastShadow = false` en lo chico y lo plano |
| Al publicar: "1 recurso tiene problemas" | Modelo de catálogo con infracción, aunque no se use | Abrir "Ver problemas" en los primeros 3 s, buscar el id y quitarlo |
| Todo se ve lavado o de un color raro | Una luz sin sombra de afuera atraviesa la pared, o un vidrio con polvo blanco que las lámparas iluminan | Apagar luces por grupos y comparar fotos. No subir ni bajar números antes de saber cuál es |
| Bajar las lámparas "no oscurece" | La vista comprime: la mitad de luz se nota poco. Mandan también `Ambient`, `OutdoorAmbient` y `EnvironmentDiffuseScale` | Barrido en una sola partida: brillo, niebla y ambiente, y elegir mirando |
| La tienda sale negra unos 10 s en una prueba | El motor tarda en calcular las luces de una zona a la que se llega de golpe | Esperar 8 s antes de la foto. El jugador lo pasa leyendo las reglas |
| Un personaje no gira la cabeza | Articulaciones nuevas (`AnimationConstraint`): no hay `Motor6D` que mover | Comprobar qué trae el modelo; mover la que exista en cada cliente |
| Memoria alta sin razón | Todo lo que está en `ReplicatedStorage` lo descarga cada jugador; texturas de 4096 en ropa | Modelos que solo usa el servidor, a `ServerStorage`; ropa a 1024 |
| El precio del botón no es el que cobran | Se consultó en el servidor, y varía por país | Consultarlo en el cliente al abrir la tienda |
| Un módulo cambiado desde `execute_luau` no surte efecto | Los comandos cargan su propia copia del módulo | Atajo dentro del juego (`DebugGame`), no `require` desde fuera |
| Cámara de una toma con tirones | Studio graba a unos 11 cuadros por segundo | Filmar a un cuarto de velocidad y acelerar |

## Herramientas

Los comandos de esta guía son de Git Bash y se corren desde la raíz del repo del juego. Necesitan Studio abierto con su MCP activo. Con más de un Studio abierto, `export ROBLOX_PLACE=<placeId>`.

```bash
K=~/.claude/skills/juegos-roblox/scripts
node $K/luau.js x.luau [Server|Client]         # correr Luau en Studio
node $K/compilar.js src/a.lua src/b.lua        # compilar sin ejecutar
node $K/jugar.js $K/pasos-ejemplo.json hoja.jpg 5   # jugar solo: fps, memoria, consola y hoja de fotos
node $K/luau.js $K/celular.luau                # simular celular; celular-fin.luau para volver
node $K/luau.js $K/antes-de-publicar.luau      # restos, scripts sueltos, texturas riesgosas
node $K/documentacion.js <carpeta>              # toda la documentación oficial en Markdown
```

Cada juego tiene además su carpeta `tools/` (nació en `the-hollow-man`): `studio-bridge/sync.js` (del commit a Studio), `studio-bridge/subir.js` (glb y ogg a Roblox), `monsters/`, `yard/` y `props/` (modelos en Blender por código), `voice/`, `sound/`, `insignias/` y `video/`.

## Límites que no se cruzan

- Una sola cosa pesada a la vez: Studio, Blender o el modelo de voz.
- Repo público: sin claves, datos personales ni nada sacado de memorias.
- Publicar, precios y productos: solo si el dueño lo pide con sus palabras en esa conversación. Un "sí" de una ronda pasada no vale para esta. Términos, identidad y pagos: siempre una persona.
- El cuestionario de clasificación se contesta con lo más fuerte que se ve en el juego.
- No agrandar ni rediseñar lo que nadie pidió.
- Créditos de IA: decir el costo antes, usar modelos baratos y no pasar de lo que el dueño autorizó.
- Nada de personajes, marcas ni voces de otros.

## Mantener esta guía

Al cerrar cada ronda, agregar aquí lo que costó más de 15 minutos: síntoma, causa y cura, en una fila. Corregir lo que ya no sea cierto.
