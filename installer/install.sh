#!/usr/bin/env bash
# enzimOS Mobile — install on a LineageOS / AOSP phone (aarch64) over adb.
#
#   installer/install.sh [-s SERIAL] [--with-optional] [--local] [--dry-run] [--yes] [--keep-adb-root] <step>
#
#   all       everything below in order, then a restart and a final check. Finished steps are
#             remembered on the phone: run it again to continue after an error or a reboot.
#
# Steps (each can also be run on its own):
#   check     what the phone has and lacks (changes nothing)
#   root      Magisk on a clean LineageOS (needs Developer options → Rooted debugging); skipped
#             when the phone is rooted. Writes the boot partition after asking (--yes: don't ask)
#   rootfs    the Linux system (Arch Linux ARM) → /data/local/tmp/chrootarch (refuses if one is there)
#   packages  its packages (installer/packages.txt), the Turnip GPU driver and enzimOS Mobile's
#             package repository (`repo`)
#   repo      only the enzimOS Mobile package repository (its signing key checked against the
#             one pinned here): where enzimOS's packages and updates come from
#   gpu       the Vulkan drivers this phone's GPU can use; keeps the first that passes a real GPU
#             test (installer/gpu/). Safe to run again
#   module    the enzimOS app and its Magisk module (home screen, phone and SMS roles, boot service)
#   system    the shell, the phone service and the enzim apps
#   verify    check a finished install (changes nothing)
#
# enzimOS comes from enzimOS Mobile's package repository (aarch64, signed): the gpu, module and system
# steps install its packages, and Settings → System update keeps them current (enzimos-update).
# --local installs this computer's builds instead (a checkout: docs/DEVELOPMENT.md); an unpacked
# bundle with a payload (tools/release/make_bundle.sh) installs its prebuilt files.
# Needs adb, ~6 GB free on the phone's /data (12 with --with-optional), internet on the phone and no
# screen lock while it runs (it restarts the phone; with a PIN, adb waits for it to be typed).
# Everything the steps print in detail goes to a log on this computer (build/logs/); the screen
# shows one line per action.
# adb gets root for the install (Magisk); a finished `all` takes it back (adb without root),
# unless --keep-adb-root (development phones).
# Running it on your daily phone is your call: it becomes enzimOS's home screen, dialer and SMS app
# (Magisk → Modules → remove "enzimOS Mobile" gives the stock UI back; the rootfs stays until deleted).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SERIAL=""; OPTIONAL=0; DRY=0; YES=0; KEEP_ADB_ROOT=0; STEP=""; LOCAL=0
usage() { sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; }
while [ $# -gt 0 ]; do
  case $1 in
    -s) SERIAL=$2; shift 2;;
    --with-optional) OPTIONAL=1; shift;;
    --dry-run) DRY=1; shift;;
    --yes) YES=1; shift;;
    --keep-adb-root) KEEP_ADB_ROOT=1; shift;;
    --local) LOCAL=1; shift;;
    -h|--help) usage; exit 0;;
    *) STEP=$1; shift;;
  esac
done
[ -n "$STEP" ] || { usage; exit 1; }
[ -n "$SERIAL" ] && export ENZ_DEVICE=$SERIAL ANDROID_SERIAL=$SERIAL
# (the dev deploy scripts it uses from a checkout leave their dev-only shortcuts out)
export ENZ_INSTALLER=1
ADB=(adb); [ -n "$SERIAL" ] && ADB=(adb -s "$SERIAL")
SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}

R=/data/local/tmp/chrootarch
# from a checkout: the workspace's builds (tools/workspace.sh); from a bundle: its payload
HOST_DIR=${ENZ_WORKSPACE:-$(cd "$ROOT/../.." && pwd)}/os/enzimos-mobile-host
APK=$HOST_DIR/android/build/outputs/apk/release/app-release.apk
ZIP=$ROOT/build/enzimos-mobile.zip
# Run from an unpacked bundle (tools/release/make_bundle.sh): everything is prebuilt there
PAYLOAD=$ROOT/payload
BUNDLE=0
if [ -f "$PAYLOAD/rootfs.tar.zst" ]; then
  BUNDLE=1
  APK=$PAYLOAD/android/CompositorApp.apk
  ZIP=$PAYLOAD/android/enzimos-mobile.zip
fi
# where enzimOS comes from: repo (enzimOS Mobile's package repository), local (this computer's
# builds, --local) or bundle (a payload's prebuilt files)
SOURCE=repo
[ $BUNDLE = 1 ] && SOURCE=bundle
[ $LOCAL = 1 ] && SOURCE=local
# enzimOS Mobile's pacman repository and the fingerprint of the key its releases are signed with
MOBILE_REPO=enzimos-mobile
MOBILE_SERVER='https://mobile-packages.enzim.dev/$repo/$arch'
MOBILE_KEY_URL=https://mobile-packages.enzim.dev/enzimos-mobile-packages.asc
MOBILE_KEY_FPR=E3F30813AD75A570560223CFD7043C9CAA482C68
# files of enzimOS's packages a phone may have from before they were packages (installed from a
# computer): taken over by the packages
ADOPT=(--overwrite '/usr/local/*' --overwrite '/opt/*' --overwrite '/usr/lib/gstreamer-1.0/libgstmsmvidc.so' --overwrite '/usr/lib/gstreamer-1.0/libgstmfc.so'
  --overwrite '/etc/ld.so.conf.d/usr-local.conf' --overwrite '/usr/share/applications/*'
  --overwrite '/usr/share/dbus-1/services/dev.enzim.Phone1.service' --overwrite '/usr/share/xdg-desktop-portal/*')
ALARM_URL=http://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz
CACHE=$ROOT/build/cache
LOGDIR=$ROOT/build/logs
mkdir -p "$LOGDIR"
LOG=$LOGDIR/install-$(date +%Y%m%d-%H%M%S)-$STEP.log
: > "$LOG"

# --- what the screen shows ---------------------------------------------------------------------
# A step's title, what it does and how long it takes; then one line per action:
#   ✓ done   · doing / note   ! needs your attention   ✗ failed
TOTAL=9
title() {  # <number> <title> [what it does]
  printf '\n[%s/%s] %s\n' "$1" "$TOTAL" "$2"
  [ -z "${3:-}" ] || printf '      %s\n' "$3"
  printf '\n=== [%s/%s] %s ===\n' "$1" "$TOTAL" "$2" >> "$LOG"
}
ok()   { echo "  ✓ $*"; echo "ok: $*" >> "$LOG"; }
info() { echo "  · $*"; echo "info: $*" >> "$LOG"; }
warn() { echo "  ! $*"; echo "warn: $*" >> "$LOG"; }
more() { echo "    $*"; echo "      $*" >> "$LOG"; }
die() {
  echo; echo "  ✗ $*" >&2
  echo "error: $*" >> "$LOG"
  echo "    Log: $LOG" >&2
  exit 1
}
# a step failed part-way: what happened (the log's last lines), and how to carry on
failed() {
  echo; echo "  ✗ $*" >&2
  echo "error: $*" >> "$LOG"
  echo "    Last lines of the log:" >&2
  grep -v '^\s*$' "$LOG" | tail -n 12 | sed 's/^/      | /' >&2
  echo "    Full log: $LOG" >&2
  echo "    Fix what it says, then run the same command again: it continues where it stopped." >&2
  exit 1
}
# a command on this computer, its output to the log only
q() { "$@" >> "$LOG" 2>&1; }

# Magisk's su (Android 11+: /debug_ramdisk), else whatever `su` the phone has
SU=""
# Magisk's own command, for the phone's shell: not on its PATH on every phone (Magisk links it into
# /system/bin only on some), so found there or next to its su
MAGISK='$(command -v magisk || ls /debug_ramdisk/magisk /sbin/magisk 2>/dev/null | head -1)'

find_su() {
  for s in /debug_ramdisk/su /sbin/su su; do
    if "${ADB[@]}" shell "$s -c id" 2>/dev/null | grep 'uid=0' >/dev/null; then SU=$s; return 0; fi
  done
  return 1
}

# Magisk's setup done: its tools in /data/adb/magisk (what module installs need)
magisk_ready() {
  "${ADB[@]}" shell "$SU -c 'test -x /data/adb/magisk/busybox'" 2>/dev/null
}

# Magisk on the phone, whether or not adb's shell may use it yet: its su in the boot ramdisk, or its app
magisk_present() {
  local out; out=$("${ADB[@]}" shell "ls /debug_ramdisk/magisk /sbin/magisk 2>/dev/null; pm list packages com.topjohnwu.magisk 2>/dev/null" 2>/dev/null || true)
  case $out in *magisk*) return 0;; *) return 1;; esac
}

# Run a script on the phone as root (pushed as a file: no quoting through adb/su). Everything it
# prints goes to the log; lines it starts with "» " are also shown (say: ✓ / · / ! lines).
run_root() {
  local tmp; tmp=$(mktemp)
  {
    echo 'set -e'
    echo "R=$R"
    echo 'say() { echo "» $*"; }'
    cat
  } > "$tmp"
  if [ $DRY = 1 ]; then echo "--- would run as root:"; cat "$tmp"; rm -f "$tmp"; return 0; fi
  "${ADB[@]}" push "$tmp" /data/local/tmp/enzimos-step.sh >/dev/null 2>&1
  rm -f "$tmp"
  set +e
  "${ADB[@]}" shell "$SU -c 'sh /data/local/tmp/enzimos-step.sh 2>&1; s=\$?; rm -f /data/local/tmp/enzimos-step.sh; exit \$s'" \
    | tee -a "$LOG" | sed -u -n 's/^» /  /p'
  local s=${PIPESTATUS[0]}
  set -e
  return "$s"
}

# the chroot's mounts + a command inside it (same environment the shell gets)
CHROOT_PRE='
mkdir -p $R/proc $R/sys $R/dev $R/dev/pts $R/tmp
awk -v m=$R "\$5 == m {f = 1} END {exit !f}" /proc/self/mountinfo || mount -o rbind $R $R
mount -o remount,bind,suid $R 2>/dev/null || true
mountpoint -q $R/proc || mount -t proc proc $R/proc
mountpoint -q $R/sys || mount -t sysfs sysfs $R/sys
mountpoint -q $R/dev || mount -o bind /dev $R/dev
mountpoint -q $R/dev/pts || mount -t devpts devpts $R/dev/pts
mkdir -p $R/dev/shm; grep -q " $R/dev/shm " /proc/mounts || mount -t tmpfs -o mode=1777,nosuid,nodev,size=256m tmpfs $R/dev/shm
in_chroot() { chroot $R /usr/bin/env -i HOME=/root PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/usr/sbin LANG=C.UTF-8 "$@"; }
'

