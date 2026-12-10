# Installing enzUI Mobile OS on a phone

enzUI runs on top of a rooted **LineageOS** (or AOSP-based) phone. Android stays underneath (radio,
drivers, Android apps); enzUI becomes the home screen, dialer, SMS app and system UI.

> Developer preview. Back up the phone first. Tested on two phones: Xiaomi Mi 10T Pro (Snapdragon 865,
> Adreno 650, Android 16) and Pixel 6 Pro (Google Tensor, Mali-G78, Android 17; MaliSX2). The shell lays out at the screen's size, scaled by Android's density
> (1080 × 2400 at 3× is 360 × 800 dp); other screen sizes were tried only with `wm size` on that phone.

## 1. What you need

- A phone with **Android 15, 16 or 17**: **LineageOS 22.x**, **23.x** or **24.x**, installed following
  LineageOS's guide for it, including its step that puts the phone on a given stock Android version
  first (a Pixel: Google's factory image of that version). These are the versions enzUI is tested on;
  the installer warns on any other and goes on.
  A **Qualcomm Snapdragon** phone: the shell draws with Vulkan through Mesa's Turnip driver
  (Adreno 6xx / 7xx are the likely ones to work; others fall back to a slow software driver).
- On the phone: Settings → About phone → tap *Build number* 7 times, then Settings → System →
  Developer options → **USB debugging** and **Rooted debugging** on. Wi-Fi connected.
- **No screen lock** while installing: turn off the PIN, pattern or password. On stock Android:
  Settings → Security → Screen lock → *None*. Already on enzUI (an update or a reinstall): Settings →
  Security → **Android screen lock** → *Remove Android's PIN*. The installer restarts the phone, and
  with a screen lock Android keeps adb locked out after a restart until the PIN is typed on the
  phone, so the install can't carry on by itself. The installer checks this and stops before
  changing anything. Set a PIN again afterwards (Settings → Security: enzUI's Lock Screen PIN, and
  Android's own under *Android screen lock*).
- About **6 GB** free on the phone, and internet on it (it downloads the Linux packages itself).
- A computer with `adb` (Android platform-tools), `curl`, `unzip`, `tar` and `zstd`.

> Trying it without touching your main system: LineageOS's **DSU** (Dynamic System Updates) can boot a
> second, temporary system image. That's how the dev phone runs it.

## 2. Install

```bash
git clone https://github.com/enz1m/enzimos-mobile-installer
cd enzimos-mobile-installer
./installer/install.sh all
```

enzUI itself comes from **enzimOS Mobile's package repository** (`enzimos-mobile`, alpha channel,
aarch64, signed): the phone downloads it like its Linux packages. The installer checks the
repository's signing key against the fingerprint it carries (`E3F3 0813 AD75 A570 5602 23CF D704 3C9C AA48 2C68`).

`all` goes through every step and can be run again: it continues where it stopped. It takes about
30 minutes, most of it the Linux packages. The screen shows one line per action; everything in detail
goes to a log in `build/logs/` (its path is printed at the start and with any error). It first checks
the phone and stops, with what to fix, before changing anything if something is missing.

1. **Phone check**: 64-bit ARM, root / Magisk, free space, no screen lock, internet.
2. **Root**: Magisk, from the phone's own boot image (needs Developer options → *Rooted debugging*). The original is saved on your computer first,
   and it asks before it writes. With *Rooted debugging* the installer also finishes Magisk's setup and
   lets adb use root itself: nothing to tap. Without it, the installer says what to do: open the Magisk
   app once (if it asks for additional setup, tap OK: it restarts the phone) and allow root for "Shell".
   Already rooted with Magisk (before the install)? Not rooted again: the installer only lets adb use it
   (with *Rooted debugging* by itself, else you allow "Shell" in Magisk when it asks). Other root
   (KernelSU, APatch) isn't supported: the enzUI module is a Magisk module.
3. **Linux system** and 4. **Linux packages**: Arch Linux ARM in `/data/local/tmp/chrootarch`
   (packages downloaded on the phone).
5. **Graphics driver**: installs the Vulkan drivers your GPU family can use and keeps the first that passes a real
   GPU test (`enz-vkprobe` runs a compute shader and draws a triangle, and checks every result and every
   pixel). Adreno: Turnip from Arch's Mesa, Turnip from Mesa main, the experimental Banners-Turnip builds
   (Adreno 8xx / 8 Elite, 710-722, 8 Gen 2 with newer firmware, all-Adreno) and an older Mesa 25.0 Turnip;
   Mali: MaliSX2 (an open-source driver on Android's own Mali kernel driver, natively), then the phone's
   own driver through Venus; PowerVR: Mesa's PowerVR driver (it needs the upstream kernel driver, which
   Android kernels don't have); then Lavapipe (software rendering) on every phone. Settings → About
   phone → Graphics shows the driver the shell really draws with. A known GPU tries its likely
   drivers first (`installer/gpu/prefer.tsv`). The install ends with a warning when only software
   rendering, or nothing, worked; what each driver said is in `/opt/enzui/gpu-probe.log`.
6. **enzUI app** and 7. **enzUI shell and apps**: the Android app, its Magisk module, the shell, the
   phone service, the GPU drivers, the apps and on-device AI (`enzui-mobile-ai`: speech recognition
   for voice typing, about 75 MB; docs/AI.md), as packages from the repository (`enzui-mobile` and
   what it depends on). A new install starts with the reference look (`installer/defaults`).
   Most enzim apps (Text, Mail, Chats, Videos, Music, Photos, Calculator, Calendar, Reader, Remote)
   are then installed as Flatpaks from enzimOS Mobile's Flatpak channel, with Flatpak's runtime from
   Flathub the first time (about 1 GB of downloads); they update in Store. Without the network they
   stay as the bundle installed them, and the next system update moves them.
8. A **restart**, then 9. a **final check**. When everything checks out, adb's root is taken back
   (Magisk's grant for "Shell" removed, adb no longer running as root): left in place, any computer
   allowed to debug the phone would have root on it without a prompt. Running the installer again
   asks for it again. Turn off Developer options → *Rooted debugging* and *USB debugging* when you
   don't need them.

Single steps: `./installer/install.sh check` (changes nothing), `root`, `rootfs`, `packages`, `repo`
(only the package repository), `gpu`, `module`, `enzui`, `verify`; options `-s SERIAL`,
`--with-optional` (Firefox, Chromium, GNOME / KDE apps, debug tools), `--local` (this computer's
builds instead of the repository: development), `--dry-run`, `--yes`, `--keep-adb-root` (development
phones: adb keeps root).

**Updates** come over the air: Settings → System update checks enzUI's packages and the Linux system's
together, and **Update now** installs them all (`pacman -Syu` underneath, in the background). When the
shell changed it offers *Restart enzUI*; when the Android app or its Magisk module changed, *Restart to
finish* installs them on Android's side and restarts the phone. From a terminal: `sudo enzui-update
check`, `start`, `status`, `finish`. A phone set up from a computer's builds moves to the repository
with `./installer/install.sh repo` and then `enzui`, `module` and `gpu`.

If your LineageOS has no *Rooted debugging*: root it with the Magisk app (patch the boot image there and
flash it as Magisk's guide says), allow root for "Shell", then run `all`: the root step is skipped.

**Please send back** the output of `check` and `verify` (GPU, LineageOS version, what worked):
that's how the list of working phones grows.

## 3. Building it yourself

Everything builds on an x86_64 Linux computer from the public repos. The phone's chroot is needed
first: the cross toolchain takes its sysroot (libraries and headers) from it.

```sh
# 1. the workspace: this repo and every repo it pins, side by side
mkdir -p ~/enzim_mobile/os
git clone https://github.com/enz1m/enzimos-mobile-installer ~/enzim_mobile/os/enzimos-mobile-installer
cd ~/enzim_mobile/os/enzimos-mobile-installer
tools/workspace.sh

# 2. the phone's Linux system first (root, rootfs, packages); the GPU driver comes with step 5
installer/install.sh check && installer/install.sh root && installer/install.sh rootfs \
  && installer/install.sh packages

# 3. the toolchain: Rust (the shell repo's rust-toolchain.toml) with the aarch64-unknown-linux-gnu
#    target, cargo-ndk, the Android SDK + NDK 27 (the host repo's local.properties), zig, the
#    sysroot (pulled from the phone) and the packages the cross-builds need (in the phone's chroot)
tools/dev/setup_toolchain.sh

# 4. build: the app, the shell, the phone services, the GPU drivers and their probe, the apps
tools/dev/build_app.sh && tools/dev/build_shell.sh && tools/dev/build_services.sh
tools/gpu-probe/build.sh && tools/turnip/cross-build.sh turnip-git main \
  && tools/turnip/cross-build.sh turnip-legacy mesa-25.0.7 && tools/turnip/fetch-banners.sh
tools/venus/build.sh   # the Venus server and client: the phone's own GPU driver when no Mesa driver works
tools/dev/install_wpe.sh build/wpe/wpe-aarch64.tar.zst   # the browser's engine (see below)
for a in $(awk -F'\t' '!/^#/ && NF {print $1}' installer/apps.tsv); do tools/dev/build_enzui_app.sh $a; done
tools/ai/build_service.sh && tools/ai/build_runtimes.sh   # on-device AI (docs/AI.md)

# 5. install what you built (finished steps are skipped), or package it for the repository
installer/install.sh --local all
tools/release/build_packages.sh      # → build/packages (the release operator signs and publishes them:
                                     #   tools/release/publish_packages.sh, docs/DEVELOPMENT.md)
```

On an Adreno 6xx phone Arch's own Turnip fails its test, so the GPU drivers of step 4 matter: the `gpu`
step tries the Turnip builds first, then Venus (the phone's own driver through the Venus server), and
software rendering last. Run `install.sh gpu` again after adding drivers.
`installer/install.sh all` from the checkout also works (it installs this computer's builds).
The browser needs its WPE WebKit engine, cross-built from the enzim-webkit fork (`tools/wpe-cross/`,
hours) into `build/wpe/`, installed into the chroot and the sysroot before the browser builds; without
it, leave the browser out. `tools/turnip/build.sh` builds the Turnip drivers inside
an Arch Linux ARM system instead; `fetch-banners.sh` fetches the experimental glibc builds from
Banners-Turnip (GPL-3.0). Development builds and deploys:
`docs/DEVELOPMENT.md`.

## 4. First boot

- Swipe up from Home's empty area for the App Library, down from the top for Control Center, up from
  the bottom edge to go Home, from a side edge for Back.
- Settings → Security & Lockscreen: set a PIN (enzUI's Lock Screen PIN; Android's own PIN, asked after
  a restart, is under *Android screen lock*).
- Settings → Appearance & Home Screen → Shell style: Classic or Frame.

## 5. Remove it

Magisk → Modules → **enzUI Mobile OS** → Remove, then reboot. `uninstall.sh` re-enables the stock
launcher and apps and gives the SMS role back. The rootfs stays in `/data/local/tmp/chrootarch`.

> **Before deleting the rootfs:** while the module is installed, Android's Pictures, DCIM, Download,
> Documents, Music and Movies are *linked into* the rootfs's home folders (`/root` and the apps' `/home/enzui`), and `rm -rf` would delete your
> photos and downloads. Removing the module unlinks them (its `uninstall.sh` runs `unlink-storage.sh`
> first); otherwise run `/data/adb/modules/enzui-mobile-os/unlink-storage.sh` as root before deleting.

## Troubleshooting

| Symptom | Look at |
| --- | --- |
| The installer stopped | It printed the reason, the log's last lines and the log's path (`build/logs/`). Fix it and run the same command again: it continues where it stopped |
| adb gone after the restart | A screen lock was set: type the PIN on the phone, then run the installer again |
| `fastboot` says *Write to device failed* (installing LineageOS) | A known problem of some USB 3 ports with phone bootloaders: plug the phone into another port, a USB 2 port or a hub, or use another computer |
| Graphics: *Using lavapipe* | No GPU driver passed the test on this phone: enzUI works, drawn in software, slower. What each driver said: `/opt/enzui/gpu-probe.log` |
| Black screen / no shell | `adb shell su -c 'tail /data/local/tmp/phone-shell.log'` (also `.prev.log`) |
| Compositor crash | `adb logcat -s RustStdoutStderr CompositorActivity` |
| Boot service | `/data/local/tmp/enzui-boot.log` |
| Graphics errors | `installer/install.sh gpu` (re-picks the driver; `/data/local/tmp/chrootarch/opt/enzui/gpu.env`) |
| No sound / video | `pacman -Q gst-plugins-good gst-libav pulseaudio` in the chroot |
| pacman can't download | `/etc/pacman.conf`: `DownloadUser` must stay commented (Android only lets its `inet` group use the network) |
