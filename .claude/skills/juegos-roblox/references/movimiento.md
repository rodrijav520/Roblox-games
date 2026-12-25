# Monstruos, animación, sustos y cámara

## Qué hace que un monstruo se sienta vivo

- **Nada llega junto.** La cabeza decide, el pecho la sigue tarde, los brazos son péndulos que se pasan al frenar. Resortes, no curvas fijas.
- **Peso.** El cuerpo se hunde al pisar y los pies se plantan: cada pata queda fija en el piso y da el paso cuando el cuerpo se aleja.
- **Cada uno con su ritmo.** Uno cojea y al perseguir galopa a cuatro patas; otro avanza a tirones de cabeza; otra se columpia entre sus patas y arranca de golpe. Si se intercambian las animaciones y nadie lo nota, falta carácter.
- **Gestos raros y escasos:** olfatear, tronarse el cuello, girar la cabeza de más, tropezar. De vez en cuando, nunca en bucle.
- **Quieto da más miedo.** Pausas, mirar al jugador, y después moverse.
- **Fácil de leer:** la silueta y el sonido dicen cuál es antes de verlo.

Fuentes: [Alien Isolation](https://blog.playstation.com/archive/2014/10/07/creative-assembly-brought-iconic-monster-life-alien-isolation/), [visita al estudio](https://www.avpgalaxy.net/website/articles/creative-assembly-studio-visit-interview/), [guía de animación de terror](https://mocaponline.com/blogs/mocap-news/horror-game-animation-guide), [los 12 principios en juegos](https://www.gamedeveloper.com/production/the-12-principles-of-animation-in-video-games).

## Cómo está hecho (`src/shared/CreatureRig.lua`)

Se calcula en cada cliente, sin animaciones grabadas: 0.05 ms por criatura y cuadro. El servidor solo manda posición y estado. Reutilizable: medidas en `SPECS`, gestos en `GESTURES`.

Un personaje nuevo se toca en cinco sitios: `monsters.py` (forma), `unmapa.py` (textura), `armar.luau` (color base), y `SPECS` y `GESTURES` en `CreatureRig.lua`.

- Los atributos llegan a unos 20 por segundo: suavizar en el cliente.
- Las piezas unidas se mueven por sus motores, no una por una.
- Limitar el paso de tiempo y el giro por paso. Sin eso, un tirón de red se vuelve un codo volteado.
- Congelarse detiene también el reloj interno. Al destrabarse, olvidar las posiciones viejas.
- Los avatares nuevos no traen `Motor6D` sino `AnimationConstraint`: el servidor publica el giro en atributos y cada cliente lo aplica en `Transform` (`AvatarRig.lua`, `MonsterClient`). Mover `C0` no hace nada.

## Sustos

- Un monstruo **nunca aparece ni se borra a la vista**: entra y sale por algún lado, animado.
- Escalera: primero cosas que se mueven solas, luego alguien a lo lejos, luego de cerca. Lo mejor es lo que el jugador descubre (un brazo de más en el árbol).
- Inesperado, pero no absurdo: usar lo que ya está en la escena.
- Variar y dar descanso. El mismo susto dos veces deja de serlo.
- El cuerpo que se asoma va lo bastante atrás para no atravesar la pared, y lo bastante abajo para que no se vea antes de tiempo desde la cámara alta.
- Público general: sin sangre, sin nada que suene a pedirle algo indebido a un niño.

## Cámara, interfaz y cinemáticas

- Guardia de cámara desde el principio: si va a meterse en un estante, se acerca.
- Un mensaje a la vez. Nada tapa el centro ni el joystick. Lo que se abre por error (una nota en el mostrador) se muda de lugar.
- Toda cinemática se salta: botón visible, tecla y doble toque en celular. En grupo, la partida espera a que todos terminen.
- La duración de cada plano sale de la duración de su voz.
- Revisar cada plano en foto: postes y muebles se atraviesan.