# a screen lock on the phone (verifying an empty credential fails only when one is set)
screen_locked() {
  local out; out=$("${ADB[@]}" shell "cmd lock_settings verify" 2>&1 || true)
  case $out in *"lock credential"*) return 0;; *) return 1;; esac
}
SCREEN_LOCK_HELP="Turn it off: on enzimOS, Settings → Security → Remove PIN;
    on stock Android, Settings → Security → Screen lock → None. Then run this again.
    (The install restarts the phone, and after a restart Android keeps adb locked out until the
    PIN is typed on the phone. You can set the PIN again when it's done.)"

# --- 1. check ----------------------------------------------------------------------------------
# BLOCKERS: what stops `all` before it changes anything
BLOCKERS=()
step_check() {
  title 1 "Phone check" "What the phone has and lacks. Changes nothing."
  "${ADB[@]}" get-state >/dev/null 2>&1 || die "No phone found over adb. Connect it (USB, or adb connect <ip>) and allow this computer on the phone, then run this again. Several phones: -s <serial> (adb devices)."
  local model device rel lineage
  model=$("${ADB[@]}" shell getprop ro.product.model | tr -d '\r')
  device=$("${ADB[@]}" shell getprop ro.product.device | tr -d '\r')
  rel=$("${ADB[@]}" shell getprop ro.build.version.release | tr -d '\r')
  lineage=$("${ADB[@]}" shell getprop ro.lineage.version 2>/dev/null | tr -d '\r' || true)
  info "Phone: $model ($device), Android $rel${lineage:+, LineageOS $lineage}"
  # tested on Android 15 (LineageOS 22.x), 16 (LineageOS 23.x) and 17 (LineageOS 24.x): others may
  # work, aren't tested
  local sdk; sdk=$("${ADB[@]}" shell getprop ro.build.version.sdk | tr -d '\r')
  case $sdk in
    35|36|37) ok "Android $rel: a tested version (Android 15, 16 or 17)";;
    *) warn "Android $rel isn't tested: enzimOS is made for Android 15, 16 and 17 (LineageOS 22.x to 24.x)"
       more "It may work; if something doesn't, that's the first suspect.";;
  esac
  if [ "$("${ADB[@]}" shell getprop ro.product.cpu.abi | tr -d '\r')" = arm64-v8a ]; then ok "64-bit ARM"; else
    BLOCKERS+=("This phone isn't 64-bit ARM (arm64-v8a): enzimOS can't run on it."); warn "Not a 64-bit ARM phone"; fi
  local gpu soc
  gpu=$("${ADB[@]}" shell cat /sys/class/kgsl/kgsl-3d0/gpu_model 2>/dev/null | tr -d '\r' || true)
  soc=$("${ADB[@]}" shell getprop ro.soc.model | tr -d '\r')
  if [ -n "$gpu" ]; then ok "GPU: $gpu (SoC $soc)"; else
    info "GPU: not an Adreno (SoC $soc): the shell may only run with software rendering (slow)"; fi
  if find_su; then
    ok "Root ($SU)"
    if "${ADB[@]}" shell "$SU -c '[ -x \"$MAGISK\" ]'" >/dev/null 2>&1; then ok "Magisk"; else
      BLOCKERS+=("Root is there but not Magisk's: the install needs Magisk (docs/INSTALL.md)."); warn "Root isn't Magisk"; fi
  elif magisk_present; then
    info "Magisk is installed, adb isn't allowed root yet: the next step allows it (no new rooting)"
  else
    info "No root yet: the next step adds Magisk (needs Developer options → Rooted debugging)"
  fi
  local free; free=$("${ADB[@]}" shell "df -k /data" | awk 'NR==2{print int($4/1048576)}')
  local need=6; [ $OPTIONAL = 1 ] && need=12
  if [ "${free:-0}" -ge $need ]; then ok "${free} GB free on /data ($need needed)"; else
    BLOCKERS+=("Only ${free:-?} GB free on the phone's /data; the install needs about $need GB. Free some space (photos, videos, apps) and run this again.")
    warn "Only ${free:-?} GB free on /data ($need GB needed)"; fi
  if [ "$("${ADB[@]}" shell getenforce | tr -d '\r')" = Enforcing ]; then ok "SELinux enforcing"; else
    warn "SELinux isn't enforcing (enzimOS works either way; enforcing is safer)"; fi
  if screen_locked; then
    BLOCKERS+=("A screen lock (PIN, pattern or password) is set. $SCREEN_LOCK_HELP")
    warn "A screen lock is set: it has to be off while installing"
  else
    ok "No screen lock"
  fi
  # the phone's clock: packages are signed, and a clock far off makes their signatures look invalid
  local pt ct
  pt=$("${ADB[@]}" shell date +%s | tr -d '\r'); ct=$(date +%s)
  if [ -n "$pt" ] && [ $(( pt > ct ? pt - ct : ct - pt )) -gt 3600 ]; then
    warn "The phone's clock is off by $(( (pt > ct ? pt - ct : ct - pt) / 60 )) minutes: turn on automatic date and time"
    more "(Settings → System → Date & time), or package downloads can fail their signature check."
  else
    ok "Clock"
  fi
  if "${ADB[@]}" shell "ping -c 1 -W 4 archlinuxarm.org" >/dev/null 2>&1 || "${ADB[@]}" shell "ping -c 1 -W 4 1.1.1.1" >/dev/null 2>&1; then
    ok "Internet on the phone"
  else
    BLOCKERS+=("The phone has no internet: it downloads the Linux packages itself. Connect it to Wi-Fi and run this again.")
    warn "No internet on the phone"
  fi
  if [ -n "$SU" ]; then
    if "${ADB[@]}" shell "$SU -c 'test -d $R/usr'" 2>/dev/null; then info "A Linux system is already installed (it's kept)"; fi
    if "${ADB[@]}" shell "$SU -c 'test -d /data/adb/modules/enzimos-mobile'" 2>/dev/null; then info "The enzimOS module is already installed"; fi
  fi
  case $SOURCE in
    bundle) info "Installing from the bundle ($(head -1 "$ROOT/MANIFEST" 2>/dev/null))";;
    local) info "Installing what this computer built (--local)";;
    *) info "Installing enzimOS Mobile's published packages";;
  esac
}

