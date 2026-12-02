#!/system/bin/sh
# Runs ON THE PHONE as root: thr.sh PID - each thread's name, wait channel and current syscall.
for t in /proc/$1/task/*; do echo "$(cat $t/comm) | $(cat $t/wchan) | $(cut -d' ' -f1-2 $t/syscall)"; done
