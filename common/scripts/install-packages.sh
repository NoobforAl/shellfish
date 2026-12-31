#!/bin/ksh
#
# install-packages.sh - install everything in /etc/distro/packages.txt.
# One failing package never stops the rest. Safe to run again any time:
#   doas /etc/distro/install-packages.sh

LIST=${1:-/etc/distro/packages.txt}
LOG=/var/log/distro-packages.log
URL=$(cat /etc/installurl 2>/dev/null)
URL=${URL:-https://cdn.openbsd.org/pub/OpenBSD}

if ! ftp -w 20 -o /dev/null "$URL/" >/dev/null 2>&1; then
	print "No internet connection ($URL) - skipping packages."
	print "Run later:  doas /etc/distro/install-packages.sh"
	exit 1
fi

print "Installing packages (details in $LOG) ..."
ok=0 failed=
while read -r pkg _rest; do
	case $pkg in ''|'#'*) continue ;; esac
	# pkg_add can exit 0 even when it "Can't find" a package, so check
	# its output too.
	out=$(pkg_add -I "$pkg" </dev/null 2>&1)
	rc=$?
	print -r -- "$out" >>$LOG
	if [ $rc -eq 0 ] && ! print -r -- "$out" | grep -q "Can't find"; then
		print "  [ OK ] $pkg"
		ok=$((ok + 1))
	else
		print "  [FAIL] $pkg"
		failed="$failed $pkg"
	fi
done <"$LIST"

print "$ok package(s) installed."
if [ -n "$failed" ]; then
	print "Failed:$failed"
	print "Look up the right name with:  pkg_info -Q <name>"
	exit 1
fi
exit 0