# --- 2. root -----------------------------------------------------------------------------------
# Root a clean LineageOS phone with Magisk (skipped when the phone has root already).
# Needs Developer options → "Rooted debugging" (LineageOS builds have it): adb runs as root, so the
# phone's own boot image is read, patched with Magisk's own patch script (from the official Magisk
# APK) and written back — no boot.img download, no fastboot. The original image is kept on this
# computer first (build/cache/boot-backup-*). Writes a boot partition: asks before it does.
MAGISK_API=https://api.github.com/repos/topjohnwu/Magisk/releases/latest
step_root() {
  title 2 "Root (Magisk)" "Patches the phone's own boot image with Magisk. Skipped when the phone is rooted."
  # (root alone isn't enough: an install stopped between the restart and Magisk's setup leaves
  # Magisk without its tools, and module installs fail with "Incomplete Magisk install")
  if find_su; then
    if magisk_present && ! magisk_ready; then grant_shell_root; return 0; fi
    ok "Already rooted ($SU)"; return 0
  fi
  # rooted already with Magisk (by the user, before the install) but adb's shell isn't allowed yet:
  # never patched again, only the shell's root is allowed
  if magisk_present; then
    ok "Magisk is already installed: not rooting again"
    [ $DRY = 1 ] && { echo "--- would allow adb's shell root in Magisk"; return 0; }
    grant_shell_root
    return 0
  fi
  [ "$("${ADB[@]}" shell getprop ro.lineage.version 2>/dev/null | tr -d '\r')" ] || \
    warn "Not LineageOS: without Rooted debugging, root the phone with the Magisk app (docs/INSTALL.md) and run this again"
  [ $DRY = 1 ] || "${ADB[@]}" root >/dev/null 2>&1 || true
  sleep 2; wait_adb
  if [ "$("${ADB[@]}" shell id -u 2>/dev/null | tr -d '\r')" != 0 ] && [ $DRY = 0 ]; then
    die "adb can't run as root. On the phone: Settings → System → Developer options → turn on \"Rooted debugging\", then run this again."
  fi
  local slot part dev
  slot=$("${ADB[@]}" shell getprop ro.boot.slot_suffix | tr -d '\r')
  # (phones launched with Android 13+ keep the ramdisk in init_boot: Magisk patches that one)
  part=boot
  "${ADB[@]}" shell "[ -e /dev/block/by-name/init_boot$slot ]" 2>/dev/null && part=init_boot
  dev=/dev/block/by-name/$part$slot
  info "Will patch $part$slot ($dev)"
  mkdir -p "$CACHE"
  local apk=${MAGISK_APK:-}
  if [ -z "$apk" ]; then
    local url; url=$(curl -fsSL "$MAGISK_API" | grep -o '"browser_download_url": *"[^"]*Magisk-v[^"]*\.apk"' | head -1 | sed 's/.*"\(http[^"]*\)"/\1/')
    [ -n "$url" ] || die "Couldn't find Magisk's latest release (no internet on this computer?). Or download Magisk's APK yourself and run: MAGISK_APK=/path/to/Magisk.apk $0 root"
    apk=$CACHE/$(basename "$url")
    if [ ! -s "$apk" ]; then info "Downloading $(basename "$url")"; [ $DRY = 1 ] || curl -fL --progress-bar "$url" -o "$apk"; fi
  fi
  info "Magisk: $(basename "$apk")"
  [ $DRY = 1 ] && { echo "--- would back up $dev, patch it with Magisk's boot_patch.sh, ask, write it back, reboot"; return 0; }
  # Magisk's patch kit, laid out as its app does: lib*.so → the tool's name, the assets beside them
  local kit; kit=$(mktemp -d)
  unzip -q -o "$apk" 'lib/arm64-v8a/*' 'lib/armeabi-v7a/libmagisk*.so' 'assets/*' -d "$kit" 2>/dev/null || true
  [ -f "$kit/assets/boot_patch.sh" ] || die "$(basename "$apk") has no boot_patch.sh (an unexpected Magisk version)"
  mkdir -p "$kit/out"
  for f in "$kit"/lib/arm64-v8a/lib*.so "$kit"/lib/armeabi-v7a/libmagisk32.so; do
    [ -f "$f" ] || continue; n=$(basename "$f" .so); cp "$f" "$kit/out/${n#lib}"
  done
  # (32-bit magisk: libmagisk32.so in older releases, the 32-bit libmagisk.so since)
  [ -f "$kit/out/magisk32" ] || { [ -f "$kit/lib/armeabi-v7a/libmagisk.so" ] && cp "$kit/lib/armeabi-v7a/libmagisk.so" "$kit/out/magisk32"; }
  cp "$kit"/assets/boot_patch.sh "$kit"/assets/util_functions.sh "$kit"/assets/addon.d.sh "$kit"/assets/stub.apk "$kit/out/" 2>/dev/null || true
  "${ADB[@]}" shell "rm -rf /data/local/tmp/magisk-patch && mkdir -p /data/local/tmp/magisk-patch"
  "${ADB[@]}" push "$kit/out/." /data/local/tmp/magisk-patch/ >/dev/null 2>&1
  rm -rf "$kit"
  "${ADB[@]}" shell "cd /data/local/tmp/magisk-patch && chmod 755 * && dd if=$dev of=boot.img bs=4M 2>/dev/null"
  local backup; backup=$CACHE/boot-backup-$("${ADB[@]}" shell getprop ro.serialno | tr -d '\r')-$part$slot-$(date +%Y%m%d-%H%M).img
  "${ADB[@]}" pull /data/local/tmp/magisk-patch/boot.img "$backup" >/dev/null 2>&1
  ok "Original $part$slot saved on this computer: $backup"
  # (the flags as the Magisk app works them out for this phone — keep verity / forced encryption,
  # vbmeta — instead of the script's bare defaults)
  q "${ADB[@]}" shell "cd /data/local/tmp/magisk-patch && BOOTMODE=true sh -c '. ./util_functions.sh; get_flags; export KEEPVERITY KEEPFORCEENCRYPT PATCHVBMETAFLAG RECOVERYMODE; echo \"flags: keepverity=\$KEEPVERITY keepforceencrypt=\$KEEPFORCEENCRYPT patchvbmeta=\$PATCHVBMETAFLAG\"; BOOTMODE=true sh ./boot_patch.sh boot.img'" \
    || failed "Magisk's patch failed (nothing was written to the phone)"
  "${ADB[@]}" shell "[ -s /data/local/tmp/magisk-patch/new-boot.img ]" || failed "Magisk made no patched image (nothing was written to the phone)"
  ok "Boot image patched"
  if [ "${YES:-0}" != 1 ]; then
    echo
    echo "    Ready to write the patched image to $part$slot and restart the phone. If it doesn't"
    echo "    start afterwards, put the original back: fastboot flash $part$slot \"$backup\""
    printf '    Type YES to write it: '; read -r answer
    [ "$answer" = YES ] || die "Stopped: nothing was written to the phone."
  fi
  # (the kit stays: after the restart it becomes Magisk's own folder, as the Magisk app's setup makes it)
  "${ADB[@]}" shell "dd if=/data/local/tmp/magisk-patch/new-boot.img of=$dev bs=4M && sync && rm -f /data/local/tmp/magisk-patch/*boot.img" >> "$LOG" 2>&1
  q "${ADB[@]}" install -r "$apk" || warn "Install the Magisk app yourself: $apk"
  info "Restarting the phone (about a minute)"
  # (adb can report an error when the phone drops off USB before it answers: the restart goes ahead)
  "${ADB[@]}" reboot >> "$LOG" 2>&1 || true
  wait_boot
  grant_shell_root
}

# Root for adb's shell, once Magisk is on the phone (just patched by step_root, or installed by the
# user before the install). With Rooted debugging adb itself runs as root, so the grant goes straight
# into Magisk's database (a fresh Magisk on Android 16 refuses the shell's requests outright, with no
# prompt to answer); without it, Magisk asks on the phone
grant_shell_root() {
  local granted=0
  "${ADB[@]}" root >/dev/null 2>&1 || true
  sleep 3
  # (adb root restarts adb on the phone: over Wi-Fi the connection has to be made again)
  wait_adb
  if [ "$("${ADB[@]}" shell id -u 2>/dev/null | tr -d '\r')" = 0 ]; then
    local j=0
    until "${ADB[@]}" shell "$MAGISK -v" >/dev/null 2>&1; do j=$((j + 1)); [ $j -gt 30 ] && break; sleep 2; done
    "${ADB[@]}" shell "$MAGISK --sqlite \"REPLACE INTO policies (uid,policy,until,logging,notification) VALUES(2000,2,0,1,0)\"" >> "$LOG" 2>&1 \
      && granted=1 && ok "Root allowed for adb (Rooted debugging)"
  fi
  # Magisk's folder (its tools, which module installs need) from the patch kit, as its app's
  # "additional setup" does; Magisk itself only makes the folder, empty
  if find_su && "${ADB[@]}" shell "$SU -c 'test -d /data/local/tmp/magisk-patch && ! test -x /data/adb/magisk/busybox'" 2>/dev/null; then
    q "${ADB[@]}" shell "$SU -c 'cp -af /data/local/tmp/magisk-patch/. /data/adb/magisk/ && chown -R 0:0 /data/adb/magisk && chmod -R 755 /data/adb/magisk && rm -rf /data/local/tmp/magisk-patch'" \
      && ok "Magisk's setup finished"
  fi
  # Magisk set up already (rooted by the user before, or just now): nothing to do on the phone
  if find_su && "${ADB[@]}" shell "$SU -c 'test -x /data/adb/magisk/busybox'" 2>/dev/null; then
    ok "Rooted ($SU)"
    return 0
  fi
  echo
  echo "    On the phone: open the Magisk app once. If it says it needs additional setup, tap OK:"
  echo "    it finishes and restarts the phone."
  [ $granted = 1 ] || echo "    Then allow root for \"Shell\" when Magisk asks."
  echo "    Waiting for that…"
  local i=0
  # done: root works from adb's shell and Magisk's setup is in place (its tools in /data/adb/magisk)
  until find_su && "${ADB[@]}" shell "$SU -c 'test -x /data/adb/magisk/busybox'" 2>/dev/null; do
    i=$((i + 1)); [ $i -gt 150 ] && die "Magisk isn't ready yet: open the Magisk app, let it finish its setup$([ $granted = 1 ] || echo ' and allow root for "Shell" (Superuser)'), then run this again."
    sleep 3
  done
  ok "Rooted ($SU)"
}

# Root for adb again when Magisk is on the phone but adb's shell may not use it: after a restart adb
# runs as the shell user again, and Magisk's setup (its app's "additional setup") empties its list of
# grants. Asks for nothing on the phone with Rooted debugging on.
ensure_root() {
  if find_su; then
    { [ $DRY = 1 ] || ! magisk_present || magisk_ready; } && return 0
    grant_shell_root; return 0
  fi
  [ $DRY = 1 ] && return 0
  magisk_present || return 1
  grant_shell_root
  find_su
}

# After a finished install adb no longer needs root: Magisk's grant for adb's shell (uid 2000, made by
# grant_shell_root) is removed and adbd goes back to running as the shell user. Left in place, any
# computer allowed to debug the phone would have root on it without a prompt. (--keep-adb-root: dev phones)
revoke_adb_root() {
  [ $KEEP_ADB_ROOT = 1 ] && { info "adb keeps its root (--keep-adb-root)"; return 0; }
  find_su >/dev/null 2>&1 || return 0
  "${ADB[@]}" shell "$SU -c '$MAGISK --sqlite \"DELETE FROM policies WHERE uid=2000\"'" >> "$LOG" 2>&1 || true
  if [ "$("${ADB[@]}" shell id -u 2>/dev/null | tr -d '\r')" = 0 ]; then
    "${ADB[@]}" unroot >> "$LOG" 2>&1 || true
    sleep 3
    wait_adb
  fi
  ok "adb's root for the install is taken back"
  more "(running the installer again asks Magisk for it again; turn off Developer options →"
  more "Rooted debugging and USB debugging when you don't need them)"
}

# wait until the phone is back on adb (after adb root / unroot or a restart). adb's own
# wait-for-device waits forever: a phone that doesn't reconnect over USB (it happens on some
# cables and ports after adbd restarts) gets a hint to replug, and the wait ends after 15 minutes
wait_adb() {
  local t=0 hinted=0
  until { case $SERIAL in *:*) adb connect "$SERIAL" >/dev/null 2>&1 || true;; esac
          timeout 20 "${ADB[@]}" wait-for-device >/dev/null 2>&1; }; do
    t=$((t + 20))
    if [ $hinted = 0 ] && [ $t -ge 60 ]; then
      hinted=1
      warn "The phone isn't back on adb yet: unplug and replug its USB cable (and answer an \"Allow USB debugging\" prompt on the phone if one shows). Waiting…"
    fi
    [ $t -ge 900 ] && die "The phone didn't come back on adb in 15 minutes. Replug it, check \"adb devices\" lists it, then run the installer again: it continues where it stopped."
  done
}

