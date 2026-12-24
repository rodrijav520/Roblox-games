# Modelos, texturas y luz

## Receta que funcionó

Modelar por código en Blender sin ventana (`blender -b -P script.py`): criaturas con campos de distancia (SDF), objetos y escenario con bmesh. Gratis, repetible, y corregir es cambiar un número y volver a hornear.

1. Referencias y silueta. Si no se reconoce en negro sólido, no sirve.
2. SDF a malla, reducir polígonos, una pieza por hueso con la articulación en (0,0,0).
3. **Comprobar volumen con signo positivo** en cada pieza.
4. Hornear color, relieve y brillo.
5. `unmapa.py`: meter el relieve dentro del color y quedarse con un mapa. `achicar.py`: 2048 solo para caras y piso, 1024 lo demás.
6. `subir.js Nombre=ruta.glb`, esperar la moderación, armar con `armar.luau`, borrar el `Import_*`.
7. Verlo en el juego, con su luz, en PC y en celular simulado.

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

- Terror no es oscuridad: en celular una pantalla negra es solo una pantalla negra. Puntos de luz con color y siluetas a contraluz.
- Las sombras de una luz no existen en calidad baja. Ningún susto puede depender de ellas.
- La luz contada como historia rinde más que otro efecto: neón que falla y deja otra palabra, faros que pasan por las rendijas.
