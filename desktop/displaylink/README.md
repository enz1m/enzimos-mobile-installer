# Desktop mode over a DisplayLink dock

The phone has no DisplayPort over USB-C, but a DisplayLink dock is a USB device with its own
(closed) protocol: DisplayLink's userspace driver, **DisplayLinkManager** (aarch64, from the
"USB Graphics Software for Ubuntu" package), compresses frames and sends them over USB with libusb.
On a PC it takes those frames from **evdi**, a kernel module plus `libevdi`. This kernel only loads
signed modules (`CONFIG_MODULE_SIG_FORCE`), so evdi can't load. Instead:

- `evdi_shim.c` is a stand-in `libevdi.so.1` (the evdi 1.15 API). DisplayLinkManager `dlopen`s it,
  and the shim answers like an evdi device: it takes the monitor's EDID and sets the mode.
  Frames come from a file the compositor writes (`<app cache>/desktop-fb`, shown as
  `/androidcache/desktop-fb` in the chroot). The header layout is in `desktop.rs`.
  The shim writes the monitor's mode back into that header.
- libusb is rebuilt **without udev**. Arch's libusb enumerates through libudev, which finds nothing
  in the chroot (no udevd), so DisplayLinkManager quietly exits.
- The compositor (`app/src/main/rust/src/desktop.rs`):
  - It watches for a DisplayLink device (vendor 0x17e9, through Android's UsbManager; apps can't
    read sysfs) and runs DisplayLinkManager in the chroot while one is plugged in.
  - When the shim reports a monitor, it switches its output to the monitor's size and renders
    offscreen into the shared file.
  - The phone panel shows a dimmed "Desktop mode" card, `CompositorActivity.desktopMode`.
  - Touches on the panel map onto the whole monitor.

Install or update: `desktop/displaylink/install.sh`. It downloads the driver (sha256 checked),
builds libusb and the shim, and copies them to `/opt/displaylink` in the chroot.
Logs: `/data/local/tmp/displaylink.log` (the shim's `[evdi-shim]` lines). DisplayLinkManager's own
log in `/var/log/displaylink` is encrypted.

Test without the compositor: run DisplayLinkManager by hand without `ENZ_EVDI_FB`. The shim then
shows a moving test pattern.

## Mouse

In desktop mode the activity takes pointer capture, so the dock's mouse sends relative motion.
The compositor moves its own cursor on the monitor and sends Wayland pointer events: motion,
buttons and wheel. Clicks also move keyboard focus.

## Android apps

The Android app the phone runs (on its own virtual display, `android_apps.rs`) becomes a desktop
window too (`forward_android.rs`): its frames are read back from the render thread's texture
(≤ 30 fps), the window's mouse input goes to the app's helper as touch, the right button as Back,
keys as Android key codes. Opened in desktop mode, its display has the monitor's scale and 240 dpi.

## Notifications

The phone's notifications (those that would show a banner on the phone) also go to the desktop
session's bus (`<cache>/hypr-run/bus`, root allowed; `desktop_notify.rs` in the phone shell), where
mako shows them (`mako.conf`). The desktop shell's own notification server needs its launcher's
session receipts, which this preview session doesn't have. mako's D-Bus activation file is removed
(and kept out by `NoExtract`): on the phone's bus it would take the name from the phone shell.

## Calls

A call (ringing or live) pauses desktop mode: the phone UI with the call screen is back on the
panel, the nested desktop hidden but running; it returns as it was afterwards. Meanwhile the monitor
shows the last desktop frame dimmed with an "On a call" notice (`desktop::show_call_notice`, a
coverage mask made by `tools/dev/make_call_notice.py`).

## Touchpad

With the desktop session up, the phone's screen is a touchpad (`touchpad.rs`): one finger moves the
cursor, a tap clicks, a two-finger tap right-clicks, two fingers scroll, a tap then press drags.

## Keyboard

A USB or Bluetooth keyboard's keys (all but Back and the volume keys) go to the focused Wayland surface as
evdev codes (the scan code, or a table from Android key codes). In desktop mode that is the nested
desktop. Android keeps Meta (Super) combinations, so the launcher (fuzzel, `fuzzel.ini`) is on
**Alt+Space**; Super+Space and Super+D are bound too for when they arrive.

## The desktop session

When the monitor appears the compositor runs `desktop-session.sh auto` as root. It is installed into
the chroot's `/opt/displaylink` by `hyprland-nested.sh`, which also runs it by hand:
`auto | start | shell | run <app> | stop | status`. The session is a fresh nested Hyprland, plus the
enzimOS desktop shell when it is installed:

```sh
desktop/displaylink/build_desktop_shell.sh      # cross-build enzimos-shell (aarch64, its pinned revisions)
desktop/displaylink/install_desktop_shell.sh    # → /opt/enzimos-shell in the chroot (bin, config, assets)
```

and the compositor it is built for, the enzim-hyprland fork with the shell's scene plugin:

```sh
desktop/displaylink/build_desktop_compositor.sh  # cross-build enzimos-hyprland + its libraries + the plugin (aarch64)
desktop/displaylink/install_desktop_compositor.sh  # → /opt/enzimos-hyprland in the chroot (bin, lib, RPATH)
```

The build takes the revisions the shell pins (its `vendor/` gitlinks; the forks come from
`~/Projects/enzim_all/os`), compiles with clang against a sysroot streamed from the phone's
chroot (Arch packages carry their headers; plus the matching gcc package for libstdc++), and
applies `patches/` on top (a nested-output fix from upstream aquamarine). Everything installs
under `/opt/enzimos-hyprland`, so Arch's own Hyprland stack stays untouched. The session uses it when
it is there, loads the plugin (`enzui-pointer-events.so`; it needs `ENZUI_DESKTOP_SESSION` in the
compositor's environment) and gives the shell `enzimos-hyprctl`. The shell's Apps run
`scripts/launch-desktop-app`; the phone installs its own (`launch-desktop-app` here), which starts
the phone's builds of those apps with the user's own config and the phone's session bus.

Apps started on the desktop (the shell's Apps, Alt+Space) run as the phone's own apps: the desktop
writes the app's desktop-entry id into a FIFO in its runtime dir (`<cache>/hypr-run/phone-launch`,
made by the session) and the phone shell starts it like a tap on its Home would (as root, with the
user's data and the phone's bus; one instance, shared with the phone), in its desktop layout; window
forwarding then shows it. Only apps in the phone shell's own list are accepted; that list is written
beside the FIFO (`phone-apps.tsv`) for the Alt+Space menu (`phone-apps`, fuzzel in dmenu mode).

`phone-desktop.lua` is the shell's own compositor configuration, with the monitor set to the size
the phone gives it.

The phone's open apps become windows of that desktop (window forwarding: `forward.rs`,
`forward_host.rs`): frames, titles, popups, configure / close and the apps' cursor shapes
(`wp_cursor_shape_v1`) go across, input comes back on a second seat. See AGENTS.md.

To check what goes to the monitor, `monitor_shot.sh NAME [scale]` writes `build/shots/NAME.png`.

