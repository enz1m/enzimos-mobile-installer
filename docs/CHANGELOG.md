# Changelog

What enzimOS Mobile can do, by area. Add one line per user-visible change; newest at the top of each area.

## System and boot
- Android apps stop when you leave them, turn the screen off or lock the phone, as they do on Android. The camera used to stay on.
- Camera opens again after Android's camera service restarted behind it, instead of “A critical unknown error”.
- Web pages render Arabic, CJK and other non-Latin scripts cleanly with Noto fallback fonts while keeping Adwaita Sans for the UI.
- Music, videos, pictures and documents open in their own apps by default, and Files offers the installed Flatpak apps such as Reader. A default you chose stays.
- Flatpak apps can open files you pick outside their own folders again; Reader showed an error instead.
- Back on Home with nothing open ends there. The shell and the compositor kept handing it to each other, which used a processor core until the next swipe up and closed that App Library at once.
- The graphics package works with the current system libraries again. Its fast Adreno and Mali drivers no longer loaded after a system library update, and the phone fell back to a driver that copies every frame. A release is refused now when a program or driver in it needs a library the system doesn't have.
- A computer that wants to debug the phone is approved in the shell: Allow once, Always allow or Don't allow. A request that arrives while the phone is locked waits for the unlock; it used to be refused without a word.
- Settings → Android apps installs microG, on systems that accept its signature.
- Installing an Android app in Settings shows its progress and result, then an Open button, and the app joins the App Library.
- The battery level is right on phones that keep the battery files from apps; it stayed at 50 %.
- The enzimOS app no longer crashes now and then when Android closes and reopens its screen.
- Settings always names the phone's model and Android version; it could show "Phone · Android 15" after a restart.
- Logs and lock files left under the old names are removed at boot.
- Settings, Phone, Clock and the shell's other app windows get the phone's state again after a Flatpak app has opened. The launcher hid the hardware bridge from the whole shell, not only from the app, so these windows showed 0 % battery and Wi-Fi off.
- A new install no longer stops after the Android app step, and it gets none of the links kept for phones moving from the old names.
- The installer and System update call the system enzimOS.
- The system takes the enzimos names: the shell `enzimos-mobile`, the phone service `enzimos-phoned`, the helpers `enzimos-*`, the apps' user `enzimos` and the browser's `enzimweb`, `/etc/enzimos` and `/opt`, `/usr/local/lib` and `/usr/local/share/enzimos-mobile`, the packages `enzimos-mobile-*` (all of it: `enzimos-mobile-system`) and the Magisk module `enzimos-mobile`. The phone's own Flatpak remote is `enzim-mobile` (collection `dev.enzim.MobileApps`). The update that brings them moves the users, folders, settings, the module and the Flatpak apps, and keeps Android's own apps switched off.
- The apps, services and windows use the project's dev.enzim names (`dev.enzim.Files`, the phone service `dev.enzim.Phone1`, the shell's `dev.enzim.Shell1` and `dev.enzim.Share1`), and the apps' programs are `enzim-<app>`. The next system update moves each app's Flatpak, data folders and settings to the new names and removes the old Flatpak.
- Desktop mode follows the desktop's names: `enzimos-shell`, `enzimos-lock` (PAM service `enzimos-lock`) and the compositor in `/opt/enzimos-hyprland`. A compositor installed under the old path keeps working until it is reinstalled.
- With the screen off, the compositor waits for screen, call, USB and Wayland events. The audio bridge sleeps until audio resumes.
- The browser's PDF tools, Photos' external decoders and Chats' incoming video decoder now run without network or session sockets. They stop if confinement fails.
- Power → Emergency opens the empty keypad on a locked phone, including swipe-only locks.
- Settings → Notifications → Emergency alert history opens Android’s saved wireless alerts even when shell notification history is off.
- Android fingerprint prompts stay open for another try when the sensor misses. Lifting a finger inside the sheet no longer triggers Cancel.
- The compositor wakes less often on a still screen and reuses the dock watcher when Android recreates the activity.
- SystemUI stays installed outside Android 17. If status bar or keyguard registration fails, the next boot restores SystemUI and records the fallback in the boot log.
- Android keeps following the shell lock screen when the host app is replaced. Consent dialogs stay visible after unlock, and screen sharing cannot start from a locked prompt.
- USB requests report a denial if the device disconnects or Android cannot grant access.
- A restarted status bar helper clears abandoned prompts. A delayed biometric result cannot dismiss a newer request.
- The status bar, fingerprint listener and privacy indicators share one Android runtime. Idle frame callbacks no longer repaint an unchanged phone screen, and hardware updates wake the bridge as they arrive.
- Press both volume keys together to capture the screen without changing volume. Android app frames close when their last task disappears, including after a crash.
- Android apps and unlocked-device keys follow the shell lock screen. Android verifies the shared PIN on unlock and listens for fingerprints under the shell’s keyguard identity.
- USB access and debugging prompts offer one-time approval. The early boot hook routes Android’s requests to the host when SystemUI is absent.
- Android apps ask before sharing the screen. Cancel returns no token, and sharing grants no permanent access.
- Hold Power for the emergency keypad, lock, restart or power off. Restart and power off ask again.
- A locked SIM asks for its PIN or PUK in the shell and shows remaining attempts when the modem reports them.
- **Desktop mode on a monitor the phone drives itself** (DisplayPort over USB-C, as on the Galaxy S20 FE):
  the enzimOS desktop comes up on a monitor plugged straight into the phone. Android's "Connect to external
  display" question no longer appears: enzUI switches the monitor on itself (and Android remembers not to
  ask for it), and draws the desktop straight into a window of its own on it, with no copy and at the
  monitor's resolution. The phone's screen is the touchpad, as with a DisplayLink dock.
- SystemUI no longer crashes over and over when it starts with a monitor connected: the shell hides
  Android's privacy dot by drawing it clear instead of switching it off.
- The desktop installers (`desktop/displaylink/install_desktop_*.sh`) work on any rooted phone (Magisk's su
  by its path) and add libheif, which the desktop compositor needs and a fresh install lacks.
- Desktop mode: apps opened on the desktop show there again. Apps that draw into the buffers the compositor lends
  them (all of enzUI's, since lent buffers came) never reached the desktop: their frames are now read from those
  buffers once the app's GPU has finished drawing them.
- Desktop mode shows the enzimOS wallpaper again (the desktop's Settings choice): the wallpaper worker is
  installed with the shell even without the live wallpapers' scenes, and the fallback is an enzimOS still
  instead of a retired picture. Updating the desktop shell works while it runs, and the desktop
  compositor builds at the shell's current pins (an upstream fix already in them is no longer patched in).
- **Store opens after the app's move to `dev.enzim.mobile`**: the session bus, PulseAudio, the
  portals and enzimos-phoned outlive the shell and kept the old package's shared folder (deleted with
  it): Store, which starts through the session bus for Flatpak, found no compositor. Each shell start
  now stops the Linux processes whose `/androidcache` isn't the shared folder, and they start again.
- **Sound after PulseAudio is stopped**: its microphone FIFOs left behind kept a new PulseAudio from
  starting (no sound at all); they are removed before it starts and made again.
- **The Android app is `dev.enzim.mobile`, release-signed**: it was `com.example.compositorapp` with
  the debug key. Updating moves it: the update (or the installer) sets the old app's settings aside
  (alarms, reminders, scheduled texts, sounds), and at the restart the module's boot script removes
  the old app and gives them to the new one, which sets its alarms again; roles (home, phone, SMS,
  browser) and permissions go to the new app as at every boot. CalDAV / CardDAV accounts stay (the
  new app is their authenticator too). Its name in Android is "enzimOS".
- **The enzim icon theme**: the desktop's file, folder, place and app icons are the phone's icon
  theme too (`/usr/share/icons/enzim`, the GSettings default; `installer/icon-theme`, copied from
  the icon repository by `tools/sync_icon_theme.sh`). Files draws its folders and file types with
  it, and Home takes an app's icon from it first, as the desktop does.
- **Pending system updates are announced**: the shell looks twice a day (first ten minutes after it
  starts) and posts "System update available" once per set of enzUI / Linux updates; it opens
  Settings → System update. Apps update in Store and aren't announced here.
- **The accessibility bus admits the apps**: it runs as the apps' user (its configuration lets only
  its owner and root in), so the apps and Flatpak's sandboxes reach it, and the shell still does.
- **GTK apps' icons in Flatpak**: the settings portal gives GNOME's interface keys (Adwaita icons
  and cursor); GTK had asked for a "gnome" icon theme no runtime has and showed placeholders.
- **Child processes are reaped again on Android kernels with half of pidfd**: kernels that carry
  `pidfd_open` but not `waitid(P_PIDFD)` made GLib lose every child's exit (status -1: Flatpak's
  Spawn portal always failed). The kernel shim (`enzimos-mobile-flatpak`) reports `pidfd_open` as
  missing there, as on kernels before 5.3; newer kernels are left alone.
- **Flatpak apps on the GPU, with the desktop's portals**: on Adreno phones Store's apps draw with
  Turnip through `org.freedesktop.Platform.GL.enzimos-turnip`, a GL extension from enzimOS Mobile's
  Flatpak channel that the launcher installs for every runtime branch in use (Flathub's Mesa can't
  reach a KGSL GPU). The document portal (files shared with a sandbox) and the settings portal
  (dark style, accent, fonts) work in the sandboxes too: FUSE opens for the user, and bubblewrap
  sets a sandbox up as the user with only the capabilities it needs.
