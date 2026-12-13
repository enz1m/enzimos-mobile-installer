#!/bin/bash
set -eu
. "$(dirname "$0")/env.sh"
bin="$SCRATCH/enzim-services-target/aarch64-unknown-linux-gnu/release/enzui-confine"
A push "$bin" /data/local/tmp/enzui-confine.new >/dev/null
SU 'd=/data/local/tmp/chrootarch/usr/local/bin; chown 0:0 /data/local/tmp/enzui-confine.new && chmod 755 /data/local/tmp/enzui-confine.new && mv -f /data/local/tmp/enzui-confine.new \$d/enzui-confine'
