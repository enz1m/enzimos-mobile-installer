# Security: where enzimOS Mobile stands, and the way to an ordinary user

Facts below were measured on the reference phone (LineageOS 23.2 / Android 16, kernel 4.19, Magisk)
unless marked as read from the code.

## Current state

- The Android app (`dev.enzim.mobile`, SELinux `priv_app`) runs the compositor. Its root
  helpers (`*Root.java`, `VdHelper`, `PrivacyWatcher`, `AppStream`, about 47 `su` calls) run as uid 0
  in Magisk's `u:r:magisk:s0` domain. Magisk grants the app's uid root silently
  (`magisk_module/service.sh`).
- **The enzim apps run as the ordinary user `enzimos`** (uid 5900): Files, Photos, Music, Video,
  Reader, Text, Mail, Chats, Calendar, Calculator, Task Manager, Remote, Terminal and Store. Their `.desktop` Exec is
  `enzimos-app-launch` (`tools/dev/enzimos-app-launch.sh`, `installer/apps.tsv`), so every way of
  starting them (the shell, `xdg-open`, a portal, another app) gets the same: `setpriv` to 5900, no
  capabilities, `no_new_privs`, `umask 002`, home `/home/enzimos`, runtime folder `/run/user/5900`,
  and an own mount namespace in which the hardware bridge's socket is `/dev/null`.
- The browser runs as `enzimweb` (uid 5901) (its own launcher, its own bus).
- **Still root** (in the `magisk` domain, which SELinux doesn't constrain): `enzimos-mobile` and its
  built-in apps (Settings, Phone, Clock, Messages' system UI), `enzimos-phoned`, PulseAudio, the session
  bus and what it activates (portals, dconf), the supervisor and desktop mode's session.
- **Administrator commands: `sudo` asks on screen.** The real `sudo` / `su` can't work (`/data` is
  mounted `nosuid`). `sudo` is `enzimos-sudo`: the phone service (`phoned/admin.rs`) shows the command and
  the app that asks (Terminal, found past the shells) in a full-screen prompt, every time; never while
  locked or in a call (then: refused); unanswered for 120 s: refused. Allowed, it runs as root with the
  caller's terminal and only its TERM / LANG / LC_* (no `LD_PRELOAD`, no `PATH`); Ctrl-C reaches it,
  and it gets SIGHUP when `sudo` goes away. Root shells have no job control (no controlling terminal).
- **Store** installs into the user's own Flatpak installation (`~enzui/.local/share/flatpak`; Flathub
  added from root's). Flatpak apps can't start on this kernel for anyone (bubblewrap needs user
  namespaces), so nothing is lost by not installing system-wide.
- **Saved passwords** (Mail, Chats, the browser): oo7, as on the PC's enzimOS, instead of gnome-keyring's
  empty-password, plain-text "Login" keyring (the installer removes gnome-keyring; oo7 moves an existing
  keyring's items over and the plain-text files are deleted). Each user's keyring (`~/.local/share/keyrings/v1/`) is
  encrypted and unlocked without a prompt by `enzimos-secrets` with a random password kept in Android's
  credential-encrypted storage (`/data/misc_ce/0/enzimos-secrets/<user>`, root only). Android opens
  that storage only after the PIN is entered once after a boot (Gatekeeper checks it, with its own
  throttling), so a phone that is off or not yet unlocked gives away neither; the PIN itself is never
  kept or seen. Without an Android PIN the storage opens at boot, as Android's own does. The apps'
  oo7 runs as `enzimos` (no capabilities, `no_new_privs`) on the shell's bus, started by the shell once
  Android's user is unlocked; the browser's as `enzimweb` on its own bus; desktop mode's as `alarm`.
  Measured: locked after a reboot the helper refuses and nothing starts; unlocked, oo7
  is up within seconds; a wrong password leaves the keyring locked and the file unchanged.
- Consequence: a bug in an app's parsers (a mail, a PDF, a photo, a video) gets uid 5900, not root.

### What `enzimos` can and can't do (measured on the phone)

| | as `enzimos` |
| --- | --- |
| Wayland, GPU (kgsl), network, sound (PulseAudio through a bound socket), notifications and MPRIS on the shell's bus | yes |
| shared storage (its `~/Pictures`, `~/DCIM`, `~/Downloads`, `~/Documents`, `~/Music`, `~/Videos`) | yes: binds of `/data/media/0` (group `media_rw`); Android lists new files at once, the shell's storage sync asks MediaProvider to index them |
| all of `/proc` (Task Manager), with memory | yes (group `readproc`) |
| `/root`, writing `/etc` or `/usr`, signalling the shell or `phoned`, capabilities | no (capabilities 0, `NoNewPrivs: 1`) |
| removing or replacing the compositor's sockets in `/androidcache` | no (the folder is sticky, 1777) |
| the hardware bridge (texts, calls, settings) | no, twice: `/dev/null` in its namespace, and the bridge refuses uid 5900 (only root and the app); it goes through `phoned`, which asks the user |
| root through `sudo` | only a command the user allows in the on-screen prompt, each time |
| Android's binder | no: the chroot's `/dev` is a non-recursive bind without `/dev/binderfs`, so `/dev/binder` & co. point nowhere for everyone in the chroot (keep that bind non-recursive) |
| the real `sudo`, `su` | no (`nosuid` `/data`; `sudo` is the on-screen one above) |
| Android's FUSE `/sdcard` view (`/media/sdcard`) | no (FUSE answers only root, shell and system) |

`phoned` trusts the system UI (`/usr/local/bin/enzimos-mobile`) only when that process is root:
an app could start the shell's executable itself. For the same reason it asks the user only when the
bus name its prompts go to (`dev.enzim.Shell1`) is owned by that root shell: an app could take the name
while the shell restarts and answer "allow" itself.

The dev deploy scripts `chown 0:0` the binaries they install: left owned by uid 2000 (`adb push`),
Android's adb shell user, they could be replaced by it (`enzimos-mobile` and `enzimos-phoned` are both
root). The release bundle's files are root's.

### The way back

`touch /etc/enzimos/apps-as-root` (in the chroot) runs the apps as root again with root's home and
data; remove the file to go back to `enzimos`. On the first `enzimos` launch the apps' data is copied
(not moved) from `/root` (the list is in `enzimos-app-launch`), so root's copy stays there as it was
at the switch.

### Known limits

- The shell can't run as `enzimos` the way the apps do: `phoned` and the bridge must tell the shell from
  the apps, and with one uid they can't (an app can start the shell's executable). The shell needs a
  user of its own (below).
