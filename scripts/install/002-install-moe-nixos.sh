#!/usr/bin/env bash
# Run from the NixOS installer ISO, inside the cloned repo. Wipes the disk in hosts/moe/disko.nix.
set -euo pipefail
cd "$(dirname "$0")/../.."

default=$(grep -oP 'device \? "\K[^"]+' hosts/moe/disko.nix)
lsblk -o NAME,SIZE,MODEL
echo
read -rp "Disk to install to [$default]: " disk
disk=${disk:-$default}
[ -b "$disk" ] || { echo "$disk is not a block device."; exit 1; }
read -rp "This will WIPE $disk. Type the device path again to confirm: " confirm
[ "$confirm" = "$disk" ] || { echo "Aborted."; exit 1; }

sudo nix --experimental-features "nix-command flakes" run github:nix-community/disko/latest -- \
  --mode destroy,format,mount --arg device "\"$disk\"" hosts/moe/disko.nix

sudo nixos-generate-config --no-filesystems --root /mnt --show-hardware-config \
  | sudo tee hosts/moe/hardware-configuration.nix > /dev/null
git add hosts/moe/hardware-configuration.nix

sudo mkdir -p /mnt/etc/nixos
sudo cp -a . /mnt/etc/nixos
sudo chown -R root:root /mnt/etc/nixos

read -rp "Path to the age private key (key.txt) for sops secrets: " agekey
agekey="${agekey/#\~/$HOME}"
[ -f "$agekey" ] || { echo "$agekey not found."; exit 1; }
sudo install -D -m 600 "$agekey" /mnt/var/lib/sops-nix/key.txt

sudo nixos-install --root /mnt --flake /mnt/etc/nixos#moe-install --no-root-passwd \
  --option extra-substituters https://install.determinate.systems \
  --option extra-trusted-public-keys cache.flakehub.com-3:hJuILl5sVK4iKm86JzgdXW12Y2Hwd5G07qKtHTOcDCM=

# First normal user (elliot) so the repo is editable without sudo
sudo chown -R 1000:100 /mnt/etc/nixos

echo "Done. Reboot, then run /etc/nixos/scripts/install/003-enroll-secure-boot.sh from the installed system."
