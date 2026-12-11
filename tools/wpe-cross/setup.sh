#!/bin/bash
# Colab VM: Arch x86_64 toolchain chroot at /arch, Arch Linux ARM sysroot at /arch/sysroot,
# enzim-webkit source at /arch/src/webkit. Log: /root/setup.log
set -euxo pipefail
cd /root
A=/arch
if [ ! -x $A/usr/bin/pacman ]; then
  curl -fsSL -o boot.tar.zst https://geo.mirror.pkgbuild.com/iso/latest/archlinux-bootstrap-x86_64.tar.zst
  apt-get install -y -qq zstd >/dev/null 2>&1 || true
  mkdir -p $A && tar --zstd -xf boot.tar.zst -C $A --strip-components=1 && rm boot.tar.zst
fi
for m in proc sys dev dev/pts; do mountpoint -q $A/$m || mount --bind /$m $A/$m; done
cp -L /etc/resolv.conf $A/etc/resolv.conf
echo 'Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch' > $A/etc/pacman.d/mirrorlist
sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 10/; s/^CheckSpace/#CheckSpace/; s/^DownloadUser/#DownloadUser/' $A/etc/pacman.conf
C="chroot $A /usr/bin/env -i HOME=/root PATH=/usr/bin:/usr/local/bin TERM=dumb"
$C bash -c 'pacman-key --init >/dev/null 2>&1; pacman-key --populate archlinux >/dev/null 2>&1'
$C pacman -Syu --noconfirm --needed base-devel clang lld llvm cmake ninja ruby gperf perl python python-setuptools \
  nasm unifdef meson git gobject-introspection glib2-devel wayland wayland-protocols python-jinja python-markupsafe ruby-erb 2>&1 | tail -3

# Arch Linux ARM sysroot (the phone's distro), packages extracted without running scriptlets
cat > $A/etc/pacman-alarm.conf <<'EOF'
[options]
Architecture = aarch64
SigLevel = Required DatabaseOptional
LocalFileSigLevel = Optional
ParallelDownloads = 10
[core]
Server = http://mirror.archlinuxarm.org/$arch/$repo
[extra]
Server = http://mirror.archlinuxarm.org/$arch/$repo
[alarm]
Server = http://mirror.archlinuxarm.org/$arch/$repo
EOF
# ALARM signing keys
if ! $C pacman-key --list-keys 68B3537F39A313B3E574D06777193F152BDBE6A6 >/dev/null 2>&1; then
  K=$(curl -fsSL http://mirror.archlinuxarm.org/aarch64/core/ | grep -o 'archlinuxarm-keyring-[^"]*\.pkg\.tar\.[a-z]*' | grep -v sig | head -1)
  curl -fsSL -o $A/root/k.pkg http://mirror.archlinuxarm.org/aarch64/core/$K
  mkdir -p $A/root/k && tar -xf $A/root/k.pkg -C $A/root/k
  cp $A/root/k/usr/share/pacman/keyrings/* $A/usr/share/pacman/keyrings/
  $C pacman-key --populate archlinuxarm >/dev/null 2>&1
fi
mkdir -p $A/sysroot/var/lib/pacman
$C pacman --root /sysroot --config /etc/pacman-alarm.conf --arch aarch64 -Sy --noconfirm --needed --noscriptlet \
  glibc linux-api-headers gcc gcc-libs \
  alsa-lib aom at-spi2-core brotli bzip2 dav1d dbus enchant expat flite fontconfig freetype2 glib2 glib2-devel \
  gst-plugins-bad-libs gst-plugins-base-libs gstreamer harfbuzz harfbuzz-icu hidapi highway hyphen icu krb5 \
  lcms2 libavif libdrm libelf libepoxy libevdev libevent libffi libgcrypt libglvnd libgpg-error libgudev libidn2 \
  libinput libjpeg-turbo libjxl libmanette libnghttp2 libpng libpsl libseccomp libtasn1 libunistring libunwind \
  libwacom libwebp libx11 libxkbcommon libxml2 libxslt libyuv lua54 mesa opus orc pcre2 rav1e sqlite \
  systemd-libs util-linux-libs wayland wayland-protocols xz zlib zstd libsoup3 woff2 libxt libxext libxi \
  bubblewrap xdg-dbus-proxy libvpx libpulse 2>&1 | tail -5

# (libwpe and svt-av1 are not in Arch Linux ARM: libwpe.sh builds libwpe; AV1 encoding stays off)
# WebKit source at the engine.json commit (shallow)
if [ ! -d $A/src/webkit/.git ]; then
  mkdir -p $A/src/webkit && cd $A/src/webkit && git init -q && git remote add origin https://github.com/enz1m/enzim-webkit.git
  git fetch -q --depth 1 origin 32e66c356b9295da450a8c84e623caeb8c16df8c && git checkout -q FETCH_HEAD
fi
echo SETUP-DONE
