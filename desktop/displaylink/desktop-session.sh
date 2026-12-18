#!/system/bin/sh
# The desktop session of desktop mode, on the phone (run as root from Android): Hyprland nested in
# the phone compositor, with the enzimOS desktop shell when it is installed (/opt/enzimos-shell in
# the chroot). The compositor runs `auto` when a monitor appears and `stop` when it goes; by hand:
#   desktop-session.sh auto | start [hyprland args] | shell | run <app> | stop | status
# Installed as /data/local/tmp/chrootarch/opt/displaylink/desktop-session.sh by install.sh.
#
# The compositor is the enzimOS build (/opt/enzimos-hyprland: enzimos-hyprland with the shell's scene plugin,
# desktop/displaylink/build_desktop_compositor.sh) when installed, else Arch's Hyprland.
#
# Hyprland connects to the compositor's `wayland-nested` socket (linux-dmabuf v4, a full-screen
# window) and renders with Zink on Turnip; it runs as the chroot's user `alarm` (Hyprland refuses
# root). Its runtime dir is in the compositor's cache (hypr-run, socket wayland-1) so the
# compositor can connect back and forward the phone's open apps onto the desktop: the socket gets
# the app's SELinux categories (sepolicy.rule allows the connection).

C=/data/local/tmp/chrootarch
R=/data/user_de/0/dev.enzim.mobile/files/shared/hypr-run
SHELL_DIR=/opt/enzimos-shell
# the Vulkan driver the installer picked (installer/gpu/select-driver.sh; zink runs GL on it), else Turnip
GPU=$(grep -m1 "^VK_ICD_FILENAMES=" $C/opt/enzimos-mobile/gpu.env 2>/dev/null)
[ -n "$GPU" ] || GPU=VK_ICD_FILENAMES=/opt/turnip/usr/share/vulkan/icd.d/freedreno_icd.aarch64.json
# Venus (the phone's own driver) also needs its client setting and its server
if grep -q "^ENZ_GPU_DRIVER=venus$" $C/opt/enzimos-mobile/gpu.env 2>/dev/null; then
  GPU="$GPU VN_DEBUG=vtest"
  R=$C sh $C/opt/venus-server/venus-server.sh start >/dev/null 2>&1
fi
LOG=/data/local/tmp/desktop-session.log
AS_ALARM="setpriv --reuid=1000 --regid=1000 --init-groups"
# (the desktop shell knows the compositor by the name enzimos-hyprland in the build root below; a
# compositor installed before it took that name is /opt/enz-hyprland)
ENZ=/opt/enzimos-hyprland
if [ -x $C$ENZ/bin/enzimos-hyprland ]; then
    HYPR=$ENZ/bin/enzimos-hyprland; HYPR_NAME=enzimos-hyprland; HYPRCTL=$ENZ/bin/enzimos-hyprctl
    PLUGIN=$ENZ/lib/enzui-pointer-events.so
elif [ -x $C/opt/enz-hyprland/bin/enz-hyprland ]; then
    ENZ=/opt/enz-hyprland
    HYPR=$ENZ/bin/enz-hyprland; HYPR_NAME=enzimos-hyprland; HYPRCTL=$ENZ/bin/enz-hyprctl
    PLUGIN=$ENZ/lib/enzui-pointer-events.so
else
    HYPR=/usr/bin/Hyprland; HYPR_NAME=Hyprland; HYPRCTL=/usr/bin/hyprctl; PLUGIN=
fi

# The managed session, as the enzimOS platform launcher (scripts/start-shell-platform) makes it on a PC,
# where the desktop shell's notification server, clipboard history, Search and settings check for it: the
# session in its own cgroup (`<unit>/supervisor`; the launcher's delegated systemd unit, here a group of
# Android's cgroup v2 tree), a private runtime dir ($X, the session's XDG_RUNTIME_DIR, 0700) with the
# launcher's receipts in it (phone-session-receipts). The phone compositor reaches Hyprland's socket
# through a hard link in $R (its own uid can't enter $X).
# (short: Hyprland's event socket, $XC/hypr/<62-char signature>/.socket2.sock, has to fit a socket
# address's 108 bytes; with `xdg` it was 108 and Hyprland ran without it, so the desktop shell got no
# compositor events: its lock, window switcher and other bindings did nothing)
X=$R/x
XC=/androidcache/hypr-run/x
BUILD=$ENZ/phone-build
RECEIPTS="/system/bin/chroot $C /usr/bin/python3 /opt/displaylink/phone-session-receipts"
BUS_ADDRESS=unix:path=/androidcache/hypr-run/bus

