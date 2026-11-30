#!/usr/bin/env bash
# Build a GNU command for the a-Shell WebView process API on x86-64 Linux.
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 || $(uname -s) != Linux || $(uname -m) != x86_64 ]]; then
    echo "Usage (x86-64 Linux): $0 OUTPUT_DIRECTORY [PROFILE]" >&2
    exit 2
fi
recipe=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)

# With no profile, keep building the original env guest.
program='env'
coreutils_target=src/env
overlay_commit=7cee4ec8df11cfe0210ecafd1c42f60e7b5efefb
overlay_units=(process signals fork accounts)
overlay_flags=()
ldflags=('-Wl,--export-if-defined=__stack_pointer')
opt_flags=(-O2)
extra_sources=()
worker_entry=0
profile_dir=
if [[ $# == 2 ]]; then
    profile_dir=$(cd -- "$(dirname -- "$2")" && pwd -P)
    # shellcheck source=/dev/null
    source "$profile_dir/$(basename -- "$2")"
fi

mkdir -p -- "$1"
output=$(cd -- "$1" && pwd -P)
work=$(mktemp -d)
trap 'rm -rf -- "${work:?}"' EXIT
work=$(cd -- "$work" && pwd -P)
if [[ "$work:$recipe:$profile_dir" =~ [[:space:]] ]]; then
    echo "The temporary and recipe directories must not contain whitespace" >&2
    exit 2
fi

download() {
    curl --fail --silent --show-error --location --retry 3 "$1" -o "$2"
    printf '%s  %s\n' "$3" "$2" | sha256sum --check
}

cd "$work"
download https://ftp.gnu.org/gnu/coreutils/coreutils-9.12.tar.xz coreutils-9.12.tar.xz \
    a480198559733e9b3da999e90543ac6f888a2caa544d8d664c5a1f17e528e210
download https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-34/wasi-sdk-34.0-x86_64-linux.tar.gz wasi-sdk.tar.gz \
    b761e3a0721dbae9c09a0059e5fdb2bf917d1b4a8a7b430fb3b5aafb0984b2c4
download https://github.com/WebAssembly/binaryen/releases/download/version_133/binaryen-version_133-x86_64-linux.tar.gz binaryen.tar.gz \
    2dc9c7813f5375db93d96ead4b78222fcc3e2677bbb832297af4797782a37489
mkdir sdk binaryen
tar -xJf coreutils-9.12.tar.xz
tar -xzf wasi-sdk.tar.gz --strip-components=1 -C sdk
tar -xzf binaryen.tar.gz --strip-components=1 -C binaryen

git init -q overlay
git -C overlay remote add origin https://github.com/demrom/a-shell.git
git -C overlay sparse-checkout set --no-cone '/LICENSE' '/wasm-process/'
git -C overlay fetch --depth=1 --filter=blob:none origin "$overlay_commit"
git -C overlay checkout -q --detach "$overlay_commit"

export LC_ALL=C SOURCE_DATE_EPOCH=0
source="$work/coreutils-9.12"
sdk="$work/sdk"
overlay="$work/overlay/wasm-process"
cc=("$sdk/bin/clang" --target=wasm32-unknown-wasip1 "--sysroot=$sdk/share/wasi-sysroot")
cppflags=("-I$overlay/include" -D_WASI_EMULATED_SIGNAL -D_WASI_EMULATED_GETPID
    -D_WASI_EMULATED_MMAN -D_WASI_EMULATED_PROCESS_CLOCKS)
overlay_objects=()
for stem in "${overlay_units[@]}"; do
    "${cc[@]}" -O2 -std=c17 -Wall -Wextra -Werror -I "$overlay/include" "${overlay_flags[@]}" \
        -c "$overlay/$stem.c" -o "$work/$stem.o"
    overlay_objects+=("$work/$stem.o")
done
"$sdk/bin/llvm-ar" rcs "$work/libashell-process.a" "${overlay_objects[@]}"

mkdir build
cd build
# Gnulib's secure-exec probe accepts the admitted worker's exit 127 for a file without a shebang.
gl_cv_func_posix_spawnp_secure_exec=yes \
    CC="${cc[*]}" AR="$sdk/bin/llvm-ar" RANLIB="$sdk/bin/llvm-ranlib" CPPFLAGS="${cppflags[*]}" \
    CFLAGS="-O2 -g0 -ffile-prefix-map=$work=/build" \
    LDFLAGS="${ldflags[*]}" \
    LIBS="$work/libashell-process.a -lwasi-emulated-signal -lwasi-emulated-getpid -lwasi-emulated-mman -lwasi-emulated-process-clocks -lsetjmp" \
    "$source/configure" --host=wasm32-unknown-wasi --build="$("$source/build-aux/config.guess")" \
    --disable-nls --disable-threads --disable-acl --disable-xattr --disable-libcap --without-selinux \
    --without-libgmp

# A selective Automake target does not generate Gnulib's headers for us.
make -j2 -f Makefile -f - ashell-built-sources <<'MAKE'
.PHONY: ashell-built-sources
ashell-built-sources: $(BUILT_SOURCES)
MAKE
for header in dirent.h langinfo.h locale.h signal.h spawn.h sys/wait.h unistd.h; do
    if [[ ! -s "lib/$header" ]]; then
        echo "Missing generated Gnulib header: $header" >&2
        exit 1
    fi
done
"${cc[@]}" -O2 -std=c17 -Wall -Wextra -Werror "${cppflags[@]}" -I "$PWD/lib" -I "$source/lib" \
    -c "$recipe/gnulib-wasi.c" -o "$work/gnulib-wasi.o"

# Omit unavailable backends and use the WASI compatibility object.
make -j2 -f - -f Makefile ASHELL_GNULIB_HEADER="$recipe/gnulib-wasi.h" \
    ASHELL_GNULIB_OBJECT="$work/gnulib-wasi.o" "$coreutils_target" <<'MAKE'
ashell_unused = mountlist savedir unlinkdir getaddrinfo getgroups getugroups
ashell_replaced = getdtablesize getlocalename_l-unsafe
override lib_libcoreutils_a_OBJECTS = $(filter-out $(addprefix lib/libcoreutils_a-,$(addsuffix .$(OBJEXT),$(ashell_unused) $(ashell_replaced))),$(am_lib_libcoreutils_a_OBJECTS)) $(ASHELL_GNULIB_OBJECT)
lib/libcoreutils_a-opendirat.o lib/libcoreutils_a-fts.o lib/libcoreutils_a-backupfile.o: CPPFLAGS += -DASHELL_GNULIB_OPENDIRAT -include $(ASHELL_GNULIB_HEADER)
lib/libcoreutils_a-time_rz.o lib/libcoreutils_a-mktime.o: CPPFLAGS += -include $(ASHELL_GNULIB_HEADER)
MAKE

payload="$coreutils_target"
if declare -F build_payload >/dev/null; then
    build_payload
fi
wasm_opt="$work/binaryen/bin/wasm-opt"
asset="gnu-$program.wasm"
"$wasm_opt" "$payload" "${opt_flags[@]}" -o "$work/$asset"
if declare -F finish_payload >/dev/null; then
    finish_payload
fi
outputs=("$asset")
if [[ "$worker_entry" == 1 ]]; then
    # The WebView guest has registered spawn but only a worker has typed exec.
    "${cc[@]}" -O2 -std=c17 -Wall -Wextra -Werror "${cppflags[@]}" \
        -D_DEFAULT_SOURCE -DASHELL_WASI_IMAGE_SPAWN \
        "$recipe/worker-entry.c" "$overlay/process.c" "$work/libashell-process.a" \
        -o "$work/worker-entry.wasm"
    launcher="gnu-$program-worker.wasm"
    "$wasm_opt" "$work/worker-entry.wasm" -O2 -o "$work/$launcher"
    outputs+=("$launcher")
    extra_sources+=(-C "$recipe" worker-entry.c)
fi

git -C "$work/overlay" archive --format=tar "$overlay_commit" LICENSE wasm-process >"$work/ashell-overlay.tar"
if [[ -n "$profile_dir" ]]; then
    extra_sources+=(-C "$profile_dir" "$(basename -- "$2")")
fi
bundle="gnu-$program-source.tar.gz"
tar -czf "$work/$bundle" \
    -C "$work" coreutils-9.12.tar.xz ashell-overlay.tar \
    -C "$recipe" build.sh gnulib-wasi.c gnulib-wasi.h "${extra_sources[@]}"
for item in "${outputs[@]}" "$bundle"; do
    mv -- "$work/$item" "$output/"
done
cd "$output"
sha256sum "${outputs[@]}"
