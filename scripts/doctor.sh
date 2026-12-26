#!/usr/bin/env bash
set -euo pipefail
root=$(cd -P -- "$(dirname -- "$0")/.." && pwd)
exec bash "$root/init.sh" --doctor "$@"
