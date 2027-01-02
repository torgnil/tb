# tb

tb is a small compiled programming language with an LLVM-based toolchain.

Release bundles contain the self-hosted compiler, native build launcher, LLVM
IR launcher, language reference (`tb.md`), changelog, license, and version. The
compiler reports its embedded version with `tb --version`. Python is not
required to use a bundle. Clang is required to build native programs.

These instructions cover the macOS arm64 and Linux x86_64 bundles. The macOS
bundle targets macOS 26.0 or newer. The Windows x86_64 ZIP has its own
PowerShell instructions in its bundled README.

For editor integration, download the separate `tb-lsp-@VERSION@` archive
for your platform from the same GitHub release. Select `tb-lsp` for language
server features and this bundle's `tb-ir` for live compiler diagnostics.

## Download and Install

Replace `@VERSION@` in the commands with the release version. Verify the
archive checksum, then extract it.

On macOS arm64:

```sh
shasum -a 256 -c tb-@VERSION@-macos-arm64.zip.sha256
unzip tb-@VERSION@-macos-arm64.zip
cd tb-@VERSION@-macos-arm64
```

On Linux x86_64:

```sh
sha256sum -c tb-@VERSION@-linux-x86_64.tar.gz.sha256
tar -xzf tb-@VERSION@-linux-x86_64.tar.gz
cd tb-@VERSION@-linux-x86_64
```

## Quick Start

Compile and run a native program:

```sh
./tb path/to/program.tb -O2
path/to/program
```

By default, `tb` writes the executable beside the source, without `.tb`. Use
`-o` to choose another output path:

```sh
./tb path/to/program.tb -o ./program -O2
./program
./tb --version
```

To check a file without writing build outputs, run `./tb-ir --check program.tb`.
The compiler exits silently on success or prints the first error and exits
with status 1. For editor integration, select `libexec/tb` as the compiler.

Build a file containing test blocks like any other program. Run the resulting
executable to run the tests.

```sh
./tb math_tests.tb
./math_tests
```

To generate LLVM IR only:

```sh
./tb-ir path/to/program.tb output.ll
```

Programs that use thread pools, process capture or `file_times()` produce C
runtime sources and linker metadata beside the LLVM output. Keep these files
together when using `tb-ir`. The `tb` launcher handles compilation and linking
automatically. No `TB_RESOURCE_ROOT` setting is needed. Input, import and
output paths are interpreted from the current working directory.

For raylib programs, use the source checkout's `tb.sh` with a local raylib
installation. The release bundle omits the raylib C wrapper and library.
Set `TB_RAYLIB_ROOT` to override library discovery. On macOS,
`TB_RAYLIB_STATIC=1` enables static raylib linking through `tb.sh`.

See `tb.md` for language details and `CHANGELOG.md` for release notes.

## License

Apache License 2.0. See `LICENSE`.

Repository: https://github.com/torgnil/tb
