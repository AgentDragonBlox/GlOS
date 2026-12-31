#!/bin/bash
# The keys of the update system.
#   keys.sh owner DIR            makes the owner's key, once, and puts its public half into glos-system
#   keys.sh robot DIR            makes a robot's key. DIR/secret.asc is what the robot is given
#   keys.sh allow DIR N ROBOT..  writes ours/glos-keys, signed by the owner: these robots may sign days, and no others.
#                                N goes up by one each time. ROBOT is the DIR of a robot
# DIR is outside this project, always. Whoever has the owner's key can put anything on every computer with GlOS.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")") dir=${2:?where}
umask 077
g() { gpg --homedir "$dir" --batch --quiet --no-tty "$@"; }
finger() { gpg --homedir "$1" --batch --with-colons --list-secret-keys 2>/dev/null | awk -F: '$1 == "fpr" { print $10; exit }'; }
make() {
	[[ -z $(finger "$dir" 2>/dev/null) ]] || { echo "There is a key in $dir already" >&2; exit 1; }
	mkdir -p "$dir"; chmod 700 "$dir"
	g --pinentry-mode loopback --passphrase '' --quick-generate-key "$1" ed25519 sign never
}
umask 077
case ${1:-} in
owner)
	make "GlOS"
	to=$here/../packages/glos-system
	g --export "$(finger "$dir")" >"$to/glos.gpg"
	echo "$(finger "$dir"):5:" >"$to/glos-trusted"
	: >"$to/glos-revoked"
	chmod 644 "$to"/glos.gpg "$to"/glos-trusted "$to"/glos-revoked
	;;
robot)
	make "GlOS update robot"
	g --armor --export-secret-keys "$(finger "$dir")" >"$dir/secret.asc"
	;;
allow)
	[[ ${3:-} =~ ^[1-9][0-9]*$ ]] || { echo "Which number?" >&2; exit 1; }
	mkdir -p "$here/../ours"
	{
		printf 'glos-keys 1\nnumber %s\n' "$3"
		for robot in "${@:4}"; do
			who=$(finger "$robot")
			printf 'robot %s %s\n' "$who" "$(gpg --homedir "$robot" --batch --export "$who" | base64 -w0)"
		done
	} | g --yes --local-user "$(finger "$dir")" --sign --output "$here/../ours/glos-keys"
	chmod 644 "$here/../ours/glos-keys"
	;;
*) sed -n '2,8p' "$0"; exit 2 ;;
esac
