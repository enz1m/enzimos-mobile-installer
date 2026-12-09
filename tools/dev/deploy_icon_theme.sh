#!/bin/bash
# Put the enzim icon theme (installer/icon-theme) in the chroot and make it the default icon theme;
# apps started after it draw it (Files' file and folder icons)
. "$(dirname "$0")/env.sh"
T=$(mktemp -p "${TMPDIR:-/tmp}" enz-icons.XXXXXX.tar)
trap 'rm -f "$T"' EXIT
tar -cf "$T" -C "$ROOT/installer/icon-theme" enzim 20_enzim-icon-theme.gschema.override
A push "$T" /data/local/tmp/enzim-icon-theme.tar >/dev/null || exit 1
A shell '/debug_ramdisk/su -c "
  C=/data/local/tmp/chrootarch
  rm -rf /data/local/tmp/enzim-icon-theme && mkdir -p /data/local/tmp/enzim-icon-theme
  tar -xf /data/local/tmp/enzim-icon-theme.tar -C /data/local/tmp/enzim-icon-theme && rm -f /data/local/tmp/enzim-icon-theme.tar
  rm -rf \$C/usr/share/icons/enzim && mv /data/local/tmp/enzim-icon-theme/enzim \$C/usr/share/icons/enzim
  mv -f /data/local/tmp/enzim-icon-theme/20_enzim-icon-theme.gschema.override \$C/usr/share/glib-2.0/schemas/
  rm -rf /data/local/tmp/enzim-icon-theme
  chown -hR 0:0 \$C/usr/share/icons/enzim \$C/usr/share/glib-2.0/schemas/20_enzim-icon-theme.gschema.override
  chmod -R u=rwX,go=rX \$C/usr/share/icons/enzim
  chroot \$C /usr/bin/glib-compile-schemas /usr/share/glib-2.0/schemas
"' || exit 1
echo "deployed the enzim icon theme"
