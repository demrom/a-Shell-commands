# Sourced by build/gnu-env/build.sh.
program=nohup
# Run the guest directly so nohup can redirect the terminal before WASI image replacement.
coreutils_target=src/nohup
overlay_commit=e90d0e6b9fd53290e362bb3423307d6e7f65d911
overlay_units+=(resources cwd)
overlay_flags+=(-D_DEFAULT_SOURCE -D_WASI_EMULATED_PROCESS_CLOCKS -DASHELL_WASI_IMAGE_EXEC)
ldflags+=(-Wl,--wrap=chdir,--wrap=__wasilibc_find_relpath,--wrap=__wasilibc_find_relpath_alloc)
