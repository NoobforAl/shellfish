#!/bin/ksh
#
# build-iso.sh - build the installer as a single bootable ISO file.
#
# Run on OpenBSD, as root:   doas ksh installer/build-iso.sh
# Result:                    out/<name>-<version>-install-<arch>.iso
#
# Same installer as the USB image (easy-install menu, hardware check,
# siteXX.tgz), packed as a CD image: boots on BIOS and UEFI, in
# VirtualBox/VMware/QEMU directly, or written to a USB stick with Rufus.

. "$(dirname "$0")/../common/lib.sh"
preflight
command -v mkhybrid >/dev/null 2>&1 || die "missing tool: mkhybrid"

W=$BUILD/iso
ISO_IN=install$SETVER.iso
OUTISO=$OUT/$LNAME-$DISTRO_VERSION-install-$ARCH.iso
REL=$OBSD_VERSION/$ARCH
VND= RDV=

function cleanup {
	set +e
	umount "$W/ramdisk/mnt" 2>/dev/null
	umount "$W/orig" 2>/dev/null
	[ -n "$RDV" ] && vnconfig -u "$RDV" 2>/dev/null
	[ -n "$VND" ] && vnconfig -u "$VND" 2>/dev/null
}
trap cleanup EXIT
trap 'exit 1' INT TERM

rm -rf "$W"
mkdir -p "$W/orig" "$W/cd" "$OUT"

msg "Downloading and verifying $ISO_IN"
fetch "$ISO_IN"

msg "Copying the official CD contents"
VND=$(vnconfig "$DL/$ISO_IN")
mount -t cd9660 -r "/dev/${VND}c" "$W/orig"
(cd "$W/orig" && tar -cf - .) | (cd "$W/cd" && tar -xpf -)
umount "$W/orig"
vnconfig -u "$VND"; VND=
find "$W/cd" -name TRANS.TBL -exec rm -f {} +      # mkhybrid regenerates these
for f in cdbr cdboot base$SETVER.tgz; do
	[ -f "$W/cd/$REL/$f" ] || die "$REL/$f not on the CD - layout changed?"
done
chmod -R u+w "$W/cd"

msg "Adding the site set"
stage_overlay "$W/site" install
(cd "$W/site" && tar -czf "$W/cd/$REL/site$SETVER.tgz" .)
[ -f "$W/cd/$REL/index.txt" ] && (cd "$W/cd/$REL" && ls -ln >index.txt)

K=$(boot_kernel "$W/cd")
[ -f "$K" ] || die "boot kernel $K not found on the CD"
msg "Patching the boot ramdisk (${K#$W/cd})"
patch_ramdisk "$K" "$W"

msg "Writing $OUTISO"
_efi=
[ -f "$W/cd/$REL/eficdboot" ] && _efi="-e $REL/eficdboot"
rm -f "$OUTISO"
mkhybrid -a -R -T -L -l -d -D -N -o "$OUTISO" \
    -A "$DISTRO_NAME $DISTRO_VERSION $ARCH Install CD" \
    -P "$DISTRO_NAME, based on OpenBSD $OBSD_VERSION" \
    -p "$DISTRO_NAME" \
    -V "$DISTRO_NAME $DISTRO_VERSION $ARCH" \
    -b $REL/cdbr -c $REL/boot.catalog $_efi \
    "$W/cd" 2>&1 | grep -v -e '^Using ' -e 'estimate finish' || true
[ -s "$OUTISO" ] || die "mkhybrid failed"

(cd "$OUT" && sha256 "${OUTISO##*/}" >"${OUTISO##*/}.sha256")
msg "Done: $OUTISO ($(du -h "$OUTISO" | cut -f1))"
