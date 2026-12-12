# TREV dashboard OS

A Buildroot system for the dashboard's Raspberry Pi Zero 2 W. It boots
through the firmware splash and Linux messages into the dashboard, and keeps the
root filesystem read-only so a power cut can't corrupt it.

## What's in it

- **Kernel:** the Raspberry Pi fork of Linux, with HDMI (vc4) and the gs_usb
  CAN adapters built in, so the dashboard starts without loading modules or
  running udev. The CPU runs at full speed (`performance` governor), and Wi-Fi
  power saving is off to keep WebSocket latency low. Bluetooth, cameras and
  sound cards are left out.
- **Init:** BusyBox init. It mounts the filesystems and starts the dashboard
  first. Wi-Fi, NTP, SSH and Tailscale start alongside it, at a lower priority.
  If the dashboard exits, init starts it again after a second.
- **Dashboard:** built from this checkout with the release profile
  (fat LTO, one codegen unit) and tuned for the Cortex-A53. Installed as
  `/usr/bin/trev-dash`, with `config/` in `/usr/share/trev-dash/config`.
- **Networking:** wpa_supplicant (WPA2 personal and eduroam), DHCP, NTP,
  Dropbear SSH (key logins only), and Tailscale.
- **Tools:** `candump`, `cansend` and the rest of can-utils, `ip`, `wpa_cli`.

The SD card has three partitions:

| Partition | Filesystem | Mounted at | Contents |
|-----------|------------|------------|----------|
| 1 `TREVBOOT` | FAT, 64 MB | `/boot`, briefly for setup and diagnostics | Firmware, kernel, `config.txt`, `cmdline.txt` |
| 2 `rootfs` | ext4, 256 MB | `/`, read-only | The system |
| 3 `data` | ext4, 128 MB | `/data` | Settings, SSH and Tailscale state, root's home, dashboard overrides |

`/tmp` and `/run` are in RAM. So is the system log.

## Build

