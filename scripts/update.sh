#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
nh os switch . --update "$@"
