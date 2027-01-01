# enzimOS Mobile

A Linux phone shell that runs on a rooted LineageOS / AOSP phone. LineageOS provides only the kernel,
drivers and basic system services, a stripped-down Android underneath; its interface is switched off
completely. Everything you see is a native Wayland session built with enzUI.

<table>
  <tr>
    <td align="center"><a href="docs/screenshots/home.webp"><img src="docs/screenshots/home.webp" width="200" alt="Home in a light theme with an edge-to-edge sunset wallpaper and a glass dock"></a><br><sub>Home</sub></td>
    <td align="center"><a href="docs/screenshots/chats.webp"><img src="docs/screenshots/chats.webp" width="200" alt="A Chats conversation with a reply being typed on the on-screen keyboard"></a><br><sub>Chats</sub></td>
    <td align="center"><a href="docs/screenshots/settings.webp"><img src="docs/screenshots/settings.webp" width="200" alt="Settings with connectivity, Phone Link and appearance sections"></a><br><sub>Settings</sub></td>
  </tr>
</table>

**Status:** developer pre-alpha. Install it on **LineageOS 22 (Android 15)**, **23 (Android 16)** or
**24 (Android 17)** (`docs/INSTALL.md`). See `docs/KNOWN_ISSUES.md` and `docs/SECURITY.md`.

## How it fits together

```
 Android (LineageOS)                                Arch Linux ARM chroot (/data/local/tmp/chrootarch)
 ┌──────────────────────────────────────┐            ┌────────────────────────────────────────────┐
 │ CompositorApp (APK, priv-app)        │  Wayland   │ enzimos-mobile   Home, App Library, Control    │
 │  Rust/Smithay compositor + GLES      │◀──────────▶│               Center, lock screen, keyboard, │
 │  Java: telephony, SMS, notifications,│  socket    │               Settings / Phone / Clock apps  │
 │  Wi-Fi, BT, audio, alarms, camera …  │            │ enzimos-phoned  dev.enzim.Phone1 (D-Bus): texts,│
 │  hardware bridge (JSON over a unix   │◀── bridge ─│               calls, contacts, SIMs for apps │
 │  socket) to the shell                │            │ enzim apps    Files, Text, Mail, Chats, …    │
 └──────────────────────────────────────┘            │ any Wayland app (Firefox, GTK, Qt, …)        │
 Magisk module: roles, SELinux rules, boot service   └────────────────────────────────────────────┘
```

- **CompositorApp** ([enzimos-mobile-host](https://github.com/enz1m/enzimos-mobile-host)) is the Android home activity. Its Rust compositor
  draws every Wayland window, animates the shell's panels and routes touch and gestures; its Java side
  talks to Android (calls, SMS, notifications, settings, alarms). It starts `enzimos-mobile` in the chroot
  under a restart supervisor.
- **enzimos-mobile** ([enzimos-mobile-shell](https://github.com/enz1m/enzimos-mobile-shell)) is the system UI, an `iced` / enzUI app with several windows (Home, status
  and nav bars, App Library, Control Center, keyboard, switcher). The same binary runs the Settings,
  Phone and Clock apps (`--settings`, `--phone`, `--clock`).
- **enzimos-phoned** (`services/enzimos-phone` in the shell repo) gives Linux apps the phone (texts, calls, contacts, SIMs,
  location, camera) over D-Bus, with per-app permission prompts, and runs `sudo` commands after an
  on-screen prompt.
- **enzim apps** (their own repos, branch `enzimos-mobile`) are the enzimOS desktop apps adapted for the phone. They run as the ordinary
  user `enzimos` (`enzimos-app-launch`); the shell, phoned and the compositor's helpers are root
  (`docs/SECURITY.md`).
- **enzUI / iced / Smithay / the WebKit adapter**: the phone changes are on each repo's `enzimos-mobile` branch.
- **Desktop mode** (`desktop/displaylink/` here): with a DisplayLink dock and a monitor, the phone runs the
  enzimOS desktop (the enzim-hyprland compositor, cross-built for the phone, nested in CompositorApp,
  with the enzimOS desktop shell); the phone's apps, Linux and Android, are its windows, and the
  phone's screen is a touchpad.

## Repositories

This repo is the installer and the workspace that builds everything. `workspace.tsv` pins the exact
commit of every other repo; `tools/workspace.sh` checks them out side by side:

| Workspace path | Repository | Branch |
| --- | --- | --- |
| `os/enzimos-mobile-installer` | this repo: `installer/` (`install.sh`, apps, packages, GPU drivers), `tools/` (build, deploy, test, release bundle, WPE / Turnip cross-builds), `desktop/displaylink/` (desktop mode), `docs/` | `main` |
| `os/enzimos-mobile-shell` | [the phone shell](https://github.com/enz1m/enzimos-mobile-shell) and the phone services | `main` |
| `os/enzimos-mobile-host` | [the Android app, compositor, Magisk module, App Link](https://github.com/enz1m/enzimos-mobile-host) | `main` |
| `os/enzim-smithay` | [Smithay fork](https://github.com/enz1m/enzim-smithay) | `enzimos-mobile` |
| `os/enzim-virglrenderer` | [virglrenderer fork](https://github.com/enz1m/enzim-virglrenderer): the Venus server (the phone's own GPU driver for Linux apps) | `enzimos-mobile` |
| `os/enzimos-shell` | [the enzimOS desktop shell](https://github.com/enz1m/enzimos-shell) (desktop mode) | `enzimos-mobile` |
| `enzui/enzui`, `enzui/enzim-iced`, `enzui/enzim-webkit-rs` | [enzUI](https://github.com/enz1m/enzui), [iced fork](https://github.com/enz1m/enzim-iced), [WebKit adapter](https://github.com/enz1m/enzim-webkit-rs) | `enzimos-mobile` |
| `apps/<app>` | the enzim apps (Files, Mail, Chats, Browser, …) | `enzimos-mobile` |

```sh
mkdir -p ~/enzim_mobile/os
git clone https://github.com/enz1m/enzimos-mobile-installer ~/enzim_mobile/os/enzimos-mobile-installer
~/enzim_mobile/os/enzimos-mobile-installer/tools/workspace.sh
```

Every repo also builds on its own: each pins the others' `enzimos-mobile` commits in its `Cargo.toml`.
The workspace's build scripts use the checkouts instead (`ENZ_LOCAL_FORKS=1`, the default), so a change
in enzUI or iced reaches the shell and the apps on their next build.

## Start here

- **Install on a phone:** `docs/INSTALL.md`
- **Build and develop:** `docs/DEVELOPMENT.md`
- **What's done:** `docs/CHANGELOG.md` · **what isn't:** `docs/KNOWN_ISSUES.md`

## Community

Questions, ideas or something to show? Join the [enzimOS forum](https://forum.enzim.dev).
