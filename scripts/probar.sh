#!/usr/bin/env bash
# Prueba de humo: arranca un servidor y dos bots sin ventana, los deja jugar y comprueba que no hay
# errores de script y que la prediccion acierta ("correcciones" en cero). A la vez prueba una partida sin conexion.
# Otros dos corren la contrarreloj, uno en el servidor y otro sin conexion: tienen que llegar a la meta.
# Tres mas se apuntan juntos a una carrera, con bots del servidor en los huecos: uno se desconecta a mitad y los
# otros dos tienen que recibir la misma clasificacion. Y otro cruza el portal y corre en el mapa aparte.
# Antes, combates en la arena sin conexion y a toda velocidad: uno con cada clase (el segundo, por equipos), uno con
# un cliente que intenta empujar y usar su habilidad en todos los ticks y otro que se va en plena pelea y vuelve a
# entrar. Otro cliente se entrena en la zona de practica del valle y otro juega una guerra de banderas a una captura.
# Al lado, las reglas de las banderas se ponen a prueba una a una (FlagTrial): los casos raros y lo que tarda cada ruta.
# Y en el servidor, dos clientes juegan a las banderas juntos: uno se va a mitad y tiene que recuperar su sitio.
# Con el Gran Gallinero, lo mismo: una partida de un minuto sin conexion, sus reglas (HenTrial, en tres partes a la
# vez) y otros dos clientes en el servidor, uno de los cuales se va y vuelve. Y con Dominio (DominionTrial), igual.
# El Asalto a la Cueva, igual: una cueva entera sin conexion con tres bots, sus casos raros y partidas de bots con uno,
# dos, tres y cuatro (CaveTrial), y dos clientes juntos en el servidor, uno de los cuales se va y vuelve.
# Uno mas se queda bajo una trampa del valle, para tropezar sin parar, y otro entra y sale de un portal una y otra vez.
# Los premios y el guardado, con archivos de antes y dañados, los comprueba AwardTrial; y quien termina el circuito tiene
# que recibir el suyo y encontrarlo en el archivo.
# De la Copa del Valle se juegan dos enteras sin conexion, con la ronda del gallinero de un minuto: en una se corre y en
# la otra se cae en la primera ronda, para mirar y apostar. Sus casos raros los comprueba CupTrial. Como son lo
# mas largo, se juegan a la vez que lo del servidor.
#
#   ./scripts/probar.sh [segundos]             por defecto 45 (minimo 45: es lo que tarda la carrera)
#   LAG=150 ./scripts/probar.sh                con latencia simulada en los bots
#
# Usa Godot 4.7.2: el de GODOT_BIN, el que descarga scripts/ps4-godot.sh o el "godot" del PATH.
# Guarda los personajes en una carpeta temporal: no toca tus partidas. No prueba lo que solo se ve
# u oye (modelos de animales, pantallas, sonido): eso hay que mirarlo jugando.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
segundos="${1:-45}"; puerto="${PUERTO:-7799}"; lag="${LAG:-0}"
falla() { echo "ERROR: $*" >&2; exit 1; }
[[ "$segundos" =~ ^[0-9]+$ ]] && [ "$segundos" -ge 45 ] || falla "los segundos deben ser un número, 45 o más"

godot="${GODOT_BIN:-}"
if [ -z "$godot" ]; then
	godot="${PS4_CACHE:-$HOME/.cache/mundodemo-ps4}/godot472/Godot.app/Contents/MacOS/Godot"
	[ -x "$godot" ] || godot="$(command -v godot)" || falla "no encuentro Godot 4.7.2; indícalo con GODOT_BIN"
fi
[[ "$("$godot" --version)" == 4.7.2.* ]] || falla "$godot no es Godot 4.7.2"

tmp="$(mktemp -d)"; procesos=()
limpiar() { for p in ${procesos[@]+"${procesos[@]}"}; do kill "$p" 2>/dev/null || true; wait "$p" 2>/dev/null || true; done; }
trap limpiar EXIT
lanza() { # nombre argumentos...
	"$godot" --headless --path "$raiz" -- "${@:2}" >"$tmp/$1.log" 2>&1 &
	procesos+=($!)
}

rapido() { # una partida de bots sin conexion, a toda velocidad
	"$godot" --headless --fixed-fps 60 --path "$raiz" -- --bot --race=$1 --clase="$(clase_de $1)" --bots="$(bots_de $1)" --capturas=1 --minutos="$(minutos_de $1)" --abierto --offline --lag="$lag" --data="$tmp/$1" >"$tmp/$1.log" 2>&1 &
	procesos+=($!)
	eval "pid_${1//-/_}=$!"
}

echo "== Importar"
"$godot" --headless --path "$raiz" --import >"$tmp/importar.log" 2>&1 || { tail -20 "$tmp/importar.log"; falla "no se pudo importar"; }

