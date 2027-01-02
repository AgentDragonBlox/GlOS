#!/bin/bash
# Starts GlOS in a pretend computer and looks whether everything comes up. Called by night.sh, which has put GlOS together.
# On a machine with /dev/kvm it takes a few minutes. Without it the processor is imitated too, and it takes far longer.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
work=/var/tmp/glos-robot
room=$work/room desk=$work/desk root=$work/desk/root
say() { echo "== $*"; echo "- $*" >>$work/report.md; }
fail() { say "STOPPED: $*"; exit 1; }
inside() { arch-chroot $root "$@" </dev/null; }
tested=(base linux btrfs-progs networkmanager wireplumber glos-system glos-ui glos-shell glos-apps firefox grim)

! mountpoint -q $root || umount $root
rm -rf /var/tmp/glos-robot/desk; mkdir -p $root
truncate -s 14G $desk/disk
mkfs.btrfs -q $desk/disk
mount -o loop,compress=zstd:1,noatime $desk/disk $root
mkdir -p $root/etc/mkinitcpio.d
pacstrap -C $work/pacman.conf -c -G -M $root "${tested[@]}" >$work/desk.log 2>&1 || { tail -15 $work/desk.log; fail "GlOS could not be put together"; }
# What the next night compares with. Without the lists of files, which would only make it large.
tar -C $root/var/lib/pacman --exclude=files --exclude=mtree -I 'zstd -10' -cf $work/out/local.tar.zst local
pacman -r $root --config $work/pacman.conf -Q >$work/out/have

# Somebody who is signed in already, with a password so signing in can be tried as well.
sed -i 's/^#\(en_GB.UTF-8\)/\1/' $root/etc/locale.gen
echo LANG=en_GB.UTF-8 >$root/etc/locale.conf
inside locale-gen >/dev/null
inside useradd -m -G wheel,video -c Robot robot
echo "robot:$(head -c9 /dev/urandom | base64 | tee $root/root/word)" | arch-chroot $root chpasswd
{ cat $root/usr/share/glos/greetd.toml; printf '\n[initial_session]\ncommand = "/usr/lib/glos/glos-session"\nuser = "robot"\n'; } >$root/etc/greetd/robot.toml
mkdir -p $root/etc/systemd/system/greetd.service.d
printf '[Service]\nExecStart=\nExecStart=/usr/bin/greetd --config /etc/greetd/robot.toml\n' >$root/etc/systemd/system/greetd.service.d/90-robot.conf
install -d -o1000 -g1000 $root/home/robot/{.config,.config/glos}
echo '{"screenOff":0,"sleepAfter":0,"updateLook":false}' >$root/home/robot/.config/glos/settings.json
install -Dm755 "$here/look.sh" $root/usr/local/lib/robot/look.sh
cp "$here/pamtry.c" $room/root/; arch-chroot $room gcc -o /root/pamtry /root/pamtry.c -lpam </dev/null
install -m755 $room/root/pamtry $root/usr/local/lib/robot/pamtry
# Rust is part of GlOS, so it has to build a program that runs.
echo 'fn main() { println!("glass"); }' >$root/root/try.rs
[[ $(inside bash -c 'cd /root && rustc -O try.rs && ./try' 2>&1 | tee $work/rust.log) == glass ]] || { tail -5 $work/rust.log; fail "Rust"; }
inside cargo --version >/dev/null || fail "Rust's cargo"
rm -f $root/root/try $root/root/try.rs
say "Rust builds a program"
cat >$root/etc/systemd/system/robot-look.service <<-UNIT
	[Unit]
	After=greetd.service
	[Service]
	Type=oneshot
	ExecStart=/usr/local/lib/robot/look.sh
	TimeoutStartSec=infinity
	[Install]
	WantedBy=graphical.target