- **Flatpak apps run**: apps from Flathub (Store) work on the phone's kernel, which has none of the
  namespaces Flatpak needs from it: bubblewrap patched for Android kernels (`enzimos-mobile-flatpak`,
  setuid, the sandbox set up with the user's own file permissions) and statx's mount ID filled in
  for kernels before 5.8. Store's apps show on Home and run as the ordinary user. Settings → System
  update covers the system; the enzim apps move to Store as Flatpaks (until then their updates come
  with the system's, and Settings says so).
- **Updates over the air**: enzUI, its apps, drivers and Android app are packages in enzimOS
  Mobile's signed repository (`enzimos-mobile`, alpha). The installer installs them from there, and
  Settings → System update updates enzUI and the Linux system together (*Update now*, in the
  background), then offers *Restart enzUI* or, when the Android app changed, *Restart to finish*
  (installs it on Android's side and restarts the phone). Folders the installer had unpacked with
  its builder's uid (owned by the chroot's `alarm` user) are root's again.
- **Canvas drawn with the GPU in the browser**: a page's `<canvas>` was painted by Skia on the CPU
  (a full-screen animated canvas: 3–7 fps, a whole core); the engine now draws it with the GPU and
  passes the frames to its GPU process as DMA-BUFs (Adreno ~60 fps, Mali ~38 fps). The engine update
  also brings upstream security fixes.
- **YouTube up to 4K60 in the browser**: on phones the browser kept YouTube to H.264 at 30 fps
  (hiding VP9, AV1 and higher frame rates, from when no hardware decoder reached WebKit), so it
  offered 720p at most. A codec now stays offered when the phone decodes it in hardware (WebKit
  reports it power efficient): VP9 on Tensor and Snapdragon, so 1080p60 and 2160p60 play with no
  dropped frames (~1.2 cores on Tensor, ~1.7 on Snapdragon, decoding or not). Without a hardware
  decoder the old rule holds. HDR and 10-bit VP9 aren't offered (no decoder here outputs them),
  and the hardware decoders' caps name their 8-bit profiles, so such a stream elsewhere goes to a
  software decoder instead of stalling.
- **Muted video at full frame rate**: a playing video (a muted autoplay, a feed's clip) kept the
  page under the idle frame cap, 30 fps, since WebKit's only playing-media signal is audio. A
  page script now tells the browser while a video plays: 1080p60 muted, ~30 → 60 fps on screen.
- **60 fps video plays at 60 fps in the browser**: frames went through WebKit, the browser and the
  compositor one at a time, each waiting for the previous step. Three waits are gone: the browser
  acknowledges a WebKit frame when it arrives (WebKit draws the next one meanwhile, not after the
  browser's whole draw); an app on lent buffers hands the compositor its frame's sync file, which
  the compositor's GPU waits for, instead of waiting for its own GPU before each present (Snapdragon);
  and on Venus a fence WebKit's GPU process exports for every frame is no longer the CPU's wait for
  the GPU (Mali: tools/venus/mesa-patches/0006). A page playing audio also draws past the idle frame
  cap (`ICED_IDLE_FPS`). 1080p60: Tensor ~40 → ~57 fps, Snapdragon ~51 → 60 fps on screen.
- **Windows go to the compositor without a copy on Snapdragon phones**: Qualcomm's Android drivers
  import no Linux dma-buf (EGL and Vulkan take only AHardwareBuffers), so every app presented
  through Mesa's software path, a whole-window copy per frame, uploaded again by the compositor. The
  compositor now lends window buffers: it allocates a swapchain's buffers as linear AHardwareBuffers
  and hands out their dma-bufs on `enzim-buffers` (next to the Wayland socket); our Mesa builds
  (tools/mesa-wsi-patches, named by `ENZIM_BUFFER_LENDER` in gpu.env) make the swapchain images on
  them, and the compositor samples them in place. A present waits for the GPU first (this kernel
  attaches no fence to a dma-buf), as the software path did. Mesa builds without the patch (Flatpak
  runtimes, the legacy Turnip) present as before.
- **The browser hands its window to the compositor without a copy on Mali phones**: it presented
  through Mesa's software path (`MESA_VK_WSI_DEBUG=sw`), a whole-window copy into shared memory per
  frame, which the compositor then uploaded again. On Venus it now presents dma-bufs, and the
  compositor samples them in place through EGL (Arm's driver imports dma-bufs though Android's EGL
  loader doesn't list it), without its re-import passes. Needed: the Venus server backs any shareable
  memory with an AHardwareBuffer where Arm's driver exports no dma-buf (Mesa's WSI probes such a
  buffer at swapchain creation and hung), and Mesa's WSI no longer fails on an already signaled sync
  file (tools/venus/mesa-patches/0004). 1080p30 video in the browser: ~72 % of a core across the
  browser's processes and the compositor (was ~95 %); the browser's UI process ~21 % (was ~37 %).
- **Hardware video decoding on Google Tensor**: a GStreamer element of our own
  (installer/media/gst-mfc, `mfcdec`) drives Samsung's MFC through its downstream V4L2 driver
  (DMA-BUF-only queues, which GStreamer's own V4L2 decoders can't use): H.264, HEVC (8-bit), VP9
  (profile 0) and VP8. In the browser its pictures go to WebKit's GPU process as DMA-BUFs, without a
  copy; before, every frame was decoded in software and converted to RGB on the CPU. 1080p in the
  browser on a Tensor phone: 30 fps on screen for 30 fps video (was ~19), the web process ~12 % of a
  core (was 90–155 %). The launchers give the apps' users the decoder node: an ACL, or where the
  device filesystem has none (Tensor phones'), the node's Android group, which owns the codec nodes only.
- **The browser paints pages on the GPU on Mali phones**: WebKit's GPU process draws into buffers the
  browser's window shows without copies, which needs GL that shares them (dma-bufs); MaliSX2's GL
  doesn't, so where MaliSX2 is the driver the installer also tests Venus and names it for the browser
  (`/opt/enzimos-mobile/gpu-share.env`, its launcher). Venus gained what that takes: the Venus server makes
  shareable images on Android buffers where Arm's driver exports no dma-buf, imports dma-bufs a client
  sends it, and the client emulates sync-file semaphores (a third patch in `tools/venus/mesa-patches`).
  On a Mali-G78, scrolling a Wikipedia article: ~35 → ~78 fps, the web process ~70 % → ~38 % of a core.
- **Faster Venus** (the phone's own GPU driver, the fallback where Turnip doesn't work): GPU results
  the CPU reads back (every frame of every app) now come from cached memory instead of uncached, through
  our build of Mesa's Venus client (two small patches, `tools/venus/mesa-patches`) and the Venus server;
  on Qualcomm drivers the server also turns image copies into blits (their copies allocate GPU memory
  every time). On an Adreno 650, during Home's page swipe: frames ~21.5 → ~14.3 ms apart (~46 → ~70 fps;
  Turnip ~12.1 ms).
- **Cheaper frame uploads**: the compositor copies each app frame into a linear, uncached Android
  buffer the GPU samples directly, instead of the GL driver's upload (which converted every frame to
  its own layout on the CPU). On an Adreno 650, during Home's page swipe: the compositor's main thread
  ~7.0 → ~5.5 ms a frame, frames ~13.0 → ~12.1 ms apart.
- **The phone's own GPU driver as a fallback**: where no Mesa driver (Turnip) works, Linux apps now use
  the phone's Android Vulkan driver through Mesa's Venus and a Venus server outside the chroot
  (virglrenderer, our fork: mappable memory through AHardwareBuffers), before falling back to software
  rendering. On an Adreno 650: Home's page swipe at ~42 fps (Turnip ~80, software ~12).
- **Public repos**: the phone shell (`enzimos-mobile-shell`), the Android host (`enzimos-mobile-host`)
  and this installer are separate repos; the forks and apps carry their phone changes on
  `enzimos-mobile` branches, each pinning the others, and `tools/workspace.sh` checks out the commits
  `workspace.tsv` pins. The dev scripts no longer default to one phone's address (`ENZ_DEVICE`).
- **A swipe up closes the Control Center from anywhere on it**: with the notifications under the
  controls only the thin strip at the very bottom closed it. When the page is scrolled to its end
  (or fits on the screen), a swipe or flick up anywhere closes it; while there is more to scroll it
  scrolls, and the bottom strip still closes it.
- **Control Center follows the finger from the top edge**: a pull from the very top jumped the Control
  Center open (Android took the swipe for its own status bar and cancelled the shell's touch); it now
  follows the finger as a pull on Home does, and a second pull right after works too. Android's own
  status bar, which it shows for a moment on such a pull, no longer appears as a faded band over the
  top bar (it is made fully clear; set up by the app's shell launch, so after a reinstall too).
- **Lock screen without a PIN opens only with a flick up from the bottom**: a touch anywhere (or on
  the lock button) unlocked it, so a stray finger or a pocket did; it now only nudges
  "Swipe up to unlock". With a PIN a tap still brings up the keypad; tapping a notification still opens it.
- **Notification controls**: a long press on a notification (lock screen, notification center, Home)
  opens its options, as on Android / iOS: Mute for 1 hour or for today (no banner, off the lock screen,
  still listed), keep it off the lock screen, turn off its category (Android's channel), turn off the
  whole app, or open its settings. Android's own notices with an action (screen lock, wireless debugging)
  now open. Settings → Notifications lists every app that has sent one, each with
  its own page: allowed, lock screen, banners, the mute, and its categories. Turning an Android app
  off also takes its notification permission in Android (no sound or vibration either). The lock
  screen shows what Android's does: silent and minimised notifications stay off it (a switch brings
  them back), and "+N more" counts only what belongs there.
- **One shell at a time**: when the app was started twice in quick succession (a deploy; boot and its
  watchdog), a second shell supervisor could keep running, with two shells side by side: one of them
  still "locked" sent every app that opened back to Home, and the first screen-off didn't lock. A
  supervisor that isn't the latest now exits, and two launches at the same moment (the app restarted
  with SystemUI) take turns instead of each starting a shell.
- **Screen scale follows the phone**: the scale (dp → pixels) was fixed at 3×; it now follows
  Android's screen density, rounded to a whole number (a 720-pixel phone gets 2×, a 1080-pixel one 3×,
  a 1440-pixel one 4×), and Settings → Display → Scale picks 2×, 3× or 4× where that leaves the
  screen a phone's width (300–600 dp). It changes at once, without a restart; Android apps shown in
  the shell get the phone's real density instead of a fixed 440 dpi.
- **Camera cutout at any scale**: the status bar keeps clear of the punch-hole at every scale (it was
  converted to dp at a fixed 3×, so at 2× the clock ran into the camera); the cutout is still
  Android's own (DisplayCutout), and a hole on the right side is now kept clear too.
- **Lock screen notifications**: an open stack stays above the unlock row and scrolls there (it ran
  off the bottom of the screen); stacks fold again each time the phone locks, and the list starts
  at its top; dragging over the cards scrolls them instead of counting as the tap that unlocks.
  Arriving cards animate at ~48 fps instead of ~28 with a stall at the start: the frames start as
  the cards are first drawn, the cards' glass blurs the wallpaper once instead of per card per
  frame, and a card drops in inside its own space (it was drawn over the card below).
- **A pull from the very top edge opens Control Center again after the Android PIN is removed**
  while the phone runs (Settings → Security, or Android's own screen): Android's swipe keyguard
  stayed up behind the shell, and after the next screen-off SystemUI's shade window kept focus and
  took the top 39 dp of every touch until a reboot. The app now dismisses a keyguard that has no
  PIN behind it on every wake (as the boot service does at boot).
- **Control Center with the notifications below**: a swipe up that starts on the lowest card
  scrolls the list (the close zone was the bottom 120 dp, which covered that card; now only the
  handle strip under the list).
- Settings → Display → **Colour**: colour inversion, colour correction (green / red / blue weak,
  greyscale) and Extra dim where Android has it: Android's colour transforms, applied by
  SurfaceFlinger to the whole screen, the shell included. Settings → Security → **Location**
  (Android's switch, Android 11+).
- **Settings → System**: Date & time (automatic time and time zone, a time-zone search, 24-hour time,
  moved here from Display), Languages & input (QWERTY / QWERTZ / AZERTY keyboard, key vibration),
  Storage (what uses the space, removing downloaded Linux packages), Backup (Seedvault), System
  update (Android / LineageOS / security patch; a check for Linux package updates, installed in
  Terminal), Reset options (enzUI settings to defaults, keeping Home, apps, PIN and files), Developer
  options (USB debugging, stay awake, show taps, pointer location, Android's animation scale).
  **Network**: Private DNS, Data Saver, NFC; Hotspot & tethering, VPN and Cast open Android's screens.
  **Display**: refresh rate (the panel's top rate, up to 144 Hz), always-on display, double-tap and
  lift to wake, screen saver. The compositor reads and changes only an allow-listed set of Android
  settings (`hardware_bridge/system_settings.rs`), each value checked. Every row is general Android:
  Android's screens are found by standard intent, device features asked of Android (always-on
  display, lift sensor, screen savers, time detectors), and a setting that doesn't come back hides
  its row. **Android's system updates are turned off** (installer, and once per phone at boot) until
  one has been tested with enzUI.
- **The shell lays out at the screen's real size** instead of a fixed 360 × 800 dp (`shell/src/screen.rs`,
  from the Home window the compositor configures): a phone with another screen gets its dock, edges
  and pages in place (checked at 360 × 780 and 420 × 900 dp). About and Battery show the real
  display and GPU (they said "Adreno 650" and "1080 × 2400" on any phone).
- Settings → Battery → **Battery percentage** in the status bar; Settings → Display → **24-hour time**
  (Android's setting, which every clock follows).
- **Saved passwords are encrypted: oo7 replaces gnome-keyring** (as on the PC's enzimOS). Mail, Chats
  and the browser keep their passwords in oo7's encrypted keyring, unlocked without a prompt with a
  random password that Android's credential-encrypted storage holds (opened by the PIN after a
  reboot; the PIN itself is never kept). The shell starts it as `enzimos` once Android is unlocked
  (`enzimos-secrets`); the browser and desktop mode get their own. gnome-keyring's plain-text,
  empty-password keyrings are moved over and deleted (`install.sh packages` removes gnome-keyring).
- **Terminal and Store run as the ordinary user too; `sudo` asks on screen.** Terminal's shell is
  `enzimos`'s; `sudo <command>` (`enzimos-sudo`, `/usr/local/bin/sudo`) shows the command and the app that
  asks in a full-screen prompt ("Run as administrator" / "Cancel", every time, never while locked or
  in a call), and only then the phone service runs it as root on the same terminal (Ctrl-C passed on,
  exit status returned). Store installs into the user's own Flatpak installation (Flathub added from
  root's on its first start). The hardware bridge refuses uid 5900 (only root and the app); `phoned`
  checks that the prompts come from the real system UI. Files: a shared folder's trash is its hidden
  `.Trash-5900` and the Trash page lists it; trashed folders can be deleted for good.
- **The apps run as an ordinary user** (`enzimos`, uid 5900) instead of root (docs/SECURITY.md): Files,
  Photos, Music, Video, Reader, Text, Mail, Chats, Calendar, Calculator, Task Manager and Remote start
  through `enzimos-app-launch` (their `.desktop` Exec): no capabilities, `no_new_privs`, their own home
  (`/home/enzimos`, the shared folders bound from the folder behind Android's FUSE view) and no reach to
  the hardware bridge. A bug in an app's parsers is no longer root on the phone. Terminal and Store
  keep root; the browser runs as `enzimweb` as before. Way back: `/etc/enzimos/apps-as-root`. Also: the
  compositor's shared folder is sticky, and `phoned` trusts the system UI only as root.
- **Security groundwork** (docs/SECURITY.md): the installer takes adb's root back after a finished
  install (`--keep-adb-root` keeps it on dev phones); it creates the ordinary user `enzimos` (uid 5900;
  readproc, inet, media_rw) that the shell is to run as; measured what an ordinary user can reach
  (shared storage only through `/data/media/0`, not FUSE).
- Installer: web pages get real fonts (`ttf-croscore`: serif, and Arial / Times / Courier stand-ins)
  without changing the UI font (`installer/fonts`); a fresh install drew pages' serif text in Adwaita
  Mono.
- Settings → Network & Internet → the connected network's details: **Randomized MAC address** (Android's
  Wi-Fi Privacy setting): a random address for this network (Android's default) or the phone's own (a
  router's address reservation or MAC filter needs it). Changing it reconnects (`EnzWifiRoot`, root;
  bridge `set_wifi_mac_random`, the details' Privacy entry).
- Every hardware-bridge command checked on Android 16 against Android's own state: two had changed
  under it and are fixed (ringer mode: `cmd audio set-ringer-mode`; mobile data: per-SIM on Android 16,
  read back from telephony, and with no data SIM chosen the SMS SIM becomes it).
- Runs on **Android 16** (LineageOS 23.2): a clean install with `installer/install.sh all` (main system
  and the DSU) passes every step and check as on Android 15.
  The installer's root step grants adb's shell root itself when Rooted debugging is on (a fresh
  Android 16 Magisk refused it with no prompt) and waits for Magisk's one-time setup.
- Settings → Security → **Android screen lock**: shows whether Android has a PIN, pattern or password
  and removes a PIN (asked for, checked by Android, sent to the root helper on stdin, never a command
  line). Android's own Settings app is hidden behind the shell, so there was no way to turn it off,
  and the installer needs it off (after a reboot Android keeps adb locked until the PIN is typed).
- Installing: the `gpu` step tries every driver that can work on the phone's GPU family with a real GPU
  test, not a device listing (`enzimos-vkprobe`, `tools/gpu-probe`: a compute shader run and checked), in
  the order `installer/gpu/prefer.tsv` gives a known GPU, then the rest of `installer/gpu/drivers.tsv`,
  then Lavapipe. New drivers: Turnip from Mesa main and a Mesa 25.0 Turnip (cross-built,
  `tools/turnip/cross-build.sh`), the Banners-Turnip glibc builds for Adreno 8xx, 710-722, 8 Gen 2 One UI
  and all-Adreno (`tools/turnip/fetch-banners.sh`), Mesa PanVK and PowerVR on Mali / PowerVR phones.
  The install ends with a warning when only software rendering (or nothing) worked. A new install starts
  with the reference look (`installer/defaults`: theme, desktop theme, shell settings; an existing setup is
  kept). Found by a clean install (stock LineageOS + Magisk, nothing left of an earlier install) and
  fixed:
  - Magisk's root prompt for the app, unanswered during the install's reboot, was stored as "deny": a
    blank screen with nothing started. The `module` step now grants it; `verify` checks it.
  - a fresh install runs the app as priv_app, whose data is privapp_data_file: SELinux refused the
    Wayland socket and the pipes (sepolicy.rule allows them now).
  - pacman's free-space check fails in a chroot ("could not determine cachedir mount point"): off.
  - systemd-sysusers fails on 4.19 kernels, so packages' system users (avahi, polkitd, rtkit …) were
    never made: `installer/sysusers-fallback.sh` makes them from sysusers.d.
  - Turnip's package was unpacked from its .sig file, and Mesa 26's manifest names (no .aarch64)
    broke the paths: the newest non-.sig file, one manifest name.
  - Arch's kernel and firmware (~1 GB, useless in a chroot; their initramfs hook failed) are removed.
  - the bundle's rootfs unpack ran tar without the chroot's PATH (no zstd).
  Arch's Turnip 26.3.1 finds no GPU on phones whose kernel also has an msm DRM render node (it gives up
  on /dev/dri/renderD128 instead of trying KGSL): the next driver in the list takes over.
- **Demo mode for screen recordings** (`tools/dev/demo.sh on|off`, takes with `tools/dev/demo_take.sh`):
  while `<shared>/demo-mode` exists, the bridge serves made-up calls, texts, contacts and notifications
  (`tools/dev/demo/demo-data.json`, times relative to when it was switched on). It also:
  - swallows calls, texts and mark-read;
  - shows generic SIM names, carrier, number, Wi-Fi name, Bluetooth device name and time zone;
  - shows a fixed London weather widget;
  - drops Linux notifications in the shell;
  - starts apps with a scratch data / state / cache (config, so the theme, kept).
  The phone's own data is never touched.
- Fixed a black screen (status bar only) after a reboot: the activity starts as HOME before the first
  unlock, and the Android lock wallpaper flag was read from credential-encrypted prefs, which threw in
  `onCreate`. The flag now lives in device-protected storage, and a failure never stops start-up.
- **Boot into the enzUI lock screen**, not Android's: the shared folder (sockets, pipes, icons, snapshots) moved
  to device-protected storage, so the compositor and the shell run before the first unlock after a reboot (in
  credential storage it didn't exist yet: a black screen after the PIN). The lock screen then asks for
  Android's PIN ("Enter your PIN to unlock after restart"; any length with the ✓ key; enzUI's own PIN goes at
  once) and unlocks Android with it (`EnzUnlockRoot`, root, `verifyCredential`); fingerprint works from the
  next lock on, as on Android. The module no longer runs `wm dismiss-keyguard` when an Android PIN is set
  (it raised Android's PIN bouncer over ours). `deploy_app.sh` stops when `adb install` fails (e.g. /data
  nearly full) instead of restarting the old APK.
- Installing: a prebuilt **dev-preview bundle** (`tools/release/make_bundle.sh` → `build/release/enzui-<version>.tar`:
  the installer, the APK and module, the shell, services, apps, browser runtime) installs with one command,
  `./installer/install.sh all`, resumable. New steps: `root` (Magisk from a clean LineageOS with Rooted
  debugging: the phone's own boot image patched by Magisk's script, backed up first, written after asking) and
  `gpu` (detects the Adreno, keeps the first Vulkan driver that works — Turnip, Turnip from Mesa main, Lavapipe —
  in `/opt/enzimos-mobile/gpu.env`, which the shell launcher and the desktop session read). Fixed: a comment in the
  `packages` step ran `pacman -Scc` on the installing computer.
- The folder the phone shares with Linux (its sockets, audio / camera pipes, the desktop frame, icons) moved out of
  the app's cache folder, which Android empties when storage runs low: on a nearly full phone the compositor's
  sockets were deleted and the phone's UI stayed black after the next shell restart.
- Android's own lock screen (locked under the shell's; it can show for a split second on a rare sluggish wake) is
  all but empty: black wallpaper (set once by the app), no notifications, media, wallet / device controls or weather
  on it (service.sh; uninstall.sh restores the defaults). The shell's lock screen and notifications are unaffected.
- Desktop mode: GTK apps (GNOME Weather …) no longer show desktop window buttons on the phone after the dock was
  pulled: the session's cleanup removes its launch FIFO, and the shell counts a desktop as running only while its
  display answers (a leftover FIFO had switched GTK apps to desktop buttons at every shell start).
- Desktop mode: the monitor stays dark while the desktop starts instead of showing the phone's UI for a second.
- Desktop mode: several Android apps at once on the desktop (up to four), each in its own window; opening one
  again brings its window forward; they open on the monitor while the phone is locked.
- Desktop mode: the desktop's wallpaper follows its Settings, live wallpapers (Enzwall) too.
- Desktop mode: the desktop shell's volume control and sounds work; apps on the desktop play on the dock's
  speakers (Android's USB output).
- Desktop mode: screenshots and screen recording from the desktop (Ctrl+Alt+P), saved in the phone's
  Pictures/Screenshots and Videos/Screencasts.
- Desktop mode: the desktop has a lock screen, opened with the phone's PIN; locking the phone locks it, and so do
  Ctrl+Alt+L and the shell's Lock. The monitor keeps its picture while the phone's screen is off (it went black).
- Desktop mode: the desktop shell's key commands work (they never arrived: the compositor's event socket path was
  one byte too long), and its own notification centre and banners show the phone's notifications.
- Desktop mode: the desktop has its own theme (the phone's colours, desktop sizing): the phone's apps on the
  monitor drop their touch-sized controls and get minimize / maximize / close back (GTK / Qt apps too); the
  desktop shell's Search works (Alt+Space, the phone's Android apps listed too), starting the phone's own apps;
  Files on the desktop shows the phone's folders and no longer opens on a folder that has gone.
- Desktop mode: a click on a notification banner on the desktop opens it (as a tap on the phone's banner); the
  monitor keeps going while the phone's screen is off (it froze on the last frame); the dock is found again after a
  compositor restart (a root command's fork could deadlock its watcher).
- Notifications of a hibernated app open the app again (a tap only focused its snapshot card).
- Desktop mode: apps coming back from the desktop redraw at phone size right away (one suspended before that kept
  a desktop-shaped switcher card); quick desktop-mode toggles no longer start two desktop shells (two bars).
- Desktop mode: during a call the monitor shows "On a call" over the dimmed desktop instead of a frozen frame.
- Home Screen: the page slide and the single-page bounce run at ~100 fps on the dev phone (frame median 28.5 →
  10.2 ms; ~35 fps before): a slide rebuilds and redraws Home alone, the shell runs in Android's top-app CPU
  groups, and the glass widgets blur the wallpaper once per slide instead of every frame.
- Desktop mode: phone apps take their desktop layout in a wide desktop window and their phone layout back on the
  phone, live (enzUI: phone layout = a phone session and not a wide window).
- Desktop mode is lighter: frames paced to the monitor's 60 Hz (a cursor sweep drew ~104 a second) and forwarded
  windows send only the rows that changed (a blinking caret sent the whole window).
- Desktop mode: Android apps run as desktop windows too (their own virtual display at a desktop density, mouse as
  touch, right click = Back, keys typed into them).
- Desktop mode: apps started on the desktop (its Apps, Alt+Space: a menu of the phone's apps) run as the phone's own
  apps with the user's data, in their desktop layout, and move to the phone when the monitor goes.
- Desktop mode: the phone's notifications show as banners on the desktop (mako on the desktop session's bus).
- Desktop mode: an incoming call brings the phone's call screen back to the phone (desktop mode paused for the
  call, the desktop session kept); the desktop returns as it was afterwards. Before, a call rang unseen.
- Desktop mode runs the real enzimOS desktop: the enzimOS compositor build (cross-built for the phone at the shell's
  pinned revisions, with the shell's scene plugin): the islands bar, Apps (starting Files, Text, Terminal and
  System Monitor as desktop windows), control centre and panels work as on a PC.
- Desktop mode: the phone's screen is a touchpad (tap to click, two-finger tap to right-click, two fingers to
  scroll, tap-and-press to drag).
- Desktop mode: one clipboard: text copied in a phone app pastes in desktop apps and the other way round.
- Desktop mode: an app launcher on Alt+Space (fuzzel, dark theme), a still wallpaper behind the desktop shell,
  hardware keyboards type into the desktop, and forwarded apps show their own cursor shapes (text beam, hands).
- Desktop mode, full desktop: with a monitor on the dock the phone starts a desktop session by itself
  (Hyprland nested in the compositor, with the enzimOS desktop shell when installed), even with the panel off.
  The phone's open apps appear as ordinary desktop windows (taskbar, tiling, menus) and keep running and their
  state; they return to the phone when the monitor goes. Settings → Connected devices → Desktop mode switches it.
- Home Screen: page snap / single-page bounce paced by the display and carried by the finger's velocity; glass
  widgets cost ~40 % less GPU time per frame while they move (bounce ~20 → ~35 fps on the dev phone).
- Desktop mode: a mouse on the dock drives a cursor on the monitor (pointer capture: relative motion,
  wheel, all buttons; the client's cursor image or a built-in arrow). Nested Hyprland runs full screen on
  the monitor (`tools/displaylink/hyprland-nested.sh start [app…]`), rendering with Zink on Turnip.
  The compositor offers wl_compositor v6 (with preferred buffer scale) and a `wayland-nested` socket.
- Desktop mode (first step): plug in a DisplayLink dock with a monitor and the shell moves to the monitor at its
  size (1080p tested); the phone panel dims to a "Desktop mode" card and works as a touch surface for the
  monitor. DisplayLink's driver runs in the chroot with our libevdi stand-in (`tools/displaylink/`).
- Secret Service for Mail / Chats: gnome-keyring (D-Bus activated) with an empty-password login keyring;
  KWallet's ksecretd kept off the name. Installer: package list, keyring, kwalletrc.
  The browser (enzimweb, private bus) gets its own: its password manager works (keyring made by deploy_enzim_app.sh).
- Files → Network discovery: the shell supervisor starts a system D-Bus and avahi-daemon (browsing only,
  `disable-publishing=yes`) when they aren't running. Installer sets the Avahi config; `avahi` in packages.
- Installer: the package cache is really emptied (`pacman -Scc --noconfirm` kept it); the phone's ~300 MB freed.
- Module `service.sh` installed on the dev phone (no second, unsupervised enzimos-mobile at boot).
- Fixed: calls showed Android's own call screen. CompositorApp never qualified for the Dialer role (no
  DIAL activity), so the boot grant failed silently; a `DialActivity` alias now takes DIAL / `tel:` (opens
  the Phone keypad, never calls) and enzUI's call screen (`EnzInCallService`) handles calls.
- Call screen catches up with the stock one: saved contacts' names (Contacts lookup), "Private number",
  Hold / Resume, call waiting ("Answering holds your call with …"), Swap / Merge with a held call, a
  timer from Telecom's connect time (survives shell restarts, per call), speaker off returns to a
  Bluetooth / wired headset, the screen stays on while it rings, a call waiting for a SIM gets the
  default calling SIM instead of hanging unseen. `installer/install.sh verify` checks the Dialer / SMS roles.
- Missed calls are enzUI's: Telecom hands its notification to the default phone app (`EnzMissedCalls`); a tap
  opens Phone → Recents, and opening Recents (or dismissing it) marks them seen. The call screen's subtitle is
  the number's type and the SIM ("Mobile 089… · Sky IE"; nothing made up for unknown numbers), and a call ends
  on a short "Call ended" screen (who, how long) before the interrupted app comes back.
- Installer adds Flathub for the user as well, so the Store (which installs per user) has a source.
- The shell starts locked whenever a PIN is set (boot, crash, update); a restart is no way past the PIN.
- Builds no longer depend on one machine: forks found beside the checkout, icons vendored, toolchain in
  `~/.cache/enzui-mobile-build`, NDK from `local.properties`.
- Boot animation "Powered by enzimOS" (Magisk module; `tools/bootanim/`).
- Installer: `installer/install.sh` (check / rootfs / packages / module / system / verify).
- Magisk module: Home / Dialer / SMS / notification-listener roles, permissions, SELinux rules (stays
  Enforcing), Android storage linked into the Linux home, stock launcher and UI apps disabled
  (restored by uninstall).
- enzimos-mobile runs under a restart supervisor; app lifecycle: background apps are suspended
  (SIGSTOP) after 10 s and hibernated after 15 min (switcher keeps their snapshots).

## Shell
- The open Android app has a card in the app switcher: tap it to go back to the app as you left it, flick it up or use Clear all to close it.
- Swipe up and hold opens the app switcher from an Android app too, and from Home with a finger that rests.
- Drag or flick the numbers of an alarm or a timer up and down to set them. A tap still opens the grid.
- The App Library always opens at its top.
- The App Library and the Control Center stay open when you drag them away and bring your finger back.
- New notifications slide in from the top and are readable from their first frame. In the Light look the text was dark on dark for a moment.
- An Android app that changes the icon it opens with keeps working from the App Library, Home, folders and the dock, under its own name. F-Droid showed as a second “Calculator” that opened a black page.
- An Android app with the same name as an installed app is marked “(Android)”.
- The title of a Settings page stays readable while the page scrolls under it.
- The date and repeat choices in Reminders go to a second line on large text.
- Drop an app on another to put both in a folder, on Home pages and in the dock. Open a folder with a tap; hold it to rename or remove it. A folder left with one app turns back into that app's icon.
- Number fields open a number pad. Web pages say which kind they need, so digits, decimal, phone, web address and email fields get their own keys.
- Settings, Phone, Clock, Passwords, Reminders and Recorder have the same one-line title bar as the apps.
- App Library rows keep a uniform height across one- and two-line names, and labels grow with the chosen text size (switching to four columns at Larger text so names don't break mid-word).
- Notification cards are shorter: one line of title, two of text, then the app's icon and name with the time and an open arrow at the right. Their colours follow the shell style, frame colour and theme on the banner, in Control Center and on the lock screen. The system's own notices are named System and carry the enzimOS mark.
- Control Center's tiles stand out on every frame colour, and Solid panels let nothing shine through.
- Apps start opening from their icons sooner, and the opening label waits briefly before appearing.
- Dragging an icon lifts it gently, and nearby icons slide aside as you move.
- Hold an icon near the screen edge to move it to the next page sooner.
- For five seconds after removing an icon or widget, you can undo it and restore its exact place.
- Notification banners follow diagonal drags and dismiss with a short, fast flick.
- Expanding a banner reveals the extra lines gradually.
- Passwords shows the new login form on its own and hides Search when the vault is empty.
- Appearance explains which apps follow your theme.
- App Library icons have more consistent sizes.
- Repeated Android system notices stay quiet when their contents have not changed.
- Control Center notifications match the controls, and system updates show the Settings icon.
- Back leaves Terminal even just after it opens.
- Stopping an alarm returns to your App Library search with the text intact.
- The lock screen shows the exact alarm time and says when a snoozed alarm will ring.
- A quick flick changes Home pages, and you can catch a page and drag it back.
- Cancelling an icon drag restores its original place on Home.
- Control Center opens at the top and has a larger, brighter grip for closing it.
- Large notification banners give the title more room and have a button to expand the message.
- About Phone puts long values below their labels when they do not fit side by side.
- The Settings summary shows today's screen time on its own line.
- Settings buttons and segmented controls can grow with their labels.
- Clock keeps the alarm label above the keyboard while you type.
- Back closes the current picker, search or confirmation before leaving Settings or Contacts.
- Clock and access point editors ask before discarding changes. Network codes and ports open a numeric keyboard.
- Passwords can use the phone keyring again and offers Retry if the keyring is unavailable.
- Back closes an empty login and asks before discarding a login or reminder you started typing.
- Reminders disables Add until you enter a title.
- Developer options shows active network debugging ports separately from paired wireless debugging.
- About Phone reports the full screen resolution.
- Default apps includes compatible Flatpaks such as Mail and Music.
- App info uses the same app identity as the compositor for display scale and background settings.
- SIM details wrap before the arrow.
- Larger text applies to more Settings and Control Center labels. Notification titles have room for two lines.
- Number fields open the keyboard’s number and operator layout with letters one tap away.
- The two Vulkan graphics demos no longer appear in App Library.
- App Library names can use two lines. Hold an icon to read the full name.
- Control Center shows Settings with its own icon and name when you adjust its display size.
- Back hides the search keyboard first. Go back again to leave search.
- Swipe up and hold to see the same app slide into Recents without a flash of Home.
- Accents and held keys clear when the keyboard hides or you move to another field.
- Taps between keyboard keys go to the nearest key.
- Hold a Control Center tile for its settings without changing the switch. Sliding off cancels the press.
- Control Center labels and Home and App Library search stay readable with a dark frame in Light mode.
- Pull a banner down for details and actions, or swipe it up or sideways to hide it without clearing the notification.
- Banners, Control Center and the lock screen share a notification card. Expand it to read the whole message.
- Swiping up to unlock no longer opens App Library with the same finger.
- Scrolling to the last notification keeps Control Center open, even after a group expands. Swipe the bottom handle or tap the empty space below a short list to close it.
- Apps' jobs (copies, downloads, exports) show in Control Center and on the lock screen only once they take a few seconds; quick ones stay quiet, a failure always shows. Jobs the app can stop have Cancel, and failed ones it can run again have Try again.
- Phone Link no longer offers text messages: the enzimOS desktop removed that access. Notifications, clipboard and files stay.
- Media keeps playing in the background: an app whose media player is playing (a YouTube video in the browser) isn't suspended, and stays running five minutes after it stops; a page's other sounds don't count. Play from the Control Center or the lock screen resumes a suspended player's app.
- The Control Center and lock screen media cards keep the title and the artist to one line each ("…"), with the source after the artist; the Control Center card puts its controls on their own row.
- Shell windows use smaller icon textures, and the shell returns unused heap pages after startup and locking. Desktop helpers wait for a session and browser discovery skips repeated scans while the screen sleeps.
- Tap a notification in Control Center, on Home or on the lock screen to open it. Only a long press shows options, even for notices with no action.
- **Linux notifications survive a shell restart.** Pending alerts, including “System update
  available”, return to the notification center and the lock screen. Dismissed alerts stay gone.
- **One PIN in Settings → Security**: the separate "Android screen lock" section is gone; the PIN
  section sets, changes and removes the phone's one PIN (Android's too, as it already did), also
  before an install. Its words say "PIN" only.
- **Adding a fingerprint: a touch that doesn't count says nothing**: Android's acquired codes
  showed as hints ("Hold it a little longer") after most touches, which misled; the next touch now
  simply tries again.
- **Fingerprint sensors under the screen**: Android's place for the sensor (the compositor's helper
  asks it once) puts its mark on the sensor itself: while adding a fingerprint the print and its
  progress ring sit there (the words say where the sensor is: under the screen, the back, the power
  or home key), and the lock screen marks it while a finger can unlock, with its notifications kept
  above it. A finger on the mark is told to Android (finger down, then ready; finger up), as its
  own system UI does: the sensor only reads while it knows a finger is there. Before, the steps
  always pointed at a power key on the side.
- **Brightness with auto brightness on**: dragging the slider kept switching the auto button off,
  and Android's next report switched it on again (it flashed while dragging). Auto brightness now
  stays on: Android takes the drag as an adjustment of its curve, as its own slider does.
- **Notification banners and Control Center cards**: an accent-coloured outline around them is
  gone; one faint neutral edge, rounder corners, a shadow that fits the banner's window and a
  lighter close button.
- **A new call screen**: the caller's initials in a large circle, their name large with the number
  and the call's time under it; the controls are big round buttons in a grid of three (solid white
  while on: muted, speaker), End call a wide red pill. The keypad no longer squeezes everything:
  opening it shrinks the caller to one line and takes the controls' place, with full-size keys and
  their letters, the tones sent above them, and Hide beside End call. Incoming calls and "Call
  ended" have the same look.
- **enzUI's theme for sandboxed apps**: the Settings portal serves the shell's theme
  (`dev.enzim.theme`), which enzUI apps in a Flatpak read only there.
- **phoned knows Flatpak apps**: a caller in a Flatpak sandbox is its app id (and the remote it came
  from), so the built-in grants of Chats and Calendar hold for their Flatpaks from enzimOS Mobile's
  remote and for no app of that id from elsewhere.
- **No window buttons in Flatpak's GNOME apps on the phone**: the Settings portal serves GNOME's
  `button-layout` as the shell sets it for the host's apps (none on the phone; minimize, maximize and
  close in desktop mode). libadwaita apps had drawn their own close button.
- **Recents shows unseen missed calls**: while Android still notifies about a missed call, Phone's
  Recents tab carries a red dot when the app opens on Contacts or the Keypad.
- **Gentler vibration**: each vibration is one of the motor's tuned effects at a light strength (a
  key tap, a tick, a click, a firm click, the error's double click) instead of a buzz at full
  strength; PIN pad digits are a key tap, as the keyboard's keys.
- **One PIN**: the Lock Screen's PIN and Android's are the same: set, changed or removed together
  from Security or Fingerprints (a PIN Android already had is adopted). PINs of 4–16 digits.
  Adding a fingerprint with no PIN yet has one chosen first (it used to say every PIN was wrong).
- **Settings headings**: every page uses the home's section heading. The App Library's search
  keeps the list from showing between the bar and the keyboard; the schedule choice reads
  "Sunset" on one line.
- **UI review**: Recorder, Reminders, Passwords and Clock share Phone's bold title (Clock also its
  floating tab capsule); one rounded text-field style in Settings and the built-in apps; two SIMs of
  one carrier read "SIM 1" / "SIM 2"; placeholders and choices that were cut or wrapped are shorter
  (Phone Link, accounts, battery limits); the enzimOS Android app is "enzimOS" in notification
  settings.
- **Lock screen: swipe up from the bottom band**: a flick up that starts anywhere up to the
  flashlight and lock buttons unlocks (or brings up the keypad), not only one from the very edge.
- **The volume panel**: its window leaves room for the panel's shadow on every side (the bottom was
  cut off), the shadow is softer, and a touch anywhere outside it closes it (and still reaches
  what's under it), as on Android.
- **Big sliders reach empty**: volume, brightness and the other thick sliders show no fill at 0
  (their icon then sits on the track, in the track's ink).
- **The Control Center follows the finger**: pulled down from the top, its edge stays under the
  finger in both styles (it used to run ahead, about three times as fast in the Frame style).
- **Screenshots**: the picture in the corner (with Share and Delete) is the only sign; no
  notification as well (one still comes if a screenshot fails).
- **Settings**: shorter second lines for Phone Link and System (they were cut off).
- **One texting app**: the built-in Messages is gone; Chats (texts, Signal, Matrix, WhatsApp) is
  the phone's texting app. Phone's Message buttons, search results, `sms:` links, other apps'
  "send a text" and Android's texting notifications open the conversation in Chats; an old
  Messages icon on Home or the dock opens Chats.
- **No separate Contacts icon**: contacts are the Phone app's Contacts tab.
- **Locked apps** (Settings → Security → Locked apps, with a PIN set): a chosen app opens only after
  the PIN or fingerprint, on the lock screen's own pad; it stays open until the phone locks again.
- **Translate**: with AI on, shared text (from any app) can be put into one of the keyboard's
  languages from the share sheet.
- **Passwords**: an app for logins (site, username, password; a strong one generated on request),
  kept encrypted in the phone's keyring (oo7, the Secret Service); the keyboard's key button lists
  them and types a username or password into the field in front.
- **Wi-Fi hotspot** (Settings → Network & Internet → Hotspot): on and off, its name and password
  (shown on request, changeable). Android's tethering (`TETHER_PRIVILEGED`, `OVERRIDE_WIFI_CONFIG`);
  USB and Bluetooth tethering stay in Android's screen.
- **Notification summary**: with AI on, Control Center offers *Summarize* above three or more
  notifications: what needs attention, in a few lines. The model's Markdown is shown as plain text.
- **Call forwarding, call waiting and the rest**: a SIM's page opens Android's call settings.
- **Synced calendars in Calendar, on Home and with reminders**: Calendar shows the phone's
  calendars (synced accounts' and Android apps') in their own sections beside its own, and adds,
  edits, moves and deletes their events (a whole series or one occurrence) — the change goes to
  the server at once. Their reminders come from the phone as notifications (Calendar doesn't
  remind for them again). The Home calendar widget shows today's next event and how many more.
  Through the phone services' new `Calendars` interface (API 1.8, a "calendar" permission;
  Calendar has it without asking).
- **Contacts and calendars sync** (Settings → Contacts & calendars): an account on a CalDAV /
  CardDAV server (Nextcloud, Fastmail, mailbox.org, Radicale, Baïkal…) found from its address and
  synced both ways every 15 minutes or on *Sync now*: the server's address books into the phone's
  contacts (Phone, Messages, the share sheet, Android apps) and its calendars into Android's
  calendar, with their reminders. Changes on the phone go up first; when both sides changed, the
  server's copy wins. Fields the phone has no place for (groups, attendees, a full-size photo) are
  kept as the server had them. Contacts or calendars can be turned off per account; removing an
  account removes what it synced from the phone. The password stays in the keyring. A separate
  service, `enzimos-dav`.
- **Quick Share with Android phones**: Android phones on the network (Pixel and others with Quick
  Share) see this phone in their share sheet; a file they send arrives as a notification with its
  PIN and Accept / Decline, and is saved in Downloads. The share sheet sends to the Android phones it
  sees (*To <phone>*), waking their Quick Share over Bluetooth LE while it is open. Settings → Phone
  Link → Nearby sharing turns it off (the service then stops: nothing is visible). A separate
  service, `enzimos-quickshare`, built on rquickshare's protocol library (GPL-3.0, like the service).
- **Nearby sharing (LocalSend)**: phones and computers running LocalSend on the network show in the
  share sheet (*To <device>*); files they offer arrive as a notification with Accept / Decline and
  are saved in Downloads. Settings → Phone Link → Nearby sharing turns offers off. Part of
  `enzimos-link` (UDP multicast and HTTPS on port 53317, its own self-signed certificate).
- **Recorder**: voice memos into Documents → Recordings (Opus), each with its transcript (Whisper on
  the phone, the keyboard's language), to play or delete.
- **Reminders**: things to do, with a time (in an hour, this evening, tomorrow morning) or none; a
  timed one is an exact alarm that wakes the phone and posts its notification, also after a reboot.
- **Contacts** in the App Library (the Phone app's contacts).
- **First start**: a phone just installed shows a welcome before Home (Wi-Fi, light or dark, Phone
  Link and AI, the gestures); every step can be skipped. Phones with settings already never see it.
- **Progress from apps**: the shell serves the enzUI activity protocol (the desktop's activity
  service) on the apps' socket, so an app's copies, downloads and exports show as cards with their
  progress in Control Center and on the lock screen (done, failed or cancelled for a moment after).
- **Focus modes** (Settings → Sound → Focus): Do Not Disturb, Sleep, Work and Personal, each with
  who calls and texts through (anyone, contacts, favourites, nobody; repeated calls), the apps
  whose notifications still show, and a schedule (Sleep takes the earlier bedtime schedule). Do Not
  Disturb is now Android's priority mode, so a mode's people get through; Control Center's Focus
  tile turns the last mode on or off.
- **AI** (Settings → AI, off by default): a language model on the phone (Qwen2.5 1.5B, downloaded
  and checked on request, run by the inference service; removable) or any OpenAI-compatible
  provider (its key in a root-only file). The keyboard's tools row gets writing tools (proofread,
  friendlier, professional, shorter, translate into the keyboard's languages) for the text before
  the cursor, with Replace / Cancel; the App Library's search offers *Ask* for a question.
- **Search looks inside things**: the App Library's search finds texts, files (by name, and by the
  words in notes and other small text files in Documents, Downloads…) and call transcripts, below
  apps, Settings and people. The index is built in the background when the App Library opens.
- **Text in pictures**: the share sheet's *Text in picture* reads a picture's text on the phone
  (Tesseract, English) to copy or share on.
- **Messages: unknown senders and scams**: All / Known / Unknown above the conversations; a text
  from someone unknown with a link and a scam's wording (a parcel fee, a locked account, a prize)
  is marked *Possible scam*, and its conversation warns and offers *Block this sender*.
- **Battery care** (Settings → Battery): the battery's health (its full charge against its design)
  and, where LineageOS's charging control exists, Adaptive charging (80% overnight, full by the
  morning) or a limit of 80% or 90%.
- **Collect logs** (Settings → About): Android's and the Linux side's logs and versions in one
  archive in Documents → enzimOS logs, for a bug report; nothing is sent by itself.
- **Phone Link with enzimOS computers** (Settings → Phone Link; `enzimos-link`, a service of its own):
  pair with the desktop's Phone Link (found on the network, by address, or its pairing code; the
  six-digit code compared on both sides, the computer's certificate pinned), then per computer: the
  phone's notifications on the computer with their buttons and replies, the battery, the clipboard
  both ways, and files both ways (the share sheet's *To <computer>*; received ones in Downloads).
- **Voice typing word by word (English)**: as on the desktop, the words show in the keyboard's
  strip while you speak, and the text is typed when you tap ✓ or stop speaking for about a second. The
  desktop's resident streaming recogniser (Kroko Community 64-L, Silero VAD) runs on the phone,
  loaded when the keyboard first opens, and gets the microphone from the shell; Whisper stays for
  other languages and until it has loaded (`enzimos-mobile-ai`, models in `enzimos-mobile-ai-kroko`).
- **Voice typing types into the shell's own fields**: dictated text in Search, a notification's
  reply and the share sheet was dropped (the "Listening" strip vanished with nothing typed); it now
  goes into the field directly.
- **Transcribe**: the share sheet turns a recording or a voice message (shared from an Android app
  too) into text, on the phone, to copy or share on.
- **Voice typing, on the phone**: a microphone in the keyboard's suggestion strip types what you
  say, recognised by Whisper on the phone with enzimOS's local inference service (the desktop's
  own, `enzimos-mobile-ai`; docs/AI.md). A take ends with ✓ or by itself in the pause after you
  speak; the language is detected. Never in password fields; Settings → Keyboard → Voice typing.
- **Screen recording**: Control Center's Record tile (add it in Settings → Control Center) asks
  what sound goes with the picture (none, the microphone, the phone's audio), counts down in the
  status bar and records the whole screen through the phone's hardware H.264 encoder (the screen
  mirrored straight into it: no copies, the CPU idle). A red chip in the status bar shows the time
  and stops it, as do the tile and the ongoing notification; the MP4 lands in Videos › Screen
  recordings (Android's gallery shows it too) and its notification opens, shares or deletes it.
- **Share from Linux apps**: Photos (viewer menu) and Files (a file's menu) have *Share…*, and the
  browser *Share page*, which open the share sheet. Any app can do the same through `dev.enzim.Share1.ShareFiles(files, text)`
  on the session bus: regular files in the user's folders or the shared folder, nothing else of
  the system.
- **Share sheet**: Share on a screenshot or recording, or *enzUI* in an Android app's share menu,
  opens it: send to a person (a picture message, or a text, with a line of your own), open in a
  Linux app that takes the type, hand to an Android app that takes it (Android's own share targets,
  the file granted to that app alone), or copy. Screenshots' notifications have Share and Delete.
- **Keyboard adapts to the field**: "/" takes the comma's place in a web address (a field that says
  it's one, or whose text looks like one) and "@" in an email field. A web address gets no word
  suggestions or autocorrect (the tools row shows instead).
- **Keyboard, more symbols**: the symbols have a second page (=\<): brackets and braces,
  # % ^ * + =, _ \ | ~ < >, € £ ¥ •, ` § °.
- **Copy one-time codes**: a notification with a verification code (SMS, a bank's or any app's)
  gets a "Copy 482913" button in the Notification Center and "Copy code" on its banner; the code
  goes to the clipboard through the compositor, so the keyboard offers it to paste right away.
  Even without the button, a code that just arrived is offered in the keyboard's strip for a
  minute (memory only, not the clipboard), as iOS's "From Messages" does.
- **Reset learned words**: Settings → Languages & input → Reset learned words (tap twice) makes the
  keyboard forget what it picked up from typing, on disk and in the running keyboard.
- **Keyboard knows contacts' names**: the names in Contacts count as words (never autocorrected,
  suggested while typing), read when the keyboard opens and kept in memory only.
- **Reply from the notification**: Android notifications show their buttons (up to three) in the
  Notification Center; Reply opens a field pinned above the keyboard and sends the text to the app
  the way Android's shade does (RemoteInput), Mark as read and the others fire at once. Tested with
  a messenger-like test app. A heads-up banner of such a message has Reply too: it opens the
  shade with the field (a tap in it brings the keyboard).
- **Clipboard history**: the keyboard's tools row has a clipboard button; its panel lists the last
  20 copies (newest first, dots in a password field) and a tap pastes one. Kept in memory only.
- **Hungarian and Ukrainian, accents**: words typed without accents get them back on space
  ("koszonom szepen" → köszönöm szépen); other corrections stay off in these two languages.
- **Emoji search**: 🔍 in the emoji panel opens a search with letters of its own; matches (by
  name and shortcode, exact ones first) show as you type and a tap puts one in.
- **Emergency SOS switch**: Settings → Security → Medical ID turns Android's Emergency SOS (the
  power button pressed five times: a countdown, then the call) and its countdown alarm on or off.
- **Linux backup, weekly**: on by default, the shell makes an automatic Linux backup once a week
  while the phone charges (at low priority), keeping the last three automatic ones, and not when
  less than 500 MB would be left; Settings → Backup has the switch.
- **Keyboard, remove a suggestion**: holding a word in the strip for half a second removes it
  for good (a learned typo then gets corrected again); a tap still puts it in.
- **Keyboard comes back on a tap into the field**: after hiding the keyboard, tapping the focused
  field again (also an empty one, where the caret doesn't move) brings it back; a drag or scroll
  doesn't. The enzim apps' toolkit (enzim-iced) enables the input method anew on such a tap, as GTK
  and Qt do; the apps get it once they're built against that revision.
- **Keyboard, Hungarian and Ukrainian**: dictionaries for both (AOSP has none), made from the Tatoeba
  sentences: 75 000 and 25 000 words with next-word data. They suggest and predict but don't
  autocorrect (a small corpus misses too many correct forms).
- **Medical ID**: Settings → Security → Medical ID holds name, conditions, allergies, medications,
  blood type, notes and two emergency contacts. When "Show when locked" is on, the lock screen's
  emergency keypad offers it, and its contacts can be called without the PIN (as on iOS).
- **Emoji skin tone**: the People tab starts with the six tones; the one chosen applies to every
  emoji that has tones (in the panel and in the strip's suggestion) and is remembered.
- **Emergency calls from the lock screen**: the PIN pad has an Emergency button; its keypad calls
  an emergency number without unlocking. Android decides what is one (the SIM's, the network's and
  the country's numbers, a short worldwide list when it can't tell) and places the call only then.
- **Keyboard, Delete held**: after 1.5 s it takes whole words (with the spaces after them, a
  punctuation mark on its own) instead of letters, until it's let go.
- **Browser video without copies**: the hardware decoder hands its own frames (DMA-BUFs) to the
  browser, whose GPU process draws them directly: no copy or conversion in the web process, no cache
  flushing when the GPU takes a frame. A 1080p video at 30 fps: ~108 % across the browser's processes
  and the compositor instead of ~165 % (the web process ~24 % instead of ~95 %, the GPU process ~12 %
  instead of ~36 %). Browsers compositing in their web processes, and other apps, keep the copy.
- **Browser video, less CPU**: inside the browser the hardware decoder converts its pictures to RGB
  with NEON while copying them out, instead of GStreamer's generic converter afterwards: a 1080p
  video costs ~166 % instead of ~201 % across the browser's processes (the web process 94 % instead
  of 136 %). Other apps keep getting NV12. Colours follow the stream (BT.601 / 709 / 2020, limited
  or full range).
- **Paste what was just copied**: for a minute after a copy (in any app, Linux or Android) the
  keyboard's strip offers the text as a chip; a tap pastes it (dots in a password field). Typing
  a letter puts the suggestions back.
- **Emoji keyboard**: every emoji, by category (smileys, people, animals, food, travel, activities,
  objects, symbols, flags) in a scrolling grid, with the ones used last first; the panel takes the
  keys' place, so the keyboard keeps its height. A typed word that names an emoji offers it in the
  strip ("pizza" → 🍕, tapped: "pizza 🍕 "). The keyboard opens on the letters again.
- **Keyboard, typos that are words**: "go hone" becomes "go home" at the space when the sentence
  makes it near-certain, and "all of out" offers "our" first in the strip without forcing it (one
  adjacent key away, checked against what the words before it allow; a word the user writes
  themselves is left alone). A change in the last letter only (often an inflection: "compressi" /
  "compresso") is offered, never put in. Measured on held-out English, German, French, Italian,
  Swedish and Polish text (READMEs, man pages): at most about one correct word in 10 000 changed. The dictionaries keep more of what follows each word (40 instead of 12), which also
  sharpens next-word prediction.
- **Linux backup**: Settings → Backup → Linux backs up the apps' own data (mail accounts, notes, the
  browser's bookmarks and history, app and shell settings, the keyboard's learned words) into one
  archive in Documents › enzUI backups, which outlives a reinstall and which Android's backup can
  take along. Shared folders and caches stay out. Restore (tap twice) closes the apps, puts the
  files back and restarts the shell. As the archives sit where Android apps can write, a restore
  first checks the archive: only plain files, directories and links inside what a backup covers,
  no setuid / setgid bits or device files.
- **Default apps**: Settings → Apps starts with which Linux app opens web links, mail, folders,
  pictures, videos, music, PDFs and text files (the system's choice shown until one is picked); a
  pick goes into `mimeapps.list` for the shell and the apps alike, so links and files handed over
  from Android, the shell and the apps' own "open with" agree.
- **Videos keep the screen on**: an app playing a video (or anything asking the screen to stay on)
  holds it on until it lets go or quits, then the screen times out as before: the shell answers
  `org.freedesktop.ScreenSaver` on its session bus (GTK, Qt, SDL, mpv, GStreamer apps) and the
  Inhibit portal, and the browser (on its own bus) through a relay that holds the shell's link socket
  while WebKit asks (a playing video with sound). Tested: on while a page's video plays, off when it
  ends or the app quits.
- **Hardware video decoding**: a GStreamer element of our own (installer/media/gst-msmvidc,
  `msmvidcdec`) drives the Snapdragon's video decoder through Qualcomm's downstream msm_vidc driver
  (which GStreamer's v4l2 decoders can't: ION buffers by fd, vendor events, no udev in the chroot):
  H.264, HEVC, VP9 and VP8, picked automatically by decodebin3 / playbin3 over the software decoders
  (which stay as the fallback). 1080p H.264 / VP9 played in real time: ~14 % CPU for the whole
  pipeline instead of 90–180 %; every frame byte-identical to ffmpeg's; a thread hands decoded
  pictures on as soon as they're ready. The browser and the apps get the decoder node alone (an ACL
  for their users, set by their launchers). Installed by the installer (tools/dev/install_media.sh).
- **A keyboard that predicts**: word suggestions over the keys as you type (the likeliest in the
  middle), the next word after a space, autocorrect on space or punctuation (Backspace right after
  takes it back, and that word is never corrected again), glide typing (slide across the letters;
  a trail follows the finger and the strip offers the other readings), auto capitals at a sentence's
  start and a picked word's space giving way to punctuation. Predictions come from the new
  `shell-keyboard` engine (crates/shell-keyboard): 24 languages' dictionaries (AOSP word lists and
  Tatoeba word pairs), a touch model that knows where each tap landed on the keys, several languages
  ranked together (English and German: "fuer" → für), and what the user types learned on the phone
  (never in password fields). Suggestions and autocorrect need the app's text field
  (text-input with its surrounding text: GTK, Qt and the enzim apps); password, number, e-mail and
  URL fields get none, terminals no autocorrect. The strip takes the row of Esc / Tab / arrows, which
  is a tap away (and stays in terminals and apps without text-input), so the keyboard's height and
  its slide are unchanged. Engine timings on the host: a key's suggestions in ~0.05 ms (p99
  0.6 ms with two languages), off the UI thread.