Build on Linux, or in WSL on Windows. Install Buildroot's
[host requirements](https://buildroot.org/downloads/manual/manual.html#requirement),
for example on Ubuntu:

```sh
sudo apt-get install build-essential rsync bc cpio unzip file wget python3 perl patch git libncurses-dev
```

Then, from the repository root:

```sh
os/build.sh
```

The script downloads Buildroot 2026.11 and builds in `~/.cache/trev-os` (set
`TREV_OS_WORK` to change it). That directory must be on a Linux filesystem, not
`/mnt/c`. The first build takes about an hour and needs about 15 GB. The image
is copied to `os/images/trev-dash-sdcard.img`.

After changing the dashboard's code, rebuild only the dashboard and the image:

```sh
os/build.sh trev-dash-rebuild all
```

After editing `os/configs/trev_dash_defconfig`, reload it with
`os/build.sh trev_dash_defconfig`, then run `os/build.sh`. Kernel or BusyBox
fragment changes need `os/build.sh linux-reconfigure all` or
`os/build.sh busybox-reconfigure all`.

## Flash and set up

Write `os/images/trev-dash-sdcard.img` to the SD card with Raspberry Pi Imager
("Use custom") or balenaEtcher. Leave the card connected to Windows.

### UMD eduroam

From PowerShell in the repository root run `.\os\setup-eduroam.ps1` after
flashing. It finds the TREVBOOT drive and prompts locally for your Directory ID
and passphrase. It uses OpenSSL 3 in WSL Ubuntu to write an MSCHAPv2 password
hash directly to the SD card. Keep the card private. This hash is reusable
and the data partition is unencrypted. Run the script again after a password
change with the card back in Windows.

The [UMD profile](https://ask.eng.umd.edu/105787) uses PEAP with MSCHAPv2,
`DirectoryID@umd.edu`, the system CA bundle and a certificate name check for
`wireless.umd.edu`. Keep both certificate checks enabled.

On the Zero 2 W, `brcmfmac.feature_disable=0x2000` in `cmdline.txt` lets
wpa_supplicant handle the four-way handshake. With firmware offload enabled,
PEAP repeatedly succeeded but the Pi failed to obtain a DHCP lease. Check
the FWSUP bit in the brcmfmac driver's `feature.h` when changing kernels.

### Manual setup

Before booting, you can also add these files to `TREVBOOT`:

- `wpa_supplicant.conf`: Wi-Fi networks. Copy `wpa_supplicant.conf.example`
  and fill it in. Wi-Fi stays off without it.
- `authorized_keys`: SSH public keys that can log in as root.
- `tailscale-authkey`: a Tailscale [auth key](https://login.tailscale.com/admin/settings/keys),
  to join the tailnet as `dashpi`.

On boot, the Pi moves these files to the data partition, so passwords and keys
don't stay on the FAT partition. To change a setting later, add the file again.

To bake these into an image instead, put them in `os/local/` before building.
Git ignores that directory.

### Check first boot

Connect mini-HDMI and turn on the monitor before powering up the Pi. The
dashboard requests 800×600 when available and otherwise lets Slint choose.
The first boot writes `TREVBOOT/status.txt` about 60 seconds after late init
starts. Allow 90 seconds before powering down and reading the card on Windows.
Create an empty `diagnose.once` on TREVBOOT to repeat the check.

- If the marker remains and there is no report, check the serial console
  for boot or SD mount errors.
- If HDMI is disconnected in the report, check the cable, adapter and monitor input.
- `wpa_state=COMPLETED` indicates authentication succeeded. Look for an IPv4
  address to confirm DHCP. For failed authentication, check the date and
  `logread | grep wpa_supplicant` on serial. Avoid posting credentials.
- Look for a Wi-Fi default route and DNS, then a Tailscale address. A pending
  key means the startup script has yet to confirm a successful login.

## Use

Log in with `ssh root@<address>`, or on the serial console (GPIO 14/15,
115200 baud, no password).

| Task | Command |
|------|---------|
| Dashboard log | `logread -f` or `logread \| grep trev-dash` |
| Restart the dashboard | `killall trev-dash` (init starts it again) |
| Wi-Fi status | `wpa_cli -i wlan0 status` |
| Watch a CAN bus | `candump can0` |
| Change the root filesystem | `mount -o remount,rw /`, then `mount -o remount,ro /` |

### Override the dashboard without reflashing

Files in `/data/dash` take the place of the built-in ones:

| File | Replaces |
|------|----------|
| `/data/dash/trev-dash` | `/usr/bin/trev-dash` |
| `/data/dash/config/config.json` | `/usr/share/trev-dash/config/config.json`. DBC paths are relative to it, so copy the whole `config/` directory. |
| `/data/dash/env` | Adds to or overrides `/etc/default/trev-dash` (`SLINT_DRM_MODE`, `TREV_CAN_WS_PORT`, ...) |

For example, to run a binary from the [WSL cross-build](../README.md#cross-build-in-wsl):

```sh
scp target/aarch64-unknown-linux-gnu/release/dash root@<address>:/data/dash/trev-dash
scp -r config root@<address>:/data/dash/
ssh root@<address> killall trev-dash
```

Delete the files to go back to the built-in ones.

## Layout

This directory is a Buildroot
[external tree](https://buildroot.org/downloads/manual/manual.html#outside-br-custom).

```
os/
├── build.sh                    Download Buildroot and build
├── configs/trev_dash_defconfig Buildroot configuration
├── package/trev-dash/          Builds the dashboard from this checkout
└── board/trev-dash/
    ├── config.txt, cmdline.txt Firmware and kernel settings
    ├── linux.fragment          Kernel changes on top of bcm2711_defconfig
    ├── busybox.fragment        BusyBox additions (ntpd, logread)
    ├── genimage.cfg.in         SD card partitions
    ├── post-build.sh, post-image.sh
    ├── boot/                   Files added to the boot partition
    └── rootfs-overlay/         inittab, init scripts, trev-dash-run
```
