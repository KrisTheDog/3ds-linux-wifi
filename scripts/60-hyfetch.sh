#!/bin/bash
# hyfetch 2.1.1 (Rust) with a static fastfetch embedded in the binary.
# Patches: embed/unpack fastfetch, work without PATH, generic Tux logo when
# neofetch (bash) is unavailable; crossterm keyboard input without Unix
# sockets (the 3DS kernel config has no CONFIG_NET in some setups).
# Output: $STAGE/hyfetch/hyfetch
. "$(dirname "$0")/common.sh"
need_toolchain
command -v cargo >/dev/null || die "run the toolchain stage first (rust)"

H=$STAGE/hyfetch
rm -rf "$H" && mkdir -p "$H"

say "fastfetch"
fetch "$FASTFETCH_URL" "$FASTFETCH_SHA256" fastfetch-2.73.1.tar.gz
unpack fastfetch-2.73.1.tar.gz fastfetch-2.73.1
mkdir -p "$WORK/empty-sysroot/lib/pkgconfig"
cat > "$WORK/fastfetch-toolchain.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR arm)
set(CMAKE_C_COMPILER $TC/bin/$HOST-gcc)
set(CMAKE_AR $TC/bin/$HOST-gcc-ar)
set(CMAKE_RANLIB $TC/bin/$HOST-gcc-ranlib)
set(CMAKE_STRIP $TC/bin/$HOST-strip)
set(CMAKE_C_FLAGS_INIT "-march=armv6k -mfloat-abi=soft")
set(CMAKE_FIND_ROOT_PATH $TC/$HOST $WORK/empty-sysroot)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF
FB=$WORK/fastfetch-build
rm -rf "$FB"
PKG_CONFIG_LIBDIR=$WORK/empty-sysroot/lib/pkgconfig PKG_CONFIG_PATH= \
cmake -S "$SRC/fastfetch-2.73.1" -B "$FB" -G Ninja \
	-DCMAKE_TOOLCHAIN_FILE="$WORK/fastfetch-toolchain.cmake" -DCMAKE_BUILD_TYPE=MinSizeRel \
	-DBINARY_LINK_TYPE=static -DIS_MUSL=ON -DBUILD_FLASHFETCH=OFF -DBUILD_TESTS=OFF \
	-DSET_TWEAK=OFF -DINSTALL_LICENSE=OFF \
	-DENABLE_IMAGE_LOGO=OFF -DENABLE_ZLIB=OFF -DENABLE_LUA=OFF -DENABLE_LIBZFS=OFF \
	-DENABLE_EGL=OFF -DENABLE_GLX=OFF -DENABLE_OPENCL=OFF -DENABLE_ELF=OFF \
	-DENABLE_VULKAN=OFF -DENABLE_WAYLAND=OFF -DENABLE_XCB_RANDR=OFF -DENABLE_XRANDR=OFF \
	-DENABLE_DRM=OFF -DENABLE_DRM_AMDGPU=OFF -DENABLE_GIO=OFF -DENABLE_DCONF=OFF \
	-DENABLE_DBUS=OFF -DENABLE_SQLITE3=OFF -DENABLE_RPM=OFF -DENABLE_PULSE=OFF \
	-DENABLE_DIRECTX_HEADERS=OFF > "$(log fastfetch)" 2>&1
ninja -C "$FB" >> "$(log fastfetch)" 2>&1
cp "$FB/fastfetch" "$WORK/fastfetch"

say "hyfetch"
git_at "$HYFETCH_URL" "$HYFETCH_COMMIT" "$SRC/hyfetch"
fetch "$CROSSTERM_URL" "$CROSSTERM_SHA256"
rm -rf "$SRC/crossterm-0.29.0" "$SRC/crossterm-patched"
tar -xzf "$DL/crossterm-0.29.0.crate" -C "$SRC"
mv "$SRC/crossterm-0.29.0" "$SRC/crossterm-patched"     # path used by the hyfetch patch
patch -d "$SRC/crossterm-patched" -p1 -s < "$ROOT/patches/hyfetch/crossterm-0.29.0-no-unix-sockets.patch"
git -C "$SRC/hyfetch" apply "$ROOT/patches/hyfetch/hyfetch-3ds.patch"

export HYF_EMBED_FASTFETCH=$WORK/fastfetch
export HYF_EMBED_FASTFETCH_ID=$(sha256sum "$WORK/fastfetch" | cut -c1-12)
export CARGO_TARGET_ARM_UNKNOWN_LINUX_MUSLEABI_LINKER=$HOST-gcc
export CC_arm_unknown_linux_musleabi=$HOST-gcc
export CFLAGS_arm_unknown_linux_musleabi="-march=armv6k -mfloat-abi=soft"
export RUSTFLAGS="-C target-feature=+crt-static"
cd "$SRC/hyfetch"
cargo build --release --target arm-unknown-linux-musleabi -p hyfetch > "$(log hyfetch)" 2>&1 \
	|| die "hyfetch build failed, see $(log hyfetch)"
$HOST-strip -o "$H/hyfetch" target/arm-unknown-linux-musleabi/release/hyfetch
file "$H/hyfetch" | grep -q 'statically linked' || die "hyfetch is not statically linked"
ls -l "$H"
