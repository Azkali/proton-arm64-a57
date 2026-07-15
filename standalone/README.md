# Standalone build — Proton 11 ARM64 (ARMv8.0/A57)

Builds the **complete** Proton 11 arm64 tree as its own Steam compatibility
tool, with the arm64 baseline lowered from ARMv8.2-A to **ARMv8.0-A** — unlike
the overlay release, this covers *every* arm64 target, including
`wineopenxr.dll` (the last remaining ARMv8.1 DLL that SIGILLs on Cortex-A57,
see SildurFX/Switchdeck#11).

## What it changes vs. upstream `proton-11.0-1`

One patch, `0001-proton-arm64-armv8.0-a57.patch`:

- `Makefile.in`: `aarch64_CFLAGS` / `arm64ec_CFLAGS` →
  `-march=armv8-a -mtune=cortex-a57` (was `-march=armv8.2-a -mtune=cortex-x3`).
  Flows into wine, dxvk, vkd3d-proton, dxvk-nvapi, wineopenxr and all
  aarch64-unix host libraries.
- `FEX_CMAKE_ARGS`: `TUNE_CPU=cortex-a57` (was `none`), so the FEX WoW64 /
  ARM64EC DLLs are compiled `-mcpu=cortex-a57`. FEX's JIT already dispatches
  LSE at runtime from hwcaps.

Host-side ELF built by GCC keeps `-moutline-atomics` (the default): the
`__aarch64_*` helpers dispatch on `HWCAP_ATOMICS` at runtime and are safe on
ARMv8.0 — verified by `scan-lse.sh`.

## Build

```sh
./build.sh <workdir>
```

Uses Proton's own containerized build (steamrt4 arm64 SDK) via podman. On
x86_64 the aarch64 SDK runs under qemu-user-static binfmt (install
`qemu-user-static-aarch64`; expect 10+ hours); on an aarch64 host it runs
natively. Produces `<workdir>/Proton11-ARM64-A57-v80.tar.zst` + `.sha256`,
already verified by the LSE scan.

## Verify

```sh
./scan-lse.sh <dir>   # needs llvm-objdump (run inside the SDK container if missing)
```

Disassembles every native-arm64 binary (ELF aarch64 + PE arm64) and fails if
any ARMv8.1+ LSE/RCpc instruction exists outside runtime-dispatched
outline-atomics helpers.

## Install

```sh
mkdir -p ~/.steam/root/compatibilitytools.d
tar -C ~/.steam/root/compatibilitytools.d --zstd -xf Proton11-ARM64-A57-v80.tar.zst
```

Restart Steam and select **Proton 11 ARM64 (ARMv8.0/A57)** in
Steam Play settings or per game (Properties → Compatibility). No overlaying of
Valve's Proton install, no re-application after Steam updates.
