#!/bin/bash
# A change to GlOS itself goes out:  fix.sh OWNER      on the owner's computer, after packages/build.sh
# OWNER is the folder with the owner's key (see keys.sh). It puts the packages that are the same for every day into ours/,
# signed, and signs for the recipes the robot builds from. The robot takes nothing that is not in this list.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")") owner=${1:?the folder with the key of the owner}
cd "$here/.."
source iso/parts.sh
who=$(gpg --homedir "$owner" --batch --with-colons --list-secret-keys 2>/dev/null | awk -F: '$1 == "fpr" { print $10; exit }')
[[ $(cat packages/glos-system/glos-trusted) == "$who:5:" ]] || { echo "GlOS knows another owner" >&2; exit 1; }
mkdir -p ours
find ours -maxdepth 1 -name '*.pkg.tar.zst*' -delete
{
	echo "glos-ours 1"
	for name in "${plain[@]}"; do
		file=$(bash -c 'source "$1/PKGBUILD"; echo "$pkgname-$pkgver-$pkgrel-$arch.pkg.tar.zst"' - "packages/$name")
		[[ -f /var/lib/glos-packages/$file ]] || { echo "$file is not built yet" >&2; exit 1; }
		cp "/var/lib/glos-packages/$file" ours/
		gpg --homedir "$owner" --batch --yes --detach-sign --output "ours/$file.sig" "ours/$file"
		echo "package $file $(sha256sum "ours/$file" | cut -d' ' -f1)"
	done
	for name in "${built[@]}"; do echo "recipe $name $(sum_of "packages/$name")"; done
} >ours/half
gpg --homedir "$owner" --batch --yes --sign --output ours/list-ours ours/half
rm ours/half
echo "READY: $(ls ours | wc -l) files in ours"