- **The keyboard slides away**: put away (its hide key, Back, the field let go) it slides down in
  every app, as it slides up (it vanished at once outside the App Library); the app takes the room
  back as it starts, so nothing empty shows under it. Measured on the phone: a frame every ~7 ms
  both ways, opening unchanged (~190 ms to the first frame, ~150 ms slide; the same as before the
  suggestions).
- **Keyboard languages**: Settings → Languages & input turns languages on (English, German,
  French, Spanish, Italian, Portuguese, Dutch, Swedish, Finnish, Danish, Norwegian, Polish, Czech,
  Hungarian, Romanian, Croatian, Turkish, Russian, Ukrainian, Greek), each with its own keys
  (QWERTZ with ü ö ä, ñ, ç, å æ ø, Turkish, Cyrillic, Greek); with several on, a globe key goes from
  one to the next and the space bar names the current one. Suggestions, autocorrect and auto
  capitals have their own switches.
- **enzUI's own sounds**: a notification, ringtone, alarm and low-battery set of its own (Ripple,
  Pebble, Glint, Drop; Daybreak, Tidal; Sunrise, Beacon), synthesised by the host repo's
  `tools/make_sounds.py` and shipped in the Magisk module as product media, so they are a fresh
  phone's defaults and listed in Settings → Sound beside Android's. On a phone that had Android's
  stock sounds they replace them once (a sound the user picked is kept). Android's system sounds
  (charging, screen lock, touch, dial pad) are off by default, with a switch each in Settings →
  Sound → System sounds; low battery plays enzUI's. Linux apps' notifications now play the
  notification sound too (Android's notification stream: silent / vibrate mode and Do Not Disturb
  apply; the shell's own notices stay silent).
- **Volume keys change the right volume** (as Android / iOS): the call's during a call, the media
  volume while something plays (Android or Linux sound), the ringer otherwise; while the phone rings
  they silence it. One press is one step of that stream, so a video's volume no longer moves the
  ringtone. The HUD shows which volume it is (the ringer's has a ring / vibrate / silent button) and
  "…" opens it out into Media, Ring, Alerts and Alarm sliders side by side (Call in a call).
- **Desktop portals**: the shell answers xdg-desktop-portal for the Linux apps
  (`XDG_CURRENT_DESKTOP=enzimOS-mobile`): a file chooser (open, open several, folders, save, save several;
  a full window over the app, run as the apps' user, a tap opens a folder), Settings (light / dark and
  the accent for GTK, Qt and other non-enzUI apps), Access (the full-screen permission prompt with the
  request's own words), AppChooser (the app used before, else the first offered) and Email (Mail).
  With AppChooser there, apps get the OpenURI portal too.
- Lock screen: notifications (a card or a closed stack) are dismissed with a sideways swipe, as in the shade;
  a tap still opens one after unlocking.
- Settings: Material-style header (bare back arrow, no filled circle), drill-in rows without "Change" / "Manage" / "Open" labels; touch-size presets carry a visual height
  (Default: 40 in 48).
- Settings → Fingerprints: each fingerprint is a row (a tap edits its name, Remove under it) instead of pencil /
  trash buttons; Security's "Lock Screen style" is a row of its group. Clock: the "+" is a bare header icon.
- Status bar: a tap no longer opens Control Center; it opens by pulling down (or a flick) from the top.
- Weather widget: any town as its location: Edit Widget → Location → Change opens a search (Open-Meteo's place
  search, no key; "Dublin, Leinster, Ireland" vs "Dublin, Ohio, United States"), results right under the field
  above the keyboard; a few quick picks before typing. A Smart Stack showing the weather has it too (there was
  nowhere to set its city). Older widgets keep their city. The widget doesn't depend on GNOME Weather.
- Fingerprint: the Lock Screen listens for a fingerprint with no Android dialog (it showed Android's
  BiometricPrompt over the shell); Settings → Security → Fingerprints lists, renames, removes and adds prints
  in the shell (adding asks for Android's own PIN, which Android requires) instead of opening Android's Settings.
- Fingerprints: adding one is a Pixel / Touch ID style flow: a phone drawing with the power-key sensor glowing
  for the first touch, then the print filling from the bottom up inside an easing progress ring, a pulse and a
  tick per accepted touch, "Now the edges" past halfway, hints from the sensor, and a success screen.
- Lock Screen: tapping a notification opens it once the phone is unlocked (keypad / fingerprint first; at once
  without a PIN), as a tap in the shade would: a missed call opens Phone's Recents, an Android app its own screen.
  Cancel forgets it; a notice with nothing to open (an Android system message) is a plain tap. (A tap used to
  only show the keypad, and unlocking went back to the previous app.)
- Settings: Appearance & Home is a one-screen index of sub-pages (Theme, Wallpaper, Text & font, Materials & glass,
  Shell style, Home Screen & App Library, Lock Screen), each one subject you set and see together; Materials & glass,
  Home Screen and Lock Screen keep a live preview pinned under the title while the page scrolls. The Lock Screen
  page (also under Security) gathers the clock, its glass, what shows and Lock now; Wallpaper is its own page
  (from Display, Appearance and Theme). Back returns to the page a sub-page was opened from.
- Fonts: Settings → Appearance → Font picks the shell's UI font (Default, Inter, Roboto, Plex, Legible —
  Atkinson Hyperlegible — or Rounded); it applies at once, also in Settings, Phone, Messages and Clock.
- Lock Screen: the clock's font (Default = the UI font, Rounded, Inter, Roboto, Serif, Condensed, Mono, Legible)
  and colour (white, accent, six soft tints) under Security → Lock Screen Style; the date line follows the
  clock's face, the glass clock is cut from the chosen face and filled in its colour, the style tiles preview it.
- Lock Screen: opening the keypad is one motion: the clock shrinks and rises into place in its own style
  (Stacked stays stacked), the lock badge appears over the date, the cards slip away as the keypad rises;
  Cancel plays it back. ~75 fps on the dev phone (frame median 13 ms; closing ~16 ms).
- Notifications show their app's own icon (Phone, Clock and the other built-ins too) on the lock screen, in
  the shade and in banners; a sender without an app gets its symbol on a quiet tile instead of a blue one.
- Settings → Sound: Phone ringtone, Notification sound and Alarm sound pickers (Android's own lists and
  defaults, so Telecom's ringtone, Android notifications and enzUI alarms follow them; tap = hear it and use
  it); a separate Notification Volume (unlinked from Ring the first time it is moved); Vibrate for calls.
- Phone app redesigned (`phone_view.rs`): large titles; Recents by day (Today / Yesterday / weekday / date) in
  rounded cards with avatars, direction icon and the time at the right edge; repeats folded ("Name (3)"); All / Missed
  segmented switch; a row opens Call / Copy number instead of calling. Contacts: search (name or digits),
  A–Z sections. Keypad: filled round keys, call button disabled when empty, backspace only with digits,
  the matching contact's name while dialling. Tabs: Recents, Contacts, Keypad.
- Fixed: Recents rows of withheld / unknown callers were blank: "Private number" / "Unknown" / "Payphone"
  (no call-back), unsaved callers show their number once. Declined / blocked / voicemail calls are labelled.
- App Library long-press is Android's: a popup at the icon (Open, Add to Home screen, the app's shortcuts);
  moving the finger turns it into a drag: the App Library slides away, the icon follows the finger onto Home
  (icons make room, edge flips pages, the top strip cancels) and lands where it is let go. (Before: the
  library closed and a "tap a spot" banner asked for a second tap.)
- Long-press menus (Home icons, dock, widgets) are popups above / below what was pressed (Pixel), not a
  dimmed centred dialog; app header with icon and description.
- App shortcuts (the desktop entry's actions, e.g. Firefox's New Private Window) in the long-press popups.
- Icon shapes (Android 16 QPR2): Customize → Icon shape: off, circle, squircle, square, arch (Home + dock).
- Silent notifications bundled (Android 17 QPR2): two or more low-urgency ones go into one "Silent" stack
  at the bottom of the list.
- App icon badges: Home, dock and App Library icons count an app's notifications that came in since it was last
  opened (red pill, top-right; "99+"). Linux notifications match by their `desktop-entry` hint, then the app
  name; Android ones by package; website notifications go on the browser; ongoing / low-urgency ones don't
  count. Opening the app (or having it in front) clears it. Settings → Notifications → App icon badges.
- An Android screen opened from Settings (Pair new device, Android apps) returns to Settings when its frame is
  closed, instead of to Home.
- Battery → Usage by app counts an app's child processes too (the browser's web / GPU processes were missing;
  process list cached 2 s).
- Settings → Connected Devices: "Pair new device" (Android's pairing screen in the Android frame; enzUI had
  no way to pair), a proper empty state, and no "No paired devices" before the list has loaded.
- Fixed: an Android activity with `$` in its name opened the app's main screen (su's shell expanded it);
  a deeper screen of an app shows the app's name, not its package. Shell action `settings:<page>`
  (`_` for `-`) opens Settings at a page.
