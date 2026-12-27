# Decoder helpers

Read [the security model](docs/SECURITY.md#external-decoders) before changing a parser launch.
Keep new untrusted-file helpers behind the existing sandbox or enzimos-confine. Never retry a
failed launch outside confinement. Keep fixed executable paths and closed descriptor defaults.
Preserve prlimit, cancellation and output bounds.

Build the launcher with the services and the apps with tools/dev/build_enzui_app.sh.
For Flatpaks use tools/flatpak/confine.sh from build_apps.sh. A preload can be ignored, so
keep the guard as a required ELF dependency. Test both launch paths as ordinary app users
with disposable files, including tools/dev/test_confine.sh and a missing-guard check.
See [development](docs/DEVELOPMENT.md) for the sysroot and packaging steps.

# Access point names

Settings uses the existing bridge service request with op `apn`. The host passes JSON to
`ApnRoot` on stdin. Keep credentials out of arguments, logs, replies and screenshots. Use
Android’s SIM-filtered carrier query for MVNO matching and the subscription-specific
preferred and restore URIs. Before a device test, privately export the carrier rows and
preferred APN. Compare both exports after cleanup. Without an active SIM, limit provider
tests to disposable rows and leave selection, reset and data reconnection for a live SIM.

# Phone title bars

Every phone page uses the toolkit's one-line bar. Apps get it from `EnzTitleBar` or the app shell, shell pages from
`builtin_page` (`phone::enz_root_header`, `phone::enz_page_header`). Don't set a height, padding or title size of your own.
At most two actions stay beside the title; `ActionItem::priority` says which, and the rest go to the menu.
The shell process has no `ENZ_FORM_FACTOR`, so the toolkit's `is_phone()` is false in it and true in the apps.

# Android app windows

An Android app that isn't visible has no surface on its virtual display (`VdHelper` command `v 0|1`), so Android stops it.
The host keeps its last picture until it has drawn again. `CameraRecovery` ends a camera app older than the camera service
before it is shown. Keep both when changing how windows are hidden, and check that the camera is released on Home, screen off and lock.
Launcher entries can move (an app may switch its icon): `EnzApps.launcherEntries` lists the one shown now, and the shell's
`follow_android_entries` repairs saved ones.
The host gives the front app the keyboard focus when it changes; `osk_transition_guard` keeps the on-screen keyboard down meanwhile.
The open Android app has a switcher card (`sync_android_card`): a `Ghost` with the key `android:<component>` that lives as
long as its `Session` and draws the live texture. A tap sends `relaunch:android:…` (the shell puts its frame back); closing
it stops the session. `WindowInfo::ghost` is true for it, `asleep()` is not.
