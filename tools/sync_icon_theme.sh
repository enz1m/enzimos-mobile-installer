#!/bin/bash
# Copy the enzimOS icon theme ("enzim", the desktop's file, folder and app icons) into
# installer/icon-theme from a checkout of the icon repository, at its last commit (never
# uncommitted work). Files, the file chooser and other icon-theme readers draw it on the phone.
#
#   tools/sync_icon_theme.sh <enzimos-icons checkout>
set -euo pipefail
SRC=${1:?usage: tools/sync_icon_theme.sh <enzimos-icons checkout>}
cd "$(dirname "$0")/.."
DST=installer/icon-theme
mkdir -p "$DST" && find "$DST" -mindepth 1 -maxdepth 1 ! -name README.md -exec rm -rf {} +
git -C "$SRC" archive HEAD theme/enzim LICENSE THIRD_PARTY_NOTICES.md licenses packaging \
  | tar -x -C "$DST" --transform 's,^theme/,,'
mv -f "$DST"/packaging/*.gschema.override "$DST/" && rmdir "$DST/packaging"
rmdir "$DST/theme" 2>/dev/null || true
echo "$(git -C "$SRC" rev-parse HEAD)" > "$DST/SOURCE_COMMIT"
echo "icon theme: $(find "$DST/enzim" -name '*.svg' | wc -l) icons from $(cut -c1-12 "$DST/SOURCE_COMMIT")"
