TREV dashboard boot partition

To configure the Pi, put any of these files here, then boot it. The Pi copies
them to its data partition and deletes them from here. Adding a file again
replaces the earlier copy.

  wpa_supplicant.conf   Wi-Fi networks. Start from wpa_supplicant.conf.example.
  authorized_keys       SSH public keys that can log in as root, one per line.
  tailscale-authkey     A Tailscale auth key (tskey-auth-...) to join a tailnet.

Wi-Fi stays off until wpa_supplicant.conf is set up.
For UMD eduroam run .\os\setup-eduroam.ps1 from the Windows checkout.
Keep this card private. The Wi-Fi hash is a reusable credential.
On first boot wait 90 seconds before powering down to read status.txt.
Create an empty diagnose.once file here to request another snapshot.
Log in with: ssh root@<address>
