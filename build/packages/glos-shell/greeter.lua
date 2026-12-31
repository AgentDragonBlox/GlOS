-- The screen behind signing in: no desktop, no shortcuts.
dofile("/usr/share/glos/screen.lua")
dofile("/usr/share/glos/fold.lua")
hl.config({
    general = { border_size = 0, gaps_in = 0, gaps_out = 0 },
    animations = { enabled = false },
    ecosystem = { no_update_news = true, no_donation_nag = true },
    misc = { force_default_wallpaper = 0, disable_hyprland_logo = true, disable_splash_rendering = true, background_color = "rgb(000000)", disable_autoreload = true },
    cursor = { inactive_timeout = 10 },
})
hl.env("XCURSOR_THEME", "Adwaita")
hl.env("XCURSOR_SIZE", "24")
hl.on("hyprland.start", function() hl.exec_cmd("while :; do qs -p /usr/share/glos/shell/greeter.qml; sleep 1; done") end)
