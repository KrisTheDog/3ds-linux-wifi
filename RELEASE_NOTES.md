# 3DS Linux with Wi-Fi 1.0.0

First release: a small Linux for the New 3DS that boots from files on the SD card,
with working Wi-Fi.

**Install:** extract the zip to the root of your SD card, run
`gm9/luascripts/WifiFirmwareForLinux.lua` once in GodMode9 (copies the Wi-Fi
firmware from your console), then boot `luma/payloads/firm_linux_loader.firm`.
Full instructions: [README](https://github.com/KrisTheDog/3ds-linux-wifi#readme).

### Features
- Wi-Fi (Atheros AR6014G, 2.4 GHz, open/WPA/WPA2-Personal): `wifi-connect`, `wifi-scan`, `wifi-status`, `wifi-debug`
- Touch keyboard on the bottom screen (Shift/Ctrl/Alt latching, F-keys, key repeat)
- Programs: mc, nano, lynx, git, curl, ssh/scp + optional SSH server, hyfetch, BusyBox
- Settings in `linux/config.txt` (SD read-write, SSH, time zone, ...)
- GodMode9 script that dumps and converts the Wi-Fi firmware on the console

### Known limitations
- Tested on New 3DS only; Old 3DS untested.
- Single CPU core by default (all-core device trees in `linux/smp/` are experimental).
- SD card writing is experimental and off by default (`SD_RW=1`).
- No sound, GPU acceleration or sleep mode.

The Wi-Fi firmware is not included. Dump it yourself with the gm9 script

**Assets:** `3ds-linux-wifi-1.0.0.zip` (SD card contents), `SHA256SUMS`.
