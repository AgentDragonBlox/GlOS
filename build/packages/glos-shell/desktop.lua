-- How windows and menus of GlOS behave. hyprland.lua reads this after glass.lua.

-- Menus and messages come and go with a short fade.
hl.curve("glosFade", { type = "bezier", points = { { 0.2, 0.8 }, { 0.2, 1 } } })
hl.animation({ leaf = "layersIn", enabled = true, speed = 1.4, bezier = "glosFade", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1, bezier = "glosFade", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.4, bezier = "glosFade" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1, bezier = "glosFade" })
-- They open under the bars, so their shadow falls behind the glass of the bars.
hl.layer_rule({ name = "glos-menus", match = { namespace = "^glos-(start|control|notice|view|pick|jump|menu|folder)$" }, order = -1 })
-- Gadgets follow the hand that moves or resizes them, so nothing smooths that.
hl.layer_rule({ name = "glos-gadgets", match = { namespace = "^glos-gadget-" }, no_anim = true })

dofile("/usr/share/glos/windows.lua")

-- Other Qt apps take their colours and letters from a file that glos-looks keeps.
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- Games and older programs see the screen's own dots, so nothing is drawn small and stretched. glos-looks tells them
-- how large their letters should be.
hl.config({ xwayland = { force_zero_scaling = true } })

-- When the desktop starts again while the screen is locked, it may take the lock over. The screen wakes at a touch.
hl.config({ misc = { allow_session_lock_restore = true, key_press_enables_dpms = true, mouse_move_enables_dpms = true } })

hl.bind("CTRL + space", hl.dsp.global("glos:find"))
hl.bind("SUPER + SUPER_L", hl.dsp.global("glos:start"), { release = true })
hl.bind("SUPER + L", hl.dsp.global("glos:lock"))
hl.bind("SUPER + M", hl.dsp.global("glos:desktop"))
hl.bind("SUPER + Tab", hl.dsp.global("glos:windows"))
hl.bind("CTRL + SHIFT + space", hl.dsp.global("glos:windows"))
hl.bind("ALT + Tab", function()
    hl.dispatch(hl.dsp.window.cycle_next())
    hl.dispatch(hl.dsp.window.bring_to_top())
end)
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { repeating = true, locked = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { repeating = true, locked = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl -q set 5%+"), { repeating = true, locked = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -q set 5%-"), { repeating = true, locked = true })

-- What Settings can change about the mouse, the keyboard and the screen. The desktop calls these at each change.
-- speed: 0 slow to 100 fast. keys: a layout such as "gb", or with a variant, "us:dvorak".
function glos_hands(speed, tap, natural, keys)
    local layout, variant = (keys ~= "" and keys or "us"):match("^([^:]+):?(.*)$")
    hl.config({ input = {
        sensitivity = math.min(math.max((speed - 50) / 50, -1), 1), natural_scroll = natural, kb_layout = layout, kb_variant = variant,
        touchpad = { tap_to_click = tap, natural_scroll = natural },
    } })
end
glos_hands(tonumber(glos_setting("pointerSpeed")) or 50, glos_setting("tapClick") ~= "false", glos_setting("naturalScroll") == "true", glos_setting("keyboard") or "")

-- mode: "1920x1080@144.00", or "" for the screen's own choice. size: 1 is the size GlOS is drawn for.
-- screen.lua sets the screens first; this only acts once something else was chosen.
local changed = false
function glos_screen(mode, size)
    if mode == "" and size == 1 and not changed then return end
    changed = true
    local m = hl.get_active_monitor()
    if m and not next(glos_screens) then glos_screens[m.name] = { m.width, m.height } end
    glos_draw(mode, size)
end
glos_screen(glos_setting("screenMode") or "", tonumber(glos_setting("screenSize")) or 1)
