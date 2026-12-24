#!/bin/bash

export CROSS_COMPILE=aarch64-linux-
# If your toolchain is not already on PATH, export its bin directory here too.

{
    printf 'CROSS_COMPILE=%s\n' "$CROSS_COMPILE"
    "${CROSS_COMPILE}gcc" --version &&
    make clean &&
    make
    echo "=== File outputs ==="
    file hello
    file libmessage.so
    echo "=== Dynamic dependencies ==="
    "${CROSS_COMPILE}readelf" -d hello | grep NEEDED
    echo "=== Executable symbols ==="
    "${CROSS_COMPILE}readelf" --dyn-syms -W hello | grep print_message
    echo "=== Shared library symbols ==="
    "${CROSS_COMPILE}readelf" --dyn-syms -W libmessage.so | grep print_message
    echo "=== Runtime search path ==="
    "${CROSS_COMPILE}readelf" -d hello | grep -E 'RPATH|RUNPATH'
} 2>&1 | tee build.log
build_status=${PIPESTATUS[0]}
printf 'Build exit status: %d\n' "$build_status" | tee -a build.log