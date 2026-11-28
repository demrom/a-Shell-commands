#!/usr/bin/env bash
# Build every requested pin even when another package fails; return nonzero on failure.
set -eu
if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
  echo "Usage: $0 CATALOG_DIRECTORY BUILD_CACHE_DIRECTORY [supported|ast-grep|rga|rga-rg]" >&2
  exit 2
fi
builder="$(dirname "$0")/build.py"
catalog=$1
cache=$2
status=0

build() {
  local crate=$1 version=$2 binary=$3
  shift 3
  uv run "$builder" "$crate" --version "$version" --bin "$binary" \
    --name "${PACKAGE_NAME:-rust-$binary}" --source "$catalog" --cache "$cache" "$@" || status=1
}

case ${3:-supported} in
  supported)
    build numbat-cli 1.24.0 numbat
    build sd 1.0.0 sd
    build coreutils 0.13.0 coreutils --no-default-features --features feat_wasm
    ;;
  ast-grep)
    # Explicit probe: the upstream CLI does not currently compile for WASI.
    build ast-grep 0.51.3 ast-grep
    ;;
  rga|rga-rg)
    recipe_dir="$(cd "$(dirname "$0")" && pwd)"
    ASHELL_WASI_PROCESS_RS="$recipe_dir/ashell-process.rs"
    export ASHELL_WASI_PROCESS_RS
    build ripgrep 14.1.1 rg
    if [ "$3" = rga ]; then
      PACKAGE_NAME=rga build ripgrep_all 0.10.10 rga
      PACKAGE_NAME=rga-preproc build ripgrep_all 0.10.10 rga-preproc
      if [ "$status" -eq 0 ]; then
        sources="$catalog/sources"
        mkdir -p "$sources/patches"
        curl -fsSL --retry 3 https://static.crates.io/crates/ripgrep_all/ripgrep_all-0.10.10.crate \
          -o "$sources/ripgrep_all-0.10.10.crate"
        printf '%s  %s\n' 82dfca7bee7b395584ed1aeb79e0cea267e482c848dfbafcf9013f79e8846114 \
          "$sources/ripgrep_all-0.10.10.crate" | sha256sum -c
        cp "$recipe_dir/patches/ripgrep_all-0.10.10.patch" \
          "$recipe_dir/patches/ripgrep-14.1.1.patch" "$sources/patches/"
        cp "$ASHELL_WASI_PROCESS_RS" "$recipe_dir/build.py" "$recipe_dir/catalog.sh" \
          "$recipe_dir/rust-toolchain-version" "$sources/"
      fi
    fi
    ;;
  *) echo "Unknown catalog target: $3" >&2; exit 2 ;;
esac
exit "$status"
