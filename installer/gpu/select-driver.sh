#!/system/bin/sh
# Pick the Vulkan driver the shell uses (run on the phone as root by installer/install.sh `gpu`;
# safe to re-run): detect the GPU, try the drivers we carry for it one by one with a real GPU test
# (enzimos-vkprobe: create a device, compile and run a compute shader, check every result), keep the
# first that passes, and write $R/opt/enzimos-mobile/gpu.env (read by the shell launcher and the desktop
# session), gpu.status (gpu | software | none, for the installer's closing warning) and gpu-probe.log.
#
#   R=<rootfs> sh select-driver.sh [--force <driver>]
#   (ENZ_GPU_SKIP="<driver> …": leave those out, e.g. to test the fallbacks on a phone Turnip runs on)
#
# Order: the phone's preferred list (prefer.tsv: a concrete match for its GPU model), then every other
# driver of its GPU family (drivers.tsv order: an Adreno never tries a Mali driver), then Venus (the
# phone's own Android driver through the Venus server: slower than a Mesa driver for the chip, much
# faster than software), then Lavapipe (software: the shell works, slowly). A hardware driver always
# wins over the software one.
R=${R:-/data/local/tmp/chrootarch}
D=$(dirname "$0")
FORCE=""
[ "$1" = --force ] && FORCE=$2
OUT=$R/opt/enzimos-mobile
mkdir -p $OUT
LOG=$OUT/gpu-probe.log
PROBE=/usr/local/lib/enzimos-mobile/enzimos-vkprobe
# lines for the installer's screen start with "» " (the rest goes to its log only)
say() { echo "» $*"; }

# --- the GPU: family and model ---
gles=$(dumpsys SurfaceFlinger 2>/dev/null | grep "GLES:" | sed 's/^.*GLES: *//')
family=any
model=""
if [ -e /dev/kgsl-3d0 ]; then
  family=adreno
  model=$(cat /sys/class/kgsl/kgsl-3d0/gpu_model 2>/dev/null)
  [ -n "$model" ] || model=$(echo "$gles" | sed -n 's/.*Adreno (TM) \([0-9]*\).*/Adreno\1/p')
elif [ -e /dev/mali0 ] || echo "$gles" | grep -i mali >/dev/null; then
  family=mali
  model=$(echo "$gles" | grep -o 'Mali-[A-Za-z0-9]*')
elif [ -e /dev/pvrsrvkm ] || echo "$gles" | grep -i powervr >/dev/null; then
  family=powervr
  model=$(echo "$gles" | grep -o 'PowerVR[ A-Za-z0-9-]*' | tr -d ' ')
fi
for n in /sys/class/drm/renderD*/device/driver; do
  [ -e "$n" ] || continue
  case $(basename "$(readlink "$n")") in
    panfrost|panthor) family=mali;; powervr) family=powervr;; msm) family=adreno;;
  esac
done
echo "GPU: ${model:-unknown} (family $family; SoC $(getprop ro.soc.model); GLES: ${gles:-?})"
say "· GPU: $(echo "${model:-unknown}" | sed 's/^Adreno\([0-9][0-9]*\).*/Adreno \1/')$([ $family = any ] && echo ' (no hardware driver for it: software rendering only)')"

# --- the order ---
drivers() { grep -v '^#' $D/drivers.tsv | grep -v '^$'; }
# a driver's manifest, the glob in drivers.tsv resolved in the chroot (first match)
icd() {
  p=$(drivers | awk -F'\t' -v n="$1" '$1 == n { print $3 }')
  [ -n "$p" ] || return
  for g in $p; do
    for f in $R$g; do [ -f "$f" ] && { echo "${f#$R}"; return; }; done
  done
  echo "${p%% *}"
}
fam() { drivers | awk -F'\t' -v n="$1" '$1 == n { print $2 }'; }
order=""
if [ -n "$FORCE" ]; then
  order=$FORCE
