#!/usr/bin/env bash
set -euo pipefail

readonly prefix="$HOME/miniforge3"
readonly conda_bin="$prefix/bin/conda"
readonly completion_package="conda-completion"

configure_conda() {
  local setting

  "$conda_bin" config --set auto_activate_base false
  setting="$("$conda_bin" config --show auto_activate_base)"

  case "$setting" in
    *"auto_activate_base: false"*|*"auto_activate_base: False"*|\
      *"auto_activate: false"*|*"auto_activate: False"*) ;;
    *)
      echo "miniforge: failed to verify auto_activate_base=false" >&2
      return 1
      ;;
  esac
}

configure_conda_completion() {
  local installed_packages

  installed_packages="$("$conda_bin" list --name base --json 2>/dev/null || true)"
  if ! grep -Eq '"name"[[:space:]]*:[[:space:]]*"conda-completion"' <<<"$installed_packages"; then
    echo "miniforge: installing $completion_package"
    "$conda_bin" install --name base --channel conda-forge --yes "$completion_package"
  fi

  echo "miniforge: installing Zsh completion"
  "$conda_bin" completion install zsh
}

if [[ -x "$conda_bin" ]]; then
  configure_conda
  configure_conda_completion
  echo "miniforge: existing installation is configured at $prefix"
  exit 0
fi

if [[ -e "$prefix" || -L "$prefix" ]]; then
  echo "miniforge: $prefix exists but $conda_bin is not executable" >&2
  echo "miniforge: move the existing path aside or repair it, then rerun bootstrap" >&2
  exit 1
fi

case "$(uname -s):$(uname -m)" in
  Linux:x86_64|Linux:amd64|Linux:x64)
    asset="Miniforge3-Linux-x86_64.sh"
    ;;
  Linux:aarch64|Linux:arm64)
    asset="Miniforge3-Linux-aarch64.sh"
    ;;
  Darwin:x86_64|Darwin:amd64|Darwin:x64)
    asset="Miniforge3-MacOSX-x86_64.sh"
    ;;
  Darwin:arm64|Darwin:aarch64)
    asset="Miniforge3-MacOSX-arm64.sh"
    ;;
  *)
    echo "miniforge: unsupported platform $(uname -s)/$(uname -m)" >&2
    exit 1
    ;;
esac

command -v curl >/dev/null 2>&1 || {
  echo "miniforge: curl is required" >&2
  exit 1
}

temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/miniforge3.XXXXXX")"
installer="$temp_dir/$asset"
cleanup() {
  rm -f "$installer"
  rmdir "$temp_dir" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

readonly url="https://github.com/conda-forge/miniforge/releases/latest/download/$asset"
echo "miniforge: downloading $asset"
curl --proto '=https' --tlsv1.2 -fsSL "$url" -o "$installer"

if ! bash "$installer" -b -p "$prefix"; then
  echo "miniforge: installation failed; inspect the incomplete prefix at $prefix" >&2
  exit 1
fi

if [[ ! -x "$conda_bin" ]]; then
  echo "miniforge: installer finished without creating executable $conda_bin" >&2
  exit 1
fi

configure_conda
configure_conda_completion
echo "miniforge: installed and configured at $prefix"
