#!/bin/bash
# Builds sdcard.img: boot (FAT), rootfs (ext4, read-only) and data (ext4).
set -euo pipefail

BOARD_DIR="$(cd "$(dirname "$0")" && pwd)"
EXTERNAL_DIR="$(cd "${BOARD_DIR}/../.." && pwd)"
GENIMAGE_CFG="${BINARIES_DIR}/genimage.cfg"
GENIMAGE_TMP="${BUILD_DIR}/genimage.tmp"

FILES=()
# Buildroot caches the firmware package even when board settings change.
cp "${BOARD_DIR}"/{config,cmdline}.txt "${BINARIES_DIR}/rpi-firmware/"
touch "${BINARIES_DIR}/diagnose.once"
FILES+=( diagnose.once )
for i in "${BINARIES_DIR}"/*.dtb "${BINARIES_DIR}"/rpi-firmware/*; do
	[ -e "${i}" ] || continue
	FILES+=( "${i#"${BINARIES_DIR}"/}" )
done
FILES+=( "$(sed -n 's/^kernel=//p' "${BINARIES_DIR}/rpi-firmware/config.txt")" )

# Instructions and examples for the files the user can add to the boot partition
for f in README.txt wpa_supplicant.conf.example; do
	cp "${BOARD_DIR}/boot/${f}" "${BINARIES_DIR}/${f}"
	FILES+=( "${f}" )
done

# Settings kept out of Git in os/local/. The Pi imports them on first boot.
for f in wpa_supplicant.conf authorized_keys tailscale-authkey; do
	rm -f "${BINARIES_DIR}/${f}"
	if [ -f "${EXTERNAL_DIR}/local/${f}" ]; then
		cp "${EXTERNAL_DIR}/local/${f}" "${BINARIES_DIR}/${f}"
		FILES+=( "${f}" )
		echo "Adding local/${f} to the boot partition"
	fi
done

BOOT_FILES=$(printf '\\t\\t\\t"%s",\\n' "${FILES[@]}")
sed "s|#BOOT_FILES#|${BOOT_FILES}|" "${BOARD_DIR}/genimage.cfg.in" > "${GENIMAGE_CFG}"

# genimage copies rootpath, and the data partition starts empty, so pass an
# empty directory. rootfs.ext4 is already built.
trap 'rm -rf "${ROOTPATH_TMP}"' EXIT
ROOTPATH_TMP="$(mktemp -d)"
rm -rf "${GENIMAGE_TMP}"

genimage \
	--rootpath "${ROOTPATH_TMP}" \
	--tmppath "${GENIMAGE_TMP}" \
	--inputpath "${BINARIES_DIR}" \
	--outputpath "${BINARIES_DIR}" \
	--config "${GENIMAGE_CFG}"
