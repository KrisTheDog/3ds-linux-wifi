#!/bin/bash
# Build everything: ./build.sh            (all stages)
#                   ./build.sh kernel mc   (selected stages, in the given order)
# Environment: WORK=<build dir> (default ./work), JOBS=<parallel jobs>,
#              NWM_DIR=<firmware folder> to embed Wi-Fi firmware (private use only)
set -euo pipefail
cd "$(dirname "$0")"

STAGES=(toolchain kernel loader userspace mc nettools hyfetch initramfs package)
declare -A SCRIPT=(
	[toolchain]=10-toolchain.sh [kernel]=20-kernel.sh [loader]=30-loader.sh
	[userspace]=40-userspace.sh [mc]=45-mc.sh [nettools]=50-nettools.sh
	[hyfetch]=60-hyfetch.sh [initramfs]=70-initramfs.sh [package]=80-package.sh
)

[ $# -gt 0 ] && STAGES=("$@")
for s in "${STAGES[@]}"; do
	[ -n "${SCRIPT[$s]:-}" ] || { echo "unknown stage: $s (stages: ${!SCRIPT[*]})"; exit 1; }
done

bash scripts/check-deps.sh
for s in "${STAGES[@]}"; do
	echo
	echo "################ $s ################"
	start=$(date +%s)
	bash "scripts/${SCRIPT[$s]}"
	echo "---- $s done in $(( $(date +%s) - start ))s"
done
