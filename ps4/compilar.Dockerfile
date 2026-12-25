# Compila el port de Godot para PS4. Corre nativo tanto en x86_64 como en ARM (Apple Silicon).
FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl gnupg git python3 python3-venv \
      cmake ninja-build glslang-tools pkg-config bison flex xz-utils make file \
 && curl -fsSL https://apt.llvm.org/llvm-snapshot.gpg.key -o /etc/apt/trusted.gpg.d/llvm.asc \
 && echo "deb http://apt.llvm.org/trixie/ llvm-toolchain-trixie-21 main" > /etc/apt/sources.list.d/llvm.list \
 && apt-get update && apt-get install -y --no-install-recommends clang-21 lld-21 llvm-21 && rm -rf /var/lib/apt/lists/*
RUN python3 -m venv /opt/mesa && /opt/mesa/bin/pip install -q "meson>=1.4" mako pyyaml packaging scons
# ld.lld 12 y create-fself de PacBrew son x86_64: con estas bibliotecas corren emulados en ARM.
RUN dpkg --add-architecture amd64 && apt-get update && apt-get install -y --no-install-recommends \
      libc6:amd64 libstdc++6:amd64 zlib1g:amd64 libxml2:amd64 libtinfo6:amd64 && rm -rf /var/lib/apt/lists/*
