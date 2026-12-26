# Portales

[Plan](README.md) · Se construyen en la [etapa 2](etapa-2-rivales.md#25-portales-y-mapas-aparte)

Cada modo tiene su entrada, **escondida en un lugar del valle que le pega**. No hay un menú con todos los modos: hay que moverse, explorar y encontrarla.

## Dónde está cada uno

Las posiciones son aproximadas; el sitio exacto se decide en el editor.

| Portal | Lugar | X, Z | Cómo se llega | Color | Etapa |
|---|---|---|---|---|---|
| Circuito grande | Cima del mirador | -22, -52 | Subiendo la colina | Dorado | 2 |
| Arena del Lago | La isla | 46, 0 | Nadando, o por el circuito de la etapa 1 | Azul | 3 |
| Guerra de Banderas | Claro del bosque sur | 0, 62 | Cruzando el bosque | Rojo y azul | 5 |
| Gran Gallinero | Afueras de la aldea, junto a un corral | -58, 20 | A un paso de la aldea | Verde claro | 6 |
| Dominio | Ruinas en el bosque del noreste | 55, -58 | Rodeando el lago | Blanco | 7 |
| Copa del Valle | Junto a la capilla de la aldea | -42, -11 | Se ve al empezar, **cerrado** hasta completar los modos que la forman | Violeta | 8 |
| Asalto a la Cueva | Fondo de la cueva, en la sala de la laguna, tras el cofre | -46, -64 | Atravesando toda la cueva | Morado oscuro | 9 |

**Sitios libres para modos futuros:** el fondo del lago (solo buceando), el bosque del oeste y el extremo este. Un portal solo aparece cuando su modo existe; mientras tanto puede verse el arco en ruinas, apagado.

## Cómo se ven

Inspirados en las entradas de mazmorra de WoW, con diseño propio:

- **Arco de piedra** del tamaño de una puerta grande, distinto según el lugar: madera en el corral, roca en la cueva.
- **Membrana** que llena el arco: un remolino translúcido que gira despacio, con el borde brillante y ondas como de agua.
- **Luz** de su color sobre el suelo, motas que flotan hacia dentro y un zumbido grave que crece al acercarte.
- **Al acercarte**, el remolino se acelera y aparece el nombre del modo y cuánta gente espera.
- **Al cruzarlo**, la membrana ondula, la pantalla se funde en el color del portal, sale la [pantalla de carga](#pantalla-de-carga) y apareces al otro lado saliendo de un arco igual.

## Cómo se usan

1. Cruzas la membrana y se abre el panel del modo: jugar solo con bots, o buscar partida.
2. Solo, entras en el momento. Con más gente, **quedas apuntado y puedes seguir paseando**; al estar lista, un aviso te deja entrar desde donde estés.
3. La revancha se pide desde el resultado, sin volver a cruzar el valle.
4. Al salir, apareces **delante del portal** por el que entraste.

## Pantalla de carga

Al entrar, una ilustración a pantalla completa enseña qué vas a hacer allí, como en las mazmorras de WoW. Tapa además la carga del mapa.

| Parte | Contenido |
|---|---|
| Imagen | Una escena del modo en plena acción, con los personajes del juego |
| Título | Nombre del lugar, con la letra del juego (Cinzel) |
| Objetivo | Una frase: "Lleva la bandera rival a tu base. Gana quien capture 3" |
| Consejo | Uno al azar del modo: "Bajo el agua casi nadie mira" |
| Barra | Carga real del mapa y, con más gente, quién falta por cargar |

| Modo | Qué se ve en la imagen |
|---|---|
| Circuito grande | Un grupo saltando entre plataformas; un mazo lanza a uno por los aires |
| Arena del Lago | El Bárbaro empuja al Caballero fuera de una plataforma que se rompe |
| Guerra de Banderas | La Pícara huye por el puente con la bandera, con rivales detrás y otro buceando debajo |
| Gran Gallinero | El Explorador corre con una gallina en brazos y el gallo lo persigue |
| Dominio | Dos equipos frente a frente en unas ruinas, con una bandera a medio subir |
| Copa del Valle | Los cinco personajes ante un trofeo |
| Asalto a la Cueva | Antorchas, cuatro siluetas y los ojos de la araña grande al fondo |

- **De dónde salen:** se componen dentro de Godot, con los modelos, mapas y luces del juego, y se guardan como imagen. Así tienen el mismo estilo y no hacen falta licencias nuevas. Si más adelante hay un ilustrador, se cambia el archivo y nada más.
- **Cuánto dura:** lo que tarde la carga, con un mínimo de 3 segundos para poder leerla. Después de ver un modo la primera vez, si ya ha cargado, se salta con Cruz o Espacio.
- **Al volver al valle**, una imagen propia del valle, sin tiempo mínimo.

## Para que se encuentren sin dar la respuesta

- Postes de madera en los cruces, con el dibujo del modo y sin distancia.
- El brillo se ve entre los árboles, y el sonido guía de cerca.
- La primera vez que encuentras uno: aviso de "Portal descubierto" y queda anotado en tu personaje.
- En el menú, lista de portales descubiertos; los demás salen como "???".

## Añadir otro después

Un portal es una escena que se arrastra a `Mundo.tscn` y se rellena con sus datos: modo, nombre, color, y la imagen, el objetivo y los consejos de la pantalla de carga. Un modo nuevo no debe exigir tocar el código de los portales. Si lo exige, se corrige en la etapa 2.
