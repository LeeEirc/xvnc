#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
root=$PWD
case "$(uname -s)-$(uname -m)" in
    Darwin-arm64) arch=arm64 ;;
    Darwin-x86_64) arch=amd64 ;;
    *) echo 'Requires macOS on Apple Silicon or Intel' >&2; exit 1 ;;
esac
if [[ ! -x /opt/X11/bin/twm ]]; then
    echo 'Requires XQuartz in /opt/X11' >&2
    exit 1
fi
export MACOSX_DEPLOYMENT_TARGET=14.0
export ACLOCAL_PATH="/opt/X11/share/aclocal:$(brew --prefix)/share/aclocal"
export PKG_CONFIG_PATH="/opt/X11/lib/pkgconfig:/opt/X11/share/pkgconfig"
export LIBTOOLIZE=glibtoolize
export COPYFILE_DISABLE=1
mkdir -p build/sources
work=$(mktemp -d /tmp/xvnc-build.XXXXXXXX)
trap 'rm -rf "$work"' EXIT

fetch() {
    local file="build/sources/$1"
    if [[ ! -f $file ]]; then
        curl -q -fsSL --retry 3 --proto '=https' "$2" -o "$work/$1"
        echo "$3  $work/$1" | shasum -a 256 -c -
        mv "$work/$1" "$file"
    else
        echo "$3  $file" | shasum -a 256 -c -
    fi
}

fetch tiger.tar.gz https://codeload.github.com/TigerVNC/tigervnc/tar.gz/refs/tags/v1.16.2 \
    b107c0c8b8a962594281690366c24186e95c2ea4a169acbc0076aa62ed01f467
fetch xorg.tar.xz https://xorg.freedesktop.org/archive/individual/xserver/xorg-server-21.1.26.tar.xz \
    c8609f9cdafde14de7ec7cb406dac9507add1d536df8d3c3e3d3d9c1cd864066
fetch xtrans.tar.xz https://xorg.freedesktop.org/archive/individual/lib/xtrans-1.6.0.tar.xz \
    faafea166bf2451a173d9d593352940ec6404145c5d1da5c213423ce4d359e92
fetch jpeg.tar.gz https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.2.0/libjpeg-turbo-3.2.0.tar.gz \
    6f30092cef9fb839779646608f4ee14ae3cbac989c47fa05e841b0841f09878e

tiger=$work/tigervnc-1.16.2
server=$tiger/unix/xserver
jpeg=$work/libjpeg-turbo-3.2.0
tar -xf build/sources/tiger.tar.gz -C "$work"
tar -xf build/sources/jpeg.tar.gz -C "$work"
tar -xf build/sources/xorg.tar.xz -C "$server" --strip-components=1
mkdir "$server/os/Xtrans"
tar -xf build/sources/xtrans.tar.xz -C "$server/os/Xtrans" --strip-components=1
patch -d "$server" -p1 < "$tiger/unix/xserver21.patch"
patch -d "$tiger" -p1 < darwin.patch

# Keep the runtime independent of Homebrew's JPEG ABI.
cmake -S "$jpeg" -B "$work/jpeg" -DCMAKE_BUILD_TYPE=Release -DENABLE_SHARED=OFF \
    -DWITH_JPEG8=ON -DWITH_TOOLS=OFF -DWITH_TURBOJPEG=OFF -DCMAKE_INSTALL_PREFIX="$work/prefix"
cmake --build "$work/jpeg" --target install --parallel 2
cmake -S "$tiger" -B "$work/out" -DCMAKE_BUILD_TYPE=Release -DBUILD_VIEWER=OFF \
    -DENABLE_NETTLE=OFF -DENABLE_GNUTLS=OFF -DENABLE_NLS=OFF -DENABLE_H264=OFF \
    -DCMAKE_PREFIX_PATH="$work/prefix;/opt/X11" \
    -DJPEG_INCLUDE_DIR="$work/prefix/include" -DJPEG_LIBRARY="$work/prefix/lib/libjpeg.a"
cmake --build "$work/out" --target unixcommon --parallel 2

cd "$server"
# A macOS update may remove the versioned Perl used by an older Homebrew bottle.
if ! autoreconf --version >/dev/null 2>&1; then
    mkdir "$work/bin"
    for tool in "$(brew --prefix autoconf)"/bin/*; do
        sed '1s|^#!/usr/bin/perl[0-9.]*$|#!/usr/bin/perl|' "$tool" > "$work/bin/${tool##*/}"
        chmod +x "$work/bin/${tool##*/}"
    done
    export PATH="$work/bin:$PATH" AUTOM4TE="$work/bin/autom4te"
    export AUTOCONF="$work/bin/autoconf" AUTOHEADER="$work/bin/autoheader"
fi
autoreconf -fi
./configure --prefix=/opt/X11 --with-pic --without-dtrace --disable-static \
    --disable-dri --disable-dri2 --disable-dri3 --disable-xinerama --disable-xvfb \
    --disable-xnest --disable-xorg --disable-xquartz --disable-xwin --disable-xephyr \
    --disable-kdrive --disable-config-hal --disable-config-udev --disable-glx \
    --disable-docs --disable-devel-docs --disable-unit-tests --disable-xdmcp \
    --disable-listen-tcp --disable-glamor --with-xkb-output=/tmp \
    --with-xkb-path=/opt/X11/share/X11/xkb --with-xkb-bin-directory=/opt/X11/bin \
    --with-default-font-path=/opt/X11/share/fonts/misc,/opt/X11/share/fonts/75dpi,/opt/X11/share/fonts/100dpi,built-ins \
    CPPFLAGS=-I/opt/X11/include LDFLAGS=-L/opt/X11/lib CFLAGS=-O2 CXXFLAGS=-O2
make -j2 TIGERVNC_SRCDIR="$tiger" TIGERVNC_BUILDDIR="$work/out" libvnc_la_LTLIBRARIES=

cd "$root"
mkdir -p "$work/xvnc/licenses"
install -m 755 "$server/hw/vnc/Xvnc" "$work/xvnc/Xvnc"
cp "$tiger"/{LICENCE.TXT,README.rst} "$work/xvnc/licenses/"
cp "$server/COPYING" "$work/xvnc/licenses/xorg"
cp "$server/os/Xtrans/COPYING" "$work/xvnc/licenses/xtrans"
cp "$jpeg"/{LICENSE.md,README.ijg} "$work/xvnc/licenses/"
cp "$jpeg/simd/README.md" "$work/xvnc/licenses/jpeg-simd.md"
codesign --force --sign - "$work/xvnc/Xvnc"
"$work/xvnc/Xvnc" -version
otool -L "$work/xvnc/Xvnc"
cp README.md "$work/xvnc/"
tar -czf build/xvnc-darwin-$arch.tar.gz --uid 0 --gid 0 --uname root --gname wheel -C "$work" xvnc
tar -czf build/xvnc-sources.tar.gz --uid 0 --gid 0 --uname root --gname wheel \
    build.sh test.py darwin.patch LICENSE README.md build/sources/{tiger.tar.gz,xorg.tar.xz,xtrans.tar.xz,jpeg.tar.gz}
cd build
shasum -a 256 xvnc-darwin-$arch.tar.gz xvnc-sources.tar.gz > SHA256SUMS
