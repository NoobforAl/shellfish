#!/bin/ksh
#
# apply-patches.sh - install ALL missing OpenBSD security patches.
#
# Usage: apply-patches.sh         now (first boot, nightly job, distro-update)
#        apply-patches.sh boot    in the background at boot: waits for the
#                                 network and leaves a note for the next login
#
# Exit: 0 = up to date, 1 = failed (or already running).

MODE=${1:-now}
LOCK=/var/run/distro-patch.lock          # /var/run is emptied at every boot
NOTE=/var/run/distro-patch.note          # shown at login by ~/.profile
URL=$(cat /etc/installurl 2>/dev/null)
URL=${URL:-https://cdn.openbsd.org/pub/OpenBSD}

# syspatch stops after it has updated itself and must then be run again. Its
# exit code does not tell that apart from "nothing left to do", so run it
# until the list of installed patches stops changing.
function patch_all {
	typeset _before _after _rc _i=0
	while [ $_i -lt 5 ]; do
		_i=$((_i + 1))
		_before=$(/usr/sbin/syspatch -l)
		/usr/sbin/syspatch
		_rc=$?
		_after=$(/usr/sbin/syspatch -l)
		[ $_rc -eq 0 ] && return 0
		[ "$_before" = "$_after" ] && break
	done
	[ $_rc -eq 2 ]                   # 2 = no patches missing
}

function online {
	ftp -w 20 -o /dev/null "$URL/" >/dev/null 2>&1
}

# Only one job at a time may install patches.
lock() {
	if ! mkdir "$LOCK" 2>/dev/null; then
		print "Security patches are already being installed by another job."
		exit 1
	fi
	trap 'rmdir "$LOCK"' EXIT
	trap 'exit 1' HUP INT TERM
}

if [ "$MODE" != boot ]; then
	lock
	patch_all
	exit $?
fi

# --- boot mode --------------------------------------------------------
# syspatch refuses to run while the kernel is being relinked, which starts
# at the very end of the boot. Let that finish first (up to 30 minutes).
sleep 30
i=0
while pgrep -qf reorder_kernel && [ $i -lt 120 ]; do
	sleep 15
	i=$((i + 1))
done

# Wait up to 10 minutes for the internet; without it, try at the next boot.
i=0
until online; do
	i=$((i + 1))
	[ $i -lt 10 ] || { print "$(date): no internet, patches not checked"; exit 1; }
	sleep 60
done

lock
missing=$(/usr/sbin/syspatch -c)
if [ -z "$missing" ]; then
	print "$(date): no patches found to install"
	exit 0
fi

print "$(date): installing patches"
print "Security patches are being installed. Please don't switch off yet." >$NOTE
if patch_all; then
	print "Security patches were installed. Restart to finish:  doas reboot" >$NOTE
else
	print "Some security patches could not be installed. Run:  doas distro-update" >$NOTE
	exit 1
fi
