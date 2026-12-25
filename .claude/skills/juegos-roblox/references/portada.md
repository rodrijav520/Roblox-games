# Portadas, video e insignias

## Miniaturas e ícono

- Que salga **un monstruo o momento que existe en el juego**. Las primeras portadas mostraban una criatura inventada por la IA: atraen clics y se van en un minuto.
- Método: posar los modelos reales en Studio con luz puesta a mano, sacar la foto, y pasarla por un modelo de edición (`google/nano-banana-3/edit` en fal, unos US$0.07 a 2K). La foto manda en composición y personajes; la IA pone textura y luz. Decir en el prompt qué no cambiar.
- Una idea por imagen: personaje reconocible, amenaza y luz que los separa. Cara del monstruo grande y sin nada detrás que la ensucie.
- Mirarlas a 288x162 y el ícono a 150 y 64 px antes de aceptarlas. 1920x1080, menos de 3 MB, nada importante en las orillas.
- De 2 a 5 activas, para que Roblox pruebe cuál funciona.
- Consultar saldo y precio antes de generar. Generar una, mirarla, y después las demás.

### Subirlas sin navegador

Con `open_cloud_invoke` y la carpeta compartida: subir cada imagen (`POST /assets/v1/assets`, tipo `Image`, `assetPrivacy` `OpenUse`), esperar a que diga `Approved`, y `PATCH /assets/v1/assets/<PLACE>` con `updateMask=previews` (la lista completa, en orden y con texto alternativo) y otro con `updateMask=icon`. La portada de inicio va aparte, con `thumbnail-personalization-api`. Anotar los ids viejos antes de cambiar. Guía: `cloud/guides/experience-icons-and-thumbnails`.

## Video de la página

Se sube solo en Creator Hub, con la sesión del dueño (Configurations > Places > Videos). Gratis. **Subirlo como recurso de video por la API cuesta 2,000 Robux y no es lo mismo.** Studio no lo acepta: su ventana es solo para imágenes.

Reglas de Roblox: juego real, 16:9, sin texto encima, sin interfaz, sin animación ajena al juego. Retoque leve de color, sí. Tres subidas al mes, y un rechazo gasta una.

Receta (`tools/video/` del primer juego):

1. **Filmar en cámara lenta dentro del juego** y acelerar después. Studio graba a unos 11 cuadros por segundo; a un cuarto de velocidad y acelerado x4 se ve fluido.
2. Cada toma es una función del tiempo: posición de cámara, personaje y monstruo. Repetible, y corregir es cambiar un número.
3. Cinco o seis tomas de 2 a 4 s: lugar, algo está mal, cada monstruo a su manera, persecución, golpe y negro. Unos 20 s.
4. El monstruo es el protagonista: que nadie lo tape, cara en el tercio de arriba, que se acerque a cámara.
5. Rótulos en inglés (`Language`), sin globos de chat ni contornos de ayuda.
6. Sonido con los audios propios del juego, colocados sobre la acción.
7. Hoja de fotos de cada toma antes de montar, y del video montado.

## Insignias, métricas y ficha

- Insignias desde el principio: primera victoria, primer hallazgo, un secreto. Crear una exige permiso y la carpeta compartida.
- Embudo de la primera sesión y economía antes de abrir al público: cambiar los pasos después mezcla los datos.
- Clasificación, términos, pagos y publicar: siempre una persona.
