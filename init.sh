#!/usr/bin/env bash
# Run from a trusted checkout. Never source an installer into a login shell.
if [[ ${BASH_SOURCE[0]} != "$0" ]]; then
  printf '%s\n' 'Run bash init.sh in a separate process.' >&2
  return 2
fi
set -euo pipefail
unset CDPATH
umask 077
ROOT=$(cd -P -- "$(dirname -- "$0")" && pwd)
readonly ROOT
if [[ ! -f "$ROOT/scripts/lib/cli.sh" || ! -f "$ROOT/mise.toml" ]]; then
  printf '%s\n' 'init: copy the whole fantasticjoe/init checkout, then run ./init.sh' >&2
  exit 1
fi
# shellcheck source=scripts/lib/cli.sh
source "$ROOT/scripts/lib/cli.sh"

# shellcheck source=scripts/lib/host.sh
source "$ROOT/scripts/lib/host.sh"

# shellcheck source=scripts/lib/download.sh
source "$ROOT/scripts/lib/download.sh"
# shellcheck source=scripts/lib/tools.sh
source "$ROOT/scripts/lib/tools.sh"

# shellcheck source=scripts/lib/shell.sh
source "$ROOT/scripts/lib/shell.sh"

# shellcheck source=scripts/lib/conda.sh
source "$ROOT/scripts/lib/conda.sh"

load_catalog
parse_options "$@"
check_platform
select_components
header
show_selection
check_home
need_fetch=0 need_archive=0
if has dotfiles; then plan_zshrc; fi
deferred_repos=0
if has repos; then
  if ! available git && exists "$HOME/.oh-my-zsh"; then deferred_repos=1; fi
  shell_repos inspect_repo
  if (( deferred_repos )); then note 'Git origins and tracked changes will be checked when Git is available'; fi
fi
if has conda; then plan_conda; fi
if has mise; then plan_tools; fi
plan_packages
if (( doctor )); then
  if has mise; then check_tools; fi
  resolve_shell_tools
  if has conda; then check_conda; fi
  ok 'Checks passed'
  exit 0
fi
if (( dry_run )); then
  note 'Dry run · no downloads, writes or sudo'
  exit 0
fi
confirm
begin_install
step 'System prerequisites'
install_packages
if has mise; then
  step 'User tools'
  install_tools
fi
resolve_shell_tools
if has conda; then
  step 'Miniforge'
  install_conda
fi
if has repos; then
  step 'Oh My Zsh'
  shell_repos install_repo
fi
if has dotfiles; then
  step 'Shell configuration'
  install_zshrc
fi
printf '\n'
ok "Ready · ${SECONDS}s"
if has mise || has conda; then
  printf '  Bash / Zsh   source %q\n' "$ROOT/dotfiles/activate"
fi
if has dotfiles; then note 'New shell   zsh'; fi
printf '  Verify       %q --doctor --only %s\n' "$ROOT/init.sh" "${selected// /,}"
