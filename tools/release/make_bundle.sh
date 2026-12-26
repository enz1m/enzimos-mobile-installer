#!/bin/bash
# Pack a dev-preview bundle: everything installer/install.sh needs, prebuilt, so a tester needs only
# adb and this file (docs/INSTALL.md).
#
#   tools/release/make_bundle.sh [version]      (default: 0.1.0-preview.<date>)
#   → build/release/enzui-<version>.tar
#
# Layout (unpacked):
#   enzui-<version>/
#     installer/      install.sh, apps.tsv, packages.txt, gpu/   (run ./installer/install.sh all)
#     INSTALL.md      the install guide
#     MANIFEST        version, commit, sha256 of every payload file
#     payload/android/CompositorApp.apk, enzimos-mobile.zip     (the Magisk module, APK inside)
#     payload/rootfs.tar.zst  unpacked into the phone's chroot: enzimos-mobile, enzimos-phoned, the enzim
#                          apps with their .desktop entries and icons, the browser and its WPE
#                          WebKit runtime
#     payload/gpu/    the extra Vulkan drivers and enzimos-vkprobe (build/gpu: tools/turnip/cross-build.sh,
#                     tools/turnip/fetch-banners.sh, tools/gpu-probe/build.sh), tried by the `gpu` step
#
# Build first: tools/dev/build_app.sh, build_shell.sh, build_services.sh, the apps
# (build_enzui_app.sh), optionally build/wpe (tools/wpe-cross) and build/gpu (tools/turnip, tools/gpu-probe).
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
. tools/dev/env.sh >/dev/null 2>&1 || true
SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}
VER=${1:-0.1.0-preview.$(date +%Y%m%d)}
BUNDLE=enzui-$VER
OUT=$ROOT/build/release/$BUNDLE
APK=$HOST_DIR/android/build/outputs/apk/release/app-release.apk
SHELL_BIN=$SCRATCH/enzui-aarch64-target/aarch64-unknown-linux-gnu/release/enzimos-mobile
PHONED=$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzimos-phoned
APPS=${ENZ_APP_TARGET:-$SCRATCH/enzim-apps-aarch64-target}/aarch64-unknown-linux-gnu/release
WPE=$ROOT/build/wpe/wpe-aarch64.tar.zst
GPU=$ROOT/build/gpu

die() { echo "error: $*" >&2; exit 1; }
[ -f "$APK" ] || die "no APK (tools/dev/build_app.sh)"
tools/release/check_apk_signer.sh "$APK" || die "the Android app must be signed with the release key"
[ -f "$SHELL_BIN" ] || die "no enzimos-mobile (tools/dev/build_shell.sh)"
[ -f "$PHONED" ] || die "no enzimos-phoned (tools/dev/build_services.sh)"

rm -rf "$OUT" && mkdir -p "$OUT/payload/android" "$OUT/installer"
FS=$(mktemp -d -p "$SCRATCH") && trap 'rm -rf "$FS"' EXIT

# ── Android side: the APK and the Magisk module (with the APK inside, as installer `module` does)
cp "$APK" "$OUT/payload/android/CompositorApp.apk"
M=$(mktemp -d -p "$SCRATCH")
cp -a "$HOST_DIR/magisk_module/." "$M/"
rm -rf "$M/system/etc/init.d" "$M/service.d" 2>/dev/null || true
mkdir -p "$M/system/priv-app/CompositorApp" && cp "$APK" "$M/system/priv-app/CompositorApp/CompositorApp.apk"
sed -i "s/^version=.*/version=$VER/" "$M/module.prop"
(cd "$M" && zip -qr9 "$OUT/payload/android/enzimos-mobile.zip" module.prop system.prop post-fs-data.sh service.sh uninstall.sh sepolicy.rule link-storage.sh unlink-storage.sh package-move.sh system/)
rm -rf "$M"
if unzip -l "$OUT/payload/android/enzimos-mobile.zip" | grep -q -E 'wifi-adb|service\.d/'; then die "the module zip contains dev-only files"; fi

