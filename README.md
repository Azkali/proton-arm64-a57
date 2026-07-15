# Proton 11 (ARM64) rebuilt for ARMv8.0-A / Cortex-A57

A rebuild of Valve's **Proton 11.0 (ARM64)** (Steam App `4628740`) for
**ARMv8.0-A** CPUs — the **Tegra X1 Cortex-A57** in the **Nintendo Switch**
(and Jetson Nano / other T210 boards) running [Linux 4 Switch](https://gitlab.com/l4t-community).

## Why

The stock "Proton 11.0 (ARM64)" ships its native arm64 Wine PE stack **and** its
bundled FEX emulator compiled for **ARMv8.1-A** (inline `cas`/`swp`/`ldadd…` LSE
atomics, no `-moutline-atomics` guards). The Cortex-A57 is ARMv8.0-A and has no
LSE atomics, so those instructions raise **SIGILL (illegal instruction)** — wine
crashes at `ntdll` load, before a game ever starts. (Public "Proton 11 on Switch"
demos were really ARMv8.2+ handhelds, not a real A57.)

## The fix

Rebuilt from the upstream `proton_11.0` sources with the arm64 PE baseline lowered
to ARMv8.0-A:

- `Makefile.in`: `aarch64_CFLAGS` / `arm64ec_CFLAGS` → `-march=armv8-a -mtune=cortex-a57`
  (was `-march=armv8.2-a -mtune=cortex-x3`). This flows into the whole arm64 PE
  stack — wine, dxvk, vkd3d-proton, dxvk-nvapi.
- FEX `TUNE_CPU=cortex-a57` for the WoW64 / ARM64EC DLLs.

Result: LL/SC (`ldxr`/`stxr`) instead of inline LSE, runtime-guarded where
applicable — A57-safe.

## Verified

Static (llvm-objdump, mnemonic scan) — **0 LSE / 0 RCpc** in every native arm64
binary, e.g. `ntdll.dll` (was 44), `kernelbase.dll` (12), `kernel32.dll` (8),
`win32u.dll`, dxvk `d3d11.dll`, vkd3d-proton `d3d12core.dll`, `libwow64fex.dll`
(was 333).

On a real Switch (L4S 4.9 kernel):

- `wineboot --init` → **rc=0**, prefix created (was rc=132 / SIGILL on stock).
- An x86-64 PE under FEX (`libwow64fex.dll`) → **rc=42** (correct exit code) — x86→arm64
  translation runs on the A57.

## Contents

`proton11-arm64-v80-a57.tar.zst` is the **native-arm64 overlay**: `lib/` + `bin-arm64/`
(the parts that were ARMv8.1). The i386 / x86_64 guest DLLs are unchanged — they run
as x86 under FEX, so their baseline is irrelevant on the host.

## Standalone compatibility tool

The overlay approach above patches Valve's installed Proton in place. There is
now also a **standalone build** — the complete Proton 11 arm64 tree (including
`wineopenxr.dll`, which the overlay could not cover) rebuilt for ARMv8.0-A and
packaged as its own tool under `compatibilitytools.d`, surviving Steam updates.
See [standalone/](standalone/) for the build definition and install steps.

## Install

Extract over your installed Proton (back up first):

```sh
P="$HOME/.steam/steam/steamapps/common/Proton 11.0 (ARM64)"   # adjust to your library
# back up originals
tar -C "$P/files" -cf ~/proton11-arm64-orig.tar bin-arm64 lib
# apply the v8.0 overlay
zstd -dc proton11-arm64-v80-a57.tar.zst | tar -C "$P/files" -xf -
```

## Requires (L4S kernel)

Full FEX functionality on the Switch's 4.9 kernel needs the L4S backports:
EL0 MRS ID-register emulation, `openat2`, 48-bit VA, `futex_waitv` (fsync), and the
FEX `32bit_compat` series. See the [L4S kernel](https://gitlab.com/l4t-community/kernel/l4t-kernel-4.9).

Built from `github.com/ValveSoftware/proton` `proton_11.0`. Proton is © Valve;
this repackages an ARMv8.0 rebuild for A57 compatibility.
