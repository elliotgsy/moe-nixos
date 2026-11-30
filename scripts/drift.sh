#!/usr/bin/env bash
# What is on this machine but not in the repo: files apps wrote into
# ~/.config, and settings saved from a Settings window that sit on top of
# the declared ones. Read-only, changes nothing.
set -euo pipefail

config="${XDG_CONFIG_HOME:-$HOME/.config}"
state="${XDG_STATE_HOME:-$HOME/.local/state}"

echo "== Files in $config that Home Manager does not own"
# Two levels deep is enough to name the app; browser and Electron profiles
# are thousands of files of app data, not settings
find "$config" -mindepth 1 -maxdepth 2 -type f \
  -not -path "$config/mozilla/*" \
  -not -path "$config/vesktop/*" \
  -not -path "$config/Mullvad VPN/*" \
  -not -path "$config/dconf/*" \
  -not -path "$config/pulse/*" \
  -printf '%TY-%Tm-%Td  %P\n' | sort -r

for file in "$state/noctalia/settings.toml" "$config/luciole/settings.toml" "$config/grabit/config.toml"; do
  [ -e "$file" ] || continue
  echo
  echo "== Saved from a Settings window: $file"
  # Section headers and keys, without the lock screen layout Noctalia
  # writes out in full
  awk '
    /^[[:space:]]*\[/ { skip = ($0 ~ /lockscreen_widgets/) }
    !skip && NF
  ' "$file"
done

echo
echo "== Files that name a store path and will go stale"
grep -rIl --exclude-dir={mozilla,vesktop,"Mullvad VPN"} '/nix/store/' \
  "$config" "$state/noctalia/settings.toml" "$HOME/.local/share/applications" 2>/dev/null \
  | while read -r file; do [ -L "$file" ] || echo "$file"; done