# ── the chroot's files
install -Dm755 "$SHELL_BIN" "$FS/usr/local/bin/enzimos-mobile"
# the shell's portals: its file chooser window and the files xdg-desktop-portal reads
install -Dm755 "${SHELL_BIN%/*}/enzimos-file-chooser" "$FS/usr/local/bin/enzimos-file-chooser"
install -Dm755 "${SHELL_BIN%/*}/enzimos-screensaver-relay" "$FS/usr/local/bin/enzimos-screensaver-relay"
# the keyboard's dictionaries (crates/shell-keyboard/data)
for d in "$SHELL_DIR"/crates/shell-keyboard/data/*.dict; do install -Dm644 "$d" "$FS/usr/local/share/enzimos-keyboard/${d##*/}"; done
# hardware video decoding for GStreamer (installer/media/gst-msmvidc; the browser, Videos)
sh installer/media/gst-msmvidc/build.sh && install -Dm755 installer/media/gst-msmvidc/libgstmsmvidc.so "$FS/usr/lib/gstreamer-1.0/libgstmsmvidc.so"
sh installer/media/gst-mfc/build.sh && install -Dm755 installer/media/gst-mfc/libgstmfc.so "$FS/usr/lib/gstreamer-1.0/libgstmfc.so"
install -Dm644 "$SHELL_DIR/data/portal/enzimos-mobile.portal" "$FS/usr/share/xdg-desktop-portal/portals/enzimos-mobile.portal"
install -Dm644 "$SHELL_DIR/data/portal/enzimos-mobile-portals.conf" "$FS/usr/share/xdg-desktop-portal/enzimos-mobile-portals.conf"
install -Dm755 "$PHONED" "$FS/usr/local/bin/enzimos-phoned"
# the ordinary user's `sudo` (asked on screen; services/enzimos-phone/src/phoned/admin.rs)
install -Dm755 "$(dirname "$PHONED")/enzimos-confine" "$FS/usr/local/bin/enzimos-confine"
install -Dm755 "$(dirname "$PHONED")/enzimos-sudo" "$FS/usr/local/bin/enzimos-sudo" && ln -sfn enzimos-sudo "$FS/usr/local/bin/sudo"
install -Dm644 "$SHELL_DIR/services/enzimos-phone/dbus/dev.enzim.Phone1.service" "$FS/usr/share/dbus-1/services/dev.enzim.Phone1.service"
# links Linux apps can't open, for the Android app that takes them (dev.enzim.Phone1.AndroidApps)
install -Dm755 "$SHELL_DIR/services/enzimos-phone/data/enzimos-android-open" "$FS/usr/local/bin/enzimos-android-open"
install -Dm644 "$SHELL_DIR/services/enzimos-phone/data/dev.enzim.AndroidApps.desktop" "$FS/usr/share/applications/dev.enzim.AndroidApps.desktop"
for i in clock settings phone; do install -Dm644 "$SHELL_DIR/assets/icons/$i.svg" "$FS/usr/local/share/enzim-icons/$i.svg"; done
# the enzim icon theme (installer/icon-theme), the default icon theme: Files' file and folder icons
mkdir -p "$FS/usr/share/icons" && cp -a installer/icon-theme/enzim "$FS/usr/share/icons/enzim"
install -Dm644 installer/icon-theme/20_enzim-icon-theme.gschema.override "$FS/usr/share/glib-2.0/schemas/20_enzim-icon-theme.gschema.override"
install -Dm644 installer/mimeapps.list "$FS/usr/share/applications/mimeapps.list"
# the launcher the apps' Exec goes through (run as the ordinary user enzimos; installer/apps.tsv)
install -Dm755 tools/dev/enzimos-app-launch.sh "$FS/usr/local/bin/enzimos-app-launch"
install -Dm755 installer/update/rename-from-enzui.sh "$FS/usr/local/lib/enzimos-mobile/rename-from-enzui.sh"
# the Secret Service (oo7) for the apps, the browser and desktop mode, unlocked by the phone's PIN
install -Dm755 tools/dev/enzimos-secrets.sh "$FS/usr/local/bin/enzimos-secrets"
# the apps that ship as Flatpaks (installer/flatpak): the installer installs them from enzimOS Mobile's
# Flatpak remote in place of the bundle's copies (kept for an install without the network)
install -Dm755 installer/flatpak/enzimos-flatpak-apps "$FS/usr/local/bin/enzimos-flatpak-apps"
install -Dm644 installer/flatpak/enzim-mobile.flatpakrepo "$FS/usr/local/share/enzimos-mobile/enzim-mobile.flatpakrepo"
awk -F'\t' 'NR == FNR {if ($1 !~ /^#/) bin[$1] = $2; next} $1 !~ /^#/ && NF >= 2 {print $1 "\t" $2 "\t" $3 "\t" bin[$1]}' \
  installer/apps.tsv installer/flatpak/apps.tsv | install -Dm644 /dev/stdin "$FS/usr/local/share/enzimos-mobile/flatpak-apps.tsv"
n=0; skipped=""
while IFS=$'\t' read -r APP BIN ID NAME ICON CAT C EXEC; do
  case $APP in ''|'#'*) continue;; esac
  if [ ! -f "$APPS/$BIN" ]; then skipped="$skipped $APP"; continue; fi
  if [ "$APP" = browser ] && [ ! -f "$WPE" ]; then skipped="$skipped browser(no WPE runtime)"; continue; fi
  install -Dm755 "$APPS/$BIN" "$FS/usr/local/bin/$BIN"
  install -Dm644 "$SHELL_DIR/assets/icons/$ICON.svg" "$FS/usr/local/share/enzim-icons/$ICON.svg"
  # the app's own .desktop (upstream packaging) gives its file types and how it takes files
  UP=$(find "$(app_dir "$APP")/packaging" "$(app_dir "$APP")/assets" "$(app_dir "$APP")/resources" -name "*.desktop" 2>/dev/null | head -1 || true)
  MIME=$( [ -n "$UP" ] && grep -m1 "^MimeType=" "$UP" || true)
  ARG=$( [ -n "$UP" ] && grep -m1 "^Exec=" "$UP" | grep -oE "%[fFuU]" | head -1 || true)
  mkdir -p "$FS/usr/share/applications"
  cat > "$FS/usr/share/applications/$ID.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=$NAME
