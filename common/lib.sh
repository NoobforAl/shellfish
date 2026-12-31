# lib.sh - shared helpers for the build scripts (sourced, not run).

set -eu

TOP=$(cd "$(dirname "$0")/.." && pwd)
. "$TOP/config.sh"

SETVER=$(print "$OBSD_VERSION" | tr -d .)      # 7.9 -> 79
SETURL=$MIRROR/$OBSD_VERSION/$ARCH
BUILD=$TOP/build
DL=$BUILD/dl
OUT=$TOP/out
typeset -l LNAME=$DISTRO_NAME

function die { print -u2 "ERROR: $*"; exit 1; }
function msg { print "==> $*"; }

function preflight {
	[ "$(uname -s)" = OpenBSD ] || die "run this on OpenBSD (a VM is fine)"
	[ "$(id -u)" -eq 0 ]        || die "run as root:  doas ksh $0"
	[ "$(uname -m)" = "$ARCH" ] || die "this host is $(uname -m), config says $ARCH"
	for _c in vnconfig rdsetroot signify installboot pfctl; do
		command -v $_c >/dev/null 2>&1 || die "missing tool: $_c"
	done
	# Files edited on Windows must not have CRLF line endings.
	_bad=$(grep -rl "$(printf '\r')" "$TOP/config.sh" "$TOP/packages.txt" \
	    "$TOP/common" "$TOP/installer" "$TOP/live" 2>/dev/null || true)
	if [ -n "$_bad" ]; then
		print -u2 "Windows line endings (CRLF) in:"
		print -u2 "$_bad"
		die "fix with:  find $TOP -type f ! -path '*/build/*' ! -path '*/out/*' -exec perl -pi -e 's/\\r\$//' {} +"
	fi
}

# fetch FILE... - download from the mirror into $DL and verify signatures.
function fetch {
	mkdir -p "$DL"
	(
		cd "$DL"
		ftp -o SHA256.sig "$SETURL/SHA256.sig"
		for _f; do
			[ -f "$_f" ] || ftp -o "$_f" "$SETURL/$_f"
		done
		signify -C -p "/etc/signify/openbsd-$SETVER-base.pub" -x SHA256.sig "$@"
	) || die "download or signature check failed"
}

function write_distro_conf {
	cat >"$1" <<EOF
DISTRO_NAME="$DISTRO_NAME"
DISTRO_VERSION="$DISTRO_VERSION"
OBSD_VERSION="$OBSD_VERSION"
DEFAULT_HOSTNAME="$DEFAULT_HOSTNAME"
DEFAULT_TZ="$DEFAULT_TZ"
EOF
}

# stage_overlay DIR install|live
# Builds the file tree that is laid over a fresh OpenBSD system.
function stage_overlay {
	typeset _d=$1 _mode=$2
	rm -rf "$_d"
	mkdir -p "$_d"
	cp -R "$TOP/common/rootfs/." "$_d/"
	[ "$_mode" = live ] && cp -R "$TOP/live/rootfs/." "$_d/"
	mkdir -p "$_d/etc/distro"
	cp "$TOP/common/scripts/"*.sh "$TOP/packages.txt" "$_d/etc/distro/"
	write_distro_conf "$_d/etc/distro/distro.conf"
	print "$DISTRO_NAME $DISTRO_VERSION ($_mode edition, OpenBSD $OBSD_VERSION/$ARCH)" \
	    >"$_d/etc/distro-release"
	[ "$_mode" = install ] && cp "$TOP/installer/install.site" "$_d/install.site"

	# Catch config mistakes now rather than on the user's machine.
	pfctl -nf "$_d/etc/pf.conf" || die "pf.conf has errors"
	doas -C "$_d/etc/doas.conf"  || die "doas.conf has errors"

	chown -R root:wheel "$_d"
	find "$_d" -type d -exec chmod 755 {} +
	find "$_d" -type f -exec chmod 644 {} +
	chmod 600 "$_d/etc/pf.conf"
	chmod 755 "$_d/usr/local/bin/"* "$_d/etc/distro/"*.sh
	[ -f "$_d/install.site" ] && chmod 755 "$_d/install.site"
	return 0
}

# patch_ramdisk KERNEL WORKDIR
# Adds the easy-install menu + hardware check to an install ramdisk kernel
# (bsd.rd) in place, and starts the menu from the ramdisk's /.profile.
# Uses the global RDV so the caller's cleanup can release the vnd device.
function patch_ramdisk {
	typeset _k=$1 _w=$2/ramdisk _gz _free _p _hook
	rm -rf "$_w"; mkdir -p "$_w/mnt"
	if [ "$(dd if="$_k" bs=2 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 1f8b ]; then
		_gz=1; gzip -dc "$_k" >"$_w/bsd.rd"
	else
		_gz=0; cp "$_k" "$_w/bsd.rd"
	fi
	rdsetroot -x "$_w/bsd.rd" "$_w/rd.fs" || die "could not extract the ramdisk"
	RDV=$(vnconfig "$_w/rd.fs")
	mount "/dev/${RDV}a" "$_w/mnt"

	_free=$(df -k "$_w/mnt" | awk 'NR == 2 { print $4 }')
	[ "$_free" -ge 64 ] || die "ramdisk has only ${_free} KB free - not enough"

	mkdir -p "$_w/mnt/distro"
	install -m 755 "$TOP/installer/ramdisk/easy-install"      "$_w/mnt/distro/"
	install -m 755 "$TOP/common/rootfs/usr/local/bin/hwcheck" "$_w/mnt/distro/"
	write_distro_conf "$_w/mnt/distro/distro.conf"

	# Start our menu right after .profile remounts the root read-write
	# (fallback: just before the stock menu loop).
	_p=$_w/mnt/.profile
	_hook='[ -x /distro/easy-install ] && /distro/easy-install'
	if grep -q '^[[:space:]]*mount -u ' "$_p"; then
		awk -v h="$_hook" '{ print } !d && /^[[:space:]]*mount -u / { print "\t" h; d = 1 }' "$_p" >"$_p.new"
	elif grep -q '^[[:space:]]*while :; do' "$_p"; then
		awk -v h="$_hook" '!d && /^[[:space:]]*while :; do/ { print "\t" h; d = 1 } { print }' "$_p" >"$_p.new"
	else
		die "could not find where to hook into the ramdisk's .profile"
	fi
	cat "$_p.new" >"$_p"
	rm -f "$_p.new"
	grep -q '/distro/easy-install' "$_p" || die ".profile patch failed"

	sync
	umount "$_w/mnt"
	vnconfig -u "$RDV"; RDV=
	rdsetroot "$_w/bsd.rd" "$_w/rd.fs"
	if [ $_gz = 1 ]; then
		gzip -9nc "$_w/bsd.rd" >"$_k"
	else
		cp "$_w/bsd.rd" "$_k"
	fi
}

# boot_kernel ROOT - path of the kernel the boot loader loads from ROOT.
function boot_kernel {
	typeset _img=
	[ -f "$1/etc/boot.conf" ] && _img=$(sed -n 's/^set image[[:space:]]*//p' "$1/etc/boot.conf")
	print "$1${_img:-/bsd}"
}
