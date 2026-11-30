# Indexed fork profile

`ashell-fork-profile ASYNCIFIED_INPUT NEW_OUTPUT` indexes the memory, globals, tables and functions needed by the a-Shell snapshot ABI. By default it still rejects exception handling. The producer never overwrites the input or any existing output.

## C `setjmp` / `longjmp`

For WASI SDK 34 and Binaryen 133, compile the guest with `-mllvm -wasm-enable-sjlj -lsetjmp`. Asyncify the legacy EH input, then convert its EH operators to the standardized form in the same pass sequence. Feeding `try_table` directly to Asyncify on this Binaryen release aborts in `Flatten`.

```sh
wasm-opt raw.wasm --all-features --asyncify \
  --pass-arg=asyncify-imports@ashell_v1.process_fork --translate-to-exnref \
  -o standard.async.wasm
ashell-fork-profile --standard-eh standard.async.wasm indexed.wasm
wasm-tools validate indexed.wasm
```

`--standard-eh` only admits standard EH. Local exception tags are recreated from the same image when a fresh instance is made; they are not serialized in its store snapshot. Imported/exported tags, reference-valued tag payloads, `throw_ref`, and reference-producing catches remain excluded. The preexisting store-shape restrictions are unchanged. Selecting the profile does not install an engine or imply that every a-Shell release supports these instructions.

Run `bash check-sjlj.sh PRODUCER ASHELL WASI_SDK WABT` with absolute paths, where `ASHELL` contains the a-Shell process overlay and `tests/process-api/aot-sjlj.c`. The test uses WABT 1.0.42 and compiles the same two branches in a hosted `wasm2c` instance. It requires the fresh instance to rewind once without replaying the initial fork and exit 37 via `longjmp`; the original instance must rewind once and exit 38. It also runs CLI rejection cases. The synthetic fork results distinguish the branches but do not qualify an ExtensionKit worker, inherited FD, or iPhone run.