UNIT
inside systemctl -q enable NetworkManager greetd bluetooth upower power-profiles-daemon robot-look
inside systemctl -q mask glos-copies.service glos-proven.path systemd-firstboot.service fstrim.timer
kernel=$(basename "$(dirname "$(grep -lx linux $root/usr/lib/modules/*/pkgbase)")")
inside mkinitcpio -S autodetect -k "$kernel" -g /root/first.img >$work/desk-first.log 2>&1 || { tail -5 $work/desk-first.log; fail "The first moments of the start"; }
cp $root/usr/lib/modules/$kernel/vmlinuz $desk/vmlinuz
mv $root/root/first.img $desk/first.img
umount $root

truncate -s 64M $desk/answer
mkdir -p $room/mnt; mount --bind $desk $room/mnt
slow=1 most=900 how=kvm
if ! arch-chroot $room test -w /dev/kvm; then slow=12 most=7200 how=tcg,thread=multi; fi
say "Starting Linux $kernel in a pretend computer$([[ $slow == 1 ]] || echo ', slowly: there is no /dev/kvm here')"
words=$(grep -v '^#' $work/room/usr/share/glos/cmdline 2>/dev/null || true)
began=$SECONDS
mkfifo $desk/ask
( sleep $((most - 30)); echo "screendump /mnt/stuck.ppm" ) >$desk/ask & asker=$!
timeout $most arch-chroot $room qemu-system-x86_64 -machine q35 -accel $how -cpu max -smp "$(nproc)" -m 4096 \
	-kernel /mnt/vmlinuz -initrd /mnt/first.img \
	-append "root=/dev/vda rootfstype=btrfs rw quiet splash loglevel=3 panic=15 console=tty0 console=ttyS0 robot_slow=$slow" \
	-drive file=/mnt/disk,if=virtio,format=raw,cache=unsafe -drive file=/mnt/answer,if=virtio,format=raw,cache=unsafe \
	-device virtio-vga,xres=1280,yres=800 -device virtio-rng-pci -device virtio-tablet-pci -device virtio-keyboard-pci \
	-display none -serial file:/mnt/serial.log -monitor stdio -nic none -no-reboot <$desk/ask >$desk/qemu.log 2>&1 || true
kill $asker 2>/dev/null || true
umount $room/mnt
mkdir -p $desk/said
tar -C $desk/said -xf $desk/answer 2>/dev/null || true
if [[ ! -f $desk/said/result ]]; then tail -n 15 $desk/serial.log $desk/qemu.log; fail "The pretend computer never answered (after $(((SECONDS - began) / 60)) minutes)"; fi
mkdir -p $work/out/pictures; cp $desk/said/*.png $work/out/pictures/ 2>/dev/null || true
grep '^ok' $desk/said/result | sed 's/^ok //' | while read -r line; do say "$line"; done

# The picture itself: neither one flat colour, nor a taskbar without its clock.
tone() { # x y width height: how far the grey values spread, and the brightest one
	awk -v x="$1" -v y="$2" -v w="$3" -v h="$4" -v wide="$wide" 'BEGIN { RS = "[ \n]+" }
		$1 != "" { p = int(i++ / 3); if (i % 3 != 2) next; c = p % wide; r = int(p / wide)
			if (c >= x && c < x + w && r >= y && r < y + h) { n++; s += $1; q += $1 * $1; if ($1 > top) top = $1 } }
		END { m = s / n; print int(sqrt(q / n - m * m)), top + 0 }' $desk/grey
}
grey() { # picture: its dots as numbers, one a line
	read -r wide tall < <(sed -n 2p "$1")
	tail -c $((wide * tall * 3)) "$1" | od -An -v -tu1 -w3 >$desk/grey
}
if [[ -f $desk/said/sign-in.ppm ]]; then
	grey $desk/said/sign-in.ppm
	read -r spread top < <(tone 0 0 "$wide" "$tall")
	((spread > 12)) || echo "bad The sign-in screen is one flat colour" >>$desk/said/result
	read -r spread top < <(tone $((wide / 4)) $((tall / 10)) $((wide / 2)) $((tall / 4)))
	((top > 225)) || echo "bad The clock is missing from the sign-in screen" >>$desk/said/result
fi
if [[ -f $desk/said/desktop.ppm ]]; then
	grey $desk/said/desktop.ppm
	read -r spread top < <(tone 0 0 "$wide" "$tall")
	((spread > 12)) || echo "bad The desktop is one flat colour" >>$desk/said/result
	read -r spread top < <(tone $((wide * 3 / 4)) $((tall - 70)) $((wide / 4)) 70)
	((top > 225 && spread > 12)) || echo "bad The clock is missing from the taskbar" >>$desk/said/result
else
	echo "bad There is no picture of the desktop" >>$desk/said/result
fi
if grep '^bad' $desk/said/result | sed 's/^bad //' >$desk/bad; [[ -s $desk/bad ]]; then
	while read -r line; do say "NOT GOOD: $line"; done <$desk/bad
	cp $desk/said/journal $work/desk-journal 2>/dev/null || true
	fail "The desktop is not as it should be"
fi
say "The desktop works. It took $(((SECONDS - began) / 60)) minutes"
