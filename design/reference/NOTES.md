# Reference screenshots: iOS 26 (Liquid Glass) and Pixel Android 16 (Material 3 Expressive)

Measurements are estimates read off the screenshots: iPhone 16 Pro is about 402pt wide and Pixel about 412dp wide. Colors are approximate.

## Files

### iOS 26
- `ios26_home.jpg`: macrumors.com/guide/ios-26-home-screen (images.macrumors.com/article-new/2025/07/ios-26-home-screen-standard.jpg). Home grid in Default and Dark icon modes, glass dock, "Search" pill.
- `ios26_home_widgets.jpg`: same guide (ios-26-widgets.jpg). Small and medium widgets on the home screen in Clear, Tinted and Default styles.
- `ios26_home_edit_menu.jpg`: idownloadblog.com (Tap-Edit-Add-Widget-on-iPhone-Home-Screen.jpg). Jiggle mode with Edit/Done pills and the Edit menu (Add Widget, Customize, Edit Wallpaper, Edit Pages).
- `ios26_widgets_gallery.jpg`: idownloadblog.com (Browsing-widgets-gallery-on-iPhone-and-adding-one.jpg). Widget gallery sheet (search, featured, app list) and the per-app size pager with "Add Widget".
- `ios26_widget_edit.jpg`: idownloadblog.com (Editing-a-widget-on-iPhone-Home-Screen.jpg). Long-press widget menu with an inline size switcher, and the widget config card.
- `ios26_home_edit_icon_size.jpg`: macstories.net iOS 26 review p.4 (cdn.macstories.net/friday-12-sep-2025-14-22-18-...png). Customize sheet (icon style, tint sliders, size) and the result with large icons and no labels.
- `ios26_settings.jpg`: macstories.net review p.3 (sat-01-jan-0001-10-56-56-...png). Settings root, iOS 18 next to iOS 26.
- `ios26_control_center.jpg`: macrumors guide (ios-26-control-center.jpg). Control Center grid.
- `ios26_lockscreen.jpg`: macstories.net review p.6 (pasted-screenshot-1757680975870.png). Lock screen with glass clock, Now Playing and Notification Center stack.
- `ios26_lockscreen_customize.jpg`: macstories.net review p.6 (friday-12-sep-2025-14-37-27-...png). Lock screen edit mode with the stretchable clock and widget row.
- `ios26_notification_banner.jpg`: 9to5mac.com/2025/06/10/heres-a-closer-look-at-the-liquid-glass-design-in-ios-26-on-the-iphone (IMG_0849.jpg). Glass notification banner over the home screen.
- `ios26_tabbar_glass.jpg`: same 9to5mac article (IMG_0859.jpg). Floating glass tab bar with selected-tab lozenge.

### Pixel / Android 16
- `pixel_a16_home.jpg`: 9to5google.com/2025/09/03/android-16-qpr1-pixel (Android-16-QPR1-launch-6.jpg). Home screen with At a Glance, media and battery widgets, 5-column grid and search bar.
- `pixel_a16_grid_settings.jpg`: 9to5google.com/2025/05/20/android-16-qpr1-beta-1-everything-new (homescreen-grid-2.jpg). Layout picker with Small, Medium, Large and XL icon grids.
- `pixel_a16_widgets_picker.jpg`: jetstream.blog/?p=207825 (Android-16-QPR2-1-6.jpg, Japanese UI). Widget picker sheet on the "Recommended" tab.
- `pixel_a16_widgets_picker_browse.jpg`: jetstream.blog (Android-16-QPR2-2-4.jpg). Widget picker on the "Browse" tab, an expandable list of apps.
- `pixel_a16_widget_resize.jpg`: androidauthority.com/widget-resizing-3633307 (qpr2-b3-widget-resize-3.jpg). Widget resize frame with edge handles and +/- buttons (QPR3 beta).
- `pixel_a16_settings.jpg`: 9to5google QPR1 Beta 1 article (Settings-app-1.jpg). Settings root: search pill and grouped list.
- `pixel_a16_quick_settings.jpg`: 9to5google QPR1 article (launch-3.jpg). Fully expanded Quick Settings.
- `pixel_a16_qs_edit.jpg`: 9to5google QPR1 Beta 1 (Quick-Settings-3.jpg). Edit tiles mode.
- `pixel_a16_recents.jpg`: androidauthority.com/android-16-qpr1-recents-screen-tweaks-3557780. Recents card with app chip, Screenshot/Select pills and blurred background.
- `pixel_a16_app_drawer.jpg`: 9to5google QPR1 (launch-7.jpg). App drawer sheet.
- `pixel_a16_lockscreen.jpg`: 9to5google QPR1 (launch-1.jpg). Lock screen with a large 2-line clock.
- `pixel_a16_notifications.jpg`: 9to5google QPR1 Beta 1 (notifications-1.jpg). Shade with compact QS tiles, a notification card and the footer.

Not found: a real iOS 26 iPhone app-switcher screenshot. Coverage says it looks the same as iOS 18: a horizontal carousel of full-height cards with the app icon and name above each card.

