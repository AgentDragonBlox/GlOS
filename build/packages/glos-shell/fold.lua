-- What this computer can do besides typing and pointing: it may fold back and have a touchscreen.
-- The desktop and the sign-in screen read it from a file of their own, as three times 0 or 1:
-- it is folded back now, it has a touchscreen, and it has a switch that tells the folding.

local folder = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local file, me = folder .. "/glos-fold", os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "-"

-- Some of these switches only appear at the first fold, so the usual names are always listened for.
local switches = { ["Intel HID switches"] = true, ["Intel Virtual Switches"] = true, ["Dell WMI hotkeys"] = true }
local touch, tells = 0, 0
local function look()
    local list, name, direct = io.open("/proc/bus/input/devices"), nil, false
    for line in list and list:lines() or function() end do
        local said, prop, abs, sw = line:match('^N: Name="(.*)"'), line:match("^B: PROP=(%x+)"), line:match("^B: ABS="), line:match("^B: SW=.-(%x+)%s*$")
        if said then name, direct = said, false end
        if prop then direct = tonumber(prop, 16) & 2 ~= 0 end
        if abs and direct then touch = 1 end
        if name and sw and tonumber(sw, 16) & 2 ~= 0 then switches[name] = true; tells = 1 end
    end
    if list then list:close() end
end
local function note(folded)
    look()
    local f = io.open(file .. ".new", "w")
    if not f then return end
    f:write(me, " ", folded, " ", touch, " ", tells, "\n")
    f:close()
    os.rename(file .. ".new", file)
end
local old = io.open(file)
local mine, folded = (old and old:read("a") or ""):match("^(%S+) (%d)")
if old then old:close() end
local now, bound = mine == me and tonumber(folded) or 0, {} -- or it is from an earlier session
local function all()
    note(now)
    for switch in pairs(switches) do
        if not bound[switch] then
            bound[switch] = true
            hl.bind("switch:on:" .. switch, function() now = 1; note(1) end, { locked = true })
            hl.bind("switch:off:" .. switch, function() now = 0; note(0) end, { locked = true })
        end
    end
end
all()
-- A touchscreen may wake up later than the desktop.
for _, ms in ipairs({ 3000, 10000, 30000 }) do hl.timer(function() local t, s = touch, tells; look(); if t ~= touch or s ~= tells then all() end end, { timeout = ms, type = "oneshot" }) end

for on, closed in pairs({ on = true, off = false }) do hl.bind("switch:" .. on .. ":Lid Switch", function() glos_lid(closed) end, { locked = true }) end
