#!/usr/bin/env bash
# What is on this machine but not in the repo, and what is in the repo but not
# committed, pushed or running. Read-only.
set -euo pipefail

config="${XDG_CONFIG_HOME:-$HOME/.config}"
state="${XDG_STATE_HOME:-$HOME/.local/state}"
repo="$(cd "$(dirname "$0")/.." && pwd)"

# Evaluates the repo without building it: an edit that was never switched to
# gives a different system than the one running
echo "== Repo against the running system"
running=$(readlink -f /run/current-system)
errors=$(mktemp)
trap 'rm -f "$errors"' EXIT
if wanted=$(nix eval --raw "$repo#nixosConfigurations.$(hostname).config.system.build.toplevel.outPath" 2>"$errors"); then
  if [ "$wanted" = "$running" ]; then
    echo "in sync"
  else
    echo "NOT RUNNING: the repo has changes the system was not rebuilt with (scripts/rebuild.sh)"
  fi
else
  echo "DOES NOT EVALUATE:"
  tail -n 5 "$errors"
fi
# Only a commit can be rebuilt later, and only a pushed one after losing the disk
uncommitted=$(git -C "$repo" status --short)
if [ -n "$uncommitted" ]; then
  echo "NOT COMMITTED:"
  echo "$uncommitted"
fi
unpushed=$(git -C "$repo" rev-list --count '@{upstream}..HEAD' 2>/dev/null || echo 0)
[ "$unpushed" = 0 ] || echo "NOT PUSHED: $unpushed commit(s)"
locked=$(jq -r '.nodes[.nodes.root.inputs.nixpkgs].locked.lastModified' "$repo/flake.lock")
echo "nixpkgs is $(( ($(date +%s) - locked) / 86400 )) days old (scripts/update.sh)"
echo

# Left out: folders of app data, and files Noctalia's templates write from the
# palette in theme/
echo "== Files in $config that Home Manager does not own"
find "$config" -mindepth 1 -maxdepth 2 -type f \
  -not -path "$config/mozilla/*" \
  -not -path "$config/vesktop/*" \
  -not -path "$config/Mullvad VPN/*" \
  -not -path "$config/dconf/*" \
  -not -path "$config/pulse/*" \
  -not -name '*.lock' \
  -not -name '*.backup' \
  -not -name 'noctalia*.css' \
  -not -path "$config/gtk-[34].0/gtk.css" \
  -not -path "$config/umbriel/noctalia.toml" \
  -not -path "$config/luciole/colors.toml" \
  -not -path "$config/kdeglobals" \
  -printf '%TY-%Tm-%Td  %P\n' | sort -r

# A TOML file as one "section.key = value" per line
flatten() {
  awk '
    /^[[:space:]]*\[/ { gsub(/[][[:space:]]/, ""); section = $0 "."; next }
    NF && !/^[[:space:]]*#/ { print section $0 }
  ' "$1"
}

# Each is a file a Settings window writes, then the declared file it overrides.
# Window layout is left out.
while IFS='|' read -r saved declared; do
  [ -e "$saved" ] || continue
  echo
  echo "== Set in a Settings window and not in the repo: $saved"
  flatten "$saved" \
    | { if [ -e "$declared" ]; then grep -vxFf <(flatten "$declared"); else cat; fi; } \
    | grep -vE '^(config_version|schema_version|lockscreen_widgets\.|browser\.[a-z_]+_width)' \
    || echo "nothing"
done <<LIST
$state/noctalia/settings.toml|$config/noctalia/config.toml
$config/luciole/settings.toml|$config/luciole/config.toml
$config/grabit/config.toml|$config/grabit/config.d/90-local-only.toml
LIST

# Policies in home/elliot/firefox.nix install the declared ones
extensions="$config/mozilla/firefox/default/extensions.json"
if [ -e "$extensions" ]; then
  echo
  echo "== Firefox add-ons installed by hand"
  jq -r '.addons[] | select(.location == "app-profile") | "\(.id)\t\(.defaultLocale.name)"' "$extensions" \
    | while IFS=$'\t' read -r id name; do
        grep -qF "\"$id\"" "$repo/home/elliot/firefox.nix" || echo "$name  ($id)"
      done
fi

installed=$(nix profile list 2>/dev/null || true)
if [ -n "$installed" ]; then
  echo
  echo "== Packages installed with nix profile, not from the repo"
  echo "$installed"
fi

echo
echo "== Files that name a store path and will go stale"
grep -rIl --exclude-dir={mozilla,vesktop,"Mullvad VPN"} '/nix/store/' \
  "$config" "$state/noctalia/settings.toml" "$HOME/.local/share/applications" 2>/dev/null \
  | while read -r file; do [ -L "$file" ] || echo "$file"; done
