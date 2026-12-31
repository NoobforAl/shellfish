# config.sh - the one place to customise the distro.
# Sourced by the build scripts (ksh syntax).

DISTRO_NAME="Shellfish"          # rename freely - but don't call it "OpenBSD"
DISTRO_VERSION="1.0"

OBSD_VERSION="8.0"               # OpenBSD release to build on
ARCH="amd64"                     # only amd64 is supported for now
MIRROR="https://cdn.openbsd.org/pub/OpenBSD"

DEFAULT_HOSTNAME="shellfish"     # suggested by the easy installer
DEFAULT_TZ="UTC"                 # suggested by the easy installer

# Live USB
LIVE_USER="live"                 # login name on the live USB (member of wheel -> doas)
LIVE_HOSTNAME="shellfish-live"
LIVE_IMG_MB=3700                 # image size; fits on any "4 GB" stick or bigger
