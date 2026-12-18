#!/bin/bash
# The GPU driver for Flatpak apps on Adreno phones: Turnip with its KGSL backend (build/gpu/turnip-git,
# tools/turnip/cross-build.sh) as the GL extension org.freedesktop.Platform.GL.enzimos-turnip, for the
# freedesktop runtime branches apps use. Flathub's Mesa only reaches GPUs through DRM, which an
# Android kernel's Adreno doesn't have. Flatpak mounts it when FLATPAK_GL_DRIVERS names it
# (enzimos-app-launch); bubblewrap gives the sandbox /dev/kgsl-3d0 with /dev/dri (tools/bwrap).
#   tools/flatpak/build_gl_extension.sh   → build/flatpak-gl/repo (unsigned; enzflat release --runtime)
set -euo pipefail
cd "$(dirname "$0")/../.."
. tools/dev/env.sh >/dev/null 2>&1 || true
SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}
SYS=$SCRATCH/aarch64-sysroot
W=build/flatpak-gl
NAME=org.freedesktop.Platform.GL.enzimos-turnip
BRANCHES=${ENZ_GL_BRANCHES:-"26.08 25.08 24.08"}
rm -rf "$W" && mkdir -p "$W/tgit" "$W/ext/files/lib" "$W/ext/files/vulkan/icd.d"
tar -I zstd -xf build/gpu/turnip-git-aarch64.tar.zst -C "$W/tgit"
L=$W/tgit/opt/turnip-git/usr/lib/libvulkan_freedreno.so
# (Mesa names its pipeline cache after the library's build ID; without one it takes the file's
# mtime, which a Flatpak checkout sets to 0: no device)
readelf -n "$L" | grep -q "Build ID" || { echo "error: $L has no build ID (tools/turnip/cross-build.sh)" >&2; exit 1; }
install -m755 "$L" "$W/ext/files/lib/libvulkan_freedreno.so"
# (the one library it needs that the runtimes don't have in this version)
install -m755 "$(readlink -f "$SYS/usr/lib/libdisplay-info.so.3")" "$W/ext/files/lib/libdisplay-info.so.3"
API=$(sed -n 's/.*"api_version": *"\([^"]*\)".*/\1/p' "$W"/tgit/opt/turnip-git/usr/share/vulkan/icd.d/*.json | head -1)
cat > "$W/ext/files/vulkan/icd.d/enzui_turnip_icd.aarch64.json" <<JSON
{
    "ICD": {
        "api_version": "${API:-1.4.0}",
        "library_path": "/usr/lib/aarch64-linux-gnu/GL/enzimos-turnip/lib/libvulkan_freedreno.so"
    },
    "file_format_version": "1.0.1"
}
JSON
cp "$W/tgit/opt/turnip-git/VERSION" "$W/ext/files/VERSION"
for b in $BRANCHES; do
  printf '[Runtime]\nname=%s\nruntime=%s/aarch64/%s\nsdk=%s/aarch64/%s\n\n[ExtensionOf]\nref=runtime/org.freedesktop.Platform/aarch64/%s\n' \
    "$NAME" "$NAME" "$b" "$NAME" "$b" "$b" > "$W/ext/metadata"
  flatpak build-export --arch=aarch64 --runtime --no-update-summary --subject="Turnip $(cat "$W/ext/files/VERSION")" \
    "$W/repo" "$W/ext" "$b" >/dev/null
done
flatpak build-update-repo "$W/repo" >/dev/null
echo "$W/repo: $(ostree refs --repo="$W/repo" | grep -c "^runtime/") refs ($NAME: $BRANCHES)"
