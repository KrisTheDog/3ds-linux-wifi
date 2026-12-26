#!/bin/bash
# Assemble the SD card tree in out/sd and the release zip + checksums.
. "$(dirname "$0")/common.sh"
for d in kernel loader initramfs mc net hyfetch; do
	[ -d "$STAGE/$d" ] || die "missing stage output: $d (run ./build.sh)"
done

S=$OUT/sd
L=$S/linux
rm -rf "$S" && mkdir -p "$S/luma/payloads" "$S/gm9/luascripts" "$L/bin" "$L/smp" \
	"$L/firmware/ath6k/AR6002/nwm" "$L/ssh"

say "SD card tree"
cp "$STAGE/loader/firm_linux_loader.firm" "$S/luma/payloads/"
cp "$STAGE/kernel/zImage" "$STAGE/kernel/nintendo3ds_ktr.dtb" "$STAGE/kernel/nintendo3ds_ctr.dtb" "$L/"
cp "$STAGE/kernel/smp/"*.dtb "$L/smp/"
cp "$STAGE/loader/arm9linuxfw.bin" "$STAGE/initramfs/initramfs.cpio.gz" "$L/"
cp "$STAGE/mc/mc" "$STAGE/hyfetch/hyfetch" "$L/bin/"
cp -r "$STAGE/net/linux/." "$L/"
cp "$ROOT/sd-extra/linux/config.txt.example" "$ROOT/sd-extra/linux/wpa_supplicant.conf.example" "$L/"
cp "$ROOT/tools/WifiFirmwareForLinux.lua" "$S/gm9/luascripts/"
cat > "$L/firmware/ath6k/AR6002/nwm/PUT_FIRMWARE_HERE.txt" <<'EOF'
The Wi-Fi firmware (Nintendo's, from your own console) goes here:
  stub_data.bin  stub_code.bin  main_type4.bin  database.bin
Run gm9/luascripts/WifiFirmwareForLinux.lua in GodMode9 to create them.
EOF
echo "Optional: authorized_keys (your SSH public keys) for SSH=1 in config.txt" > "$L/ssh/README.txt"
cp "$ROOT/LICENSES.md" "$S/linux/LICENSES.md"

# Never ship Nintendo firmware
if find "$S" -path '*nwm*' -name '*.bin' | grep -q .; then
	die "Wi-Fi firmware found in the SD tree, refusing to package"
fi

say "release zip"
# fixed name: the Universal-Updater script downloads exactly this asset
Z=$OUT/3ds-linux-wifi.zip
rm -f "$Z"
python3 - "$S" "$Z" <<'PY'
import os, sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for d, dirs, files in os.walk(src):
        dirs.sort()
        for f in sorted(files):
            p = os.path.join(d, f)
            z.write(p, os.path.relpath(p, src))
PY
(cd "$OUT" && sha256sum "${Z##*/}" > SHA256SUMS)
cp "$STAGE/kernel/kernel.config" "$OUT/kernel-$LINUX_VERSION.config"
du -sh --apparent-size "$S"
ls -l "$OUT"
cat "$OUT/SHA256SUMS"
