#!/bin/bash
# deploy_enzim_app.sh <app> : push a cross-built enzim app (tools/dev/build_enzui_app.sh) into the chroot
# with its .desktop entry and its icon from the shell repo's assets/icons (absolute Icon= path on the phone).
# A running instance is killed (push to .new, mv -f, then kill: never cp over a running binary).
. "$(dirname "$0")/env.sh"
APP=${1:?app}
T="${ENZ_APP_TARGET:-$SCRATCH/enzim-apps-aarch64-target}/aarch64-unknown-linux-gnu/release"
# app → binary, desktop id, name, icon, categories, comment, exec: installer/apps.tsv (shared with the
# installer's bundle step)
LINE=$(awk -F'\t' -v a="$APP" '$1 == a' "$ROOT/installer/apps.tsv")
[ -n "$LINE" ] || { echo "unknown app $APP"; exit 1; }
IFS=$'\t' read -r _ BIN ID NAME ICON CAT C EXEC <<< "$LINE"
[ -f "$T/$BIN" ] || { echo "not built: $T/$BIN"; exit 1; }
D=/data/local/tmp/chrootarch
TMP=$(mktemp -d -p "${SCRATCH:-$HOME/.cache}")
# the app's own .desktop (upstream packaging): its file types and how it takes files (%U / %f)
UP=$(find "$(app_dir "$APP")/packaging" "$(app_dir "$APP")/assets" "$(app_dir "$APP")/resources" -name "*.desktop" 2>/dev/null | head -1)
MIME=$( [ -n "$UP" ] && grep -m1 "^MimeType=" "$UP" )
ARG=$( [ -n "$UP" ] && grep -m1 "^Exec=" "$UP" | grep -oE "%[fFuU]" | head -1 )
cat > "$TMP/$ID.desktop" <<DESK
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
A push "$T/$BIN" /data/local/tmp/$BIN.new >/dev/null || exit 1
A push "$TMP/$ID.desktop" /data/local/tmp/$ID.desktop >/dev/null
A push "$SHELL_DIR/assets/icons/$ICON.svg" /data/local/tmp/$ICON.svg >/dev/null
rm -rf "$TMP"
# browser: its WPE credential guard module (beside the binary: <prefix>/lib/enzim-browser/wpe-extensions),
# /usr/local/lib (the WPE WebKit engine, build/wpe) on the loader path, and the unsandboxed-engine
# setup (no user/PID namespaces on this kernel): the /run/.containerenv marker, the unprivileged
# `enzimweb` user (uid 5901, outside Android's AID ranges) and its launcher (enzim-browser-launch.sh)
if [ "$APP" = browser ]; then
  G=$(ls -t "$T"/build/enzui-webkit-*/out/libenzui_credential_guard.so | head -1)
  A push "$G" /data/local/tmp/libenzui_credential_guard.so >/dev/null || exit 1
  A push "$ROOT/tools/dev/enzim-browser-launch.sh" /data/local/tmp/enzim-browser-launch >/dev/null || exit 1
  A shell "/debug_ramdisk/su -c '
    mkdir -p $D/usr/local/lib/enzim-browser/wpe-extensions
    mv -f /data/local/tmp/libenzui_credential_guard.so $D/usr/local/lib/enzim-browser/wpe-extensions/
    chmod 755 $D/usr/local/lib/enzim-browser/wpe-extensions/libenzui_credential_guard.so && chown 0:0 $D/usr/local/lib/enzim-browser/wpe-extensions/libenzui_credential_guard.so
    mv -f /data/local/tmp/enzim-browser-launch $D/usr/local/bin/enzim-browser-launch; chmod 755 $D/usr/local/bin/enzim-browser-launch && chown 0:0 $D/usr/local/bin/enzim-browser-launch
    [ -f $D/etc/ld.so.conf.d/usr-local.conf ] || { echo /usr/local/lib > $D/etc/ld.so.conf.d/usr-local.conf; chroot $D /usr/bin/ldconfig; }
    [ -f $D/run/.containerenv ] || { mkdir -p $D/run; echo engine=\\\"enzimos-mobile-chroot\\\" > $D/run/.containerenv; chmod 644 $D/run/.containerenv && chown 0:0 $D/run/.containerenv; }
    grep -q ^enzimweb: $D/etc/passwd || chroot $D /usr/bin/useradd -u 5901 -U -m -s /usr/bin/nologin enzimweb'"
fi
# the browser's password manager: oo7 on its private bus, started by its launcher through
# enzimos-secrets (deploy_shell.sh installs it too)
if [ "$APP" = browser ]; then
  A push "$ROOT/tools/dev/enzimos-secrets.sh" /data/local/tmp/enzimos-secrets >/dev/null || exit 1
  A shell "/debug_ramdisk/su -c '
    mv -f /data/local/tmp/enzimos-secrets $D/usr/local/bin/enzimos-secrets; chmod 755 $D/usr/local/bin/enzimos-secrets && chown 0:0 $D/usr/local/bin/enzimos-secrets
    mkdir -p $D/home/enzimweb/.local/share && chown 5901:5901 $D/home/enzimweb/.local $D/home/enzimweb/.local/share'"
  # (the chown: mkdir -p makes .local and .local/share as root, and the browser, running as enzimweb,
  # then can't make its profile there: The profile data directory is unsafe or unavailable)
fi
# the launcher the apps' Exec goes through (run as the ordinary user enzimos; installer/apps.tsv)
A push "$ROOT/tools/dev/enzimos-app-launch.sh" /data/local/tmp/enzimos-app-launch >/dev/null || exit 1
A shell "/debug_ramdisk/su -c '
  mv -f /data/local/tmp/enzimos-app-launch $D/usr/local/bin/enzimos-app-launch; chmod 755 $D/usr/local/bin/enzimos-app-launch && chown 0:0 $D/usr/local/bin/enzimos-app-launch
  mkdir -p $D/usr/local/share/enzim-icons
  mv -f /data/local/tmp/$BIN.new $D/usr/local/bin/$BIN; chmod 755 $D/usr/local/bin/$BIN && chown 0:0 $D/usr/local/bin/$BIN
  rm -f $D/usr/share/applications/io.github.enz*.${ID#dev.enzim.}.desktop $D/usr/share/applications/org.enzim*.${ID#dev.enzim.}.desktop  # (its ID before dev.enzim)
  mv -f /data/local/tmp/$ID.desktop $D/usr/share/applications/$ID.desktop; chmod 644 $D/usr/share/applications/$ID.desktop && chown 0:0 $D/usr/share/applications/$ID.desktop
  mv -f /data/local/tmp/$ICON.svg $D/usr/local/share/enzim-icons/$ICON.svg; chmod 644 $D/usr/local/share/enzim-icons/$ICON.svg && chown 0:0 $D/usr/local/share/enzim-icons/$ICON.svg
  pkill -9 -x ${BIN:0:15} 2>/dev/null; true'"
echo "deployed $NAME ($BIN)"
