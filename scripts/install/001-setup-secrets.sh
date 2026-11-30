#!/usr/bin/env bash
# One-time: generates the age key, fills .sops.yaml, encrypts your password hash.
set -euo pipefail
script=$(readlink -f "$0")
cd "$(dirname "$script")/../.."

if ! command -v age-keygen > /dev/null || ! command -v sops > /dev/null || ! command -v mkpasswd > /dev/null; then
  exec nix --experimental-features "nix-command flakes" shell \
    nixpkgs#age nixpkgs#sops nixpkgs#mkpasswd -c "$script" "$@"
fi

read -rp "Age key file [$HOME/key.txt]: " keyfile
keyfile=${keyfile:-$HOME/key.txt}

if [ -f "$keyfile" ]; then
  echo "Using existing key: $keyfile"
else
  age-keygen -o "$keyfile"
fi
pubkey=$(age-keygen -y "$keyfile")

sed -i "s|- &moe .*|- \&moe $pubkey|" .sops.yaml
echo "Public key written to .sops.yaml: $pubkey"

if [ -f secrets/secrets.yaml ]; then
  read -rp "secrets/secrets.yaml exists, overwrite? [y/N]: " overwrite
  [ "$overwrite" = "y" ] || exit 0
fi

echo "Choose your login password."
read -rsp "Password: " pw1; echo
read -rsp "Confirm:  " pw2; echo
[ "$pw1" = "$pw2" ] || { echo "Passwords do not match."; exit 1; }
hash=$(printf '%s' "$pw1" | mkpasswd -m sha-512 --stdin)

mkdir -p secrets
umask 077
printf 'elliot-password: %s\n' "$hash" > secrets/secrets.yaml
sops --encrypt --in-place secrets/secrets.yaml

git add .sops.yaml secrets/secrets.yaml

cat <<EOF

Done:
  - .sops.yaml and secrets/secrets.yaml staged, commit them.
  - Back up $keyfile somewhere safe and offline, it is NOT in git.
  - The installer will ask for its path.
EOF
