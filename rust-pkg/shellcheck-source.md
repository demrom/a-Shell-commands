# Source and license for wasm-shellcheck

The catalog's `wasm-shellcheck` is ShellCheck 0.11.0, licensed under GPL-3.0-or-later. `ShellCheck-0.11.0.tar.gz` contains the upstream source and license. `buildtools/wasm/` and `LICENSE` are from the pinned [wasilibs Go ShellCheck distribution](https://github.com/wasilibs/go-shellcheck/tree/4e7020840c303923eb1ab846fc446d77be892570). Only its GHC-built WASI command is installed, not the Go runtime wrapper. The binary is copied without modification; the catalog does not claim to rebuild it byte-for-byte from Hackage.

- [Exact guest binary](https://raw.githubusercontent.com/wasilibs/go-shellcheck/4e7020840c303923eb1ab846fc446d77be892570/internal/wasm/shellcheck.wasm), SHA-256 `f9d99fa45ae12d5b735425e6a32f6ea3cc550095b1e82ec1b770141470278c20`.
- [ShellCheck release source](https://github.com/koalaman/shellcheck/releases/tag/v0.11.0), archive SHA-256 `8b07554f92e4fbfc33f1539a1f475f21c6503ceae8f806efcc518b1f529f7102`.
- The included Dockerfile names the pinned GHC wasm toolchain setup and the Cabal/Binaryen build commands. See `ShellCheck.cabal` inside the source archive for the Haskell dependencies.

Serve the source directory alongside the payload when serving the catalog. This tooling is a standalone guest, not linked into a-Shell or its native frameworks.

From a ready a-Shell terminal, run `PKG_SERVER=<catalog URL> pkg install wasm-shellcheck`, then `wasm-shellcheck script.sh`. The launcher uses the WebView `wasm` command for file access. Do not call it from the startup `.profile`, before WebView is ready. If switching from a WasmKit launcher, run `pkg remove wasm-shellcheck` before reinstalling.