- Apps share the session bus with the root shell: they can call the shell's D-Bus methods.
- The Secret Service works as on desktop Linux: the apps running as `enzimos` share one login keyring
  (only sandboxed Flatpaks get keys of their own there, through the Secret portal). The browser has
  its own, as `enzimweb`.

## External decoders

The installer ships `enzimos-confine` in the phone service package and inside the Photos and
Chats Flatpaks. It has no privileges, refuses root, keeps the caller's uid and resource limits,
closes inherited descriptors above stderr and replaces the environment. There is no opt-out.
Setup errors go to stderr and stop the operation. Never retry by invoking the tool directly.

| Call site | Input and output |
| --- | --- |
| Browser `src/pdf.rs`, as enzimweb | `prlimit` then `pdfinfo` or `pdftoppm` via the launcher when bubblewrap is unavailable. The browser opens the page file as stdout. The WebKit adapter does not launch these tools. |
| Photos `services/formats.rs`, as enzimos | Bounded process transport and `prlimit` for ImageMagick, LibRaw's dcraw_emu, FFmpeg and FFprobe. Private input copy, ImageMagick policy directory, stdout. |
| Photos `services/video.rs`, as enzimos | Same transport and limits for FFprobe, frame extraction and FFmpeg export. Export gets one exclusive new file on fd 3. MP4 faststart is disabled because it reopens the file. The app still publishes the finished copy. |
| Chats `messages-media/src/process.rs`, as enzimos | Tokio pipes incoming H.264 to FFmpeg and reads PNG frames. Camera, microphone and PCM playback need device or PulseAudio access and use separate commands. |

Files and Reader use library calls for previews and PDF pages. Music reads embedded art with
Lofty and decodes it through enzUI. Video uses GStreamer. Mail does not start a separate
attachment decoder. These paths, Photos' in-process image decoding (including JPEG and libheif)
and playback, and the WebKit engine do not go through this launcher.

