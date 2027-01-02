# tb language server preview

## Install

Download the `tb-lsp` archive for your platform and its `.sha256` file from
[tb releases](https://github.com/torgnil/tb/releases). The standalone server
uses the same version as the compiler. Extract the archive and run
`tb-lsp --version` (or `.\tb-lsp.exe --version` in PowerShell) to check it.

In IntelliJ, open **Settings > Languages & Frameworks > tb** and set
**Language server executable** to the absolute path of the extracted
`tb-lsp` or `tb-lsp.exe`. Other clients can launch it with `--stdio`.
The server runs without the compiler or Clang.

## Build from source

Run `./tools/lsp/build.sh` from the repository root with Clang and a local
`bin/tb` built with quoted relative imports and the embedded `json` module.
Set `TB_COMPILER` to select another compatible compiler. The script builds
`bin/tb-lsp`. Local builds report `dev` unless `TB_VERSION`
is set. Windows CI uses the native Windows IR adapter and CRT shim.

## Editor features

The server accepts full-document LSP synchronization and UTF-16 positions.
Open documents take precedence over saved files.

- `textDocument/definition` looks up local names, parameters, top-level
  declarations and local imports, including calls written with receiver syntax.
- `textDocument/hover` returns plain text for explicit variable and parameter
  declarations, function signatures and records. Contiguous `#` or `//`
  comments above the declaration appear below the signature. Hover uses
  the same local import and visibility rules as Go to Definition.
- `textDocument/completion` suggests keywords, common built-ins, local names,
  functions and types from the current file and local imports. A dot after
  a simple variable offers record fields, matching first-parameter functions
  and selected string, array and integer methods. Typing more of the same
  word reuses the most recent normalized token stream.

These features use the compiler's lexer. Results are approximate for inferred
types, shadowed names, overloads, generics and incomplete code. Chained
expressions and full built-in module APIs are outside this preview.

IntelliJ plugin 0.5.0 starts one server per project on demand for navigation
and completion, and shows declaration information when the pointer rests
on a name. Use Basic Completion (Ctrl+Space) or type a dot. Diagnostics
continue to run through the configured compiler separately.
