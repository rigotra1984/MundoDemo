#!/usr/bin/env bash
# Equilibrio entre clases: rondas de uno contra uno entre bots, todas las parejas, repartidas en procesos.
#
#   ./scripts/torneo.sh [rondas por pareja] [nivel de los bots, de 0 a 2]      por defecto 200 y 1
#
#   PROCESOS=4 ./scripts/torneo.sh             cuantos a la vez; por defecto, los nucleos menos dos
#
# Falla si alguna clase gana en total mas del 60 % o menos del 40 %. Los numeros se cambian en
# src/Shared/Abilities.gd. Detecta desequilibrios grandes entre bots; de que se abusa lo diran las personas.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
rondas="${1:-200}"; nivel="${2:-1}"; partes=10 # una por pareja
falla() { echo "ERROR: $*" >&2; exit 1; }
[[ "$rondas" =~ ^[1-9][0-9]*$ && "$nivel" =~ ^[0-2]$ ]] || falla "uso: torneo.sh [rondas] [nivel de 0 a 2]"
godot="${GODOT_BIN:-}"
if [ -z "$godot" ]; then
	godot="${PS4_CACHE:-$HOME/.cache/mundodemo-ps4}/godot472/Godot.app/Contents/MacOS/Godot"
	[ -x "$godot" ] || godot="$(command -v godot)" || falla "no encuentro Godot 4.7.2; indícalo con GODOT_BIN"
fi
a_la_vez="${PROCESOS:-$(( $(getconf _NPROCESSORS_ONLN) - 2 ))}"; [ "$a_la_vez" -ge 1 ] || a_la_vez=1

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
seq 0 $((partes - 1)) | xargs -P "$a_la_vez" -I{} sh -c \
	'"$1" --headless --path "$2" -- --torneo --rondas="$3" --nivel="$4" --partes="$5" --parte="$6" >"$7/$6.log" 2>&1' \
	_ "$godot" "$raiz" "$rondas" "$nivel" "$partes" {} "$tmp" || true
if grep -hE 'SCRIPT ERROR|Parse Error|Compile Error|^ERROR' "$tmp"/*.log; then falla "errores de script"; fi

cat "$tmp"/*.log | awk -v partes=$partes '
	BEGIN { n = split("Caballero Bárbaro Mago Pícara Explorador", clase, " ") }
	/^\[torneo\]/ {
		parejas++; a = $2 + 1; b = $3 + 1
		gana[a, b] = $4; gana[b, a] = $5; total[a] += $4; total[b] += $5; jugadas[a] += $4 + $5; jugadas[b] += $4 + $5
		empates += $6; dura += $7
	}
	END {
		if (parejas != partes) { print "ERROR: solo han acabado " parejas + 0 " de " partes " parejas"; exit 1 }
		for (i = 1; i <= n; i++) {
			linea = ""
			for (j = 1; j <= n; j++) if (i != j) linea = linea sprintf("  %s %d %%", clase[j], 100 * gana[i, j] / (gana[i, j] + gana[j, i]))
			parte = 100 * total[i] / jugadas[i]
			if (parte > 60 || parte < 40) mal = 1
			printf "%-11s %5.1f %%   contra:%s\n", clase[i], parte, linea
		}
		printf "Ronda media: %.0f s. Empates repetidos: %d\n", dura / parejas, empates
		print mal ? "ERROR: alguna clase se sale del 40-60 %" : "Equilibrado."
		exit mal
	}'
