#!/bin/sh
# /usr/local/bin/enzim-browser-launch (installed by deploy_enzim_app.sh browser): the browser's
# .desktop Exec. The phone kernel (4.19) has no user/PID namespaces, so WebKit cannot bubblewrap
# its web processes; the chroot marks itself a container (/run/.containerenv) and the browser
# runs as the unprivileged `enzimweb` user instead of root: no capabilities, no_new_privs, and its
# own private session bus (the shell's bus, with phoned and the shell services, is not reachable).
U=enzimweb
R=/tmp/$U-runtime
# A page's endless little animation (a pulsing dot, a spinner) drew 60 full frames a second, each
# copied whole into the compositor's shared memory: ~65 % of a core. Nobody touching it, the
# browser draws at most 30 a second (touch / keys lift the cap at once; iced `idle_cap`).
export ICED_IDLE_FPS="${ICED_IDLE_FPS:-30}"
# WebKit paints pages on the GPU only where its GL shares buffers with the window (dma-bufs): where the
# shell's driver can't (MaliSX2), the installer names one that can (Venus, the phone's own driver:
# installer/gpu/select-driver.sh), and the browser takes it in place of the shell's (once its server
# is up: the Android app starts it with the shell)
if [ -n "${ENZ_GPU_SHARE_ENV:-}" ] && [ -f "$ENZ_GPU_SHARE_ENV" ] &&
   { ! grep -q "^ENZ_GPU_DRIVER=venus" "$ENZ_GPU_SHARE_ENV" || [ -S /tmp/.virgl_test ]; }; then
  unset ENZ_GPU_DRIVER VK_ICD_FILENAMES VK_ADD_IMPLICIT_LAYER_PATH WGPU_ALLOW_UNDERLYING_NONCOMPLIANT_ADAPTER VN_DEBUG
  while IFS= read -r line; do
    case $line in [A-Z]*=*) export "$line";; esac
  done < "$ENZ_GPU_SHARE_ENV"
fi
# A GPU compositing failure the browser remembered (graphics/*.software) holds for the driver it
# happened on: browsers whose key doesn't name the driver keep it after a switch, so it's cleared
# when the driver changes
G=/home/$U/.cache/enzim-browser/graphics
if [ -d "$G" ] && [ "$(cat "$G/driver" 2>/dev/null)" != "${ENZ_GPU_DRIVER:-} ${VK_ICD_FILENAMES:-}" ]; then
  rm -f "${G:?}"/*.software 2>/dev/null
  printf '%s\n' "${ENZ_GPU_DRIVER:-} ${VK_ICD_FILENAMES:-}" 2>/dev/null > "$G/driver"
fi
if [ "$(id -u)" = 0 ]; then
  mkdir -p "$R" && chown "$U:$U" "$R" && chmod 700 "$R"
  # hardware video decoding (GStreamer's msmvidcdec, mfcdec): the decoder nodes are Android's media
  # groups'; the browser's user gets those nodes alone (camera nodes stay closed), again each launch
  # (the ACL goes with a reboot). Qualcomm: /dev/video32; Google Tensor: the node named s5p-mfc-dec
  # (a node's ACL; where the device filesystem has none, as on Google Tensor phones, the user joins the node's
  # Android group instead: on Google Tensor that group owns the video codec nodes only)
  grant_node() {
    setfacl -m "u:$U:rw" "$1" 2>/dev/null && return
    g=$(stat -c %g "$1") && [ "$g" -ge 1000 ] || return
    name=$(getent group "$g" | cut -d: -f1)
    [ -n "$name" ] || { name=android_$g; groupadd -g "$g" "$name" 2>/dev/null; }
    id -nG "$U" | grep -qw "$name" || gpasswd -a "$U" "$name" >/dev/null 2>&1
  }
  [ -c /dev/video32 ] && grant_node /dev/video32
  for n in /sys/class/video4linux/video*; do
    [ "$(cat "$n/name" 2>/dev/null)" = s5p-mfc-dec ] && grant_node "/dev/${n##*/}"
  done
  # the user's enzUI theme (root's, under a 0750 /root), shown read-only so the browser follows it
  T=/home/$U/.config/enzui
  if [ -d /root/.config/enzui ] && ! mountpoint -q "$T"; then
    mkdir -p "$T" && mount --bind /root/.config/enzui "$T" && mount -o remount,bind,ro "$T"
  fi
  # (the mkdir -p above makes ~/.config as root: the browser, as enzimweb, then can't make its
  # settings and history folder there. The folder only; the theme inside stays root's, read-only)
  [ -d "/home/$U/.config" ] && chown "$U:$U" "/home/$U/.config"
  # sound: the shell's PulseAudio (anonymous clients allowed) has its socket in a root-only
  # /tmp/pulse; the socket itself is bound into the browser's runtime dir (again each launch: a
  # restarted PulseAudio makes a new socket)
  P=""
  if [ -S /tmp/pulse/native ]; then
    mkdir -p "$R/pulse" && chown "$U:$U" "$R/pulse" && touch "$R/pulse/native"
    umount "$R/pulse/native" 2>/dev/null
    mount --bind /tmp/pulse/native "$R/pulse/native" && P="PULSE_SERVER=unix:$R/pulse/native"
  fi
  # its bus admits root as well (the browser still cannot reach root's): the shell finds the page's
  # media player (WebKit's MPRIS) there for the lock screen / Control Center media card
  B=/usr/local/lib/enzim-browser/session-bus.conf
  if [ ! -f "$B" ]; then
    mkdir -p "${B%/*}"
    cat > "$B" <<'CONF'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <include>/usr/share/dbus-1/session.conf</include>
  <policy context="default">
    <allow user="enzimweb"/>
    <allow user="root"/>
  </policy>
