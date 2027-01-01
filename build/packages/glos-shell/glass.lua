-- The glass of GlOS: what the plugin does behind each piece. Tints and edges are drawn by the pieces themselves.
-- hyprland.lua reads this at the start; the taskbar calls glos_glass each time the look changes.

local hg = hl.plugin.hyprglass

-- One choice out of the settings file, as its text. The file is a flat list of names and values.
function glos_setting(name)
    local file = io.open((os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/glos/settings.json")
    local text = file and file:read("a") or ""
    if file then file:close() end
    local plain = text:match('"' .. name .. '"%s*:%s*([%w.]+)')
    return text:match('"' .. name .. '"%s*:%s*"([^"]*)"') or plain ~= "null" and plain or nil
end

local function clamp(x, low, high) return math.min(math.max(x, low), high) end

-- Nothing of the plugin's own on top: no rim light, no tint, no automatic dimming.
local bends = true
local function plain(name, values)
    local all = {
        noise_strength = 0, fresnel_strength = 0, specular_strength = 0, bevel_strength = 0,
        tint_color = 0x00000000, adaptive_dim = 0, adaptive_boost = 0, vibrancy = 0, lens_distortion = 0,
        refraction_strength = 0, edge_height = 0, glass_opacity = 1, contrast = 1, brightness = 1, saturation = 1,
        bend_in = 0, bend_up = 0, chromatic_aberration = 0,
    }
    for k, v in pairs(values) do all[k] = v end
    if not bends then all.bend_in, all.bend_up, all.chromatic_aberration = 0, 0, 0 end
    hg.preset(name, all)
end

local function saturated(c, s)
    local l = 0.2126 * c[1] + 0.7152 * c[2] + 0.0722 * c[3]
    return { l + (c[1] - l) * s, l + (c[2] - l) * s, l + (c[3] - l) * s }
end

-- Glass that gives each colour 'gain' times itself plus 'add'. The plugin has a tint for the added part.
local function shifted(name, gain, add, values)
    local most, colour = 0.02, 0
    for i = 1, 3 do add[i] = clamp(add[i], 0, 0.98); most = math.max(most, add[i]) end
    for i = 1, 3 do colour = colour * 256 + math.floor(add[i] / most * 255 + 0.5) end
    values.brightness = gain / (1 - most)
    values.tint_color = colour * 256 + math.floor(most * 255 + 0.5)
    plain(name, values)
end

-- The frosted middle lies on the window's tinted glass, but the desktop adds it before that tint.
-- So the tint is worked into its colours here: first tint, then more colour, then gain and lift.
local function frost(tint, amount, saturation, gain, lift)
    local c = saturated({ tint[1] / 255, tint[2] / 255, tint[3] / 255 }, saturation)
    for i = 1, 3 do c[i] = c[i] * amount * gain + lift end
    shifted("glos-frost", gain * (1 - amount), c, { blur_strength = 5.6, blur_iterations = 5, saturation = saturation })
end

local frosts = {
    clear = { day = { { 255, 255, 255 }, 0.28, 2, 0.702, 0.254 }, night = { { 15, 17, 21 }, 0.33, 0.8, 1.05, 0 } },
    blue = { day = { { 96, 180, 248 }, 0.42, 2, 0.702, 0.254 }, night = { { 8, 56, 124 }, 0.44, 1.2, 0.9, 0 } },
    black = { day = { { 8, 10, 14 }, 0.42, 1.1, 0.5, 0 }, night = { { 4, 5, 8 }, 0.46, 0.8, 0.85, 0 } },
}

-- glass: clear, blue or black. time: day or night. strength: 0 see-through to 100 frosted.
-- bend: whether the edges bend what lies behind them.
function glos_glass(glass, time, strength, bend)
    if not hg then return end
    if bend == nil then bends = glos_setting("bend") ~= "false" else bends = bend end
    local black, night, k = glass == "black", time == "night", strength / 125
    -- Always a little soft, so that words behind a bar melt into light and the ones on it stay readable.
    local soft = 0.18 * (0.2 + k ^ 4 * 26) / 0.866
    local clearest = {
        blur_strength = math.sqrt(soft * soft + 0.75), chromatic_aberration = 0.21,
        saturation = black and 0.45 or 1.2, brightness = black and 0.7 or 1,
    }
    local function small(name, values)
        for key, v in pairs(clearest) do if values[key] == nil then values[key] = v end end
        -- White words lie on these. Over the wallpaper they read well; where a white window slides
        -- behind them, and only there, the glass turns a little smoky.
        values.adaptive_mode, values.adaptive_spread = "local", values.adaptive_spread or 90
        values.adaptive_contrast, values.adaptive_ceiling = values.adaptive_contrast or 2.8, values.adaptive_ceiling or 0.6
        values.text_color, values.adaptive_color = 0xffffffff, 0x1c242eff
        plain(name, values)
    end
    small("glos-bar", { edge_thickness_px = 30, bend_in = 26, bend_up = 26 })
    small("glos-tip", { edge_thickness_px = 14.7, bend_in = 17 })
    small("glos-peek", { edge_thickness_px = 25, bend_in = 35 })
    small("glos-folder", { edge_thickness_px = 42, bend_in = 60 }) -- an open app folder: clear like the taskbar
    small("glos-notice", { edge_thickness_px = 36, bend_in = 46, adaptive_contrast = 3.3, adaptive_ceiling = 0.7, blur_strength = math.sqrt(soft * soft + 1.7) })
    -- Menus: softer, since whole lists are read on them, and calmer at night, when bright pictures behind them stand out most.
    small("glos-sheet", { edge_thickness_px = 42, bend_in = 56, blur_strength = math.sqrt(soft * soft + (night and 5 or 3.2)), blur_iterations = 4,
        brightness = night and (black and 0.55 or 0.72) or nil, saturation = night and not black and 0.95 or nil,
        adaptive_contrast = 3.3, adaptive_ceiling = 0.7, adaptive_spread = 40 })

    local function big(name, edge, bend, softness, more)
        local values = {
            blur_strength = 0.34 * (0.4 + k * k * 15) / 2.8 * (softness or 1), edge_thickness_px = edge, bend_in = bend, chromatic_aberration = 1,
            saturation = black and 0.5 or 1.35, brightness = black and 0.66 or 1,
        }
        for key, v in pairs(more or {}) do values[key] = v end
        plain(name, values)
    end
    -- By day, dark words lie on the windows. Where something black is behind one, and only there, the glass turns lighter.
    big("glos-window", 42, 80, 1, not night and not black and {
        adaptive_mode = "local", adaptive_spread = 90, adaptive_contrast = 4.5, adaptive_ceiling = 0.6, text_color = 0x04203aff, adaptive_color = 0xf4faffff,
    } or nil)
    big("glos-gadget-clock", 50, 75)
    big("glos-gadget-weather", 42, 65)
    big("glos-gadget-folder", 46, 85, 0.35) -- the clearest: only pictures lie on it
    big("glos-gadget-calendar", 42, 75)
    big("glos-gadget-music", 36, 65)

    -- Where a dragged window will land.
    plain("glos-land", { blur_strength = 1.7, edge_thickness_px = 30, bend_in = 40, saturation = black and 0.6 or 1.35, brightness = black and 0.8 or 1.04 })
    -- The free side of the screen, with the windows that could go there.
    plain("glos-pick", { blur_strength = 2.6 + k * 3, blur_iterations = 5, edge_thickness_px = 54, bend_in = 60, saturation = black and 0.5 or 1.5,
        brightness = black and (night and 0.6 or 0.42) or night and 0.8 or 0.62 })
    -- The desktop behind the open windows.
    local deep = { clear = night and { { 10, 22, 40 }, 0.30 } or { { 190, 226, 250 }, 0.20 }, blue = night and { { 6, 52, 120 }, 0.42 } or { { 30, 124, 220 }, 0.40 }, black = { { 8, 10, 14 }, 0.40 } }
    local colour, amount = table.unpack(deep[glass] or deep.clear)
    shifted("glos-view", 1 - amount, { colour[1] / 255 * amount, colour[2] / 255 * amount, colour[3] / 255 * amount },
        { blur_strength = 1.9 + k * 4, blur_iterations = 5, saturation = black and 0.5 or 1.25 })

    -- The frames of other apps, tinted like our own windows.
    if hl.plugin.glos then
        local tints = {
            clear = night and { 15, 17, 21, 0.17, 0.40 } or { 255, 255, 255, 0.10, 0.45 },
            blue = night and { 8, 56, 124, 0.24, 0.50 } or { 96, 180, 248, 0.20, 0.55 },
            black = night and { 4, 5, 8, 0.24, 0.55 } or { 8, 10, 14, 0.20, 0.55 },
        }
        local t, dim = tints[glass] or tints.clear, night or black
        hl.plugin.glos.look({
            tint = { t[1] / 255, t[2] / 255, t[3] / 255, math.min(0.96, t[4] + k * t[5]) }, dim = dim,
            ink = dim and { 0.957, 0.98, 1 } or { 0.016, 0.125, 0.227 },
            idle = dim and { 0.69, 0.737, 0.8, 0.42 } or { 0.243, 0.337, 0.455, 0.42 },
        })
    end

    frost(table.unpack((frosts[glass] or frosts.clear)[time] or frosts.clear.day))
end

-- smooth: the glass may give way while frames are late. light: it shows the wallpaper and never the windows behind it.
function glos_ease(smooth, light)
    if hl.plugin.glos then hl.plugin.glos.ease({ auto = smooth, least = light and 3 or 0 }) end
end

if hg then
    glos_glass(glos_setting("glass") or "clear", glos_setting("night") == "true" and "night" or "day", clamp(tonumber(glos_setting("strength")) or 50, 0, 100))

    hg.config({
        default_theme = "light", default_preset = "glos-window",
        layers = { enabled = true, preset = "glos-bar" },
        subsurfaces = { enabled = true, radius = 13, preset = "glos-frost" },
    })

    -- Where the glass lies in each surface: the rest of it is room for the shadow.
    local function place(name, preset, top, right, bottom, left, radius)
        hg.layer(name, { preset = preset, mask_mode = "alpha", mask_threshold = 0, shape = { inset = { top, right, bottom, left }, radius = radius } })
    end
    place("glos-bar-apps", "glos-bar", 22, 27, 20, 24, 30)
    place("glos-bar-tray", "glos-bar", 22, 24, 20, 20, 30)
    place("glos-drop", "glos-bar", 22, 15, 20, 21, 30)
    place("glos-tray", "glos-sheet", 39, 39, 39, 39, 20)
    place("glos-gadget-clock", "glos-gadget-clock", 28, 29, 28, 27, -1)
    place("glos-gadget-weather", "glos-gadget-weather", 28, 24, 28, 26, 30)
    place("glos-gadget-calendar", "glos-gadget-calendar", 27, 24, 28, 27, 30)
    place("glos-gadget-music", "glos-gadget-music", 27, 24, 28, 27, 28)
    place("glos-gadget-folder", "glos-gadget-folder", 28, 24, 52, 26, 30)
    place("glos-start", "glos-sheet", 40, 38, 39, 24, 28)
    place("glos-control", "glos-sheet", 38, 24, 39, 39, 28)
    place("glos-notice", "glos-notice", 38, 24, 39, 39, 22)
    place("glos-find", "glos-sheet", 38, 38, 38, 38, 30)
    place("glos-tip", "glos-tip", 15, 15, 15, 15, 13.5)
    place("glos-peek", "glos-peek", 15, 15, 15, 15, 17)
    place("glos-level", "glos-tip", 15, 15, 15, 15, 21)
    place("glos-pick", "glos-pick", 39, 39, 39, 39, 22)
    place("glos-jump", "glos-sheet", 39, 39, 39, 39, 20)
    place("glos-menu", "glos-sheet", 39, 39, 39, 39, 20)
    place("glos-folder", "glos-folder", 39, 39, 39, 39, 28)
    place("glos-keys", "glos-sheet", 38, 38, 38, 38, 28)
    place("glos-guide", "glos-sheet", 39, 39, 39, 39, 28)
    place("glos-clips", "glos-sheet", 39, 39, 39, 39, 28)
    place("glos-behind", "glos-view", 0, 0, 0, 0, 0)
    place("glos-view-switch", "glos-bar", 22, 24, 20, 24, 30)
    if hl.plugin.glos then hl.plugin.glos.look({ lights = glos_setting("buttons") == "lights" }) end
    glos_ease(glos_setting("glassEase") ~= "false", false)
end
