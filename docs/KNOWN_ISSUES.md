# Known issues

Open problems, roughly by importance. What's missing altogether (against the desktop, iOS and
Android) is in [GAPS.md](GAPS.md).

## Security
- [Emergency alert checks](SYSTEMUI.md#wireless-emergency-alerts) used synthetic messages at the receiver. Modem delivery, region and carrier filtering, PIN lock, alerts during calls and notification-only alerts still need testing. Android reported playback and vibration. Speaker output and motor response need a physical check.
- Android 15 and 16 keep SystemUI pending [device validation](SYSTEMUI.md). The boot check covers initial registration only. A reboot before registration also triggers recovery, which stays active until an administrator clears the pending file.
- Physical fingerprint matching still needs a sensor test. The enrollment challenge completed with no prints enrolled. A live host replacement preserved swipe lock reporting, but unlock with a credential and access to locked keystore keys still need checking with the separate keyguard relay.
- USB permission needs a real peripheral for a successful grant. A simulated device returned a denial when absent, including after “Allow once”. Wireless debugging approval was exercised with a synthetic network. An actual unknown network still needs testing. Computer key approval and cancellation were checked over TCP.
- SIM unlock needs testing with a locked card. The keypad was checked with a simulated PUK request.
- **The shell runs as root** (and chroot root is real root on the phone), with phoned, PulseAudio and the
  session bus. The enzim apps run as the ordinary user `enzui` (one user for all of them: no per-app
  users or sandbox; they can call the root shell's D-Bus methods). The shell's switch to a user of its
  own is the next step (docs/SECURITY.md).
- **App Link's traffic is unencrypted** (the pairing code, the video and the input): keep it off on
  networks you don't trust.
- **Browser web content is not sandboxed by WebKit**: the phones' kernels (4.19 on the Mi 10T Pro,
  Android's 6.1 on the Pixel 6 Pro) have no user / PID namespaces, so WebKit's bubblewrap sandbox
  cannot run. The browser and its web processes run as the unprivileged
  `enzweb` user (no capabilities, no_new_privs, own session bus) instead; a WebKit exploit gets that user,
  not root, but is not confined further: it reaches the network, the Wayland socket, the GPU, PulseAudio
  and world-readable chroot files.
- [External decoder confinement](SECURITY.md#external-decoders) blocks network and local sockets,
  writable file opens and further execs. On kernels without Landlock, a compromised decoder can
  still read files available to its uid, including other app data. In-process parsers and WebKit
  are outside this filter. Landlock availability on the 6.1 phone needs a runtime check.
- Files refuses third-party extensions (they need the sandbox). The compositor bridge socket refuses it (only root and the app's own
  uid), and the camera socket and audio / microphone FIFOs are owner-only (0600: the app; root's
  PulseAudio / phoned pass by privilege).

## Platform
- On MaliSX2, the shell’s Vulkan mappings contribute to `VmRSS` but can show zero resident pages in `smaps`. Lock screen effects can raise that counter until the driver recycles buffers. Compare `smaps_rollup` PSS, anonymous memory and DMA buffer sizes alongside RSS when checking for leaks.
- Three phones tested: Mi 10T Pro (Snapdragon 865, Adreno 650, kernel 4.19) on Android 15 and 16
  (LineageOS 22.2, 23.2), Pixel 6 Pro (Tensor, Mali-G78, kernel 6.1) on Android 17, and Galaxy S20 FE
  (SM-G780G: Snapdragon 865, kernel 4.19) on Android 17 (LineageOS 24; installed, not yet used day to day). Other phones
  and Android versions aren't tested (the installer warns). The shell needs Vulkan: Adreno phones
  get Turnip, Mali phones MaliSX2 (the browser runs on Venus there, for buffers it can share); where
  no Mesa driver works, Venus (the phone's own Android driver through the Venus server) comes next.
  Venus has run only on those two phones' drivers; software rendering stays the last fallback (slow;
  the installer warns).
- The scale is a whole number (Wayland's output scale): Auto takes Android's density rounded (440 dpi → 3×,
  320 → 2×, 560 → 4×), so a screen between Android's steps comes out a little larger or smaller than in
  Android (a 1440-pixel 560 dpi screen: 360 dp across at 4×, Android's 411); Settings → Display → Scale
  picks another. Only the two test phones' panels are tested (1080 × 2400 at 2× and 3×, 1440 × 3120 at
  4×; other sizes with `wm size`), and other screens' layouts haven't been looked through page by page.

## Apps and features
- **Contacts and calendars sync, limits**: a repeating event's exceptions made elsewhere (one
  meeting moved) show as their own events; servers with a self-signed certificate aren't
  accepted; iCloud keeps calendars and contacts on two addresses, so it needs two accounts; a
  change on the server reaches Calendar after the next sync (15 minutes) and Calendar's next look
  (2 minutes). Tested against a Radicale server; not yet against Nextcloud or Fastmail. Phone
  calendars' visibility in Calendar is forgotten when Calendar restarts.
- **Quick Share works on the same Wi-Fi network only**: Android phones reach this one over the
  network (mDNS), not over Bluetooth or Wi-Fi Direct. Sending to an Android phone needs its Quick
  Share set to "Everyone" (this phone has no Google account, so "Contacts" can't match it) and
  Bluetooth on here, for the signal that wakes it. Tested between two copies of the service; not
  yet with an Android phone.
- Keyboard: suggestions and autocorrect only in apps that report their field's text (text-input
  with surrounding text; Android apps in the frame use Android's own keyboard). The shell's own
  search field (App Library) shows them from the first letter on (no prediction before it).
  Ukrainian and Hungarian have dictionaries made from a smaller corpus (sentences only):
  suggestions and predictions; their autocorrect only restores accents ("koszonom" → köszönöm).
  No spell-check underlines in apps. Emoji search matches English names only. A typo that is
  itself a word ("go hone") is corrected only when the sentence makes it near-certain; otherwise
  the likelier word is offered first in the strip ("of out" → our); a word the user writes often
  is never corrected that way.
- Android apps' calls: only tested with a test app built to ring the way WhatsApp / Signal do (Telecom
  self-managed calls, call notifications, a ringing screen only), not with those apps themselves.
  A call known only from its notification has no number in Recents (the caller's name stands in) and
  its direction is guessed when enzUI first sees it already in progress (after a restart mid-call).
  Group calls and meetings that run without a call notification (a voice channel, a video meeting)
  aren't calls to the call screen.
- `wl-copy` (Terminal, scripts) often can't set the clipboard: without the data-control protocol
  it needs keyboard focus for a hidden window, which the shell's app handling doesn't give it. The
  compositor doesn't offer data-control, as it would let any Linux app read the clipboard without
  focus. Allowing it for `wl-copy` alone needs to know the client's executable, which the
  compositor (an Android app; /proc is `hidepid=2`) can't read: the shell would have to vouch.
- Desktop portals the phone shell doesn't answer yet: Notification (apps use org.freedesktop.Notifications,
  which works), Background, Screenshot / ScreenCast, Print, Account,
  DynamicLauncher. AppChooser has no list to pick from: the app used before, else the first offered.
- A page redirecting to a web link an Android app is verified for stays in the browser (an app's own
  scheme, intent: and market: links do go to the app). The file chooser shows the Linux home's
  folders, not Android apps' documents (cloud drives).
- Browser, pinch zoom is page zoom underneath (WPE has no visual zoom): the pinch itself is smooth (the last
  frame scaled), but as the fingers lift the page re-lays out at the new zoom, so text can rewrap (~0.3 s
  later); zooming out shows blank around the shrinking picture until then (only the visible part was drawn).
- Browser, touch: no selection handles (a long press selects a word, then its
  sentence, paragraph or the whole page).
- Browser, find in page: the current match is highlighted right, but some of the other matches' marks
  are drawn small and shifted up from their words (WebKit's text-match markers; seen at 3× device scale,
  not on every page).
- Browser video: the hardware decoder's frames reach WebKit's GPU process as DMA-BUFs and the window
  reaches the compositor without a copy (lent buffers on Snapdragon, dma-bufs on Venus), but 1080p60
  shows ~57 fps on Tensor (60 on Snapdragon), and 1080p30 still costs ~72 % of a core across the
  browser's processes and the compositor. A page that reads frames back (a `<canvas>` drawing the
  video) reads uncached memory, slowly. GStreamer apps with their own sink (Videos) get NV12 (1080p:
  ~14 %).
- Hardware video decoding covers H.264, HEVC (8-bit), VP9 (profile 0) and VP8 on Qualcomm's
  downstream msm_vidc driver (installer/media/gst-msmvidc) and Samsung's MFC on Google Tensor
  (installer/media/gst-mfc); AV1 and 10-bit play in software (Tensor's AV1 block, `/dev/bigocean`,
  has no element yet). Qualcomm's video firmware is shared with Android: msmvidcdec follows the
  driver's rules (a session waiting for a size change is never closed), as a firmware restart drops
  every Android codec session too.
- Browser canvas on Mali: a full-screen `<canvas>` redrawn every frame runs at ~37–40 fps (each frame
  is a round trip to the Venus server; ~51–60 fps on Adreno). `WEBKIT_CANVAS_DISABLE_GBM=1` puts
  canvases back on the CPU. CSS animations that nobody touches draw under the idle frame cap
  (`ICED_IDLE_FPS`, 30 fps), as audio and playing video don't.
- Browser, YouTube: HDR and 10-bit VP9 aren't offered (no hardware decoder here outputs them), and
  AV1 plays in software.
- Window presents still copy for apps with a Mesa of their own (Flatpak runtimes) and on phones
  that get the legacy Turnip: they don't know the compositor's lent buffers and present through
  `MESA_VK_WSI_DEBUG=sw` (a whole-window copy per frame).
- Browser (as `enzweb`): downloads
  land in `/home/enzweb/Downloads` and the shell copies each finished one into `~/Downloads`
  (`web_downloads.rs`), so a download takes its space twice until the browser's copy is removed; no
  Bitwarden connector (x86_64 only); sound reaches PulseAudio but playback hasn't been listened to in
  a test; the engine has no PGO and no AV1 encoder (svt-av1); media uses the chroot's GStreamer plugins
  and libsoup, not the fork's patched ones.
- Text: the editor area scrolls with its own code, without the rubber-band overscroll.
- The audible alarm ringtone hasn't been heard in a test (silent test alarms only).

## Settings gaps against Android 15
- Some networks have no internet profile in the system APN list. Under SIMs & mobile network, choose the SIM, open Access Point Names, add the provider’s settings and select the new profile. Reset to default removes custom profiles. Live SIM matching, preferred APN changes, reset and automatic data reconnection still need verification.
- Network: the Wi-Fi hotspot has an enzUI card (its switch is untested: switching it on can turn
  Wi-Fi off on this phone, which the dev setup's adb runs over); USB / Bluetooth tethering, VPN and
  Cast open Android's own screens. No Linux-side VPN (WireGuard in the chroot).
- System: setting the date and time by hand, Android's languages, factory reset and mobile-network reset
  open Android's screens. The shell is English only. Backup is Android's (Seedvault); the Linux
  side's data is backed up weekly while charging with the screen on (and by hand: Settings → Backup
  → Linux, an archive in Documents); a restore brings files back without removing ones made since.
- **Android's own system updates are off** (LineageOS's updater is disabled by the installer and, once
  per phone, the boot service): an update replaces the boot image and with it Magisk's root, which
  enzUI runs on. Untested; back on with `pm enable org.lineageos.updater` (as root).
- Display: always-on display, lift to wake and the screen saver are Android's, shown only where Android
  says the phone has them (none of them seen working with enzUI on screen yet: the Mi 10T Pro has
  no always-on display and no lift sensor); the screen saver is picked in Android's screen.
- Accessibility: Reduce Motion, text size, per-app display size, and Android's colour inversion,
  colour correction and Extra dim (Display → Colour); no bold text, magnification, screen reader or
  captions (Android's TalkBack and magnification would take the shell's touches: not offered).
- Privacy: Location is one switch (Android's); the enzUI apps' permissions are reviewed and revoked in
  Security → App permissions; the Android apps' permissions only in Android's own app info.
- Apps: the default apps page sets the Linux apps (links, mail, folders, pictures, videos, music, PDF,
  text); Android's default-apps screen isn't offered, as it would let Home or SMS move away from enzUI
  (Android apps' own defaults stay in Android's app info). No per-app notification sounds.
- Notifications: a category (Android channel) turned off, and anything of Android's own system packages
  (which Android never lets anyone block), is hidden by the shell only: Android still plays its sound or
  vibration for it. Turning a whole Android app off does stop that (its notification permission is taken).
  Categories are listed once the app has sent one (Android has no way to list another app's channels
  without system rights).
- Safety & emergency: the lock screen's Emergency keypad calls emergency numbers without the PIN
  (Android decides what counts; anything else is refused), checked up to the call button but never
  dialled in a test. A Medical ID (health details, two
  emergency contacts) can be shown from there. Emergency SOS (the power button five times) is
  Android's own, switched in Settings → Security → Medical ID; not tried, as it calls. Also missing: Users, Passwords & accounts.
- Sound: Android apps' own notification sounds (an app's channel with its
  own sound) still play as the app chose, as on Android.

## App Link (Android apps on a PC)
- Android apps only: the phone's Linux apps can't be streamed yet (that needs the compositor to render a
  window offscreen at the PC window's size and encode it).
- No sound from the app on the PC (video and input only); no clipboard between PC and app.
- The stream isn't encrypted (pairing code only); LAN use. Five wrong codes lock pairing for a minute
  (for everyone).
- An app that is open on the phone moves to the PC window while it's open there; closing the window closes it.
- Text the virtual key map can't type (accented letters, emoji) is skipped.

## Desktop mode (DisplayLink dock, or DisplayPort over USB-C)
- A monitor plugged straight into a phone with DisplayPort over USB-C (the Galaxy S20 FE; not the Pixel 6
  Pro or the Mi 10T Pro, which have none) shows the desktop. Tested with one 1440p monitor. Not yet tried:
  a mouse and keyboard on it (they should take the dock's way: the panel's activity keeps focus and the
  mouse), unplugging and plugging it in again, a second monitor. Frames are paced to 60 a second (the
  dock's pace) even on a faster monitor.
- The installer doesn't add the desktop parts yet: `desktop/displaylink/install_desktop_shell.sh` and
  `install_desktop_compositor.sh` by hand (no DisplayLink driver needed for DisplayPort).
- enzUI tells Android to use each monitor it takes as a desktop without asking: with desktop mode switched
  off in Settings, Android then shows its own desktop on that monitor instead of asking.
- Plugging in a monitor enzUI has taken before, Android switches it on by itself and its own desktop (status
  bar, wallpaper) can show for a moment before enzUI's window covers it: Android 17 has no way left to
  keep its decorations off one display.
- The desktop shell runs on the enzimOS compositor build (`/opt/enz-hyprland`, cross-built at the shell's pins)
  in preview mode: no Enzwall (a still wallpaper instead), the shell's Apps list only its own catalog (Files,
  Text, Terminal, System Monitor, Settings; Alt+Space lists every phone app), no document portal (no
  /dev/fuse), no PipeWire (screen sharing). Without `/opt/enz-hyprland` the session falls back to Arch's
  Hyprland, where the shell's fork-only calls fail.
- Desktop notifications are mako banners: a click opens the notification (as a tap on the phone's banner), but there
  are no other actions or replies and no history on the desktop (the phone keeps it); the desktop shell's own
  notification center needs its launcher's session.
- A call (ringing or live) takes the phone's screen back from desktop mode for its length (the call screen
  shows there); the monitor shows the last desktop frame dimmed, with "On a call" (English only, a fixed
  picture), and the desktop session waits behind it.
- Touchpad: no kinetic scrolling of our own (apps glide if they support it), no three-finger gestures.
- Android takes Meta (Super) key combinations for itself; the desktop's own Super bindings never arrive.
- Android apps on the desktop: up to four at once (a fifth replaces the shell's current one), frames read back
  at ≤ 30 fps, the mouse as touch (no hover), a right click is Back. Opening one again raises its window
  (it is reopened, so it comes back at its default place and size).
- Forwarded app windows: SHM apps and apps drawing into the compositor's lent buffers (all of ours), the changed rows copied per
  commit; clipboard is text only (images and files stay in their app), no drag-and-drop across, no subsurfaces.
- Each frame is read back from the GPU (8 MB at 1080p, at most 60 a second) and copied by the shim.
- enzUI apps without a RoundedClip in their tree don't switch to their desktop layout on the desktop (the live
  switch was checked with System Monitor, Calculator and Terminal; the others not one by one).
- One monitor only, no hot-switching of resolution.
- Any full-screen animation on the monitor (a live wallpaper, video) costs the compositor ~1.6 cores: every
  monitor frame is read back whole for DisplayLink. A live wallpaper keeps that up all the time (opt-in).
- The desktop's lock has no idle timeout yet (locking the phone, Ctrl+Alt+L or the shell's Lock lock it).
- Print is Android's (a screenshot of the phone's touchpad card): the desktop's capture is on Ctrl+Alt+P.
- Clipboard history and screen sharing are missing on the desktop (docs/DESKTOP_MODE.md).

## Calls (enzUI call screen)
- Verified with simulated calls (`tools/dev/bridge.sh` simulate_incoming_call with label / sim / other /
  can_hold), a root-sent missed-call broadcast and a real incoming call (rang, answered, ended
  cleanly). Contact names on a real call, Hold / Swap / Merge on a network, call waiting and the SIM
  pick still need real calls to confirm.

## Dev phone specifics (not product issues)
- Standby can only be judged unplugged: on a cable the USB controller holds a kernel wakeup source
  (`a600000.ssusb`), so the phone never suspends (Android's suspend service makes no attempt).
  With the screen off and plugged in, enzUI's own processes are idle (compositor ~0.2 % of a core,
  the shell, phone service and PulseAudio ~0) and hold no wake lock; an unplugged overnight
  measurement is still to do.
- On a DSU slot (the Mi 10T Pro's setup) the data partition is 16 GB: keep the pacman cache empty. A
  plain reboot may boot the primary system instead of the DSU slot.
