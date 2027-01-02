# tb for Windows x64

Extract the ZIP and run `tb.exe --version` from PowerShell. The compiler
emits LLVM IR and build metadata. This bundle also includes `tb.ps1` to
compile, adapt, and link a native Windows program.

For editor integration, select `tb.exe` for compiler diagnostics. The
separate Windows language server archive on the same release provides
`tb-lsp.exe` for completion, hover and navigation.

Install Clang from MSYS2 CLANG64 and add its `bin` directory to your
PowerShell PATH. The bundle includes `tb-target-ir.exe`, the native LLVM IR
adapter used by the launcher. Run the launcher from the directory you want
to use for relative paths.

```powershell
& 'C:\path\to\tb\tb.ps1' .\hello.tb -OutputPath .\hello.exe
.\hello.exe
```

With no output path, the launcher writes an `.exe` next to the source.
Use `.\tb.exe --check .\hello.tb` to check a file without writing build
outputs. To run a test suite,
compile the file containing the test blocks with `tb.ps1`, then run the
resulting executable. The language reference is in `tb.md`.