## iOS 26 observations

**Home grid.** 4 columns × 6 rows. Icons are about 62pt squircles. Column pitch is about 92pt and row pitch about 100pt; side margins are about 26pt. Labels are 11–12pt SF in white with a soft shadow, single line, ellipsized. Icon styles are Default, Dark (black plate), Clear (frosted glass, no color) and Tinted (monochrome glass in a user hue). "Large" icon size hides labels and makes icons about 12% bigger.

**Dock.** A floating Liquid Glass slab inset about 10pt from the screen edges, about 92pt tall. Its corner radius (about 38pt) follows the device corners. It holds 4 icons without labels. The glass has a light 1px specular rim, a blurred and saturated backdrop, and almost no tint.

**Search pill.** A small "Search" pill (about 80×24pt, glass, magnifier and text) sits centered just above the dock. It replaces the page dots, which reappear in edit mode at about 7pt each.

**Widgets.**
- Sizes are small 2×2 (about 158pt square), medium 4×2 (about 338×158pt), large 4×4 and extra-large on iPad.
- Corner radius is about 22–24pt. There is a label under each widget (11pt, the app name), the same as under icons.
- Widgets follow the icon style: Clear and Tinted turn widgets into glass panes.
- To add one: long-press the wallpaper, tap the "Edit" pill (top-left), then Add Widget. A sheet slides up from the top edge with a grabber, a "Search Widgets" pill field, a 2-column grid of featured widgets and an app list (about 44pt icons, about 56pt rows). Tapping an app opens a horizontal pager of sizes with page dots and a full-width green "Add Widget" capsule.
- To resize: long-press a widget. The glass context menu has a row of 4 size glyphs (S/M/L/XL) above "Edit Widget", "Edit Home Screen" and "Remove Widget" (shown in red). Some widgets also have a corner drag tab in jiggle mode.
- To configure: "Edit Widget" flips the widget into a white card with form rows (for example "Location > iDB").

**Edit mode.** Glass "Edit" and "Done" capsules sit at the top corners, and icons show "−" badges. The Customize sheet is a bottom glass panel (radius about 40pt) containing:
- a brightness toggle and a size toggle in the header;
- 4 style previews;
- a hue slider (rainbow track) and a saturation slider, both 44pt capsules;
- a row of wallpaper and eyedropper buttons;
- a Light / Dark / Auto segmented control.

**Settings.**
- Large title "Settings" (34pt bold). The top search field is gone; search now lives in the bottom toolbar.
- Inset grouped cards with a much larger radius than iOS 18: about 26pt, versus about 10pt. Rows are taller, about 60pt versus 44pt.
- 30pt rounded-square colored glyph icons; separators are inset to the text start.
- Background is #F2F2F7 and cards are #FFFFFF. Toggles are wider and pill-shaped.
- Content scrolls under a soft top blur instead of a hairline.

**Control Center.**
- A 4-column grid of 62pt circular glass buttons with a gap of about 18pt.
- Modules are multiples of that cell:
  - 2×2: the connectivity cluster and Now Playing, about 142pt squares with radius about 34pt.
  - 1×2 vertical capsule sliders: brightness and volume, which fill bottom-up in white.
  - 2×1 pills: Focus and Home accessories, with an icon on the left and two text lines.
- Active state is a solid fill: blue #0A84FF for connectivity, white with a colored glyph for toggles.
- The vertical page indicator on the right uses icons (favorites, home, connectivity, music).
- "+" (edit) sits top-left and power sits top-right. The backdrop is a heavy blur with a dark scrim.

**App switcher** (not captured). A horizontal card carousel with about 40pt card radius; swipe up on a card to close it.

**Lock screen.**
- The date line is about 22pt semibold above a huge clock. The clock is "Liquid Glass" numerals that can stretch vertically to about 45% of the screen and refract the wallpaper.
- Up to 4 circular complications (about 56pt) sit in a row under the clock or above the bottom area.
- Flashlight and camera are about 50pt glass circles at the bottom corners, with the Focus name centered between them.
- Notifications and Now Playing are glass cards (radius about 24pt) stacked at the bottom. In "Notification Center" a header with ✕ appears.

**Glass recipe.** Backdrop blur of about 20–30px plus saturation, a tint of about 10–20% white (light) or black (dark), a 1px bright rim on the top and left, and a slight inner shadow. Controls float with about 8–10pt inset from edges, and selected items get a glass "lozenge".

## Pixel / Android 16 (M3 Expressive) observations

**Home grid.**
- 5 columns. Icons are about 54dp circles (themed or adaptive) at a column pitch of about 78dp. Rows are spaced about 105dp with the default 5×6 grid.
- Labels are 13–14sp Google Sans in white, single line.
- At a Glance at the top-left shows the date (about 20sp medium) and weather (about 16sp), left-aligned with about 20dp margin. In QPR1 it shrank to 2 lines to free a row.
- Folders are dark circles showing 4 mini icons in a 2×2 arrangement.

