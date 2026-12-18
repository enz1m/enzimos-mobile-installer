#!/bin/bash
# The enzim apps as Flatpaks for enzimOS Mobile's remote (installer/flatpak/apps.tsv), into an unsigned
# repository that tools/release/publish_flatpak.sh signs and publishes:
#
#   tools/flatpak/build_apps.sh [app…]   → build/flatpak-apps/repo (branch alpha, aarch64)
#
# Each app is the phone build (tools/dev/build_enzui_app.sh: cross-built, glibc 2.38) on
# org.freedesktop.Platform 25.08: nothing is compiled in a Flatpak SDK, so the build runs on this
# computer without emulation. The runtime and SDK for aarch64 only supply files: what the app needs
# that the runtime lacks comes from the Linux system's sysroot (bundle_libs.py, which refuses a
# library needing a newer glibc than the runtime's). Videos, Music and Photos carry the hardware
# video decoder (installer/media/gst-msmvidc). The desktop entry, name and icon are the phone's
# (installer/apps.tsv, the shell's icons), the AppStream data the app's own under its phone id.
# ENZ_FLATPAK_HOST: the Flatpak installation holding the aarch64 runtime (default
# /build/mobile/flatpak-host; tools/flatpak/build_apps.sh --setup installs it there).
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
. tools/dev/env.sh >/dev/null 2>&1 || true
SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}
SYS=$SCRATCH/aarch64-sysroot
APPS=${ENZ_APP_TARGET:-$SCRATCH/enzim-apps-aarch64-target}/aarch64-unknown-linux-gnu/release
HOST=${ENZ_FLATPAK_HOST:-/build/mobile/flatpak-host}
RUNTIME=org.freedesktop.Platform BRANCH_RT=25.08 BRANCH=alpha
W=$ROOT/build/flatpak-apps
die() { echo "error: $*" >&2; exit 1; }
export FLATPAK_USER_DIR=$HOST
if [ "${1:-}" = --setup ]; then
  mkdir -p "$HOST"
  flatpak --user remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  flatpak --user install -y --noninteractive --arch=aarch64 --no-related flathub \
    "runtime/$RUNTIME/aarch64/$BRANCH_RT" "runtime/org.freedesktop.Sdk/aarch64/$BRANCH_RT"
  exit 0
fi
RT=$HOST/runtime/$RUNTIME/aarch64/$BRANCH_RT/active/files
[ -d "$RT" ] || die "no aarch64 $RUNTIME $BRANCH_RT in $HOST (tools/flatpak/build_apps.sh --setup)"
mkdir -p "$W"
[ -d "$W/repo/objects" ] || ostree init --repo="$W/repo" --mode=archive-z2
# (a fixed floor, not OSTree's 3 % of the disk: a full development disk refused 40 MB writes)
ostree config --repo="$W/repo" set core.min-free-space-size 1GB

# the hardware video decoder for the media apps, built against the runtime's GStreamer (the SDK's
# headers and libraries): GStreamer refuses a plugin made for a newer version than its own, and the
# Linux system's is newer than the runtime's
SDK=$HOST/runtime/org.freedesktop.Sdk/aarch64/$BRANCH_RT/active/files
[ -d "$SDK" ] || die "no aarch64 SDK in $HOST (tools/flatpak/build_apps.sh --setup)"
SDKROOT=$W/sdk-sysroot && mkdir -p "$SDKROOT" && ln -sfn "$SDK" "$SDKROOT/usr"
DECODER=$W/libgstmsmvidc.so
"$SCRATCH/aarch64-cc.sh" -O2 -fPIC -shared -Wall -Wno-macro-redefined -o "$DECODER" installer/media/gst-msmvidc/gstmsmvidcdec.c \
  $(PKG_CONFIG_SYSROOT_DIR=$SDKROOT PKG_CONFIG_LIBDIR=$SDK/lib/aarch64-linux-gnu/pkgconfig:$SDK/share/pkgconfig \
    pkg-config --cflags --libs gstreamer-video-1.0 gstreamer-allocators-1.0) -Iinstaller/media/gst-msmvidc \
  || die "building the decoder against the runtime's GStreamer"

