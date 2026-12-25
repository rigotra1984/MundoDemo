#!/usr/bin/env bash
# Prueba de humo: arranca un servidor y dos bots sin ventana, los deja jugar y comprueba que no hay
# errores de script y que la prediccion acierta ("correcciones" en cero). A la vez prueba una partida sin conexion.
#
#   ./scripts/probar.sh [segundos]             por defecto 40 (minimo 20)
#   LAG=150 ./scripts/probar.sh                con latencia simulada en los bots
#
# Usa Godot 4.7.2: el de GODOT_BIN, el que descarga scripts/ps4-godot.sh o el "godot" del PATH.
# Guarda los personajes en una carpeta temporal: no toca tus partidas. No prueba lo que solo se ve
# u oye (modelos de animales, pantallas, sonido): eso hay que mirarlo jugando.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
segundos="${1:-40}"; puerto="${PUERTO:-7799}"; lag="${LAG:-0}"
falla() { echo "ERROR: $*" >&2; exit 1; }
[[ "$segundos" =~ ^[0-9]+$ ]] && [ "$segundos" -ge 20 ] || falla "los segundos deben ser un número, 20 o más"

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

echo "== Jugar $segundos s: servidor con dos bots y, aparte, un bot sin conexion"
lanza servidor --server --port="$puerto" --data="$tmp/servidor"
lanza offline --bot --offline --data="$tmp/offline"
sleep 4
lanza bot1 --bot --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep 1.5 # Godot siembra el azar con la hora: dos bots a la vez pueden elegir el mismo nombre y uno se queda fuera
lanza bot2 --bot --connect=127.0.0.1 --port="$puerto" --lag="$lag"
sleep "$segundos"
limpiar; procesos=()

mal=0
for n in importar servidor bot1 bot2 offline; do
	if grep -nE 'SCRIPT ERROR|Parse Error|Compile Error|^ERROR' "$tmp/$n.log"; then echo "  ^ en $n"; mal=1; fi
done
for n in bot1 bot2 offline; do
	ultima="$(grep '^\[bot\]' "$tmp/$n.log" | tail -1 || true)"
	echo "$n: ${ultima:-no llegó a jugar}"
	[[ "$ultima" == *"correcciones 0,"* ]] || mal=1
done
[ $mal = 0 ] || falla "revisa los registros en $tmp"
rm -rf "$tmp"
echo "Todo bien."
