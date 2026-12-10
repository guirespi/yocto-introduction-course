# Build notes

## Toolchain

-   Bootlin AArch64 GNU/Linux toolchain (glibc), stable-2026.08-1.
-   Compiler: `aarch64-linux-gcc` (GCC 15.3.0, as indicated by the installed filenames).
-   Target architecture: AArch64.
-   Toolchain prefix: `aarch64-linux-`.

## Build instructions

From the `toolchains` directory:

``` bash
export PATH="$PWD/aarch64--glibc--stable-2026.08-1/bin:$PATH"
aarch64-linux-gcc --version
cd ../hello-shared
make clean
make CROSS_COMPILE=aarch64-linux-
```

The build produces `hello` and `libmessage.so`. The library object is compiled with `-fPIC`, linked with `-shared`, and the application is linked against the library using `-L. -lmessage`.

## Runtime library resolution

The selected approach is to embed `$ORIGIN` as the runtime library search path using `-Wl,-rpath,'$$ORIGIN'` in the Makefile. This allows the dynamic loader to locate `libmessage.so` alongside the executable without setting `LD_LIBRARY_PATH`.

## Problems encountered

-   Header lookup: local headers were initially included using angle brackets. Using `#include "message.h"` resolves the local header lookup issue.
-   Runtime library lookup: the native executable could not locate `libmessage.so`. The runtime search path approach above addresses this issue.
-   Toolchain lookup: the original PATH referenced version `2024.05-1` instead of the installed `2026.08-1`. The build instructions use the corrected directory.
-   Switching toolchains: `make clean` is used before cross-compilation to avoid reusing host object files.

## Verification

Use `file hello libmessage.so` to check the architecture of both artifacts. Use `readelf` to inspect dynamic dependencies, the `print_message` symbol in both artifacts, and the runtime search path. Actual verification output should be supplied separately.