else
  if [ -n "$model" ]; then
    pref=$(grep -v '^#' $D/prefer.tsv | while IFS='	' read -r pat rest; do
      [ -n "$pat" ] || continue
      case $model in $pat) echo "$rest" | tr '\t' ' '; break;; esac
    done)
    # (a GPU's own family, or the phone's own driver through Venus)
    for v in $pref; do case $(fam $v) in "$family"|vendor) order="$order $v";; esac; done
  fi
  for v in $(drivers | awk -F'\t' -v f="$family" '$2 == f { print $1 }'); do
    case " $order " in *" $v "*) ;; *) order="$order $v";; esac
  done
  for v in $(drivers | awk -F'\t' '$2 == "vendor" || $2 == "any" { print $1 }'); do
    case " $order " in *" $v "*) ;; *) order="$order $v";; esac
  done
fi
echo "trying:$order"
say "· Testing $(echo $order | wc -w) drivers, best first"

# --- the test ---
# prints the probe's line; 0 = a hardware GPU passed, 2 = only software passed, 1 = failed
# the environment a driver needs besides its manifest (Venus: its server, running outside the chroot)
VENUS=$R/opt/venus-server/venus-server.sh
extra_env() {
  case $1 in
    venus) echo "VN_DEBUG=vtest";;
    # MaliSX2: its Wayland windows through its layer; no Vulkan conformance version, which wgpu
    # otherwise holds against it
    malisx2) echo "VK_ADD_IMPLICIT_LAYER_PATH=/opt/malisx2/layer"; echo "WGPU_ALLOW_UNDERLYING_NONCOMPLIANT_ADAPTER=1";;
  esac
}
try() {
  f=$(icd "$1")
  if [ -z "$f" ] || [ ! -f "$R$f" ]; then echo "not installed"; return 1; fi
  if [ "$1" = venus ]; then
    [ -f $VENUS ] || { echo "not installed"; return 1; }
    R=$R sh $VENUS start >/dev/null 2>&1 || { echo "fail the Venus server didn't start"; return 1; }
  fi
  X=$(extra_env "$1")
  if [ -x "$R$PROBE" ]; then
    out=$(timeout 45 chroot $R /usr/bin/env -i HOME=/root PATH=/usr/bin TMPDIR=/tmp \
          VK_ICD_FILENAMES=$f VK_LOADER_LAYERS_DISABLE='~all~' $X $PROBE 2>&1 | grep -E '^(ok|fail) ' | tail -1)
  else
    # (an install without the probe: listing a device is the best check there is)
    out=$(timeout 30 chroot $R /usr/bin/env -i HOME=/root PATH=/usr/bin VK_ICD_FILENAMES=$f $X \
          vulkaninfo --summary 2>&1 | sed -n 's/^[[:space:]]*deviceName[[:space:]]*=[[:space:]]*/ok gpu - /p' | head -1)
    [ -n "$out" ] || out="fail vulkaninfo"
  fi
  [ -n "$out" ] || out="fail no output (crashed or timed out)"
  echo "$out"
  case $out in
    "ok gpu"*) return 0;; "ok cpu"*|"ok other"*) return 2;; *) return 1;;
  esac
}

echo "# $(date) — GPU ${model:-unknown} ($family)" > $LOG
best=""; soft=""
for v in $order; do
  case " ${ENZ_GPU_SKIP:-} " in *" $v "*) echo "  $v: skipped (ENZ_GPU_SKIP)"; continue;; esac
  res=$(try $v); s=$?
  echo "  $v: $res"
  echo "$v	$res" >> $LOG
  case $s in
    0) say "✓ $v works: $(echo "$res" | sed 's/^ok [a-z]* [0-9]* //; s/ |.*//')"; best=$v; break;;
    2) say "· $v works, but in software (slow): kept as the fallback"; [ -z "$soft" ] && soft=$v;;
    *) case $res in   # (in words here; the driver's own message is in the log)
         "not installed") why="not available";;
         *"no device"*) why="doesn't recognise this GPU";;
         *"crashed or timed out"*) why="crashed";;
         *hang*) why="the GPU stopped responding";;
         *results*) why="computed wrong results";;
         *) why="failed";;
       esac
       say "· $v: $why, trying the next";;
  esac
