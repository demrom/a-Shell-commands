# Sourced by build/gnu-env/build.sh.
program=timeout
coreutils_target=src/timeout
overlay_commit=1e964c22f7b017c0b695c5fbfc43959174819c93
opt_flags+=(--asyncify --pass-arg=asyncify-imports@ashell_v1.process_fork)
extra_sources+=(-C "$profile_dir" fork-profile)

finish_payload() {
    # Asyncify suspends fork, but the worker also needs the indexed snapshot exports.
    CARGO_TARGET_DIR="$work/fork-profile-target" rustup run 1.96.1 cargo run --locked --release \
        --manifest-path "$profile_dir/fork-profile/Cargo.toml" -- "$work/$asset" "$work/indexed.wasm"
    mv -- "$work/indexed.wasm" "$work/$asset"
}
