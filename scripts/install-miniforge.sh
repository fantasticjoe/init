#!/usr/bin/env bash
# Compatibility entry point for the mise bootstrap task.
set -euo pipefail
root=$(cd -P -- "$(dirname -- "$0")/.." && pwd)
exec bash "$root/init.sh" --only conda --yes "$@"
