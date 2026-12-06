#!/usr/bin/env bash
# Updates every flake input, rebuilds, and commits the new flake.lock once the
# system runs it. Every commit of the lock is then a system that ran, and
# `git revert` of one goes back to the versions before it.
set -euo pipefail
cd "$(dirname "$0")/.."

if ! git diff --quiet HEAD -- flake.lock; then
  echo "flake.lock has uncommitted changes: commit or restore it first." >&2
  exit 1
fi

nix flake update
if git diff --quiet -- flake.lock; then
  echo "Every input is already the newest."
  exit 0
fi

# nh can end without switching (a failed build, "no" at its prompt), so ask
# the system itself
nh os switch . "$@" || true
wanted=$(nix eval --raw ".#nixosConfigurations.$(hostname).config.system.build.toplevel.outPath")
if [ "$wanted" != "$(readlink -f /run/current-system)" ]; then
  git restore flake.lock
  echo "Not switched: flake.lock is back to the committed one." >&2
  exit 1
fi
git commit --quiet flake.lock -m "Update flake inputs"
echo "Committed the new flake.lock."
