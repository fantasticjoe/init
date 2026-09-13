#!/usr/bin/env bash
set -euo pipefail

readonly BOOTSTRAP_REPO="https://github.com/fantasticjoe/init.git"

if command -v mise >/dev/null 2>&1; then
  mise_bin="$(command -v mise)"
elif [[ -x "$HOME/.local/bin/mise" ]]; then
  mise_bin="$HOME/.local/bin/mise"
else
  command -v curl >/dev/null 2>&1 || {
    echo "init: curl is required to install mise" >&2
    exit 1
  }
  curl -fsSL https://mise.run | sh
  mise_bin="$HOME/.local/bin/mise"
fi

exec "$mise_bin" bootstrap --from "$BOOTSTRAP_REPO" "$@"
