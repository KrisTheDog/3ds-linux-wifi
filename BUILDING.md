# Building

Everything is built from source by one script. All downloads are pinned to exact
versions/commits and verified by SHA-256 ([`scripts/versions.sh`](scripts/versions.sh)).

## Requirements

- Linux host, **x86_64 or aarch64**, ~10 GB free disk, internet access.
- Host tools (Debian/Ubuntu):

  ```sh
  sudo apt install build-essential git curl python3 python3-venv bison flex bc \
      perl xz-utils bzip2 cpio file pkg-config ncurses-bin m4 libssl-dev
  ```

  Fedora/Arch: the equivalent packages (`gcc gcc-c++ make git curl python3 bison flex
  bc perl xz bzip2 cpio file pkgconf ncurses openssl-devel m4`).

Not needed on the host: cross compilers, meson/cmake, Rust - the build fetches or
builds them under the work directory (`scripts/10-toolchain.sh`).

## Build

```sh
./build.sh
```

Results in `out/`:

```
out/sd/                              the SD card tree (what the release zip contains)
out/3ds-linux-wifi.zip               release asset
out/SHA256SUMS
out/kernel-5.11.22.config
```

Rough timings on a 6-core machine: toolchain ~30 min (first build only), kernel
~10 min, everything else ~20 min.

Options (environment variables):

| Variable | Meaning |
|---|---|
| `WORK=/path` | build directory (default `./work`) |
| `JOBS=N` | parallel jobs (default: all cores) |
| `NWM_DIR=/path` | embed the Wi-Fi firmware into the initramfs instead of loading it from the SD card. **Private use only - never publish such an image.** |

Run single stages (they depend on earlier ones):

```sh
./build.sh initramfs package      # e.g. after editing rootfs/
```

Stages: `toolchain kernel loader userspace mc nettools hyfetch initramfs package`.
Logs: `$WORK/logs/<stage>.log`.

## What each stage does

| Stage | Script | Output |
|---|---|---|
| toolchain | `10-toolchain.sh` | `arm-linux-musleabi` GCC 14 (ARMv6K, soft-float, musl) via musl-cross-make; Arm's `arm-none-eabi` (loader); meson/ninja/cmake in a venv; Rust via rustup |
| kernel | `20-kernel.sh` | Linux 5.11.22 + linux-3ds port + Cyano3DS kernel port (incl. Wi-Fi driver), zImage + DTBs (single-core default, `smp/` all cores) |
| loader | `30-loader.sh` | `firm_linux_loader.firm` + `arm9linuxfw.bin` with Cyano3DS patches (SMP start, clock, SD write) |
| userspace | `40-userspace.sh` | BusyBox, wpa_supplicant/wpa_cli, iw, dropbear (server + client), osk |
| mc | `45-mc.sh` | ncursesw (built-in terminfo), GLib, single-file Midnight Commander |
| nettools | `50-nettools.sh` | OpenSSL, curl, git, lynx, nano |
| hyfetch | `60-hyfetch.sh` | fastfetch embedded in hyfetch |
| initramfs | `70-initramfs.sh` | `initramfs.cpio.gz` from `rootfs/` + binaries + CA bundle |
| package | `80-package.sh` | `out/sd` + zip + checksums |

All target programs are static ARMv6K soft-float binaries (no shared libraries).

## Repository layout

```
build.sh                 entry point
scripts/                 build stages, versions.sh (pins), check-deps.sh
patches/kernel/          host-tool fix for building Linux 5.11 with OpenSSL 4
patches/hyfetch/         hyfetch (embedded fastfetch, no-PATH fix, logo fallback)
                         and crossterm (keyboard input without Unix sockets)
src/osk/                 on-screen keyboard (C) + font generator
src/mc-embed/            embeds mc's data files in the mc binary
rootfs/                  initramfs overlay: init scripts, wifi-* tools, configs
sd-extra/                example config files for the SD card
tools/                   GodMode9 scripts + PC firmware extractor (Cyano3DS, Apache-2.0)
```

## Design notes

- **Boot:** `firm_linux_loader` loads `linux/zImage`, the DTB, `arm9linuxfw.bin` and
  `linux/initramfs.cpio.gz` from the SD card. The DTB declares the initramfs as a
  fixed 8 MiB window at 0x27800000, so the image is zero-padded to exactly 8 MiB
  (the kernel skips zero padding; otherwise stale RAM after the archive would be
  copied into an `/initrd.image` file).
- **Wi-Fi firmware at runtime:** the AR6K driver is built in and probes before the
  SD card is mounted. `rcS` points `/sys/module/firmware_class/parameters/path` at
  `sd:/linux/firmware` and power-cycles the chip through the SDIO host's
  `wifi_recover` attribute, so the driver probes again and finds the firmware.
- **wpa_supplicant** uses the WEXT interface first (the one verified with this
  driver), nl80211 as fallback.
- **Console noise:** the Wi-Fi driver logs traces at `KERN_ALERT`, so `rcS` sets the
  console log level to 1 (`dmesg -n 1`); `KERNEL_LOG=1` restores it.
- **osk** draws on the bottom-screen fbdev (`ctr-lcd`, 320x240 RGB565, flips on pan),
  reads the touchscreen (pixel coordinates) and types through uinput.
- **mc** is a single file: its data tree is zlib-compressed into the binary and
  unpacked to `~/.cache/mc-static-<hash>` on first run; compile-time paths use a
  placeholder that is rewritten at runtime.
- **git** uses `RUNTIME_PREFIX`, so `sd:/linux/bin/git` finds
  `sd:/linux/libexec/git-core`, `share/git-core/templates` and `etc/gitconfig`.

## Publishing a release

1. Bump `RELEASE_VERSION` in `scripts/versions.sh`, build, and test on hardware.
2. Check that no firmware is in the zip (`80-package.sh` refuses to package if it finds any).
3. Create a GitHub release with `out/3ds-linux-wifi.zip` and `out/SHA256SUMS` (keep the
   zip name unchanged: the Universal-Updater install script downloads it by name);
   `RELEASE_NOTES.md` can be used as the description.
4. GPL: the release must point to the corresponding source - this repository at the
   release tag (scripts, patches, pinned upstream sources) provides it.
