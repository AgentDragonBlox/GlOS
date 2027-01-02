-- How windows and menus of GlOS behave. hyprland.lua reads this after glass.lua.

-- Menus and messages come and go with a short fade.
hl.curve("glosFade", { type = "bezier", points = { { 0.2, 0.8 }, { 0.2, 1 } } })
hl.animation({ leaf = "layersIn", enabled = true, speed = 1.4, bezier = "glosFade", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1, bezier = "glosFade", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.4, bezier = "glosFade" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1, bezier = "glosFade" })
-- They open under the bars, so their shadow falls behind the glass of the bars.
hl.layer_rule({ name = "glos-menus", match = { namespace = "^glos-(start|control|notice|view|pick|jump|tray|menu|folder|guide|clips)$" }, order = -1 })
-- Gadgets follow the hand that moves or resizes them, so nothing smooths that.
hl.layer_rule({ name = "glos-gadgets", match = { namespace = "^glos-gadget-" }, no_anim = true })

-- The frozen screen of a picture has to be there at once.
hl.layer_rule({ name = "glos-shot", match = { namespace = "^glos-shot$" }, no_anim = true })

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
hl.bind("SUPER + K", hl.dsp.global("glos:guide"))
hl.bind("SUPER + A", hl.dsp.global("glos:aloud"))
hl.bind("SUPER + V", hl.dsp.global("glos:clips"))
hl.bind("SUPER + period", hl.dsp.global("glos:emoji"))
hl.bind("SUPER + R", hl.dsp.global("glos:film"))
hl.bind("SUPER + U", hl.dsp.global("glos:ease"))
hl.bind("SUPER + space", hl.dsp.global("glos:tongue"))
for _, keys in ipairs({ "Print", "SUPER + Print", "SUPER + S", "SUPER + SHIFT + S" }) do hl.bind(keys, hl.dsp.global("glos:shoot")) end
hl.bind("SUPER + Tab", hl.dsp.global("glos:windows"))
for _, side in ipairs({ "SUPER_L", "SUPER_R" }) do -- the key is let go, whatever was pressed with it
    hl.bind("SUPER + " .. side, hl.dsp.global("glos:windows-up"), { release = true, transparent = true, non_consuming = true })
