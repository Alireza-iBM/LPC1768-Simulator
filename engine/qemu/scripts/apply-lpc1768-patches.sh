#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../../.." && pwd)"
PATCH_FILE="$REPO_ROOT/engine/qemu/patches/0001-lpc1768-machine-support.patch"

EXPECTED_BASE="005c61c0ef6f6ae615283440b4bb7be51b2c6ddd"
EXPECTED_SHA256="4ad3540f4828e3cb11f0deaece28433c744f8f7136f63b60737b12735614f22b"

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 /path/to/qemu-source"
    exit 2
fi

QEMU_SOURCE="$(cd -- "$1" && pwd)"

if ! git -C "$QEMU_SOURCE" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "ERROR: Not a Git working tree: $QEMU_SOURCE" >&2
    exit 1
fi

ACTUAL_BASE="$(git -C "$QEMU_SOURCE" rev-parse HEAD)"
if [[ "$ACTUAL_BASE" != "$EXPECTED_BASE" ]]; then
    echo "ERROR: Wrong QEMU base commit." >&2
    echo "Expected: $EXPECTED_BASE" >&2
    echo "Actual:   $ACTUAL_BASE" >&2
    exit 1
fi

ACTUAL_SHA256="$(sha256sum "$PATCH_FILE" | awk '{print $1}')"
if [[ "$ACTUAL_SHA256" != "$EXPECTED_SHA256" ]]; then
    echo "ERROR: Patch SHA-256 mismatch." >&2
    exit 1
fi

echo "Checking patch applicability..."
git -C "$QEMU_SOURCE" apply --check "$PATCH_FILE"

echo "Applying LPC1768 patch..."
git -C "$QEMU_SOURCE" apply "$PATCH_FILE"

echo "Patch applied successfully."
echo "QEMU source: $QEMU_SOURCE"
