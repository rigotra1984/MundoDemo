#!/usr/bin/env bash
# Compila el port de Godot 4.7.2 para PS4 y empaqueta con el el juego (u otro proyecto) en un .pkg.
#
#   ./scripts/ps4-godot.sh                                                    el juego
#   ./scripts/ps4-godot.sh ps4/prueba MDPR00001 "Prueba Godot PS4"            la prueba del cubo
#   ./scripts/ps4-godot.sh carpeta TITLE_ID titulo [version]                  cualquier otro
#
# Necesita Docker, git y curl. En macOS descarga Godot 4.7.2; en Linux, indicalo con GODOT_BIN.
# El proyecto debe ser de Godot 4.7.2 SIN C#, con una exportacion llamada "PS4" y un icon0.png
# de 512x512 en su carpeta o en ps4/.
# La primera vez compila Mesa y Godot; despues solo empaqueta (o recompila si cambia ps4/).
set -euo pipefail

KIT=4bdb08c205790640eb164226f5d6d754245599e3   # iHaiDeeZ/ps4-kit
PORT=2e5998abf02d00d98174812fb1f67cb36a580133  # iHaiDeeZ/godot, rama ps4 (4.7.2)
LLVM=21.1.6
LLVM_SHA=ae67086eb04bed7ca11ab880349b5f1ab6f50e1b88cda376eaf8a845b935762b
GODOT_SHA=c58a24e31d720be9d62f60cb5627c4e695fb72f21b0cfe1bc9ccaa9a3b3ba63e
PACBREW=https://pacman.mydedibox.fr/pacbrew/packages

raiz="$(cd "$(dirname "$0")/.." && pwd)"
export C="${PS4_CACHE:-$HOME/.cache/mundodemo-ps4}"
proyecto="$(cd "${1:-$raiz}" && pwd)"
titulo_id="${2:-MDMO00001}"; titulo="${3:-Valle del Lago}"; version="${4:-01.00}"
icono="$proyecto/icon0.png"; [ -f "$icono" ] || icono="$proyecto/ps4/icon0.png"
salida="$raiz/build/ps4"
imagen=mundodemo-ps4-compilar; empaquetar=mundodemo-ps4-empaquetar

falla() { echo "ERROR: $*" >&2; exit 1; }
sha() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
descarga() { # url archivo sha256
	[ -f "$2" ] || { echo "Descargando $(basename "$2")"; curl -fsSL -o "$2.parcial" "$1"; mv "$2.parcial" "$2"; }
	[ "$(sha "$2" | cut -d' ' -f1)" = "$3" ] || falla "el SHA-256 de $2 no coincide; bórralo y repite"
}
fuente() { # repo commit carpeta
	[ "$(git -C "$3" rev-parse HEAD 2>/dev/null)" = "$2" ] && return
	[ ! -e "$3" ] || falla "$3 no está en el commit $2; muévelo o bórralo y repite"
	git init -q "$3" && git -C "$3" fetch -q --depth 1 "https://github.com/$1.git" "$2" && git -C "$3" checkout -q FETCH_HEAD
}

