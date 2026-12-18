# Desktop mode: what works, what's missing for a full desktop

The phone on a DisplayLink dock runs the enzimOS desktop: the enzimOS compositor build (`/opt/enzimos-hyprland`)
nested in the phone compositor, the enzimOS desktop shell (`/opt/enzimos-shell`, user `alarm`) on it, and the
phone's own apps (root, the user's data) as its windows through window forwarding. This is the catalog of
what a PC's enzimOS desktop has and the phone's doesn't yet, why, and what it takes. Status as of 2026-11-25
(afternoon).

Legend: **done** works on the phone · **partial** · **missing** · *(blocker)*

## 1. Apps on the desktop

| Item | Status | Notes |
|---|---|---|
| Phone apps as desktop windows (forwarding: frames, input, popups, cursor shapes, resize) | done | `forward*.rs` |
| Desktop layout of enzUI apps (sidebar, toolbars) | done | enzUI fork `is_phone()`: phone session *and* not a wide window |
| Desktop sizing (no touch-sized controls, desktop text scale) | done | the phone's apps read `~/.config/enzui/theme-desktop.toml` while on the desktop (enzUI fork), made by the phone shell from the phone's theme (`desktop_theme.rs`) |
| Window buttons (minimize / maximize / close) on enzUI apps | done | client-side decorations on the desktop (the phone forces server-side); minimize / maximize go to the desktop's window |
| Window buttons on GTK / Qt apps | done | GNOME `button-layout` switched with the desktop session (only while its display answers; none on the phone, checked with GNOME Weather); Qt apps started for the desktop draw their title bar (not yet checked with a GTK app) |
| Files: Android's shared folders (Pictures, DCIM, …) as folders, phone storage | done | Files fork: `phone_os()` instead of the window's `is_phone()` |
| Android apps as desktop windows | done | up to four at once, each a window on its own virtual display; opening one again raises its window; frames read back at ≤ 30 fps; they open on the monitor while the phone is locked |
| Apps started from the desktop run as the phone's apps | done | FIFO to the phone shell (`launch-desktop-app`, Alt+Space menu) |
| Apps started by the desktop shell's Search | done | its launches go through `launch-desktop-app` to the phone; the phone's Android apps are desktop entries there |
| Apps started from the desktop's notifications | done | the desktop shell's banners and notification centre open what they announce |

## 2. The desktop shell

| Item | Status | Notes |
|---|---|---|
| Bar (islands), Apps panel, Control Center, panels and materials | done | preview mode |
| The desktop's own theme (phone palette, desktop sizing) | done | `/home/alarm/.config/enzui/theme.toml`, written by the phone shell |
| Quick Search | done | the shell fork's phone mode (`ENZUI_PHONE_DESKTOP`): Alt+Space (Android keeps Super); Alt+D opens a menu of every phone app |
| Notification center, its banners and actions | done | the shell's own server in phone mode (the phone shell accepted as a sender); mako only if it doesn't start |
| Clipboard history plugin | missing *(kernel)* | its plugin sandbox needs user namespaces and cgroup controllers the phone's kernel lacks; run unsandboxed it would hold every copied secret in a plugin: left off. The clipboard itself is shared with the phone |
| Shell settings persisted / Settings app pages | done | the session's receipts (desktop-session.sh) let the shell keep its settings (`/home/alarm/.config/enzimos-shell`) |
| Enzwall live wallpaper | done | the shell's wallpaper worker follows Settings → Wallpaper, live scenes too (Enzwall cross-built). Costly: any full-screen animation keeps the compositor's monitor readback busy (~1.6 cores), so it's opt-in; Auto motion stays at the scene's 20–30 fps |
| Lock screen on the desktop | done | `enzimos-lock`, unlocked with the phone's PIN (checked by the phone shell, same lock-out); locking the phone locks it; Ctrl+Alt+L; the monitor keeps showing it while the phone's screen is off. No idle lock yet |
| Screenshots / recording | done | the shell's capture tool (Ctrl+Alt+P; whole screen Ctrl+Alt+Shift+P, record Ctrl+Alt+Shift+R): into the phone's Pictures/Screenshots and Videos/Screencasts. Print stays Android's |
| Screen sharing | missing | needs xdg-desktop-portal-hyprland + PipeWire on the phone apps' session bus (the apps run on the phone's bus, the portal would be the desktop's); the portal's share picker pulls in Qt, on a /data that is 94 % full |
| Document portal (file chooser for sandboxed apps) | missing | no /dev/fuse for it |
| Super key bindings | missing | Android keeps Meta combinations; Alt / Ctrl+Alt equivalents bound instead (Alt+Space Search, Alt+D apps, Ctrl+Alt+L lock, Ctrl+Alt+P capture) |

## 3. The managed session (the main blocker)

On a PC the desktop is started by `scripts/start-shell-platform`: it writes a private runtime
(`$XDG_RUNTIME_DIR/enzui-shell-platform/<profile>-<nonce>`: `launch.json`, `shell.pid`, `ready.json`,
`wayland-display`), starts a transient systemd user unit with a delegated cgroup (`systemd-run --user
-p Delegate=yes -p DelegateSubgroup=supervisor`), and runs its supervisor (`--inner`) in it: a private bus,
the compositor, the shell, plugin isolation. The shell's Search shortcut, notification server, clipboard
history, settings storage and panel plugins check those receipts (`clipboard/session.rs`: the files, their
owner and mode, and that both caller and shell are in the cgroup `…/<unit>/supervisor`).

The phone has no systemd, and its kernel has no user namespaces (`CONFIG_USER_NS` unset), so the launcher's
bubblewrap plugin sandbox can't run either: the real launcher can't start a managed session here. Instead the
desktop shell's `enzimos-mobile` branch (the workspace's `os/enzimos-shell`) has a phone mode (`ENZUI_PHONE_DESKTOP=1`), and
`desktop-session.sh` stands in for the launcher: the session in its own cgroup (`<unit>/supervisor`), a
private runtime with the launcher's receipts (`phone-session-receipts`), its own bus. Search, the notification
server and centre, settings storage and the wallpaper worker work that way. Clipboard history and panel
plugins stay off: their sandbox can't be built on this kernel (no user namespaces, no cgroup controllers).

## 4. Hardware and system

| Item | Status | Notes |
|---|---|---|
| Monitor (one, its native mode) | done | hot-switching resolution, a second monitor: missing |
| Keyboard, mouse; the phone's screen as a touchpad | done | no three-finger gestures, no kinetic scrolling of our own |
| Audio over the dock | done | the dock's USB audio is Android's media output; the phone's Linux apps play through it (PulseAudio → Android), and the desktop shell's volume control and sounds use the same server |
| Calls during desktop mode | done | call screen on the phone, "On a call" on the monitor |
| Phone's notifications on the desktop | done | the desktop shell's banners and centre; a click opens them |
| The monitor while the phone's screen sleeps | done | keeps going |
