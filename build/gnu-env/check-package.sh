#!/usr/bin/env bash
# Exercise a catalog installer with a local asset mirror and an isolated HOME.
set -euo pipefail
if [[ $# != 2 ]]; then
    echo "Usage: $0 NAME ASSET_DIRECTORY" >&2
    exit 2
fi
name=$1
assets=$(cd -- "$2" && pwd -P)
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf -- "${work:?}"' EXIT
export HOME="$work/home" PKG_SERVER="file://$repo" PKG_ASSET_SERVER="file://$assets"
mkdir -p "$HOME/tmp" "$work/bin" "$work/bad-assets" "$work/bad-catalog/uninstall"
export APPDIR="$work" PATH="$work/bin:$PATH"
for command in curl grep chmod sh rm; do
    ln -s "$(command -v "$command")" "$APPDIR/bin/$command"
done

# Ubuntu has sha256sum; a-Shell's installer calls its sha256 command.
cat >"$work/bin/sha256" <<'SH'
#!/bin/sh
checksum=$(sha256sum "$1") || exit
printf '%s\n' "${checksum%% *}"
SH
# Capture the engine invocation; this does not emulate the WebView runtime.
cat >"$work/bin/wasm" <<'SH'
#!/bin/sh
printf '<%s>\n' "$@"
SH
chmod +x "$work/bin/sha256" "$work/bin/wasm"

install_package() { sh "$repo/packages/$name"; }
bin="$HOME/Documents/bin/$name"
receipt="$HOME/Documents/.pkg/$name"
launcher="$name-worker.wasm"
check_empty() { test ! -e "$bin" && test ! -e "$bin.wasm" && test ! -e "$bin-worker.wasm" && test ! -e "$receipt"; }

printf 'not a Wasm guest\n' >"$work/bad-assets/$name.wasm"
if PKG_ASSET_SERVER="file://$work/bad-assets" install_package >"$work/bad.log" 2>&1; then exit 1; fi
grep -F 'WASM SHA-256 mismatch' "$work/bad.log"
check_empty
if [[ -f "$assets/$launcher" ]]; then
    cp "$assets/$name.wasm" "$work/bad-assets/"
    printf 'not the worker launcher\n' >"$work/bad-assets/$launcher"
    if PKG_ASSET_SERVER="file://$work/bad-assets" install_package >"$work/bad.log" 2>&1; then exit 1; fi
    grep -F 'worker launcher SHA-256 mismatch' "$work/bad.log"
    check_empty
fi
printf 'not the uninstall script\n' >"$work/bad-catalog/uninstall/$name"
if PKG_SERVER="file://$work/bad-catalog" install_package >"$work/bad.log" 2>&1; then exit 1; fi
grep -F 'uninstall SHA-256 mismatch' "$work/bad.log"
check_empty

# A symlink is a conflict even if its target does not exist.
ln -s "$work/missing" "$bin"
if install_package >"$work/bad.log" 2>&1; then exit 1; fi
grep -F 'refusing to replace' "$work/bad.log"
test -L "$bin" && test ! -e "$bin.wasm" && test ! -e "$receipt"
rm -- "$bin"

# Exercise lookup and dispatch through pkg as well as the installer entry point.
sh "$repo/pkg" install "$name"
cmp "$assets/$name.wasm" "$bin.wasm"
cmp "$repo/uninstall/$name" "$receipt"
args=("$bin.wasm" 'a b' '')
if [[ -f "$assets/$launcher" ]]; then
    cmp "$assets/$launcher" "$bin-worker.wasm"
    test -x "$bin.wasm"
    args=("$bin-worker.wasm" "${args[@]}")
fi
printf '<%s>\n' "${args[@]}" >"$work/expected"
"$bin" 'a b' '' >"$work/actual"
cmp "$work/expected" "$work/actual"
install_package | grep -Fx "$name is already installed"
sh "$receipt"
test ! -e "$bin" && test ! -e "$bin.wasm" && test ! -e "$bin-worker.wasm"
# pkg removes the stored uninstall script after running it.
rm -- "$receipt"
check_empty
printf '%s installer PASS\n' "$name"
