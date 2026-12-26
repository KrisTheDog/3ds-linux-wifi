#!/bin/bash
# Toolchains: arm-linux-musleabi (ARMv6K soft-float, static musl), arm-none-eabi
# (bare-metal, for the loader), Python tools (meson/ninja/cmake), Rust.
. "$(dirname "$0")/common.sh"

if [ ! -x "$TC/bin/$HOST-gcc" ]; then
	say "musl cross toolchain (takes a while)"
	M=$SRC/musl-cross-make
	git_at "$MUSL_CROSS_MAKE_URL" "$MUSL_CROSS_MAKE_COMMIT" "$M"
	# keep downloads across runs
	mkdir -p "$DL/musl-cross-make"
	ln -sfn "$DL/musl-cross-make" "$M/sources"
	# -std=gnu++11: GCC 14's libcody needs exactly C++11; new host compilers default to C++20
	cat > "$M/config.mak" <<-EOF
	TARGET = $HOST
	OUTPUT = $TC
	GCC_VER = $GCC_VERSION
	GCC_CONFIG += --with-arch=armv6k --with-float=soft --enable-languages=c
	COMMON_CONFIG += CFLAGS="-O2 -g0" CXXFLAGS="-O2 -g0 -std=gnu++11" LDFLAGS="-s"
	EOF
	# fetch (hash-checked by musl-cross-make) before the parallel build; retry flaky mirrors
	for i in 1 2 3 4; do
		make -C "$M" extract_all > "$(log toolchain)" 2>&1 && break
		[ $i = 4 ] && die "toolchain source download failed, see $(log toolchain)"
		echo "    download failed, retrying"; sleep 5
	done
	make -C "$M" -j"$JOBS" install >> "$(log toolchain)" 2>&1 || die "toolchain build failed, see $(log toolchain)"
	# libtool .la files make static links pick shared libatomic
	find "$TC" -name '*.la' -delete
fi
"$TC/bin/$HOST-gcc" --version | head -1

if [ ! -x "$ANE/bin/arm-none-eabi-gcc" ]; then
	say "arm-none-eabi $ARM_NONE_EABI_VERSION"
	arch=$(uname -m)
	case $arch in
		x86_64) sum=$ARM_NONE_EABI_SHA256_x86_64 ;;
		aarch64) sum=$ARM_NONE_EABI_SHA256_aarch64 ;;
		*) die "no prebuilt arm-none-eabi for host $arch" ;;
	esac
	name=arm-gnu-toolchain-$ARM_NONE_EABI_VERSION-$arch-arm-none-eabi
	fetch "$ARM_NONE_EABI_URL_BASE/$name.tar.xz" "$sum"
	rm -rf "$ANE" "$WORK/$name"
	tar -xf "$DL/$name.tar.xz" -C "$WORK"
	mv "$WORK/$name" "$ANE"
fi

if [ ! -x "$TOOLS/venv/bin/meson" ]; then
	say "python tools"
	python3 -m venv "$TOOLS/venv"
	"$TOOLS/venv/bin/pip" install -q "meson==$MESON_VERSION" ninja cmake
fi

if [ ! -x "$TOOLS/cargo/bin/rustc" ]; then
	say "rust $RUST_VERSION"
	curl -sSf https://sh.rustup.rs | sh -s -- -y -q --no-modify-path --profile minimal \
		--default-toolchain "$RUST_VERSION" -t arm-unknown-linux-musleabi > "$(log rustup)" 2>&1
fi
rustc --version