Comment=$C
Exec=${EXEC:-/usr/local/bin/$BIN}${ARG:+ $ARG}
Icon=/usr/local/share/enzim-icons/$ICON.svg
Categories=$CAT
StartupWMClass=$ID
${MIME}
DESK
  if [ "$APP" = browser ]; then
    G=$(ls -t "$APPS"/build/enzui-webkit-*/out/libenzui_credential_guard.so | head -1)
    install -Dm755 "$G" "$FS/usr/local/lib/enzim-browser/wpe-extensions/libenzui_credential_guard.so"
    install -Dm755 tools/dev/enzim-browser-launch.sh "$FS/usr/local/bin/enzim-browser-launch"
  fi
  n=$((n + 1))
done < installer/apps.tsv
# the browser's engine: WPE WebKit's runtime only (no headers / static libraries)
if [ -f "$WPE" ] && [ -f "$FS/usr/local/bin/enzim-browser" ]; then
  W=$(mktemp -d -p "$SCRATCH")
  tar -I zstd -xf "$WPE" -C "$W"
  rm -rf "$W/usr/local/include" "$W/usr/local/lib/pkgconfig" "$W"/usr/local/lib/*.a
  cp -a "$W/usr/." "$FS/usr/"
  rm -rf "$W"
fi
# (GNU tar; on the phone the chroot's tar unpacks it: Android's toybox tar can't)
# (the tar's ./ is the chroot's / when it's unpacked: mktemp makes it 0700, which would leave the
# chroot unreadable to the Android app, whose compositor needs the keyboard maps there)
chmod 755 "$FS"
tar --owner=0 --group=0 -C "$FS" -I "zstd -19 -T0" -cf "$OUT/payload/rootfs.tar.zst" .

# ── the installer and the guide
cp installer/install.sh installer/apps.tsv installer/packages.txt "$OUT/installer/"
cp -a installer/gpu installer/defaults installer/fonts installer/sysusers-fallback.sh "$OUT/installer/"
# the extra GPU drivers stay packed: the `gpu` step installs the ones the phone's GPU family can use
if [ -d "$GPU" ]; then mkdir -p "$OUT/payload/gpu"; cp "$GPU"/*-aarch64.tar.zst "$GPU"/enzimos-vkprobe "$GPU"/venus-server.tar.zst "$GPU"/venus-client.tar.zst "$OUT/payload/gpu/" 2>/dev/null || true; fi
cp docs/INSTALL.md "$OUT/INSTALL.md"
{
  echo "enzimOS Mobile $VER"
  echo "built $(date -u +%Y-%m-%dT%H:%MZ) from:"
  for d in "$ROOT" "$SHELL_DIR" "$HOST_DIR" "$FORKS_DIR"/* "$SMITHAY_DIR" "$APPS_DIR"/*; do
    [ -d "$d/.git" ] && echo "  $(basename "$d") $(git -C "$d" rev-parse --short HEAD)$(git -C "$d" diff --quiet || echo '+changes')"
  done
  echo "apps: $n$([ -n "$skipped" ] && echo " (not built:$skipped)")"
  echo "gpu drivers: $(ls "$GPU"/*-aarch64.tar.zst 2>/dev/null | xargs -r -n1 basename | sed 's/-aarch64.tar.zst//' | tr '\n' ' ')"
  echo "gpu probe: $([ -f "$GPU/enzimos-vkprobe" ] && echo included || echo 'not built (tools/gpu-probe/build.sh)')"
  echo "venus server: $([ -f "$GPU/venus-server.tar.zst" ] && echo included || echo 'not built (tools/venus/build.sh)')"
  echo "venus client: $([ -f "$GPU/venus-client.tar.zst" ] && echo included || echo "not built (tools/venus/build.sh): Arch's, slower")"
  echo
  (cd "$OUT" && find payload -type f -exec sha256sum {} +)
} > "$OUT/MANIFEST"
tar -C "$ROOT/build/release" -cf "$ROOT/build/release/$BUNDLE.tar" "$BUNDLE"
echo "$(du -h "$ROOT/build/release/$BUNDLE.tar" | cut -f1)  build/release/$BUNDLE.tar  ($n apps${skipped:+; not built:$skipped})"
