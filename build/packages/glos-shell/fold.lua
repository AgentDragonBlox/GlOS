-- What this computer can do besides typing and pointing: it may fold back and have a touchscreen.
-- The desktop and the sign-in screen read it from a file of their own, as three times 0 or 1:
-- it is folded back now, it has a touchscreen, and it has a switch that tells the folding.

local folder = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local file, me = folder .. "/glos-fold", os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "-"

-- Some of these switches only appear at the first fold, so the usual names are always listened for.
local switches = { ["Intel HID switches"] = true, ["Intel Virtual Switches"] = true, ["Dell WMI hotkeys"] = true }
local touch, tells = 0, 0
local under = {} -- the keyboard and the touchpad of the laptop itself, which lie underneath when it is folded back
local function look()
    local list, name, direct, bus, prop = io.open("/proc/bus/input/devices"), nil, false, "", 0
    local pads, mice = {}, {}
    for line in list and list:lines() or function() end do
        bus = line:match("^I: Bus=(%x+)") or bus
        local said, props, abs, sw = line:match('^N: Name="(.*)"'), line:match("^B: PROP=(%x+)"), line:match("^B: ABS="), line:match("^B: SW=.-(%x+)%s*$")
        if said then name, direct = said, false end
        if props then prop = tonumber(props, 16); direct = prop & 2 ~= 0 end
        -- 0011 is the old plug for keyboards, which only built-in ones still have, and 0018 and 001D are wires inside a laptop.
        if name and bus == "0011" and line:match("^H:.*kbd") then under[name] = true end
        if name and (bus == "0011" or bus:lower() == "0018" or bus:lower() == "001d") then
            if abs and prop & 1 ~= 0 then under[name] = true; pads[name:gsub("%s*%S+$", "")] = true
            elseif name:match(" Mouse$") then mice[name] = name:gsub(" Mouse$", "") end
        end
        if abs and direct then touch = 1 end
        if name and sw and tonumber(sw, 16) & 2 ~= 0 then switches[name] = true; tells = 1 end
    end
    for mouse, start in pairs(mice) do if pads[start] then under[mouse] = true end end -- the same touchpad, as a mouse
    if list then list:close() end
end
-- Folded back, hands hold the laptop where its keys are. Nothing there may type, click or switch it off.
local rests = {}
local function rest(folded)
    for name in pairs(folded and under or rests) do
        hl.device({ name = name:lower():gsub("[%s,]", "-"), enabled = not folded })
        rests[name] = folded or nil
    end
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
    note(now); rest(now == 1)
    for switch in pairs(switches) do
        if not bound[switch] then
            bound[switch] = true
            hl.bind("switch:on:" .. switch, function() now = 1; note(1); rest(true) end, { locked = true })
            hl.bind("switch:off:" .. switch, function() now = 0; note(0); rest(false) end, { locked = true })
        end
    end
end
all()
-- A touchscreen may wake up later than the desktop.
for _, ms in ipairs({ 3000, 10000, 30000 }) do hl.timer(function() local t, s = touch, tells; look(); if t ~= touch or s ~= tells then all() end end, { timeout = ms, type = "oneshot" }) end

for on, closed in pairs({ on = true, off = false }) do hl.bind("switch:" .. on .. ":Lid Switch", function() glos_lid(closed) end, { locked = true }) end

-- The power button. Linux would switch off at once, whatever is open, so while there is a desktop that is left to us.
-- It ends with Hyprland: then the button works as before.
hl.on("hyprland.start", function() hl.exec_cmd("p=$PPID; while [ \"$(cat /proc/$p/comm 2>/dev/null)\" != Hyprland ] && [ \"${p:-1}\" -gt 1 ]; do p=$(awk '$1 == \"PPid:\" { print $2 }' /proc/$p/status); done; exec systemd-inhibit --what=handle-power-key --mode=block --who=GlOS --why='The desktop decides' tail --pid=\"$p\" -f /dev/null") end)
hl.bind("XF86PowerOff", function()
    if now == 1 then return end -- a hand holds the laptop there
    if glos_power then glos_power() else hl.exec_cmd("systemctl poweroff") end
end, { locked = true })
hl.bind("XF86PowerOff", function() if glos_power then glos_power() end end, { locked = true, release = true })