echo "== Arena: un combate con cada clase, un tramposo y uno que se va a mitad. Y la zona de práctica, las banderas, el gallinero, el dominio y la cueva"
combates="arena-caballero arena-equipos arena-mago arena-picara arena-explorador arena-tramposo"
largas="banderas gallinero dominio cueva" # acaban durante la segunda parte
copas="copa copa-mala"               # y estas empiezan en ella: todas a la vez no caben en el procesador
arenas="$combates arena-vuelve practica $largas"
reglas="reglas corral-casos corral-arrear corral-partidas dominio-casos dominio-rutas dominio-partidas cueva-casos cueva-uno cueva-dos cueva-tres cueva-cuatro premios"
bots_de() { case $1 in banderas) echo 9;; gallinero | dominio) echo 5;; *) echo 3;; esac; }
minutos_de() { case $1 in gallinero | dominio | copa*) echo 1;; *) echo 2;; esac; }
clase_de() { case $1 in *caballero) echo 0;; *equipos | *tramposo) echo 1;; *mago | practica) echo 2;; *picara) echo 3;; *) echo 4;; esac; }
for n in $arenas; do
	rapido $n
done
lanza reglas --pruebas-banderas --data="$tmp/reglas"
pid_reglas=$!
rapido trampa # se queda debajo de una trampa del mapa, para tropezar una y otra vez
for parte in casos arrear partidas; do
	lanza corral-$parte --pruebas-gallinero --parte=$parte --data="$tmp/corral-$parte"
	eval "pid_corral_$parte=$!"
done
for parte in casos rutas partidas; do
	lanza dominio-$parte --pruebas-dominio --parte=$parte --partidas=2 --data="$tmp/dominio-$parte"
	eval "pid_dominio_$parte=$!"
done
lanza premios --pruebas-premios --data="$tmp/premios"
pid_premios=$!
lanza cueva-casos --pruebas-cueva --parte=casos --data="$tmp/cueva-casos"
pid_cueva_casos=$!
gente=0
for n in uno dos tres cuatro; do
	gente=$((gente + 1))
	lanza cueva-$n --pruebas-cueva --parte=partidas --gente=$gente --partidas=2 --data="$tmp/cueva-$n"
	eval "pid_cueva_$n=$!"
done
for ((i = 0; i < 300; i++)); do # hasta 150 s, por si algo se cuelga; lo normal son unos 80
	quedan=0
	for n in $combates arena-vuelve practica trampa $reglas; do
		pid="pid_${n//-/_}"
		fin='^\[arena\] RESULT'; [ $n = arena-vuelve ] && fin='^\[bot\] entra en .*46\.'
		[[ $n = practica || $n = trampa ]] && fin='^\[bot\] 60 s'
		[[ " $reglas " = *" $n "* ]] && fin='^\[prueba\] fin'
		if ! kill -0 "${!pid}" 2>/dev/null; then continue; fi
		if grep -q "$fin" "$tmp/$n.log" 2>/dev/null; then kill "${!pid}" 2>/dev/null || true; wait "${!pid}" 2>/dev/null || true; else quedan=1; fi
	done
	[ $quedan = 1 ] || break
	sleep 0.5
done
siguen=()
for n in $largas; do pid="pid_${n//-/_}"; siguen+=("${!pid}"); done
for p in "${procesos[@]}"; do [[ " ${siguen[*]} " = *" $p "* ]] || kill "$p" 2>/dev/null || true; done
procesos=("${siguen[@]}")
for n in $copas; do rapido $n; done
lanza copa-casos --pruebas-copa --data="$tmp/copa-casos" # se cierra sola
pid_copa_casos=$!
for n in $largas $copas; do
	pid="pid_${n//-/_}"
	disown "${!pid}" # que bash no avise de que lo cerramos
	( while kill -0 "${!pid}" 2>/dev/null; do grep -q "^\[${n%-mala}\] RESULT" "$tmp/$n.log" && { sleep 0.5; kill "${!pid}"; }; sleep 0.5; done ) & # que no gaste procesador
done