end
hl.bind("CTRL + SHIFT + escape", hl.dsp.exec_cmd("glos-monitor"))
hl.bind("SUPER + F1", hl.dsp.exec_cmd("glos-settings Help"))
hl.bind("CTRL + SHIFT + space", hl.dsp.global("glos:windows"))
-- The Copilot key does nothing by itself. An app may take it: glos-set copilotKey "my-app --show"
local function copilot() local does = glos_setting("copilotKey"); if does and does ~= "" then hl.dispatch(hl.dsp.exec_cmd(does)) end end
hl.bind("XF86Assistant", copilot)
hl.bind("SUPER + SHIFT + code:201", copilot) -- most laptops send this for it
hl.bind("ALT + Tab", function()
    hl.dispatch(hl.dsp.window.cycle_next())
    hl.dispatch(hl.dsp.window.bring_to_top())
end)
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { repeating = true, locked = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { repeating = true, locked = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
for keys, what in pairs({ XF86AudioPlay = "play", XF86AudioPause = "play", XF86AudioStop = "stop", XF86AudioNext = "next", XF86AudioPrev = "back" }) do hl.bind(keys, hl.dsp.global("glos:" .. what), { locked = true }) end
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.global("glos:brighter"), { repeating = true, locked = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.global("glos:dimmer"), { repeating = true, locked = true })
for key, what in pairs({ Up = "keys-brighter", Down = "keys-dimmer" }) do hl.bind("XF86KbdBrightness" .. key, hl.dsp.global("glos:" .. what), { repeating = true, locked = true }) end
hl.bind("XF86KbdLightOnOff", hl.dsp.global("glos:keys-light"), { locked = true })

function glos_dark(stays) hl.config({ misc = { key_press_enables_dpms = not stays, mouse_move_enables_dpms = not stays } }) end -- on the way to sleep nothing lights the screen again
function glos_power() hl.dispatch(hl.dsp.global("glos:power")) end -- its button, pressed and let go: Hyprland tells which. See fold.lua

-- What Settings can change about the mouse, the keyboard and the screen. The desktop calls these at each change.
-- speed: 0 slow to 100 fast. keys: a layout such as "gb", or with a variant, "us:dvorak".
-- reach: how far the touchpad scrolls, 0 to 100. The glass plugin makes it go further the faster the fingers are.
-- hold: whether a tap and a touch right after it hold the button down. Short swipes look like that too, so it is usually off.
-- natural and pad: whether the page follows the fingers, for the mouse and for the touchpad.
function glos_hands(speed, tap, natural, keys, pad, reach, hold)
    local layout, variant = (keys ~= "" and keys or "us"):match("^([^:]+):?(.*)$")
    hl.config({ input = {
        sensitivity = math.min(math.max((speed - 50) / 50, -1), 1), natural_scroll = natural, kb_layout = layout, kb_variant = variant,
        touchpad = { tap_to_click = tap, tap_and_drag = hold == true, natural_scroll = pad ~= false, scroll_factor = 2 ^ ((math.min(math.max(reach or 50, 0), 100) - 50) / 50) },
    } })
end
glos_hands(tonumber(glos_setting("pointerSpeed")) or 50, glos_setting("tapClick") ~= "false", glos_setting("naturalScroll") == "true", glos_setting("keyboard") or "", glos_setting("padScroll") ~= "false", tonumber(glos_setting("padSpeed")) or 50, glos_setting("tapDrag") == "true")

-- The magnifier: the picture grows around the pointer and follows it. way: 1 closer, -1 further away, 0 ends it.
local zoom, zoomed = 1, 1
local function creep() -- there in small steps, so the eye can follow
    zoom = math.abs(zoomed - zoom) < 0.02 and zoomed or zoom + (zoomed - zoom) * 0.3
    hl.config({ cursor = { zoom_factor = zoom } })
    if zoom ~= zoomed then hl.timer(creep, { timeout = 16, type = "oneshot" }) end
end
function glos_zoom(way)
    local still = zoom == zoomed
    zoomed = way == 0 and 1 or math.max(1, math.min(8, zoomed * (way > 0 and 1.35 or 1 / 1.35)))
    if zoomed < 1.1 then zoomed = 1 end
    hl.dispatch(hl.dsp.event("glos zoom " .. string.format("%.2f", zoomed)))
    if still and zoom ~= zoomed then creep() end
end
for _, k in ipairs({ "equal", "plus", "KP_Add" }) do hl.bind("SUPER + " .. k, function() glos_zoom(1) end, { repeating = true, locked = true }) end
for _, k in ipairs({ "minus", "KP_Subtract" }) do hl.bind("SUPER + " .. k, function() glos_zoom(-1) end, { repeating = true, locked = true }) end
hl.bind("SUPER + mouse_up", function() glos_zoom(-1) end)
hl.bind("SUPER + mouse_down", function() glos_zoom(1) end)

-- For people who find it hard to press two keys at once, to see the pointer or colours, or to look at things that move.
-- sticky: Shift, Ctrl, Alt and Windows count for the next key, and twice keeps them. held: "off", "slow" or "" for how held keys repeat.
function glos_ease_of_use(sticky, held, still, colours, pointer)
    hl.config({
        input = { kb_options = sticky and "glos:sticky" or "", repeat_rate = held == "off" and 0 or held == "slow" and 8 or 25, repeat_delay = held == "slow" and 1200 or 600 },
        animations = { enabled = not still },
        decoration = { screen_shader = colours ~= "" and "/usr/share/glos/colours-" .. colours .. ".frag" or "" },
    })
    if pointer ~= glos_pointer_size then glos_pointer_size = pointer; hl.exec_cmd("hyprctl setcursor Adwaita " .. pointer) end
end
glos_pointer_size = 24
local at_start = { glos_setting("stickyKeys") == "true", glos_setting("heldKeys") or "", glos_setting("lessMotion") == "true", glos_setting("colours") or "", tonumber(glos_setting("pointerSize")) or 24 }
if at_start[1] or at_start[2] ~= "" or at_start[3] or at_start[4] ~= "" then glos_ease_of_use(at_start[1], at_start[2], at_start[3], at_start[4], 24) end

-- What was chosen for the screens. screen.lua has them, and sets them first; this only acts once something else was chosen.
glos_screen(glos_setting("mainScreen") or "", glos_setting("screenWay") or "", glos_setting("screens") or "", glos_setting("screenMode") or "", tonumber(glos_setting("screenSize")) or 1)
glos_hdr(((glos_setting("hdr") or ""):gsub("[^%w;_-]", "")))
