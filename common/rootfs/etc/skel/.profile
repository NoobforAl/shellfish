# ~/.profile - login shell settings

PATH=$HOME/bin:/bin:/sbin:/usr/bin:/usr/sbin:/usr/X11R6/bin:/usr/local/bin:/usr/local/sbin
export PATH HOME TERM

export ENV=$HOME/.kshrc          # interactive settings for ksh
export PAGER=less LESS=-R

if command -v nvim >/dev/null 2>&1; then
	EDITOR=nvim
elif command -v vim >/dev/null 2>&1; then
	EDITOR=vim
else
	EDITOR=vi
fi
VISUAL=$EDITOR
export EDITOR VISUAL

# Live USB: show hardware-check warnings from this boot.
if [ -s /var/run/hwcheck.warn ]; then
	cat /var/run/hwcheck.warn
	echo
fi

# Security patches installed since this boot (see /etc/rc.local).
if [ -s /var/run/distro-patch.note ]; then
	cat /var/run/distro-patch.note
	echo
fi
