# What GlOS is made of. For the image (iso/make.sh) and for the update robot (robot/night.sh), so both mean the same.
packages=(base linux linux-lts sudo nano btrfs-progs dosfstools efibootmgr networkmanager wireplumber
	glos-system glos-ui glos-shell glos-apps glos-windows glos-games firefox
	linux-firmware sof-firmware intel-ucode vulkan-intel lib32-vulkan-intel intel-media-driver)
drivers=(nvidia-open nvidia-open-lts nvidia-utils lib32-nvidia-utils libva-nvidia-driver nvidia-prime)
built=(hyprglass quickshell glos-ui glos-apps) # compiled for one exact Hyprland and Qt. The robot builds them, in this order
plain=(glos-start glos-system glos-shell glos-windows glos-games glos-installer) # the same for every day. Made and signed by the owner, see robot/fix.sh
sum_of() { (cd "$1" && find . -type f | LC_ALL=C sort | xargs -d '\n' sha256sum | sha256sum | cut -d' ' -f1); } # everything in a folder
forget_ours() { # pacman keeps what it fetched by name, and ours can be made twice under one name
	find /var/cache/pacman/pkg -maxdepth 1 -type f \( -name 'glos-*' -o -name 'hyprglass-*' -o -regex '.*/quickshell-[^-]*-[0-9]+\.[0-9]+-.*' \) -delete
}
