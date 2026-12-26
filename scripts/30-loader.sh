#!/bin/bash
# firm_linux_loader + arm9linuxfw (linux-3ds, with the Cyano3DS patches: SMP
# start fix, clock, SD write support). Output: $STAGE/loader.
. "$(dirname "$0")/common.sh"
[ -x "$ANE/bin/arm-none-eabi-gcc" ] || die "run the toolchain stage first"
[ -d "$SRC/cyano3ds" ] || die "run the kernel stage first"

L=$STAGE/loader
rm -rf "$L" "$SRC/loader" && mkdir -p "$L" "$SRC/loader"
say "loader + arm9linuxfw"
PATH="$ANE/bin:$PATH" bash "$SRC/cyano3ds/port/scripts/build-loader.sh" "$SRC/loader" "$L" \
	> "$(log loader)" 2>&1 || die "loader build failed, see $(log loader)"
ls -l "$L"