echo "== Jugar $segundos s: servidor con dos bots, un corredor y tres rivales y, sin conexion, un bot, un corredor, un viajero y dos copas"
lanza servidor --server --port="$puerto" --data="$tmp/servidor" --espera=6
lanza offline --bot --offline --data="$tmp/offline"
lanza corredor-offline --bot --race --offline --data="$tmp/corredor-offline"
lanza viajero --bot --race=grande --offline --data="$tmp/viajero"
lanza viajes --bot --race=viajes --offline --lag="$lag" --data="$tmp/viajes" # entra y sale del portal sin parar
sleep 4
lanza dominador --bot --race=dominio-gente --connect=127.0.0.1 --port="$puerto" --lag="$lag" # los primeros: es el portal mas lejano
sleep 1.2
lanza dominio-vuelve --bot --race=dominio-vuelve --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep 1.2
lanza explorador --bot --race=cueva-gente --bots=2 --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep 1.2
lanza cueva-vuelve --bot --race=cueva-vuelve --bots=2 --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep 1.2
lanza bot1 --bot --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep 1.5 # Godot siembra el azar con la hora: dos bots a la vez pueden elegir el mismo nombre y uno se queda fuera
lanza bot2 --bot --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep 1.5
lanza corredor --bot --race --connect=127.0.0.1 --port="$puerto" --lag="$lag"
for n in desertor rival1 rival2; do
	sleep 1.2
	lanza $n --bot --race=gente --connect=127.0.0.1 --port="$puerto" --lag="$lag"
	[ $n = desertor ] && desertor=$!
done
sleep 1.2
lanza abanderado --bot --race=banderas-gente --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep 1.2
lanza banderas-vuelve --bot --race=banderas-vuelve --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep 1.2
lanza granjero --bot --race=gallinero-gente --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep 1.2
lanza gallinero-vuelve --bot --race=gallinero-vuelve --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep 17.2 # la carrera ya ha empezado: 6 s de espera, 3 de cuenta atras y lo que tardan en apuntarse
kill "$desertor"
sleep $((segundos - 22))
for ((i = 0; i < 120; i++)); do # las copas suelen haber acabado ya; si no, hasta un minuto mas
	kill -0 "$pid_copa" 2>/dev/null || kill -0 "$pid_copa_mala" 2>/dev/null || kill -0 "$pid_copa_casos" 2>/dev/null || break
	sleep 0.5
done
limpiar; procesos=()
reglas="$reglas copa-casos"
arenas="$arenas $copas"

mal=0
todos="viajes trampa bot1 bot2 offline corredor corredor-offline rival1 rival2 viajero abanderado banderas-vuelve granjero gallinero-vuelve dominador dominio-vuelve explorador cueva-vuelve"
for n in importar servidor $todos $arenas $reglas; do
	# Y los archivos dañados de AwardTrial lo estan a proposito.
	# Las pruebas de reglas se cierran solas con el mundo a medias y Godot se queja de lo que no ha soltado: eso no cuenta.
	if grep -nE 'SCRIPT ERROR|Parse Error|Compile Error|^ERROR' "$tmp/$n.log" | grep -vE 'at exit|Parse JSON failed|dañad'; then echo "  ^ en $n"; mal=1; fi
done
for n in $todos; do
	ultima="$(grep '^\[bot\]' "$tmp/$n.log" | tail -1 || true)"
	echo "$n: ${ultima:-no llegó a jugar}"
	[[ "$ultima" == *"correcciones 0,"* ]] || mal=1
done
for n in corredor corredor-offline; do
	meta="$(grep '^\[carrera\] meta' "$tmp/$n.log" | head -1 || true)"
	echo "$n: ${meta:-no llegó a la meta}"
	[ -n "$meta" ] || mal=1
done
for n in corredor corredor-offline; do
	grep -q '^\[premio\] recibe color_circuito' "$tmp/$n.log" && echo "$n: recibió su premio" || { echo "$n: no recibió su premio"; mal=1; }
done
grep -q '"color_circuito"' "$tmp/servidor/personajes.json" && grep -q '"color_circuito"' "$tmp/corredor-offline/personajes.json" || { echo "el premio no está guardado"; mal=1; }
grep -q "^\[carrera\] RUNNING" "$tmp/desertor.log" || { echo "desertor: se fue antes de empezar la carrera"; mal=1; }
tabla1="$(grep '^\[carrera\] clasificacion' "$tmp/rival1.log" | head -1 || true)"
tabla2="$(grep '^\[carrera\] clasificacion' "$tmp/rival2.log" | head -1 || true)"
echo "rivales: ${tabla1:-sin clasificación}"
if [ -z "$tabla1" ] || [ "$tabla1" != "$tabla2" ]; then echo "  ^ el otro recibió: ${tabla2:-nada}"; mal=1; fi
viajes="$(grep -c '^\[viaje\]' "$tmp/viajes.log" || true)"
echo "viajes: $viajes, saliendo del portal de un salto"
[ "$viajes" -ge 2 ] || mal=1
[[ "$(grep '^\[bot\]' "$tmp/trampa.log" | tail -1)" == *"(9.5,"* ]] || { echo "trampa: no llegó a la trampa"; mal=1; }
punto="$(grep '^\[carrera\] punto' "$tmp/viajero.log" | tail -1 || true)"
echo "viajero: ${punto:-no llegó a correr en el mapa aparte}"
[ -n "$punto" ] || mal=1
for n in $combates; do
	fin="$(grep '^\[arena\] fin' "$tmp/$n.log" | head -1 || true)"
	final="$(grep '^\[arena\] RESULT' "$tmp/$n.log" | head -1 || true)"
	echo "$n: ${fin:-no terminó}"
	[[ "$final" == *"correcciones 0" && "$final" != *"recibidos 0,"* && "$final" != *"habilidades 0,"* ]] || { echo "  ^ el cliente dice: ${final:-nada}"; mal=1; }
	# Un empujon por segundo como mucho, por muchos que pida.
	awk -F'mismo ' '/^\[arena\] fin/ { bien = $2 + 0 >= 1 } END { exit !bien }' "$tmp/$n.log" || { echo "  ^ empuja demasiado seguido"; mal=1; }
	# Y una habilidad por recarga; el pequeño margen es lo que baila la red.
	awk -F'seguida a ' '/^\[arena\] golpes/ { bien = $2 + 0 >= 0.97; exit } END { exit !bien }' "$tmp/$n.log" || { echo "  ^ usa la habilidad sin esperar la recarga"; mal=1; }
