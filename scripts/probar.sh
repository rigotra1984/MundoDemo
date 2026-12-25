#!/usr/bin/env bash
# Prueba de humo: arranca un servidor y dos bots sin ventana, los deja jugar y comprueba que no hay
# errores de script y que la prediccion acierta ("correcciones" en cero). A la vez prueba una partida sin conexion.
# Otros dos corren la contrarreloj, uno en el servidor y otro sin conexion: tienen que llegar a la meta.
# Tres mas se apuntan juntos a una carrera, con bots del servidor en los huecos: uno se desconecta a mitad y los
# otros dos tienen que recibir la misma clasificacion. Y otro cruza el portal y corre en el mapa aparte.
# Antes, combates en la arena sin conexion y a toda velocidad: uno con cada clase (el segundo, por equipos), uno con
# un cliente que intenta empujar y usar su habilidad en todos los ticks y otro que se va en plena pelea y vuelve a
# entrar. Y otro cliente se entrena en la zona de practica del valle.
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

echo "== Importar"
"$godot" --headless --path "$raiz" --import >"$tmp/importar.log" 2>&1 || { tail -20 "$tmp/importar.log"; falla "no se pudo importar"; }

echo "== Arena: un combate con cada clase, un tramposo y uno que se va a mitad. Y la zona de práctica"
combates="arena-caballero arena-equipos arena-mago arena-picara arena-explorador arena-tramposo"
arenas="$combates arena-vuelve practica"
clase_de() { case $1 in *caballero) echo 0;; *equipos | *tramposo) echo 1;; *mago | practica) echo 2;; *picara) echo 3;; *) echo 4;; esac; }
for n in $arenas; do
	"$godot" --headless --fixed-fps 60 --path "$raiz" -- --bot --race=$n --clase="$(clase_de $n)" --bots=3 --offline --lag="$lag" --data="$tmp/$n" >"$tmp/$n.log" 2>&1 &
	procesos+=($!)
	eval "pid_${n//-/_}=$!"
done
for ((i = 0; i < 180; i++)); do # hasta 90 s; lo normal son 15
	quedan=0
	for n in $arenas; do
		pid="pid_${n//-/_}"
		fin='^\[arena\] RESULT'; [ $n = arena-vuelve ] && fin='^\[bot\] entra en .*46\.'
		[ $n = practica ] && fin='^\[bot\] 60 s'
		if ! kill -0 "${!pid}" 2>/dev/null; then continue; fi
		if grep -q "$fin" "$tmp/$n.log" 2>/dev/null; then kill "${!pid}" 2>/dev/null || true; wait "${!pid}" 2>/dev/null || true; else quedan=1; fi
	done
	[ $quedan = 1 ] || break
	sleep 0.5
done
limpiar; procesos=()

echo "== Jugar $segundos s: servidor con dos bots, un corredor y tres rivales y, sin conexion, un bot, un corredor y un viajero"
lanza servidor --server --port="$puerto" --data="$tmp/servidor" --espera=6
lanza offline --bot --offline --data="$tmp/offline"
lanza corredor-offline --bot --race --offline --data="$tmp/corredor-offline"
lanza viajero --bot --race=grande --offline --data="$tmp/viajero"
sleep 4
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
sleep 22 # la carrera ya ha empezado: 6 s de espera, 3 de cuenta atras y lo que tardan en apuntarse
kill "$desertor"
sleep $((segundos - 22))
limpiar; procesos=()

mal=0
todos="bot1 bot2 offline corredor corredor-offline rival1 rival2 viajero"
for n in importar servidor $todos $arenas; do
	if grep -nE 'SCRIPT ERROR|Parse Error|Compile Error|^ERROR' "$tmp/$n.log"; then echo "  ^ en $n"; mal=1; fi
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
grep -q "^\[carrera\] RUNNING" "$tmp/desertor.log" || { echo "desertor: se fue antes de empezar la carrera"; mal=1; }
tabla1="$(grep '^\[carrera\] clasificacion' "$tmp/rival1.log" | head -1 || true)"
tabla2="$(grep '^\[carrera\] clasificacion' "$tmp/rival2.log" | head -1 || true)"
echo "rivales: ${tabla1:-sin clasificación}"
if [ -z "$tabla1" ] || [ "$tabla1" != "$tabla2" ]; then echo "  ^ el otro recibió: ${tabla2:-nada}"; mal=1; fi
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
[ $mal = 0 ] || falla "revisa los registros en $tmp"
rm -rf "$tmp"
echo "Todo bien."
