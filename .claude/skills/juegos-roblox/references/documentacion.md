# Fase 0: leer la documentación

Lo que un modelo recuerda de Roblox está viejo. En el primer juego se leyó completa hasta la ronda 15, y salieron fallas que llevaban varias rondas: precios que no coincidían, cabezas de personajes que no se movían, 3000 objetos descargados sin uso.

```bash
node ~/.claude/skills/juegos-roblox/scripts/documentacion.js "$(cygpath -m <carpeta temporal>)/docs"   # unas 1050 páginas, un minuto
```

De esas importan unas 500, las de la tabla; el resto es educación, eventos y ayuda. Repartir por tema entre 4 o 5 agentes económicos, cada uno con sus archivos. Pedir a cada uno: regla concreta, página de donde sale, qué hace hoy el juego (archivo y línea) y qué cambiar. Pedir también la lista de páginas que **no** leyó. Antes de aplicar, comprobar cada hallazgo en el código: varios serán falsos o ya estarán resueltos.

| Agente | Temas | Qué decide en el plan |
|---|---|---|
| Rendimiento y arte | `performance-optimization`, `environment`, `effects`, `parts`, `art`, `workspace` | Presupuesto de memoria, luz, texturas, streaming |
| Experiencia | `ui`, `input`, `onboarding`, `chat`, `players`, `tutorials` de interfaz | Celular, mando y teclado; primera sesión; accesibilidad |
| Sonido y movimiento | `sound`, `audio`, `animation`, `characters`, `avatar` | Mezcla por grupos, articulaciones, estados |
| Negocio | `production` (promoción, publicación, analítica, monetización), `matchmaking`, `safety` | Portadas, video, embudo, insignias, clasificación |
| Código | `scripting`, `cloud-services`, `luau`, `projects`, `physics` | Autoridad del servidor, guardado, límites |

En Studio, además: `list_roblox_skills` y `get_best_practices`. Página suelta: `https://create.roblox.com/docs/<ruta>.md`. Buscar: `/docs/api/search?q=...`.

El resultado va a `docs/PLAN.md` como requisitos, no como resumen de lectura. Volver a pasar esta revisión antes de publicar por primera vez y cada pocos meses.
