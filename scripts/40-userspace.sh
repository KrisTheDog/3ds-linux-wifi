#!/bin/bash
# Static initramfs userspace: busybox, libnl + wpa_supplicant/wpa_cli + iw,
# dropbear (server + ssh client), the on-screen keyboard. Output: $STAGE/bin.
. "$(dirname "$0")/common.sh"
need_toolchain
[ -f "$SRC/linux-$LINUX_VERSION/lib/fonts/font_8x8.c" ] || die "run the kernel stage first (osk uses its font)"

export CC=$HOST-gcc AR=$HOST-ar RANLIB=$HOST-ranlib STRIP=$HOST-strip
export CFLAGS="$TARGET_CFLAGS" LDFLAGS="-static -Wl,--gc-sections"
export PKG_CONFIG_LIBDIR=$SYS/lib/pkgconfig PKG_CONFIG_PATH=
B=$STAGE/bin
rm -rf "$B" && mkdir -p "$B"

say "busybox"
fetch "$BUSYBOX_URL" "$BUSYBOX_SHA256"
unpack busybox-1.36.1.tar.bz2 busybox-1.36.1
cd "$SRC/busybox-1.36.1"
make defconfig > /dev/null
sed -i -e 's/^# CONFIG_STATIC is not set/CONFIG_STATIC=y/' \
       -e 's/^CONFIG_PIE=y/# CONFIG_PIE is not set/' \
       -e 's/^# CONFIG_FEATURE_WGET_HTTPS is not set/CONFIG_FEATURE_WGET_HTTPS=y/' \
       -e 's/^CONFIG_SHA1_HWACCEL=y/# CONFIG_SHA1_HWACCEL is not set/' \
       -e 's/^CONFIG_SHA256_HWACCEL=y/# CONFIG_SHA256_HWACCEL is not set/' .config
{ yes "" || true; } | make oldconfig > /dev/null
make -j"$JOBS" CROSS_COMPILE=$HOST- CONFIG_EXTRA_CFLAGS="$CFLAGS" > "$(log busybox)" 2>&1
make CROSS_COMPILE=$HOST- busybox.links >> "$(log busybox)" 2>&1
cp busybox busybox.links "$B/"

say "libnl"
fetch "$LIBNL_URL" "$LIBNL_SHA256"
unpack libnl-3.11.0.tar.gz libnl-3.11.0
cd "$SRC/libnl-3.11.0"
./configure --host=$HOST --prefix="$SYS" --disable-shared --enable-static \
	--disable-cli --disable-debug > "$(log libnl)" 2>&1
make -j"$JOBS" >> "$(log libnl)" 2>&1
make install >> "$(log libnl)" 2>&1

say "wpa_supplicant"
fetch "$WPA_URL" "$WPA_SHA256"
unpack wpa_supplicant-2.11.tar.gz wpa_supplicant-2.11
cd "$SRC/wpa_supplicant-2.11/wpa_supplicant"
# WEXT is the interface verified with the AR6014G driver; nl80211 as fallback
cat > .config <<'EOF'
CONFIG_DRIVER_WEXT=y
CONFIG_DRIVER_NL80211=y
CONFIG_LIBNL32=y
CONFIG_TLS=internal
CONFIG_INTERNAL_LIBTOMMATH=y
CONFIG_CRYPTO=internal
CONFIG_CTRL_IFACE=y
CONFIG_BACKEND=file
CONFIG_IEEE80211W=y
CONFIG_NO_RANDOM_POOL=y
CONFIG_GETRANDOM=y
CONFIG_DEBUG_FILE=y
EOF
make -j"$JOBS" CC=$CC EXTRA_CFLAGS="$CFLAGS -I$SYS/include/libnl3" \
	LDFLAGS="$LDFLAGS -L$SYS/lib" PKG_CONFIG=pkg-config wpa_supplicant wpa_cli > "$(log wpa)" 2>&1
cp wpa_supplicant wpa_cli "$B/"

say "iw"
fetch "$IW_URL" "$IW_SHA256"
unpack iw-6.9.tar.xz iw-6.9
cd "$SRC/iw-6.9"
make -j"$JOBS" CC=$CC CFLAGS="$CFLAGS -DCONFIG_LIBNL30 $(pkg-config --cflags libnl-genl-3.0)" \
	LDFLAGS="$LDFLAGS" PKG_CONFIG=pkg-config > "$(log iw)" 2>&1
cp iw "$B/"

say "dropbear"
fetch "$DROPBEAR_URL" "$DROPBEAR_SHA256"
unpack dropbear-2025.88.tar.bz2 dropbear-2025.88
cd "$SRC/dropbear-2025.88"
./configure --host=$HOST --disable-zlib --enable-static --disable-lastlog \
	--disable-utmp --disable-utmpx --disable-wtmp --disable-wtmpx \
	--disable-pututline --disable-pututxline > "$(log dropbear)" 2>&1
make -j"$JOBS" PROGRAMS="dropbear dbclient dropbearkey scp" MULTI=1 >> "$(log dropbear)" 2>&1
cp dropbearmulti "$B/"

say "osk (on-screen keyboard)"
python3 "$ROOT/src/osk/mkfont.py" "$SRC/linux-$LINUX_VERSION/lib/fonts/font_8x8.c" "$WORK/font8x8.h"
$CC -static -Os -march=armv6k -mfloat-abi=soft -Wall -Wextra -I"$WORK" \
	-o "$B/osk" "$ROOT/src/osk/osk.c"

$STRIP "$B"/busybox "$B"/wpa_* "$B"/iw "$B"/dropbearmulti "$B"/osk
"$B/busybox" true 2>/dev/null || true   # runs natively on ARM hosts only
ls -l "$B"
