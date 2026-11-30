# Sourced by build/gnu-env/build.sh.
program=make
worker_entry=1
coreutils_target=lib/libcoreutils.a
# The later overlay exposes spawn signal masks but rejects them for native
# children. With this pin Make's configure selects ordinary native spawn.
overlay_commit=c6ee6c379b6db613f956b280f990173814dff0e2
overlay_units+=(resources cwd)
overlay_flags+=(-D_DEFAULT_SOURCE -D_WASI_EMULATED_PROCESS_CLOCKS -DASHELL_WASI_IMAGE_EXEC -DASHELL_WASI_IMAGE_SPAWN)
ldflags+=(-Wl,--wrap=chdir,--wrap=__wasilibc_find_relpath,--wrap=__wasilibc_find_relpath_alloc)
opt_flags+=(--strip-debug)

build_payload() {
    local gnulib="$PWD/lib/libcoreutils.a"
    local make_source="$work/make-4.4.1"
    local make_archive="$work/make-4.4.1.tar.lz"
    # The process archive already contains accounts.o.
    local libs="$work/libashell-process.a $gnulib -lwasi-emulated-getpid -lwasi-emulated-signal -lwasi-emulated-process-clocks -lwasi-emulated-mman"
    download https://ftp.gnu.org/gnu/make/make-4.4.1.tar.lz "$make_archive" \
        8814ba072182b605d156d7589c19a43b89fc58ea479b9355146160946f8cf6e9
    tar --lzip -xf "$make_archive" -C "$work"
    patch -d "$make_source" -F 0 -p1 <"$profile_dir/gnu-make-wasi.patch"
    mkdir "$work/make-build"
    cd "$work/make-build"
    # The SDK archive member for dup also defines dup2, which the overlay owns.
    ac_cv_func_dup=no CC="${cc[*]}" AR="$sdk/bin/llvm-ar" RANLIB="$sdk/bin/llvm-ranlib" \
        CPPFLAGS="${cppflags[*]} -Dbsd_signal=signal" CFLAGS="-O2 -g0 -ffile-prefix-map=$work=/build" \
        LIBS="$libs" LDFLAGS="${ldflags[*]}" \
        "$make_source/configure" --host=wasm32-unknown-wasi --enable-posix-spawn \
        --disable-job-server --disable-load --disable-nls --without-guile
    grep -Fx '#define HAVE_MKSTEMP 1' src/config.h
    grep -Fx '#define USE_POSIX_SPAWN 1' src/config.h
    # Configure has its own declaration for the link probe; the SDK omits it.
    printf 'int mkstemp(char *);\n' >gnulib-mkstemp.h
    make -j2 CPPFLAGS="${cppflags[*]} -Dbsd_signal=signal -include $PWD/gnulib-mkstemp.h"
    payload="$PWD/make"
    extra_sources+=(-C "$work" make-4.4.1.tar.lz -C "$profile_dir" gnu-make-wasi.patch)
}
