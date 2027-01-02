#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/tb-lsp.XXXXXX")
trap 'rm -rf "$work"' EXIT
"${TB_COMPILER:-bin/tb}" tools/lsp/server.tb "$work/server.ll"
# The compiler runtime keeps its managed string allocator and initializer private.
cat tools/lsp/transport.ll.in >> "$work/server.ll"
clang -O2 "-DTB_LSP_VERSION=\"${TB_VERSION:-dev}\"" \
    "$work/server.ll" tools/lsp/transport.c "$work/server.ll.directory_runtime.c" -lm -o "$work/tb-lsp"
mkdir -p bin
mv "$work/tb-lsp" bin/tb-lsp
