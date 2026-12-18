#!/bin/bash
set -eu
. "$(dirname "$0")/env.sh"
bin="$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzimos-confine"
A push "$bin" /data/local/tmp/enzimos-confine.new >/dev/null
SU 'd=/data/local/tmp/chrootarch/usr/local/bin; chown 0:0 /data/local/tmp/enzimos-confine.new && chmod 755 /data/local/tmp/enzimos-confine.new && mv -f /data/local/tmp/enzimos-confine.new \$d/enzimos-confine'
