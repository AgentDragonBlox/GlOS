#!/bin/bash
# Makes the GlOS image for a USB stick, inside the test machine:  sudo ./make.sh [system] [extra] [image]
#   refresh  only what is newer than in the last "system", for trying things out
#   system   GlOS as it will be on the disk of a computer. The installer copies it as it is.
#   extra    what only the stick has: the installer, the drivers, and somebody who is signed in already
#   image    both, squeezed, with what a computer needs to start from them
# Everything comes from packages that are here already. It stops when one would have to be downloaded.
# With GLOS_DAY set to the folder of a day (robot/night.sh makes one), the image is exactly that day, tried and all.
# Without it, it takes what packages/build.sh made last: for trying things out.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
work=/var/tmp/glos-iso local=/var/lib/glos-packages ours=${GLOS_DAY:-/var/lib/glos-packages} cache=/var/cache/pacman/pkg
root=$work/system extra=$work/extra live=$work/live
day=2026/12/26 # all packages are from this day. Newer ones could break the glass, which is made for exactly these.
owner=${GLOS_OWNER:-/home/glos/.glos-update-key} # signs our packages, see robot/keys.sh
export LC_ALL=C.UTF-8
key=${GLOS_KEY:-/home/glos/.glos-start-key} # what the start-up programs are signed with, see packages/glos-start/PKGBUILD
fail() { echo "STOPPED: $*" >&2; exit 1; }
field() { awk -v name="$1" '$1 == name { print $2; exit }' "$2"; }
if [[ -n ${GLOS_DAY:-} ]]; then
	mkdir -p $work
	gpg --homedir "$owner" --batch --yes --output $work/day --decrypt "$ours/glos-day" 2>/dev/null || true
	day=$(field arch $work/day)
	[[ $day == 20*/*/* ]] || fail "that is not a day"
fi
((EUID == 0)) || fail "run it with sudo"
[[ $(systemd-detect-virt) == vmware ]] || fail "this is meant for the test machine"

source "$here/parts.sh" # packages and drivers

conf() { # a pacman file for the new system: where = file with the repositories
	cat <<-CONF
		[options]
		HoldPkg = pacman glibc
		Architecture = auto
		Color
		CheckSpace
		ParallelDownloads = 5
		SigLevel = Required DatabaseOptional
		LocalFileSigLevel = Optional

		# GlOS itself. It comes first, so what it makes itself wins over Arch's.
		[glos]
		Include = /etc/pacman.d/glos-mirrorlist

		[core]
		Include = /etc/pacman.d/mirrorlist

		[extra]
		Include = /etc/pacman.d/mirrorlist

		[multilib]
		Include = /etc/pacman.d/mirrorlist
	CONF
}
mirrors() {
	cat <<-LIST
		# GlOS uses Arch as it was on one day, because its glass is made for exactly those versions.
		# Every update moves this day on, see /usr/lib/glos/glos-days.
		Server = https://archive.archlinux.org/repos/$day/\$repo/os/\$arch
	LIST
}
release() { # lets go of everything mounted under the work folder
	local at
	findmnt -rno TARGET | grep "^$work/" | sort -r | while read -r at; do umount "$at" || umount -l "$at"; done || true
}
trap release EXIT
inside() { arch-chroot "$@" </dev/null; }

make_refresh() { again=--needed; make_system; }
make_system() {
	release
	forget_ours
	mkdir -p $work
	if [[ -z ${again:-} ]]; then
		[[ ! -d $root ]] || btrfs -q subvolume delete "$root" 2>/dev/null || rm -rf "${root:?}"
		btrfs -q subvolume create $root
	fi
	mirrors >$work/mirrorlist
	# This machine does not know the keys of the updates. The list of a day is checked below, and it holds the sum of every package.
	printf 'SigLevel = Never\nServer = file://%s\n' "$ours" >$work/glos-mirrorlist
	conf | sed "s,/etc/pacman.d/mirrorlist,$work/mirrorlist,; s,/etc/pacman.d/glos-mirrorlist,$work/glos-mirrorlist," >$work/pacman.conf
	echo "CacheDir = $cache/" | sed -i '/^\[options\]/r /dev/stdin' $work/pacman.conf
	mkdir -p $root/var/lib/pacman/sync
	if [[ -n ${GLOS_DAY:-} ]]; then
		pacman -r $root --config $work/pacman.conf -Sy >/dev/null
		for part in core extra multilib glos; do [[ $(sha256sum $root/var/lib/pacman/sync/$part.db | cut -d' ' -f1) == "$(field $part $work/day)" ]] || fail "$part is not the list that was tried"; done
	else
		cp /var/lib/pacman/sync/{core,extra,multilib}.db $root/var/lib/pacman/sync/
		cp $ours/glos.db.tar.zst $root/var/lib/pacman/sync/glos.db
	fi
	rm -rf /var/tmp/glos-iso/sync; cp -r $root/var/lib/pacman/sync $work/sync

	echo "== Looking whether everything is here"
	pacman -r $root --config $work/pacman.conf -Sp ${again:-} "${packages[@]}" >$work/list || fail "the packages do not fit together"
	if grep -v '^file://' $work/list; then fail "these would have to be downloaded"; fi
	wc -l <$work/list

	echo "== Installing"
	# The computer it is made on says nothing about the one it will run on, so no start-up files are made here.
	mkdir -p $root/etc $root/run/glos $root/etc/mkinitcpio.d
	pacstrap -C $work/pacman.conf -c -G -M $root ${again:-} "${packages[@]}" >$work/pacstrap.log 2>&1 || { tail -30 $work/pacstrap.log; fail "installing the packages"; }
	grep -iE '^error|warning: .*(conflict|corrupt)' $work/pacstrap.log || true

	echo "== Setting up"
	conf >$root/etc/pacman.conf
	mirrors >$root/etc/pacman.d/mirrorlist
	# Our own packages: only the versions in use, signed by the owner. Until GlOS is online this folder is where they come from.
	rm -rf ${root:?}$local
	install -d $root$local
	pacman -r $root --config $work/pacman.conf -Slq glos | while read -r file; do ! pacman -r $root -Q "$file" >/dev/null 2>&1 || pacman -r $root --config $work/pacman.conf -Sddp "$file"; done |
		sed 's,^file://,,; s,%3A,:,g' | while read -r file; do
			cp "$file" $root$local/
			gpg --homedir "$owner" --batch --yes --detach-sign --output "$root$local/$(basename "$file").sig" "$file"
		done
	repo-add -q $root$local/glos.db.tar.zst $root$local/*.pkg.tar.zst
	cp $root$local/glos.db.tar.zst $root/var/lib/pacman/sync/glos.db
	cp $work/sync/{core,extra,multilib}.db $root/var/lib/pacman/sync/
	printf '# Changed by glos-days with the first update.\nServer = file://%s\n' "$local" >$root/etc/pacman.d/glos-mirrorlist
	if [[ -n ${GLOS_DAY:-} ]]; then install -Dm644 $work/day $root/var/lib/glos/day; fi
	sed -i 's/^#\(en_GB.UTF-8\|en_US.UTF-8\)/\1/' $root/etc/locale.gen
	echo LANG=en_GB.UTF-8 >$root/etc/locale.conf
	inside $root locale-gen >/dev/null
	inside $root systemctl -q enable NetworkManager systemd-timesyncd greetd bluetooth upower power-profiles-daemon fstrim.timer glos-copies.service glos-proven.path
	inside $root passwd -ql root
	# Nothing that should be different on every computer, and nothing left over from making it.
	rm -rf ${root:?}/etc/pacman.d/gnupg ${root:?}/boot/* ${root:?}/var/log/pacman.log ${root:?}/var/lib/systemd/random-seed
	find $root/var/cache/pacman/pkg $root/var/tmp $root/tmp -mindepth 1 -delete 2>/dev/null || true
	: >$root/etc/machine-id
	rm -f $root/etc/hostname
	btrfs -q property set $root ro false
	pacman -r $root --config $work/pacman.conf -Qk 2>/dev/null | grep -v ' 0 missing files' | head -20 || true
	du -sh $root | cut -f1
}

make_extra() {
	release
	[[ -d $root/usr/share/glos ]] || fail "make the system first"
	rm -rf ${extra:?} ${work:?}/overlay
	mkdir -p $extra $work/overlay $live
	mount -t overlay -o index=off,metacopy=off,redirect_dir=off,lowerdir=$root,upperdir=$extra,workdir=$work/overlay glos-iso $live
	echo "== The installer"
	cp $work/sync/glos.db $live/var/lib/pacman/sync/glos.db
	pacman -r $live --config $work/pacman.conf -Sp --needed glos-installer >$work/list-extra
	if grep -v '^file://' $work/list-extra; then fail "these would have to be downloaded"; fi
	pacstrap -C $work/pacman.conf -c -G -M $live --needed glos-installer >$work/extra.log 2>&1 || { tail -20 $work/extra.log; fail "adding the installer"; }

	echo "== The drivers"
	install -d $live/var/lib/glos-drivers
	pacman -r $live --config $work/pacman.conf -Sp --needed "${drivers[@]}" >$work/list-drivers
	if grep -v '^file://' $work/list-drivers; then fail "these would have to be downloaded"; fi
	sed 's,^file://,,; s,%3A,:,g' $work/list-drivers | while read -r file; do cp "$file" $live/var/lib/glos-drivers/; done
	repo-add -q $live/var/lib/glos-drivers/drivers.db.tar.zst $live/var/lib/glos-drivers/*.pkg.tar.zst
	# These were checked against Arch's keys when they came, and the whole image is checked before it is used.
	printf '[options]\nArchitecture = auto\nSigLevel = Never\n\n[drivers]\nServer = file:///mnt\n' >$live/var/lib/glos-drivers/pacman.conf

	echo "== Who is signed in"
	cp -r --no-preserve=ownership "$here"/live/. $live/
	chmod 755 $live/usr/lib/glos/glos-live-card
	chmod 750 $live/etc/polkit-1/rules.d; chown root:polkitd $live/etc/polkit-1/rules.d 2>/dev/null || true
	inside $live useradd -m -G wheel,video -c GlOS glos
	inside $live passwd -qd glos
	echo 'glos ALL=(root) NOPASSWD: /usr/lib/glos/glos-install' >$live/etc/sudoers.d/glos-live
	chmod 440 $live/etc/sudoers.d/glos-live
	{ cat $live/usr/share/glos/greetd.toml; printf '\n[initial_session]\ncommand = "/usr/lib/glos/glos-session"\nuser = "glos"\n'; } >$live/usr/share/glos/greetd-live.toml
	mkdir -p $live/usr/lib/systemd/system/greetd.service.d
	printf '[Service]\nExecStart=\nExecStart=/usr/bin/greetd --config /usr/share/glos/greetd-live.toml\n' >$live/usr/lib/systemd/system/greetd.service.d/30-live.conf
	install -d -o1000 -g1000 $live/home/glos/{.config,.config/glos,Desktop}
	echo '{"screenOff":0,"sleepAfter":0,"updateLook":false}' >$live/home/glos/.config/glos/settings.json
	cp $live/usr/share/applications/glos-installer.desktop $live/home/glos/Desktop/
	chown -R 1000:1000 $live/home/glos
	echo glos >$live/etc/hostname
	echo KEYMAP=us >$live/etc/vconsole.conf
	ln -sf /usr/share/zoneinfo/UTC $live/etc/localtime
	# Marked as Windows' clock, it is only read. The stick would put it on UTC otherwise, as soon as there is internet,
	# and Windows would be hours off for somebody who only had a look. The installer sets it, on purpose.
	printf '0.0 0 0.0\n0\nLOCAL\n' >$live/etc/adjtime
	inside $live systemctl -q enable glos-live-card.service
	inside $live systemctl -q mask glos-copies.service systemd-firstboot.service fstrim.timer

	echo "== The first moments"
	install -Dm644 "$here"/boot/install-glos-live $live/usr/lib/initcpio/install/glos-live
	install -Dm644 "$here"/boot/hook-glos-live $live/usr/lib/initcpio/hooks/glos-live
	cat >$live/etc/mkinitcpio-live.conf <<-CONF
		HOOKS=(base udev plymouth microcode modconf keyboard block filesystems glos-live)
		COMPRESSION="zstd"
		COMPRESSION_OPTIONS=(-15 -T0)
	CONF
	mkdir -p $work/boot
	kernel=$(basename "$(dirname "$(grep -lx linux $live/usr/lib/modules/*/pkgbase)")")
	cp $live/usr/lib/modules/$kernel/vmlinuz $work/boot/vmlinuz
	inside $live mkinitcpio -c /etc/mkinitcpio-live.conf -k "$kernel" -g /root/live.img >$work/initcpio.log 2>&1 || { cat $work/initcpio.log; fail "the first moments"; }
	grep -iE 'error|warning' $work/initcpio.log || true
	mv $live/root/live.img $work/boot/live.img
	rm -rf ${live:?}/etc/pacman.d/gnupg ${live:?}/var/log/pacman.log
	umount $live
	du -sh $extra $work/boot | cat
}

