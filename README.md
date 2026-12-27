# SDCC tools for CP/M and MP/M

Build Z80 executables from C or SDCC .rel objects. GNU Make and a C11
compiler build the host tool `plmimage`. SDCC supplies the compiler, assembler
and linker used by `tools/plmlink.sh`.

```sh
nix-shell
make
tools/plmlink.sh -o build/example.com tests/main.c
tools/plmlink.sh -o build/example.prl tests/main.c
make check
```

The native C smoke test uses `void main(void)`. The startup adapter restores
the caller's stack and returns when main finishes. The test checks linking
only. These adapters do not provide a complete hosted C library.

## Inputs and targets

For translated programs the linker recognizes `plm_main` and looks for the
PL/M runtime in the sibling `plm80c/runtime/` directory or, when installed,
in `share/plm80c/` under the same prefix. To use a separate installation,
set `PLM_RUNTIME` to the directory containing `plm80.h` and `plm80.c`.
Ordinary C programs can build without those files.

The output suffix selects the image format. Use `.com` or `.prl` for
applications. The `-l` loader option and `.rsp` and `.brs` targets use
specialized MP/M startup conventions. See `tools/plmlink.sh` for options.

`make install` installs `plmlink` and `plmimage` under `$(PREFIX)/bin` and
the adapters under `$(PREFIX)/share/sdcc-cpm`. The default prefix is
`/usr/local`.
