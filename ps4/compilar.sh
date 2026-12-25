#!/usr/bin/env bash
# Se ejecuta DENTRO del contenedor de compilar.Dockerfile; lo lanza scripts/ps4-godot.sh.
# /psb es un volumen de Docker con lo ya compilado: repetir solo rehace lo que falte.
set -euo pipefail
export PSB=/psb PS4_KIT="$C/src/ps4-kit" OPENORBIS="$C/pacbrew/root/opt/pacbrew/ps4/openorbis" PS4_SYSROOT="$C/sysroot"
export JOBS="${JOBS:-$(($(nproc) + 1))}" PATH="/opt/mesa/bin:$PATH" HOME=/psb/home
LLVM=21.1.6
mkdir -p "$HOME" "$PSB"/{src,build,logs,out,host-tools/bin} "$PS4_SYSROOT"/{lib,include}
git config --global --replace-all safe.directory '*'

echo "== libc++"
if [ ! -f "$PS4_SYSROOT/lib/libc++.a" ]; then
	[ -d "$PSB/src/llvm-project-$LLVM.src/libcxx" ] || tar -xJf "$C/dl/llvm-project-$LLVM.src.tar.xz" -C "$PSB/src" \
		"llvm-project-$LLVM.src/"{runtimes,libcxx,libcxxabi,libunwind,libc,cmake,llvm/cmake,llvm/utils/lit,llvm/utils/llvm-lit,third-party}
	bash "$PS4_KIT/toolchain/build-libcxx.sh"
fi
cp "$OPENORBIS/usr/lib/libz.a" "$PS4_SYSROOT/lib/"
cp "$OPENORBIS/usr/include/"{zlib,zconf}.h "$PS4_SYSROOT/include/"

echo "== Mesa (Vulkan)"
if [ ! -d "$PSB/src/mesa/.git" ]; then
	# Lo mismo que build-mesa.sh, pero bajando solo la etiqueta y no todo el historial (1 GB).
	rm -rf "$PSB/src/mesa.tmp"
	git clone -q --depth 1 -b mesa-26.0.8 https://gitlab.freedesktop.org/mesa/mesa.git "$PSB/src/mesa.tmp"
	git -C "$PSB/src/mesa.tmp" checkout -q -b ps4-kit
	git -C "$PSB/src/mesa.tmp" -c user.name=ps4 -c user.email=ps4@localhost am -q "$PS4_KIT"/gpu/mesa-patches/*.patch
	mv "$PSB/src/mesa.tmp" "$PSB/src/mesa"
fi
rm -rf "$PSB/mesa-venv" && ln -s /opt/mesa "$PSB/mesa-venv"
bash "$PS4_KIT/gpu/build-mesa.sh"

echo "== Godot"
[ -d "$PSB/src/godot" ] || cp -r "$C/src/godot" "$PSB/src/godot"
cd "$PSB/src/godot"
# El port trae la red desactivada: sin esto, conectarse a un servidor cierra el juego.
RED="$(dirname "$0")/godot-red.patch"
git apply --reverse --check "$RED" 2>/dev/null || git apply "$RED"
# Sin carpetas SMB/NFS: MundoDemo no las usa y pedirian dos bibliotecas mas.
grep -q "PS4_KIT_NETFS OFF" platform/ps4/eboot/CMakeLists.txt ||
	sed -i 's|^include(\$ENV{PS4_KIT}/ps4-kit.cmake)|set(PS4_KIT_NETFS OFF)\n&|' platform/ps4/eboot/CMakeLists.txt
# create-fself rechaza un nombre sustituido con --wrap si nadie carga su version de la biblioteca C (ver ps4-kit.cmake).
grep -q "undefined=getaddrinfo" platform/ps4/eboot/CMakeLists.txt ||
	echo 'target_link_options(godot PRIVATE --undefined=getaddrinfo)' >> platform/ps4/eboot/CMakeLists.txt
platform/ps4/build.sh template_release debug_symbols=no progress=no || {
	tail -c 1500 bin/ps4/build-template_release.build.log >&2
	exit 1
}
cp bin/ps4/template_release/eboot.bin "$SALIDA/eboot.bin"
