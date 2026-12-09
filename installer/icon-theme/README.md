# The enzim icon theme

The enzimOS icon theme (folders, places, devices, file types and app icons), the same one the
desktop uses. It is generated in the enzimOS icon repository (its `theme/enzim`) and copied here
by `tools/sync_icon_theme.sh` at a commit (`SOURCE_COMMIT`); don't edit it here.

The installer and the packages put it in `/usr/share/icons/enzim` and make it the default with
`20_enzim-icon-theme.gschema.override` (GSettings `org.gnome.desktop.interface icon-theme`).
`tools/dev/deploy_icon_theme.sh` puts it on a dev phone.

Licence: MIT (`LICENSE`); the file-type labels' outlines come from Archivo (`licenses/`,
`THIRD_PARTY_NOTICES.md`).
