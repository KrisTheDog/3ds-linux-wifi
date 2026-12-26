#!/bin/bash
# Kernel: vanilla Linux 5.11.22 + linux-3ds platform port + Cyano3DS kernel port
# (Wi-Fi driver ath6k_legacy fetched from Octoblimp/Android-Eclair-3DS by the
# Cyano3DS scripts at a pinned commit). Output: zImage + DTBs in $STAGE/kernel.
. "$(dirname "$0")/common.sh"
need_toolchain
command -v bc >/dev/null || die "the kernel build needs 'bc' on the host"

KD=$SRC/linux-$LINUX_VERSION
CY=$SRC/cyano3ds
K=$STAGE/kernel
rm -rf "$K" && mkdir -p "$K/smp"

say "sources"
fetch "$LINUX_URL" "$LINUX_SHA256"
unpack "linux-$LINUX_VERSION.tar.xz" "linux-$LINUX_VERSION"
git_at "$CYANO3DS_URL" "$CYANO3DS_COMMIT" "$CY"

say "linux-3ds + Cyano3DS port"
bash "$CY/port/scripts/apply-linux3ds-delta.sh" "$KD" > "$(log kernel-port)" 2>&1
bash "$CY/port/scripts/apply-kernel-port.sh" "$KD" >> "$(log kernel-port)" 2>&1 \
	|| die "kernel port failed, see $(log kernel-port)"
# host tool only: lets scripts/extract-cert build against OpenSSL 4
patch -d "$KD" -p1 -s < "$ROOT/patches/kernel/extract-cert-openssl4.patch"

# The Cyano3DS scripts expect an arm-linux-gnueabi- toolchain; any bare ARM
# compiler works for the kernel, so point that prefix at ours.
W=$WORK/tcwrap
mkdir -p "$W"
for f in "$TC"/bin/$HOST-*; do ln -sf "$f" "$W/arm-linux-gnueabi-${f##*/$HOST-}"; done

say "build"
PATH="$W:$PATH" bash "$CY/port/scripts/build-kernel.sh" "$KD" "$K" > "$(log kernel)" 2>&1 \
	|| die "kernel build failed, see $(log kernel)"
for o in NET CFG80211 CFG80211_WEXT ATH6K_LEGACY CTR_SDHC CTR_LCD_FB INPUT_UINPUT; do
	grep -q "^CONFIG_$o=y" "$KD/.config" || die "CONFIG_$o missing from the kernel config"
done
cp "$KD/.config" "$K/kernel.config"

# Default DTBs boot one core (as Cyano3DS releases do, Wi-Fi was verified
# that way); the smp/ copies boot all cores.
mv "$K"/nintendo3ds_*-maxcpus1.dtb "$WORK/" 2>/dev/null || true
cp "$K"/nintendo3ds_ktr.dtb "$K"/nintendo3ds_ctr.dtb "$K/smp/"
for t in ktr ctr; do
	sed -i 's/bootargs = "fbcon=rotate:1/bootargs = "maxcpus=1 fbcon=rotate:1/' "$KD/arch/arm/boot/dts/nintendo3ds_$t.dts"
done
PATH="$W:$PATH" make -C "$KD" ARCH=arm CROSS_COMPILE=arm-linux-gnueabi- dtbs >> "$(log kernel)" 2>&1
cp "$KD"/arch/arm/boot/dts/nintendo3ds_{ktr,ctr}.dtb "$K/"
grep -q 'maxcpus=1' "$K/nintendo3ds_ktr.dtb" || die "single-core DTB not built"
ls -l "$K" "$K/smp"
