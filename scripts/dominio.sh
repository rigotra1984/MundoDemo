#!/usr/bin/env bash
# Equilibrio de Dominio: partidas enteras entre bots iguales, repartidas en procesos.
#
#   ./scripts/dominio.sh [partidas] [jugadores por equipo, de 3 a 5]      por defecto 100 y 3 (algo mas de un minuto)
#
#   PROCESOS=4 ./scripts/dominio.sh            cuantos a la vez; por defecto, los nucleos menos dos
#
# Falla si un lado del mapa gana mas del 60 %, si las zonas cambian de manos menos de 6 veces por partida o si quien va
# perdiendo a la mitad no gana nunca. El mapa se cambia en escenas/mapas/Ruinas.tscn y el reparto de los bots, en
# DominionMode. Con menos de 100 partidas, el azar solo ya puede sacar un lado del 60 %.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
partidas="${1:-100}"; lado="${2:-3}"
falla() { echo "ERROR: $*" >&2; exit 1; }
[[ "$partidas" =~ ^[1-9][0-9]*$ && "$lado" =~ ^[3-5]$ ]] || falla "uso: dominio.sh [partidas] [jugadores por equipo, de 3 a 5]"
godot="${GODOT_BIN:-}"
if [ -z "$godot" ]; then
	godot="${PS4_CACHE:-$HOME/.cache/mundodemo-ps4}/godot472/Godot.app/Contents/MacOS/Godot"
	[ -x "$godot" ] || godot="$(command -v godot)" || falla "no encuentro Godot 4.7.2; indícalo con GODOT_BIN"
fi
a_la_vez="${PROCESOS:-$(( $(getconf _NPROCESSORS_ONLN) - 2 ))}"; [ "$a_la_vez" -ge 1 ] || a_la_vez=1
[ "$a_la_vez" -le "$partidas" ] || a_la_vez="$partidas"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
for ((i = 0; i < a_la_vez; i++)); do echo "$i $(( partidas / a_la_vez + (i < partidas % a_la_vez ? 1 : 0) ))"; done | xargs -P "$a_la_vez" -L1 sh -c \
	'"$1" --headless --path "$2" -- --pruebas-dominio --parte=partidas --bots="$3" --data="$4/d$5" --partidas="$6" >"$4/$5.log" 2>&1' \
	_ "$godot" "$raiz" "$((lado * 2 - 1))" "$tmp" || true
if grep -hE 'SCRIPT ERROR|Parse Error|Compile Error' "$tmp"/*.log; then falla "errores de script"; fi

cat "$tmp"/*.log | awk -v pedidas="$partidas" '
	/^\[equilibrio\]/ { n += $2; azul += $3; rojo += $4; empates += $5; cambios += $6; vueltas += $7; dura += $8; caidas += $9; derribos += $10 }
	END {
		if (n != pedidas) { print "ERROR: solo han acabado " n + 0 " de " pedidas " partidas"; exit 1 }
		parte = azul + rojo > 0 ? 100 * azul / (azul + rojo) : 50
		printf "Partidas %d: azul %d (%.1f %%), rojo %d, empates %d\n", n, azul, parte, rojo, empates
		printf "Por partida: %.0f s, %.1f cambios de dueño, %.1f derribos y %.1f caídas\n", dura / n, cambios / n, derribos / n, caidas / n
		printf "Quien perdía a la mitad gana el %.0f %%\n", 100 * vueltas / n
		mal = parte > 60 || parte < 40 || cambios / n < 6 || vueltas == 0
		print mal ? "ERROR: desequilibrado." : "Equilibrado."
		exit mal
	}'
