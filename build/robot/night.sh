#!/bin/bash
# One night of the update robot:  night.sh [DAY]     as root, on Arch or in a container of it
# Takes Arch as it is on DAY (the newest one there is), builds the glass and what else depends on it, puts GlOS together,
# starts it in a pretend computer and looks whether the desktop is there. If all of that works, the folder "out" is a new day:
# everything that has to be published. Publishing is not done here (see .github/workflows/night.yml).
# When only the new Hyprland is the trouble, it tries again with the last good one, so everything else can still go out.
#   GLOS_LAST   the folder of the last good day. Leave it out the very first time
#   GLOS_PLACE  the address where "out" will be, for example https://github.com/WHO/WHAT/releases/download/day-%. "%" becomes the number
#   GLOS_ROBOT  the robot's secret.asc, made by keys.sh
#   GLOS_ARCHIVE another place with the days of Arch, only to try what happens on a bad one
#   GLOS_MIRROR a folder with Arch's packages that is asked first, for example one at home
# It works in /var/tmp/glos-robot, always: every folder it empties is written out in full below.
# It ends with 0 and says NEW DAY or NOTHING NEW, or with 1. report.md says what happened, and out/notes.md is there when
# somebody should have a look all the same.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")"); build=$(dirname "$here")
work=/var/tmp/glos-robot day=${1:-} last=${GLOS_LAST:-}
out=$work/out room=$work/room cache=/var/cache/pacman/pkg archive=${GLOS_ARCHIVE:-https://archive.archlinux.org/repos}
export LC_ALL=C.UTF-8
source "$build/iso/parts.sh"
family() { grep -E '^(hypr[^ ]*|aquamarine|xdg-desktop-portal-hyprland) ' "$last/have" | grep -v '^hyprglass '; } # what belongs to Hyprland and stays behind together with it. The glass is ours, and is built again

say() { echo "== $*"; echo "- $*" >>$work/report.md; }
fail() { say "STOPPED: $*"; return 1; }
gone() { # lets go of everything mounted in the work folder
	local at
	findmnt -rno TARGET | grep "^$work/" | sort -r | while read -r at; do umount "$at" 2>/dev/null || umount -l "$at"; done || true
}
inside() { arch-chroot $room "$@" </dev/null; }
field() { awk -v name="$1" '$1 == name { print $2; exit }' "$2" 2>/dev/null || true; }
signer() { gpg --homedir "$1" --batch --with-colons --list-secret-keys 2>/dev/null | awk -F: '$1 == "fpr" { print $10; exit }'; }
needs() { bash -c 'source "$1/PKGBUILD"; printf "%s\n" "${depends[@]}"; [[ -z $2 ]] || printf "%s\n" "${makedepends[@]}"' - "$build/packages/$1" "${2:-}" | sed 's/[<>=].*//' | grep -vE '^(glos-|hyprglass$|$)' | sort -u; }

pick_day() {
	local ago
	if [[ -z $day ]]; then
		for ago in 0 1 2 3 4 5 6 7; do
			day=$(date -u -d "$ago days ago" +%Y/%m/%d)
			! curl -fsIo /dev/null --max-time 30 "$archive/$day/multilib/os/x86_64/multilib.db" || break
			day=
		done
	fi
	[[ $day =~ ^20[0-9]{2}/[0-9]{2}/[0-9]{2}$ ]] || fail "There is no day in Arch's archive"
}
conf() { # day, [folder with GlOS's own packages]: how pacman gets everything
	local list=$work/list-${1//\//} name
	{
		[[ -z ${GLOS_MIRROR:-} ]] || echo "CacheServer = $GLOS_MIRROR"
		echo 'CacheServer = https://geo.mirror.pkgbuild.com/$repo/os/$arch'
		echo "Server = $archive/$1/\$repo/os/\$arch"
	} >"$list"
	cat <<-CONF
		[options]
		Architecture = auto
		CacheDir = $cache/
		GPGDir = $work/gnupg/
		LogFile = $work/pacman.log
		ParallelDownloads = 8
		SigLevel = Required DatabaseOptional
		LocalFileSigLevel = Optional
	CONF
	[[ -z ${2:-} ]] || printf '[glos]\nServer = file://%s\n' "$2"
	for name in core extra multilib; do printf '[%s]\nInclude = %s\n' $name "$list"; done
}

keys() { # pacman's keys of tonight: Arch's, the owner's and this robot's own
	rm -rf /var/tmp/glos-robot/robot /var/tmp/glos-robot/gnupg /var/tmp/glos-robot/keyrings
	mkdir -p $work/keyrings $work/gnupg
	mkdir -m700 $work/robot
	gpg --homedir $work/robot --batch --quiet --import "${GLOS_ROBOT:?the key of the robot}" 2>/dev/null || true
	me=$(signer $work/robot)
	[[ -n $me ]] || fail "The robot's key cannot be used"
	cp /usr/share/pacman/keyrings/archlinux* "$build"/packages/glos-system/glos{.gpg,-trusted,-revoked} $work/keyrings/
	gpg --homedir $work/robot --batch --export "$me" >$work/robot.gpg
	{
		pacman-key --gpgdir $work/gnupg --init
		pacman-key --gpgdir $work/gnupg --populate-from $work/keyrings --populate archlinux glos
		pacman-key --gpgdir $work/gnupg --add $work/robot.gpg
		pacman-key --gpgdir $work/gnupg --lsign-key "$me"
	} &>$work/keys.log || { tail -3 $work/keys.log; fail "Taking up the keys"; }
	rm -f /var/tmp/glos-robot/glos-keys /var/tmp/glos-robot/list-ours
	local name
	for name in glos-keys list-ours; do
		gpgv --homedir $work/robot --keyring "$build/packages/glos-system/glos.gpg" --output $work/$name "$build/ours/$name" 2>/dev/null || fail "ours/$name is not signed by the owner"
	done
	grep -q "^robot $me " $work/glos-keys || fail "The owner has not allowed this robot"
}
ours() { # the owner's packages and the recipes are the ones the owner signed for
	local kind name sum
	while read -r kind name sum; do
		case $kind in
		package) [[ $(sha256sum "$build/ours/$name" | cut -d' ' -f1) == "$sum" ]] || fail "$name is not the one the owner signed for" ;;
		recipe) [[ $(sum_of "$build/packages/$name") == "$sum" ]] || fail "The recipe of $name is not the one the owner signed for. Run robot/fix.sh" ;;
		esac
	done <$work/list-ours
	for name in "${built[@]}"; do grep -q "^recipe $name " $work/list-ours || fail "The owner's list has no $name"; done
}

