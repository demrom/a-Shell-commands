#!/usr/bin/env bash
# Import a pinned upstream WASI command into the existing pkg catalog.
set -euo pipefail
if [ "$#" -ne 1 ]; then
  echo "Usage: $0 CATALOG_DIRECTORY" >&2
  exit 2
fi
catalog=$1
tools_dir=$(dirname "$0")
revision=4e7020840c303923eb1ab846fc446d77be892570
version=0.11.0
payload_sha=f9d99fa45ae12d5b735425e6a32f6ea3cc550095b1e82ec1b770141470278c20
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

fetch() {
  local url=$1 destination=$2 digest=$3
  curl --fail --silent --show-error --location --retry 3 "$url" -o "$destination"
  printf '%s  %s\n' "$digest" "$destination" | shasum -a 256 --check >&2
}

fetch "https://raw.githubusercontent.com/wasilibs/go-shellcheck/$revision/internal/wasm/shellcheck.wasm" \
  "$work/shellcheck.wasm" "$payload_sha"
# Use default validation, without enabling exception handling or tail calls.
wasm-validate "$work/shellcheck.wasm"

fetch "https://github.com/koalaman/shellcheck/archive/refs/tags/v$version.tar.gz" \
  "$work/ShellCheck-$version.tar.gz" 8b07554f92e4fbfc33f1539a1f475f21c6503ceae8f806efcc518b1f529f7102
fetch "https://codeload.github.com/wasilibs/go-shellcheck/tar.gz/$revision" \
  "$work/wasilibs.tar.gz" a1ef92b04f7cc5d707d01380d44bc37414425c2ddb92c28ecfceea7d5021bbb4
# Include the exact ShellCheck source and the WASI distribution's build recipe,
# not its separate Go launcher or a second copy of its compiled guest.
src="$catalog/sources/wasm-shellcheck"
mkdir -p "$src"
cp "$work/ShellCheck-$version.tar.gz" "$src/"
tar -xzf "$work/wasilibs.tar.gz" -C "$src" --strip-components=1 \
  "go-shellcheck-$revision/LICENSE" "go-shellcheck-$revision/buildtools/wasm"
cp "$tools_dir/shellcheck-source.md" "$src/README.md"
uv run "$tools_dir/build.py" shellcheck --version "$version" --bin shellcheck \
  --name wasm-shellcheck --source "$catalog" \
  --prebuilt "$work/shellcheck.wasm" --sha256 "$payload_sha" --engine wasm
