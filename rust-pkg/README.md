# Rust CLI packages for a-Shell

The [WASM pkg workflow](../.github/workflows/wasm-pkg.yml) builds pinned Rust crates for `wasm32-wasip1` on a fresh Linux runner. `catalog.sh` is the batch entry point; `build.py`, ported from a-Shell commit `425fef598`, is the single-package entry point. Cargo uses the published lockfile and the pinned Rust toolchain. The `feat_wasm` feature selects the upstream WASI subset of uutils coreutils; it does not provide every native applet.

The workflow uploads a stock pkg catalog (`list`, `packages/`, `artifacts/`, and `receipts/`) on success. Each receipt records payload size and SHA-256. To verify reproducibility, rerun the same commit and compare the extracted catalogs. Build time and log paths are diagnostics, not catalog content.

| Package | WASI scope |
| --- | --- |
| `rust-numbat` | Expression and script modes; no Rustyline editing, live exchange-rate fetching, or plotting. |
| `rust-sd` | Regex and literal replacement with buffered WASI file I/O. |
| `rust-coreutils` | The upstream `feat_wasm` multicall set. |
| `rust-ast-grep` | Not published. [Pinned compiler probe](https://github.com/demrom/a-Shell-commands/actions/runs/45946705241) failed in `crossterm 0.29.0`: `E0432 unresolved import sys::position` and `E0425 cannot find function enable_raw_mode in module sys`. The CLI unconditionally pulls in terminal handling, LSP and dynamic loading. `wasm32-wasip1-threads` still has `target_os = "wasi"` and does not supply Crossterm's terminal backend. Prefer an iOS-native port for the existing CLI, or an upstream noninteractive WASI feature that gates these dependencies. |

Use `probe_ast_grep: true` on a manual workflow dispatch to retry that build. It reports failure and uploads the compiler log if the pinned CLI still cannot compile. The batch entry point accepts `ast-grep` as its optional third argument for the same probe.

Download the catalog artifact from the fork, then serve the extracted directory over HTTP. For Simulator, bind locally; a physical phone needs a reachable address. No release, public server, or app change is needed.

```sh
gh run download RUN_ID -R demrom/a-Shell-commands -n wasm-pkg-COMMIT-ATTEMPT -D catalog
python3 -m http.server 8793 --bind 127.0.0.1 --directory catalog
```

In a-Shell mini or full with WasmKit:

```sh
export PKG_SERVER=http://127.0.0.1:8793
pkg install rust-sd
printf 'alpha beta\n' | rust-sd beta gamma
pkg remove rust-sd
```

The `rust-` prefix avoids native commands. The installer checks the WASM hash, installs an explicit `wasmkit` launcher, and writes a stock pkg removal receipt. For an upgrade, run `pkg remove` before installing changed bytes. Check the command itself after installation: stock `pkg` can print `Done` even when a package installer returns a failure.

To build one package locally with the pinned toolchain and target already installed:

```sh
uv run rust-pkg/build.py sd --version 1.0.0 --bin sd --name rust-sd --source /tmp/wasm-pkg-catalog
```

`--git` takes a public repository and a full commit SHA as `--version`. An optional `--server` fixes the download base URL; by default the installer uses `PKG_SERVER` so the catalog can be relocated. Other build languages can emit the same pkg layout without changing the app.

The sd patch replaces mmap with buffered I/O only on WASI and retains the original temporary-file replacement path. WASI Preview 1 lacks chmod: that replacement uses the host's default permissions, not the original file mode. WASI catalog entries target files, stdio and CPU workloads; do not infer network, process creation, or threading support from a successful compile.

## GNU coreutils process preview

Push the owned `ci/wasm-pkg-gnu-process` ref to run the same WASM pkg workflow, with `process-overlay-version` pinning the full reviewed `demrom/a-shell` CI commit that contains `wasm-process/`. It builds unmodified GNU coreutils 9.12 sources with pinned WASI SDK 34 and Binaryen 133 and uses the same catalog writer and installer as Rust. Catalog names are `gnu-ls`, `gnu-sort`, `gnu-env` and `gnu-timeout`. The GPL utilities stay in this artifact; none is bundled with the app or published in a release. The artifact's `sources/` directory contains the pinned upstream archive and COPYING, the exact BSD-licensed overlay and its LICENSE, and the build recipe. Roll back by running `pkg remove` for each installed name. Re-run with the same input and compare the catalog receipts and WASM bytes.

The GNU coreutils build uses `rust-pkg/gnulib-wasi.c` only in the package's private archive. It uses wasi-libc's locale names and UTC-only time handling, and does not invent a POSIX file-descriptor limit. The selected targets link without Gnulib's unrelated mount, account and networking fallback objects. The build retains `ls`'s error recovery by translating SDK `setjmp` exceptions to the current WebAssembly encoding, and uses Asyncify only for `timeout`'s `fork`/`exec` path. Use the process-aware `wasm` or `wasmkit` in a-Shell; the legacy `wasm3` engine does not implement these imports.

## GNU Bash process preview

The `ci/wasm-pkg-bash` ref selects `rust-pkg/gnu-bash.sh` in the same workflow. Its single build entry point is `bash rust-pkg/gnu-bash.sh CATALOG WORK_DIRECTORY APP_OVERLAY_DIRECTORY APP_OVERLAY_COMMIT` with absolute paths, WASI SDK 34 via `WASI_SDK_PATH`, and Binaryen 133 via `WASM_OPT`. Use a clean `wasm-process/` at the commit in `process-overlay-version`. Reruns use a new build directory, recheck the cached release archive and write the catalog through the same digest-addressed packer. Roll back an install with `pkg remove bash`.

The lane builds the pinned GNU Bash 5.3 archive out of tree and compares all extracted sources with a fresh copy before packing. Its cross-build choices are SDK 34's allocating `getcwd` and plain SJLJ (not `sigsetjmp`), two forced standard/upstream header sets for the fallback objects, and the shared opt-in WASI CRT entry for commands whose `main` takes `envp`. No Bash source or process calls are replaced. Compile guest objects with `-fsanitize-coverage=trace-pc` and the shared overlay with `ASHELL_WASI_SIGNAL_SAFEPOINTS` for directed INT and TERM; the overlay itself is not instrumented. Binaryen `-O2` before Asyncify keeps the interpreter frames within WasmKit's limit. The standard-EH fork profile runs Asyncify before EH translation, as described in [fork-profile/README.md](fork-profile/README.md). All GPL payloads and corresponding source stay in the package catalog, not the app bundle. This build enables job control and leaves Readline disabled. Qualify `set -m`, Ctrl-Z, `bg`, and `fg` against the matching process-aware runtime; the configure option alone does not establish terminal behavior.

From the corresponding source archive, stage the untouched `tests/posixpat.tests` and `tests/posixpat.right` in a fresh receipts directory for each engine. Run `dash bash-accept.sh wasm PATH_TO_INSTALLED_BASH` and `dash bash-accept.sh wasmkit PATH_TO_INSTALLED_BASH` with an external watchdog. Compare the package payload SHA-256 with the receipt before the matrix. Copy each engine's receipts to the host and run `sh bash-accept.sh --check` from that directory to assert exact stdout, stderr and statuses. A native Bash run checks the oracles only; it does not qualify an interpreter or worker.

`build.py pack-wasm MODULE --name NAME --source CATALOG --provenance PINS.json` takes a prebuilt core module and appends it to the same catalog. It computes SHA-256 and size itself. The provenance object records build inputs, not evidence of runtime behavior.

## Opt-in fork snapshot profile

After the pinned Binaryen 133 pass (`--asyncify --pass-arg=asyncify-imports@ashell_v1.process_fork`), run `cargo run --locked --manifest-path rust-pkg/fork-profile/Cargo.toml -- ASYNCIFIED.wasm INDEXED.wasm`. This emits stable `__ashell_fork_v1_` exports for one memory, numeric mutable globals, funcref tables, and the functions those tables can reference, including imports. It moves an optional core start function to an explicit export: a compatible loader must call it on the original launch, never while restoring the child. The pass leaves code and original export indexes unchanged. Run `bash rust-pkg/fork-profile/check.sh PRODUCER F1.wasm F2.wasm F3.wasm F4.wasm` with `wasm-tools` 1.263.0 to record and compare the fixture hashes.

This initial profile requires single-threaded Preview 1, one unshared wasm32 memory with an initial size at most 32 MiB, numeric frames, i32/i64 mutable globals, and no imported store resources or passive segments. Zsh's `--numeric-eh` profile allows numeric exception tags but rejects imported tags, reference payloads, reference catches and `throw_ref`. GNU Bash opts into the separate immediate-rethrow rule documented above. Runtime growth must be checked again when capturing. Names and signatures do not authenticate Asyncify or prove that a module can resume: use only output from the pinned producer and bind the final module digest to trusted launch metadata. Do not use this output with an older loader or publish it in the stock catalog until both deployed engines restore it. Regular package builds are unchanged. To discard the opt-in transform, use the original Asyncified module; the command does not overwrite it.

## Zsh process preview

The `ci/wasm-pkg-zsh` branch builds Zsh with `rust-pkg/zsh.sh` and appends GNU Bash to the same catalog using `rust-pkg/gnu-bash.sh`. It builds the pinned, unmodified Zsh and ncurses releases against `process-overlay-version`. Binaryen emulates C function-pointer casts before Asyncify so ZLE can call completion hooks with the WASM ABI; the indexed snapshot profile runs afterward. The catalog includes the license notices, not the upstream function trees. Build success only proves an artifact exists; do not publish a package until both process-aware engines pass. Remove an installed preview with `pkg remove zsh`.

On Simulator, also run `dash accept-zsh-startup.sh wasm /absolute/path/to/zsh.wasm` and repeat with `wasmkit`, in separate fresh directories. Keep the app's `TERMINFO` directory available: the interactive terminfo lookup can exceed the WASI linker's default 64 KiB stack, and a fallback lookup without that preopen can hide the crash. This smoke test checks startup and does not qualify live ZLE editing or job control. With the Simulator's main app terminal focused and its WebView loaded, run `bash rust-pkg/accept-zsh-zle.sh SIMULATOR BUNDLE wasm ZSH.wasm RECEIPTS` and repeat with `wasmkit` in a fresh receipts directory. It edits a line with arrow and Backspace key events and checks the exact result, shell status, and stderr.

Use `dash accept-zsh.sh wasm /absolute/path/to/zsh.wasm` from a fresh results directory on a process-aware a-Shell build. Repeat with `wasmkit` in a separate directory. The runner expects Zsh 5.9.2 and records stdout, stderr, and exit status for each `zsh -c` case, including exec replacement with a nonzero exit status. A desktop Zsh can check the fixture but cannot qualify either a-Shell engine. Interactive ZLE and foreground job control need a separate terminal check; this runner does not claim either.
