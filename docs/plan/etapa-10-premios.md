# Etapa 10. Premios

[9. Cueva](etapa-9-cueva.md) · [Plan](README.md) · Siguiente: [11. Internet](etapa-11-internet.md)

**Objetivo:** un motivo para volver, sin que nadie juegue con ventaja.

**Dónde:** un vestuario en la pantalla de personajes, y lo ganado a la vista de todos en el valle.

## Cómo funciona

- Se desbloquean **capas, colores, gestos y títulos**. Nada cambia cómo corres, saltas o empujas.
- Se ganan con retos concretos, no acumulando horas. Sin dinero, sin azar y sin premios que caduquen.
- Lo que falta se ve en el vestuario con lo que hay que hacer. Unos pocos son secretos y salen como "???".
- Todo lo que hoy se puede elegir al crear un personaje sigue siendo libre.

### Los primeros 20

Las marcas se ajustan con lo que se vea jugando.

| Reto | Premio |
|---|---|
| Descubrir 3 portales / todos | Título "Caminante" / capa del valle |
| Terminar el circuito del valle / el grande | Color / título "Liebre" |
| Ganar una carrera / ganarla con bots difíciles | Color / capa dorada |
| Ganar una arena / llegar a la oleada 5 / a la 8 | Color / gesto / título "Inamovible" |
| Capturar una bandera / ganar sin que capturen la tuya | Color / capa roja y azul |
| Meter el gallo en tu corral / robar 3 en una partida | Gesto de gallina / título "Zorro" |
| Capturar las tres zonas a la vez | Capa blanca |
| Terminar una Copa / ganarla | Título "Aspirante" / capa violeta |
| Terminar la cueva / hacerlo solo | Color / capa de telaraña |
| Uno secreto | Título "Pez" (cruzar el lago entero sin asomar la cabeza) |

## Decisiones

| Decisión | Por qué |
|---|---|
| Los premios son de la cuenta, no de cada personaje | Cambiar de clase no debe hacerte empezar de cero |
| Lo ganado offline no vale online, ni al revés | El archivo de tu equipo se puede editar |
| Los premios los da el servidor al acabar la partida | El cliente podría mentir |
| Las capas nuevas son colores y dibujos sobre el modelo actual | No hacen falta modelos ni licencias nuevas |

## Pasos

### 10.1 Guardar por cuenta

Hoy el archivo guarda, por cada cuenta, solo una lista de personajes.

- [ ] `CharacterStore` guarda también los premios y los contadores de la cuenta
- [ ] Un archivo antiguo se abre sin perder nada, y se guarda una copia antes de convertirlo
- [ ] Prueba con archivos de las versiones anteriores, también uno dañado

### 10.2 Tabla y concesión

- [ ] `src/Shared/Awards.gd`: una tabla con id, tipo, reto y aspecto. El id no se cambia nunca
- [ ] Los modos cuentan lo que ha pasado ("robó una gallina") y un solo sitio decide si eso da un premio
- [ ] Se concede una sola vez y se guarda en el momento
- [ ] Al entrar por primera vez, se dan los que ya merezcan los récords guardados

### 10.3 Que se vea

- [ ] Capa con material propio. Hoy `CharacterVisual` pone el mismo a todo el personaje, y la capa es solo sí o no
- [ ] Título bajo el nombre, sin tapar el aro de equipo
- [ ] En partidas por equipos, el color del equipo se distingue siempre, lleves lo que lleves
- [ ] Gestos nuevos según la [receta](../guia/6-recetas.md#añadir-un-gesto). La rueda tiene 8: eliges cuáles llevas

### 10.4 El vestuario

- [ ] Cambiar el aspecto de un personaje ya creado; hoy solo se elige al crearlo. Nombre y clase no cambian
- [ ] Lo bloqueado se ve, se prueba en el muñeco y dice cómo se gana
- [ ] El servidor rechaza lo que no sea tuyo, también un gesto pedido por un cliente manipulado
- [ ] Aviso de premio al terminar la partida, nunca en mitad de ella

### 10.5 Prueba automática

- [ ] Un bot gana un premio, sale, vuelve y lo conserva
- [ ] Un cliente que pide un color, una capa y un gesto que no tiene no los consigue
- [ ] Cumplir el mismo reto dos veces da un solo premio

## Lista cuando

- [ ] En la primera hora se consiguen dos o tres *(tú)*
- [ ] Añadir un premio que use algo existente es una línea en `Awards.gd`, con su receta en la guía
- [ ] Ninguno da ventaja ni esconde mejor a nadie
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