# `nohup $IN_CHROOT VAR=… cmd`: a command in the chroot with a clean environment
IN_CHROOT="/system/bin/chroot $C /usr/bin/setsid /usr/bin/env -i PATH=/usr/local/bin:/usr/bin HOME=/home/alarm USER=alarm LANG=C.UTF-8 XDG_RUNTIME_DIR=$XC $GPU"

start_hyprland() {
    if pidof $HYPR_NAME >/dev/null; then echo "$HYPR_NAME already running"; return 0; fi
    [ -x $C$HYPR ] || { echo 'Hyprland is not installed (pacman -S hyprland in the chroot)'; return 1; }
    # POSIX shared memory (keymaps, dmabuf format tables)
    mkdir -p $C/dev/shm
    grep -q " $C/dev/shm " /proc/mounts || mount -t tmpfs -o mode=1777,nosuid,nodev,size=256m tmpfs $C/dev/shm
    CTX=$(ls -dZ /data/data/dev.enzim.mobile | cut -d' ' -f1)
    grep -q " $X/pulse/native " /proc/mounts && umount -l $X/pulse/native
    rm -rf $R; mkdir -p $R; chown 1000:1000 $R; chmod 711 $R; chcon $CTX $R
    # Android mounts /proc with hidepid=2 (gid 3009 sees every process): the desktop shell checks the
    # phone shell (root), which passes the phone's notifications on, by its pid and start time
    grep -q '^readproc:x:3009:' $C/etc/group || echo 'readproc:x:3009:alarm' >> $C/etc/group
    # the session's cgroup (this script and all it starts from here on) and private runtime
    NONCE=$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')
    UNIT=enzui-platform-phone-$NONCE.service
    mkdir -p /sys/fs/cgroup/$UNIT/supervisor && echo $$ > /sys/fs/cgroup/$UNIT/supervisor/cgroup.procs
    mkdir -p $X/enzui-shell-platform/phone-$NONCE
    chown -R 1000:1000 $X
    chmod 700 $X $X/enzui-shell-platform $X/enzui-shell-platform/phone-$NONCE
    RUN=$XC/enzui-shell-platform/phone-$NONCE
    echo $RUN > $R/runtime
    # the launcher's build root: the compositor the session runs (its receipts name it)
    # (laid out as the launcher's: the compositor, hyprctl/ its control tool)
    B=$C$BUILD/hyprland-current-build
    [ -L $B ] && rm $B
    mkdir -p $B/hyprctl && ln -sfn $HYPR $B/$HYPR_NAME && ln -sfn $HYPRCTL $B/hyprctl/${HYPRCTL##*/}
    $RECEIPTS launch $RUN $XC $UNIT $BUILD $SHELL_DIR/bin /home/alarm/.config/enzimos-shell/settings.json
    # (ENZUI_*: the shell's scene plugin runs only under an enzUI desktop launcher, and nested it
    # recovers modifiers from the parent display)
    nohup $IN_CHROOT WAYLAND_DISPLAY=/androidcache/wayland-nested MESA_LOADER_DRIVER_OVERRIDE=zink \
        ENZUI_DESKTOP_SESSION=preview ENZUI_HYPR_HOST_WAYLAND=/androidcache/wayland-nested \
        $AS_ALARM $HYPR "$@" >> $LOG 2>&1 < /dev/null &
    # the compositor (an app) connects to Hyprland's socket: open it to the app's uid and label
    i=0
    while [ $i -lt 15 ] && [ ! -S $X/wayland-1 ]; do sleep 1; i=$((i + 1)); done
    ln -f $X/wayland-1 $R/wayland-1
    chmod 777 $R/wayland-1; chcon $CTX $R/wayland-1 2>/dev/null
    pidof $HYPR_NAME >/dev/null && echo "$HYPR_NAME running" || { echo "$HYPR_NAME failed"; tail -20 $LOG; return 1; }
    $RECEIPTS hyprland $RUN $(pidof $HYPR_NAME) $(ls $X/hypr/ | head -1)
    # the desktop asks the phone shell to start apps here (launch-desktop-app, phone-apps)
    mkfifo $R/phone-launch && chown 1000:1000 $R/phone-launch && chmod 600 $R/phone-launch && chcon $CTX $R/phone-launch
    load_plugin
}

# the desktop shell's scene plugin (sidebar, panels, materials): the shell checks for it
load_plugin() {
    [ -n "$PLUGIN" ] && [ -f $C$PLUGIN ] || return 0
    SIG=$(ls $X/hypr/ 2>/dev/null | head -1)
    $IN_CHROOT HYPRLAND_INSTANCE_SIGNATURE=$SIG $AS_ALARM $HYPRCTL plugin load $PLUGIN >> $LOG 2>&1 < /dev/null
}

# The desktop's session bus at a fixed address (/androidcache/hypr-run/bus in the chroot), open to
# root as well: the phone shell posts its notifications to the desktop shell there while the phone
# screen shows the desktop-mode card
BUS_CONF=/opt/displaylink/desktop-bus.conf
start_bus() {
    [ -S $R/bus ] && return 0
    cat > $C$BUS_CONF <<'CONF'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <include>/usr/share/dbus-1/session.conf</include>
  <policy context="default">
    <allow user="alarm"/>
    <allow user="root"/>
  </policy>
</busconfig>
CONF
    # (not --fork: the listening socket would be the exited parent's, and the shell checks the bus's
    # peer credentials against its receipt)
    : > $R/bus.pid
    nohup $IN_CHROOT $AS_ALARM dbus-daemon --config-file=$BUS_CONF --address=$BUS_ADDRESS \
        --nofork --print-pid > $R/bus.pid 2>> $LOG < /dev/null &
    i=0
    while [ $i -lt 30 ] && { [ ! -S $R/bus ] || [ ! -s $R/bus.pid ]; }; do sleep 0.1; i=$((i + 1)); done
    $RECEIPTS bus $(cat $R/runtime) $(cat $R/bus.pid) $BUS_ADDRESS
}

# The phone's own Pictures and Videos (Android's shared storage, as the phone's apps see them in root's
# home) in the desktop user's home: the desktop shell's screenshots and recordings go to the phone's
# Pictures/Screenshots and Videos/Screencasts. Android's storage decides the access (uid 1000 may write).
MEDIA="Pictures Videos"
mount_media() {
    for d in $MEDIA; do
        grep -q " $C/root/$d " /proc/mounts || continue
        grep -q " $C/home/alarm/$d " /proc/mounts && continue
        mkdir -p $C/home/alarm/$d && chown 1000:1000 $C/home/alarm/$d
        mount --bind $C/root/$d $C/home/alarm/$d
    done
}
unmount_media() {
    for d in $MEDIA; do
        grep -q " $C/home/alarm/$d " /proc/mounts && umount -l $C/home/alarm/$d
    done
}

# The phone's sound server (PulseAudio, root: enzimos-mobile audio.rs) in the session's runtime dir, where
# the desktop's clients look for it: the desktop shell's volume and the desktop's sounds go where the
# phone's Linux apps play, through Android's audio to its output (the dock's USB audio when docked)
PULSE=$C/tmp/pulse/native
mount_pulse() {
    [ -S $PULSE ] || return 0
    grep -q " $X/pulse/native " /proc/mounts && return 0
    mkdir -p $X/pulse && touch $X/pulse/native && chown -R 1000:1000 $X/pulse && chmod 700 $X/pulse
    # (util-linux's mount: Android's takes a file to bind for a loop image)
    /system/bin/chroot $C /usr/bin/mount --bind /tmp/pulse/native $XC/pulse/native
}

start_shell() {
    if pidof enzimos-shell >/dev/null; then echo 'desktop shell already running'; return 0; fi
    mount_media
    mount_pulse
    SIG=$(ls $X/hypr/ 2>/dev/null | head -1)
    [ -n "$SIG" ] || { echo 'Hyprland is not running'; return 1; }
    RUN=$(cat $R/runtime)
    start_bus
    # saved passwords: oo7 as alarm on the desktop's bus, unlocked as the phone's apps' is
    # (enzimos-secrets; nothing while Android's user is locked)
    $IN_CHROOT /usr/local/bin/enzimos-secrets start alarm $BUS_ADDRESS >> $LOG 2>&1 < /dev/null
    nohup $IN_CHROOT WAYLAND_DISPLAY=wayland-1 HYPRLAND_INSTANCE_SIGNATURE=$SIG WGPU_BACKEND=vulkan MESA_VK_WSI_DEBUG=sw \
        ENZUI_HYPR_RUNROOT=$RUN ENZUI_HYPR_BUILDROOT=$BUILD ENZUI_PLUGIN_ISOLATION=delegated \
        ENZUI_HYPR_CONTROL_BIN=$HYPRCTL ENZUI_DESKTOP_ROOT=$SHELL_DIR ENZUI_SHELL_BIN_DIR=$SHELL_DIR/bin \
        ENZUI_DESKTOP_SESSION=preview ENZUI_PHONE_DESKTOP=1 ENZUI_TERMINAL=enzim-terminal XDG_CURRENT_DESKTOP=enzUI:Hyprland \
        XDG_DATA_DIRS=/androidcache/hypr-run/share:/usr/local/share:/usr/share \
        DBUS_SESSION_BUS_ADDRESS=$BUS_ADDRESS \
        $AS_ALARM $SHELL_DIR/bin/enzimos-shell >> $LOG 2>&1 < /dev/null &
    i=0
    while [ $i -lt 30 ] && ! pidof enzimos-shell >/dev/null; do sleep 0.1; i=$((i + 1)); done
    $RECEIPTS shell $RUN $(pidof enzimos-shell)
    # the desktop shell's notification server shows the phone's notifications (desktop_notify.rs in the
    # phone shell posts them on this bus); mako only if it didn't take the name
    i=0
    while [ $i -lt 15 ] && ! $IN_CHROOT $AS_ALARM dbus-send --bus=$BUS_ADDRESS --print-reply --dest=org.freedesktop.DBus \
        / org.freedesktop.DBus.NameHasOwner string:org.freedesktop.Notifications 2>/dev/null | grep -q true; do
        sleep 1; i=$((i + 1))
    done
    if [ $i -ge 15 ]; then
        echo "desktop shell's notification server absent: mako" >> $LOG
        nohup $IN_CHROOT WAYLAND_DISPLAY=wayland-1 DBUS_SESSION_BUS_ADDRESS=$BUS_ADDRESS \
            $AS_ALARM mako >> $LOG 2>&1 < /dev/null &
    fi
    # the wallpaper the desktop's Settings choose, live ones too (Enzwall): the shell's wallpaper worker,
    # which follows the setting; else a still one
    if [ -f $C$SHELL_DIR/scripts/run-wallpaper ] && [ -x $C$SHELL_DIR/bin/enzwall ]; then
        nohup $IN_CHROOT WAYLAND_DISPLAY=wayland-1 ENZUI_HYPR_RUNROOT=$RUN $AS_ALARM \
            /usr/bin/python3 $SHELL_DIR/scripts/run-wallpaper >> $LOG 2>&1 < /dev/null &
    else
        WP=$SHELL_DIR/assets/wallpapers/enzimos-deep-field-dark.webp
        [ -f $C$WP ] || WP=-
        nohup $IN_CHROOT WAYLAND_DISPLAY=wayland-1 $AS_ALARM $SHELL_DIR/bin/enzimos-wallpaper 101418 fill $WP fade \
            >> $LOG 2>&1 < /dev/null &
    fi
    sleep 3
    pidof enzimos-shell >/dev/null && echo 'desktop shell running' || { echo 'desktop shell failed'; tail -20 $LOG; return 1; }
}

stop_all() {
    for p in mako enzimos-wallpaper enzimos-shell enzimos-hyprland enz-hyprland Hyprland; do P=$(pidof $p); [ -n "$P" ] && kill $P; done
    [ -s $R/bus.pid ] && kill $(cat $R/bus.pid) 2>/dev/null; rm -f $R/bus.pid
    # everything else the old session started (its cgroup)
    for g in /sys/fs/cgroup/enzui-platform-phone-*.service; do
        [ -d $g/supervisor ] && for p in $(cat $g/supervisor/cgroup.procs); do [ $p != $$ ] && kill $p 2>/dev/null; done
    done
    sleep 1
    for p in enzimos-hyprland enz-hyprland Hyprland; do P=$(pidof $p); [ -n "$P" ] && kill -9 $P; done
    for g in /sys/fs/cgroup/enzui-platform-phone-*.service; do
        [ -d $g/supervisor ] && for p in $(cat $g/supervisor/cgroup.procs); do [ $p != $$ ] && kill -9 $p 2>/dev/null; done
        rmdir $g/supervisor $g 2>/dev/null
    done
    unmount_media
    grep -q " $X/pulse/native " /proc/mounts && umount -l $X/pulse/native
    # the phone shell takes the launch FIFO (and the display socket) for a running desktop: gone
    # with it (left behind, it kept GTK apps' desktop window buttons on the phone)
    rm -f $R/phone-launch $R/wayland-1
}

# the desktop is the foreground UI (as the phone shell is): Android's top-app groups, inherited by
# the compositor, the shell and their apps
for g in /dev/cpuset/top-app /dev/stune/top-app; do [ -w $g/cgroup.procs ] && echo $$ > $g/cgroup.procs; done

# one session change at a time: two overlapping `auto` runs (desktop mode switched on while the monitor
# watcher started it too) each started a desktop shell (two bars). A directory as the lock, not flock:
# the session's daemons would inherit a lock fd and hold it. A holder that died leaves it: taken over.
case "${1:-status}" in auto|stop|start|shell)
    LOCK=/data/local/tmp/desktop-session.lock
    i=0
    until mkdir $LOCK 2>/dev/null; do
        [ -d /proc/$(cat $LOCK/pid 2>/dev/null) ] || { rm -rf $LOCK; continue; }
        # (20 s: a holder that stuck is overruled)
        i=$((i + 1)); [ $i -ge 100 ] && { rm -rf $LOCK; continue; }
        sleep 0.2
    done
    echo $$ > $LOCK/pid
    trap 'rm -rf $LOCK' EXIT
    ;;
esac

case "${1:-status}" in
auto)
    # a fresh session: one left from before a compositor restart is attached to a dead parent
    stop_all
    : > $LOG
    if [ -x $C$SHELL_DIR/bin/enzimos-shell ]; then
        start_hyprland --config $SHELL_DIR/config/phone-desktop.lua && start_shell
    else
        start_hyprland
    fi
    ;;
start) shift; start_hyprland "$@" ;;
shell) start_hyprland --config $SHELL_DIR/config/phone-desktop.lua && start_shell ;;
run)
    nohup $IN_CHROOT WAYLAND_DISPLAY=wayland-1 WGPU_BACKEND=vulkan MESA_VK_WSI_DEBUG=sw $AS_ALARM "$2" >> $LOG 2>&1 < /dev/null &
    echo "started $2"
    ;;
stop)
    stop_all
    echo stopped
    ;;
status) pidof $HYPR_NAME >/dev/null && echo "$HYPR_NAME running" || echo "$HYPR_NAME not running"
        pidof enzimos-shell >/dev/null && echo "desktop shell running" ;;
*) echo "usage: $0 auto | start [args] | shell | run <app> | stop | status"; exit 2 ;;
esac
