#!/bin/bash
# OpenSSL, curl, git, lynx, nano (static). Output: $STAGE/net/linux/{bin,libexec,share,etc}
. "$(dirname "$0")/common.sh"
need_toolchain
[ -f "$SYS/lib/libncursesw.a" ] || die "run the mc stage first (it builds ncursesw)"
[ -f "$SYS/lib/libz.a" ] || die "run the mc stage first (glib builds zlib)"

export CC=$HOST-gcc AR=$HOST-ar RANLIB=$HOST-ranlib STRIP=$HOST-strip
export CFLAGS="$TARGET_CFLAGS" LDFLAGS="-static -Wl,--gc-sections"
export PKG_CONFIG_LIBDIR=$SYS/lib/pkgconfig PKG_CONFIG_PATH=
CA=/etc/ssl/certs/ca-certificates.crt   # shipped in the initramfs
O=$STAGE/net/linux
rm -rf "$STAGE/net" && mkdir -p "$O/bin"

say "openssl"
fetch "$OPENSSL_URL" "$OPENSSL_SHA256"
unpack openssl-3.5.10.tar.gz openssl-3.5.10
cd "$SRC/openssl-3.5.10"
./Configure linux-armv4 no-shared no-tests no-docs no-module no-engine \
	--prefix="$SYS" --libdir=lib --openssldir=/etc/ssl $CFLAGS > "$(log openssl)" 2>&1
make -j"$JOBS" >> "$(log openssl)" 2>&1
make install_sw >> "$(log openssl)" 2>&1

say "curl"
fetch "$CURL_URL" "$CURL_SHA256"
unpack curl-8.24.0.tar.xz curl-8.24.0
cd "$SRC/curl-8.24.0"
./configure --host=$HOST --prefix="$SYS" --disable-shared --enable-static \
	--with-openssl="$SYS" --with-zlib="$SYS" --with-ca-bundle=$CA --without-ca-path \
	--without-libpsl --without-brotli --without-zstd --without-nghttp2 \
	--without-libidn2 --without-librtmp --disable-ldap --disable-docs --disable-manual \
	--enable-ipv6 --disable-ntlm LIBS="-latomic" > "$(log curl)" 2>&1
make -j"$JOBS" >> "$(log curl)" 2>&1
# libtool drops -static; relink the curl program fully static
rm -f src/curl && make -C src curl LDFLAGS="-all-static -Wl,--gc-sections" >> "$(log curl)" 2>&1
make install >> "$(log curl)" 2>&1
cp src/curl "$O/bin/curl"

say "git"
fetch "$GIT_URL" "$GIT_SHA256"
unpack git-2.56.1.tar.xz git-2.56.1
cd "$SRC/git-2.56.1"
# RUNTIME_PREFIX: helpers, templates and system config are found relative to
# the binary (sd:/linux/bin/git -> sd:/linux/libexec/git-core, ...)
GITOPTS=(
	CC=$CC AR=$AR CFLAGS="$CFLAGS" LDFLAGS="$LDFLAGS"
	uname_S=Linux uname_M=armv6l uname_O=GNU/Linux uname_R=5.11 uname_P=unknown uname_V=1
	prefix=/ RUNTIME_PREFIX=YesPlease gitexecdir=libexec/git-core
	template_dir=share/git-core/templates sysconfdir=etc
	NO_GETTEXT=YesPlease NO_TCLTK=YesPlease NO_PERL=YesPlease NO_PYTHON=YesPlease
	NO_EXPAT=YesPlease NO_REGEX=NeedsStartEnd NO_INSTALL_HARDLINKS=YesPlease NO_RUST=YesPlease
	CURL_CONFIG="$SYS/bin/curl-config" OPENSSLDIR="$SYS" ZLIB_PATH="$SYS"
	CURL_LDFLAGS="$("$SYS/bin/curl-config" --static-libs)"
)
make -j"$JOBS" "${GITOPTS[@]}" all > "$(log git)" 2>&1
rm -rf "$WORK/git-stage"
make "${GITOPTS[@]}" DESTDIR="$WORK/git-stage" install >> "$(log git)" 2>&1
cp "$WORK/git-stage/bin/git" "$O/bin/git"
mkdir -p "$O/libexec/git-core" "$O/share/git-core" "$O/etc"
# FAT has no hardlinks/symlinks: real copies of the HTTP(S) transport helper
cp "$WORK/git-stage/libexec/git-core/git-remote-http" "$O/libexec/git-core/git-remote-http"
cp "$WORK/git-stage/libexec/git-core/git-remote-http" "$O/libexec/git-core/git-remote-https"
cp -r "$WORK/git-stage/share/git-core/templates" "$O/share/git-core/"
cp "$ROOT/sd-extra/linux/etc/gitconfig" "$O/etc/gitconfig"

say "lynx"
fetch "$LYNX_URL" "$LYNX_SHA256"
unpack lynx2.9.3.tar.gz lynx2.9.3
cd "$SRC/lynx2.9.3"
./configure --host=$HOST --prefix=/usr --sysconfdir=/etc \
	--with-screen=ncursesw --with-curses-dir="$SYS" \
	--with-ssl="$SYS" --with-zlib --disable-nls --enable-default-colors \
	--enable-ipv6 --disable-full-paths --without-x \
	CPPFLAGS="-I$SYS/include -I$SYS/include/ncursesw" LDFLAGS="$LDFLAGS -L$SYS/lib" \
	LIBS="-lncursesw -lssl -lcrypto -lz -latomic" > "$(log lynx)" 2>&1
make -j"$JOBS" >> "$(log lynx)" 2>&1
cp lynx "$O/bin/lynx"

say "nano"
fetch "$NANO_URL" "$NANO_SHA256"
unpack nano-9.4.tar.xz nano-9.4
cd "$SRC/nano-9.4"
./configure --host=$HOST --prefix=/usr --sysconfdir=/etc --disable-nls --enable-utf8 \
	--disable-libmagic --disable-speller \
	CPPFLAGS="-I$SYS/include -I$SYS/include/ncursesw" LDFLAGS="$LDFLAGS -L$SYS/lib" \
	NCURSESW_CFLAGS="-I$SYS/include/ncursesw" NCURSESW_LIBS="-lncursesw" > "$(log nano)" 2>&1
make -j"$JOBS" >> "$(log nano)" 2>&1
cp src/nano "$O/bin/nano"
mkdir -p "$O/share/nano" && cp syntax/*.nanorc "$O/share/nano/"

$STRIP "$O/bin/curl" "$O/bin/git" "$O/bin/lynx" "$O/bin/nano" "$O"/libexec/git-core/*
for f in "$O/bin/curl" "$O/bin/git" "$O/bin/lynx" "$O/bin/nano"; do
	file "$f" | grep -q 'statically linked' || die "$f is not statically linked"
done
ls -l "$O/bin" "$O/libexec/git-core"