# wait until the phone has started (after a restart)
wait_boot() {
  wait_adb
  until [ "$("${ADB[@]}" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do sleep 3; done
  sleep 5
}

# --- 3. the Linux system -----------------------------------------------------------------------
step_rootfs() {
  title 3 "Linux system" "Arch Linux ARM, unpacked to $R. A ~600 MB download."
  find_su || die "No root: run the root step first ($0 root)."
  if "${ADB[@]}" shell "$SU -c 'test -f $R/.enzimos-rootfs-complete || test -x $R/usr/local/bin/enzimos-mobile || test -f $R/opt/turnip/usr/lib/libvulkan_freedreno.so'" 2>/dev/null; then die "A Linux system is already at $R. To start over, remove it first (unlink the storage folders before deleting: see docs/INSTALL.md)."; fi
  if "${ADB[@]}" shell "$SU -c 'test -d $R/usr'" 2>/dev/null; then
    info "An unfinished Linux system from an earlier run is there: unpacking again over it"
  fi
  mkdir -p "$CACHE"
  if [ -s "$CACHE/alarm.tar.gz" ]; then info "Using the downloaded Arch Linux ARM ($CACHE/alarm.tar.gz)"; else
    info "Downloading Arch Linux ARM"
    [ $DRY = 1 ] || curl -fL --progress-bar "$ALARM_URL" -o "$CACHE/alarm.tar.gz.part" || failed "Download failed ($ALARM_URL)"
    [ $DRY = 1 ] || mv "$CACHE/alarm.tar.gz.part" "$CACHE/alarm.tar.gz"
  fi
  info "Copying it to the phone"
  [ $DRY = 1 ] || q "${ADB[@]}" push "$CACHE/alarm.tar.gz" /data/local/tmp/alarm.tar.gz || failed "Copying to the phone failed"
  run_root <<'EOF' || failed "Unpacking the Linux system failed"
say "· Unpacking"
mkdir -p $R
cd $R
tar -xzpf /data/local/tmp/alarm.tar.gz
rm -f /data/local/tmp/alarm.tar.gz
# pacman 7 downloads as the unprivileged `alpm` user, but Android lets only its `inet` group (3003)
# open sockets: download as root
sed -i 's/^DownloadUser/#DownloadUser/' $R/etc/pacman.conf
# pacman's free-space check looks for the mount each folder is on, and in a chroot that isn't a mount
# of its own it finds none and refuses every transaction ("could not determine cachedir mount
# point"): the installer checks /data's free space itself (check)
sed -i 's/^CheckSpace/#CheckSpace/' $R/etc/pacman.conf
# Android has no resolver config for the chroot
rm -f $R/etc/resolv.conf
printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' > $R/etc/resolv.conf
# (complete: an interrupted unpack leaves a folder without this, and the next run unpacks again)
touch $R/.enzimos-rootfs-complete
say "✓ Linux system unpacked ($(du -sh $R 2>/dev/null | cut -f1))"
EOF
}

# --- 4. packages -------------------------------------------------------------------------------
step_packages() {
  title 4 "Linux packages" "Updates the system and installs what enzimOS needs. The longest step: 10-20 minutes."
  find_su || die "No root: run the root step first ($0 root)."
  local pkgs n
  if [ $OPTIONAL = 1 ]; then
    pkgs=$(grep -v '^\s*#' "$ROOT/installer/packages.txt" | grep -v '^\s*$' | tr '\n' ' ')
  else
    pkgs=$(sed '/^# optional:/q' "$ROOT/installer/packages.txt" | grep -v '^\s*#' | grep -v '^\s*$' | tr '\n' ' ')
  fi
  n=$(echo $pkgs | wc -w)
  [ $DRY = 1 ] || "${ADB[@]}" push "$ROOT/installer/sysusers-fallback.sh" /data/local/tmp/enzimos-sysusers.sh >/dev/null 2>&1
  [ $DRY = 1 ] || "${ADB[@]}" push "$ROOT/installer/fonts/60-enzimos-fonts.conf" /data/local/tmp/enz-fonts.conf >/dev/null 2>&1
  run_root <<EOF || failed "Installing the Linux packages failed"
$CHROOT_PRE
# (also here, for a rootfs unpacked by an older installer: see step_rootfs)
sed -i 's/^CheckSpace/#CheckSpace/' \$R/etc/pacman.conf
# every Arch Linux ARM mirror, after the main (nearest) one: pacman tries the next on a failed
# download (a mirror whose package list is newer than its files answers 404 for a while)
sed -i 's/^# *Server = /Server = /' \$R/etc/pacman.d/mirrorlist
# a download can still fail on all of them (a package published minutes ago): the package lists
# are fetched again and it's tried once more
pac() {
  in_chroot pacman "\$@" --noconfirm --noprogressbar && return 0
  say "· A download failed: fetching the package lists again and retrying"
  sleep 20
  in_chroot pacman -Syy --noconfirm --noprogressbar && in_chroot pacman "\$@" --noconfirm --noprogressbar
}
# Arch Linux ARM's default accounts (root/root, alarm/alarm) locked: setuid works in the Linux
# system (bubblewrap for Flatpak apps), and su must not take those passwords
for u in root alarm; do in_chroot passwd -l \$u >/dev/null 2>&1 || true; done
say "· Setting up the package signing keys"
in_chroot pacman-key --init
in_chroot pacman-key --populate archlinuxarm
# Arch's kernel and firmware: the chroot runs on Android's kernel, so they are ~1 GB of nothing (and
# their initramfs hook fails in a chroot)
kpkgs=\$(in_chroot pacman -Qq | grep -E '^(linux-aarch64|linux-firmware|mkinitcpio)' | tr '\n' ' ')
if [ -n "\$kpkgs" ]; then
  say "· Removing Arch's kernel and firmware (a phone uses Android's)"
  in_chroot pacman -Rdd --noconfirm \$kpkgs
fi
say "· Updating the system"
pac -Syu
say "· Installing $n packages and what they need"
pac -S --needed $pkgs
# the packages' system users and groups: systemd-sysusers (the pacman hook) fails on older Android
# kernels ("Failed to load user database: Protocol driver not attached"), so they are made from the
# same sysusers.d files with shadow's tools (what exists is left alone)
cp /data/local/tmp/enzimos-sysusers.sh \$R/tmp/enzimos-sysusers.sh && rm -f /data/local/tmp/enzimos-sysusers.sh
if ! in_chroot systemd-sysusers >/dev/null 2>&1; then
  say "· Creating the system accounts (this kernel is too old for systemd's tool)"
  in_chroot bash /tmp/enzimos-sysusers.sh
fi
rm -f \$R/tmp/enzimos-sysusers.sh
# the font order: the UI's Adwaita first, DejaVu for serif (installer/fonts)
cp /data/local/tmp/enz-fonts.conf \$R/etc/fonts/conf.d/60-enzimos-fonts.conf && chmod 644 \$R/etc/fonts/conf.d/60-enzimos-fonts.conf
rm -f /data/local/tmp/enz-fonts.conf
in_chroot fc-cache -f >/dev/null 2>&1 || true
# Turnip, Mesa's Vulkan driver for Adreno, beside the system Mesa: only enzimos-mobile and the apps
# it starts are pointed at it (VK_ICD_FILENAMES)
say "· Adding the Turnip GPU driver"
pac -Sw vulkan-freedreno
# (the newest file is often the package's .sig, which pacman downloads beside it)
pkg=\$(ls -t \$R/var/cache/pacman/pkg/vulkan-freedreno-*.pkg.tar.* | grep -v '\.sig\$' | head -1)
rm -rf \$R/opt/turnip && mkdir -p \$R/opt/turnip
in_chroot bsdtar -xf \${pkg#\$R} -C /opt/turnip
# (one manifest name whatever Mesa calls it: freedreno_icd.aarch64.json before Mesa 26, then
# freedreno_icd.json; the shell launcher's fallback names it)
J=\$R/opt/turnip/usr/share/vulkan/icd.d
for j in \$J/freedreno_icd*.json; do [ "\$j" = \$J/freedreno_icd.aarch64.json ] || mv -f "\$j" \$J/freedreno_icd.aarch64.json; done
sed -i 's#"library_path": "[^"]*"#"library_path": "/opt/turnip/usr/lib/libvulkan_freedreno.so"#' \$J/freedreno_icd.aarch64.json
# the package cache is ~1 GB; /data is small on phones (pacman -Scc --noconfirm answers "no" to
# removing everything, so the files are removed directly)
rm -f \$R/var/cache/pacman/pkg/*
# Secret Service: oo7 (packages.txt), unlocked by the shell once the PIN has opened its
# storage (enzimos-secrets). gnome-keyring, which an older install set up with a plain-text,
# empty-password keyring, goes: its D-Bus activation would otherwise start it whenever oo7 isn't
# running. oo7 moves its items over on its first start and the plain-text files are deleted then
in_chroot pacman -Qq gnome-keyring >/dev/null 2>&1 && in_chroot pacman -Rns --noconfirm gnome-keyring
# Avahi (Files -> Network discovery) browses only: the phone announces nothing on the network
sed -i 's/^#*disable-publishing=.*/disable-publishing=yes/' \$R/etc/avahi/avahi-daemon.conf 2>/dev/null || true
# KWallet's ksecretd must not take the Secret Service name from it
grep -q '^\[org.freedesktop.secrets\]' \$R/root/.config/kwalletrc 2>/dev/null || \
  { mkdir -p \$R/root/.config; printf '[org.freedesktop.secrets]\napiEnabled=false\n' >> \$R/root/.config/kwalletrc; }
# Store installs per user: Flathub for the user too (the package only adds the system remote)
in_chroot env XDG_RUNTIME_DIR=/tmp flatpak remote-add --user --if-not-exists flathub /usr/share/flatpak/remotes.d/flathub.flatpakrepo || true
mkdir -p \$R/usr/local/bin \$R/usr/local/share/enzim-icons
say "✓ Packages installed (Linux system: \$(du -sh \$R 2>/dev/null | cut -f1))"
EOF
  add_mobile_repo
}

# enzimOS Mobile's package repository in the Linux system: its signing key (checked against the
# fingerprint pinned above) trusted by pacman, the repository in pacman.conf. Re-runnable.
add_mobile_repo() {
  [ $DRY = 1 ] && { echo "--- would add the $MOBILE_REPO repository (key $MOBILE_KEY_FPR)"; return 0; }
  "${ADB[@]}" push "$ROOT/installer/update/repo-first.sh" /data/local/tmp/enzimos-repo-first.sh >/dev/null 2>&1
  run_root <<EOF || failed "Adding enzimOS Mobile's package repository failed"
$CHROOT_PRE
in_chroot curl -fsSL --retry 3 -o /tmp/enzim-mobile.asc $MOBILE_KEY_URL || { say "✗ Couldn't download the repository's signing key"; exit 1; }
fpr=\$(in_chroot gpg --with-colons --show-keys /tmp/enzim-mobile.asc 2>/dev/null | awk -F: '\$1 == "fpr" {print \$10; exit}')
if [ "\$fpr" != $MOBILE_KEY_FPR ]; then
  rm -f \$R/tmp/enzim-mobile.asc
  say "✗ The repository's signing key isn't the expected one (\$fpr)"; exit 1
fi
in_chroot pacman-key --add /tmp/enzim-mobile.asc >/dev/null 2>&1 && in_chroot pacman-key --lsign-key $MOBILE_KEY_FPR >/dev/null 2>&1 \
  || { say "✗ pacman didn't take the repository's key"; exit 1; }
rm -f \$R/tmp/enzim-mobile.asc
# first of the repositories (installer/update/repo-first.sh: pacman takes a replacement only from a
# repository listed before the replaced package's)
cp /data/local/tmp/enzimos-repo-first.sh \$R/tmp/repo-first.sh && rm -f /data/local/tmp/enzimos-repo-first.sh
in_chroot sh /tmp/repo-first.sh /etc/pacman.conf && rm -f \$R/tmp/repo-first.sh
in_chroot pacman -Sy --noconfirm --noprogressbar >/dev/null 2>&1 || { say "✗ Couldn't read the repository"; exit 1; }
say "✓ enzimOS Mobile's package repository (\$(in_chroot pacman -Slq $MOBILE_REPO | wc -l) packages)"
EOF
}

# enzimOS's packages from the repository (the first time over files installed from a computer: taken over)
pac_enzui() {  # <package…>
  run_root <<EOF
$CHROOT_PRE
# (--ask=4: yes to replacing a conflicting package, Arch's bubblewrap by enzimos-mobile-flatpak's)
in_chroot pacman -Sy --needed --noconfirm --ask=4 --noprogressbar ${ADOPT[*]@Q} $* || { sleep 15; in_chroot pacman -Syy --needed --noconfirm --ask=4 --noprogressbar ${ADOPT[*]@Q} $*; }
EOF
}

# --- 5. GPU driver -----------------------------------------------------------------------------
# The Vulkan drivers: what this phone's GPU family can use, then a real test of each
# (installer/gpu/select-driver.sh); re-runnable. Drivers built here (tools/turnip, tools/gpu-probe)
# come from build/gpu, a bundle's from payload/gpu; Arch-packaged ones are downloaded on the phone.
GPUDIR=$ROOT/build/gpu
[ $BUNDLE = 1 ] && GPUDIR=$PAYLOAD/gpu
[ $SOURCE = repo ] && GPUDIR=/nonexistent
step_gpu() {
  title 5 "Graphics driver" "Tries each Vulkan driver that can work on this GPU and keeps the first that passes a real test."
  find_su || die "No root: run the root step first ($0 root)."
  [ $DRY = 1 ] && { echo "--- would install the drivers ($SOURCE) and run installer/gpu/select-driver.sh on the phone"; return 0; }
  # from the repository: the drivers and the GPU test come unpacked in enzimos-mobile-gpu
  if [ $SOURCE = repo ]; then
    q pac_enzui enzimos-mobile-gpu || failed "Installing the GPU drivers failed"
    ok "GPU drivers (enzimos-mobile-gpu)"
  fi
  "${ADB[@]}" shell "rm -rf /data/local/tmp/enzimos-gpu; mkdir -p /data/local/tmp/enzimos-gpu/drivers" >/dev/null
  "${ADB[@]}" push "$ROOT/installer/gpu/." /data/local/tmp/enzimos-gpu/ >/dev/null 2>&1
  if [ -d "$GPUDIR" ]; then
    for f in "$GPUDIR"/*-aarch64.tar.zst "$GPUDIR"/enzimos-vkprobe "$GPUDIR"/venus-server.tar.zst "$GPUDIR"/venus-client.tar.zst; do
      [ -f "$f" ] && "${ADB[@]}" push "$f" /data/local/tmp/enzimos-gpu/drivers/ >/dev/null 2>&1
    done
  fi
  [ $SOURCE = repo ] || [ -f "$GPUDIR/enzimos-vkprobe" ] || warn "No GPU test program (tools/gpu-probe/build.sh): drivers are only checked for a listed GPU"
  # (the chroot's mounts first: the drivers need /dev/kgsl-3d0 or /dev/dri inside it)
  { echo "$CHROOT_PRE"; echo "ENZ_GPU_SKIP='${ENZ_GPU_SKIP:-}'"; cat <<'EOF'; } | run_root || failed "Setting up the GPU driver failed"
G=/data/local/tmp/enzimos-gpu
mkdir -p $R/usr/local/lib/enzimos-mobile $R/var/tmp/enzimos-gpu
[ -f $G/drivers/enzimos-vkprobe ] && { cp $G/drivers/enzimos-vkprobe $R/usr/local/lib/enzimos-mobile/; chmod 755 $R/usr/local/lib/enzimos-mobile/enzimos-vkprobe; }
# the Venus server (every phone: Linux apps reach the phone's own Vulkan driver through it)
if [ -f $G/drivers/venus-server.tar.zst ]; then
  [ -f $R/opt/venus-server/venus-server.sh ] && { R=$R sh $R/opt/venus-server/venus-server.sh stop >/dev/null 2>&1 || true; }
  cp $G/drivers/venus-server.tar.zst $R/var/tmp/enzimos-gpu/ && rm -rf $R/opt/venus-server
  in_chroot tar --zstd --no-same-owner -xf /var/tmp/enzimos-gpu/venus-server.tar.zst -C / && echo "installed venus-server ($(cat $R/opt/venus-server/VERSION 2>/dev/null))"
  # (its start script from this installer, not the copy in the prebuilt build)
  [ -f $G/venus-server.sh ] && cp -f $G/venus-server.sh $R/opt/venus-server/venus-server.sh && chmod 755 $R/opt/venus-server/venus-server.sh
  # its client: our Mesa Venus driver build (opt/venus), else Arch's vulkan-virtio (packages.txt; here
  # too for installs from before it was there)
  if [ -f $G/drivers/venus-client.tar.zst ]; then
    cp $G/drivers/venus-client.tar.zst $R/var/tmp/enzimos-gpu/ && rm -rf $R/opt/venus
    in_chroot tar --zstd --no-same-owner -xf /var/tmp/enzimos-gpu/venus-client.tar.zst -C / && echo "installed venus client ($(cat $R/opt/venus/VERSION 2>/dev/null))"
  fi
  in_chroot pacman -Q vulkan-virtio >/dev/null 2>&1 || in_chroot pacman -S --needed --noconfirm --noprogressbar vulkan-virtio >/dev/null 2>&1 || true
fi
# the driver builds for this GPU: the Turnip builds on an Adreno (/dev/kgsl-3d0), MaliSX2 on a Mali
# (/dev/mali0, Arm's kbase driver)
if [ -e /dev/kgsl-3d0 ] || [ -e /dev/mali0 ]; then
  n=0
  for f in $G/drivers/*-aarch64.tar.zst; do
    [ -f "$f" ] || continue
    d=$(basename $f -aarch64.tar.zst)
    case $d in
      malisx2) [ -e /dev/mali0 ] || continue;;
      *) [ -e /dev/kgsl-3d0 ] || continue;;
    esac
    cp $f $R/var/tmp/enzimos-gpu/ && rm -rf $R/opt/$d
    in_chroot tar --zstd --no-same-owner -xf /var/tmp/enzimos-gpu/$(basename $f) -C / && n=$((n + 1)) && echo "installed $d ($(cat $R/opt/$d/VERSION 2>/dev/null))"
  done
  [ $n = 0 ] || say "· Added $n more drivers to try"
fi
# Mesa's Mali (PanVK) and PowerVR drivers, from Arch Linux ARM, on those GPUs only: unpacked beside
# the system Mesa like Turnip (/opt/<name>, its manifest pointing there)
arch_driver() {  # <package> <dir> <manifest>
  in_chroot pacman -Sw --noconfirm --noprogressbar $1 || { say "! Couldn't download $1"; return 0; }
  pkg=$(ls -t $R/var/cache/pacman/pkg/$1-*.pkg.tar.* 2>/dev/null | grep -v '\.sig$' | head -1)
  rm -rf $R/opt/$2 && mkdir -p $R/opt/$2
  in_chroot bsdtar -xf ${pkg#$R} -C /opt/$2 && rm -f $R/var/cache/pacman/pkg/$1-*
  J=$R/opt/$2/usr/share/vulkan/icd.d
  # (one manifest name, $3, whatever this Mesa calls it: see Turnip in `packages`)
  for j in $J/*.json; do [ "$j" = $J/$3 ] || mv -f "$j" $J/$3; done
  sed -i "s#\"library_path\": \"[^\"]*/\([^/\"]*\)\"#\"library_path\": \"/opt/$2/usr/lib/\1\"#" $J/$3
  say "· Added Mesa's $2 driver to try"
}
gles=$(dumpsys SurfaceFlinger 2>/dev/null | grep "GLES:")
if [ -e /dev/mali0 ] || echo "$gles" | grep -i mali >/dev/null; then
  arch_driver vulkan-panfrost panvk panfrost_icd.aarch64.json
fi
if [ -e /dev/pvrsrvkm ] || echo "$gles" | grep -i powervr >/dev/null; then
  arch_driver vulkan-powervr powervr powervr_mesa_icd.aarch64.json
fi
rm -rf $R/var/tmp/enzimos-gpu
ENZ_GPU_SKIP="$ENZ_GPU_SKIP" R=$R sh $G/select-driver.sh || true
rm -rf $G
EOF
}

# the closing word on the GPU: software rendering or no driver at all is said loudly
gpu_warning() {
  local st; st=$("${ADB[@]}" shell "$SU -c 'cat $R/opt/enzimos-mobile/gpu.status 2>/dev/null'" | tr -d '\r')
  case $st in
    gpu) ;;
    software)
      echo
      warn "No GPU driver passed the test on this phone: enzimOS runs with software rendering."
      more "Everything works, but animations are slow and the battery drains faster."
      more "What each driver said: $R/opt/enzimos-mobile/gpu-probe.log on the phone (please include it in a report).";;
    *)
      echo
      warn "No Vulkan driver works on this phone, not even software rendering: enzimOS can't start."
      more "What each driver said: $R/opt/enzimos-mobile/gpu-probe.log on the phone (please report it).";;
  esac
}