**Dock.**
- 5 icons with no labels and no background plate, sitting directly above the search bar.
- The search bar is a 60dp pill with a dark surface (#0B1E22 on teal) holding the G logo, mic and Lens. A separate 60dp circle at the right is the AI Mode/Gemini button.
- In QPR2 the bar gets a thick tonal outline in the wallpaper accent color.

**Page indicator.** No dots on the home screen; a short line appears while swiping.

**Widgets.**
- Sizes are in grid cells: media 5×1 (about 70dp tall, radius about 36dp), battery 5×1 (pill inside a tonal container), calendar 5×4.
- Widget corner radius is about 24–28dp, and there is no label under widgets.
- **Picker.** A full-height bottom sheet with a grabber and the title "Widgets" centered (22sp), then a search pill.
  - The "Recommended" tab shows curated widgets in grouped rounded containers (radius about 28dp) with the app label under each.
  - The "Browse" tab is an A–Z list of apps (40dp icon, name, "N widgets", expand chevron) in separate rounded cards.
  - A floating segmented pill at the bottom switches tabs (★ Recommended | Browse).
- **Resize.** Long-press the widget and choose resize. You get a 2dp accent-colored frame around the widget with 4 circular handles (about 16dp) at edge midpoints, plus stacked "+" and "−" pill buttons (about 44dp) at the top center (QPR3). The frame snaps to grid cells.

**Grid settings** (Wallpaper & style > App grid). Small, Medium, Large and XL options are shown as round dot-matrix tokens in a horizontal chooser above a live preview. The selected option is a filled primary squircle. Apply is a pill at the top-right.

**Settings.**
- A "Search Settings" pill at the top: about 64dp tall, black fill, 1dp outline.
- An account card, then groups of 2–6 items. Each item is its own card with about 3dp gaps between them. Outer corners of a group are about 28dp and inner corners about 4–8dp (M3E segmented list), and groups are about 16dp apart.
- Rows are about 76dp: a 40dp tonal circle icon (colored per category: cyan for network, blue for apps, pink for notifications, orange for display), a title at about 20sp, and a 14sp secondary subtitle.
- Background is about #0B1A1E and cards are about #0F2A30 (dynamic color teal).

**Quick Settings.**
- Header: a large clock (about 44sp) with the date and status icons beneath, and the carrier at the right.
- The brightness slider is a 48dp-tall rounded bar with a vertical "stop" handle; the filled part is primary #9CF0FF.
- Tiles sit in a 4-column grid, about 82×66dp, with radius about 26dp and a gap of about 10dp.
  - Small tiles are icon-only.
  - Large tiles span 2 columns and have the icon in an inner rounded square plus a label.
  - Active tiles are a light primary container with a dark icon; inactive tiles are a dark surface with a light icon.
- Pages have dots plus a pencil (edit) button.
- The footer has a security/VPN pill, a gear circle, and a power circle filled in primary.
- The backdrop is blurred wallpaper plus a dark scrim. The first pull shows only 1–2 rows of compact tiles above notifications.

**QS edit.** The current tiles sit in a region outlined by a 2dp primary border. Each tile has a primary "−" badge at the top-right, and tiles toggle between 1× and 2× size. Available tiles are grouped in cards titled Connectivity, Utilities, Display. "Undo" is a pill at the top-right.

**Notifications.** Cards have radius about 28dp on a dark surface. Each has a 40dp app icon circle, "App • now", a bold title, body text and primary-colored text actions (Reply, Like), and expands via a chevron chip. The footer has a history circle, a wide "Clear all" pill and a settings circle.

**Recents.**
- One centered card at about 70% of the width with radius about 28dp, and neighbors peeking at the left and right. The background is blurred wallpaper.
- An app chip (icon, name and ▾) overlaps the card's top-left. It opens a menu: App info, Split screen, Pin, Freeform, Screenshot, Select, Close.
- Below the card are "Screenshot" and "Select" tonal pills (about 56dp tall).

**App drawer.** A sheet over blurred wallpaper with a grabber and a search pill at the top. A row of 5 suggested apps is followed by a divider, then an alphabetical 5-column grid where labels can wrap to 2 lines. A fast-scroll thumb in primary sits on the right edge.

**Lock screen.**
- A huge 2-line clock (hours over minutes) in the primary color, about 140dp per digit line, rounded Google Sans Flex.
- Date and weather sit below at about 18sp.
- A fingerprint target is a 64dp dark circle.
- Shortcuts are 56dp dark circles at the bottom corners, and the carrier name is at the top-left.

## Cross-platform takeaways for the shell
- Base the theme on one blurred-wallpaper backdrop plus a translucent surface token. Both platforms blur the wallpaper behind shade, drawer, recents and Control Center, and both turn the blur off in battery saver.
- Use capsule and pill shapes everywhere: search, buttons, sliders, segmented tabs. Large radii are about 24–40 units, and corners stay concentric with the display corners.
- Widget editing: long-press opens a menu with a size picker (iOS) or a resize frame with ± buttons (Pixel), on a cell-based grid.
