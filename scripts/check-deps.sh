#!/bin/bash
# Check the host tools the build needs (see BUILDING.md)
missing=()
for c in gcc g++ make git curl python3 patch bison flex bc perl tar xz gzip bzip2 \
	cpio file pkg-config tic infocmp m4; do
	command -v "$c" >/dev/null 2>&1 || missing+=("$c")
done
python3 -c 'import venv, ensurepip' 2>/dev/null || missing+=("python3-venv")
echo '#include <openssl/ssl.h>' | gcc -E -x c - >/dev/null 2>&1 || missing+=("openssl headers (libssl-dev / openssl-devel)")
if [ ${#missing[@]} -gt 0 ]; then
	echo "Missing host tools: ${missing[*]}" >&2
	echo "Debian/Ubuntu: sudo apt install build-essential git curl python3 python3-venv bison flex bc \\" >&2
	echo "    perl xz-utils bzip2 cpio file pkg-config ncurses-bin m4 libssl-dev" >&2
	exit 1
fi
case $(uname -m) in x86_64|aarch64) ;; *) echo "Host must be x86_64 or aarch64 (prebuilt arm-none-eabi)" >&2; exit 1 ;; esac
