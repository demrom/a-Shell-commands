# WASM CLI packages for a-Shell

The [WASM pkg workflow](../.github/workflows/wasm-pkg.yml) builds pinned Rust crates and Go modules for WASI Preview 1 on a fresh Linux runner. `catalog.sh` is the batch entry point; `build.py`, ported from a-Shell commit `425fef598`, is the single-package entry point. Cargo uses the published lockfile and pinned Rust toolchain. Go uses the checksum-verified module version, upstream `go.mod` and `go.sum`, and pinned toolchain (`GOOS=wasip1 GOARCH=wasm CGO_ENABLED=0`). The `feat_wasm` feature selects the upstream WASI subset of uutils coreutils; it does not provide every native applet.

The workflow uploads a stock pkg catalog (`list`, `packages/`, `artifacts/`, and `receipts/`) on success. Each receipt records payload size and SHA-256. To verify reproducibility, download the first catalog before rerunning the same commit, then download the next attempt's catalog. Compare `receipts/rust-coreutils.json` and independently hash the referenced `.wasm` in both catalogs. Build time and log paths are diagnostics, not catalog content.

`uucore` 0.13.0 emits WASI locale match arms in filesystem iteration order, which can reorder compiled locale data between runner filesystems. The `rust-coreutils` build sorts the locale files before embedding them; it retains all translations. The dependency patch is applied in a private Cargo registry so the published lockfile and other packages' Cargo caches are unchanged.

| Package | WASI scope |
| --- | --- |
| `rust-numbat` | Expression and script modes; no Rustyline editing, live exchange-rate fetching, or plotting. |
| `rust-sd` | Regex and literal replacement with buffered WASI file I/O. |
| `rust-coreutils` | The upstream `feat_wasm` multicall set. |
| `go-yq` | Queries and edits on local files; no network access. |
| `go-fq` | Batch decoding and queries. The pinned Readline dependency has no WASI platform file; the catalog supplies one for non-TTY streams. No terminal editing, resize events, or Unix job control. |
| `go-betterleaks` | File-backed scans with `--regex-engine stdlib`. Git subprocesses and live-provider validation need native execution and networking. |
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

The `rust-` and `go-` prefixes avoid native commands. The installer checks the WASM hash, installs an explicit `wasmkit` launcher, and writes a stock pkg removal receipt. For an upgrade, run `pkg remove` before installing changed bytes. Check the command itself after installation: stock `pkg` can print `Done` even when a package installer returns a failure.

To build one package locally with the pinned toolchain and target already installed:

```sh
uv run rust-pkg/build.py sd --version 1.0.0 --bin sd --name rust-sd --source /tmp/wasm-pkg-catalog
uv run rust-pkg/build.py github.com/mikefarah/yq/v4 --go --version v4.54.3 --name go-yq --source /tmp/wasm-pkg-catalog
```

For Rust, `--git` takes a public repository and a full commit SHA as `--version`. An optional `--server` fixes the download base URL; by default the installer uses `PKG_SERVER` so the catalog can be relocated.

In a disposable a-Shell app container, copy `accept.sh` to Documents and run `dash accept.sh CATALOG_URL yq fq betterleaks` in the terminal. Set `WASM_PKG_ENGINE=wasm` for a separate WebView check after the terminal has loaded. On Simulator, only one app listening on the shared WebView WASM server port can serve that runtime; a port conflict is not a package failure. Go goroutines share one WASI thread; they do not provide OS thread parallelism.

The sd patch replaces mmap with buffered I/O only on WASI and retains the original temporary-file replacement path. WASI Preview 1 lacks chmod: that replacement uses the host's default permissions, not the original file mode. WASI catalog entries target files, stdio and CPU workloads; do not infer network, process creation, or threading support from a successful compile.
