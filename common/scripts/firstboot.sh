#!/bin/ksh
#
# firstboot.sh - runs once, on the first boot of a freshly installed system
# (called from /etc/rc.firsttime, after the network is up).

LOG=/var/log/distro-firstboot.log
{
	print "=== first boot: $(date) ==="
	/usr/local/bin/hwcheck system
	print
	print "Installing security patches ..."
	/bin/ksh /etc/distro/apply-patches.sh ||
		print "Patches are not complete yet. Run later:  doas distro-update"
	print
	/bin/ksh /etc/distro/install-packages.sh
	print
	print "First boot finished. Restart once to use the patched system:  doas reboot"
} 2>&1 | tee -a $LOG
