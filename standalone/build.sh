#!/bin/bash
# Build a standalone "Proton 11 ARM64 (ARMv8.0/A57)" Steam compatibility tool.
#
# Rebuilds the complete Proton 11 arm64 tree (wine PE stack, dxvk, vkd3d-proton,
# dxvk-nvapi, FEX, wineopenxr, gstreamer, ...) with the arm64 baseline lowered
# from ARMv8.2-A to ARMv8.0-A so every native arm64 binary runs on CPUs without
# LSE atomics (Tegra X1 Cortex-A57 — Nintendo Switch, Jetson Nano).
#
# Runs Proton's own containerized build (steamrt4 arm64 SDK). On an x86_64 host
# it runs the aarch64 SDK image under qemu-user-static binfmt (slow: allow for
# 10+ hours); on an aarch64 host it runs natively.
#
# Requirements: git, make, podman, ~40 GB disk; x86_64 hosts additionally need
# qemu-user-static(-aarch64) with binfmt registered.
#
# usage: build.sh <workdir>
set -eu
WORK="${1:?usage: build.sh <workdir>}"
HERE="$(cd "$(dirname "$0")" && pwd)"
PROTON_GIT="${PROTON_GIT:-https://github.com/ValveSoftware/Proton.git}"
PROTON_REF="${PROTON_REF:-proton-11.0-1}"
BUILD_NAME="${BUILD_NAME:-Proton11-ARM64-A57-v80}"
DISPLAY_NAME="${DISPLAY_NAME:-Proton 11 ARM64 (ARMv8.0/A57)}"

mkdir -p "$WORK"
WORK="$(cd "$WORK" && pwd)"
cd "$WORK"

if [ ! -d proton ]; then
    git clone "$PROTON_GIT" proton
    git -C proton checkout "$PROTON_REF"
    git -C proton submodule update --init --recursive --jobs 6
fi

git -C proton apply --check "$HERE/0001-proton-arm64-armv8.0-a57.patch" 2>/dev/null &&
    git -C proton apply "$HERE/0001-proton-arm64-armv8.0-a57.patch"

ENGINE=podman
if [ "$(uname -m)" != aarch64 ]; then
    install -m755 "$HERE/podman-arm64" "$WORK/podman-arm64"
    ENGINE="$WORK/podman-arm64"
fi

export CCACHE_DIR="$WORK/ccache" CARGO_HOME="$WORK/cargo"
mkdir -p build "$CCACHE_DIR" "$CARGO_HOME"
cd build
[ -f Makefile ] || ../proton/configure.sh --build-name="$BUILD_NAME" \
    --target-arch=arm64 --container-engine="$ENGINE" --enable-ccache
make redist

sed -i "s|\"display_name\" \"$BUILD_NAME\"|\"display_name\" \"$DISPLAY_NAME\"|" \
    redist/compatibilitytool.vdf

bash "$HERE/scan-lse.sh" redist/files

OUT="$WORK/${BUILD_NAME}.tar.zst"
tar -C redist --transform "s|^\./|$BUILD_NAME/|" -cf - . | zstd -19 -T0 -o "$OUT"
sha256sum "$OUT" > "$OUT.sha256"
echo "built: $OUT"