# --- 6. the enzimOS app + Magisk module ----------------------------------------------------------
step_module() {
  title 6 "enzimOS app" "The Android app (display, phone and SMS) and its Magisk module (boot service, permissions)."
  find_su || die "No root: run the root step first ($0 root)."
  if [ $SOURCE = repo ]; then module_from_repo; return; fi
  [ -f "$APK" ] || die "No enzimOS app found ($APK). From a checkout: build it first (tools/dev/build_app.sh)."
  if [ $BUNDLE = 0 ]; then
    mkdir -p "$HOST_DIR/magisk_module/system/priv-app/CompositorApp" "$ROOT/build"
    cp "$APK" "$HOST_DIR/magisk_module/system/priv-app/CompositorApp/CompositorApp.apk"
    (cd "$HOST_DIR/magisk_module" && rm -f "$ZIP" && zip -qr9 "$ZIP" module.prop customize.sh system.prop post-fs-data.sh service.sh uninstall.sh sepolicy.rule link-storage.sh unlink-storage.sh package-move.sh system/)
  fi
  # never ship a device's dev-only files
  if unzip -l "$ZIP" | grep -E 'wifi-adb|service\.d/' >/dev/null; then die "The module zip contains dev-only files ($ZIP)."; fi
  [ $DRY = 1 ] && { echo "--- would install $APK and $ZIP"; return 0; }
  "${ADB[@]}" push "$ZIP" /data/local/tmp/enzimos-mobile.zip >/dev/null 2>&1
  stage_package_move
  q "${ADB[@]}" install -r "$APK" || failed "Installing the enzimOS app failed"
  ok "enzimOS app installed"
  # (the module from before the enzimos names takes the new ID first: the install updates it)
  "${ADB[@]}" shell "$SU -c 'if [ -d /data/adb/modules/enzui-mobile-os ] && [ ! -e /data/adb/modules/enzimos-mobile ]; then mv /data/adb/modules/enzui-mobile-os /data/adb/modules/enzimos-mobile; fi'" >/dev/null 2>&1
  q "${ADB[@]}" shell "$SU -c '$MAGISK --install-module /data/local/tmp/enzimos-mobile.zip && rm -f /data/local/tmp/enzimos-mobile.zip'" \
    || failed "Installing the Magisk module failed"
  ok "Magisk module installed (active after the restart)"
  module_after
}

