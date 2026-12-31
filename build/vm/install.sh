#!/bin/bash
# Installs Arch on the virtual disk. Runs inside the virtual machine, from the
# Arch image. It refuses to run anywhere else. DAY=2026/12/29 takes Arch as it was on that day, and stays there.
set -euo pipefail

stop() { echo "STOPPED: $*" >&2; exit 1; }

[[ $(systemd-detect-virt) == vmware ]] || stop "this is not a VMware virtual machine"
[[ -d /run/archiso ]] || stop "this is not the Arch install image"

mapfile -t disks < <(lsblk -dnpo NAME,TYPE | awk '$2 == "disk" && $1 !~ /zram|loop|\/fd[0-9]/ {print $1}')
[[ ${#disks[@]} == 1 ]] || stop "expected exactly one disk, found ${#disks[@]}"
disk=${disks[0]}
[[ $(lsblk -dno MODEL "$disk") == *VMware* ]] || stop "$disk is not a VMware virtual disk"
[[ -z $(lsblk -nro NAME "$disk" | sed 1d) ]] || stop "$disk already has something on it"

echo "== Dividing $disk"
sgdisk -n1:0:+1G -t1:ef00 -c1:BOOT -n2:0:0 -t2:8304 -c2:GLOS "$disk"
udevadm settle
boot=/dev/disk/by-partlabel/BOOT root=/dev/disk/by-partlabel/GLOS
mkfs.fat -F32 "$boot"
mkfs.btrfs -q "$root"
mount "$root" /mnt
btrfs -q subvolume create /mnt/@
btrfs -q subvolume create /mnt/@home
umount /mnt
mount -o subvol=@,compress=zstd,noatime "$root" /mnt
mount --mkdir -o subvol=@home,compress=zstd,noatime "$root" /mnt/home
mount --mkdir -o umask=0077 "$boot" /mnt/boot

echo "== Installing Arch"
timedatectl set-ntp true
sed -i 's/^#\?ParallelDownloads.*/ParallelDownloads = 8/' /etc/pacman.conf
[[ -z ${DAY:-} ]] || echo "Server = https://archive.archlinux.org/repos/$DAY/\$repo/os/\$arch" >/etc/pacman.d/mirrorlist
pacstrap -K /mnt base base-devel linux linux-lts btrfs-progs \
	limine networkmanager openssh open-vm-tools zram-generator git rsync nano \
	mtools libisoburn squashfs-tools sbsigntools dosfstools arch-install-scripts # the last line is what iso/make.sh needs
genfstab -U /mnt >>/mnt/etc/fstab
# Building Quickshell wants more memory than a small machine has.
# In a place of its own: the system cannot be copied before an update while a swap file in it is in use.
btrfs -q subvolume create /mnt/swap
btrfs filesystem mkswapfile --size 8g /mnt/swap/file >/dev/null
echo '/swap/file none swap defaults 0 0' >>/mnt/etc/fstab

echo "== Setting up"
echo glos >/mnt/etc/hostname
echo LANG=en_GB.UTF-8 >/mnt/etc/locale.conf
echo KEYMAP=us >/mnt/etc/vconsole.conf
sed -i 's/^#en_GB.UTF-8/en_GB.UTF-8/' /mnt/etc/locale.gen
printf '[zram0]\nzram-size = ram / 2\n' >/mnt/etc/systemd/zram-generator.conf
arch-chroot /mnt locale-gen
arch-chroot /mnt hwclock --systohc

# Test bench only: no password, and sign-in only with the key on this computer.
arch-chroot /mnt useradd -m -G wheel,video,input glos
arch-chroot /mnt passwd -d glos # signs in with just the arrow
echo 'glos ALL=(ALL) NOPASSWD: ALL' >/mnt/etc/sudoers.d/glos-testbench
chmod 440 /mnt/etc/sudoers.d/glos-testbench
printf 'PasswordAuthentication no\nPermitRootLogin no\n' >/mnt/etc/ssh/sshd_config.d/10-glos.conf
install -d -m700 /mnt/home/glos/.ssh
install -m600 /root/.ssh/authorized_keys /mnt/home/glos/.ssh/authorized_keys
arch-chroot /mnt chown -R glos:glos /home/glos/.ssh
arch-chroot /mnt systemctl enable NetworkManager sshd vmtoolsd systemd-timesyncd

echo "== Start-up"
install -Dm644 /mnt/usr/share/limine/BOOTX64.EFI /mnt/boot/EFI/BOOT/BOOTX64.EFI
cmdline="root=UUID=$(blkid -s UUID -o value "$root") rootflags=subvol=@ rw"
cat >/mnt/boot/EFI/BOOT/limine.conf <<CONF
timeout: 2

/GlOS
    protocol: linux
    path: boot():/vmlinuz-linux
    cmdline: $cmdline
    module_path: boot():/initramfs-linux.img

/GlOS, long-term kernel
    protocol: linux
    path: boot():/vmlinuz-linux-lts
    cmdline: $cmdline
    module_path: boot():/initramfs-linux-lts.img
CONF
sync
umount -R /mnt
echo "ARCH INSTALLED"
