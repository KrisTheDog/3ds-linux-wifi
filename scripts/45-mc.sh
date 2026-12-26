#!/bin/bash
# ncursesw (static, built-in terminfo for common terminals), glib (+ zlib, pcre2
# via its meson wraps) and Midnight Commander as a single file: its data files
# (skins, syntax, help, ext.d, ...) are embedded and unpacked to ~/.cache on
# first run. Output: $STAGE/mc/mc. ncursesw/zlib are reused by later stages.
. "$(dirname "$0")/common.sh"
need_toolchain

export CC=$HOST-gcc AR=$HOST-ar RANLIB=$HOST-ranlib STRIP=$HOST-strip
export CFLAGS="$TARGET_CFLAGS"
export PKG_CONFIG_LIBDIR=$SYS/lib/pkgconfig PKG_CONFIG_PATH=
M=$STAGE/mc
rm -rf "$M" && mkdir -p "$M"

say "ncurses"
fetch "$NCURSES_URL" "$NCURSES_SHA256"
unpack ncurses-6.6.tar.gz ncurses-6.6
cd "$SRC/ncurses-6.6"
./configure --host=$HOST --prefix="$SYS" \
	--without-shared --with-normal --without-debug --without-cxx --without-cxx-binding \
	--without-ada --without-tests --without-progs --without-manpages --disable-db-install \
	--enable-widec --enable-pc-files --with-pkg-config-libdir="$SYS/lib/pkgconfig" \
	--with-fallbacks=linux,vt100,vt102,vt220,xterm,xterm-color,xterm-256color,screen,screen-256color,tmux,tmux-256color,ansi,dumb \
	--with-terminfo-dirs=/etc/terminfo:/usr/share/terminfo:/lib/terminfo \
	--with-default-terminfo-dir=/usr/share/terminfo \
	> "$(log ncurses)" 2>&1
make -j"$JOBS" >> "$(log ncurses)" 2>&1
make install >> "$(log ncurses)" 2>&1
ln -sfn ncursesw "$SYS/include/ncurses"

say "glib"
fetch "$GLIB_URL" "$GLIB_SHA256"
unpack glib-2.84.4.tar.xz glib-2.84.4
cat > "$WORK/meson-cross.ini" <<EOF
[binaries]
c = '$TC/bin/$HOST-gcc'
ar = '$TC/bin/$HOST-ar'
strip = '$TC/bin/$HOST-strip'
pkg-config = 'pkg-config'

[properties]
pkg_config_libdir = '$SYS/lib/pkgconfig'

[built-in options]
c_args = ['-Os', '-march=armv6k', '-mfloat-abi=soft']
c_link_args = ['-static']

[host_machine]
system = 'linux'
cpu_family = 'arm'
cpu = 'armv6k'
endian = 'little'
EOF
cd "$SRC/glib-2.84.4"
meson setup build --cross-file "$WORK/meson-cross.ini" --prefix="$SYS" --libdir=lib \
	--default-library=static --buildtype=minsize --wrap-mode=default \
	-Dtests=false -Dintrospection=disabled -Ddocumentation=false -Dman-pages=disabled \
	-Dnls=disabled -Dselinux=disabled -Dxattr=false -Dlibmount=disabled \
	-Dsysprof=disabled -Dglib_debug=disabled -Dglib_assert=false -Dglib_checks=false \
	-Dlibelf=disabled -Dbsymbolic_functions=false \
	-Dpcre2:jit=disabled -Dpcre2:test=false -Dpcre2:grep=false > "$(log glib)" 2>&1
ninja -C build >> "$(log glib)" 2>&1
meson install -C build >> "$(log glib)" 2>&1

say "mc"
fetch "$MC_URL" "$MC_SHA256"
unpack mc-4.8.33.tar.xz mc-4.8.33
E=$WORK/mc-embed
rm -rf "$E" && mkdir -p "$E/empty"
cp "$ROOT"/src/mc-embed/* "$E/"
$CC $CFLAGS -I"$SYS/include" -c "$E/mc3ds_embed.c" -o "$E/mc3ds_embed.o"
python3 "$E/pack.py" "$E/empty" "$E/blob.c" > /dev/null
$CC $CFLAGS -c "$E/blob.c" -o "$E/blob.o"

cd "$SRC/mc-4.8.33"
# Install paths use a placeholder prefix rewritten at runtime to the folder
# the embedded data is unpacked to (see src/mc-embed/mc3ds.h)
./configure --host=$HOST --prefix=/__MC3DS_ROOT__ \
	--disable-shared --enable-static --with-screen=ncurses \
	--without-gpm-mouse --without-x --disable-nls --disable-vfs-sftp --disable-aspell \
	--enable-charset --with-search-engine=glib \
	CPPFLAGS="-I$SYS/include -I$SYS/include/ncursesw -include $E/mc3ds.h" \
	LDFLAGS="-static -L$SYS/lib -Wl,--gc-sections" \
	LIBS="$(pkg-config --static --libs glib-2.0) -lncursesw -lz" > "$(log mc)" 2>&1
for mf in src/Makefile src/vfs/extfs/Makefile src/vfs/shell/Makefile; do
	sed -i -E 's/-D(DATADIR|SYSCONFDIR|LIBEXECDIR|EXTHELPERSDIR)=/-DMC3DS_\1=/g' $mf
done
sed -i "s|^mc_LDADD = .*|& -all-static $E/mc3ds_embed.o $E/blob.o|" src/Makefile
make -j"$JOBS" >> "$(log mc)" 2>&1

rm -rf "$WORK/mc-stage"
make install DESTDIR="$WORK/mc-stage" >> "$(log mc)" 2>&1
R=$WORK/mc-stage/__MC3DS_ROOT__
rm -rf "$R/bin" "$R/share/man" "$R/share/locale"
python3 "$E/pack.py" "$R" "$E/blob.c"
$CC $CFLAGS -c "$E/blob.c" -o "$E/blob.o"
rm -f src/mc && make -C src mc >> "$(log mc)" 2>&1
$STRIP -o "$M/mc" src/mc
file "$M/mc" | grep -q 'statically linked' || die "mc is not statically linked"
ls -l "$M"