# an enzimOS app installed under its old package name: its settings set aside before the restart
# (the module zip at /data/local/tmp/enzimos-mobile.zip brings the script; its boot script moves them)
stage_package_move() {
  "${ADB[@]}" shell "$SU -c 'unzip -p /data/local/tmp/enzimos-mobile.zip package-move.sh > /data/local/tmp/enzimos-package-move.sh && sh /data/local/tmp/enzimos-package-move.sh stage; rm -f /data/local/tmp/enzimos-package-move.sh'" >/dev/null 2>&1 || true
}

# the app and module from the repository's enzimos-mobile-android (as enzimos-update applies them later)
module_from_repo() {
  [ $DRY = 1 ] && { echo "--- would install enzimos-mobile-android and apply its app and module"; return 0; }
  q pac_enzui enzimos-mobile-android || failed "Downloading the enzimOS app failed"
  local A=$R/opt/enzimos-mobile/android
  q "${ADB[@]}" shell "$SU -c 'cp -f $A/CompositorApp.apk /data/local/tmp/enzimos-app.apk && cp -f $A/enzimos-mobile.zip /data/local/tmp/enzimos-mobile.zip && chmod 644 /data/local/tmp/enzimos-app.apk /data/local/tmp/enzimos-mobile.zip'" \
    || failed "Preparing the enzimOS app failed"
  stage_package_move
  q "${ADB[@]}" shell "$SU -c 'pm install -r /data/local/tmp/enzimos-app.apk; s=\$?; rm -f /data/local/tmp/enzimos-app.apk; exit \$s'" || failed "Installing the enzimOS app failed"
  ok "enzimOS app installed ($("${ADB[@]}" shell "$SU -c 'cat $A/VERSION'" | tr -d '\r'))"
  # (the module from before the enzimos names takes the new ID first: the install updates it)
  "${ADB[@]}" shell "$SU -c 'if [ -d /data/adb/modules/enzui-mobile-os ] && [ ! -e /data/adb/modules/enzimos-mobile ]; then mv /data/adb/modules/enzui-mobile-os /data/adb/modules/enzimos-mobile; fi'" >/dev/null 2>&1
  q "${ADB[@]}" shell "$SU -c '$MAGISK --install-module /data/local/tmp/enzimos-mobile.zip; s=\$?; rm -f /data/local/tmp/enzimos-mobile.zip; exit \$s'" \
    || failed "Installing the Magisk module failed"
  ok "Magisk module installed (active after the restart)"
  # (applied: enzimos-update has nothing to do for it)
  q "${ADB[@]}" shell "$SU -c 'mkdir -p $R/var/lib/enzimos-update && cp $A/VERSION $R/var/lib/enzimos-update/android-applied'"
  module_after
}

module_after() {
  # root for the app (it starts the Linux side): granted here, else Magisk asks on the first start, and
  # unanswered (nobody at the phone during the install's restart) that becomes a stored "deny": a blank
  # screen with nothing started
  local uid; uid=$("${ADB[@]}" shell "pm list packages -U dev.enzim.mobile" | tr -d '\r' | sed -n 's/.*uid:\([0-9]*\).*/\1/p' | head -1)
  [ -n "$uid" ] || failed "The enzimOS app isn't installed (Android lists no such app)"
  q "${ADB[@]}" shell "$SU -c '$MAGISK --sqlite \"REPLACE INTO policies (uid,policy,until,logging,notification) VALUES($uid,2,0,1,0)\"'" \
    || failed "Couldn't give the enzimOS app root in Magisk"
  ok "Root allowed for the enzimOS app"
  # Android's own system updates off until one has been tested with enzimOS (it replaces the boot
  # image, and Magisk's root with it). The boot service does the same once per phone, so a phone
  # set up another way gets it too; trying is all: a ROM without LineageOS's updater is left alone
  if "${ADB[@]}" shell "pm list packages -e org.lineageos.updater" 2>/dev/null | tr -d '\r' | grep -qx 'package:org.lineageos.updater'; then
    if q "${ADB[@]}" shell "$SU -c 'pm disable-user --user 0 org.lineageos.updater && touch /data/adb/enzimos-android-updates-off'"; then
      ok "Android's system updates turned off (not tested with enzimOS yet; back on: pm enable org.lineageos.updater)"
    else
      warn "Couldn't turn Android's system updates off: don't install one until it has been tested with enzimOS"
    fi
  fi
}

# --- 7. the shell and apps ---------------------------------------------------------------------
step_system() {
  title 7 "enzimOS shell and apps" "The shell, the phone service and the enzim apps, into the Linux system."
  find_su || die "No root: run the root step first ($0 root)."
  # (first: a shell that starts during the deploy would write its built-in defaults)
  seed_defaults
  case $SOURCE in
    repo) enzui_from_repo;;
    bundle) enzui_from_bundle;;
    *) enzui_from_checkout;;
  esac
  flatpak_apps
}

# The enzim apps that ship as Flatpaks (installer/flatpak/apps.tsv): from enzimOS Mobile's Flatpak
# remote, each in place of the copy installed above (enzimos-flatpak-apps: the repository's
# enzimos-mobile-flatpak has it; a bundle or a checkout brings it here). Needs the network the first
# time (with Flatpak's runtime); without it the apps stay as installed and the next system update
# moves them.
flatpak_apps() {
  [ $DRY = 1 ] && { echo "--- would install the enzim apps' Flatpaks"; return 0; }
  if [ $SOURCE != repo ]; then
    local list; list=$(mktemp)
    awk -F'\t' 'NR == FNR {if ($1 !~ /^#/) bin[$1] = $2; next} $1 !~ /^#/ && NF >= 2 {print $1 "\t" $2 "\t" $3 "\t" bin[$1]}' \
      "$ROOT/installer/apps.tsv" "$ROOT/installer/flatpak/apps.tsv" > "$list"
    "${ADB[@]}" push "$ROOT/installer/flatpak/enzimos-flatpak-apps" /data/local/tmp/enzimos-flatpak-apps >/dev/null 2>&1
    "${ADB[@]}" push "$list" /data/local/tmp/enzimos-flatpak-apps.tsv >/dev/null 2>&1
    "${ADB[@]}" push "$ROOT/installer/flatpak/enzim-mobile.flatpakrepo" /data/local/tmp/enzim-mobile.flatpakrepo >/dev/null 2>&1
    rm -f "$list"
    q run_root <<'EOF'
install -Dm755 /data/local/tmp/enzimos-flatpak-apps $R/usr/local/bin/enzimos-flatpak-apps
install -Dm644 /data/local/tmp/enzimos-flatpak-apps.tsv $R/usr/local/share/enzimos-mobile/flatpak-apps.tsv
[ -f $R/usr/local/share/enzimos-mobile/enzim-mobile.flatpakrepo ] || install -Dm644 /data/local/tmp/enzim-mobile.flatpakrepo $R/usr/local/share/enzimos-mobile/enzim-mobile.flatpakrepo
rm -f /data/local/tmp/enzimos-flatpak-apps /data/local/tmp/enzimos-flatpak-apps.tsv /data/local/tmp/enzim-mobile.flatpakrepo
EOF
  fi
  info "Installing the enzim apps from enzimOS Mobile's Flatpak remote (the first time with Flatpak's runtime: a few minutes)"
  run_root <<EOF || warn "The enzim apps' Flatpaks weren't installed: the apps stay as installed, a system update moves them"
$CHROOT_PRE
[ -x \$R/usr/local/bin/enzimos-flatpak-apps ] || { say "! No enzimos-flatpak-apps: the apps stay as installed"; exit 0; }
n=\$(in_chroot /usr/local/bin/enzimos-flatpak-apps 2>/dev/null | wc -l)
left=\$(in_chroot /usr/local/bin/enzimos-flatpak-apps pending | tr '\n' ' ')
if [ -z "\$left" ]; then say "✓ enzim apps as Flatpaks (\$n installed now)"; else say "! Not moved to Flatpak yet: \$left(a system update tries again)"; fi
EOF
}