for h in git curl docker; do command -v "$h" >/dev/null || falla "falta $h"; done
docker info >/dev/null 2>&1 || falla "Docker no está en marcha"
[[ "$C$raiz" != *" "* ]] || falla "las rutas no pueden llevar espacios"
[[ "$titulo_id" =~ ^[A-Z]{4}[0-9]{5}$ ]] || falla "TITLE_ID debe ser como ABCD12345"
[[ "$version" =~ ^[0-9]{2}\.[0-9]{2}$ ]] || falla "la versión debe ser como 01.00"
[ -f "$icono" ] || falla "falta $proyecto/icon0.png (512x512)"
! ls "$proyecto"/*.csproj >/dev/null 2>&1 || falla "el port de PS4 no admite proyectos de C#"

mkdir -p "$C"/{dl,src,pacbrew/root,sysroot} "$salida"
touch "$raiz/build/.gdignore" # que Godot no importe lo compilado

if [ ! -f "$salida/eboot.bin" ] || [ -n "$(find "$raiz"/ps4/{compilar.sh,*.patch} -newer "$salida/eboot.bin")" ]; then
	descarga "https://github.com/llvm/llvm-project/releases/download/llvmorg-$LLVM/llvm-project-$LLVM.src.tar.xz" \
		"$C/dl/llvm-project-$LLVM.src.tar.xz" "$LLVM_SHA"
	while read -r suma archivo; do
		nuevo=0; [ -f "$C/pacbrew/$archivo" ] || nuevo=1
		descarga "$PACBREW/$archivo" "$C/pacbrew/$archivo" "$suma"
		[ $nuevo = 0 ] || tar -xf "$C/pacbrew/$archivo" -C "$C/pacbrew/root"
	done < "$raiz/ps4/pacbrew.sha256"
	fuente iHaiDeeZ/ps4-kit "$KIT" "$C/src/ps4-kit"
	fuente iHaiDeeZ/godot "$PORT" "$C/src/godot"
	chmod -R u+x "$C/src/ps4-kit/toolchain" "$C/src/ps4-kit/scripts" "$C/src/ps4-kit/gpu" "$C/src/godot/platform/ps4"
	docker build -q -t "$imagen" -f "$raiz/ps4/compilar.Dockerfile" "$raiz/ps4" >/dev/null
	docker run --rm -e C -e JOBS -e SALIDA="$salida" -v "$C:$C" -v "$raiz/ps4:$raiz/ps4:ro" -v "$salida:$salida" \
		-v mundodemo-psb:/psb "$imagen" bash "$raiz/ps4/compilar.sh"
fi

echo "== Exportar $(basename "$proyecto")"
if [ -z "${GODOT_BIN:-}" ]; then
	[ "$(uname)" = Darwin ] || falla "indica un Godot 4.7.2 en GODOT_BIN"
	GODOT_BIN="$C/godot472/Godot.app/Contents/MacOS/Godot"
	if [ ! -x "$GODOT_BIN" ]; then
		z="$C/dl/Godot_v4.7.2-stable_macos.universal.zip"
		descarga "https://github.com/godotengine/godot/releases/download/4.7.2-stable/$(basename "$z")" "$z" "$GODOT_SHA"
		mkdir -p "$C/godot472" && unzip -qo "$z" -d "$C/godot472"
	fi
fi
[[ "$("$GODOT_BIN" --version)" == 4.7.2.* ]] || falla "$GODOT_BIN no es Godot 4.7.2: el .pck no serviría"
pck="$salida/$titulo_id.pck"; rm -f "$pck"
"$GODOT_BIN" --headless --path "$proyecto" --import >/dev/null 2>&1 || falla "no se pudo importar el proyecto"
"$GODOT_BIN" --headless --path "$proyecto" --export-pack PS4 "$pck" >"$salida/exportar.log" 2>&1 || true
[ -s "$pck" ] || { tail -20 "$salida/exportar.log" >&2; falla "no se generó el .pck"; }

echo "== Empaquetar"
"$raiz/scripts/ps4-muestras.sh" --preparar
docker run --rm --platform linux/amd64 --network none -e OPENORBIS=/oo -e PS4_KIT=/kit -e NO_RIGHT_SPRX=1 \
	-v "$C/openorbis-v0.5.4/OpenOrbis/PS4Toolchain:/oo:ro" \
	-v "$C/pacbrew/root/opt/pacbrew/ps4/openorbis/bin/create-gp4:/oo/bin/linux/create-gp4:ro" -v "$C/src/ps4-kit:/kit:ro" -v "$salida:/salida" \
	-v "$icono:/icon0.png:ro" "$empaquetar" bash -euo pipefail -c '
	mkdir -p /tmp/app/sce_sys /tmp/pkg
	cp /salida/eboot.bin /tmp/app/; cp "/salida/$1.pck" /tmp/app/eboot.pck; cp /icon0.png /tmp/app/sce_sys/
	bash /kit/scripts/make-pkg.sh /tmp/app "$1" "$2" "$3" "$1" /tmp/pkg > /tmp/ruta
	pkg=$(tail -1 /tmp/ruta)
	/oo/bin/linux/PkgTool.Core pkg_validate "$pkg" > /tmp/val.log
	if grep -v "^\[OK\]" /tmp/val.log | grep -q "^\["; then cat /tmp/val.log >&2; exit 1; fi
	echo "validado: $(grep -c "^\[OK\]" /tmp/val.log) comprobaciones"
	cp "$pkg" "/salida/$1.pkg"' _ "$titulo_id" "$titulo" "$version"
ls -lh "$salida/$titulo_id.pkg" | awk '{print $5}'
sha "$salida/$titulo_id.pkg"
