# Shared env for the dev scripts (source it: `. tools/dev/env.sh`).
# The workspace (tools/workspace.sh) holds every repo side by side:
#   <workspace>/os/enzimos-mobile-installer   this repo
#   <workspace>/os/enzimos-mobile-shell       the phone shell and the phone services
#   <workspace>/os/enzimos-mobile-host        the Android app (compositor) and the Magisk module
#   <workspace>/os/enzimos-shell              the desktop shell (desktop mode)
#   <workspace>/os/enzim-smithay              Smithay (the compositor's toolkit)
#   <workspace>/enzui/{enzui,enzim-iced,enzim-webkit-rs}
#   <workspace>/apps/<app>                    the enzim apps
# Override with environment variables:
#   ENZ_DEVICE       adb serial or ip:port of the phone (default: adb's only device)
#   ENZ_WORKSPACE    the workspace folder
#   ENZ_LOCAL_FORKS  1 (default): builds use the workspace's enzUI / iced / WebKit adapter / Smithay
#                    checkouts; 0: the revisions the repos pin on GitHub
#   SCRATCH          cross toolchain + build caches folder (see tools/dev/setup_toolchain.sh)
#   ENZ_ANDROID_SIGNING  the Android app's release signing properties (storeFile, storePassword,
#                    keyAlias, keyPassword; kept outside the repositories). Without it the app is
#                    signed with the debug key, which phones running a release build won't take
export ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
export WS=${ENZ_WORKSPACE:-$(cd "$ROOT/../.." && pwd)}
export SHELL_DIR=${SHELL_DIR:-$WS/os/enzimos-mobile-shell}
export HOST_DIR=$WS/os/enzimos-mobile-host
export DESKTOP_SHELL_DIR=$WS/os/enzimos-shell
export APPS_DIR=$WS/apps
# an app's checkout (<workspace>/apps/<repository>): the app's name, but the browser's repository is enzim-browser
app_dir() { case $1 in browser) echo "$APPS_DIR/enzim-browser";; *) echo "$APPS_DIR/$1";; esac; }
export FORKS_DIR=$WS/enzui
export SMITHAY_DIR=$WS/os/enzim-smithay
export ENZ_LOCAL_FORKS=${ENZ_LOCAL_FORKS:-1}
export SCRATCH=${SCRATCH:-${XDG_CACHE_HOME:-$HOME/.cache}/enzui-mobile-build}
export DEV=${ENZ_DEVICE:-}
export SHOTS=$ROOT/build/shots
export ENZ_ANDROID_SIGNING=${ENZ_ANDROID_SIGNING:-${XDG_CONFIG_HOME:-$HOME/.config}/enzim/android-signing.properties}
case $DEV in *:*) adb connect $DEV >/dev/null 2>&1;; esac
A() { adb ${DEV:+-s $DEV} "$@"; }
SU() { A shell "/debug_ramdisk/su -c \"$*\""; }
export CARGO_BUILD_JOBS=${CARGO_BUILD_JOBS:-6}  # keep builds within the workstation's RAM
# FORK_PATCHES: cargo --config arguments that build against the workspace's checkouts of the forks
# instead of the revisions pinned on GitHub (ENZ_LOCAL_FORKS=1 and the checkouts present)
FORK_PATCHES=()
if [ "$ENZ_LOCAL_FORKS" = 1 ]; then
  for d in "$FORKS_DIR"/enzui/crates/*/; do
    [ -f "$d/Cargo.toml" ] && FORK_PATCHES+=(--config "patch.'https://github.com/enz1m/enzui.git'.$(basename "$d").path='$d'")
  done
  for m in iced:. iced_core:core iced_debug:debug iced_futures:futures iced_graphics:graphics iced_program:program \
           iced_renderer:renderer iced_runtime:runtime iced_tiny_skia:tiny_skia iced_wgpu:wgpu iced_widget:widget \
           iced_winit:winit iced_test:test softbuffer:vendor/softbuffer; do
    [ -f "$FORKS_DIR/enzim-iced/${m#*:}/Cargo.toml" ] && FORK_PATCHES+=(--config "patch.'https://github.com/enz1m/enzim-iced.git'.${m%%:*}.path='$FORKS_DIR/enzim-iced/${m#*:}'")
  done
  for d in "$FORKS_DIR"/enzim-webkit-rs/crates/*/; do
    [ -f "$d/Cargo.toml" ] && FORK_PATCHES+=(--config "patch.'https://github.com/enz1m/enzim-webkit-rs.git'.$(basename "$d").path='$d'")
  done
  [ -f "$SMITHAY_DIR/Cargo.toml" ] && FORK_PATCHES+=(--config "patch.'https://github.com/enz1m/enzim-smithay.git'.smithay.path='$SMITHAY_DIR'")
  [ -f "$SHELL_DIR/services/enzimos-phone/Cargo.toml" ] && FORK_PATCHES+=(--config "patch.'https://github.com/enz1m/enzimos-mobile-shell.git'.enzimos-phone.path='$SHELL_DIR/services/enzimos-phone'")
fi