# everything (enzimos-mobile-system and what it needs) from the repository
enzui_from_repo() {
  [ $DRY = 1 ] && { echo "--- would install enzimos-mobile-system from the $MOBILE_REPO repository"; return 0; }
  info "Downloading enzimOS's packages"
  q pac_enzui enzimos-mobile-system || failed "Installing enzimOS's packages failed"
  q run_root <<'EOF'
rm -f $R/var/cache/pacman/pkg/*
chmod 755 $R
EOF
  # (Android's environment would reach pacman: its TMPDIR makes gpg fail)
  local n; n=$("${ADB[@]}" shell "$SU -c 'chroot $R /usr/bin/env -i PATH=/usr/bin /usr/bin/pacman -Qqg enzimos-mobile-apps 2>/dev/null | wc -l'" | tr -d '\r')
  ok "Shell, phone service and $n enzim apps ($MOBILE_REPO)"
}

# the look a new install starts with (installer/defaults): only where there's no file yet
seed_defaults() {
  [ $DRY = 1 ] && { echo "--- would copy installer/defaults into /root/.config where missing"; return 0; }
  "${ADB[@]}" shell "rm -rf /data/local/tmp/enzimos-defaults; mkdir -p /data/local/tmp/enzimos-defaults" >/dev/null
  "${ADB[@]}" push "$ROOT/installer/defaults/." /data/local/tmp/enzimos-defaults/ >/dev/null 2>&1
  run_root <<'EOF' || failed "Setting up the default look failed"
S=/data/local/tmp/enzimos-defaults; C=$R/root/.config
set_ok=0; kept=0
for m in theme.toml:enzui/theme.toml theme-desktop.toml:enzui/theme-desktop.toml settings.json:enzimos-mobile/settings.json; do
  src=${m%%:*}; dst=$C/${m#*:}
  if [ -f "$dst" ]; then kept=$((kept + 1)); continue; fi
  mkdir -p $(dirname $dst) && cp $S/$src $dst && chmod 644 $dst && set_ok=$((set_ok + 1))
done
rm -rf $S
if [ $kept = 0 ]; then say "✓ Default look and home screen set"; else say "✓ Your existing look and settings kept"; fi
EOF
}

enzui_from_checkout() {
  local shell=$SCRATCH/enzui-aarch64-target/aarch64-unknown-linux-gnu/release/enzimos-mobile
  local phoned=$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzimos-phoned
  [ -f "$shell" ] || die "The shell isn't built (tools/dev/build_shell.sh)."
  [ -f "$phoned" ] || die "The phone service isn't built (tools/dev/build_services.sh)."
  [ $DRY = 1 ] && { echo "--- would deploy enzimos-mobile, enzimos-phoned and the built enzim apps"; return 0; }
  q bash "$ROOT/tools/dev/deploy_services.sh" || failed "Installing the phone service failed"
  ok "Phone service"
  q bash "$ROOT/tools/dev/deploy_shell.sh" || failed "Installing the shell failed"
  ok "Shell"
  # GStreamer's hardware video decoder (the browser, Videos); without the phone's video driver it
  # stays inert and the software decoders play as before
  if q bash "$ROOT/tools/dev/install_media.sh"; then ok "Hardware video decoding"; else warn "Hardware video decoding not installed: video plays in software"; fi
  # the browser needs the cross-built WPE WebKit runtime first (tools/wpe-cross, install_wpe.sh)
  if [ -f "$ROOT/build/wpe/wpe-aarch64.tar.zst" ]; then
    if q bash "$ROOT/tools/dev/install_wpe.sh"; then ok "Web engine (for the browser)"; else warn "Web engine not installed: the browser is left out"; fi
  fi
  local n=0 skipped=""
  for app in task-manager text files mail messages video music photos store calculator calendar reader terminal remote browser; do
    if q bash "$ROOT/tools/dev/deploy_enzim_app.sh" "$app"; then n=$((n + 1)); else skipped="$skipped $app"; fi
  done
  ok "$n enzim apps"
  [ -z "$skipped" ] || info "Not built here, so left out:$skipped"
}

# the bundle's chroot files (payload/rootfs.tar.zst), then what the browser needs at runtime
enzui_from_bundle() {
  [ $DRY = 1 ] && { echo "--- would unpack $PAYLOAD/rootfs.tar.zst into $R"; return 0; }
  info "Copying $(du -h "$PAYLOAD/rootfs.tar.zst" | cut -f1) to the phone"
  q "${ADB[@]}" push "$PAYLOAD/rootfs.tar.zst" /data/local/tmp/enzimos-rootfs.tar.zst || failed "Copying to the phone failed"
  run_root <<'EOF' || failed "Installing the shell and apps failed"
say "· Unpacking"
# (running apps keep their old binaries until they restart; never written over in place)
for p in enzimos-mobile enzimos-phoned enzim-browser; do pkill -x $p 2>/dev/null || true; done
mkdir -p $R/root/.cache && mv -f /data/local/tmp/enzimos-rootfs.tar.zst $R/root/.cache/enzimos-rootfs.tar.zst
# Android's toybox tar can't read it: the chroot's tar unpacks (with the chroot's PATH: Android's
# has no zstd for tar to run)
# (--no-overwrite-dir: the bundle's directories never change the modes of the chroot's own, and its /
# stays readable to the Android app: the compositor reads the keyboard maps there)
chroot $R /usr/bin/env -i PATH=/usr/bin tar --zstd --no-overwrite-dir -xf /root/.cache/enzimos-rootfs.tar.zst -C / && rm -f $R/root/.cache/enzimos-rootfs.tar.zst
chmod 755 $R
# (a phone from before the enzimos names: its users, folders and state move to them first)
[ -x $R/usr/local/lib/enzimos-mobile/rename-from-enzui.sh ] && chroot $R /usr/local/lib/enzimos-mobile/rename-from-enzui.sh
# the browser's engine in /usr/local/lib; its unsandboxed-engine setup (no user / PID namespaces on
# Android kernels): the container marker and the unprivileged `enzimweb` user (uid 5901, outside
# Android's ranges) it runs as (its keyring: oo7 on its bus, enzim-browser-launch)
[ -f $R/etc/ld.so.conf.d/usr-local.conf ] || echo /usr/local/lib > $R/etc/ld.so.conf.d/usr-local.conf
chroot $R /usr/bin/ldconfig
# (the bundle's desktop entries take their link and file types: xdg-open reads the cache)
chroot $R /usr/bin/update-desktop-database -q /usr/share/applications 2>/dev/null || true
# (the enzim icon theme made the default: GSettings reads the compiled schemas)
chroot $R /usr/bin/glib-compile-schemas /usr/share/glib-2.0/schemas 2>/dev/null || true
if [ -x $R/usr/local/bin/enzim-browser ]; then
  [ -f $R/run/.containerenv ] || { mkdir -p $R/run; echo 'engine="enzimos-mobile-chroot"' > $R/run/.containerenv; chmod 644 $R/run/.containerenv; }
  grep -q ^enzimweb: $R/etc/passwd || chroot $R /usr/bin/useradd -u 5901 -U -m -s /usr/bin/nologin enzimweb
fi
# the ordinary user the enzim apps run as (enzimos-app-launch, their .desktop Exec; docs/SECURITY.md):
# uid 5900 (below Android's app range, so netd lets it use the network as it does enzimweb), in
# Android's readproc (all of /proc), inet and media_rw (the folder behind shared storage) groups.
# Its shared folders are linked at boot (magisk_module/link-storage.sh)
for g in readproc:3009 inet:3003 media_rw:1023; do
  chroot $R /usr/bin/getent group ${g#*:} >/dev/null || chroot $R /usr/bin/groupadd -g ${g#*:} ${g%:*}
done
grep -q ^enzimos: $R/etc/passwd || chroot $R /usr/bin/useradd -u 5900 -U -m -s /usr/bin/bash -G readproc,inet,media_rw enzimos
say "✓ Shell, phone service and $(ls $R/usr/share/applications/ | grep -cE '^dev[.]enzim[.]') enzim apps"
EOF
}

# --- 8. restart / 9. final check ---------------------------------------------------------------
step_restart() {
  title 8 "Restart" "The phone restarts into enzimOS (about a minute)."
  [ $DRY = 1 ] && return 0
  # (adb can report an error when the phone drops off USB before it answers: the restart goes ahead)
  "${ADB[@]}" reboot >> "$LOG" 2>&1 || true
  wait_boot
  ok "Phone restarted"
  # enzimOS starts a little after Android (the first time, it sets itself up first)
  info "Waiting for enzimOS to start"
  local i=0
  until "${ADB[@]}" shell "pidof enzimos-mobile" >/dev/null 2>&1; do
    i=$((i + 1)); [ $i -gt 60 ] && { warn "enzimOS hasn't started after 2 minutes"; return 0; }; sleep 2
  done
  sleep 3
  ok "enzimOS started"
}

step_verify() {
  title 9 "Final check" "Checks the install. Changes nothing."
  ensure_root || die "No root: run the root step first ($0 root)."
  local req; req=$(sed '/^# optional:/q' "$ROOT/installer/packages.txt" | grep -v '^\s*#' | grep -v '^\s*$' | tr '\n' ' ')
  DRY=0 run_root <<EOF || failed "The final check couldn't run"
good() { say "✓ \$*"; }
bad_() { say "✗ \$*"; bad=1; }
bad=0
[ -d /data/adb/modules/enzimos-mobile ] && good "Magisk module" || bad_ "Magisk module missing (run: install.sh module)"
pm path dev.enzim.mobile >/dev/null 2>&1 && good "enzimOS app" || bad_ "enzimOS app missing (run: install.sh module)"
u=\$(pm list packages -U dev.enzim.mobile | sed -n 's/.*uid:\([0-9]*\).*/\1/p' | head -1)
[ "\$($MAGISK --sqlite "SELECT policy FROM policies WHERE uid=\$u" 2>/dev/null)" = policy=2 ] && good "Root for the enzimOS app" || bad_ "Magisk doesn't allow the enzimOS app root (run: install.sh module)"
cmd package resolve-activity --brief -c android.intent.category.HOME -a android.intent.action.MAIN 2>/dev/null | grep -q dev.enzim.mobile && good "enzimOS is the home screen" || bad_ "enzimOS isn't the home screen yet (restart the phone)"
cmd role get-role-holders android.app.role.DIALER 2>/dev/null | grep -q dev.enzim.mobile && good "enzimOS handles calls" || bad_ "Calls still use Android's phone app (restart the phone)"
cmd role get-role-holders android.app.role.SMS 2>/dev/null | grep -q dev.enzim.mobile && good "enzimOS handles texts" || bad_ "Texts still go to another SMS app (restart the phone)"
missing=""
for p in $req; do chroot \$R /usr/bin/pacman -Qq \$p >/dev/null 2>&1 || missing="\$missing \$p"; done
[ -d \$R/usr ] && [ -z "\$missing" ] && good "Linux system and packages" || bad_ "Linux packages missing:\$missing (run: install.sh packages)"
if [ -f \$R/opt/enzimos-mobile/gpu.env ]; then
  st=\$(cat \$R/opt/enzimos-mobile/gpu.status 2>/dev/null)
  d=\$(sed -n 's/^ENZ_GPU_DRIVER=//p' \$R/opt/enzimos-mobile/gpu.env)
  [ "\$st" = gpu ] && good "Graphics driver: \$d" || say "! Graphics: \$d (software rendering)"
else
  bad_ "No graphics driver picked (run: install.sh gpu)"
fi
if grep -q '^\[$MOBILE_REPO\]' \$R/etc/pacman.conf && chroot \$R /usr/bin/pacman -Q enzimos-mobile-system >/dev/null 2>&1; then
  good "enzimOS from the $MOBILE_REPO repository (updates: Settings → System update)"
else
  say "! enzimOS isn't from the $MOBILE_REPO repository: Settings can't update it (run: install.sh repo, then system)"
fi
ok_bins=1; for b in enzimos-mobile enzimos-phoned enzimos-confine; do [ -x \$R/usr/local/bin/\$b ] || ok_bins=0; done
[ -f \$R/usr/share/dbus-1/services/dev.enzim.Phone1.service ] || ok_bins=0
apps=\$(ls \$R/usr/share/applications/ | grep -cE '^dev[.]enzim[.]')
[ \$ok_bins = 1 ] && [ "\$apps" -gt 0 ] && good "Shell, phone service and \$apps enzim apps" || bad_ "Shell, decoder launcher or apps missing (run: install.sh system)"
# the apps run as the ordinary user (enzimos-app-launch; without it or the user they run as root)
if [ -x \$R/usr/local/bin/enzimos-app-launch ] && grep -q '^enzimos:' \$R/etc/passwd; then
  [ -e \$R/etc/enzimos/apps-as-root ] && say "! The apps run as root (/etc/enzimos/apps-as-root is set)" || good "The apps run as the ordinary user enzimos"
else
  bad_ "The apps' user or launcher is missing (run: install.sh system)"
fi
# Android's own system updates (they replace the boot image and Magisk's root with it)
if pm list packages -e 2>/dev/null | grep -qx 'package:org.lineageos.updater'; then
  say "! Android's system updater (LineageOS) is on: an update hasn't been tested with enzimOS"
fi
# saved passwords: oo7, encrypted (gnome-keyring's plain-text keyring is gone)
if chroot \$R /usr/bin/pacman -Qq gnome-keyring >/dev/null 2>&1; then
  bad_ "gnome-keyring is still installed: saved passwords would be kept unencrypted (run: install.sh packages)"
elif [ -x \$R/usr/local/bin/enzimos-secrets ]; then
  good "Saved passwords are encrypted (oo7, unlocked by the phone's PIN)"
else
  bad_ "The keyring helper is missing (run: install.sh system)"
fi
# every enzim program's libraries (an app with one missing doesn't start, and says nothing)
miss=""
for f in \$R/usr/local/bin/* \$R/usr/local/lib/*.so*; do
  [ -f "\$f" ] && head -c 4 "\$f" 2>/dev/null | grep -q ELF || continue
  m=\$(chroot \$R /usr/bin/env -i PATH=/usr/bin LD_LIBRARY_PATH=/usr/local/lib ldd "\${f#\$R}" 2>/dev/null | sed -n 's/^[[:space:]]*\([^ ]*\) => not found.*/\1/p')
  [ -z "\$m" ] || miss="\$miss \$(basename \$f):\$(echo \$m | tr ' ' ',')"
done
[ -z "\$miss" ] && good "Every app has its libraries" || bad_ "Libraries missing for:\$miss (run: install.sh packages)"
# the chroot's / readable to the Android app (the compositor reads the keyboard maps in it)
[ "\$(stat -c %a \$R)" = 755 ] || bad_ "The Linux system's folder isn't readable to the enzimOS app (mode \$(stat -c %a \$R); run: chmod 755 \$R as root)"
pidof enzimos-mobile >/dev/null && good "enzimOS is running" || bad_ "enzimOS isn't running (restart the phone; if it stays black, see docs/INSTALL.md → Troubleshooting)"
[ "\$(getenforce)" = Enforcing ] || say "! SELinux isn't enforcing"
[ \$bad = 0 ] && echo "verify: complete" || echo "verify: incomplete"
EOF
}

