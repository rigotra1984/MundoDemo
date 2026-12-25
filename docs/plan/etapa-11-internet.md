# Etapa 11. Internet

[10. Premios](etapa-10-premios.md) · [Plan](README.md)

**Objetivo:** jugar con gente que no está en tu casa, sin exponer sus cuentas ni el servidor.

**Mientras se juegue en casa no hace falta nada de esto.** Para abrirlo, todo es obligatorio: no se publica la dirección hasta marcar los pasos 11.1 a 11.6.

## De dónde partimos

| Hoy | Problema fuera de casa |
|---|---|
| La cuenta es una clave guardada en cada equipo | Si se pierde, se pierden los personajes; no sirve en otro equipo |
| La clave viaja sin cifrar | Quien la vea entra en tu cuenta |
| Los personajes, en un JSON que se reescribe entero | Lento con muchas cuentas, y sin copias |
| Se valida cada mensaje, pero no cuántos llegan | Un solo cliente puede saturar el servidor |
| 64 conexiones como máximo (`Protocol.MAX_PEERS`) | Nadie ha medido si aguanta 64 |

Lo bueno ya hecho: el servidor decide todo, funciona sin pantalla y se prueba con 150 ms de latencia.

## Decisiones

| Decisión | Por qué |
|---|---|
| Sin contraseñas ni correo: código de cuenta | Menos datos que proteger, y se escribe con mando |
| Se empieza solo con invitación | Los fallos se descubren con pocos y conocidos |
| Sin chat | Evita moderarlo. Están los gestos y los avisos de equipo |
| Jugar offline y en casa sigue funcionando sin cuenta | No depender de un servidor para jugar |

**Por decidir** *(tú)*: dónde se aloja, cuánto puede costar al mes y quién lo vigila.

## Pasos

### 11.1 Primero, comprobar lo que puede fallar

Si algo de esto no sale, cambia el resto de la etapa.

- [ ] Una conexión ENet con DTLS entre dos PC
- [ ] Lo mismo **desde la PS4** *(tú)*. El port ya necesitó un parche para tener red, y el cifrado no se ha probado
- [ ] El alojamiento elegido admite UDP de entrada y tiene IPv4: el port de PS4 solo usa IPv4

### 11.2 Cifrado

- [ ] Servidor con certificado; el cliente comprueba que es el auténtico y, si no, no se conecta
- [ ] El certificado se puede renovar sin dejar fuera a las versiones ya instaladas
- [ ] La clave privada no está en el repositorio ni en el `.pkg`
- [ ] En internet no se admite conexión sin cifrar

### 11.3 Cuentas

- [ ] Al crear la cuenta se enseña una vez un **código de recuperación** largo. En el servidor solo queda su huella
- [ ] Para añadir otro equipo, uno ya conectado enseña un código de 8 letras que caduca a los 5 minutos y sirve una vez
- [ ] Los fallos se limitan por cuenta y por IP
- [ ] Ver y desconectar tus equipos, cambiar el código y borrar la cuenta con sus datos
- [ ] Las cuentas de casa se pueden seguir usando en casa
- [ ] Invitaciones: un código por persona, que se puede anular

### 11.4 Límites

- [ ] Mensajes por segundo y por jugador, con un tope para los inputs y otro para las peticiones. Quien se pasa mucho, fuera
- [ ] Conexiones por IP, y expulsión de quien no se identifica en 10 segundos
- [ ] Tamaño máximo de cada mensaje, mirado antes de leerlo
- [ ] Una cuenta, una sesión a la vez

### 11.5 Guardado

- [ ] Otra clase con las funciones de `CharacterStore`, sobre una base de datos. Godot no trae ninguna y el proyecto no admite GDExtension: lo normal es un proceso aparte en la misma máquina
- [ ] Guardar no para el juego: hoy se escribe en el mismo hilo que simula
- [ ] Copia diaria fuera de la máquina, y **una restauración probada de verdad**
- [ ] Paso de los personajes actuales a la base de datos

### 11.6 Servidor alojado

- [ ] Instalación repetible con un script, y usuario sin permisos de administrador
- [ ] Reinicio automático si se cae; al actualizar, aviso a los jugadores y guardado antes de cerrar
- [ ] Registros sin códigos ni claves, con límite de tamaño y de días
- [ ] Aviso si se cae, si falta disco o si un tick tarda más de 16 ms
- [ ] Con otra versión del juego, un mensaje que diga cómo actualizar

### 11.7 Convivencia

- [ ] Lista de nombres no permitidos, y poder cambiarle el nombre a alguien
- [ ] Expulsar y vetar una cuenta desde el servidor
- [ ] Denunciar y dejar de ver los gestos de alguien, con el mando

### 11.8 Pruebas

- [ ] 64 bots durante una hora, repartidos entre el valle y varias partidas: ningún tick por encima de 16 ms de forma sostenida y memoria estable
- [ ] Con 150 ms, variación y un 2 % de paquetes perdidos, se sigue jugando
- [ ] Un cliente que manda basura, mensajes enormes o miles por segundo no afecta a los demás
- [ ] Apagar el servidor de golpe no pierde más de un minuto de progreso
- [ ] Revisión de seguridad de todo lo que llega por `NetApi`

## Lista cuando

- [ ] Los pasos 11.1 a 11.8 están marcados
- [ ] Dos casas distintas juegan una Copa, una de ellas desde la PS4 *(tú)*
- [ ] Una semana con invitados sin perder ningún personaje, antes de abrirlo a más gente *(tú)*
- [ ] [Lista de cierre](README.md#lista-de-cierre-igual-para-todas)
