# LPC1768 Hardware Model — M2

## Scope

This delivery packages the initial LPC1768 QEMU machine implementation
and its associated GPIO, UART, memory-map, and test changes.

This is an incremental hardware model, not a claim of complete LPC1768
peripheral compatibility.

## Pinned QEMU source

- Upstream: https://github.com/qemu/qemu
- Version: v11.1.3
- Base commit: 005c61c0ef6f6ae615283440b4bb7be51b2c6ddd
- Patch commit: da33b2d4d088df5158e97abe460016a8bb720437
- Patch: engine/qemu/patches/0001-lpc1768-machine-support.patch
- Manifest: engine/qemu/patches/manifest.txt
- Apply script: engine/qemu/scripts/apply-lpc1768-patches.sh

## Apply the patch

Use a clean QEMU checkout at the exact base commit. Do not apply the patch
to a working tree containing unrelated changes.

From the project repository root:

    git clone https://github.com/qemu/qemu.git qemu-lpc1768
    git -C qemu-lpc1768 checkout --detach 005c61c0ef6f6ae615283440b4bb7be51b2c6ddd
    ./engine/qemu/scripts/apply-lpc1768-patches.sh ./qemu-lpc1768

## Configure and build

From the QEMU source directory:

    mkdir -p build
    cd build
    ../configure --target-list=arm-softmmu
    ninja qemu-system-arm

## Smoke checks

From the QEMU source directory:

    ./build/qemu-system-arm -machine help

Confirm that lpc1768 appears in the machine list. To run a compatible
sample firmware:

    ./build/qemu-system-arm -M lpc1768 -kernel /path/to/lpc1768-test.elf -display none -monitor none -serial none -d in_asm,guest_errors,cpu_reset -D qemu-run.log

Inspect the execution log:

    grep -n -E 'CPU Reset|IN: Reset_Handler|guest error|unimplemented' qemu-run.log

## Existing local evidence

Previously recorded local tests showed that the lpc1768 machine was registered,
the sample ELF reached Reset_Handler, GPIO output/reset and input-injection
QTests passed, and three memory-test subtests passed.

These are recorded local results, not a claim that this patch package has
already passed a clean build or CI run.

## Limitations

Further clean-build validation, GPIO signal-level testing, memory-boundary
testing, and NVIC/interrupt validation remain necessary. Peripheral coverage
is incomplete. Record the source commit, patch checksum, commands, exit codes,
and relevant logs when repeating validation.
