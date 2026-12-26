# Shared setup for all build stages (sourced)
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$ROOT/scripts/versions.sh"

WORK=${WORK:-$ROOT/work}
DL=$WORK/dl            # downloads
SRC=$WORK/src          # unpacked sources
TC=$WORK/toolchain     # arm-linux-musleabi (ARMv6K, soft-float)
ANE=$WORK/arm-none-eabi
TOOLS=$WORK/tools      # host tools: python venv (meson, cmake, firmtool), rustup
SYS=$WORK/sysroot      # static target libraries
STAGE=$WORK/stage      # per-stage outputs
OUT=$ROOT/out          # final SD tree + release zip
JOBS=${JOBS:-$(nproc)}

HOST=arm-linux-musleabi
TARGET_CFLAGS="-Os -march=armv6k -mfloat-abi=soft -ffunction-sections -fdata-sections"

mkdir -p "$DL" "$SRC" "$TOOLS" "$SYS/lib/pkgconfig" "$SYS/include" "$STAGE" "$OUT"
export PATH="$TC/bin:$TOOLS/venv/bin:$TOOLS/cargo/bin:$PATH"
export RUSTUP_HOME=$TOOLS/rustup CARGO_HOME=$TOOLS/cargo

say() { printf '\n==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# fetch "URL [MIRROR...]" SHA256 [NAME] -> $DL/NAME, verified
fetch() {
	local urls=$1 sum=$2 first=${1%% *} url
	local name=${3:-${first##*/}}
	if [ ! -f "$DL/$name" ]; then
		echo "    downloading $name"
		for url in $urls; do
			curl -fL --retry 3 --connect-timeout 30 -o "$DL/$name.part" "$url" && break
			rm -f "$DL/$name.part"
			echo "    $url failed, trying next mirror"
		done
		[ -f "$DL/$name.part" ] || die "download failed: $name"
		mv "$DL/$name.part" "$DL/$name"
	fi
	echo "$sum  $DL/$name" | sha256sum -c --quiet - || die "checksum mismatch: $name"
}

# unpack NAME DIR: extract $DL/NAME into $SRC, fresh, expecting top dir DIR
unpack() {
	rm -rf "$SRC/$2"
	tar -xf "$DL/$1" -C "$SRC"
	[ -d "$SRC/$2" ] || die "unexpected archive layout: $1"
}

# git_at URL COMMIT DIR: shallow checkout of one commit
git_at() {
	local url=$1 commit=$2 dir=$3
	rm -rf "$dir"
	git init -q "$dir"
	git -C "$dir" fetch -q --depth 1 "$url" "$commit" 2>/dev/null || git -C "$dir" fetch -q "$url"
	git -C "$dir" -c advice.detachedHead=false checkout -q "$commit"
}

need_toolchain() { [ -x "$TC/bin/$HOST-gcc" ] || die "run the toolchain stage first"; }
log() { echo "$WORK/logs/$1.log"; }
mkdir -p "$WORK/logs"