</busconfig>
CONF
  fi
  # already running: join its bus, so this launch hands its address to that browser (its own
  # single-instance path) instead of finding it unreachable on a new bus and giving up
  RUN=$(pgrep -u "$U" -x enzim-browser | head -1)
  BUS=""
  [ -n "$RUN" ] && BUS=$(tr '\0' '\n' < /proc/$RUN/environ 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p')
  if [ -n "$BUS" ]; then
    exec setpriv --reuid="$U" --regid="$U" --init-groups --no-new-privs --inh-caps=-all --bounding-set=-all \
      env DBUS_SESSION_BUS_ADDRESS="$BUS" HOME=/home/$U USER=$U LOGNAME=$U XDG_RUNTIME_DIR="$R" $P \
      /usr/local/bin/enzim-browser "$@"
  fi
  # its password manager's Secret Service on that bus: oo7 as enzimweb, unlocked with the password
  # in Android's credential-encrypted storage (enzimos-secrets; read here, as root, and handed over
  # on fd 3). Android's user still locked: the browser starts without it
  K=""
  if [ -x /usr/local/bin/enzimos-secrets ] && F=$(/usr/local/bin/enzimos-secrets keyfile "$U") && exec 3<"$F"; then
    K="/usr/local/bin/enzimos-secrets serve --"
  fi
  # a video playing keeps the screen on: WebKit asks org.freedesktop.ScreenSaver on the browser's
  # bus, where this relay answers through the shell's link socket
  S=""
  [ -x /usr/local/bin/enzimos-screensaver-relay ] && S="/usr/local/bin/enzimos-screensaver-relay --"
  exec setpriv --reuid="$U" --regid="$U" --init-groups --no-new-privs --inh-caps=-all --bounding-set=-all \
    env -u DBUS_SESSION_BUS_ADDRESS HOME=/home/$U USER=$U LOGNAME=$U XDG_RUNTIME_DIR="$R" $P \
    dbus-run-session --config-file="$B" -- $S $K /usr/local/bin/enzim-browser "$@"
fi
exec dbus-run-session -- /usr/local/bin/enzim-browser "$@"
