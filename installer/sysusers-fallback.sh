#!/bin/bash
# The packages' system users and groups from /usr/lib/sysusers.d, made with shadow's tools: run inside
# the chroot by install.sh `packages` when systemd-sysusers (the pacman hook) fails, as it does on older
# Android kernels ("Failed to load user database: Protocol driver not attached"). What exists is kept.
num() { [[ $1 =~ ^[0-9]+$ ]]; }
mkgroup() {  # <name> [wanted gid]
  getent group "$1" >/dev/null && return
  if num "$2" && ! getent group "$2" >/dev/null; then groupadd -r -g "$2" "$1"; else groupadd -r "$1"; fi
}
for f in /usr/lib/sysusers.d/*.conf; do
  while IFS= read -r line; do
    case $line in \#*|'') continue;; esac
    eval "set -- $line" 2>/dev/null || continue   # (quoted fields: "System Message Bus")
    t=$1; name=$2; id=${3:--}; gecos=${4:--}; home=${5:--}; shell=${6:--}
    case $t in
      g) mkgroup "$name" "$id" ;;
      u|u!) getent passwd "$name" >/dev/null && continue  # (u!: a locked account, as all of ours are)
         uid=${id%%:*}; gid=""; [ "$id" != "$uid" ] && gid=${id#*:}
         if [ -n "$gid" ]; then num "$gid" || mkgroup "$gid"; else mkgroup "$name" "$uid"; gid=$name; fi
         opt=(-r -M -g "$gid" -c "$([ "$gecos" = - ] && echo "$name" || echo "$gecos")")
         opt+=(-d "$([ "$home" = - ] && echo / || echo "$home")" -s "$([ "$shell" = - ] && echo /usr/bin/nologin || echo "$shell")")
         num "$uid" && ! getent passwd "$uid" >/dev/null && opt+=(-u "$uid")
         useradd "${opt[@]}" "$name" ;;
      m) mkgroup "$id"; usermod -a -G "$id" "$name" 2>/dev/null ;;
    esac
  done < "$f"
done
