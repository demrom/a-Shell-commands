# GNU Make 4.4.1 for the a-Shell process overlay

Build this as a standalone pkg module, not an app-bundled executable. Use the GNU [`make-4.4.1.tar.lz`](https://ftp.gnu.org/gnu/make/make-4.4.1.tar.lz) archive (SHA-256 `8814ba072182b605d156d7589c19a43b89fc58ea479b9355146160946f8cf6e9`), WASI SDK 34, Binaryen 133, and the a-Shell overlay with registered spawn on both engines. Use the Gnulib `libcoreutils.a` produced by the GNU Coreutils 9.12 WASI build in this directory; this supplies a real `mkstemp` and its link dependencies, not a replacement for process calls.

The patch sizes a synthetic `dirent` by offset and name length, uses WASI's two-argument `main` with `environ`, and leaves PATH lookup to `posix_spawnp` instead of prechecking execute bits on a-Shell's native command markers. The latter are not host executables. The port retains `USE_POSIX_SPAWN`; the `vfork` path in `src/job.c` is excluded by that configuration. Optional dynamic loading and the recursive FIFO jobserver are off. `dup` is not configured: the SDK archive member for it also defines `dup2`, which the overlay owns. `bsd_signal` maps to the overlay's `signal`.

From a clean, extracted archive, apply `patch -F 0 -p1 < "$recipe/patches/gnu-make-wasi.patch"`. Run the following from an empty out-of-tree build directory. Set `source` to the patched source directory; set `recipe`, `overlay`, `sdk`, and `gnulib` to the absolute paths to this recipe directory, a-Shell's `wasm-process` source, the SDK, and the built `libcoreutils.a`. Use the actual shell's process overlay ABI, not a generic WASI shim.

```sh
cc="$sdk/bin/clang"
flags="-I$overlay/include -D_WASI_EMULATED_SIGNAL -D_WASI_EMULATED_GETPID -D_WASI_EMULATED_PROCESS_CLOCKS -D_WASI_EMULATED_MMAN -Dbsd_signal=signal"
for unit in resources cwd process signals fork; do
    "$cc" --target=wasm32-unknown-wasip1 -O2 -std=c17 -D_DEFAULT_SOURCE -D_WASI_EMULATED_PROCESS_CLOCKS \
        -I "$overlay/include" -DASHELL_WASI_IMAGE_EXEC -DASHELL_WASI_IMAGE_SPAWN \
        -c "$overlay/$unit.c" -o "$unit.o"
done
"$sdk/bin/llvm-ar" rcs overlay.a resources.o cwd.o process.o signals.o fork.o
"$cc" -I "$overlay/include" -Oz -c "$overlay/accounts.c" -o accounts.o
libs="$PWD/overlay.a $gnulib $PWD/accounts.o -lwasi-emulated-getpid -lwasi-emulated-signal -lwasi-emulated-process-clocks -lwasi-emulated-mman"
ac_cv_func_dup=no CC="$cc" AR="$sdk/bin/llvm-ar" RANLIB="$sdk/bin/llvm-ranlib" CPPFLAGS="$flags" LIBS="$libs" \
    LDFLAGS='-Wl,--wrap=chdir,--wrap=__wasilibc_find_relpath,--wrap=__wasilibc_find_relpath_alloc' \
    "$source/configure" --host=wasm32-unknown-wasi --enable-posix-spawn --disable-job-server --disable-load --disable-nls --without-guile
```

Verify `#define HAVE_MKSTEMP 1` and `#define USE_POSIX_SPAWN 1` in `src/config.h`. Supply the SDK's missing `mkstemp` declaration **only** at compile time; configure's link probe has its own declaration.

```sh
printf 'int mkstemp(char *);\n' > gnulib-mkstemp.h
gmake -j2 CPPFLAGS="$flags -include $PWD/gnulib-mkstemp.h"
wasm-opt make -O2 --strip-debug -o gnu-make.wasm
wasm-tools validate gnu-make.wasm
wasm-tools print gnu-make.wasm | grep -E 'import "ashell_v1" "process_(spawn_at|spawn|wait)"'
uv run "$recipe/build.py" pack-wasm gnu-make.wasm --name gnu-make --source "$catalog" --provenance "$pins"
```

Keep the Make archive, portability patch, license, and matching overlay and Gnulib sources with any distributed package. Set `pins` to a JSON file recording their versions and hashes. Validate execution through the a-Shell `tests/process-api/check.sh gnu-make` row on `wasm` and `wasmkit`; the package receipt only verifies bytes.
