# 3DS Linux with Wi-Fi

Linux for the **New Nintendo 3DS** that boots from plain files on
the SD card (no extra partition) and has **working Wi-Fi**, an on-screen
keyboard, and some statically linked binaries (like hyfetch).

It combines:

- the [linux-3ds](https://github.com/linux-3ds) kernel port, loader and ARM9 firmware,
- the Wi-Fi driver and kernel work from [Cyano3DS](https://github.com/roastme/cyano3ds)
  (itself based on [Octoblimp/Android-Eclair-3DS](https://github.com/Octoblimp/Android-Eclair-3DS)),
- a minimal BusyBox userspace with Wi-Fi tools, a touchscreen keyboard and
  static builds of `mc`, `nano`, `lynx`, `git`, `curl`, `hyfetch` and an SSH server/client.

> Status: tested on a New 3DS. The Old 3DS device tree is included but untested.
> Wi-Fi is 2.4 GHz only, open and WPA/WPA2-Personal networks (chip limitation).

## What you need

- A New 3DS / New 3DS XL / New 2DS XL with custom firmware (boot9strap + Luma3DS or
  fastboot3DS) and [GodMode9](https://github.com/d0k3/GodMode9) v2.2.0 or newer.
- An SD card with about 40 MB free.

## Install

1. **Back up** your SD card (especially an existing `linux/` folder).
2. Download `3ds-linux-wifi-<version>.zip` from the
   [Releases](../../releases) page and extract it to the **root of the SD card**.
   You get:

   ```
   luma/payloads/firm_linux_loader.firm    the boot loader (boot this)
   gm9/luascripts/WifiFirmwareForLinux.lua  GodMode9 script for the Wi-Fi firmware
   linux/zImage                             kernel
   linux/initramfs.cpio.gz                  the system (runs from RAM)
   linux/nintendo3ds_ktr.dtb                device tree, New 3DS (1 CPU core)
   linux/nintendo3ds_ctr.dtb                device tree, Old 3DS (untested)
   linux/smp/*.dtb                          same, all CPU cores (experimental)
   linux/arm9linuxfw.bin                    ARM9 firmware (SD card access)
   linux/bin/                               mc, nano, lynx, git, curl, hyfetch
   linux/libexec/, linux/share/, linux/etc/ git helper, git templates, nano syntax, git config
   linux/firmware/ath6k/AR6002/nwm/         Wi-Fi firmware goes here (step 3)
   linux/config.txt.example                 settings
   linux/wpa_supplicant.conf.example        Wi-Fi networks (optional)
   ```

3. **Wi-Fi firmware** (once). The Wi-Fi chip runs Nintendo's firmware, which
   cannot be distributed, so it is copied from your own console:
   boot **GodMode9**, press HOME → *Lua scripts...* → **WifiFirmwareForLinux**.
   It reads the Wi-Fi system module from NAND (read-only), extracts the firmware and
   writes 4 files to `linux/firmware/ath6k/AR6002/nwm/`.
4. Optional: rename `linux/config.txt.example` to `linux/config.txt` and edit it (see below).
5. **Boot** `firm_linux_loader.firm`: with Luma3DS, hold START while powering on to
   open the chainloader and pick it (or assign it to a button combo).

To uninstall, delete `linux/`, `luma/payloads/firm_linux_loader.firm` and
`gm9/luascripts/WifiFirmwareForLinux.lua`.

## Using it

The top screen is the console with a root shell; the **bottom screen is a touch
keyboard**:

- Shift / Ctrl / Alt: tap once = next key only (yellow), twice = locked (orange), again = off.
- Holding a key repeats it. The row of F-keys works in `mc`.
- Buttons: D-pad = arrow keys, START = Enter, SELECT = Tab.

### Wi-Fi

```
wifi-connect                         scan, pick a network by number, type the password
wifi-scan                            list networks
wifi-connect 2                       connect to network 2 from the last scan
wifi-connect My Home Net password    by name (the last word is the password)
wifi-connect "Open Cafe"             open network: quote names with spaces
wifi-status                          state, signal, IP address
wifi-debug                           retry with verbose logs and print a report
```

Networks are saved to `linux/wpa_supplicant.conf` when the SD card is writable
(`SD_RW=1`), and then connect automatically at boot. Otherwise they are used until reboot.

### Programs

| Command | What it is |
|---|---|
| `mc` | Midnight Commander file manager |
| `nano` | text editor (default `$EDITOR`), with syntax highlighting |
| `lynx` | text web browser |
| `git`, `curl` | with HTTPS (Mozilla CA bundle built in) |
| `ssh`, `scp` | dropbear SSH client; `SSH=1` starts an SSH server |
| `hyfetch` | system info (like neofetch) |
| `wget`, `vi`, `ping`, ... | BusyBox |

Notes: everything outside `/mnt/sd` lives in RAM and is reset on reboot. For git,
put your name/email in `linux/etc/gitconfig`; clone into `/root` (RAM) or onto the
card with `SD_RW=1` (FAT: no symlinks/permissions, already configured). For git
over SSH, dropbear needs its own key format at `~/.ssh/id_dropbear`
(convert with `dropbearconvert` on a PC) - or use HTTPS. You can add your own
static ARM programs to `linux/bin`, which is on `PATH`.

### Settings: `linux/config.txt`

| Setting | Default | Meaning |
|---|---|---|
| `SD_RW` | `0` | `1` = mount the SD card read-write (save networks, SSH keys). **SD writing is experimental; keep backups.** |
| `WIFI` | `1` | bring up Wi-Fi at boot |
| `SSH` | `0` | `1` = start the SSH server; keys in `linux/ssh/authorized_keys`. Password login only if `ROOT_PASSWORD` is set. |
| `ROOT_PASSWORD` | empty | root password (for SSH password login) |
| `HOSTNAME` | `3ds` | network name |
| `TZ` | `UTC0` | time zone as a POSIX TZ string, e.g. `CET-1CEST,M3.5.0,M10.5.0/3` |
| `KERNEL_LOG` | `0` | `1` = show kernel messages on the console (always available with `dmesg`) |

The clock is set from the internet (NTP) after Wi-Fi connects.

## Troubleshooting

- **No `wlan0` / Wi-Fi doesn't start:** check that the four firmware files are in
  `linux/firmware/ath6k/AR6002/nwm/`; see `cat /run/boot.log` and
  `dmesg | grep -iE 'sdhc|ar6|ath6k|firmware'`.
- **Can't connect:** run `wifi-debug`. With `SD_RW=1` it saves a full report to
  `linux/wifi-debug.txt` - attach it when opening an issue.
- **Keyboard missing:** see `/var/log/osk.log`.
- **Black screen / hang at boot with the `smp/` device trees:** go back to the
  default ones (single core).

## Building from source

See [BUILDING.md](BUILDING.md). One command (`./build.sh`) builds everything from
pinned, checksum-verified sources.

## AI disclosure

This project was made with the help of an LLM (AI assistant): most of the build
scripts, patches, the on-screen keyboard, the Wi-Fi and init scripts and the
documentation were LLM-generated, then tested on real New 3DS hardware. The
upstream projects it builds on (listed below) are not affected by this.

## Credits

- [linux-3ds](https://github.com/linux-3ds) - kernel port, firm_linux_loader, arm9linuxfw
- [Cyano3DS](https://github.com/roastme/cyano3ds) - Wi-Fi bring-up, SDIO driver, kernel
  fixes, loader/ARM9 patches, NWM firmware tools
- [Octoblimp/Android-Eclair-3DS](https://github.com/Octoblimp/Android-Eclair-3DS) - the
  resurrected AR6K Wi-Fi driver and its NWM firmware boot path
- GBATEK and 3dbrew for hardware documentation
- All the upstream projects listed in [LICENSES.md](LICENSES.md)

Licenses: see [LICENSES.md](LICENSES.md). Not affiliated with Nintendo.