- Fixed: an app on an automatic display size (the browser) could show enlarged and re-wrapped after
  Home or a layout change until restarted.
- Screenshots: volume up + volume down together, or the Control Center's Screenshot tile (add it under
  Settings › Control Center); saved to Pictures › Screenshots (shows in Android's Gallery), with a
  "Screenshot saved" notification that opens Photos, and a corner preview of the shot for a few
  seconds (tap: Photos).
- Dark theme, Night Light and Do Not Disturb schedules (Settings › Appearance › Mode, Display › Night
  Light, Sound › Do Not Disturb): sunset to sunrise (computed for the weather city) or custom times; a
  manual switch holds until the next turn.
- Screenshots flash the screen as they are taken.
- Android notifications show their app's icon in the notification list.
- Notification banners show over apps, not only on the Home screen; flick one up to dismiss it, and
  its action (e.g. "Add to Home screen") is a button on the banner. Android apps' new notifications get
  banners too; low-urgency Linux ones arrive without one.
- Keyboard: hold a letter for its digit and accented forms (é, ö, ő …), the period for punctuation.
- Lock screen: a running Clock timer counts down live beside the next alarm, and a running stopwatch
  counts up; the stopwatch survives a Clock restart.
- Browser downloads reach Downloads (and Android's Download folder): the shell copies each finished one
  out of the sandboxed browser's folder and posts "Download complete"; tapping it opens the file (an
  APK opens the Android installer list). A download in progress shows "Downloading" with its size so
  far, and an arrow in the status bar.
- Keyboard: emoji panel, accented letters (á é í ó ö ő ú ü ű and more, € £), double space types ". "
  and capitalises, double-tap shift for caps lock, Delete repeats while held, hold and slide the space
  bar to move the cursor, a magnified preview of the key under the finger. Colour emoji now show in
  every app (Noto Color Emoji).
- Widget redesign: rounded numerals and headings, Weather in the colours of the sky (with a 5-day range-bar
  forecast), Android-style toggle tiles, fuller Battery / Favourites layouts, readable Tinted cards; fixed the
  clipped small clock, "-0°" and the Smart Stack dots over content.
- Home Screen placement like Android: icons and widgets go in any cell and stay there (no reflow), items
  make room only when you hold over them, a drop outline shows where it lands, the dock is a drop target,
  long press without moving opens the app menu (Open / Remove / Edit Home Screen).
- Settings and Phone use the enzim icons (Settings' panel; a new handset Phone icon).
- Shell styles: **Classic** and **Frame** (rounded Home window in a frame; App Library / Control Center
  grow out of the frame's bands), with frame colour, side width and corner options.
- Home: pages, widgets (Clock, Weather, Calendar, Batteries, System, Notes, Quick Toggles, Now Playing,
  Favourites, Smart Stack), jiggle-mode editing, icon / grid sizes, wallpapers incl. photos.
- App Library with universal search (apps, settings, people, calculator), search bar at the bottom that
  rides the keyboard; floats over the list.
- Control Center (tiles, sliders, media), notifications (stacks, swipe to dismiss, history), volume HUD.
- App switcher with snapshot cards, quick switch along the home bar, launch / go-home zoom animations.
- Lock screen with PIN, glass clock, notifications; screen on/off iris; alarms ring over it.
- On-screen keyboard; apps resize above it (no Home showing through), one keyboard (the main shell's).
- Liquid glass materials (optional) across Home, Control Center, App Library and the switcher.
- Settings app (own process): Network, SIMs and mobile network, Bluetooth, Display & Wallpaper,
  Appearance & Home, Sound, Notifications, Security & Lockscreen, Battery, Screen Time, Apps,
  Android apps, Control Center, About. Remembers each page's scroll position and its last page.
- Phone app (calls, recents, contacts, dual SIM), Clock app (alarms, world clock, timer, stopwatch).

## Phone integration
- In Access Point Names, tap a data profile to make it preferred. A check marks the current choice. Tap the pencil to edit a profile without selecting it. Read-only profiles have no pencil.
- Settings → SIMs & mobile network → a SIM → Access Point Names shows the preferred data APN and lets you add, edit, select, delete or restore carrier profiles.
- **No "Discover Trust"**: LineageOS's Trust notices (its onboarding and warnings, which open Android's
  Settings) are hidden and dismissed; the module marks the onboarding as seen.
- **A fingerprint that doesn't count vibrates lightly**: an unknown finger, a partial or too-fast
  read, or the sensor locking out after too many tries plays two light ticks (once per touch).
- **Phone services 1.9**: `dev.enzim.Phone1.TextsLater` (texts the phone sends at a time, from an
  exact alarm, whether or not the app still runs) and `dev.enzim.Phone1.Blocking` (Android's blocked
  numbers), both behind the "messages" permission.
- **Send a text later** (Messages: the clock beside Send): in an hour, tonight or tomorrow morning;
  an exact alarm sends it even with the phone asleep (and after a reboot). Scheduled texts show at
  the end of the conversation with Cancel.
- **A contact's own ringtone**: Phone → Contacts → a person → Ringtone; Android's ringer plays it
  when they call.
- **Call screening**: an incoming call shows *Screen*: the phone answers with the microphone off,
  greets the caller, asks their name and reason, and shows their words as they speak;
  *Pick up* makes it a call, quick answers are spoken for you, *Spam* blocks the number. Callers
  not in Contacts can be screened or silenced by themselves (Settings → SIMs & mobile network →
  Calls). Android's call audio interception (`CALL_AUDIO_INTERCEPTION`, the app is privileged); the
  phone's voice is Kokoro (bundled clips).
- **An answering machine**: after 15 or 25 s of ringing (off by default) the phone takes the
  message itself; it's in Recents as text under the call. No audio is kept.
- **Call recording**: *Record* on a call records both sides into one file (Opus, in Documents →
  Call recordings) and writes a transcript of both; Recents shows it with *Play*. Saying "this call
  is being recorded" into the call is a setting, off by default.
- **Calls from Android apps (WhatsApp, Signal, Telegram…) on the call screen**: an app's call rings on
  the shell's call screen like a phone call (the screen wakes; "WhatsApp call" under the caller), and
  Answer / Decline / Hang up reach the app. Calls apps place through Android's Telecom (self-managed)
  are followed as Telecom calls (mute, speaker, hold work through it); apps that only post a call
  notification have their own Answer / Decline / Hang up actions fired, and answering opens the app's
  call screen in the Android frame; mute and speaker on the call screen work for those too (Android's
  microphone mute and call audio route, put back when the call ends). The oldest kind, a call
  notification with only the app's ringing screen, rings the same way. "Open app" on the call screen
  shows the app (video, chat) with a green "Call" chip back to the call screen; a call started inside
  the app keeps the app in front. The app's duplicate incoming-call notification is left out. An
  app's ringing screen that Android starts on its own display (phone locked or asleep) no longer
  covers the shell: the call screen comes back in front, and the app's task moves into the frame when
  opened.
- **On the lock screen**: an app's call is answered on the call screen without unlocking; the app
  itself (its chats) opens only once unlocked ("Open app" asks to unlock first), as on other phones.
- **Android apps' calls in Recents**: calls in WhatsApp, Signal and other apps are added to the call
  history as that app's ("WhatsApp · Missed", "Signal · Incoming 2:14"): missed, declined, incoming
  and outgoing, unless the app logs them itself. "Call in WhatsApp" calls back through the contact's
  own call entry in that app (the one its contacts sync adds), else opens the app. Tested with a test
  app ringing every way (incoming, outgoing, answer, decline, hang up on either side, screen off, lock
  screen, call back).
- **Linux apps open links in Android apps**: what a Linux app or the browser can't open itself goes
  to the Android app that takes it, shown in the shell's Android frame: an app's own scheme (an OAuth
  sign-in answering the Android app that started it, which gets it even when other apps share the
  scheme), `intent:` and `market:` links. As on Android, a web link goes to an app only when the app
  is verified (or approved) for its domain. The browser hands such navigations on (the engine stops
  them) over the shell's link socket, `/tmp/enzimos-open-link.sock` (it runs on its own bus); its call,
  text and mail links go there too, to Phone, Messages and Mail. Other apps use `enzimos-android-open`
  (also the desktop entry for `intent:` / `market:`) or the phone service's
  `dev.enzim.Phone1.AndroidApps` (API 1.6). Tested with an Android app's sign-in round trip.
- **Android apps open things in the Linux apps**: enzUI is the default for what Android apps open:
  web links (Browser; enzUI holds the browser role), mail links (Mail), images, video, audio, PDF and
  EPUB (Photos, Music, Reader: a file in the shared folders opens in place, anything else is copied
  to the app's hand-over folder first), a new calendar event (Calendar, as a one-event import to
  confirm), alarms and timers (set right away, the shell's Clock shows them). The app opens in front
  like a launch from Home.
- **No stock duplicates**: the stock LineageOS apps the shell replaces are turned off (Messaging,
  Contacts, Clock, Calculator, Calendar, Music, the PDF viewer, besides the launcher, browser and
  gallery; the module's removal turns them back on), and the stock Phone and Messages apps'
  notifications (voicemail, texts) no longer show beside enzUI's while enzUI holds their role. The
  stock Phone app stays enabled, hidden: it is Telecom's fallback call screen. Settings, Camera,
  Recorder, the file picker and SIM Toolkit stay.
- App Link: the phone's Android apps in windows on a Linux PC (Settings → Connected Devices → App Link;
  PC client: an enzUI app, `tools/applink/desktop`). Each app runs on its own virtual display sized like its PC window and
  follows window resizes (re-laid out at the new size); H.264 hardware encoding, VA-API decoding straight
  to the GPU (DMA-BUF, no copies; CPU fallback); touch,
  scroll, Back, keyboard and text; pairing code with lockout, LAN discovery.
- Calls, SMS (default SMS app, dual SIM, MMS receive), contacts, call log through Android.
- `enzimos-phoned` (dev.enzim.Phone1, API 1.5): texts, calls, contacts, SIMs, location, sensors, camera,
  microphone, recording, for Linux apps, with per-app consent (Chats has a system grant for texts).
- Android apps: install (F-Droid / Aurora / files), manage, open inside the shell's frame; their
  notifications mirrored.
- Alarms through Android's AlarmManager (fire from Doze), ringing screen in the shell.

## enzim apps (phone layouts, local forks)
- Touching a schedule or a list that is still moving only stops it. In Calendar it opened Quick add.
- A double tap on Close no longer presses the button behind the dialog.
- Reader shows the whole document name with large text; Browse library is in the menu while you read.
- Music's title bar has at most two buttons and the menu. Sorting, shuffle and the page's other commands are in the menu, which says when a command is for the playing track.
- Photos' viewer keeps Favorite and Info in the bar and the rest in the menu.
- Reader shows a document's whole name when it fits.
- Every app has the same title bar on the phone: one line, one title size, at most two actions beside the title and the rest in the menu. A thin line appears under it when the page is scrolled.
- Reader, Text and the Files list shorten a long file name in the middle, so its ending stays visible; in Reader, tap it to see the whole name.
- Task Manager's graph labels no longer cut off their numbers.
- Photos opens with a smooth scale transition, reveals neighbouring photos 1:1 on sideways swipe, supports double-tap zoom and drag-down dismissal with spring-back on early release, keeps viewer and editor controls readable in Light mode, preserves thumbnails during pinch-zoom, and hides the bottom bar while selecting.
- Music's phone mini player keeps Play and Next so track names stay readable.
- Calendar's three-day heading reflects only the visible days instead of the full week span.
- Store's compact featured cards put the icon beside the title with a trailing action, and list rows grow with text size so verification lines never clip.
- Reader shows Library once on phone and gives the open document title the full bar width.
- Files revalidates a vanished folder on return and offers a Retry button on folder load errors.
- Task Manager shows a plain CPU temperature label on phone without raw thermal paths or "unlabelled".
- Calculator leaves immediately on a rapid second Back after hiding the keyboard.
- Files keeps the name you are changing above the keyboard.
- Calendar asks before discarding an edited event and closes untouched events immediately.
- Calendar calls its three-day view “3 days”.
- Photos closes the sidebar first on Back and asks before discarding a new album name.
- Photos keeps the Albums title visible with secondary actions in the menu.
- Files warns before Back discards an edited name.
- Back cancels Reader’s file chooser so it can reopen immediately and won’t appear over another app.
- Reader lists the Documents filter once.
- Calculator keeps the conversion result and error messages visible above the keyboard.
- Store shows the featured app without an empty artwork panel.
- All fifteen apps have the desktop's latest features and fixes, among them: Photos' Recently deleted and RAW, JPEG XL and Photoshop images; Mail that never sends an unconfirmed message twice; Chats' room invitations and a newer Matrix encryption library; Calendar's start and end in one place; Files' Open With search and undo of whole operations; Text that keeps the text of a deleted file; video frames saved to Screenshots; Remote's single connect window. Everything grows with the text size chosen in Settings, and there are more languages.
- The apps' Settings name the open page in a field at the top that lists the others, instead of a list to go back to.
- The apps include the desktop's changes up to their current releases: translated strings, screen reader support, printing from Files and Photos, AVIF photos, cover sidecars and ReplayGain in Music, encoded mail headers, emptying the Trash after 30 days, and Store's finer install progress.
- Photos saves about 42 MiB of installed space by sharing XML, ICU and AV1 libraries with its Flatpak runtime.
- Browser address lookup failures show a retry page with connection or spelling advice. Destination restrictions still apply.
- **The enzim apps are Flatpaks**: Text, Mail, Chats, Videos, Music, Photos, Calculator, Calendar,
  Reader and Remote come from enzimOS Mobile's Flatpak channel (`enzimos-mobile`, alpha) and update
  in Store, which lists them under enzim Apps; Files, Terminal, Task Manager, Store and the browser
  stay system packages (a sandbox would take what they are for). The installer and the next system
  update install them and move each app's data into its Flatpak folder (`enzimos-flatpak-apps`); an app
  whose Flatpak can't be installed yet stays as it was. In the sandbox the apps keep the phone's
  theme and font, their stored passwords, the hardware video decoder (Videos, Music, Photos) and
  their phone permissions (Chats' texts, Calendar's calendars).
- **Store: Open works on the phone**: it went through `systemd-run --user`, and the phone has no
  systemd user manager; `flatpak run` is started directly there.
- **Store: one progress run per install**: an install with a runtime or extensions counted each from
  0 to 100%; Flatpak's steps (2/3) now make one run. At phone width the progress takes the row under
  the title, with Cancel at its end (it sat cramped at the left).
- **Files keeps one header**: every folder, Places included, has the same large-title header; a
  subfolder only adds Up before the name, so the header no longer changes size and style.
- **One header style**: every app's main screen shows the same large bold title (Files, Music,
  Mail, Remote, Photos, Reader, Store, Chats, Calculator now as Text, Videos and Task Manager);
  sub-pages keep the back-button app bar, and Calendar, Terminal and Browser keep their working
  headers (date navigation, the terminal, the address bar). Photos' All / Months / Years moved
  into its ⋮ menu on the phone.
- **Chats is the texting app**: what the built-in Messages did is in its SMS account: the SIM a
  conversation sends from (a chip beside the field with two SIMs), sending later (the clock beside
  Send; waiting texts show over the field with Cancel), a scam warning with Block for an unknown
  number's suspicious texts, and an Unknown filter (numbers that aren't contacts and that you
  haven't written to). `sms:` links open the conversation, in a running Chats too.
- All 15 apps rebased onto their upstream main (commits upstream merged in its own form dropped). Chats starts with no sample workspace on a phone (and offers Add account with no account);
  Music's empty library is centred and its player bar waits for something to play; Reader's empty
  library has Open File; Files' Trash / Network / Download Manager don't repeat their title; Calendar's
  agenda rows line up without a location; the browser takes its page density from enzUI's viewport
  scale.
- Bottom bars float: a frosted glass pill over the page (iOS-like) in every app with a bottom bar; pages scroll
  under it and their last row scrolls clear of it. Settings → Appearance → Theme → Tab bar switches between
  Floating glass and Solid, live. Title-bar actions end 4 px from the edge (were 16 + padding).
- One phone style across the apps: sections in a bottom bar swipe sideways (Mail, Photos,
  Music, Store, Files, Task Manager, Chats); Store's featured carousel swipes without tapping the banner; plain
  app bars with a 22 px title and the navigation-drawer menu icon; Back closes the top thing first in every app
  (menus, confirms, settings sub-pages one level, then pages; Store no longer loops on Search, Photos' Cloud
  page and Video's Plex browser close); Files' bottom-bar sections start a fresh Back history; Photos resizes
  thumbnails by pinch (no floating −/+); Music's radio / podcast genres and countries are one chip line (they
  took half the page) and its title shows; Chats' filters are a labelled bottom bar (All / Unread / Archived)
  with accounts as chips; Text's settings sheet shows every setting. Swipes in Calendar
  (periods), Calculator (modes), Photos' viewer (photos) and Reader (paginated pages); Store's search panel fits
  the screen; Task Manager's bottom bar no longer taps the process row behind it; Photos' Albums has a title and
  a proper empty page; Reader, Store and the other root pages share one large title at a 16 px margin; Back at
  Task Manager's root goes Home (its live charts kept the compositor from seeing that Back did nothing);
  Calendar's / Photos' title-bar dropdowns are plain "Week ⌄" / "All ⌄"; drawers are Material width.
- Browser pinch is smooth: the page's last frame is scaled on the GPU while the fingers move (no more
  10 % jumps), the page zooms once as they lift, and new frames are held back until one shows the zoomed,
  re-scrolled page, so the picture changes once, without a stray frame.
- Pinch zoom, tested on the phone with real two-finger input (`tools/dev/pinch.sh`): Browser (page zoom
  50–300 %, anchored at the fingers), Photos (image viewer zooms about the fingers), Reader (pages zoom
  around the fingers instead of jumping to the page top), Files (list / grid zoom steps), Terminal (text
  size; a pinch's lifts no longer click or bring up the keyboard). Android apps in the frame pinch too.
- Browser, immersive view on the phone: a tap just inside the screen edge brings the sidebar out (and back);
  the edge strip was a mouse-only area, so a finger's tap went through to the page.
- Fixed: YouTube's full screen in portrait left the video at its inline size at the top. The player lays
  itself out with script while the browser is still resizing the view for full screen; the page now gets a
  `resize` event 350 ms and 900 ms after entering or leaving full screen (3 / 3 runs centred on the phone).
  (`<video>` / container full screen were already right; the earlier "1.2× cropped" reading was wrong: the
  test clip's left bar is black.) enzim-iced's `window::scale_factor` reports the scale the window is laid
  out at (window × application).
- Browser: the bundled-helper integrity cache only remembers a file unchanged for 2 s: with this kernel's coarse
  timestamps a same-size rewrite in the same tick reused the "verified" result (its test failed on the phone).
- Browser: date / time fields inside frames (booking widgets, embedded forms; same- or cross-origin) get
  the picker too, centred on the page; the choice goes back through the top frame to the frame holding
  that click's one-time token.
- Fixed: the browser's PDF viewer failed every PDF as "damaged" and Photos failed videos (duration,
  thumbnails, edits) and HEIC / AVIF / RAW files: their helpers ran in bubblewrap, which can't start on
  the phone's kernel. They now run without it there, under the same resource limits (browser: as `enzimweb`).
- Browser: a tab opened only for a download is saved as a new tab, so restoring the session no longer
  downloads the file again.
- **Browser** (enzim Browser, WPE WebKit 2.55 cross-built for the phone): pages load, scroll by touch and
  follow the system theme. Phone layout: the address bar on top (site identity, bookmark star, page tools
  folded behind one button), tabs / back / forward / reload / assistant / downloads / menu in a bottom bar;
  Back closes the top panel, then goes back in history, then leaves to Home. It runs as an unprivileged
  `enzimweb` user on its own session bus (the kernel cannot host WebKit's bubblewrap sandbox).
- Browser: sharp pages (WebKit now renders at the screen's density, not 1x stretched); mobile sites by
  default with a per-site "Desktop site" switch in the menu; a tab switcher of page cards (two columns,
  tap / ✕ / swipe away / long-press menu) with the tab count on its button; pull down at the top of a
  page to refresh; swipe the address bar sideways for the previous / next tab.
- Browser, touch: tabs close with an always-visible ✕ and move from their long-press menu (the tab list
  takes the page's place); long press on a link / image opens its menu, on text selects the word (Copy,
  Search, Select all); Back closes menus, the assistant, developer tools and immersive view first and
  restores an edited address.
- Browser: the address bar shows the site without `https://` / `www.` until you edit it; a thicker
  page-load line inside the page's top edge; tab-switcher pictures are kept across restarts.
- Browser: Reader view and Translate page in the phone menu; local files, reader view and page source
  load (they were blank: the 4.19 kernel lacks `openat2`); tabs opened in the background render sharp.
- Browser: Back on a tab a page opened (a link in a new tab, reader view, its own Settings) closes it
  and returns to the page; reader view names itself in the address bar and drops the duplicate title.
- Browser: a long press on text can grow the selection to its sentence or paragraph; copying says
  "Copied".
- Browser: a playing video or song shows in the lock screen's and Control Center's media card, with
  play / pause / skip.
- Browser: website notifications appear in the shell's notifications.
- Browser: websites see a touch screen (no hover, coarse pointer), so they drop hover-only menus and
  previews, as on any phone browser.
- Browser: "Add to Home screen" puts a website on the Home screen after you confirm it in the
  notification (its long-press menu can delete it again); dropdown lists are finger-sized.
- Browser: fixed "Close other tabs" leaving the kept tab unable to load; a Home-screen shortcut (or
  another app) opening a page that is already open shows its tab instead of a duplicate.
- Touch-sized controls in every app (theme-driven); Calendar on a phone moves ‹ Today › beside the
  period title so the bar keeps the view picker, search and New event at finger size.
- Calculator (thumb-sized keypad, no keyboard over it), Calendar, Reader (pinch-to-zoom pages),
  Terminal (pinch sets the text size; Back goes Home), Remote; all with phone Back. They replace
  GNOME Calculator, GNOME Calendar, Okular and the old Terminal build on Home and in the App Library.
- Files, Text, Mail, Chats (with SMS), Music, Videos (Plex / Jellyfin / Emby), Photos, Store (Flatpak),
  Task Manager. Phone layouts keep every original function (titlebar actions and menus, sidebars as
  drawers or pages); system Back closes the top thing first; long press opens context menus.
- Media playback through GStreamer (good + libav plugins).

## Framework (enzUI / enzim-iced forks)
- Apps draw their first frame in the phone's light or dark look, also as Flatpaks (`ENZ_COLOR_SCHEME`).
- Long descriptions in a keyboard shortcut list wrap.
- Questions such as Save or Discard come as a card near the bottom with full-width buttons, and no label is cut off at larger text.
- The file chooser opens a folder you tap, and Save goes into the folder on screen.
- enzUI, enzim-iced and the WebKit adapter include the desktop's latest changes, with the phone's layouts, touch sizes and glass kept.
- **Upstream fixes merged into the phone branches**: iced's enzim branch (AccessKit with expansion
  state, value text and whole-text edits; cheaper clipped and gradient drawing), enzUI's lazily
  parsed built-in translations, Smithay's text input that doesn't panic on unknown values, overflow-
  safe damage areas and xdg-foreign role checks, and the Venus proxy's descriptor-count check and
  socket shutdown on a failed reply. Apps: Files reports names it skips in a bulk rename, Mail adds
  a Date header to sent mail and focuses search with Ctrl+F, Music reads ADTS properties at frame
  boundaries, Photos applies EXIF time-zone offsets, Reader bounds PDF rasters for extreme pages,
  Text's whole-word search respects punctuation, Videos toggles full screen with F11, Task Manager's
  French plural is fixed. Every app, the shell, the Android app's App Link and the WebKit adapter pin
  the same enzUI, iced and AccessKit.
- **A large title after Back keeps its room**: the title bar counts the leading controls (Back) in
  the room it reserves for a phone's large title, so "Documents" isn't cut; actions fold into ⋮ first.
- **Large titles and number avatars**: a title bar's `phone_large_title` (the large title, which
  keeps the room its text needs; extra actions fold into the menu); avatars of a phone number
  show a person glyph instead of "+".
- **Scrolling over a form doesn't open the keyboard**: a touch that lands on a text field and then
  travels (or that a scroll container takes over) gives the focus back; a tap still focuses.
- **On current mainline**: the iced, enzUI and WebKit adapter forks and every app's phone branch are
  rebased onto their mainline, which took over much of the phone's touch work (taps against scrolls,
  pinch in the image viewer, table touches, long press in web views). New from mainline: text editors
  scroll by touch and select on a long press, terminals scroll by touch, windowed lists keep their
  touch scroll, the schedule grid scrolls by touch, file drags wait for a touch hold.
- enzUI rebased onto main 05e1b1f, its iced onto 72167eb, the WebKit adapter onto e7b7645 and the
  desktop shell onto e43f5fb. A tap on a select-all-on-focus field (the browser's address
  bar) keeps the selection: typing replaces the address instead of appending to it.
- enzUI (mobile): buttons and icon buttons lifted to the touch minimum draw at
  `sizing.min_control_visual_height` inside it (Material's 40 dp in 48 dp; 0 = desktop / upstream unchanged);
  `page_swipe` / `phone::enz_swipe_pages` / `enz_nav_pages` (swipe between sibling pages; sideways lists,
  carousels and sliders keep their own drags, a long press never swipes); `enz_chip_row`; on a phone the title
  bar is plain (no glass island), titles 22 px, the sidebar toggle is the "menu" icon. enzim-iced: scrollable
  reports `sideways_press`. The carousel hides a claimed swipe from its page body (no tap on lift).
  Phone defaults: 16 px side margins, Material-width drawers, 48 px sidebar rows, popovers within the screen,
  no hover tooltips, the ← arrow in settings sub-pages, date fields at the touch height. Fixed: a finger
  landing outside a table's or list's viewport tapped a row scrolled out of view (Task Manager's bottom bar).
- enzim-iced: `FontSystem::set_sans_serif_family` re-points `Font::DEFAULT` and advances the font version, so
  every paragraph shapes again in the new face (the phone shell's UI font).
- enzim-iced: a static backdrop (`Material::backdrop_key`, enzUI `EnzSurface::static_backdrop`): glass over a
  backdrop that doesn't change (a wallpaper) is blurred once and composited from that cache wherever it moves,
  with no copy, filter pass or render-pass break per frame; dropped as soon as a frame doesn't use it.
- enzim-iced: opt-in idle frame cap (`ICED_IDLE_FPS`, `iced_winit::idle_cap`): a window redrawing with no input
  for 1.2 s draws at most that often; touch / pointer / keys lift it at once. The browser launches with 30: a
  page's endless little animation (Wikipedia's pulsing dot) cost browser 65 % + compositor 46 % CPU, now
  54 % + 31 % (10 fps would be 23 % + 11 %; 30 keeps video, capped at 30 fps here, whole).
- Touch: hover-revealed buttons (row close / delete / edit) always show on the phone, small icon buttons
  are at least 40 dp, drop-downs no longer open when a scroll starts on them, popovers keep off the edges.
- State files save for non-root apps on the phone's 4.19 kernel (unprivileged `linkat(AT_EMPTY_PATH)`
  fails with ENOENT there; it now falls back to `/proc/self/fd`).
- Touch targets from the theme: `sizing.control_scale` and `sizing.min_control_height` size every
  control (tabs, buttons, fields, menus, rows, checkboxes, calendar cells); Settings → Appearance →
  Touch targets (Desktop / Compact / Default / Large).
- Two-finger pinch widget; read-only fields don't call up the keyboard; buttons can fill a row.
- Touch: Android-style flings, iOS-style rubber-band overscroll, scroll-vs-tap discrimination, controls
  act on lift, long-press menus, in-app file chooser on the phone (xdg-foreign in the compositor).
- Phone widgets: bottom navigation, page headers with Back, large titles, chip bars.

## Compositor
- The app in front has the keyboard focus from the start, not from its first touch, so Photos shows new pictures as soon as you come back to it.
- The status and navigation bars take an opening app's colour once it holds still, without a dark strip above a light app.
- The status bar takes a light app's colour shortly after a cold start; it could stay dark until something else moved.
- Glass with blur costs far less: the blurred picture behind Control Center and the App Library is small and reused while nothing under it changes. In a test on an Adreno 660, Frosted needs about 40 % less graphics work in Control Center and 55 % less in the App Library, and looks the same.
- The launch icon disappears when the first app frame replaces it.
- The foreground app resizes as the keyboard moves.
- A second Back swipe while the keyboard closes reaches the app.
- Videos stays visible when playback starts.
- A diagonal swipe into Recents keeps the card under your finger until it reaches preview size, then moves it with resistance.
- **Steady bars over apps**: the strips above and below an app keep one colour, the app's own
  solid edge (its header), applied when two samples agree; video or photos passing under the edge
  no longer change it (a busy edge from the start gets black). The status bar's ink follows it.
- **Back swipe with a bubble and a tick**: swiping in from a side edge slides out a bubble with an
  arrow at the finger, growing toward the point where Back counts; past it a short vibration arms
  it, pulling back disarms it. Released armed, Back; released short, the bubble slides away and
  nothing happens. (Android's own back arrow stays off: its gesture is disabled under the shell.)
- Swipe up from an app (Home / app switcher) follows the finger: the card's bottom edge moves exactly with
  it (it ran ~1.1x ahead) and sideways 1:1; touches are resampled to each frame's time from their own
  touchscreen timestamps (frames showed whatever batch arrived: a still frame, then a double step). Frame
  hitches removed: the unused `switcher_armed` message (made the shell redraw mid-gesture), shell frame
  callbacks held while the finger drives the swipe, hibernated apps' card textures uploaded at load, a
  high-priority EGL context, the render loop at urgent-display priority, the panel kept at its top refresh
  rate while anything moves (Android switched 144 / 60 Hz under the finger).
- Cold-start launch smooth: the launch screen now grows out of the tapped icon in the compositor (a rounded
  card in the shell's background colour, display rate, app-window corner rounding) instead of the shell
  redrawing Home at ~20 fps while the app loaded (3 frames of growth before). An app arriving mid-way takes
  the zoom over; a slower one gets the shell's icon + "Opening…" screen at ~0.5 s, which replaces the card.
- Two-finger input: a pinch no longer pops the keyboard (or closes an open one); the next plain tap shows it.
  The Android app frame forwards a second finger (multi-pointer MotionEvents), so Android apps pinch.
- An app minimizing itself goes Home (the browser does on Back with nothing left); Back reaches the
  enzim Browser (`org.enzim.`).
- Render on demand (idle ≈1 % CPU), GPU backdrop blur and glass lens, rounded clips, edge-to-edge app
  bars, per-app scaling, wp_viewporter, xdg-foreign, text-input-v3 with keyboard auto-show guards.
