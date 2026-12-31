#!/bin/ksh
#
# build-live.sh - build the live USB image.
#
# Run on OpenBSD, as root:   doas ksh live/build-live.sh
# Result:                    out/<name>-<version>-live-<arch>.img
#
# The "live" USB is a complete, preconfigured OpenBSD system installed on
# the stick itself: it boots on (almost) any amd64 PC, BIOS or UEFI, and
# keeps your files and changes between boots.
#
# The build host must run the same OpenBSD release as OBSD_VERSION,
# because packages are installed with the host's pkg_add.
#
# Set LIVE_PASSWORD in the environment to skip the password prompt.

. "$(dirname "$0")/../common/lib.sh"
preflight
[ "$(uname -r)" = "$OBSD_VERSION" ] ||
	die "host runs OpenBSD $(uname -r) but config.sh says $OBSD_VERSION - they must match"

W=$BUILD/live
MNT=$W/mnt
OUTIMG=$OUT/$LNAME-$DISTRO_VERSION-live-$ARCH.img
SETS="bsd bsd.mp bsd.rd base$SETVER.tgz comp$SETVER.tgz man$SETVER.tgz xbase$SETVER.tgz xshare$SETVER.tgz"
VND=

function cleanup {
	set +e
	umount "$MNT" 2>/dev/null
	[ -n "$VND" ] && vnconfig -u "$VND" 2>/dev/null
	rm -f "$MNT/etc/resolv.conf" 2>/dev/null
}
trap cleanup EXIT
trap 'stty echo 2>/dev/null; exit 1' INT TERM

# --- password for the live user ---------------------------------------
if [ -z "${LIVE_PASSWORD:-}" ]; then
	while :; do
		stty -echo
		read -r LIVE_PASSWORD?"Password for live user '$LIVE_USER': "; print
		read -r _p2?"Repeat: "; print
		stty echo
		[ ${#LIVE_PASSWORD} -ge 8 ] || { print "At least 8 characters."; continue; }
		[ "$LIVE_PASSWORD" = "$_p2" ] && break
		print "Passwords do not match."
	done
fi
HASH=$(print -r -- "$LIVE_PASSWORD" | encrypt)

rm -rf "$W"
mkdir -p "$MNT" "$OUT"

msg "Downloading and verifying the OpenBSD $OBSD_VERSION sets"
fetch $SETS

# --- disk image -------------------------------------------------------
msg "Creating a $LIVE_IMG_MB MB disk image"
rm -f "$OUTIMG"
dd if=/dev/zero of="$OUTIMG" bs=1m count=0 seek=$LIVE_IMG_MB 2>/dev/null
VND=$(vnconfig "$OUTIMG")

# MBR with a 64 MB EFI system partition: boots on both BIOS and UEFI.
fdisk -iy -b 131072 "$VND" >/dev/null
print "/  1G-*  100%" >"$W/disklabel.tpl"
disklabel -w -A -T "$W/disklabel.tpl" "$VND"
newfs "/dev/r${VND}a" >/dev/null
newfs_msdos -F 16 "/dev/r${VND}i" >/dev/null
mount -o async "/dev/${VND}a" "$MNT"

# --- base system ------------------------------------------------------
msg "Extracting the sets"
for s in base comp man xbase xshare; do
	tar -C "$MNT" -xzphf "$DL/$s$SETVER.tgz"
done
tar -C "$MNT" -xzphf "$MNT/var/sysmerge/etc.tgz"
tar -C "$MNT" -xzphf "$MNT/var/sysmerge/xetc.tgz"
install -m 700 "$DL/bsd.mp" "$MNT/bsd"        # multi-processor kernel
install -m 700 "$DL/bsd"    "$MNT/bsd.sp"
install -m 700 "$DL/bsd.rd" "$MNT/bsd.rd"
# Like the stock installer: without this checksum the kernel is never
# relinked, and kernel patches from syspatch do not take effect.
(umask 077; print "SHA256 (/bsd) = $(sha256 -q "$MNT/bsd")" >"$MNT/var/db/kernel.SHA256")

msg "Configuring the system"
(cd "$MNT/dev" && sh ./MAKEDEV all)

DUID=$(disklabel "$VND" | sed -n 's/^duid: //p')
cat >"$MNT/etc/fstab" <<EOF
$DUID.a / ffs rw,noatime 1 1
swap /tmp mfs rw,nodev,nosuid,-s=128m 0 0
EOF
print "$LIVE_HOSTNAME" >"$MNT/etc/myname"
print "127.0.0.1 $LIVE_HOSTNAME" >>"$MNT/etc/hosts"
print "$MIRROR" >"$MNT/etc/installurl"
ln -sf /usr/share/zoneinfo/UTC "$MNT/etc/localtime"
dd if=/dev/urandom of="$MNT/etc/random.seed" bs=512 count=1 2>/dev/null
dd if=/dev/urandom of="$MNT/var/db/host.random" bs=65536 count=1 2>/dev/null
# Every copy of the image carries the same seeds, so they are not secret. The
# sticky bit marks them as already used: the boot loader then does not count
# them as good randomness, and the first boot replaces them with fresh ones.
chmod 1600 "$MNT/etc/random.seed" "$MNT/var/db/host.random"

msg "Adding the $DISTRO_NAME configuration"
stage_overlay "$W/overlay" live
(cd "$W/overlay" && tar -cf - .) | tar -C "$MNT" -xpf -

msg "Creating user '$LIVE_USER'"
chroot "$MNT" /usr/sbin/useradd -m -G wheel -L staff -s /bin/ksh \
    -c "Live User" -p "$HASH" "$LIVE_USER"

msg "Applying security defaults"
chroot "$MNT" /bin/ksh /etc/distro/harden.sh live

msg "Installing packages"
cp /etc/resolv.conf "$MNT/etc/resolv.conf"
chroot "$MNT" /bin/ksh /etc/distro/install-packages.sh ||
	print "(some packages failed - see above; the image is still usable)"
rm -f "$MNT/etc/resolv.conf"

msg "Installing the boot loader"
installboot -r "$MNT" "$VND"

sync
umount "$MNT"
vnconfig -u "$VND"; VND=

(cd "$OUT" && sha256 "${OUTIMG##*/}" >"${OUTIMG##*/}.sha256")
msg "Done: $OUTIMG"
msg "Write it to a USB stick, e.g.:  dd if=$OUTIMG of=/dev/rsd1c bs=1m"