done
practica="$(grep '^\[bot\] 60 s' "$tmp/practica.log" || true)"
echo "practica: ${practica:-no llegó}"
[[ "$practica" == *"correcciones 0,"* && "$practica" != *"habilidades 0,"* && "$practica" != *"golpes 0,"* ]] || mal=1
vuelta="$(grep '^\[bot\] entra en' "$tmp/arena-vuelve.log" | sed -n 2p || true)"
echo "arena-vuelve: ${vuelta:-no volvió a entrar}"
[[ "$vuelta" == *"(46."* ]] || mal=1 # delante del portal, en la isla
for n in banderas gallinero dominio cueva; do
	fin="$(grep "^\[$n\] fin" "$tmp/$n.log" | head -1 || true)"
	final="$(grep "^\[$n\] RESULT" "$tmp/$n.log" | head -1 || true)"
	echo "$n: ${fin:-no terminó}"
	[[ "$final" == *"correcciones 0" && ("$fin" == *"gana el equipo"* || "$fin" == *"conquistada"*) ]] || [[ $n != banderas && "$final" == *"correcciones 0" && "$fin" == *"empate"* ]] || { echo "  ^ el cliente dice: ${final:-nada}"; mal=1; }
	partidas="$(grep -c "^\[$n\] PLAY" "$tmp/$n-vuelve.log" || true)"
	[ "$partidas" = 2 ] && echo "$n-vuelve: se fue y recuperó su sitio" || { echo "$n-vuelve: no recuperó su sitio"; mal=1; }
done
[[ "$(grep '^\[gallinero\] fin' "$tmp/gallinero.log" || true)" == *"animales 13"* ]] || { echo "gallinero: no están los 13 animales"; mal=1; }
[[ "$(grep '^\[gallinero\] fin' "$tmp/gallinero.log" || true)" != *"Azul 0, rojo 0,"* ]] || { echo "gallinero: nadie ha metido una gallina"; mal=1; }
[[ "$(grep '^\[dominio\] fin' "$tmp/dominio.log" || true)" != *"dueño 0,"* ]] || { echo "dominio: ninguna zona ha cambiado de dueño"; mal=1; }
for n in copa copa-mala; do
	final="$(grep '^\[copa\] RESULT' "$tmp/$n.log" | head -1 || true)"
	echo "$n: $(grep '^\[copa\] campeón' "$tmp/$n.log" | head -1 || true)"
	[[ "$final" == *"correcciones 0" ]] || { echo "  ^ no llegó al final sin correcciones; el cliente dice: ${final:-nada}"; mal=1; }
done
# Quien cae en la primera ronda mira a otros en las dos que quedan y apuesta en las dos.
[ "$(grep -c '^\[copa\] mira a' "$tmp/copa-mala.log" || true)" -ge 2 ] || { echo "copa-mala: no se quedó a mirar"; mal=1; }
[[ "$(grep '^\[copa\] campeón' "$tmp/copa-mala.log" || true)" == *", 2]]" ]] || { echo "copa-mala: no apostó en las dos rondas"; mal=1; }
for n in $reglas; do
	echo "$n: $(grep -c '^\[prueba\] bien' "$tmp/$n.log" || true) comprobaciones bien"
	if grep '^\[prueba\] MAL' "$tmp/$n.log" || ! grep -q '^\[prueba\] fin' "$tmp/$n.log"; then echo "  ^ fallan, o no llegaron al final"; mal=1; fi
done
[ $mal = 0 ] || falla "revisa los registros en $tmp"
rm -rf "$tmp"
echo "Todo bien."
