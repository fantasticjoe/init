#!/usr/bin/env bash
# Exercise the packaged release in a separate home without host credentials.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $EUID != 0 ]] || { echo 'Run this check as a normal user' >&2; exit 2; }
python3 -B ci/kit.py
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
mkdir "$sandbox/kit" "$sandbox/home"
tar -xzf dist/init-kit.tar.gz -C "$sandbox/kit"
cd "$sandbox/home"
home=$(pwd -P)
init="$home/../kit/init.sh"
clean=(env -i HOME="$home" USER="$(id -un)" SHELL=/bin/bash TERM=xterm-256color
  LANG=en_US.UTF-8 PATH=/usr/bin:/bin:/usr/sbin:/sbin)
run=("$init" --profile full --no-sudo)
printf '# keep my config\n' >.zshrc
if "${clean[@]}" "${run[@]}" --yes >conflict.log 2>&1; then
  echo 'Installer ignored an existing .zshrc' >&2
  exit 1
fi
grep 'Conflict at ~/.zshrc' conflict.log
[[ ! -e .local && ! -e miniforge3 ]]
"${clean[@]}" "${run[@]}" --yes --backup-zshrc --jobs 3
[[ -L .zshrc && .zshrc -ef ../kit/dotfiles/zshrc ]]
grep -Fx '# keep my config' .zshrc.before-init.*/.zshrc
"${clean[@]}" "${run[@]}" --doctor
"${clean[@]}" MISE_OFFLINE=1 "${run[@]}" --yes | tee repeat.log
if grep -E 'Download  |Installing first|Fetch   |Saved ' repeat.log; then
  echo 'Unexpected work on the second install' >&2
  exit 1
fi
[[ ! -e .init.lock && ! -e .bashrc && ! -e .bash_profile ]]
"${clean[@]}" MISE_OFFLINE=1 /bin/bash --noprofile --norc -ec '
  source ../kit/dotfiles/activate
  python3 -c "import sys; assert sys.version_info[:2] == (3, 13)"
  node --version
  go version
  for tool in uv rustc jq yq rg fd fzf bat git zsh conda; do "$tool" --version; done
  test "${CONDA_SHLVL:-0}" = 0
  zsh -ic "(( \$+functions[_zsh_autosuggest_start] && \$+functions[_zsh_highlight] && \$+functions[_conda] )) && conda --version"
' </dev/null
