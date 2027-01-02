-- How large everything is drawn. The drawing is 1440 by 810 units, and every screen starts at the size that comes closest.
-- Left to itself, Hyprland goes by how fine a screen is, and then a 14 inch laptop shows a third less than it should.

-- A size works only if both sides stay whole, counted the way Hyprland counts, so this takes the nearest that does. It never makes things smaller than they are.
function glos_fit(wide, high, size)
    local want, best = math.max(1, math.min(high / 810, wide / 1440)) * (size or 1) * 120, 120
    for n = 120, 480 do
        if wide / (n / 120) % 1 == 0 and high / (n / 120) % 1 == 0 and math.abs(n - want) < math.abs(best - want) then best = n end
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

-- What was chosen for them in Settings. list: "name|what it calls itself|mode|size|side of the main screen|how far along it", with ; between.
-- way: "" side by side, "same" for one picture on all, or "only NAME".
local plan = { main = "", way = "", mode = "", size = 1, of = {} }
local off, shut = {}, false -- those this file switched off, and whether the laptop is closed
local function chosen(name)
    local it, said = plan.of[name], glos_screens[name] and glos_screens[name].says
    return it and (it.says == "" or not said or said == "" or it.says == said) and it or {} -- another one on the same plug starts afresh
end
function glos_says(m) return ((m.description or ""):gsub("[^%w ._-]", "")) end

