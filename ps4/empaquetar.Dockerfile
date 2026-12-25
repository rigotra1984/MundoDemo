# Empaqueta .pkg con OpenOrbis. Sus herramientas son x86_64: usar con --platform linux/amd64.
FROM debian:bullseye-slim AS ssl
RUN apt-get update && apt-get install -y --no-install-recommends libssl1.1
FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends clang lld make python3 && rm -rf /var/lib/apt/lists/*
# PkgTool es de .NET Core 3, que solo conoce OpenSSL 1.1.
COPY --from=ssl /usr/lib/x86_64-linux-gnu/libssl.so.1.1 /usr/lib/x86_64-linux-gnu/libcrypto.so.1.1 /usr/lib/x86_64-linux-gnu/
ENV OO_PS4_TOOLCHAIN=/oo DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1