done
status=gpu
[ -n "$best" ] || { best=$soft; status=software; }
# Shared GPU buffers (WebKit's GPU process paints into dma-bufs the browser's window draws): MaliSX2's
# GL (Zink on it: GLES 2, no dma-buf import) can't, the phone's own driver through Venus can, so where
# MaliSX2 is the driver and Venus passes too, the browser uses Venus (gpu-share.env, its launcher)
share=""
if [ "$best" = malisx2 ] && [ -z "$FORCE" ]; then
  case " ${ENZ_GPU_SKIP:-} " in *" venus "*) ;; *)
    res=$(try venus); s=$?
    echo "  venus (shared buffers): $res"
    echo "venus-share	$res" >> $LOG
    [ $s = 0 ] && share=venus;;
  esac
fi
# the Venus server runs only when Venus is used (the app's shell launch starts it at boot)
[ "$best" = venus ] || [ "$share" = venus ] || { [ -f $VENUS ] && R=$R sh $VENUS stop >/dev/null 2>&1; }
[ -n "$best" ] || status=none
echo $status > $OUT/gpu.status

if [ -z "$best" ]; then
  echo "no Vulkan driver works on this phone: the shell can't start (the lines above say why)"
  say "✗ No driver works on this phone (details: $LOG)"
  exit 1
fi
{
  echo "# written by installer/gpu/select-driver.sh — $(date) — GPU ${model:-unknown} ($family)"
  echo "ENZ_GPU_DRIVER=$best"
  echo "VK_ICD_FILENAMES=$(icd $best)"
  extra_env "$best"
  echo "WGPU_BACKEND=vulkan"
  # (Android's display, not DRM: Mesa's software WSI path, for the Mesa builds that don't know
  # the compositor's lent window buffers; ours take those, without a copy, where it lends them:
  # tools/mesa-wsi-patches)
  echo "MESA_VK_WSI_DEBUG=sw"
  echo "ENZIM_BUFFER_LENDER=/androidcache/enzim-buffers"
  # per-chip extras (quirks.tsv beside this script)
  if [ -f $D/quirks.tsv ] && [ -n "$model" ]; then
    grep -v '^#' $D/quirks.tsv | while IFS='	' read -r pat drv env; do
      [ -n "$pat" ] || continue
      case $model in $pat) { [ "$drv" = "*" ] || [ "$drv" = "$best" ]; } && echo "$env";; esac
    done
  fi
  [ -n "$share" ] && echo "ENZ_GPU_SHARE_ENV=/opt/enzimos-mobile/gpu-share.env"
} > $OUT/gpu.env
if [ -n "$share" ]; then
  {
    echo "# written by installer/gpu/select-driver.sh — the driver of apps that share GPU buffers"
    echo "ENZ_GPU_DRIVER=$share"
    echo "VK_ICD_FILENAMES=$(icd $share)"
    extra_env "$share"
    echo "WGPU_BACKEND=vulkan"
    # (windows go to the compositor as dma-bufs, which Arm's EGL samples in place: the shell's
    # software present, a whole-window copy per frame, is switched off; empty overrides it)
    echo "MESA_VK_WSI_DEBUG="
  } > $OUT/gpu-share.env
else
  rm -f $OUT/gpu-share.env
fi
echo "using $best$([ -n "$share" ] && echo ", $share for shared buffers") → $OUT/gpu.env"
if [ $status = software ]; then say "! Using $best: software rendering (no GPU driver passed)"; else say "✓ Using $best"; fi
exit 0
