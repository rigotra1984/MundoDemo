#!/usr/bin/env bash
# Exporta el juego para Windows de 64 bits, desde macOS o Linux. No necesita Docker ni Windows.
#
#   ./scripts/windows.sh
#
# Deja en build/windows:
#   ValleDelLago.exe           el juego entero en un archivo: es lo unico que hay que copiar para jugar
#   ValleDelLago.console.exe   lo abre en una terminal, para usarlo de servidor; necesita al otro al lado
#
# La primera vez descarga las plantillas oficiales de Godot (1,2 GB) e instala solo las de Windows.
# Usa Godot 4.7.2: el de GODOT_BIN, el que descarga scripts/ps4-godot.sh o el "godot" del PATH.
set -euo pipefail

PLANTILLAS=Godot_v4.7.2-stable_export_templates.tpz
PLANTILLAS_SHA=f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011

raiz="$(cd "$(dirname "$0")/.." && pwd)"
cache="${PS4_CACHE:-$HOME/.cache/mundodemo-ps4}"
salida="$raiz/build/windows"; exe="$salida/ValleDelLago.exe"
falla() { echo "ERROR: $*" >&2; exit 1; }
sha() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }

godot="${GODOT_BIN:-}"
if [ -z "$godot" ]; then
	godot="$cache/godot472/Godot.app/Contents/MacOS/Godot"
	[ -x "$godot" ] || godot="$(command -v godot)" || falla "no encuentro Godot 4.7.2; indícalo con GODOT_BIN"
fi
[[ "$("$godot" --version)" == 4.7.2.stable.* ]] || falla "$godot no es Godot 4.7.2"

if [ "$(uname)" = Darwin ]; then datos="$HOME/Library/Application Support/Godot"; else datos="${XDG_DATA_HOME:-$HOME/.local/share}/godot"; fi
plantillas="$datos/export_templates/4.7.2.stable"
if [ ! -f "$plantillas/windows_release_x86_64.exe" ] || [ ! -f "$plantillas/windows_release_x86_64_console.exe" ]; then
	for h in curl unzip; do command -v "$h" >/dev/null || falla "falta $h"; done
	tpz="$cache/dl/$PLANTILLAS"; mkdir -p "$cache/dl" "$plantillas"
	if [ ! -f "$tpz" ]; then
		echo "== Descargar las plantillas de Godot (1,2 GB, solo la primera vez)"
		curl -fL --progress-bar -C - -o "$tpz.parcial" "https://github.com/godotengine/godot/releases/download/4.7.2-stable/$PLANTILLAS"
		mv "$tpz.parcial" "$tpz"
	fi
	[ "$(sha "$tpz" | cut -d' ' -f1)" = "$PLANTILLAS_SHA" ] || falla "el SHA-256 de $tpz no coincide; bórralo y repite"
	unzip -qoj "$tpz" templates/version.txt 'templates/windows_*_x86_64*.exe' -d "$plantillas"
fi

echo "== Exportar"
mkdir -p "$salida"
touch "$raiz/build/.gdignore" # que Godot no importe lo compilado
rm -f "$exe" "${exe%.exe}.console.exe"
"$godot" --headless --path "$raiz" --import >"$salida/exportar.log" 2>&1 || { tail -20 "$salida/exportar.log" >&2; falla "no se pudo importar el proyecto"; }
"$godot" --headless --path "$raiz" --export-release Windows "$exe" >>"$salida/exportar.log" 2>&1 || { tail -20 "$salida/exportar.log" >&2; falla "no se pudo exportar"; }
[ -s "$exe" ] || { tail -20 "$salida/exportar.log" >&2; falla "no se generó el .exe"; }
ls -lh "$salida"/*.exe | awk '{print $5, $NF}'
sha "$exe"
