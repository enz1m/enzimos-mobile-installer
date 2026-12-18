-- enzimOS desktop shell inside the phone's desktop mode (nested in the phone compositor):
-- the shell's own compositor configuration, with the monitor the size the phone gives it.
dofile("/opt/enzimos-shell/config/hyprland.lua")
hl.monitor({ output = "", mode = "preferred", position = "0x0", scale = 1, reserved = { top = 36 } })
hl.config({ ecosystem = { no_update_news = true, no_donation_nag = true } })

-- Apps started from the desktop: the phone's GPU path (Vulkan on Turnip, finished SHM frames)
hl.env("WGPU_BACKEND", "vulkan")
hl.env("MESA_VK_WSI_DEBUG", "sw")
-- Every phone app, Android's too (phone-apps: fuzzel, started by the phone shell and shown here) on
-- Alt+D. Alt+Space is the shell's own Search, which binds it itself (ENZUI_PHONE_DESKTOP; Android
-- keeps Meta / Super combinations for itself).
local launcher = hl.dsp.exec_cmd("/opt/enzimos-shell/scripts/phone-apps")
hl.bind("ALT + D", launcher)
hl.bind("SUPER + D", launcher)
-- a lone Super tap, should one arrive (Android keeps Meta for itself; untested with a real keyboard)
hl.bind("SUPER + Super_L", launcher, { release = true })
-- Lock the desktop (the shell's Super+L; the phone's own lock locks the desktop too)
hl.bind("CTRL + ALT + L", hl.dsp.event("enzimos-command:lock"))
-- Screenshots: Android takes Print for its own (the phone's screen), so Ctrl+Alt+P opens the shell's
-- capture tool and Ctrl+Alt+Shift+P takes the whole screen; recording stays Ctrl+Alt+Shift+R.
-- (They go to the phone's Pictures/Screenshots and Videos/Screencasts: desktop-session.sh)
hl.bind("CTRL + ALT + P", hl.dsp.event("enzimos-command:capture"))
hl.bind("CTRL + ALT + SHIFT + P", hl.dsp.event("enzimos-command:screenshot-screen"))
