-- The GlOS desktop, for whoever signed in.

dofile("/usr/share/glos/screen.lua")
dofile("/usr/share/glos/fold.lua")

hl.plugin.load("/usr/lib/hyprglass/hyprglass.so")
dofile("/usr/share/glos/glass.lua")
dofile("/usr/share/glos/desktop.lua")

hl.env("XCURSOR_THEME", "Adwaita")
hl.env("XCURSOR_SIZE", tostring(math.floor(tonumber(glos_setting("pointerSize")) or 24)))

hl.config({
    general = { gaps_in = 6, gaps_out = 12, border_size = 0 },
    decoration = {
        rounding = 22,
        rounding_power = 2,
        shadow = { enabled = true, range = 80, render_power = 2, scale = 0.92, offset = "0 24", color = 0x75001846 },
    },
    render = { expand_undersized_textures = false }, -- a window that grows faster than its app draws: stretched for a moment, not smeared
    ecosystem = { no_update_news = true, no_donation_nag = true },
    misc = { force_default_wallpaper = 0, disable_hyprland_logo = true, disable_splash_rendering = true, background_color = "rgb(000000)",
        disable_autoreload = true }, -- or an update shows its half-written files as errors
})

hl.on("hyprland.start", function()
    hl.exec_cmd("/usr/lib/glos/glos-desktop")
end)

hl.bind("SUPER + Return", hl.dsp.exec_cmd("glos-terminal"))
hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- What the owner of this computer adds.
local own = io.open("/etc/glos/own.lua")
if own then own:close(); dofile("/etc/glos/own.lua") end
