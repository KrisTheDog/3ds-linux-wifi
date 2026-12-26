#!/bin/bash
# Assemble linux/initramfs.cpio.gz from rootfs/ + the userspace binaries.
# Optional: NWM_DIR=<folder with the 4 Wi-Fi firmware files> embeds them
# (otherwise they are loaded from sd:/linux/firmware at boot).
. "$(dirname "$0")/common.sh"
KD=$SRC/linux-$LINUX_VERSION
B=$STAGE/bin
[ -x "$B/busybox" ] || die "run the userspace stage first"
[ -f "$KD/usr/gen_init_cpio.c" ] || die "run the kernel stage first"

I=$STAGE/initramfs
R=$WORK/initramfs-root
rm -rf "$I" "$R" && mkdir -p "$I" "$R"

say "initramfs"
fetch "$CACERT_URL" "$CACERT_SHA256"
cp -a "$ROOT/rootfs/." "$R/"
cd "$R"
mkdir -p bin sbin usr/bin usr/sbin proc sys dev tmp run mnt/sd root var/log var/empty \
	lib/firmware etc/profile.d etc/dropbear etc/ssl/certs
chmod +x etc/init.d/* usr/bin/* usr/share/udhcpc/default.script

install -m 755 "$B/busybox" bin/busybox
# applet list generated at build time (works on any host architecture)
while read -r a; do
	[ -e "$a" ] || ln -s /bin/busybox "$a"
done < <(sed -n 's|^/||p' "$B/busybox.links")
ln -sf bin/busybox init
install -m 755 "$B/wpa_supplicant" "$B/wpa_cli" "$B/iw" "$B/osk" usr/sbin/
install -m 755 "$B/dropbearmulti" usr/sbin/dropbearmulti
for a in dropbear dropbearkey dbclient; do ln -sf dropbearmulti usr/sbin/$a; done
ln -sf ../sbin/dropbearmulti usr/bin/scp
ln -sf ../sbin/dropbearmulti usr/bin/ssh
ln -sf /proc/mounts etc/mtab
install -m 644 "$DL/${CACERT_URL##*/}" etc/ssl/certs/ca-certificates.crt
ln -sf certs/ca-certificates.crt etc/ssl/cert.pem

if [ -n "${NWM_DIR:-}" ]; then
	mkdir -p lib/firmware/ath6k/AR6002/nwm
	for f in stub_data.bin stub_code.bin main_type4.bin database.bin; do
		install -m 644 "$NWM_DIR/$f" lib/firmware/ath6k/AR6002/nwm/
	done
	echo "    embedded Wi-Fi firmware from $NWM_DIR (do not publish this image)"
fi

for f in init etc/init.d/rcS usr/sbin/osk usr/sbin/wpa_supplicant usr/bin/wifi-connect \
	bin/sh etc/ssl/certs/ca-certificates.crt etc/lynx.cfg etc/os-release; do
	[ -e "$f" ] || [ -L "$f" ] || die "initramfs is missing $f"
done

# gen_init_cpio: everything owned by root, plus the device nodes init needs
make -C "$KD" ARCH=arm usr/gen_init_cpio > /dev/null 2>&1 || cc -o "$KD/usr/gen_init_cpio" "$KD/usr/gen_init_cpio.c"
LIST=$WORK/initramfs.list
{
	echo "nod /dev/console 0600 0 0 c 5 1"
	echo "nod /dev/null 0666 0 0 c 1 3"
	find . -mindepth 1 | sort | while read -r p; do
		n=${p#.}
		m=$(stat -c %a "$p")
		if [ -L "$p" ]; then
			echo "slink $n $(readlink "$p") 777 0 0"
		elif [ -d "$p" ]; then
			echo "dir $n $m 0 0"
		else
			echo "file $n $R$n $m 0 0"
		fi
	done
} > "$LIST"
"$KD/usr/gen_init_cpio" "$LIST" | gzip -9n > "$I/initramfs.cpio.gz"
size=$(stat -c %s "$I/initramfs.cpio.gz")
# firm_linux_loader loads it at 0x27800000; the DTB declares an 8 MiB window
[ "$size" -lt $((8 * 1024 * 1024)) ] || die "initramfs is $size bytes, over the 8 MiB loader window"
# zero-fill the window so the kernel skips the rest as padding
truncate -s 8M "$I/initramfs.cpio.gz"
echo "    initramfs: $size bytes compressed (padded to 8 MiB)"