**Enforcement.** The filter in `tools/confine/filter.h` is a syscall allowlist under
`no_new_privs`. It allows threads, read-only opens, memory management and ordinary descriptor
I/O. It excludes socket creation (including Unix sockets), device ioctls, writable opens,
filesystem mutation, process control, mounting, kernel keys, BPF, perf and io_uring.
The native launcher uses a short ptrace handshake. The supervisor detaches at the first
seccomp exec stop, before the decoder starts. Subsequent execve calls have no tracer and
return ENOSYS. Execveat is denied. Killing the supervisor also terminates its decoder.

Flatpak blocks tracing. Its read-only /app instead holds private copies of the decoder programs
with an absolute DT_NEEDED entry for `/app/libexec/enzimos-guard.so`. The loader requires that
library, whose constructor installs the same filter with no exec exception before main.
The launcher never searches PATH or loads a user-supplied codec directory. Update the private
tools and libraries when rebuilding the Flatpaks after security updates. The guarded image tools
search the read-only private directory first and the platform's aarch64 library directory second.
Keep the platform updated as well, including libxml2, ICU and libaom.

**Filesystem limits.** The launcher probes the Landlock ABI on each launch. ENOSYS and
EOPNOTSUPP mean seccomp alone. Other setup failures stop the decoder. Where enabled, Landlock
limits reads to the input, policy, runtime (/usr and Flatpak /app), loader and font configuration,
font cache and /dev/null. Open output descriptors remain usable. On the tested 4.19 kernel,
CONFIG_SECCOMP_FILTER is enabled, user and PID namespaces and System V IPC are disabled,
and the Landlock probe returned ENOSYS. Seccomp alone cannot restrict read paths. A decoder
can read other files accessible to its uid and return data through its output. Neither scheme
validates decoded pixels or isolates the calling app from malformed output.

## Network exposure (measured)

| Port | Who | Notes |
| --- | --- | --- |
| TCP 5555 | adbd (uid 2000) | dev phone only (`tools/dev/setup_wifi_adb.sh`); the installer never enables it |
| TCP+UDP 47870 | `AppStream` (root) | App Link. Off by default (Settings). 6-digit code, 5 tries then 60 s lockout; **traffic is unencrypted** (the code, the video and the input), so on a shared network anyone who can see the traffic can take over the streamed apps. Keep it off on untrusted networks; TLS with a pinned key is the fix. |
| UDP 5353 | avahi / mdnsd | discovery only |

Nothing else listens on the network.

## Done

- The installer takes adb's root back after a finished install: it removes Magisk's grant for adb's
  shell (uid 2000) and stops running adbd as root. Otherwise any computer allowed to debug the
  phone would have silent root (`--keep-adb-root` keeps it, for dev phones).
- The installer creates the ordinary user `enzimos` (uid 5900; groups readproc 3009, inet 3003,
  media_rw 1023; home `/home/enzimos`), which the apps run as (above). Measured: it has network and
  sees every process, as root does.
