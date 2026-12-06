#!/usr/bin/env bash
# What is on this machine but not in the repo. Read-only.
set -euo pipefail

config="${XDG_CONFIG_HOME:-$HOME/.config}"
state="${XDG_STATE_HOME:-$HOME/.local/state}"
repo="$(cd "$(dirname "$0")/.." && pwd)"

# Evaluates the repo without building it: an edit that was never switched to
# gives a different system than the one running
echo "== Repo against the running system"
running=$(readlink -f /run/current-system)
if wanted=$(nix eval --raw "$repo#nixosConfigurations.$(hostname).config.system.build.toplevel.outPath" 2>/dev/null); then
  if [ "$wanted" = "$running" ]; then
    echo "in sync"
  else
    echo "NOT RUNNING: the repo has changes the system was not rebuilt with (scripts/rebuild.sh)"
  fi
else
  echo "the repo does not evaluate"
fi
git -C "$repo" status --short
echo

echo "== Files in $config that Home Manager does not own"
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
