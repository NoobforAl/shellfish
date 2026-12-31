#!/bin/ksh
#
# build-installer.sh - build the "easy install" USB image.
#
# Run on OpenBSD, as root:   doas ksh installer/build-installer.sh
# Result:                    out/<name>-<version>-install-<arch>.img
#
# Steps:
#   1. download the official installXX.img and verify its signature
#   2. build siteXX.tgz (our configs + install.site) and add it to the image
#   3. put the easy-install menu + hardware check into the boot ramdisk

. "$(dirname "$0")/../common/lib.sh"
preflight

W=$BUILD/installer
IMG_IN=install$SETVER.img
OUTIMG=$OUT/$LNAME-$DISTRO_VERSION-install-$ARCH.img
VND= RDV=

function cleanup {
	set +e
	umount "$W/ramdisk/mnt" 2>/dev/null
	umount "$W/img" 2>/dev/null
	[ -n "$RDV" ] && vnconfig -u "$RDV" 2>/dev/null
	[ -n "$VND" ] && vnconfig -u "$VND" 2>/dev/null
}
trap cleanup EXIT
trap 'exit 1' INT TERM

rm -rf "$W"
mkdir -p "$W/img" "$OUT"

msg "Downloading and verifying $IMG_IN"
fetch "$IMG_IN"

msg "Building site$SETVER.tgz"
stage_overlay "$W/site" install
(cd "$W/site" && tar -czf "$W/site$SETVER.tgz" .)

msg "Copying image to $OUTIMG"
cp "$DL/$IMG_IN" "$OUTIMG"
VND=$(vnconfig "$OUTIMG")
mount "/dev/${VND}a" "$W/img"
SETS=$W/img/$OBSD_VERSION/$ARCH
[ -f "$SETS/base$SETVER.tgz" ] || die "base$SETVER.tgz not in the image - layout changed?"

msg "Adding the site set"
cp "$W/site$SETVER.tgz" "$SETS/"
[ -f "$SETS/index.txt" ] && (cd "$SETS" && ls -ln >index.txt)

# The kernel the boot loader starts (from /etc/boot.conf, else /bsd).
K=$(boot_kernel "$W/img")
[ -f "$K" ] || die "boot kernel $K not found in the image"

msg "Patching the boot ramdisk (${K#$W/img})"
patch_ramdisk "$K" "$W"

sync
umount "$W/img"
vnconfig -u "$VND"; VND=

(cd "$OUT" && sha256 "${OUTIMG##*/}" >"${OUTIMG##*/}.sha256")
msg "Done: $OUTIMG"
msg "Write it to a USB stick, e.g.:  dd if=$OUTIMG of=/dev/rsd1c bs=1m"
