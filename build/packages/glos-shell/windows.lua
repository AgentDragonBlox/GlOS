-- What windows of GlOS do: snapping, filling the screen, tiling, putting away, and the open windows view.
-- desktop.lua reads this. The glass plugin tells what the mouse does with a window and draws the results (hl.plugin.glos);
-- the taskbar hears of it as "glos ..." messages, and calls the functions that start with glos_.

local glass = hl.plugin.glos or setmetatable({}, { __index = function() return function() return 0, 0, 0, 0 end end })
local function tell(...) hl.dispatch(hl.dsp.event("glos " .. table.concat({ ... }, " "))) end
local function key(w) return "address:" .. w.address end

-- One movement for everything.
hl.curve("glosMove", { type = "bezier", points = { { 0.2, 0.8 }, { 0.2, 1 } } })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.4, bezier = "glosMove" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2, bezier = "glosMove", style = "popin 94%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.4, bezier = "glosMove", style = "popin 94%" })
hl.animation({ leaf = "layers", enabled = true, speed = 3, bezier = "glosMove" })
hl.config({ cursor = { no_warps = true } }) -- the pointer never jumps by itself
hl.config({ input = { follow_mouse = 2, float_switch_override_focus = 0 } }) -- a window takes the keyboard when it is clicked, the wheel works wherever the pointer is
hl.config({ decoration = { wobble = { enabled = true, stiffness = 200, damping = 12, mass = 1, intensity = 0.2 } } })

-- Windows float, and only GlOS decides what filling the screen means.
hl.window_rule({ name = "glos-float", match = { class = ".*" }, float = true, suppress_event = "maximize" })
hl.window_rule({ name = "glos-firefox", match = { class = "firefox" }, size = "1040 620", center = true })

---- What is known of each window, by its address:
---- own: the size it had by itself. spot: where it is snapped. away: on its way to the taskbar.
local known, order = {}, {}
local tiled, hides, held = glos_setting("tile") == "true", glos_setting("barHides") == "true", nil
local icons, view = {}, nil

local function about(w)
    known[w.address] = known[w.address] or {}
    return known[w.address]
end
local function find(address)
    for _, w in ipairs(hl.get_windows()) do if w.address == address then return w end end
end
local function gone(w) return w.workspace and w.workspace.name == "special:away" end
local function shown(w) return w.mapped and w.workspace and w.workspace.visible and not gone(w) end
-- How much room a screen has. One that is turned is as tall as it was wide.
local function room(m)
    local wide, tall = m.width / m.scale, m.height / m.scale
    if (tonumber(m.transform) or 0) % 2 == 1 then return tall, wide end
    return wide, tall
end
-- The whole window, its frame included, on its own screen.
local function box(w)
    local left, top, right, bottom = glass.frame(w.address)
    return { x = w.at.x - left - w.monitor.x, y = w.at.y - top - w.monitor.y, w = w.size.x + left + right, h = w.size.y + top + bottom }
end
local function place(w, r) glass.place(w.address, w.monitor.x + r.x, w.monitor.y + r.y, r.w, r.h) end

-- The same place, but wholly on the screen and above the taskbar.
local function inside(m, now)
    local wide, tall = room(m)
    local edge, bars = 15, 90
    local r = { w = math.min(now.w, wide - 2 * edge), h = math.min(now.h, tall - edge - bars) }
    r.x, r.y = math.max(edge, math.min(now.x, wide - edge - r.w)), math.max(edge, math.min(now.y, tall - bars - r.h))
    return r
end

---- Landing places, 10 apart, above the taskbar.
local EDGE, GAP = 12, 10
local function spots(m)
    local wide, tall = room(m)
    local deep = tall - (hides and 24 or 104)
    local half, side, right = (deep - GAP) / 2, (wide - 2 * EDGE - GAP) / 2, (wide + GAP) / 2
    local function r(x, y, w, h) return { x = x, y = y, w = w, h = h } end
    if tall > wide then -- a screen held upright: halves lie above each other, and quarters would be too narrow for most apps
        local top, low = r(EDGE, EDGE, wide - 2 * EDGE, half), r(EDGE, EDGE + half + GAP, wide - 2 * EDGE, half)
        return { full = r(0, 0, wide, tall), solo = r(EDGE, EDGE, wide - 2 * EDGE, deep), left = top, tl = top, tr = top, right = low, bl = low, br = low }
    end
    return {
        full = r(0, 0, wide, tall), solo = r(EDGE, EDGE, wide - 2 * EDGE, deep),
        left = r(EDGE, EDGE, side, deep), right = r(right, EDGE, side, deep),
        tl = r(EDGE, EDGE, side, half), bl = r(EDGE, EDGE + half + GAP, side, half),
        tr = r(right, EDGE, side, half), br = r(right, EDGE + half + GAP, side, half),
    }
