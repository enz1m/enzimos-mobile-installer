#!/bin/bash
# $CC for build scripts that compile target C with plain $CC/$AR (enzim-webkit-rs' enzui-webkit:
# the WPE presentation shim and credential guard). Cross-compiles with $SCRATCH/aarch64-cc.sh; the
# parser-vector test that build script then executes is cross-built too, and its output path
# becomes a launcher that runs it under qemu-aarch64 (qemu-user) against the sysroot.
SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}
CC="$SCRATCH/aarch64-cc.sh"
case " $* " in *" -DENZUI_CREDENTIAL_GUARD_PARSER_TEST "*)
  args=("$@"); out=""
  for i in "${!args[@]}"; do [ "${args[$i]}" = -o ] && out="${args[$((i+1))]}" && args[$((i+1))]="$out.aarch64"; done
  "$CC" "${args[@]}" -Wno-macro-redefined || exit $?
  printf '#!/bin/sh\nexec qemu-aarch64 -L %s %s "$@"\n' "$SCRATCH/aarch64-sysroot" "$out.aarch64" > "$out"
  chmod +x "$out"; exit 0;;
esac
# zig defines __GLIBC_MINOR__ itself; the sysroot's features.h redefines it (-Werror in the shim)
exec "$CC" "$@" -Wno-macro-redefined
