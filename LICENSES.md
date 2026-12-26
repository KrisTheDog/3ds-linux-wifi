# Licenses and sources

This project is a build of existing open-source software for the Nintendo 3DS.
Each component keeps its own license. The exact source versions and checksums
are in [`scripts/versions.sh`](scripts/versions.sh); the changes made here are in
[`patches/`](patches), [`src/`](src) and the build scripts, so the corresponding
source for every binary in the release can be obtained by running `./build.sh`.

| Component | License | Source |
|---|---|---|
| Linux kernel 5.11.22 + linux-3ds platform port | GPL-2.0 | kernel.org, github.com/linux-3ds/linux |
| Cyano3DS kernel port, scripts, GodMode9 scripts (`tools/`) | GPL-2.0 (kernel parts), Apache-2.0 (scripts) | github.com/roastme/cyano3ds |
| ath6k_legacy Wi-Fi driver (fetched by the Cyano3DS scripts) | Atheros permissive license (see file headers) | github.com/Octoblimp/Android-Eclair-3DS |
| firm_linux_loader, arm9linuxfw | GPL-2.0 | github.com/linux-3ds |
| BusyBox 1.36.1 | GPL-2.0 | busybox.net |
| wpa_supplicant 2.11 | BSD-3-Clause | w1.fi |
| libnl 3.11 | LGPL-2.1 | github.com/thom311/libnl |
| iw 6.9 | ISC | kernel.org |
| dropbear 2025.88 | MIT-style | matt.ucc.asn.au/dropbear |
| musl libc (statically linked in every binary) | MIT | musl.libc.org |
| OpenSSL 3.5.10 | Apache-2.0 | openssl.org |
| curl 8.24.0 | curl (MIT-style) | curl.se |
| git 2.56.1 | GPL-2.0 | git-scm.com |
| lynx 2.9.3 | GPL-2.0 | lynx.invisible-island.net |
| nano 9.4 | GPL-3.0 | nano-editor.org |
| ncurses 6.6 | MIT-style | invisible-island.net/ncurses |
| GLib 2.84.4 (+ PCRE2, zlib) | LGPL-2.1+ (BSD, zlib) | gnome.org |
| Midnight Commander 4.8.33 | GPL-3.0 | midnight-commander.org |
| hyfetch 2.1.1 | MIT | github.com/hykilpikonna/hyfetch |
| fastfetch 2.73.1 | MIT | github.com/fastfetch-cli/fastfetch |
| crossterm 0.29.0 (patched) | MIT | crates.io |
| Mozilla CA certificate bundle (curl.se) | MPL-2.0 | curl.se/docs/caextract.html |
| osk, Wi-Fi scripts, init scripts, mc single-file embedding, build scripts (this repo) | GPL-2.0 | this repository |

The osk font is generated at build time from the kernel's `lib/fonts/font_8x8.c` (GPL-2.0).

**Not included:** the Wi-Fi firmware. It is Nintendo's and is dumped by each user
from their own console (`WifiFirmwareForLinux.lua`). Never redistribute it.

Nintendo 3DS is a trademark of Nintendo. This project is not affiliated with Nintendo.
