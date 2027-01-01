#!/bin/bash
# Runs inside the pretend computer. It waits for the desktop, opens every app, tries to sign in, and writes down what it saw.
export LC_ALL=C.UTF-8
slow=$(grep -o 'robot_slow=[0-9]*' /proc/cmdline | cut -d= -f2) # how much longer to wait at most
pause=$((slow > 1 ? 4 : 1)) # and between things
to=/run/robot; mkdir -p $to; : >$to/result
ok() { echo "ok $*" >>$to/result; echo "ROBOT ok $*" >/dev/ttyS0; }
bad() { echo "bad $*" >>$to/result; echo "ROBOT bad $*" >/dev/ttyS0; }
soon() { # seconds, command: until it is true, or the time is up
	local until=$((SECONDS + $1 * slow)); shift
	until "$@"; do ((SECONDS < until)) || return 1; sleep 1; done
}
who=robot run=/run/user/1000
as() { runuser -u $who -- env XDG_RUNTIME_DIR=$run DBUS_SESSION_BUS_ADDRESS=unix:path=$run/bus WAYLAND_DISPLAY="$screen" HYPRLAND_INSTANCE_SIGNATURE="$sign" "$@"; }
crashes() { coredumpctl --no-pager --no-legend list "$@" 2>/dev/null | awk '{ print $(NF-5), $(NF-1) }'; } # whose, and what
finish() {
	systemctl --failed --no-legend --plain | awk '{ print $1 }' | while read -r unit; do bad "$unit did not start"; done
	# When a session is ended from outside, some of its programs trip over the screen that is gone (Xwayland, Hyprland's helper for sharing the screen).
	# Nobody notices. So from then on (over), what crashes in that session does not count. Everything else still does.
	{ crashes ${over:+--until=@$over}; [[ -z ${over:-} ]] || crashes --since=@$over | grep -v "^$(id -u robot) "; } | cut -d' ' -f2 | sort | uniq -c | while read -r n what; do bad "$what crashed, $n times"; done
	journalctl -b --no-pager | tail -3000 >$to/journal
	tar -C $to -cf /dev/vdb .
	sync
	systemctl poweroff
	exit
}
hypr() { sign=$(ls -t $run/hypr 2>/dev/null | head -1); screen=$(cd $run 2>/dev/null && ls -d wayland-[0-9] 2>/dev/null | head -1); [[ -n $sign && -n $screen ]] && as timeout 20 hyprctl monitors 2>/dev/null | grep -q Monitor; }
layer() { as timeout 20 hyprctl layers 2>/dev/null | grep -q "namespace: $1"; }
window() { as timeout 20 hyprctl clients 2>/dev/null | grep -q "class: $1$"; }
picture() { as timeout $((30 * slow)) grim "${@:2}" - >"$to/$1" 2>/dev/null; }

ok "Linux $(uname -r) starts"
soon 120 eval "hypr || systemctl -q is-failed greetd"; hypr || { bad "Hyprland did not start"; finish; }
ok "Hyprland starts"
for name in glos-wallpaper glos-bar-apps glos-bar-tray; do soon 90 layer $name || { bad "$name is missing"; finish; }; done
ok "The desktop and both taskbars are there"
if as hyprctl plugin list | grep -qi hyprglass; then ok "The glass is loaded"; else bad "The glass is not loaded"; fi
wrong=$(as hyprctl configerrors | grep . | head -3)
[[ -z $wrong || $wrong == *"no errors"* ]] || bad "Hyprland does not like our settings: $wrong"
sleep $((4 * pause))
picture desktop.ppm -t ppm; picture 1-desktop.png -t png
n=2
for app in glos-files glos-settings glos-terminal glos-calendar glos-monitor glos-calculator firefox; do
	as hyprctl dispatch "hl.dsp.exec_cmd(\"$app\")" >/dev/null
	if soon 45 window $app; then
		sleep $((3 * pause)); picture "$n-$app.png" -t png
		soon 6 window $app && ok "$app opens" || bad "$app closed by itself" # asked more than once: a busy computer does not always answer
	else bad "$app does not open"; fi
	as hyprctl clients | awk '/pid: / { print $2 }' | xargs -r kill 2>/dev/null
	n=$((n + 1))
	sleep $pause
done
layer glos-bar-tray || bad "The taskbar went away"
# Signing in, with the same rules as the sign-in screen: the right password yes, a wrong one no.
if /usr/local/lib/robot/pamtry glos-sign-in robot "$(</root/word)" >/dev/null 2>&1; then ok "Signing in works"; else bad "The right password does not sign in"; fi
! /usr/local/lib/robot/pamtry glos-sign-in robot wrong-one >/dev/null 2>&1 || bad "A wrong password signs in"
# Looking for updates, as somebody without special rights: glos-days fetches a list, here from a folder, as there is no internet.
if as bash -c 'days=${1:-/usr/lib/glos/glos-days}; dir=$(mktemp -d); mkdir $dir/{sync,from}; tar -czf $dir/from/robot.db -T /dev/null
	{ sed "/^\[[^o]/,\$d" /etc/pacman.conf; printf "[robot]\nSigLevel = Never\nServer = file://%s/from\n" $dir; } >$dir/pacman.conf
	eval "$(sed -n "/^sync_lists()/,/^}/p" $days)"; sums() { [[ -s $dir/sync/robot.db ]]; }
	sync_lists fakeroot --' bash ${days:-}; then ok "Looking for updates works"; else bad "Nobody can look for updates"; fi
for unit in pipewire wireplumber; do as systemctl --user -q is-active $unit || bad "$unit is not running, so there is no sound"; done
systemctl -q is-active NetworkManager || bad "NetworkManager is not running"
# The sign-in screen itself: without it nobody gets in. greetd signs somebody in by itself only once, so now it is shown.
sleep $pause; over=$(date +%s)
systemctl restart greetd
who=greeter run=/run/user/$(id -u greeter)
if soon 90 hypr && soon 60 layer glos-sign-in; then sleep $((4 * pause)); picture sign-in.ppm -t ppm; picture 9-sign-in.png -t png; ok "The sign-in screen is there"; else bad "The sign-in screen does not come"; fi
finish
