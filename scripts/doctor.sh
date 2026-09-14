#!/usr/bin/env bash
set -uo pipefail

failures=0

pass() {
  printf 'ok   %s\n' "$1"
}

fail() {
  printf 'fail %s\n' "$1" >&2
  failures=$((failures + 1))
}

for command_name in mise zsh git curl; do
  if command -v "$command_name" >/dev/null 2>&1; then
    pass "$command_name is available"
  else
    fail "$command_name is missing"
  fi
done

for repo in \
  "$HOME/.oh-my-zsh" \
  "$HOME/.oh-my-zsh/custom/plugins/zsh-autosuggestions" \
  "$HOME/.oh-my-zsh/custom/plugins/zsh-syntax-highlighting"
do
  if [[ -e "$repo/.git" ]]; then
    pass "$repo is a Git checkout"
  else
    fail "$repo is not a Git checkout"
  fi
done

if [[ -L "$HOME/.zshrc" && -r "$HOME/.zshrc" ]]; then
  pass "$HOME/.zshrc is a readable managed symlink"
else
  fail "$HOME/.zshrc is not a readable symlink"
fi

conda_bin="$HOME/miniforge3/bin/conda"
if [[ -x "$conda_bin" ]]; then
  pass "$conda_bin is executable"
  conda_setting="$("$conda_bin" config --show auto_activate_base 2>/dev/null)"
  case "$conda_setting" in
    *"auto_activate_base: false"*|*"auto_activate_base: False"*|\
      *"auto_activate: false"*|*"auto_activate: False"*)
      pass "Conda base auto-activation is disabled"
      ;;
    *)
      fail "Conda base auto-activation is not disabled"
      ;;
  esac

  completion_packages="$("$conda_bin" list --name base --json 2>/dev/null || true)"
  if printf '%s' "$completion_packages" | grep -Eq '"name"[[:space:]]*:[[:space:]]*"conda-completion"'; then
    pass "conda-completion is installed in the base environment"
  else
    fail "conda-completion is missing from the base environment"
  fi

  if "$conda_bin" completion --help >/dev/null 2>&1; then
    pass "Conda completion command is available"
  else
    fail "Conda completion command is unavailable"
  fi
else
  fail "$conda_bin is missing or not executable"
fi

if [[ "${SHELL:-}" == */zsh ]]; then
  pass "the login shell appears to be zsh"
else
  printf 'warn login shell is %s; change it manually if your site permits\n' "${SHELL:-unknown}" >&2
fi

if (( failures > 0 )); then
  printf '\n%d bootstrap check(s) failed\n' "$failures" >&2
  exit 1
fi

printf '\nbootstrap checks passed\n'
