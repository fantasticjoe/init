#!/usr/bin/env bash
# Executed by the target account. Never inherit the container root's HOME.
set -eo pipefail
kit=$(cd -P "$(dirname "$0")" && pwd)
cd "$HOME"
if [[ $1 == native ]]; then
  echo 'int main(){return 0;}' | c++ -x c++ - -o "$HOME/check"
  "$HOME/check"
  exit 0
fi
# shellcheck source=dotfiles/activate
source "$kit/dotfiles/activate"
[[ $(jq -n 2+2) == 4 ]]
case "$1" in
  jq) exit 0 ;;
  jq,git,zsh) git --version; zsh --version; exit 0 ;;
  full) ;;
  *) echo 'Unexpected probe selection' >&2; exit 2 ;;
esac
python3 -c 'import sys; assert sys.version_info[:2] == (3, 13)'
node --version
go version
for tool in uv rustc jq yq rg fd fzf bat git zsh conda; do "$tool" --version; done
[[ ${CONDA_SHLVL:-0} == 0 ]]
zsh -ic 'whence -w _zsh_autosuggest_start && whence -w _zsh_highlight && whence -w _conda && conda --version' </dev/null
