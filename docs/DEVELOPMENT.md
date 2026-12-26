# Development

Everything is built on an x86_64 Linux machine and pushed to the phone over ADB.

## Toolchain

```bash
tools/dev/setup_toolchain.sh check   # report
tools/dev/setup_toolchain.sh         # set up what's missing
```

- **Rust**: the version in the shell repo's `rust-toolchain.toml`, targets `aarch64-unknown-linux-gnu` (shell,
  services, apps) and `aarch64-linux-android` (compositor); `cargo install cargo-ndk`.
- **Android**: SDK + NDK 27 (the host repo's `local.properties`: `sdk.dir=`, `ndk.dir=`); Gradle comes with `./gradlew`.
- **Cross C toolchain** for the chroot binaries: zig 0.14 as `zig cc -target aarch64-linux-gnu.2.38`
  (wrappers `aarch64-cc.sh` / `aarch64-ar.sh`) and an aarch64 **sysroot** pulled from a phone's chroot
  (pkg-config and the linker resolve against it). Both live in `$SCRATCH` (see `tools/dev/env.sh`) with
  the build caches (~40 GB); default `~/.cache/enzui-mobile-build`. Keep build trees out of snapshotted
  directories: `$SCRATCH` and the host repo's `android/build` and `android/src/main/rust/target` can be
  symlinks into a volume that isn't snapshotted.
- **The workspace** (`tools/workspace.sh`, README): every repo checked out side by side at the commits
  `workspace.tsv` pins. Builds use the workspace's enzUI / iced / WebKit adapter / Smithay checkouts
  (`ENZ_LOCAL_FORKS=0`: the revisions the repos pin on GitHub instead). Desktop mode also needs the
  desktop shell's submodules: `tools/workspace.sh --with-desktop`.

`tools/dev/env.sh` holds the per-machine settings; override with `ENZ_DEVICE=<serial or ip:port>` (default:
adb's only device), `ENZ_WORKSPACE=<folder>` and `SCRATCH=<folder>`.

## Build and deploy

The host build stages two other signed APKs. The framework overlay selects the consent activities and
the keyguard service when the module hides SystemUI. WindowManager binds once at boot, so the service
lives in a separate package (dev.enzim.mobile.keyguard) that retains the callback across host updates.
Reboot once to activate a new relay or overlay. Later host-only deployments can run live. Never
force-stop the relay to restart the shell.

After a host deployment, lock and unlock again. Check the active service with
`dumpsys activity services dev.enzim.mobile.keyguard`. The `showing` field under KeyguardServiceDelegate
in `dumpsys window policy` and `mKeyguardShowing` in `dumpsys activity activities` should both change.
Check `dumpsys trust` on a phone with a credential. Without one, Android's `isDeviceLocked()` stays
false even when `isKeyguardLocked()` reports the swipe screen.

The Android app (`dev.enzim.mobile`) is a release build signed with enzimOS Mobile's release key:
`ENZ_ANDROID_SIGNING` names a properties file outside the repositories (`storeFile`, `storePassword`,
`keyAlias`, `keyPassword`; default `~/.config/enzim/android-signing.properties`). Without it the build
is signed with the debug key: fine for a phone that only ever had debug builds, refused by phones
with a release build (a different signature) and by `tools/release/*` (`check_apk_signer.sh`).

| What | Build | Deploy (restarts it on the phone) |
| --- | --- | --- |
| CompositorApp (APK + module zip) | `tools/dev/build_app.sh` | `tools/dev/deploy_app.sh` |
| enzimos-mobile | `tools/dev/build_shell.sh` | `tools/dev/deploy_shell.sh` |
| enzimos-phoned and `enzimos-sudo` (installed as `sudo`) | `tools/dev/build_services.sh` | `tools/dev/deploy_services.sh` |
| an enzim app | `tools/dev/build_enzui_app.sh <app>` | `tools/dev/deploy_enzim_app.sh <app>` |
| the enzim icon theme | `tools/sync_icon_theme.sh <enzimos-icons checkout>` (copies its last commit into `installer/icon-theme`) | `tools/dev/deploy_icon_theme.sh` |
| Venus server and client (Linux apps on the phone's own GPU driver; the client is Mesa with `tools/venus/mesa-patches`; `ENZ_GPU_SKIP="<turnip builds>"` tests it on an Adreno) | `tools/venus/build.sh` | `installer/install.sh gpu` |
| WPE WebKit engine (the browser's) | `tools/wpe-cross/` (hours: on a big VM, see below) | `tools/dev/install_wpe.sh` |
| Desktop mode: the enzimOS compositor (enzimos-hyprland + libraries + the shell's scene plugin) | `desktop/displaylink/build_desktop_compositor.sh` (~15 min from scratch; sysroot from the phone) | `desktop/displaylink/install_desktop_compositor.sh` |
| Desktop mode: the enzimOS desktop shell, its config, launcher scripts, packages | `desktop/displaylink/build_desktop_shell.sh` | `desktop/displaylink/install_desktop_shell.sh` |
| Desktop mode: the session script | (none) | `desktop/displaylink/hyprland-nested.sh auto` (installs and restarts it) |

- Builds use `CARGO_BUILD_JOBS=6` (RAM). Run one build at a time; `./gradlew --stop` after APK builds.
- A framework change (enzUI / iced fork) reaches the shell on its next build and each app on its next
  build: rebuild all apps when it matters (`for a in task-manager text files mail messages video music
  photos store calculator calendar reader terminal remote; do …; done`).
- Never copy over a running binary: the deploy scripts push `*.new`, `mv -f` and restart.
- The browser (`apps/browser` in the workspace) needs the aarch64 WPE WebKit engine (enzim-webkit fork) in the
  phone's chroot and in the cross sysroot: `tools/dev/install_wpe.sh build/wpe/wpe-aarch64.tar.zst` does
  both. Building the engine itself is a cross-build of the whole WebKit (~4,700 steps):
  `tools/wpe-cross/` (Arch x86_64 chroot + Arch Linux ARM sysroot; `setup.sh`, `libwpe.sh`, `flite.sh`,
  then `build.sh configure | build | install | package` inside the chroot). On an 8-core, 50 GB Google
  Colab CPU VM (High-RAM, ~0.26 units/h; no GPU needed) it took about 2 hours. Apps without a
  `rust-toolchain.toml` (the browser) build with the shell's pinned toolchain.
- `deploy_app.sh` refreshes `build/enzimos-mobile.zip`; it must never contain dev-only files
  (`/data/adb/service.d/00-wifi-adb.sh` stays on the dev phone): `unzip -l build/enzimos-mobile.zip`.

## Test on the phone

| Script | Does |
| --- | --- |
| `tools/dev/awake.sh` | exits 1 unless the screen is on (run before any scripted tap) |
| `tools/dev/wake.sh` | wakes the screen and restarts enzimos-mobile (starts unlocked, keeps pending Linux notifications) — **dev only** |
| `tools/dev/wake.sh --keep-session` | wakes the screen only. Unlock by hand to check the same notifications in Control Center |
| `tools/dev/in.sh <input args>` | `adb shell input …` only while the screen is on (refuses otherwise) |
| `tools/dev/browser.sh [url]` | restarts the sandboxed browser through its launcher on `url`, waits until it is up (log: chroot `/tmp/browser.log`) |
| `tools/dev/shot.sh NAME` | screenshot → `build/shots/NAME.png` (+ a 1/3-size copy) |
| `tools/dev/rec.sh NAME SECS "cmds"` | screen recording → frame grid (animations, gestures) |
| `tools/dev/launch_app.sh BIN [args]` | start a chroot app with the shell's environment (as root; as the apps run: `launch_app.sh /usr/local/bin/enzimos-app-launch /usr/local/bin/<binary>`) |
| `tools/dev/pinch.sh CX CY D0 D1 [MS] [ANGLE]` | a real two-finger pinch (kernel multi-touch on the touchscreen; screen px, fingers D0 → D1 apart, vertical by default); refuses on a sleeping screen |
| `tools/dev/touch.sh "down X Y; hold MS; move X Y MS; up"` | a one-finger path on the real touchscreen at ~120 Hz (long-press, drag); `input motionevent` sends one event per process (~40 ms apart), too slow to judge smoothness |
| `tools/dev/applink_server.sh [stop]` | (re)start the App Link server on the phone by hand (log: `/data/local/tmp/applink.log`); `ENZ_APPLINK_SHOT=<dir> enz-applink [--open …]` self-tests the PC app (the host repo's `applink/README.md`) |
| `tools/dev/osk_type.sh "text"` | type through the shell's keyboard (it must be open) |
| `tools/collect_logs.sh` | bug-report archive from the phone (`build/logs-<time>.tar.gz`; read it before sharing) |
| `tools/dev/test_enzui_app.sh <app dir> [filter]` | an enzim app's unit tests, cross-built and run in the chroot (as root; `ENZ_TEST_USER=enzimos` / `enzimweb`) |
| `tools/dev/bridge.sh '<json>'` | one bridge command (e.g. `simulate_incoming_call`, `shell_action` `settings:<page>`) |
| `touch /data/local/tmp/enz-frame-probe` | (on the phone) Home's frame intervals per animation burst in logcat: `FrameProbe: N frames, median / p90 / max` (frame_probe.rs); remove the file when done |
| `desktop/displaylink/monitor_shot.sh NAME [scale]` | what desktop mode sends to the dock's monitor → `build/shots/NAME.png` |
| `tools/dev/device/*.sh` | run *on the phone* as root: `gdb.sh` (shell backtraces), `thr.sh PID` (threads' wait states), `notify.sh` (test notification), `mpris.sh` / `killmpris.sh` (fake media player), `soak.sh` (gesture soak loop) |

### Testing notification restarts

The shell saves up to 24 active Linux notifications in `$XDG_STATE_HOME/enzimos-mobile/notifications.json`
(by default `/root/.local/state/enzimos-mobile/notifications.json` in the chroot, mode 0600). Allow the
150 ms write delay before restarting. Transient and expired cards stay out of the restored list.
Android supplies its own notifications again. The optional notification history is separate.

### Unit tests

| Suite | How |
| --- | --- |
| shell | in the shell repo: `cargo test --release` (on the build machine) |
| phoned, `enzimos-sudo` | in the shell repo: `cd services/enzimos-phone && cargo test --release --features service` |
| compositor (host repo, `android/src/main/rust`) | Android-only crates: `cargo ndk -t arm64-v8a -P 30 test --release --no-run` (API 30: older levels lack `posix_spawn`), push the test binary and `android/src/main/jniLibs/arm64-v8a/libxkbcommon.so` to one folder in `/data/local/tmp`, run it there with `LD_LIBRARY_PATH=.` |
| enzim apps | `tools/dev/test_enzui_app.sh` (above) |
| Secret Service (oo7, through the enzUI credential store) | `ENZ_TEST_USER=enzimos ENZ_TEST_ENV="DBUS_SESSION_BUS_ADDRESS=unix:path=/tmp/enzimos-mobile-dbus.sock" tools/dev/test_enzui_app.sh browser "system_secret_service_roundtrip --include-ignored"` (a fixture login, removed after) |
| iced fork | `cd enzui/enzim-iced && cargo test -p iced_widget --lib` (a debug build: the widget tests' null renderer exists only with debug assertions) |
| enzUI fork | in `enzui/enzui`: `cargo test -p <crate> --lib` (it pins the iced fork's `enzimos-mobile` commit) |
| MMS codec | in the host repo: `tests/test_mms_pdu.sh` |

Touch coordinates are physical pixels (1080 × 2400, 3 px per dp); `adb shell input motionevent
DOWN/MOVE/UP x y` holds a finger down. Measure tap targets on full-resolution screenshots.

Profiling the shell: `simpleperf record -p <enzimos-mobile pid> --call-graph dwarf` on the phone; for symbols,
relink once with `cargo rustc --release --target aarch64-unknown-linux-gnu --bin enzimos-mobile -- -C strip=none
-C link-arg=-g` (same env as `build_shell.sh`) and deploy that build while profiling.
`ENZUI_RENDER_PASS_TRACE=1|2` in the shell's environment prints each frame's render passes (enzim-iced).

**Test hygiene:** restore every setting a test changes; never tap the Wi-Fi or
Flight tiles (ADB runs over Wi-Fi); gesture tests in Files / Photos / Mail only in scratch folders (the
home folders are the phone's real files); never print message, contact or location contents.

## Releases (the enzimos-mobile package repository)

Phones install and update enzUI from enzimOS Mobile's pacman repository (`enzimos-mobile`, aarch64,
`https://mobile-packages.enzim.dev/enzimos-mobile/aarch64/`; release repo
`enz1m/enzimos-mobile-arch-release`). The enzim apps that live in a sandbox well (Text, Mail,
Chats, Videos, Music, Photos, Calculator, Calendar, Reader, Remote: `installer/flatpak/apps.tsv`)
are Flatpaks from its Flatpak channel (`enzimos-mobile`, `https://mobile-flatpak.enzim.dev`, branch
`alpha`) and update in Store; the system's own apps (Files, Terminal, Task Manager, Store, the
browser) stay packages. Apps from elsewhere come from Flathub through Store.

**Decoder confinement.** Build and deploy with the services, or use
`tools/dev/build_confine.sh` and `tools/dev/deploy_confine.sh` alone. Run
`tools/dev/test_confine.sh` with ENZ_DEVICE set for a disposable negative test as enzimos.
Add `--flatpak` to test the guard and missing-library failure with the installed Photos runtime.
The test-only executable is never in the release allowlist.

**The enzim apps as Flatpaks:**
Photos and Messages require the service build and host `patchelf`. Photos also needs
ImageMagick and LibRaw in the build phone's chroot. Run `tools/dev/setup_toolchain.sh`
after installing them. Refresh the sysroot and rebuild the Flatpak when updating those
packages. The two private image tools use their own matching Arch loader and libraries
under /app/libexec/photo-codecs because the runtime libc can be older. Only those tools
use this directory. For libxml2 and libaom the packager reuses matching platform SONAMEs,
so libxml2 loads the platform's ICU data. Keep the Arch libheif and libde265 for HEVC.
The app itself and FFmpeg still use the platform runtime.

After a runtime or sysroot refresh, test the installed Photos Flatpak with a scratch library.
Check both thumbnails and full views for JPEG, HEIC, camera RAW and video. Exercise the
ImageMagick fallback separately because an in-process decoder may handle the same input.
For example, with a disposable HEIC in a readable directory, run as the apps user:

```sh
flatpak run --user --nofilesystem=host:reset --filesystem="$samples:ro" \
  --command=/app/bin/enzimos-confine dev.enzim.Photos \
  "$samples/test.heic" - - /usr/bin/magick "HEIC:$samples/test.heic[0]" \
  -thumbnail 128x128 -depth 8 PNG:- > "$samples/thumb.png"
```

Check the output PNG and repeat with AVIF, JXL, PSD, PSB and TGA inputs.

1. Build them for the phone (`tools/dev/build_enzui_app.sh <app>`), then
   `tools/flatpak/build_apps.sh [app…]` → `build/flatpak-apps/repo` (unsigned, aarch64, `alpha`).
   Nothing compiles in a Flatpak SDK: the phone build (glibc 2.38) goes on
   `org.freedesktop.Platform` 25.08 with what the runtime lacks bundled from the sysroot
   (`tools/flatpak/bundle_libs.py`, which refuses a library needing a newer glibc), the hardware
   video decoder for Videos, Music and Photos, the phone's desktop entry and icon, and the app's
   AppStream data under its phone id (`tools/flatpak/phone_metainfo.py`). The aarch64 runtime is
   only read: `tools/flatpak/build_apps.sh --setup` installs it in `/build/mobile/flatpak-host`.
2. A new app: its id in `deploy/approved-apps.json` and a listing in `apps/apps.json` of the release
   checkout (`release/enzimos-mobile-flatpak-repo`, with `apps/listings/<id>/icon.png`), and the
   approval file installed on the receiver (`/etc/enzimos-mobile-flatpak/approved-apps.json`).
3. `ENZ_MOBILE_FLATPAK_KEY=<key dir> tools/release/publish_flatpak.sh build/flatpak-apps/repo <id>…`
   signs and publishes them.
On the phone `enzimos-flatpak-apps` (in `enzimos-mobile-flatpak`; the installer and every system update
run it) installs them for the apps' user and moves each app's data into `~/.var/app/<id>`, then
removes its package. In a sandbox the apps keep the phone's look through the Settings portal (the
shell serves enzUI's theme and GNOME's window buttons there), use the Secret Service directly when
it is visible to them (their stored passwords stay), and are told apart by `phoned` by their
Flatpak id and the remote they came from.

**Flatpak on Android kernels** (`enzimos-mobile-flatpak`, which replaces Arch's `bubblewrap`): these
kernels (4.19 here) have no user, PID or IPC namespaces, and the Linux system is a chroot.
- `tools/bwrap/build.sh`: bubblewrap with `0001-android-kernels.patch`: shares the host's PID / IPC
  namespaces when the kernel has none, enters the sandbox by chroot where pivot_root fails, and,
  installed setuid root, sets the sandbox up as root with every filesystem operation as the caller
  (setfsuid / setfsgid: no option reaches what the caller couldn't) and runs the program as the
  caller with no capabilities and no_new_privs; sources given as `/proc/self/fd/N` (the runtime,
  as flatpak passes it) are resolved before the new mount namespace.
- `tools/flatpak/statx-mntid.c`: Flatpak (libglnx) needs statx's mount ID (Linux 5.8); preloaded
  (`/etc/ld.so.preload`), it fills it in from `/proc/self/fdinfo` (glibc's statx and
  `syscall(__NR_statx)` alike).
- The chroot's root is a mount of its own with setuid allowed (Magisk module `service.sh`, the
  shell's launcher, the installer: `mount -o rbind` then `remount,bind,suid`); Arch's default
  accounts (root, alarm) are locked first (`enzimos-mobile-shell`). Store and `flatpak` run without
  no_new_privs (`enzimos-app-launch`); every other app keeps it.
- Flatpak's per-user D-Bus services (session helper, portal, document portal) run as the apps'
  user on the shell's (root's) session bus: overrides in `/usr/local/share/dbus-1/services`
  (`tools/flatpak/as-apps-user`).

1. Build everything from committed sources (as for an install: app, shell, services, apps,
   `build/wpe`, `build/gpu`).
2. `tools/release/build_packages.sh` → `build/packages`: one package per part
   (`enzimos-mobile-shell`, `enzimos-phone`, `enzimos-mobile-android`, `enzimos-mobile-gpu`,
   `enzimos-mobile-media`, `enzim-wpewebkit`, `enzim-<app>` for the apps that aren't Flatpaks) and `enzimos-mobile-system`, which depends on them
   all and on `installer/packages.txt`. A package whose files are unchanged since the last release
   (`release/mobile-packages.tsv`) keeps its version and published file; others get
   `<upstream version>.<UTC yyyymmddHHMM>`. Packed here, not by makepkg: no build-machine details in
   them, and the same files make the same package.
3. `ENZ_MOBILE_PACMAN_KEY=<key dir> tools/release/publish_packages.sh` (the release operator's key:
   `gnupg/`, `passphrase`, `fingerprint`, never in a repository): refuses
   packages whose programs need a library Arch Linux ARM no longer has (`tools/release/check_libs.py`; without an
   argument it checks the published release, worth running now and then), signs the packages and databases,
   bundles a snapshot against the receiver's current release (unchanged packages aren't sent again),
   publishes it as a GitHub Release (the repo's workflow delivers it) and waits until the live
   database lists it. Commit the updated `release/mobile-packages.tsv`.

On the phone: Settings → System update, or `enzimos-update check | start | status | finish` as root
(`installer/update/enzimos-update`, in `enzimos-mobile-shell`). The Android app and Magisk module
(`enzimos-mobile-android`, in `/opt/enzimos-mobile/android`) are installed by `finish` through Android's own
`pm` and `magisk` (out of the chroot through `/proc/1/root`), then the phone restarts.

## Logs

- enzimos-mobile: `/data/local/tmp/enzimos-mobile.log` (`.prev.log` = the previous compositor session)
- compositor: `adb logcat -s RustStdoutStderr CompositorActivity`
- boot service: `/data/local/tmp/enzimos-boot.log`

## Docs to keep current

`docs/CHANGELOG.md` (one line per user-visible change) and `docs/KNOWN_ISSUES.md`.
