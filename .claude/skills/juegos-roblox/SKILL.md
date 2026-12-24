---
name: juegos-roblox
description: Use when starting, continuing, testing or publishing any Roblox game, or when working in Roblox Studio through its MCP - modelos 3D y texturas (piezas blancas, malla al reves), monstruos y personajes que se ven tiesos, voces o sonidos (voz robotica, audio mudo o rechazado), memoria o fps en celular, Studio trabado, sincronizar scripts, publicar.
---

# Juegos de Roblox

Sale de *Don't Trust the Neighbors* (13 rondas). Regla central: **nada está hecho hasta verlo correr**. Casi todos los errores caros vinieron de suponer: que el código llegó a Studio, que la textura cargó, que la causa era la primera que parecía.

## Orden de trabajo

1. `git pull`, leer `docs/ESTADO.md` y decir en qué quedó. Un juego nuevo copia esa estructura: `CLAUDE.md` con reglas, `docs/ESTADO.md` con lo que pasa hoy, `docs/ASSETS.md` con cada modelo y su id, `tools/` con lo que genera modelos y audio.
2. `list_roblox_skills` y `get_best_practices` antes de usar una API: lo que uno recuerda suele estar viejo.
3. Referencias primero para todo lo visual o animado (3 a 5, reales). Tomar principios, no copiar personajes.
4. Datos en `Config`, servidor manda, texto nuevo en `Locale`.
5. Editar, compilar, commit, push, sincronizar, jugar, mirar la foto. En ese orden y comprobando cada paso.
6. Revisor independiente sobre el diff antes de cerrar.
7. `ESTADO.md`, commit, push, guardar en Studio. Publicar solo si lo piden.

## Qué leer según la tarea

| Tarea | Archivo |
|---|---|
| Studio, pruebas, celular simulado, publicar | [references/studio.md](references/studio.md) |
| Modelos, texturas, luz, memoria | [references/graficos.md](references/graficos.md) |
| Monstruos, personajes, animación, sustos, cámara, cinemáticas | [references/movimiento.md](references/movimiento.md) |
| Voces, efectos, música | [references/audio.md](references/audio.md) |
| Agentes, límites de la PC, cómo informar al dueño | [references/trabajo.md](references/trabajo.md) |

## Síntoma, causa y cura

| Se ve | Causa real | Cura |
|---|---|---|
| Pieza blanca a ratos | `SurfaceAppearance` con tres mapas: Roblox arma un paquete y a veces no llega | Un solo mapa en `TextureID`, con el relieve pintado en el color |
| La cara flota o se ve hueca | Malla con las caras hacia adentro | Volumen con signo positivo antes de exportar |
| Primeros segundos sin cara | Bajar la textura no es dibujarla: tarda la primera vez que sale en pantalla | Dejarla en un `ImageLabel` de 1 px con transparencia 0.97 (solo PC: cuesta memoria) |
| El cambio "no hace nada" | El código nuevo no llegó a Studio, o el commit no corrió | Ver el hash y la línea "Sincronizado" antes de probar |
| Voz muda sin error | Se busca por texto exacto y alguien cambió una palabra | Buscar por id |
| Audio rechazado | Una frase que se malinterpreta en una plataforma con niños | Cambiarla; repartir las voces en varios audios |
| Animación tiesa | Todo se mueve a la vez y con la misma curva | Retraso entre cabeza, pecho y brazos; peso al pisar |
| Brazo o codo que da un salto | El plano de flexión se voltea de un cuadro a otro | Limitar el giro por paso (±0.35 rad) |
| Celular se comporta como PC | `PreferredInput` dice teclado durante el arranque | Escuchar el cambio, no solo preguntar una vez |
| Algo visual falla en silencio | `pcall` que se traga el error | `warn` en cada `pcall` |
| Al publicar: "1 recurso tiene problemas" | Modelo de catálogo con infracción, aunque no se use | Abrir "Ver problemas" en los primeros 3 s, buscar el id y quitarlo |

## Herramientas

En `scripts/`. Necesitan Node, Studio abierto y su MCP activo.

| Comando | Para qué |
|---|---|
| `node scripts/luau.js x.luau` | Correr Luau en Studio |
| `node scripts/compilar.js a.lua` | Compilar sin ejecutar |
| `node scripts/jugar.js pasos.json hoja.jpg 5` | Jugar solo y sacar una hoja de fotos |
| `node scripts/luau.js scripts/antes-de-publicar.luau` | Restos, scripts sueltos y texturas riesgosas |

En el repo del primer juego, `tools/`: `studio-bridge/sync.js` (del commit a Studio), `subir.js` (glb y ogg a Roblox), `monsters/`, `yard/` y `props/` (modelos en Blender por código), `voice/` y `sound/`. **Copiarlas al juego nuevo** y cambiar `PLACE_ID` en `sync.js` y el creador en `subir.js`.

## Límites que no se cruzan

- Una sola cosa pesada a la vez: Studio, Blender o el modelo de voz.
- Repo público: sin claves, datos personales ni nada sacado de memorias.
- Publicar, precios y productos: solo si el dueño lo pide. Términos, identidad y pagos: siempre una persona.
- El cuestionario de clasificación se contesta con lo más fuerte que se ve en el juego.
- No agrandar ni rediseñar lo que nadie pidió.

## Mantener esta guía

Al cerrar cada ronda, agregar aquí lo que costó más de 15 minutos: síntoma, causa y cura, en una fila. Corregir lo que ya no sea cierto.
