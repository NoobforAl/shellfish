#!/bin/ksh
#
# harden.sh - apply the distro's security defaults and user dotfiles.
#
# Runs INSIDE the target system, at build/install time only:
#   - installer: from /install.site (chroot of the new system)
#   - live USB:  from build-live.sh (chroot of the image)
#
# Usage: harden.sh install|live

MODE=${1:-install}
. /etc/distro/distro.conf

function log { print "[harden] $*"; }

# --- SSH --------------------------------------------------------------
# sshd uses the FIRST value it reads for each option, so our block goes on
# top of the stock sshd_config, which stays untouched below it.
CFG=/etc/ssh/sshd_config
if [ -f $CFG ] && ! grep -q '^# BEGIN distro-hardening' $CFG; then
	keys=no
	for f in /home/*/.ssh/authorized_keys; do
		[ -s "$f" ] && keys=yes
	done
	{
		print "# BEGIN distro-hardening (first value wins in sshd_config)"
		print "PermitRootLogin no"
		print "MaxAuthTries 3"
		print "LoginGraceTime 30"
		print "X11Forwarding no"
		print "ClientAliveInterval 300"
		print "ClientAliveCountMax 2"
		if [ $keys = yes ]; then
			print "# An SSH key was given at install time: allow keys only."
			print "PasswordAuthentication no"
			print "KbdInteractiveAuthentication no"
		elif [ $MODE = live ]; then
			print "# Live images can be shared with a known password: allow keys only."
			print "PasswordAuthentication no"
			print "KbdInteractiveAuthentication no"
		fi
		print "# END distro-hardening"
		print
		cat $CFG
	} >$CFG.new && mv $CFG.new $CFG && chmod 644 $CFG
	log "sshd: root login off, 3 tries max, password login allowed: $([ $keys = yes -o $MODE = live ] && print no || print yes)"
fi

# --- Services ---------------------------------------------------------
rcctl disable sndiod >/dev/null 2>&1 && log "sndiod (sound) disabled"
if [ $MODE = live ]; then
	rcctl disable sshd >/dev/null 2>&1 && log "sshd disabled on the live system"
	# The live image has no root password at all yet: lock it.
	# Admin work is done with doas from the live user.
	usermod -p '*' root && log "root password locked (use doas)"
fi

# --- Users: dotfiles + private home directories -----------------------
awk -F: '$3 >= 1000 && $3 < 32767 { print $3, $4, $6 }' /etc/passwd |
while read -r uid gid home; do
	[ -d "$home" ] || continue
	for f in /etc/skel/.profile /etc/skel/.kshrc /etc/skel/.tmux.conf /etc/skel/.vimrc; do
		[ -f "$f" ] || continue
		cp "$f" "$home/" && chown $uid:$gid "$home/${f##*/}"
	done
	chmod 700 "$home"
	log "set up $home"
done

# --- Permissions ------------------------------------------------------
chmod 600 /etc/pf.conf
chmod 644 /etc/doas.conf /etc/sysctl.conf /etc/daily.local /etc/weekly.local
chmod 755 /usr/local/bin/hwcheck /usr/local/bin/distro-update /etc/distro/*.sh

# --- Login message ----------------------------------------------------
if ! grep -q "^$DISTRO_NAME " /etc/motd 2>/dev/null; then
	cat >>/etc/motd <<EOF

$DISTRO_NAME $DISTRO_VERSION ($MODE edition) - a command-line system built on OpenBSD.
  doas <command>    run a command as root
  distro-update     install all updates (patches, packages, firmware)
  hwcheck           check this machine's hardware
  man afterboot     first steps after installing

EOF
fi

log "done"
