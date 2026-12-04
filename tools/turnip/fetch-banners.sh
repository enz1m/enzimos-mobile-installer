#!/bin/bash
# Experimental Turnip builds from Banners-Turnip (github.com/The412Banner/Banners-Turnip, GPL-3.0):
# Mesa main plus patches for chips upstream handles badly. Only their "-Linux" ZIPs: glibc Vulkan
# ICDs (KGSL, Wayland WSI) built against Arch Linux ARM, so they load in the phone's chroot (their
# other ZIPs are Android/bionic libraries and can't). Each variant comes from the newest release that
# has its Linux ZIP (a CI run can miss one).
#
#   tools/turnip/fetch-banners.sh
#   → build/gpu/turnip-b-<variant>-aarch64.tar.zst (opt/turnip-b-<variant>/…; tried by the installer's
#     `gpu` step after the Mesa builds, see installer/gpu/drivers.tsv)
#
# Variants: a8xx (Adreno 810…840: 8 Elite, 8 Elite Gen 5; mesh/wave32/hang fixes), a7xx-710 (Adreno
# 710/720/722), 8g2-oneui (Adreno 740 whose UI flickers with the standard driver), aio (all Adreno).
# Their "Standard" driver is plain Mesa main: tools/turnip/cross-build.sh turnip-git builds the same.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
REPO=The412Banner/Banners-Turnip
OUT=$ROOT/build/gpu
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mkdir -p "$OUT"
gh api "repos/$REPO/releases?per_page=100" > "$TMP/releases.json"
for spec in a8xx:A8xx-Linux a7xx-710:710-720-Test-Linux 8g2-oneui:8G2-OneUI-Linux aio:Banners-AIO-Linux; do
  v=${spec%%:*}; suffix=${spec#*:}
  read -r tag name < <(python3 - "$TMP/releases.json" "$suffix" <<'EOF'
import json, sys
for r in json.load(open(sys.argv[1])):          # newest first
    for a in r["assets"]:
        if a["name"].endswith("-" + sys.argv[2] + ".zip"):
            print(r["tag_name"], a["name"]); sys.exit()
EOF
  ) || { echo "  $v: no $suffix ZIP in the last 100 releases"; continue; }
  rm -rf "$TMP/z" && mkdir -p "$TMP/z"
  gh release download "$tag" -R "$REPO" -p "$name" -D "$TMP/z" >/dev/null
  unzip -q "$TMP/z/$name" -d "$TMP/z/x"
  P=$TMP/stage/opt/turnip-b-$v/usr
  rm -rf "$TMP/stage" && mkdir -p "$P/lib" "$P/share/vulkan/icd.d"
  cp "$TMP/z/x/libvulkan_freedreno.so" "$P/lib/"
  sed "s#\"library_path\": \"[^\"]*\"#\"library_path\": \"/opt/turnip-b-$v/usr/lib/libvulkan_freedreno.so\"#" \
    "$TMP/z/x/freedreno_icd.aarch64.json" > "$P/share/vulkan/icd.d/freedreno_icd.aarch64.json"
  cp "$TMP/z/x/meta.json" "$P/../meta.json"
  echo "Banners-Turnip $tag ($name)" > "$P/../VERSION"
  printf 'Built by Banners-Turnip (https://github.com/%s, GPL-3.0) from Mesa (MIT) and its\npatches: https://github.com/%s/releases/tag/%s\n' "$REPO" "$REPO" "$tag" > "$P/../SOURCE"
  tar --owner=0 --group=0 -C "$TMP/stage" -I 'zstd -19' -cf "$OUT/turnip-b-$v-aarch64.tar.zst" "opt/turnip-b-$v"
  echo "  turnip-b-$v: $tag → build/gpu/turnip-b-$v-aarch64.tar.zst ($(du -h "$OUT/turnip-b-$v-aarch64.tar.zst" | cut -f1))"
done
