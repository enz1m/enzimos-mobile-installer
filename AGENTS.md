# Decoder helpers

Read [the security model](docs/SECURITY.md#external-decoders) before changing a parser launch.
Keep new untrusted-file helpers behind the existing sandbox or enzui-confine. Never retry a
failed launch outside confinement. Keep fixed executable paths and closed descriptor defaults.
Preserve prlimit, cancellation and output bounds.

Build the launcher with the services and the apps with tools/dev/build_enzui_app.sh.
For Flatpaks use tools/flatpak/confine.sh from build_apps.sh. A preload can be ignored, so
keep the guard as a required ELF dependency. Test both launch paths as ordinary app users
with disposable files, including tools/dev/test_confine.sh and a missing-guard check.
See [development](docs/DEVELOPMENT.md) for the sysroot and packaging steps.