make_room() { # a clean Arch of that day, to build in and to run the pretend computer from
	local want
	mapfile -t want < <(for name in "${built[@]}"; do needs "$name" all; done | sort -u)
	if [[ -f $room/ready && $(<$room/ready) == "$day ${want[*]}" ]]; then mount --bind $room $room; return 0; fi
	rm -rf /var/tmp/glos-robot/room; mkdir -p $room
	conf "$day" >$work/room.conf
	pacstrap -C $work/room.conf -c -G -M $room base-devel hyprland "${want[@]}" qemu-system-x86 qemu-hw-display-virtio-gpu qemu-hw-display-virtio-vga >$work/room.log 2>&1 || { tail -15 $work/room.log; fail "Arch of $day does not fit together"; return 1; }
	mount --bind $room $room # a place of its own, as arch-chroot likes it
	inside useradd -m builder
	printf 'MAKEFLAGS="-j%s"\nPKGEXT=".pkg.tar.zst"\n' "$(nproc)" >$room/etc/makepkg.conf.d/glos.conf
	echo glos-robot >$room/etc/hostname # the self-tests of our apps look for it
	echo "$day ${want[*]}" >$room/ready
}
version() { inside pacman -Q "$1" 2>/dev/null | cut -d' ' -f2; }
key_of() { # changes when the package has to be built again
	local dep
	{
		echo "$1 $(sum_of "$build/packages/$1")"
		for dep in $(needs "$1"); do
			# Of Hyprland a second build of the same version counts too: the glass has to fit it exactly.
			if [[ $dep == hyprland ]]; then echo "$dep $(version hyprland)"; else echo "$dep $(version "$dep" | sed 's/-[^-]*$//')"; fi
		done
	} | sha256sum | cut -c1-32
}
arch_quickshell() { # Arch's own Quickshell will do when it was built with the Qt of that day, or is newer than ours
	local file qt theirs
	theirs=$(pacman --config $work/room.conf -r $room -Sp --print-format %v quickshell | tail -1)
	[[ ${theirs%-*} == "$(field pkgver <(tr = ' ' <"$build/packages/quickshell/PKGBUILD"))" ]] || return 0
	file=$cache/quickshell-$theirs-x86_64.pkg.tar.zst
	[[ -f $file ]] || pacman --config $work/room.conf -r $room -Swdd --noconfirm quickshell &>/dev/null || return 1
	qt=$(version qt6-base)
	bsdtar -xOf "$file" .BUILDINFO | grep "^installed = qt6-base-${qt%-*}-" >/dev/null
}
build_all() {
	local name key file how at
	: >$out/built
	for name in "${built[@]}"; do
		if [[ $name == quickshell ]] && arch_quickshell; then say "Quickshell comes from Arch"; continue; fi
		key=$(key_of "$name")
		file=$([[ -z $last ]] || awk -v n="$name" -v k="$key" '$1 == n && $2 == k { print $3 }' "$last/built")
		if [[ -n $file ]] && gpg --homedir $work/robot --batch --verify "$last/$file.sig" "$last/$file" 2>/dev/null; then
			cp "$last/$file" "$last/$file.sig" $out/; how="as before"
		else
			at=$(inside runuser -u builder -- mktemp -d "/home/builder/$name.XXXX")
			cp -r --no-preserve=ownership "$build/packages/$name/." "$room$at/"
			# A new build needs a new number, or no computer would take it. The owner's next change still counts for more.
			sed -i -E "s/^pkgrel=([0-9]+).*/pkgrel=\1.$n/; s/'hyprland=[^']*'/'hyprland=$(version hyprland)'/" "$room$at/PKGBUILD"
			inside chown -R builder: "$at"
			inside runuser -u builder -- bash -c 'cd "$1" && makepkg --nodeps --force' - "$at" >"$work/build-$name.log" 2>&1 || {
				grep -E 'error|FAILED|ERROR' "$work/build-$name.log" | head -12
				fail "$name could not be built with Hyprland $(version hyprland) and Qt $(version qt6-base)"; return 1
			}
			file=$(basename "$(find "$room$at" -maxdepth 1 -name '*.pkg.tar.zst')")
			cp "$room$at/$file" $out/
			gpg --homedir $work/robot --batch --yes --detach-sign --output "$out/$file.sig" "$out/$file"
			how="built"
		fi
		echo "$name $key $file" >>$out/built
		cp "$out/$file" $room/root/
		inside pacman -Udd --noconfirm "/root/$file" >>$work/room.log 2>&1 || { fail "$file could not be installed"; return 1; }
		say "$file: $how"
	done
}
hold() { # the last good Hyprland and its libraries, exactly as they were, with the signatures they had
	local was=$work/held file names
	rm -rf /var/tmp/glos-robot/held; mkdir -p $was/files $was/db $room/root/held
	conf "$(field arch $work/last-day)" "$last" >$was/pacman.conf
	mapfile -t names < <(family | cut -d' ' -f1)
	pacman --config $was/pacman.conf --dbpath $was/db -Sy >/dev/null
	pacman --config $was/pacman.conf --dbpath $was/db -Swdd --noconfirm --noprogressbar "${names[@]}" >$work/held.log 2>&1 || { tail -5 $work/held.log; fail "The last good Hyprland is no longer there"; return 1; }
	for file in $(pacman --config $was/pacman.conf --dbpath $was/db -Spdd --print-format '%f' "${names[@]}"); do
		if [[ -f $last/$file ]]; then cp "$last/$file" "$last/$file.sig" $was/files/; else cp "$cache/$file" "$cache/$file.sig" $was/files/; fi
	done
	cp $was/files/* $out/
	cp $was/files/*.zst $room/root/held/
	rm -f $room/ready # it is no longer that day's Arch, so the next night makes a new one
	inside bash -c 'pacman -Udd --noconfirm /root/held/*.zst' >>$work/room.log 2>&1 || { fail "The last good Hyprland could not be put back"; return 1; }
}
gather() { # the owner's packages, what was built, what was held, and their list
	local file
	for file in $(awk '$1 == "package" { print $2 }' $work/list-ours); do cp "$build/ours/$file" "$build/ours/$file.sig" $out/; done
	repo-add -q $work/half.db.tar.gz $out/*.pkg.tar.zst >/dev/null
	mv $work/half.db.tar.gz $out/glos.db
	rm -f /var/tmp/glos-robot/half.db /var/tmp/glos-robot/half.db.tar.gz.old /var/tmp/glos-robot/half.files /var/tmp/glos-robot/half.files.tar.gz /var/tmp/glos-robot/half.files.tar.gz.old
}
together() { # does all of GlOS fit, and does a computer with the last day get here without a question?
	local fit=$work/fit
	conf "$day" $out >$work/pacman.conf
	rm -rf /var/tmp/glos-robot/fit; mkdir -p $fit/db/local $fit/up
	cp /var/lib/pacman/local/ALPM_DB_VERSION $fit/db/local/
	pacman --config $work/pacman.conf --dbpath $fit/db -Sy >/dev/null
	pacman --config $work/pacman.conf --dbpath $fit/db -Sp --print-format '%r %n %v' "${packages[@]}" "${drivers[@]}" >$work/all 2>$work/all.log || { tail -8 $work/all.log; fail "The packages do not fit together"; return 1; }
	say "All of GlOS is $(wc -l <$work/all) packages, $(grep -c '^glos ' $work/all) of them from here"
	[[ -n $last ]] || return 0
	cp -r $fit/db/sync $fit/up/
	tar -C $fit/up -xf "$last/local.tar.zst"
	find $fit/up/local -mindepth 1 -maxdepth 1 -type d -exec touch {}/files \; # left out there to keep it small, and not needed for this
	pacman --config $work/pacman.conf --dbpath $fit/up -Su --noconfirm --print --print-format '%n %v' >$work/changes 2>$work/changes.log </dev/null || { tail -8 $work/changes.log; fail "A computer with the last day could not be brought to this one"; return 1; }
	say "$(grep -c . $work/changes || true) packages change since the last day"
}
secure() { # what the day repairs, so a computer knows when it is urgent. Without an answer the day goes out all the same
	local lists=$work/lists name was
	rm -rf /var/tmp/glos-robot/lists; mkdir -p "$lists/${day//\//}"
	for name in core extra multilib; do cp $work/fit/db/sync/$name.db "$lists/${day//\//}/"; done
	was=$day; [[ -z $last ]] || was=$(field arch $work/last-day)
	if name=$(GLOS_LISTS=$lists timeout 900 python3 "$here/secure.py" "$archive" "$day" "$was" $out ${last:+"$last"} 2>$work/secure.log) && mv $out/fixes $work/fixes; then
		say "$name"
	else
		tail -3 $work/secure.log
		say "Security: could not be looked at tonight. What was known stays"
		rm -f $out/fixes $out/secure.json
		[[ ! -f $last/secure.json ]] || cp "$last/secure.json" $out/
		grep '^fix ' $work/last-day >$work/fixes 2>/dev/null || true
	fi
}
attempt() { # [held]
	gone
	forget_ours # the first try may have left packages with the same names
	rm -rf /var/tmp/glos-robot/out; mkdir -p $out
	make_room || return 1
	[[ ${1:-} != held ]] || hold || return 1
	say "Hyprland $(version hyprland), Qt $(version qt6-base)"
	build_all && gather && together && bash "$here/desk/try.sh"
}

((EUID == 0)) || { echo "Run it with sudo" >&2; exit 2; }
mkdir -p $work
exec 9>$work/lock; flock -n 9 || { echo "It is running already" >&2; exit 2; }
trap 'gone; forget_ours' EXIT
: >$work/report.md
place=${GLOS_PLACE:?where the day will be published}
forget_ours
pick_day
keys
ours
n=11 # a first day counts for more than anything built by hand before. The image of 31 December 2026 is day 10
if [[ -n $last ]]; then
	last=$(readlink -f "$last")
	gpg --homedir $work/robot --batch --yes --output $work/last-day --decrypt "$last/glos-day" 2>/dev/null || true # it may be from the robot before this one
	[[ $(field number $work/last-day) =~ ^[1-9][0-9]*$ ]] || fail "The last day cannot be read"
	n=$(($(field number $work/last-day) + 1))
	if [[ $(field arch $work/last-day) == "$day" ]] && cmp -s "$last/glos-keys" "$build/ours/glos-keys" && cmp -s "$last/list-ours" "$build/ours/list-ours"; then say "NOTHING NEW"; exit 0; fi
fi
say "Day $n, with Arch of $day"

if ! attempt; then
	[[ -n $last ]] || exit 1
	# Only when something of Hyprland's is new can it be the cause.
	trouble=
	while read -r name was; do now=$(version "$name" || true); [[ -z $now || $now == "$was" ]] || trouble=yes; done < <(family)
	[[ -n $trouble ]] || { say "Hyprland is not the cause, so nothing goes out tonight"; exit 1; }
	wanted=$(version hyprland)
	say "Trying again with the last good Hyprland"
	attempt held || { say "That does not work either, so nothing goes out tonight"; exit 1; }
	{
		printf 'Hyprland %s is held back, computers stay on %s. Everything else goes out as usual.\n' "$wanted" "$(version hyprland)"
		printf 'The glass has to be adapted to it by hand. What happened:\n\n'
		cat $work/report.md
	} >$out/notes.md
fi

# ---- It worked. The day is what a computer needs to know to become exactly what was tried here.
cp "$build/ours/glos-keys" "$build/ours/list-ours" $out/
secure
{
	printf 'glos-day 1\nnumber %s\nmade %s\narch %s\npackages %s\n' "$n" "$(date +%s)" "$day" "${place//%/$n}"
	for name in core extra multilib glos; do echo "$name $(sha256sum $work/fit/db/sync/$name.db | cut -d' ' -f1)"; done
	[[ ! -f $out/notes.md ]] || echo "held $(version hyprland)"
	cat $work/fixes
} >$work/glos-day
gpg --homedir $work/robot --batch --yes --sign --output $out/glos-day $work/glos-day
say "NEW DAY $n"
cp $work/report.md $out/
