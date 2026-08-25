#!/usr/bin/env bash
# Run once after first boot to switch from moe-install to the signed moe target.
set -euo pipefail
cd "$(dirname "$0")/../.."

[ -d /var/lib/sbctl ] || sudo sbctl create-keys
nh os switch .
sudo sbctl verify

cat <<'EOF'

Next:
  1. Reboot into firmware, clear vendor keys (Setup Mode), boot back.
  2. sudo sbctl enroll-keys --microsoft
  3. Re-enable Secure Boot in firmware, verify with: bootctl status
EOF