end
-- The strip of an app that fills the screen lies above the screen's edge, so the app has all of it. It comes down when the pointer rests at the top.
local peek
local function put(w, spot)
    local r = spots(w.monitor)[spot]
    if spot == "full" then
        local _, top = glass.frame(w.address)
        -- A Windows app cannot be as high as the screen with its title above that. It would leave a black strip, so its title stays.
        if not (w.xwayland and w.class:find("%.exe$")) then r.y, r.h = peek == w.address and 0 or -top, r.h + top end
    end
    place(w, r)
end
local twin = { left = "right", right = "left", tl = "tr", tr = "tl", bl = "br", br = "bl" }
-- Which parts of the screen a place covers.
local quarters = { full = "tl tr bl br", left = "tl bl", right = "tr br", tl = "tl", tr = "tr", bl = "bl", br = "br" }
local function overlap(a, b)
    for q in quarters[a]:gmatch("%S+") do if quarters[b]:find(q, 1, true) then return true end end
    return false
end

---- The taskbar steps aside for a window that fills the screen.
local covered
local function look()
    local now = 0
    for _, w in ipairs(hl.get_windows()) do
        if shown(w) and not view then
            if (w.fullscreen or 0) > 1 then now = 2 elseif about(w).spot == "full" and now == 0 then now = 1 end
        end
    end
    if now ~= covered then covered = now; tell("covered", now) end
end
local function soon(does, ms) hl.timer(does, { timeout = ms or 20, type = "oneshot" }) end

function glos_hello() covered = nil; look() end -- the taskbar has started

