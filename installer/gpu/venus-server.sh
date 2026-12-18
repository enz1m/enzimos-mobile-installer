#!/system/bin/sh
# venus-server.sh start | stop | status: the Venus server, through which Linux apps in the chroot
# use the phone's own (Android) Vulkan driver (Mesa's Venus driver, VN_DEBUG=vtest). It runs as root
# outside the chroot (it's an Android program) and listens on the chroot's /tmp/.virgl_test; a small
# supervisor starts it again if it exits. Installed to <chroot>/opt/venus-server by the installer's
# `gpu` step; started there for the driver test and by the app's shell launch when gpu.env picks venus.
R=${R:-/data/local/tmp/chrootarch}
V=$R/opt/venus-server
SOCK=$R/tmp/.virgl_test
PIDF=/data/local/tmp/enzimos-venus.pid
LOG=/data/local/tmp/enzimos-venus.log
running() { [ -f $PIDF ] && kill -0 "$(cat $PIDF)" 2>/dev/null; }
wait_socket() { i=0; while [ ! -S $SOCK ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done; [ -S $SOCK ]; }
case $1 in
  start)
    if running; then wait_socket && chmod 666 $SOCK; exit 0; fi
    [ -x $V/virgl_test_server ] || { echo "no Venus server in $V"; exit 1; }
    mkdir -p $R/tmp
    : > $LOG
    nohup sh -c "
      while true; do
        rm -f $SOCK
        LD_LIBRARY_PATH=$V RENDER_SERVER_EXEC_PATH=$V/virgl_render_server \
          $V/virgl_test_server --venus --no-virgl --socket-path $SOCK >>$LOG 2>&1 &
        p=\$!
        i=0; while [ ! -S $SOCK ] && [ \$i -lt 50 ]; do sleep 0.1; i=\$((i + 1)); done
        chmod 666 $SOCK 2>/dev/null
        wait \$p
        echo \"[venus-server] exited (\$?), restarting\" >>$LOG
        sleep 1
      done" >/dev/null 2>&1 </dev/null &
    echo $! > $PIDF
    wait_socket || { echo "the Venus server didn't start (log: $LOG)"; exit 1; }
    chmod 666 $SOCK
    ;;
  stop)
    running && kill "$(cat $PIDF)"
    pkill -f "$V/virgl_test_server" 2>/dev/null
    pkill -f "$V/virgl_render_server" 2>/dev/null
    rm -f $PIDF $SOCK
    ;;
  status)
    if running && [ -S $SOCK ]; then echo running; else echo stopped; exit 1; fi
    ;;
  *) echo "usage: $0 start | stop | status"; exit 2;;
esac
