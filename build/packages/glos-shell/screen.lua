-- How large everything is drawn. The drawing is 1440 by 810 units, and every screen starts at the size that comes closest.
-- Left to itself, Hyprland goes by how fine a screen is, and then a 14 inch laptop shows a third less than it should.

-- A size works only if both sides stay whole, so this takes the nearest that does. It never makes things smaller than they are.
function glos_fit(wide, high, size)
    local want, best = math.min(high / 810, wide / 1440) * (size or 1) * 120, 120
    for n = 120, 480 do
        if wide * 120 % n == 0 and high * 120 % n == 0 and math.abs(n - want) < math.abs(best - want) then best = n end
    end
    return best / 120
end

-- glos-session names the screens that are there: "eDP-1 1920x1200 HDMI-A-1 2560x1440"
glos_screens = {}
for name, wide, high in (os.getenv("GLOS_SCREENS") or ""):gmatch("(%S+) (%d+)x(%d+)") do glos_screens[name] = { tonumber(wide), tonumber(high) } end

-- The screen that turns: the one of the laptop itself, or the only one there is. /etc/glos can name another in glos_panel.
glos_way = 0 -- in quarters: 0 as it was made, 1 its left side up, 2 upside down, 3 its right side up
local function panel()
    if glos_panel then return glos_panel end
    local only, count = nil, 0
    for name in pairs(glos_screens) do
        if name:match("^eDP") or name:match("^LVDS") or name:match("^DSI") then return name end
        only, count = name, count + 1
    end
    return count == 1 and only or nil
end

local drawn = {} -- as it was asked for last
function glos_draw(mode, size)
    drawn = { mode, size }
    local wide, high = (mode or ""):match("^(%d+)x(%d+)")
    if wide then hl.monitor({ output = "", mode = mode, position = "auto", scale = glos_fit(tonumber(wide), tonumber(high), size) })
    else hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" }) end
    for name, s in pairs(glos_screens) do
        hl.monitor({ output = name, mode = wide and mode or "preferred", position = "auto", scale = glos_fit(tonumber(wide) or s[1], tonumber(high) or s[2], size),
            transform = name == panel() and glos_way or 0 })
    end
end

-- Turns the picture. The desktop calls it when the computer is turned, or when that is chosen in Settings.
function glos_turn(way)
    if way == glos_way or not panel() then return end
    if glos_turning then glos_turning() end -- windows.lua notes where the windows are
    glos_way = way
    glos_draw(drawn[1], drawn[2])
    hl.config({ input = { touchdevice = { transform = way, output = panel() } } })
    if glos_turned then hl.timer(glos_turned, { timeout = 80, type = "oneshot" }) end
end

-- A computer that needs something else says so in this file.
local own = io.open("/etc/glos/screen.lua")
if own then own:close(); dofile("/etc/glos/screen.lua")
else
    glos_draw()
    hl.on("monitor.added", function(m) -- one that is plugged in later
        if not m or glos_screens[m.name] or (m.width or 0) < 1 then return end
        glos_screens[m.name] = { m.width, m.height }
        hl.monitor({ output = m.name, mode = "preferred", position = "auto", scale = glos_fit(m.width, m.height) })
    end)
end