---- Tiling: the windows share the screen in the order they were opened.
local function lane()
    local all = {}
    for _, address in ipairs(order) do
        local w = find(address)
        if w and shown(w) and not about(w).away and not select(2, glass.about(address)) then all[#all + 1] = w end
    end
    return all
end
local function tiles(m, count)
    local r = spots(m)
    if count == 1 then return { r.solo } end
    if count == 2 then return { r.left, r.right } end
    if r.left.w == r.solo.w then -- upright: three above each other, and any more behind those
        local all, high = {}, (r.solo.h - 2 * GAP) / 3
        for i = 0, count - 1 do all[i + 1] = { x = EDGE, y = EDGE + (high + GAP) * (i % 3), w = r.solo.w, h = high } end
        return all
    end
    if count == 3 then return { r.left, r.tr, r.br } end
    if count == 4 then return { r.tl, r.tr, r.bl, r.br } end
    local all, side, deep = {}, math.floor((r.solo.w - 2 * GAP) / 3), r.solo.h
    for i = 0, 2 do
        local n = math.floor((count + i) / 3)
        local tall = (deep - GAP * (n - 1)) / n
        for k = 0, n - 1 do all[#all + 1] = { x = EDGE + (side + GAP) * i, y = EDGE + (tall + GAP) * k, w = side, h = tall } end
    end
    return all
end
local function arrange()
    if not tiled or view then return end
    local all = lane()
    if #all == 0 then return end
    local r = tiles(all[1].monitor, #all)
    for i, w in ipairs(all) do
        about(w).tile = r[i]
        if w.address ~= held and about(w).spot ~= "full" then place(w, r[i]) end
    end
    soon(look)
    glos_lift()
end

---- Snapping.
local function free(w) -- back to its own size and place
    local it = about(w)
    if not it.spot then return end
    if it.spot == "full" then glass.fill(w.address, false) end
    it.spot = nil
    if tiled and it.tile then arrange() elseif it.own then place(w, glos_way % 2 == 1 and inside(w.monitor, it.own) or it.own) end
    soon(look)
    glos_lift(w)
end
local function offer(w, spot) -- the other side is free: which window goes there?
    local side = twin[spot]
    if not side or tiled then return end
    local others = 0
    for _, o in ipairs(hl.get_windows()) do
        if o.address ~= w.address and o.mapped then
            local s = about(o).spot
            if shown(o) and s and s ~= "full" and overlap(s, side) then return end
            if not s and not select(2, glass.about(o.address)) then others = others + 1 end
        end
    end
    if others == 0 then return end
    local r = spots(w.monitor)[side]
    tell("pick", side, math.floor(r.x), math.floor(r.y), math.floor(r.w), math.floor(r.h), w.address)
end
local function snap(w, spot, quiet)
    local it = about(w)
    if not it.spot and not (tiled and it.tile) then it.own = box(w) end
    if (it.spot == "full") ~= (spot == "full") then glass.fill(w.address, spot == "full") end
    it.spot = spot
    put(w, spot)
    soon(look)
    glos_lift(w)
    if not quiet then offer(w, spot) end
end
local function toggle(w) if about(w).spot == "full" then free(w) else snap(w, "full") end end

function glos_snap(address, spot)
    local w = find(address)
    if not w then return end
    if gone(w) then
        glos_back(address)
        soon(function() local again = find(address); if again then snap(again, spot, true) end end, 60)
    else
        snap(w, spot, true)
        hl.dispatch(hl.dsp.focus({ window = key(w) }))
    end
end
function glos_toggle(address) local w = find(address); if w then toggle(w) end end

---- Dragging.
local zone
local function zoneAt(m, x, y)
    local wide, tall = room(m)
    x, y = x - m.x, y - m.y
    if tall > wide and (x <= 22 or x >= wide - 22) then return y < tall / 2 and "left" or "right" end
    if x <= 22 then return y < 150 and "tl" or y > tall - 230 and "bl" or "left" end
    if x >= wide - 22 then return y < 150 and "tr" or y > tall - 230 and "br" or "right" end
    if y <= 12 then return "full" end
end
-- Which side the glass that shows a landing place grows from.
local from = { full = { 0.5, 0 }, left = { 0, 0.5 }, right = { 1, 0.5 }, tl = { 0, 0 }, tr = { 1, 0 }, bl = { 0, 1 }, br = { 1, 1 } }

local function tileAt(w, x, y) -- the tile under the pointer, and whose it is
    for _, o in ipairs(lane()) do
        local r = about(o).tile
        if r and o.address ~= w.address and x >= r.x + w.monitor.x and x < r.x + r.w + w.monitor.x and y >= r.y + w.monitor.y and y < r.y + r.h + w.monitor.y then return o.address, r end
    end
end

hl.on("glos.grab", function(w, move, x, y)
    if not w then return end
    local it = about(w)
    tell("pick", "none")
    if not move then
        if it.spot and it.spot ~= "full" then it.spot = nil end
        return
    end
    held, zone = w.address, nil
    if not it.spot then it.before = box(w) end -- where it goes back to, if this drag ends in a snap
    if it.spot then
        local now = box(w)
        local own = it.own or { w = 800, h = 520 }
        if it.spot == "full" then glass.fill(w.address, false) end
        it.spot = nil
        glass.hold(own.w, own.h, math.max(30, math.min(own.w - 130, (x - w.monitor.x - now.x) / now.w * own.w)), math.max(8, math.min(36, y - w.monitor.y - now.y)))
        look()
    end
end)
hl.on("glos.drag", function(w, x, y)
    if not w or w.address ~= held then return end
    local m = hl.get_monitor_at(x, y) or w.monitor
    local to, r
    if tiled and about(w).tile then to, r = tileAt(w, x, y) else
        to = zoneAt(m, x, y)
        r = to and spots(m)[to]
    end
    if to == zone then return end
    zone = to
    if not to then return glass.land() end
    local side = from[to] or { 0.5, 0.5 }
    if not (tiled and about(w).tile) and to ~= "full" and r.w == spots(m).solo.w then side = { 0.5, to == "right" and 1 or 0 } end
    glass.land(m.x + r.x, m.y + r.y, r.w, r.h, side[1], side[2], to == "full" and 0 or 22)
end)
hl.on("glos.drop", function(w, x, y)
    glass.land()
    local to = zone
    held, zone = nil, nil
    if not w then return end
    if tiled and about(w).tile then
        if to then
            local a, b
            for i, address in ipairs(order) do if address == w.address then a = i elseif address == to then b = i end end
            if a and b then order[a], order[b] = order[b], order[a] end
        end
        return arrange()
    end
    if to then
        local before = about(w).before
        snap(w, to)
        about(w).own, about(w).before = before or about(w).own, nil
        return
    end
    about(w).before = nil
    -- The title stays within reach.
    local now, _, tall = box(w), room(w.monitor)
    local y2 = math.max(4, math.min(tall - 120, now.y))
    if math.abs(y2 - now.y) > 1 then now.y = y2; place(w, now) end
end)

---- The keys: Super and an arrow.
local rises = { left = "tl", right = "tr", bl = "left", br = "right" }
local sinks = { tl = "left", tr = "right", left = "bl", right = "br" }
local function press(way)
    local w = hl.get_active_window()
    if not w or view or select(2, glass.about(w.address)) then return end
    local spot = about(w).spot
    if way == "left" or way == "right" then
        if tiled and about(w).tile then
            local all = lane()
            for i, o in ipairs(all) do
                local other = all[i + (way == "left" and -1 or 1)]
                if o.address == w.address and other then held = w.address; zone = other.address; held = nil
                    for k, address in ipairs(order) do if address == w.address then order[k] = other.address elseif address == other.address then order[k] = w.address end end
                    zone = nil; return arrange()
                end
            end
            return
        end
        -- Pressing the way it already lies lets it go again.
        if spot == way then free(w) else snap(w, way) end
    elseif way == "up" then
        if spot ~= "full" then snap(w, not tiled and rises[spot] or "full") end
    elseif spot == "full" then free(w)
    elseif sinks[spot] then snap(w, sinks[spot])
    else glos_away(w.address) end
end
hl.bind("ALT + F4", hl.dsp.window.close())
for _, way in ipairs({ "left", "right", "up", "down" }) do hl.bind("SUPER + " .. way, function() press(way) end) end

---- Putting away. Hyprland has no minimised windows, so they wait in a hidden space called "away".
local function iconOf(w) -- the middle of its button on the taskbar
    local m = w.monitor or hl.get_active_monitor()
    local _, tall = room(m)
    return icons[w.class] or 330, tall - (covered ~= 0 and covered ~= nil and 0 or 46)
end
function glos_icons(places) icons = places end

local function front(but) -- the window used last
    local best
    for _, w in ipairs(hl.get_windows()) do
        if w.address ~= but and shown(w) and not about(w).away and (not best or w.focus_history_id < best.focus_history_id) then best = w end
    end
    return best
end
local function flat(x, y, w, h) return { x, y, 1, w, 0, 0, 0, h, 0 } end
local function store(w)
    local x, y = iconOf(w)
    glass.pose(w.address, flat(x, y, 1, 1), 0) -- one dot on its button
    hl.dispatch(hl.dsp.window.move({ workspace = "special:away", window = key(w), follow = false }))
    about(w).away = nil
    look()
    -- Hyprland still fades it out where it was, so it stays a dot until that is over. Bringing it back clears the mark.
    local it, address, mark = about(w), w.address, {}
    it.put = mark
    soon(function()
        if it.put ~= mark then return end
        it.put = nil
        if find(address) then glass.pose(address, nil, 0) end
    end, 1500)
end
function glos_away(address)
    local w = find(address)
    if not w or gone(w) or view then return end
    if (w.fullscreen or 0) > 0 then hl.dispatch(hl.dsp.window.fullscreen({ window = key(w) })) end
    about(w).away = true
    local x, y = iconOf(w)
    glass.genie(address, x, y, 34, true, 420)
    local next = front(address)
    if next then hl.dispatch(hl.dsp.focus({ window = key(next) })) end
    arrange()
end
function glos_back(address)
    local w = find(address)
    if not w then return end
    local x, y = iconOf(w)
    if gone(w) or about(w).away then
        about(w).away, about(w).put = nil, nil
        glass.genie(address, x, y, 34, false, 380)
        if gone(w) then
            local space = hl.get_active_workspace()
            hl.dispatch(hl.dsp.window.move({ workspace = tostring(space and space.id or 1), window = key(w), follow = false }))
        end
    end
    hl.dispatch(hl.dsp.focus({ window = key(w) }))
    hl.dispatch(hl.dsp.window.bring_to_top())
    soon(function() look(); arrange(); if (about(w).way or 0) ~= glos_way then glos_turned(address) end end)
end
hl.on("glos.posed", function(w, how)
    if not w then return end
    if about(w).away and (how == "away" or how == "pose") then store(w) end
end)

hl.on("glos.ask", function(w, what)
    if not w then return end
    if what == "close" then hl.dispatch(hl.dsp.window.close({ window = key(w) }))
    elseif what == "minimise" then glos_away(w.address)
    elseif what == "back" then glos_back(w.address)
    elseif what == "toggle" then toggle(w)
    elseif what == "maximise" then if about(w).spot ~= "full" then snap(w, "full") end
    elseif what == "restore" then if about(w).spot == "full" then free(w) end end
end)

---- Windows come and go.
local function fit(w) -- one that would lie under the taskbar or off the screen is made to fit
    local m = w.monitor
    if not m or not w.floating then return end
    local wide, tall = room(m)
    -- A game that calls its full screen "borderless" opens a plain window as large as the screen. It gets all of it.
    if w.xwayland and (w.fullscreen or 0) == 0 and w.size.x >= wide - 1 and w.size.y >= tall - 1 then
        return hl.dispatch(hl.dsp.window.fullscreen({ window = key(w) }))
    end
    local now = box(w)
    local r = inside(m, now)
    if math.abs(r.x - now.x) + math.abs(r.y - now.y) + math.abs(r.w - now.w) + math.abs(r.h - now.h) > 1 then place(w, r) end
end
hl.on("window.open", function(w)
    if not w then return end
    if view then glos_view_end() end
    order[#order + 1] = w.address
    tell("pick", "none")
    if not select(2, glass.about(w.address)) or not tiled then fit(w) end
    if tiled then about(w).own = box(w); arrange() end
    soon(look)
end)
hl.on("window.close", function(w)
    if not w then return end
    for i = #order, 1, -1 do if order[i] == w.address then table.remove(order, i) end end
    known[w.address] = nil
    if view then tell("view", "lost", w.address) end
    soon(function() look(); arrange() end, 40)
end)
for _, name in ipairs({ "window.fullscreen", "window.move_to_workspace", "workspace.active" }) do hl.on(name, function() soon(look) end) end
hl.on("glos.edge", function(low) tell("edge", low and 1 or 0) end)

function glos_tile(on)
    if on == tiled then return end
    tiled = on
    for _, w in ipairs(hl.get_windows()) do
        local it = about(w)
        if on then
            if not it.spot then it.own = box(w) end
            if it.spot ~= "full" then it.spot = nil end
        elseif it.tile then
            it.tile = nil
            if it.spot ~= "full" and it.own then place(w, it.own) end
        end
    end
    arrange()
    soon(look)
end
function glos_hides(on) -- the taskbar hides by itself, so there is more room
    if on == hides then return end
    hides = on
    for _, w in ipairs(hl.get_windows()) do
        local spot = about(w).spot
        if spot and shown(w) then put(w, spot) end
    end
    arrange()
end

---- The picture turns. Each window has a place for the screen lying and one for it standing.
function glos_turning()
    if view then glos_view_end() end
    glos_keys(0)
    tell("pick", "none")
    for _, w in ipairs(hl.get_windows()) do
        local it = about(w)
        if w.monitor and not it.spot and not it.tile and not gone(w) then it.seen = it.seen or {}; it.seen[glos_way % 2] = box(w) end
    end
end
function glos_turned(address)
    for _, w in ipairs(hl.get_windows()) do
        local it = about(w)
        if (not address or w.address == address) and w.monitor and not gone(w) then
            it.way = glos_way
            if it.spot then put(w, it.spot)
            elseif not it.tile and (w.fullscreen or 0) == 0 then place(w, it.seen and it.seen[glos_way % 2] or inside(w.monitor, box(w))) end
        end
    end
    arrange()
    soon(look)
end

---- The keyboard on the screen. The window in use moves out from under it, and back when it is gone.
local keys, lifted = 0, nil
local function near(a, b) return math.abs(a.x - b.x) + math.abs(a.y - b.y) + math.abs(a.w - b.w) + math.abs(a.h - b.h) < 6 end
local function lower()
    local l = lifted
    lifted = nil
    local w = l and find(l.address)
    if w and about(w).spot == l.spot and near(box(w), l.to) then place(w, l.was) end -- unless it was moved meanwhile
end
local function lift(w)
    if lifted and w and lifted.address == w.address then return end
    lower()
    if keys == 0 or not w or not w.monitor or not shown(w) or (w.fullscreen or 0) > 1 then return end
    local was = box(w)
    if was.y + was.h <= keys - 8 then return end
    local to = { x = was.x, w = was.w }
    if about(w).spot == "full" then to.y = math.min(was.y, 0); to.h = keys - 6 - to.y
    else to.h = math.min(was.h, keys - 20); to.y = keys - 8 - to.h end
    lifted = { address = w.address, spot = about(w).spot, was = was, to = to }
    place(w, to)
end
function glos_keys(top) -- where it begins, or 0 when it is gone
    if top == keys then return end
    lower()
    keys = top
    lift(hl.get_active_window())
end
function glos_lift(w) -- it got another place meanwhile
    if lifted and (not w or lifted.address == w.address) then lifted = nil end
    if keys > 0 then soon(function() lift(hl.get_active_window()) end) end
end
hl.on("window.active", function(w) if keys > 0 then lift(w) end end)

local high -- the pointer is at the top of this one
hl.on("glos.top", function(w, on)
    if not w then return end
    local address = w.address
    high = on and address or nil
    if on then
        soon(function()
            local now = high == address and keys == 0 and find(address)
            if now and about(now).spot == "full" and shown(now) then peek = address; put(now, "full") end
        end, 130)
    elseif peek == address then
        peek = nil
        if about(w).spot == "full" then put(w, "full") end
    end
end)

---- The open windows view: the real windows, drawn somewhere else for as long as it is open.
-- A picture standing in the room, turned by 28 degrees, seen from 1700 away.
local function turned(m, x, y, z, w, h)
    local wide, tall = room(m)
    local ox, oy, far = wide * 0.5, tall * 0.45, 1700
    local c, s = math.cos(math.rad(28)), math.sin(math.rad(28))
    local W, A = 1 - z / far, w * s / far
    return { (x - ox) + ox * W, (y - oy) + oy * W, W, w * c + ox * A, oy * A, A, 0, h, 0 }
end
local function at(v, a, b)
    local w = v[3] + a * v[6] + b * v[9]
    return math.floor((v[1] + a * v[4] + b * v[7]) / w + 0.5), math.floor((v[2] + a * v[5] + b * v[8]) / w + 0.5)
end
local function lay(ms)
    local list, sizes, m = {}, {}, nil
    for _, address in ipairs(view.list) do
        local w = find(address)
        if w then m = m or w.monitor; list[#list + 1] = w; sizes[address] = box(w) end
    end
    local n = #list
    tell("view", "clear")
    if n == 0 then return tell("view", "ready") end
    local planes = {}
    local wide, tall = room(m)
    if view.way == "flip" then
        local stack = {}
        for i = 0, n - 1 do
            local w = list[(view.lit - 1 + i) % n + 1]
            local size = sizes[w.address]
            local e = math.min(1, math.min(690, wide * 0.72) / size.w, 450 / size.h)
            planes[w.address] = turned(m, wide / 2 - 116 - 118 * i, tall / 2 - 13 - 46 * i - size.h * e / 2, -190 * i, size.w * e, size.h * e)
            table.insert(stack, 1, w.address)
        end
        glass.stack(stack)
    else
        local cols = n <= 3 and n or math.ceil(n / 2)
        if tall > wide then cols = n <= 3 and 1 or n <= 8 and 2 or 3 end
        local rows = math.ceil(n / cols)
        local GX, TOP, BOT, LAB, GY = 44, 26, tall - 134, 44, 22
        local zoom, tops, high, sum = 0.66, {}, {}, 0
        for r = 1, rows do
            local across, most, count = 0, 0, 0
            for i = (r - 1) * cols + 1, math.min(n, r * cols) do
                local size = sizes[list[i].address]
                across, most, count = across + size.w, math.max(most, size.h), count + 1
            end
            tops[r], high[r], sum = across, most, sum + most
            zoom = math.min(zoom, (wide - 120 - GX * (count - 1)) / across)
        end
        zoom = math.min(zoom, (BOT - TOP - rows * LAB - GY * (rows - 1)) / sum)
        local y = TOP + (BOT - TOP - sum * zoom - rows * LAB - GY * (rows - 1)) / 2
        for r = 1, rows do
            local first, last = (r - 1) * cols + 1, math.min(n, r * cols)
            local x = (wide - tops[r] * zoom - GX * (last - first)) / 2
            for i = first, last do
                local size = sizes[list[i].address]
                planes[list[i].address] = flat(x, y + (high[r] - size.h) * zoom, size.w * zoom, size.h * zoom)
                x = x + size.w * zoom + GX
            end
            y = y + high[r] * zoom + LAB + GY
        end
    end
    for _, w in ipairs(list) do
        local v = planes[w.address]
        glass.pose(w.address, v, ms)
        local x1, y1 = at(v, 0, 0)
        local x2, y2 = at(v, 1, 0)
        local x3, y3 = at(v, 1, 1)
        local x4, y4 = at(v, 0, 1)
        local plane = {}
        for i = 1, 9 do plane[i] = string.format("%.5f", v[i]) end
        tell("view", "at", w.address, x1, y1, x2, y2, x3, y3, x4, y4, table.unpack(plane))
    end
    tell("view", "ready")
end

-- way: "flat" side by side, or "flip" for Flip 3D. list: the windows in the order of the taskbar.
function glos_view(way, list)
    if view then
        view.way, view.lit = way, 1
        if way == "flip" then view.list = view.recent else view.list = view.bar end
        return lay(420)
    end
    tell("pick", "none")
    glass.land()
    local all, awake = {}, {}
    for _, w in ipairs(hl.get_windows()) do
        if w.mapped and w.workspace and (gone(w) or shown(w)) then all[#all + 1] = w end
    end
    table.sort(all, function(a, b) return a.focus_history_id < b.focus_history_id end)
    local recent, last = {}, {}
    for _, w in ipairs(all) do table.insert(gone(w) and last or recent, w.address) end
    for _, a in ipairs(last) do recent[#recent + 1] = a end
    view = { way = way, lit = 1, awake = awake, recent = recent, bar = list }
    view.list = way == "flip" and recent or list
    local space = hl.get_active_workspace()
    for _, w in ipairs(all) do
        if (w.fullscreen or 0) > 0 then hl.dispatch(hl.dsp.window.fullscreen({ window = key(w) })) end
        if gone(w) then
            awake[w.address] = true
            about(w).put = nil
            local x, y = iconOf(w)
            glass.pose(w.address, flat(x - 20, y - 14, 40, 28), 0)
            hl.dispatch(hl.dsp.window.move({ workspace = tostring(space and space.id or 1), window = key(w), follow = false }))
        end
    end
    look()
    lay(420)
end
function glos_view_lit(place) -- Flip 3D: this one comes to the front
    if view and #view.list > 0 then view.lit = (place - 1) % #view.list + 1; lay(420) end
end
function glos_view_drop(address)
    if not view then return end
    for _, list in ipairs({ view.recent, view.bar }) do
        for i = #list, 1, -1 do if list[i] == address then table.remove(list, i) end end
    end
    view.lit = math.min(view.lit, math.max(1, #view.list))
    lay(300)
end
function glos_view_end(address)
    if not view then return end
    local was = view
    view = nil
    for _, a in ipairs(was.recent) do
        local w = find(a)
        if w and was.awake[a] and a ~= address then
            about(w).away = true
            local x, y = iconOf(w)
            glass.pose(a, flat(x - 20, y - 14, 40, 28), 300)
        elseif w then
            glass.pose(a, nil, 420)
        end
    end
    -- Flip 3D changed what lies on what: put it back, the chosen one on top.
    local stack = {}
    for i = #was.recent, 1, -1 do if was.recent[i] ~= address then stack[#stack + 1] = was.recent[i] end end
    if address then stack[#stack + 1] = address end
    glass.stack(stack)
    local w = find(address or was.recent[1])
    if w and not about(w).away then hl.dispatch(hl.dsp.focus({ window = key(w) })) end
    tell("view", "over")
    look()
    soon(arrange, 60)
end

-- After the settings are read again, what is on the screen stays as it is.
for _, w in ipairs(hl.get_windows()) do
    order[#order + 1] = w.address
    if glass.about(w.address) == true then about(w).spot = "full" end
end
soon(function() covered, behind = nil, nil; look() end, 300)
