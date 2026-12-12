#!/bin/sh
# Runs after the packages and the overlay are installed in TARGET_DIR.
set -eu

# Mount points on the read-only root filesystem
mkdir -p "${TARGET_DIR}/boot" "${TARGET_DIR}/data"

# root's home is on the data partition, so SSH keys and copied files persist.
sed -i 's|^\(root:[^:]*:0:0:[^:]*\):/root:|\1:/data/root:|' "${TARGET_DIR}/etc/passwd"

# The Pi has no RTC. Until NTP sets the clock, start from the build time.
date -u +%s > "${TARGET_DIR}/etc/build-time"

# A Windows checkout gives every overlay file the executable bit.
# Set the modes explicitly.
for f in etc/inittab etc/fstab etc/default/trev-dash etc/default/syslogd; do
	chmod 0644 "${TARGET_DIR}/${f}"
done
for f in etc/init.d/rcS etc/init.d/S00data etc/init.d/S40network \
	etc/init.d/S45ntpd etc/init.d/S50dropbear etc/init.d/S60tailscale \
	etc/init.d/S99diagnose usr/sbin/trev-dash-run; do
	chmod 0755 "${TARGET_DIR}/${f}"
done