# --- all ---------------------------------------------------------------------------------------
# every step in order; finished ones are remembered on the phone, so a second run continues
STATE=/data/local/tmp/enzimos-install.done
done_step() { "${ADB[@]}" shell "grep -qx $1 $STATE 2>/dev/null"; }
mark_step() { [ $DRY = 1 ] || "${ADB[@]}" shell "echo $1 >> $STATE"; }
NAMES=(x check root rootfs packages gpu module system restart verify)
# a finished step's result still there (quick checks on the phone)
still_done() {
  local t
  case $1 in
    root) find_su && { ! magisk_present || magisk_ready; }; return;;
    rootfs) t="test -d $R/usr";;
    packages) t="test -f $R/opt/turnip/usr/lib/libvulkan_freedreno.so";;
    gpu) t="test -f $R/opt/enzimos-mobile/gpu.env";;
    module) t="test -d /data/adb/modules/enzimos-mobile && ! test -f /data/adb/modules/enzimos-mobile/remove && pm path dev.enzim.mobile >/dev/null && ! pm list packages -d 2>/dev/null | grep -q compositorapp";;
    system) t="test -x $R/usr/local/bin/enzimos-mobile";;
    *) return 0;;
  esac
  find_su >/dev/null 2>&1 || return 1
  "${ADB[@]}" shell "$SU -c '$t'" >/dev/null 2>&1
}
TITLES=(x "Phone check" "Root (Magisk)" "Linux system" "Linux packages" "Graphics driver" "enzimOS app" "enzimOS shell and apps" "Restart" "Final check")
# the phone stays awake (while plugged in) during the install: asleep it can drop off USB and adb, and
# the install stops; the setting it had is put back at the end, also after an error
STAYON=""
restore_stayon() {
  [ -n "$STAYON" ] || return 0
  "${ADB[@]}" shell "settings put global stay_on_while_plugged_in $STAYON" >/dev/null 2>&1 || true
}
run_all() {
  echo "enzimOS Mobile installer. Log: $LOG"
  if [ $DRY = 0 ]; then
    STAYON=$("${ADB[@]}" shell settings get global stay_on_while_plugged_in 2>/dev/null | tr -d '\r')
    [ "$STAYON" = null ] && STAYON=0
    "${ADB[@]}" shell "svc power stayon true" >/dev/null 2>&1 || true
    trap restore_stayon EXIT
    # (a run after a restart: adb's root back first, so the check and the steps done before see it)
    magisk_present && { { find_su && magisk_ready; } || grant_shell_root; }
  fi
  step_check
  if [ ${#BLOCKERS[@]} -gt 0 ]; then
    echo
    echo "  ✗ Not ready to install. Nothing was changed on the phone." >&2
    for b in "${BLOCKERS[@]}"; do echo "    - $b" >&2; done
    exit 1
  fi
  local i st
  REDONE=0
  for i in 2 3 4 5 6 7; do
    st=${NAMES[$i]}
    # done before, and still in place (a "done" mark outlives what it marked: an install removed
    # by hand, a module taken off, a disabled app)
    if done_step $st && still_done $st; then printf '\n[%s/%s] %s: done before\n' $i $TOTAL "${TITLES[$i]}"; continue; fi
    # a Linux system already on the phone (an earlier install): kept, not replaced; an unfinished one
    # (an unpack that was interrupted: no completion mark, no packages) is unpacked again
    if [ $st = rootfs ] && "${ADB[@]}" shell "$SU -c 'test -f $R/.enzimos-rootfs-complete || test -x $R/usr/local/bin/enzimos-mobile || test -f $R/opt/turnip/usr/lib/libvulkan_freedreno.so'" 2>/dev/null; then
      printf '\n[%s/%s] %s: already on the phone, kept\n' $i $TOTAL "${TITLES[$i]}"; mark_step rootfs; continue
    fi
    "step_$st"
    mark_step $st
    REDONE=1
  done
  if done_step rebooted && [ "$REDONE" = 0 ]; then printf '\n[8/%s] Restart: done before\n' $TOTAL; else
    step_restart; mark_step rebooted
  fi
  step_verify
  gpu_warning
  echo
  if grep -q '^verify: complete' "$LOG"; then
    revoke_adb_root
    echo
    echo "enzimOS is installed. The phone shows its home screen now."
    more "Swipe up from the bottom for all apps, down from the top for quick settings."
    more "Set a PIN again: Settings → Security."
    more "Log of this install: $LOG"
  else
    echo "The install isn't complete: see the ✗ lines above, fix them, and run this again."
    more "Log: $LOG"
    exit 1
  fi
}

case $STEP in
  check)
    step_check
    if [ ${#BLOCKERS[@]} -gt 0 ]; then
      echo; echo "  Not ready to install yet:"; for b in "${BLOCKERS[@]}"; do echo "    - $b"; done
    else
      echo; echo "  Ready to install: $0 all"
    fi;;
  root) step_root;;
  rootfs) ensure_root; step_rootfs;;
  packages) ensure_root; step_packages;;
  gpu) ensure_root; step_gpu;;
  module) ensure_root; step_module;;
  system) ensure_root; step_system;;
  repo) ensure_root || die "No root: run the root step first ($0 root)."; add_mobile_repo;;
  verify) step_verify;;
  all) run_all;;
  *) usage; die "Unknown step: $STEP";;
esac