only=" $* "
while IFS=$'\t' read -r APP ID FOLDERS PERMS; do
  case $APP in ''|'#'*) continue;; esac
  [ -z "${*}" ] || [[ $only == *" $APP "* ]] || continue
  line=$(awk -F'\t' -v a="$APP" '$1 == a' installer/apps.tsv)
  [ -n "$line" ] || die "$APP isn't in installer/apps.tsv"
  IFS=$'\t' read -r _ BIN DESKID NAME ICON CAT COMMENT _ <<<"$line"
  [ "$DESKID" = "$ID" ] || die "$APP: Flatpak id $ID isn't its desktop id $DESKID"
  [ -x "$APPS/$BIN" ] || die "$APP isn't built ($APPS/$BIN: tools/dev/build_enzui_app.sh $APP)"
  SRC=$(app_dir "$APP")
  D=$W/build/$ID
  rm -rf "$D"
  flatpak build-init --arch=aarch64 "$D" "$ID" org.freedesktop.Sdk "$RUNTIME" "$BRANCH_RT" >/dev/null
  F=$D/files
  install -Dm755 "$APPS/$BIN" "$F/bin/$BIN"
  case $APP in photos|messages) tools/flatpak/confine.sh "$RT" "$F" "$APP";; esac
  # the libraries the runtime doesn't have
  libs=$(python3 tools/flatpak/bundle_libs.py "$RT" "$SYS" "$F" "$F/bin/$BIN") || die "$APP: libraries"
  case $PERMS in *GST_PLUGIN_PATH*)
    install -Dm755 "$DECODER" "$F/lib/gstreamer-1.0/libgstmsmvidc.so"
    python3 tools/flatpak/bundle_libs.py "$RT" "$SYS" "$F" "$F/lib/gstreamer-1.0/libgstmsmvidc.so" >/dev/null \
      || die "$APP: the decoder's libraries"
    ;;
  esac
  # the phone's desktop entry and icon (as the package has them), the app's own file types
  UP=$(find "$SRC/packaging" "$SRC/assets" -name "*.desktop" 2>/dev/null | head -1 || true)
  MIME=$( [ -n "$UP" ] && grep -m1 "^MimeType=" "$UP" || true)
  ARG=$( [ -n "$UP" ] && grep -m1 "^Exec=" "$UP" | grep -oE "%[fFuU]" | head -1 || true)
  mkdir -p "$F/share/applications"
  {
    echo "[Desktop Entry]"; echo "Type=Application"; echo "Name=$NAME"; echo "Comment=$COMMENT"
    echo "Exec=$BIN${ARG:+ $ARG}"; echo "Icon=$ID"; echo "Categories=$CAT"; echo "StartupWMClass=$ID"
    [ -n "$MIME" ] && echo "$MIME"
  } > "$F/share/applications/$ID.desktop"
  install -Dm644 "$SHELL_DIR/assets/icons/$ICON.svg" "$F/share/icons/hicolor/scalable/apps/$ID.svg"
  rsvg-convert -w 128 -h 128 "$SHELL_DIR/assets/icons/$ICON.svg" -o "$W/$ID-128.png"
  install -Dm644 "$W/$ID-128.png" "$F/share/icons/hicolor/128x128/apps/$ID.png"
  for m in "$SRC"/assets/*-mime.xml "$SRC"/assets/"$ID".xml; do
    [ -f "$m" ] && install -Dm644 "$m" "$F/share/mime/packages/$ID.xml"
  done
  # licences
  [ -f "$SRC/LICENSE" ] && install -Dm644 "$SRC/LICENSE" "$F/share/licenses/$ID/LICENSE"
  # AppStream: the app's metainfo under its phone id and name
  META=$(find "$SRC/packaging/flatpak" "$SRC/assets" -name "*.metainfo.xml" 2>/dev/null | head -1 || true)
  [ -n "$META" ] || die "$APP has no metainfo"
  python3 tools/flatpak/phone_metainfo.py "$META" "$ID" "$NAME" "$COMMENT" > "$W/$ID.metainfo.xml"
  install -Dm644 "$W/$ID.metainfo.xml" "$F/share/metainfo/$ID.metainfo.xml"
  appstreamcli compose --no-color --prefix=/ --origin="$ID" --result-root="$F" \
    --data-dir="$F/share/app-info/xmls" --icons-dir="$F/share/app-info/icons/flatpak" \
    --components="$ID" "$F" > "$W/$ID.compose.log" 2>&1 \
    || { cat "$W/$ID.compose.log" >&2; die "$APP: AppStream"; }
  [ -s "$F/share/app-info/xmls/$ID.xml.gz" ] || { cat "$W/$ID.compose.log" >&2; die "$APP: no AppStream data"; }
  # shellcheck disable=SC2086
  flatpak build-finish "$D" --command="$BIN" --socket=wayland --device=dri \
    --talk-name=org.freedesktop.Notifications --env=ENZ_FORM_FACTOR=phone $PERMS >/dev/null
  VER=$(cd "$SRC" && echo "$(git describe --tags --always 2>/dev/null) ($(git rev-parse --short HEAD))")
  flatpak build-export --arch=aarch64 --no-update-summary --subject="$NAME $VER" "$W/repo" "$D" "$BRANCH" >/dev/null
  echo "  $ID ($NAME)${libs:+, bundled: $(echo $libs)}"
done < installer/flatpak/apps.tsv
flatpak build-update-repo --default-branch=$BRANCH "$W/repo" >/dev/null
echo "$W/repo: $(ostree refs --repo="$W/repo" | grep -c '^app/') apps"
