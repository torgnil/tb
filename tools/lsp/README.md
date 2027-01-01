# tb language server preview

Run `./tools/lsp/build.sh` from the repository root with Clang and a local
`bin/tb` built with quoted relative imports and the embedded `json` module. Set `TB_COMPILER` to select another compatible compiler.
The script builds `bin/tb-lsp`. Start it with `bin/tb-lsp --stdio` or
enter its absolute path in the tb IntelliJ plugin's Language server executable
setting. The build has been tested on macOS.

The server accepts full-document LSP synchronization and
`textDocument/definition` with UTF-16 positions. It uses the tb lexer to
look up local names, parameters, top-level declarations and local imports,
including calls written with receiver syntax. Open documents take precedence
over saved files. This is lexical lookup. It cannot infer receiver types,
resolve record fields or select an overload by argument type.

Diagnostics still use the compiler directly. The plugin starts a short
server session for each navigation request.