-- The main one has the taskbar. Desk.qml goes by the same rule.
local function main(on)
    local names, own = {}, panel()
    for name in pairs(on) do names[#names + 1] = name end
    table.sort(names)
    return on[plan.main] and plan.main or own and on[own] and own or names[1]
end

local hdr = "" -- the screens that show HDR, with ; between
local function bright(name) return (";" .. hdr .. ";"):find(";" .. name .. ";", 1, true) ~= nil end
local mirrored = false -- how it was drawn last
function glos_draw()
    local on, own, count = {}, panel(), 0
    for name in pairs(glos_screens) do on[name] = true; count = count + 1 end
    local only = plan.way:match("^only (.+)")
    if only and on[only] and not (shut and only == own) then on = { [only] = true }
    elseif shut and own and count > 1 then on[own] = nil end
    -- Hyprland loses a screen that goes off while it mirrors: apps are not told when it is back. So the mirror ends first.
    local way = plan.way
    if mirrored and next(on) then
        local gone = false
        for name in pairs(glos_screens) do if not on[name] then gone = true end end
        if gone then for name in pairs(glos_screens) do on[name] = true end; way = ""; hl.timer(glos_draw, { timeout = 150, type = "oneshot" }) end
    end
    if way == "same" and off[main(on)] then way = ""; hl.timer(glos_draw, { timeout = 250, type = "oneshot" }) end -- nor does it mirror one that is still off
    mirrored = way == "same"
    local first, boxes = main(on), {}
    for name in pairs(on) do
        local it, s = chosen(name), glos_screens[name]
        local mode = it.mode or name == first and plan.mode or ""
        local wide, high = mode:match("^(%d+)x(%d+)")
        wide, high = tonumber(wide) or s[1], tonumber(high) or s[2]
        local b = { mode = mode ~= "" and mode or "preferred", scale = glos_fit(wide, high, it.size or plan.size), way = name == own and glos_way or 0, side = it.side or "right", shift = it.shift or 0, name = name }
        b.w, b.h = wide / b.scale, high / b.scale
        if b.way % 2 == 1 then b.w, b.h = b.h, b.w end
        boxes[#boxes + 1] = b
        if name == first then b.x, b.y = 0, 0; boxes.main = b end
    end
    table.sort(boxes, function(a, b) return a.name < b.name end)
    -- Each lies against a side of the main one, or behind the one that is there already.
    local m, used, left, top = boxes.main, { left = 0, right = 0, above = 0, below = 0 }, 0, 0
    for _, b in ipairs(boxes) do
        if b ~= m and way == "same" then b.x, b.y = 0, 0
        elseif b ~= m then
            local across = b.side == "left" or b.side == "right"
            local free = across and (m.h + b.h) / 2 - 60 or (m.w + b.w) / 2 - 60 -- some of the edge stays open to the pointer
            local shift = math.max(-free, math.min(free, b.shift))
            if across then
                b.x, b.y = b.side == "left" and -b.w - used.left or m.w + used.right, math.floor((m.h - b.h) / 2 + shift)
                used[b.side] = used[b.side] + b.w
            else
                b.x, b.y = math.floor((m.w - b.w) / 2 + shift), b.side == "above" and -b.h - used.above or m.h + used.below
                used[b.side] = used[b.side] + b.h
            end
            left, top = math.min(left, b.x), math.min(top, b.y)
        end
    end
    for _, b in ipairs(boxes) do
        off[b.name] = nil
        hl.monitor({ output = b.name, mode = b.mode, position = string.format("%dx%d", b.x - left, b.y - top), scale = b.scale, transform = b.way, disabled = false,
            mirror = way == "same" and b ~= m and m.name or "",
            bitdepth = bright(b.name) and 10 or 8, cm = bright(b.name) and "hdr" or "srgb", sdrbrightness = bright(b.name) and 1.2 or 1 })
    end
    for name in pairs(glos_screens) do if not on[name] then off[name] = true; hl.monitor({ output = name, disabled = true }) end end
    if not m then hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" }) end
    -- A finger belongs to the laptop's own screen. Left to itself, Hyprland takes it for the screen in use.
    if own then hl.config({ input = { touchdevice = { output = own } } }) end
end

function glos_hdr(list) if list ~= hdr then hdr = list; glos_draw() end end

local changed = false
function glos_screen(first, way, list, mode, size)
    if first == "" and way == "" and list == "" and mode == "" and size == 1 and not changed then return end
    local count = 0
    for _ in pairs(glos_screens) do count = count + 1 end
    if way == "" and list == "" and mode == "" and size == 1 and not changed and count < 2 then plan.main = first; return end -- nothing to draw anew
    changed = true
    for _, m in ipairs(hl.get_monitors() or {}) do if not glos_screens[m.name] and (m.width or 0) > 0 and m.name ~= "FALLBACK" then glos_screens[m.name] = { m.width, m.height, says = glos_says(m) } end end
    plan = { main = first, way = way, mode = mode, size = size, of = {} }
    for name, says, own, big, side, shift in list:gmatch("([^|;]+)|([^|;]*)|([^|;]*)|([^|;]*)|([^|;]*)|([^|;]*)") do
        plan.of[name] = { says = says, mode = own ~= "" and own or nil, size = tonumber(big), side = side ~= "" and side or nil, shift = tonumber(shift) }
    end
    glos_draw()
end

-- Turns the picture. The desktop calls it when the computer is turned, or when that is chosen in Settings.
function glos_turn(way)
    if way == glos_way or not panel() then return end
    if glos_turning then glos_turning() end -- windows.lua notes where the windows are
    local glass = hl.plugin and hl.plugin.glos
    if glass and glass.turn then glass.turn(panel(), way - glos_way) end -- catches the picture of now, which turns into the new one
    glos_way = way
    hl.timer(function()
        if way ~= glos_way then return end
        glos_draw()
        hl.config({ input = { touchdevice = { transform = way, output = panel() } } })
        if glos_turned then hl.timer(glos_turned, { timeout = 80, type = "oneshot" }) end
    end, { timeout = glass and 45 or 1, type = "oneshot" })
end

-- A laptop that is closed on the desk goes on with the other screens.
function glos_lid(closed)
    if closed == shut then return end
    shut = closed
    if next(glos_screens) then glos_draw() end
end

-- A computer that needs something else says so in this file.
local own = io.open("/etc/glos/screen.lua")
if own then own:close(); dofile("/etc/glos/screen.lua")
else
    local lid = io.popen("cat /proc/acpi/button/lid/*/state 2>/dev/null")
    if lid then shut = lid:read("a"):find("closed") ~= nil; lid:close() end
    hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
    if next(glos_screens) then glos_draw() end
    hl.on("monitor.added", function(m)
        if not m or (m.width or 0) < 1 or m.name == "FALLBACK" then return end
        local known, says = glos_screens[m.name], glos_says(m)
        if known and (known.says or says) == says then
            known.says = says
            local it = plan.of[m.name]
            if not it or it.says == "" or it.says == says then return end -- it was drawn as it should be
        elseif not known then glos_screens[m.name] = { m.width, m.height, says = says }
        else known.says = says end
        glos_draw()
    end)
    hl.on("monitor.removed", function(m)
        if not m or not glos_screens[m.name] or off[m.name] then return end
        local name = m.name
        glos_screens[name] = nil
        hl.monitor({ output = name, mode = "preferred", position = "auto", scale = "auto", disabled = false, mirror = "" }) -- whatever comes on this plug next
        if next(glos_screens) then hl.timer(glos_draw, { timeout = 60, type = "oneshot" }) end
    end)
end
