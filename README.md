# tb

tb is a small compiled programming language with an LLVM-based toolchain.

This repository contains:
- the self-hosted tb compiler
- the [tb language server](tools/lsp/README.md) for editor integration
- the language reference
- fixtures and sample programs

Current highlights:
- native code generation through LLVM IR
- working self-hosted compiler build path
- core language support for strings, arrays, records, enums, maps, sets, slices, and exceptions
- public function overloads, labeled loops, and array callbacks with inferred parameter types
- inferred local types, tuple unpacking, array comprehensions and generic functions
- generic records, record map keys, FIFO queues and heap-backed priority queues
- packed byte arrays, binary file I/O and [built-in tests](docs/tb.md#writing-tests)
- explicit thread pools and futures for the task types described in the
  [language reference](docs/tb.md)
- built-in foreign module support for `raylib`

## Installation

Release bundles are available for macOS arm64, Linux x86_64, and Windows
x86_64. Download the bundle for your platform from
[GitHub Releases](https://github.com/torgnil/tb/releases).

For editor navigation, completion and hover, download the separate
[language server](tools/lsp/README.md) archive named `tb-lsp-<version>-<platform>`
from the same release. It runs without a local compiler. The compiler bundle is
still needed for live diagnostics.

On Windows, extract the compiler ZIP and run `.\tb.exe --version` from PowerShell.
To build native programs, install Clang in MSYS2 CLANG64, add its
`bin` directory to your PowerShell `PATH`, then run
`.\tb.ps1 .\program.tb`. The bundle README describes the launcher.

Install on macOS with [Homebrew](https://brew.sh):

```bash
brew install torgnil/tap/tb
```

Build and run a native executable:

```bash
tb path/to/program.tb -O2
path/to/program
```

`tb` writes the executable beside the source, without the `.tb` extension.
Use `-o` to choose an output path, for example
`tb path/to/program.tb -o ./program -O2`. Native builds require `clang` and
platform headers from Apple's command line developer tools. Required tb
runtime sources are compiled and linked automatically.

To check a file without creating build outputs, run `tb-ir --check program.tb`
on macOS or Linux, or `.\tb.exe --check program.tb` on Windows. In a source
checkout, use `bin/tb --check program.tb` after building the compiler.

To generate LLVM IR without linking:

```bash
tb-ir path/to/program.tb output.ll
```

## Build from source

Build the self-hosted compiler using the native compiler from the `v0.8.0`
release:

```bash
./build_tb.sh
```

The default seed is the LLVM compiler binary in Homebrew's versioned tb 0.8.0
Cellar directory. The `v0.8.0` tag and release provide the pinned bootstrap
compiler; this checkout does not include or require the Python compiler. The
build checks the seed version, records its SHA-256 in
`.build/stage2/bootstrap.json`, and uses a private copy for stage 1. It then
uses stage 1 to compile the current source again for the final `bin/tb`.
It never selects the active `bin/tb` or an arbitrary `tb` command from PATH.
Python 3.8+ is still required for build utilities, and `clang` is required
for linking.

For another installation, set `TB_BOOTSTRAP_COMPILER` to the actual tb 0.8.0
LLVM compiler binary, rather than the executable-building `tb` shell wrapper.
Set `TB_BOOTSTRAP_SHA256` as well to require an exact seed artifact:

```bash
TB_BOOTSTRAP_COMPILER=/path/to/compiler-binary \
TB_BOOTSTRAP_SHA256='<expected-sha256>' ./build_tb.sh
```

Check the compiler version with `bin/tb --version`. Builds embed the version
and default to `dev`. For a release or Homebrew source build, specify the
version once at build time, for example `TB_VERSION=0.9.0 ./build_tb.sh`.
`TB_VERSION` sets the version reported by the compiler being built; it does not
select the bootstrap seed. A release build uses the previously pinned seed.
After publishing a release, advance the seed pin on the next development branch.
See [the bootstrap guide](docs/bootstrap.md) for the build stages and the
requirements for adding another host platform.

Compile a tb program with the self-hosted compiler:

```bash
./tb.sh path/to/program.tb
```

For source-level runtime stack traces, compile with
`./tb.sh --trace path/to/program.tb` or `bin/tb --trace program.tb program.ll`.
This works with optimized builds too. See [runtime diagnostics](docs/tb.md#runtime-stack-traces).

`build_tb.sh` embeds the LLVM helper templates, C runtime sources, and bundled
tb library modules into `bin/tb`.
The editable sources remain under `compiler/tb/llvm_helpers` and
`compiler/tb/runtime` for runtime support and `lib/` for tb library modules;
rebuild the compiler after changing them. The generated
`compiler/tb/llvm_helpers_generated.tb` module is an ignored build artifact.
The resulting compiler needs no external tb runtime source files or
`TB_RESOURCE_ROOT` setting when compiling other tb programs.

Place reusable standard-library algorithms written in tb under `lib/` and bundle
them as importable modules, such as `import regex;`. Keep compiler primitives,
low-level runtime support, and platform integration under `compiler/tb/`. Existing
built-ins can remain in the compiler or runtime until there is a practical reason
to move them into a tb library module.

When a threaded program is compiled to `output.ll`, the compiler also writes
`output.ll.thread_pool_runtime.c` and `output.ll.thread_pool_composite_runtime.c`.
These generated files include their required header declarations. The `.csources`,
`.cflags`, and `.linkflags` metadata describe how to compile and link them;
`tb.sh` handles this automatically. Clang and platform headers are still required.
Use an explicit LLVM output path when compiling threaded programs so these files
and the metadata are generated.

Python 3.8+ is required for build utilities. The native compiler defines
current language behavior. Compiler source must remain acceptable to the
pinned native seed until that seed is deliberately upgraded. Self-hosting
generation stability is checked for releases and bootstrap changes.

## Tests

Run the native regression suite:

```bash
./verify_fixtures_tb.sh tests/fixtures --compiler bin/tb
```

Pass `--jsonl` to emit one JSON object per fixture in numeric order, followed
by a summary object. Fixture records have `type: "fixture"`, a string `id`
matching the filename stem, and `status` of `"pass"`, `"fail"` for an
expectation mismatch, or `"error"` for a fixture that could not be verified.
The `type: "summary"` record has numeric `total`, `passed`, `failed`, and
`errors` counts. Fixture output is omitted from these records. Setup and
execution diagnostics go to stderr, and a setup failure produces no records.
The exit status is 0 when all fixtures pass and 1 when verification fails.

The process fixtures use `python3` for portable child commands. Symlink
fixtures require permission to create symbolic links on the test filesystem.

Each numbered `.tb` fixture has exactly one expectation: `.out` for executable
stdout, or `.err` for a compile-time diagnostic. A rejection fixture must exit
with status 1, match the `.err` text on compiler stdout, leave stderr empty, and
produce no LLVM file. Successful runtime fixtures also require Clang.

## Documentation

- language reference: `docs/tb.md`
- sample programs: `examples/aoc`
- changelog: `CHANGELOG.md`
- editor syntax highlighting: [TextMate bundle and grammar](editors/README.md)

## Status

### Supported

- Building and using the self-hosted tb compiler
- Native numbered runtime and compiler-rejection fixtures in `tests/fixtures/`
- The current AoC sample set in `examples/aoc`
- Stage 2 and stage 3 self-hosting on the current verified path
- The bundled `raylib` demo path when its external raylib dependencies are
  installed. Use the source checkout's `tb.sh` for raylib programs. On macOS,
  `TB_RAYLIB_STATIC=1` opts into static raylib linking.

### Experimental

- Broader foreign-module architecture beyond the current bundled `raylib` slice
- Performance tuning beyond the current measured self-hosting path

### Known Limitations

- Public HTTP serving is unsupported. See the [runtime review and proposed
  limits](docs/http-readiness.md) before designing an HTTP integration.
- Stage-2 self-compile memory usage is still higher than we want
- Stage-3 self-compile throughput is still slower than we want
- Backend string allocation churn is still high even after the major memory improvements
- User globals and mutable containers are not synchronized when accessed by
  worker tasks. Use explicit coordination for shared mutable state.
- Thread pools accept top-level named workers and inline lambdas with the
  [documented signatures and captures](docs/tb.md). Submission and allocation
  failures are handled differently. A nonlocal exception can skip cleanup
  in intervening function frames. Catch exceptions in the function that owns
  the resources when cleanup matters.
- Do not start tasks from global initializers when they may read globals that
  have not finished initializing. Initialize shared state and start work from
  `main`.
- Fixed-size pools can deadlock when every worker waits for more work queued to
  the same pool. `wait_for` uses the system wall clock, which can change.
- The self-hosted compiler does not make output generation transactional. Some
  failures while resolving foreign-module build metadata can leave generated
  LLVM in the requested output path.
- Foreign modules such as raylib require their external dependencies; set
  `TB_RAYLIB_ROOT` to a raylib installation when compiling programs that import
  it.

## License

Licensed under the Apache License, Version 2.0. See `LICENSE`.
