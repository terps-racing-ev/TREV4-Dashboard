#!/usr/bin/env bash
# Build the TREV dashboard SD card image with Buildroot.
#
#   os/build.sh                          build everything
#   os/build.sh trev-dash-rebuild all    rebuild after changing the dashboard
#   os/build.sh trev_dash_defconfig      reload os/configs/trev_dash_defconfig
#   os/build.sh <target>                 any other Buildroot target
#
# The build tree goes in $TREV_OS_WORK (default ~/.cache/trev-os). It must be
# on a Linux filesystem. Under WSL, /mnt/c is slow and case-insensitive.
set -euo pipefail

BR_VERSION=2026.11
BR_SHA256=55ca95e9c864403ebd87e346110a68d8c079644e9922cd886872674e4797d616

OS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
WORK_DIR=${TREV_OS_WORK:-$HOME/.cache/trev-os}
BR_DIR=$WORK_DIR/buildroot-$BR_VERSION
OUT_DIR=$WORK_DIR/output
export BR2_DL_DIR=${BR2_DL_DIR:-$WORK_DIR/dl}

# Buildroot rejects a PATH with spaces. WSL adds Windows directories that have them.
PATH=$(printf '%s' "$PATH" | tr ':' '\n' | grep -v -e ' ' -e '^/mnt/' -e '^\.\?$' | paste -sd: -)
export PATH

mkdir -p "$WORK_DIR"
if [ ! -d "$BR_DIR" ]; then
	tarball=$WORK_DIR/buildroot-$BR_VERSION.tar.xz
	if [ ! -f "$tarball" ]; then
		wget -O "$tarball.part" "https://buildroot.org/downloads/buildroot-$BR_VERSION.tar.xz"
		mv "$tarball.part" "$tarball"
	fi
	echo "$BR_SHA256  $tarball" | sha256sum -c -
	tar -C "$WORK_DIR" -xf "$tarball"
fi

if [ ! -f "$OUT_DIR/.config" ]; then
	make -C "$BR_DIR" O="$OUT_DIR" BR2_EXTERNAL="$OS_DIR" trev_dash_defconfig
fi
make -C "$BR_DIR" O="$OUT_DIR" "$@"

# Copy the image next to this script, where Windows can reach it.
if [ $# -eq 0 ] || [[ " $* " == *" all "* ]]; then
	mkdir -p "$OS_DIR/images"
	cp "$OUT_DIR/images/sdcard.img" "$OS_DIR/images/trev-dash-sdcard.img"
	echo "Image: $OS_DIR/images/trev-dash-sdcard.img"
fi
