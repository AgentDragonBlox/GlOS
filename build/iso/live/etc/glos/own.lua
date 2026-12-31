-- The GlOS on a USB stick opens its welcome screen by itself.
hl.on("hyprland.start", function() hl.exec_cmd("glos-installer hello") end)
