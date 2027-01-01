#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/tb-lsp.XXXXXX")
trap 'rm -rf "$work"' EXIT
cp compiler/tb/lexer.tb tools/lsp/*.tb "$work/"
"${TB_COMPILER:-bin/tb}" "$work/server.tb" "$work/server.ll"
# The compiler runtime keeps its managed string allocator and initializer private.
cat tools/lsp/transport.ll.in >> "$work/server.ll"
clang -O2 "$work/server.ll" tools/lsp/transport.c "$work/server.ll.directory_runtime.c" -o "$work/tb-lsp"
mkdir -p bin
mv "$work/tb-lsp" bin/tb-lsp
