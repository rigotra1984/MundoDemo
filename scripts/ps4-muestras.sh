#!/usr/bin/env bash
# Compila los ejemplos de OpenOrbis para comprobar que la PS4 acepta nuestros .pkg.
#
#   ./scripts/ps4-muestras.sh [ejemplo...]     por defecto: hello_world input
#
# Solo necesita Docker y curl. En Apple Silicon, el contenedor x86_64 corre emulado.
# Los .pkg quedan en build/ps4/muestras. El toolchain se guarda fuera del repositorio.
set -euo pipefail

VERSION=v0.5.4
ARCHIVO=toolchain-llvm-18.tar.gz
SHA256=3c7cd5bb593ca74fa1c13fd59f3938dc0fc07985167f7275063019e63abe4526
IMAGEN=mundodemo-openorbis:2

raiz="$(cd "$(dirname "$0")/.." && pwd)"
cache="${PS4_CACHE:-$HOME/.cache/mundodemo-ps4}"
salida="$raiz/build/ps4/muestras"
[ $# -gt 0 ] || set -- hello_world input

falla() { echo "ERROR: $*" >&2; exit 1; }
sha() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
command -v curl >/dev/null || falla "falta curl"
docker info >/dev/null 2>&1 || falla "Docker no está en marcha"

mkdir -p "$cache/dl" "$salida"
tar="$cache/dl/$VERSION-$ARCHIVO"
if [ ! -f "$tar" ]; then
	echo "Descargando OpenOrbis $VERSION (159 MB)..."
	curl -fL --progress-bar -o "$tar.parcial" \
		"https://github.com/OpenOrbis/OpenOrbis-PS4-Toolchain/releases/download/$VERSION/$ARCHIVO"
	mv "$tar.parcial" "$tar"
fi
[ "$(sha "$tar" | cut -d' ' -f1)" = "$SHA256" ] || falla "el SHA-256 de $tar no coincide; bórralo y repite"
oo="$cache/openorbis-$VERSION"
if [ ! -f "$oo/OpenOrbis/PS4Toolchain/link.x" ]; then
	mkdir -p "$oo"
	tar -xzf "$tar" -C "$oo"
fi

docker image inspect "$IMAGEN" >/dev/null 2>&1 || docker build --platform linux/amd64 -t "$IMAGEN" - <<'D'
FROM debian:bullseye-slim AS ssl
RUN apt-get update && apt-get install -y --no-install-recommends libssl1.1
FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends clang lld make && rm -rf /var/lib/apt/lists/*
# PkgTool es de .NET Core 3, que solo conoce OpenSSL 1.1.
COPY --from=ssl /usr/lib/x86_64-linux-gnu/libssl.so.1.1 /usr/lib/x86_64-linux-gnu/libcrypto.so.1.1 /usr/lib/x86_64-linux-gnu/
ENV OO_PS4_TOOLCHAIN=/oo DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1
D

# Los ejemplos se copian dentro del contenedor: el toolchain se monta de solo lectura y sin red.
docker run --rm --platform linux/amd64 --network none \
	-v "$oo/OpenOrbis/PS4Toolchain:/oo:ro" -v "$salida:/salida" "$IMAGEN" bash -euc '
	cp -r /oo/samples /tmp/samples
	for m in "$@"; do
		cd "/tmp/samples/$m" 2>/dev/null || { echo "ERROR: no existe el ejemplo $m" >&2; exit 1; }
		echo "== $m"
		make clean >/dev/null
		make >/tmp/make.log 2>&1 || { tail -40 /tmp/make.log >&2; exit 1; }
		pkg=$(ls IV*.pkg)
		/oo/bin/linux/PkgTool.Core pkg_validate "$pkg" >/tmp/val.log 2>&1 || { cat /tmp/val.log >&2; exit 1; }
		# El validador puede terminar bien aunque una comprobación falle: hay que leer el resultado.
		if grep -v "^\[OK\]" /tmp/val.log | grep -q "^\["; then cat /tmp/val.log >&2; exit 1; fi
		echo "validado: $(grep -c "^\[OK\]" /tmp/val.log) comprobaciones"
		cp "$pkg" "/salida/$m.pkg"
	done' _ "$@"

echo
cd "$salida"
for m in "$@"; do ls -l "$m.pkg" | awk '{print $5 " bytes"}'; sha "$m.pkg"; done
echo "En: $salida"
