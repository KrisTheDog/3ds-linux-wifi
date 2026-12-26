# Pinned build inputs: every download is verified against these SHA-256 sums.
# shellcheck disable=SC2034

RELEASE_VERSION=1.0.0

# --- toolchains ---------------------------------------------------------------
MUSL_CROSS_MAKE_URL=https://github.com/richfelker/musl-cross-make.git
MUSL_CROSS_MAKE_COMMIT=33ed1915d66485ac9a5efd5995410bca6cd8ff26
GCC_VERSION=14.3.0

ARM_NONE_EABI_VERSION=14.2.rel1
ARM_NONE_EABI_URL_BASE=https://developer.arm.com/-/media/Files/downloads/gnu/14.2.rel1/binrel
ARM_NONE_EABI_SHA256_x86_64=62a63b981fe391a9cbad7ef51b17e49aeaa3e7b0d029b36ca1e9c3b2a9b78823
ARM_NONE_EABI_SHA256_aarch64=87330bab085dd8749d4ed0ad633674b9dc48b237b61069e3b481abd364d0a684

RUST_VERSION=1.101.0
MESON_VERSION=1.13.1

# --- kernel / loader (Cyano3DS port on top of linux-3ds) --------------------------
LINUX_VERSION=5.11.22
LINUX_URL=https://cdn.kernel.org/pub/linux/kernel/v5.x/linux-5.11.22.tar.xz
LINUX_SHA256=11027c6114eb916edbcc37897226fb6263b2931911d2d5093550473ce1a57600

CYANO3DS_URL=https://github.com/roastme/cyano3ds.git
CYANO3DS_COMMIT=bf4cc37adebb108544f04743b5b644d0c9f53656

# --- userspace -----------------------------------------------------------------
BUSYBOX_URL=https://busybox.net/downloads/busybox-1.36.1.tar.bz2
BUSYBOX_SHA256=b8cc24c9574d809e7279c3be349795c5d5ceb6fdf19ca709f80cde50e47de314
WPA_URL=https://w1.fi/releases/wpa_supplicant-2.11.tar.gz
WPA_SHA256=912ea06f74e30a8e36fbb68064d6cdff218d8d591db0fc5d75dee6c81ac7fc0a
LIBNL_URL=https://github.com/thom311/libnl/releases/download/libnl3_11_0/libnl-3.11.0.tar.gz
LIBNL_SHA256=2a56e1edefa3e68a7c00879496736fdbf62fc94ed3232c0baba127ecfa76874d
IW_URL=https://mirrors.edge.kernel.org/pub/software/network/iw/iw-6.9.tar.xz
IW_SHA256=3f2db22ad41c675242b98ae3942dbf3112548c60a42ff739210f2de4e98e4894
DROPBEAR_URL=https://matt.ucc.asn.au/dropbear/releases/dropbear-2025.88.tar.bz2
DROPBEAR_SHA256=783f50ea27b17c16da89578fafdb6decfa44bb8f6590e5698a4e4d3672dc53d4
CACERT_URL=https://curl.se/ca/cacert-2026-12-03.pem
CACERT_SHA256=e356a5219f234da64b8589947e3a6f1ed9fc0906358c8d354d804bf3c0ff2f12

OPENSSL_URL=https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz
OPENSSL_SHA256=809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03
CURL_URL=https://curl.se/download/curl-8.24.0.tar.xz
CURL_SHA256=fc2186817a3966cc99567da5d7284bcd5ed0538d654a634f666ebeeeebe4b174
GIT_URL=https://mirrors.edge.kernel.org/pub/software/scm/git/git-2.56.1.tar.xz
GIT_SHA256=f0b0bf89264b9bd2e1c640363e7529643989da76281600473c50745cd34a607f
LYNX_URL=https://invisible-island.net/archives/lynx/tarballs/lynx2.9.3.tar.gz
LYNX_SHA256=6e99e46980974a6d89eceefbb26ca8c7aa7702b78ecb5bad383b859af225d052
NANO_URL="https://ftp.gnu.org/gnu/nano/nano-9.4.tar.xz https://www.nano-editor.org/dist/v9/nano-9.4.tar.xz"
NANO_SHA256=f3b688f50d7458cd6cfcea1200a8dad7405fe92da7036200eb7ecf42480c99be

NCURSES_URL=https://ftp.gnu.org/gnu/ncurses/ncurses-6.6.tar.gz
NCURSES_SHA256=355b4cbbed880b0381a04c46617b7656e362585d52e9cf84a67e2009b749ff11
GLIB_URL=https://download.gnome.org/sources/glib/2.84/glib-2.84.4.tar.xz
GLIB_SHA256=8a9ea10943c36fc117e253f80c91e477b673525ae45762942858aef57631bb90
MC_URL=https://ftp.osuosl.org/pub/midnightcommander/mc-4.8.33.tar.xz
MC_SHA256=cae149d42f844e5185d8c81d7db3913a8fa214c65f852200a9d896b468af164c

FASTFETCH_URL=https://github.com/fastfetch-cli/fastfetch/archive/refs/tags/2.73.1.tar.gz
FASTFETCH_SHA256=56c00419319b5d5ea33c927da7977c08fcbf52e4a330d83cbd146d653482d71e
HYFETCH_URL=https://github.com/hykilpikonna/hyfetch.git
HYFETCH_COMMIT=0151630a356e3b8ec9ce4f9f188921e13b614a7c   # tag 2.1.1
CROSSTERM_URL=https://static.crates.io/crates/crossterm/crossterm-0.29.0.crate
CROSSTERM_SHA256=d8b9f2e4c67f833b660cdb0a3523065869fb35570177239812ed4c905aeff87b
