FROM debian:12-slim@sha256:311f7a192fd9a92b165a86b32fa3aae9005b11849bfb1db2d4fd784559ee464f AS build
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
ENV LC_ALL=C.UTF-8 TZ=UTC SOURCE_DATE_EPOCH=1756425600
RUN apt-get update && apt-get install -y --no-install-recommends \
    binaryen build-essential ca-certificates curl git jq unzip xz-utils zstd \
    && dpkg-query -W > /apt-packages.txt && rm -rf /var/lib/apt/lists/*

WORKDIR /ghc
RUN rev=ada3b8fa0f763e4dccb2b1f6bbf2518bff2a7c6e; \
    curl -fLsS --retry 5 "https://gitlab.haskell.org/haskell-wasm/ghc-wasm-meta/-/archive/$rev/ghc-wasm-meta-$rev.tar.gz" -o /tmp/ghc.tar.gz; \
    echo '0004830815f39924d2e29fd8703d27179634b172ea03555e8a720185aa12b781  /tmp/ghc.tar.gz' | sha256sum -c; \
    tar -xzf /tmp/ghc.tar.gz --strip-components=1; \
    ./setup.sh

WORKDIR /shellcheck
RUN curl -fLsS --retry 5 'https://codeload.github.com/koalaman/shellcheck/tar.gz/refs/tags/v0.11.0' -o /tmp/shellcheck.tar.gz; \
    echo '8b07554f92e4fbfc33f1539a1f475f21c6503ceae8f806efcc518b1f529f7102  /tmp/shellcheck.tar.gz' | sha256sum -c; \
    tar -xzf /tmp/shellcheck.tar.gz --strip-components=1; \
    ./striptests; \
    . /root/.ghc-wasm/env; \
    wasm32-wasi-cabal build --jobs=1 --ghc-options=-j1 --allow-newer --index-state=2025-08-29T00:00:00Z shellcheck; \
    mkdir /out; \
    set -- dist-newstyle/build/wasm32-wasi/ghc-*/ShellCheck-*/x/shellcheck/build/shellcheck/shellcheck.wasm; \
    test "$#" -eq 1; \
    sha256sum < "$1" > /out/unoptimized-sha256.txt; \
    /usr/bin/wasm-opt -o /out/shellcheck.wasm --flatten --rereloop --converge -O3 "$1"; \
    wasmtime run /out/shellcheck.wasm --version; \
    cp /apt-packages.txt dist-newstyle/cache/plan.json /out/; \
    sha256sum /out/shellcheck.wasm

FROM scratch
COPY --from=build /out/ /
