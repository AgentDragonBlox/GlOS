#!/bin/bash
# Builds every GlOS package and installs them. Runs inside the virtual machine.
# Packages that have not changed are not built again. With --here the rest of the system is left as it is.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

# An app that names something like the shared window does replaces it without a word: Calculator once lost its window
# buttons that way. So no two may have the same name.
members() { sed -nE 's/^    (readonly |default |required )*(property [^ ]+|function|signal) ([A-Za-z_0-9]+).*/\3/p' "$1" | sort -u; }
for app in $(grep -lE '^AppWindow \{' glos-*/*.qml); do
	if clash=$(comm -12 <(members glos-ui/AppWindow.qml) <(members "$app")) && [[ -n $clash ]]; then
		echo "error: $app has the same name as the shared window: $clash" >&2
		exit 1
	fi
done

# In a script, a second function with the same name takes the place of the first without a word too.
for script in $(grep -lE '^#!/bin/(ba)?sh' */*); do
	if twice=$(grep -oE '^[a-z_]+\(\)' "$script" | sort | uniq -d) && [[ -n $twice ]]; then
		echo "error: $script has two functions called $twice" >&2
		exit 1
	fi
done

repo=/var/lib/glos-packages
if ! grep -q '^\[glos\]' /etc/pacman.conf; then
	sudo install -d -o "$USER" "$repo"
	repo-add -q "$repo/glos.db.tar.zst"
	# Ours comes first, so our Quickshell wins over Arch's.
	sudo sed -i "0,/^\[core\]/s||[glos]\nSigLevel = Optional TrustAll\nServer = file://$repo\n\n[core]|" /etc/pacman.conf
fi
# Steam and the 32-bit parts that games need are in a list of their own, which Arch leaves off.
if ! grep -q '^\[multilib\]' /etc/pacman.conf; then
	sudo sed -i '/^#\[multilib\]$/,/^#Include/s/^#//' /etc/pacman.conf
	[[ ${1:-} != --here ]] || { echo "error: the multilib list is new, run this once without --here" >&2; exit 1; }
fi
[[ ${1:-} == --here ]] || sudo pacman -Syu --noconfirm

export PKGDEST=$repo MAKEFLAGS="-j$(nproc)"
# One build is many small changes: no copy of the system for each.
sudo mkdir -p /run/glos && sudo touch /run/glos/building
trap 'sudo rm -f /run/glos/building' EXIT
for name in hyprglass quickshell glos-start glos-system glos-ui glos-shell glos-apps glos-windows glos-testbench glos-games glos-installer; do # the test bench brings a Vulkan driver, or Steam would pick one
	echo "== $name"
	sum=$(cat "$name"/* 2>/dev/null | sha256sum)
	if [[ -f $repo/$name.sum && $(<"$repo/$name.sum") == "$sum" ]]; then
		echo "unchanged"
	else
		work=$(mktemp -d "$HOME/build-$name.XXXX")
		cp "$name"/* "$work"
		(cd "$work" && makepkg -s --noconfirm --force)
		file=$(cd "$work" && makepkg --packagelist)
		sudo pacman -U --noconfirm "$file"
		repo-add -q "$repo/glos.db.tar.zst" "$file"
		rm -rf "$work"
		echo "$sum" >"$repo/$name.sum"
	fi
done

sudo /usr/lib/glos/glos-copies setup # earlier versions. Changes nothing when it is there
sudo systemctl enable greetd bluetooth upower power-profiles-daemon
echo "PACKAGES READY"
