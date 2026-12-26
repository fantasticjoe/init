# shellcheck shell=bash
# Keep base policy and generated completions inside the standalone prefix.
# "conda completion install" edits shell startup files, including symlinks.
plan_conda() {
  prefix="$HOME/miniforge3"
  conda_bin="$prefix/bin/conda"
  conda_policy="$prefix/condarc.d/init.yaml"
  completion_dir="$prefix/var/init"
  hook_file="$completion_dir/conda.zsh"
  if exists "$prefix"; then
    safe_directory "$prefix/bin"
    [[ -x $conda_bin && -f $conda_bin && ! -L $conda_bin && -f $prefix/etc/profile.d/conda.sh ]] ||
      die 'Miniforge prefix incomplete. Preserve or repair ~/miniforge3 first.'
    safe_directory "$prefix/condarc.d"
    safe_directory "$completion_dir"
    local file
    for file in "$conda_policy" "$hook_file" "$completion_dir/completion.msgpack"; do
      if exists "$file" && [[ -L $file || ! -f $file || ! -O $file ]]; then
        die "Inspect unexpected path: $file"
      fi
    done
    if exists "$conda_policy" && [[ $(<"$conda_policy") != 'auto_activate_base: false' ]]; then
      die "Conflicting configuration: $conda_policy"
    fi
    if exists "$hook_file" && [[ $(head -n 1 "$hook_file") != '# fantasticjoe/init' ]]; then
      die "Conflicting configuration: $hook_file"
    fi
    if [[ ${1:-} != verify ]]; then ok 'Reuse   ~/miniforge3'; fi
  else
    [[ ${1:-} != verify ]] || die 'Miniforge prefix incomplete after install'
    (( !doctor )) || die 'Missing ~/miniforge3'
    [[ $prefix != *' '* ]] || die 'The Miniforge installer does not support spaces in HOME'
    need_fetch=1
    note "Install Miniforge $FORGE_RELEASE  ·  SHA-256"
  fi
  if [[ ${1:-} != verify ]]; then note 'Base    conda-completion from conda-forge · prefix-local configuration'; fi
}

completion_installed() {
  local meta
  [[ -x $prefix/bin/_conda_completer ]] || return 1
  for meta in "$prefix"/conda-meta/conda-completion-*.json; do
    if [[ -f $meta ]]; then return 0; fi
  done
  return 1
}

completion_ready() {
  [[ -s $completion_dir/completion.msgpack && -s $hook_file ]] &&
    grep -q '^compdef _conda ' "$hook_file"
}

check_conda() {
  local setting
  setting=$("$conda_bin" config --show auto_activate_base)
  case "$setting" in
    'auto_activate_base: false'|'auto_activate_base: False'|'auto_activate: false'|'auto_activate: False') ;;
    *) die 'Conda auto-activates base. Inspect conda config --show-sources and environment overrides.' ;;
  esac
  if ! completion_installed || ! completion_ready; then die 'Missing Conda completion. Rerun --only conda.'; fi
  "$conda_bin" completion --help >/dev/null
  ok 'Miniforge · base off · Zsh completion'
}

install_conda() {
  local regenerate=0
  if ! exists "$prefix"; then
    fetch_verified forge "$work/Miniforge3.sh"
    note 'Extracting Miniforge packages …'
    if ! bash "$work/Miniforge3.sh" -b -p "$prefix" > "$work/installer.log"; then
      tail -n 20 "$work/installer.log" >&2
      die "Installer failed. Inspect $prefix before retrying."
    fi
  fi
  plan_conda verify
  if ! exists "$conda_policy"; then
    mkdir -p "$prefix/condarc.d"
    printf 'auto_activate_base: false\n' > "$work/init.yaml"
    ln "$work/init.yaml" "$conda_policy"
  fi
  if ! completion_installed; then
    "$conda_bin" install --prefix "$prefix" --override-channels --channel conda-forge \
      --freeze-installed --yes conda-completion
    regenerate=1
  fi
  if (( regenerate )) || ! completion_ready; then
    mkdir -p "$completion_dir"
    "$conda_bin" completion --cache-dir "$completion_dir" generate --no-repodata
    printf '# fantasticjoe/init\n' > "$work/conda.zsh"
    "$conda_bin" completion --cache-dir "$completion_dir" init zsh >> "$work/conda.zsh"
    grep -q '^compdef _conda ' "$work/conda.zsh" || die 'Invalid Conda completion output'
    mv "$work/conda.zsh" "$hook_file"
  fi
  check_conda
}
