#!/usr/bin/env bash
# Build every pin even when another package fails; leave the job red on failure.
set -eu
if [ "$#" -ne 2 ]; then
  echo "Usage: $0 CATALOG_DIRECTORY BUILD_CACHE_DIRECTORY" >&2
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
    --name "rust-$binary" --source "$catalog" --cache "$cache" "$@" || status=1
}

build numbat-cli 1.24.0 numbat
build sd 1.0.0 sd
build ast-grep 0.51.3 ast-grep
build coreutils 0.13.0 coreutils --no-default-features --features feat_wasm
exit "$status"