- The bridge refuses uid 5900, the apps' uid (step 4).
- The shell takes its home folder from `$HOME` (the shell's `src/paths.rs`), not a hard-coded `/root`:
  groundwork for the next step.

## What an ordinary user runs into (measured)

Probes: `setpriv --reuid=U --regid=U` inside the chroot, then `ls` / `touch` in shared storage and
`curl` to the internet.

| uid | shared storage (`/sdcard`, FUSE) | internet | verdict |
| --- | --- | --- | --- |
| 0 (the shell) | yes | yes | everything |
| 2000 (Android's `shell`) | yes | yes | no: adb's powers over binder, and it owns `/data/local/tmp` |
| 1000 (`system`) | yes | yes | no: system_server's uid |
| 5901 (`enzimweb`), 1023 (`media_rw`) | **no** (EFAULT) | yes | storage needs another route |
| 10166 (the app) | no, even with the MANAGE_EXTERNAL_STORAGE app op | **no** (the APK has no INTERNET permission) | and Magisk grants it root: no |

So for any uid worth using, the blocker is **shared storage** through FUSE. Android's MediaProvider
answers FUSE requests only for root, shell, system and resolvable apps with all-files access. The
folder behind it works, though (step 2).

Other things that change for a non-root shell (from the code):

- **`/proc` uses `hidepid=2`** (gid 3009 `readproc` sees all). Task Manager, the battery page's
  per-app CPU, and phoned's caller check (`/proc/<pid>/exe`) need the same uid or gid 3009.
- **Fixed `/tmp` paths:** the session bus, PulseAudio (`/tmp/pulse`), the built-in apps' sockets,
  the dev-unlock marker. They belong in a private `XDG_RUNTIME_DIR`, and root-owned leftovers must
  be cleared once.
- **The bridge socket admits uid 0 and the app's uid** (SO_PEERCRED). The shell's uid must be added when the shell switches (never the apps').
- **Browser (`enzimweb`) integration:** the shell reads its `/proc/<pid>/environ` (bus address) and
  its Downloads folder. That needs a hand-off file and a shared group-writable folder.
- **Desktop mode:** `desktop-session.sh` hands files and sockets to `alarm` (1000), and the desktop
  shell trusts only uid 0 as the phone. Both need the new uid.
- **Store:** `flatpak --system` needs root; `--user` is fine (what Store uses as `enzimos`).

## The plan

1. **A dedicated user, `enzimos`** (uid 5900, below 10000 so netd lets it use the network as it does
   `enzimweb`). Groups: `readproc` (3009), `inet` (3003), `media_rw` (1023, step 2). Home
   `/home/enzimos`. The installer creates it.
2. **Shared storage without FUSE's uid check.** Bind `/data/media/0` (the folder behind `/sdcard`)
   into the home folders instead of `/sdcard`'s FUSE folders, and keep calling MediaProvider's scan
   for new files (the shell already sends scans through the bridge, `storage_sync.rs`).
   **Measured, works:** `/data/media/0` is `media_rw:media_rw` (1023) with setgid group-writable
   folders; uid 5901 with supplementary group 1023 read and wrote it through a bind mount in the
   chroot, and Android saw the new file at once through `/sdcard`. Run the user with `umask 002`, so
   its files are group-writable and Android apps can change them as well as delete them.
3. **Runtime directory:** the supervisor creates `/run/user/5900` (0700) and sets
   `XDG_RUNTIME_DIR`. Move every `/tmp/...` socket into it (shell, phoned, browser launcher,
   desktop session, dev tools).
4. **The bridge** admits the shell's uid as well as 0 and the app (never 5900, the apps' uid: the shell needs a uid of its own).
5. **The supervisor drops privileges:** `setpriv --reuid=5900 --regid=5900 --groups=… --no-new-privs
   --bounding-set=-all` before `enzimos-mobile` (`shell_launch.rs`, `service.sh`). Root stays only in
   the supervisor, the Android-side helpers and `desktop-session.sh`.
6. **Migration:** move `/root/.config`, `.local` and `.cache` to `/home/enzimos`, chown them, clear
   the old `/tmp` leftovers, and point `link-storage.sh` and the GTK bookmarks at the new home.
7. **Hide Android's binder from the chroot** (bind `/dev/null` over `/dev/{,hw,vnd}binder` in
   `chroot/dev`): an unprivileged Linux process then can't talk to Android services at all. This
   only means something after step 5.
8. Later: per-app users or bubblewrap-like isolation for the riskiest parsers. The kernel has no
   user namespaces, so it would be setpriv plus separate uids.

Done: steps 1–3 (user, storage binds, runtime folder), the apps' half of step 5
(every app but the browser runs as `enzimos`, the shell stays root, with the way back above), the apps'
half of step 6 (their data copied to `/home/enzimos`), step 7 holds by construction (binder unreachable
in the chroot), and administrator commands go through an on-screen prompt (`sudo`).

Next: **the shell as an ordinary user of its own** (say `enzimos-shell-user`, uid 5902, in `enzimos`'s group and
`media_rw`), not as `enzimos`: `phoned` and the bridge then admit the shell's uid and never the apps'.
What it needs from root, through a small root helper started by the supervisor: PulseAudio (started
and its microphone FIFOs handed to the Android app), the browser's `setpriv` to `enzimweb` and reading
its environment, desktop mode's `chown`s and `runuser`, the apps' launches (only root can make their
mount namespace: no user namespaces), and signals to processes of other users. The session bus would
then be the shell's, with root's helpers admitted by policy.
