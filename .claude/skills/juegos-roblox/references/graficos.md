# Modelos, texturas y luz

## Receta que funcionó

Modelar por código en Blender sin ventana (`blender -b -P script.py`): criaturas con campos de distancia (SDF), objetos y escenario con bmesh. Gratis, repetible, y corregir es cambiar un número y volver a hornear.

1. Referencias y silueta. Si no se reconoce en negro sólido, no sirve.
2. SDF a malla, reducir polígonos, una pieza por hueso con la articulación en (0,0,0).
3. Hornear, revisar, dejar un solo mapa, subir y armar. Desde la raíz del repo:

```bash
PATH="$PATH:/c/Program Files/Blender Foundation/Blender 5.3"   # no viene en el PATH
blender -b -P tools/monsters/monsters.py -- Pete          # con Studio cerrado; deja docs/modelos/Pete.glb y .json
python tools/monsters/volumen.py docs/modelos/Pete.glb    # caras hacia adentro; lo que diga "abiertas" se mira a ojo
python tools/monsters/unmapa.py Pete                      # mete el relieve dentro del color y quita los otros mapas
python tools/monsters/achicar.py Pete                     # 2048 solo la cara, 1024 lo demás
node tools/studio-bridge/subir.js Pete=docs/modelos/Pete.glb   # con Studio abierto; espera la moderación
node tools/monsters/armar.js Pete                         # a Assets.Creatures; si falta una pieza, no toca la anterior
```

4. Anotar el id en `docs/ASSETS.md`, guardar el place y verlo en el juego, con su luz, en PC y en celular simulado. Un GLB de un solo mapa llega como `TextureID`; si trae `SurfaceAppearance`, faltó `unmapa.py`.

Objetos sueltos realistas: `generate_mesh` de una pieza y luego `generate_texture` alta, de uno en uno.

## Reglas

- Las mallas importadas llegan giradas media vuelta, e insertar por id las orienta según la cámara: enderezar antes de colocar.
- Color base de la pieza = promedio de su textura. Mientras carga, no se nota.
- Roblox limita por hora las texturas PBR y por mes los audios: juntar en pocas subidas.
- Iconos y fotos: láminas de 1024, no decenas de imágenes.
- Un modelo de catálogo puede pesar más que uno propio, traer marcas reales, scripts o imágenes con infracción. Revisar y anotar su id. Borrar los que se dejan de usar.
- `ProceduralModel` sin sus scripts sale como caja roja "OOF!".
- Dos caras en el mismo plano parpadean: separarlas centésimas.
- `Glass` tapa los `SurfaceGui` que tiene detrás.
- Un `Humanoid` pinta cada extremidad de un color si no hay `SurfaceAppearance`, y reactiva colisiones: usar grupos de colisión.
- En un estante se lee la silueta y la etiqueta. El detalle, solo donde el jugador se acerca.

## Luz

- **Oscuridad con reglas, no pantalla negra.** Lo que funcionó en el primer juego (`Config.Dark`): las lámparas se apagan según lo lejos que estén de cada jugador; cada quien lleva un halo tenue; el refugio queda encendido al fondo. Se ve lo que está a unos pasos y el resto se adivina.
- **Un monstruo oscuro en un cuarto oscuro no existe.** De lejos, ojos y boca que brillan; al acercarse, una luz de contorno puesta siempre detrás de él según la cámara (`CreatureLight.lua`). Poca: si inunda el pasillo se pierde el efecto.
- Pieza invisible que choca: los rayos le pegan aunque tenga `CanQuery = false`. Hacerla mínima y excluirla en cada rayo.
- La niebla casi negra oculta el fondo; la gris lo lava.
- En celular, un poco más de luz ambiente: la pantalla es chica y se juega de día.
- Las sombras de una luz no existen en calidad baja. Ningún susto puede depender de ellas.
- La luz contada como historia rinde más que otro efecto: neón que falla y deja otra palabra, faros que pasan por las rendijas.