make_image() {
	release
	local disc=$work/disc mark esp size stamp; mark=$(date +%Y%m%d%H%M%S); stamp=$(sed -n "s/^VERSION_ID=//p" /usr/share/glos/os-release)-$(date +%Y.%m.%d)${GLOS_AGAIN:+-$GLOS_AGAIN} # GLOS_AGAIN=2 for a second one on the same day
	rm -rf ${disc:?}
	mkdir -p $disc/glos $disc/EFI/BOOT $disc/loader/entries $disc/boot
	echo "== Squeezing"
	mksquashfs $root $disc/glos/system.img -noappend -no-progress -quiet -comp zstd -Xcompression-level ${LEVEL:-15} -b 512K &
	local a=$!
	mksquashfs $extra $disc/glos/extra.img -noappend -no-progress -quiet -comp zstd -Xcompression-level ${LEVEL:-15} -b 512K
	wait $a
	(($(stat -c %s $disc/glos/system.img) < 4294967296)) || fail "the system is too large for some sticks"
	sha256sum $disc/glos/system.img | cut -d' ' -f1 >$disc/glos/system.img.sha256
	echo "GlOS $stamp" >"$disc/glos/$mark"

	echo "== What the computer starts"
	# The first is signed by Microsoft. It starts the second, which starts the third, and both have to be signed by us.
	local start=$root/usr/share/glos/start
	cmp $key/cert.pem $start/GlOS-key.pem || fail "the packages were signed with another key"
	cp $start/shimx64.efi $disc/EFI/BOOT/BOOTX64.EFI
	cp $start/mmx64.efi $disc/EFI/BOOT/mmx64.efi
	cp $start/GlOS-key.cer $disc/
	sign() { sbsign --key $key/key.pem --cert $key/cert.pem --output "$2" "$1" 2>/dev/null; sbverify --cert $start/GlOS-key.pem "$2" >/dev/null || fail "signing $2"; }
	sign $root/usr/lib/systemd/boot/efi/systemd-bootx64.efi $disc/EFI/BOOT/grubx64.efi
	sign $work/boot/vmlinuz $disc/boot/vmlinuz
	cp $work/boot/live.img $disc/boot/
	printf 'timeout 4\ndefault 1-glos.conf\nconsole-mode keep\neditor yes\nbeep no\n' >$disc/loader/loader.conf
	entry() { printf 'title %s\nsort-key %s\nlinux /boot/vmlinuz\ninitrd /boot/live.img\noptions glos_live=%s %s\n' "$2" "$1" "$mark" "$3" >"$disc/loader/entries/$1.conf"; }
	local quiet; quiet=$(grep -v '^#' $root/usr/share/glos/cmdline | sed 's/ *panic=[0-9]*//')
	entry 1-glos "GlOS" "$quiet"
	entry 2-simple "GlOS with simple graphics (if the screen stays black)" "$quiet nomodeset"
	entry 3-words "GlOS, showing what it does (if it does not start)" "plymouth.enable=0 loglevel=6"

	esp=$work/esp.img
	size=$(($(du -scm $disc/EFI $disc/loader $disc/boot | tail -1 | cut -f1) + 16))
	! grep -rlE 'BEGIN (RSA |ENCRYPTED )?PRIVATE KEY' $start $disc/EFI $disc/loader || fail "a secret key would end up in the image"
	rm -f $esp
	mkfs.fat -C -F32 -n GLOS_BOOT $esp $((size * 1024)) >/dev/null
	mcopy -s -i $esp $disc/EFI $disc/loader $disc/boot $disc/GlOS-key.cer ::/

	mkdir -p $work/out
	xorriso -no_rc -report_about WARNING -as mkisofs -iso-level 3 -full-iso9660-filenames -joliet -joliet-long -rational-rock \
		-volid GLOS_LIVE -appid GlOS -publisher GlOS -partition_offset 16 \
		-append_partition 2 C12A7328-F81F-11D2-BA4B-00A0C93EC93B $esp -appended_part_as_gpt \
		-eltorito-alt-boot -e --interval:appended_partition_2:all:: -no-emul-boot -eltorito-catalog EFI/boot.cat \
		-output "$work/out/GlOS-$stamp.iso" $disc/
	find $work/out -name "GlOS-*" ! -name "GlOS-$stamp.iso" -delete
	(cd $work/out && sha256sum "GlOS-$stamp.iso" >"GlOS-$stamp.iso.sha256")
	ls -la $work/out
}

[[ $# -gt 0 ]] || set -- system extra image
for part; do case $part in system | refresh | extra | image) "make_$part" ;; *) fail "what is $part?" ;; esac; done
echo "IMAGE READY: $*"
